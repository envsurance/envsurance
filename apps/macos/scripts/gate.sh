#!/usr/bin/env bash
# apps/macos/scripts/gate.sh · kit: macos/3 · the gate of a Mac app: the same steps on the Mac and in CI
# Shared file: change it in the skills repo, then run kit/install.sh macos in each project. Never edit it in a project.
#
#   bash scripts/gate.sh        from anywhere, with the path to it from where you are, such as
#                               bash apps/macos/scripts/gate.sh from the root of the repo
#
# The app's folder is the one above scripts/, and every path below is relative to it. What the gate builds
# and checks is set in scripts/gate.conf, the app's own file:
#   1. gate_extra, when gate.conf defines it: the app's own checks and builds, first
#   2. the tests of each Swift package in GATE_PACKAGES, with warnings as errors
#   3. the Xcode project, generated from GATE_SPEC with XcodeGen at the release the kit pins
#   4. a Release build of GATE_SCHEME for Apple silicon and Intel, warnings as errors, signed ad hoc
#   5. scripts/check-entitlements.sh on the built app: the hardened runtime, the entitlements exactly as
#      committed, none for the network when GATE_NO_NETWORK is 1, and the same for every helper in
#      Contents/Helpers against GATE_HELPER_ENTITLEMENTS; then each helper holds every architecture the app does
#
# Everything it prints also goes to .build/gate/last-run.log, which ends with how long each step took and
# the result. kit/intake.sh puts that log into the intake, so a failure reaches a chat without copying.
#
# Needs Xcode itself, not only the command line tools. XcodeGen comes from scripts/install-xcodegen.sh,
# which downloads the pinned release into .build/tools on the first run and checks its SHA-256, so
# nothing comes from Homebrew. Signs ad hoc, so no certificate is needed. Builds without an index store,
# which only Xcode's editor reads. Writes into .build/ and the generated project, both kept out of Git,
# and nowhere else, apart from what gate_extra writes.
#
# Written for the bash that ships with macOS (3.2).

set -u

SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")" || { printf 'gate: cannot find this script\n' >&2; exit 1; }
ROOT=$(cd "$(dirname "$SELF")/.." && pwd) || { printf 'gate: cannot find the app folder\n' >&2; exit 1; }

# Every line goes to the screen and to the log: the gate runs itself once more, with its output through tee.
if [ -z "${GATE_LOGGING:-}" ]; then
  mkdir -p "$ROOT/.build/gate" || { printf 'gate: cannot create %s/.build/gate\n' "$ROOT" >&2; exit 1; }
  GATE_LOGGING=1 bash "$SELF" "$@" 2>&1 | tee "$ROOT/.build/gate/last-run.log"
  exit "${PIPESTATUS[0]}"
fi

cd "$ROOT" || { printf 'gate: cannot enter %s\n' "$ROOT" >&2; exit 1; }

started=$(date +%s)
step_name=
step_started=$started
timings=
result='red'

end_step() {
  [ -n "$step_name" ] || return 0
  timings="$timings$(printf '%6ss  %s' "$(($(date +%s) - step_started))" "$step_name")
"
  step_name=
}
step() {
  end_step
  step_name=$*
  step_started=$(date +%s)
  printf '\n== %s\n' "$*"
}
finish() {
  failed_at=$step_name
  end_step
  printf '\nTimings\n%s' "$timings"
  if [ "$result" = green ]; then
    printf 'gate: green in %ss\n' "$(($(date +%s) - started))"
  else
    printf 'gate: red%s after %ss\n' "${failed_at:+ at $failed_at}" "$(($(date +%s) - started))"
  fi
}
trap finish EXIT

die() { printf '\ngate: %s\n' "$*" >&2; exit 1; }

printf 'gate · %s · %s · %s\n' "$(sed -n -E 's/^.*kit: (macos\/[0-9]+).*$/\1/p' "$SELF" | head -n 1)" \
  "$(basename "$ROOT")" "$(date -u '+%Y-%m-%d %H:%M UTC')"

[ -f scripts/gate.conf ] || die 'scripts/gate.conf is missing. kit/install.sh macos places a starting point.'
# shellcheck source=/dev/null
. scripts/gate.conf

need() {
  eval "value=\${$1:-}"
  [ -n "$value" ] || die "scripts/gate.conf does not set $1"
}
for name in GATE_SPEC GATE_PROJECT GATE_SCHEME GATE_APP GATE_PACKAGES GATE_ENTITLEMENTS; do need "$name"; done
[ -f "$GATE_SPEC" ] || die "the spec $GATE_SPEC is not in the app folder"
[ -f "$GATE_ENTITLEMENTS" ] || die "the entitlements file $GATE_ENTITLEMENTS is not in the app folder"
helper_entitlements=${GATE_HELPER_ENTITLEMENTS:-}
[ -z "$helper_entitlements" ] || [ -f "$helper_entitlements" ] ||
  die "the helper entitlements file $helper_entitlements is not in the app folder"

step 'Tools'
xcodebuild -version >/dev/null 2>&1 ||
  die 'Xcode is missing or not selected. Install Xcode from the App Store, open it once, then run: sudo xcode-select -s /Applications/Xcode.app'
[ -f scripts/install-xcodegen.sh ] ||
  die 'scripts/install-xcodegen.sh is missing. Run kit/install.sh macos from the root of the repo.'
xcodegen_bin=$(bash scripts/install-xcodegen.sh "$ROOT/.build/tools") ||
  die 'XcodeGen could not be set up. The line above says why.'
XCODEGEN="$xcodegen_bin/xcodegen"
xcodebuild -version | head -n 1
swift --version 2>&1 | head -n 1
"$XCODEGEN" --version

if declare -F gate_extra >/dev/null 2>&1; then
  step 'Checks and builds of the app (gate_extra in scripts/gate.conf)'
  gate_extra || die 'a check or build of the app failed'
fi

for pkg in $GATE_PACKAGES; do
  [ -f "$pkg/Package.swift" ] || die "GATE_PACKAGES names $pkg, which has no Package.swift"
  step "Tests of $pkg"
  swift test --package-path "$pkg" --disable-index-store -Xswiftc -warnings-as-errors ||
    die "the tests of $pkg failed"
done

step "Xcode project from $GATE_SPEC"
"$XCODEGEN" generate --spec "$GATE_SPEC" --quiet || die "XcodeGen could not generate the project from $GATE_SPEC"
[ -d "$GATE_PROJECT" ] || die "XcodeGen wrote no $GATE_PROJECT. GATE_PROJECT in scripts/gate.conf has to match the name in $GATE_SPEC."

step "Release build of $GATE_SCHEME for Apple silicon and Intel"
xcodebuild -project "$GATE_PROJECT" -scheme "$GATE_SCHEME" -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath .build/gate/xcode -quiet \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES GCC_TREAT_WARNINGS_AS_ERRORS=YES \
  COMPILER_INDEX_STORE_ENABLE=NO \
  build || die 'the build failed. The first error above is the one to fix.'

app=".build/gate/xcode/Build/Products/Release/$GATE_APP"
[ -d "$app" ] || die "the build left no $app. GATE_APP in scripts/gate.conf has to match the product's name."

step 'What the built app may do'
set -- "$app" "$GATE_ENTITLEMENTS"
[ "${GATE_NO_NETWORK:-0}" = 1 ] && set -- "$@" --no-network
[ -n "$helper_entitlements" ] && set -- "$@" --helpers "$helper_entitlements"
bash scripts/check-entitlements.sh "$@" ||
  die 'the built app does not match what the entitlements files allow'
if [ -d "$app/Contents/Helpers" ]; then
  executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist" 2>/dev/null) ||
    die "the built app's Info.plist names no executable"
  app_archs=$(lipo -archs "$app/Contents/MacOS/$executable") || die 'lipo could not read the app'
  for helper in "$app"/Contents/Helpers/*; do
    [ -f "$helper" ] || continue
    helper_archs=$(lipo -archs "$helper") || die "lipo could not read ${helper##*/}"
    for arch in $app_archs; do
      case " $helper_archs " in
        *" $arch "*) ;;
        *) die "the helper ${helper##*/} holds $helper_archs, without $arch, which the app holds" ;;
      esac
    done
    printf 'architectures: the helper %s holds %s, as the app does\n' "${helper##*/}" "$helper_archs"
  done
fi

result=green

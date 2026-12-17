#!/usr/bin/env bash
# scripts/gate.sh · kit: macos/2 · the gate of a Mac app: the same steps on the Mac and in CI
# Shared file: change it in the skills repo, then run kit/install.sh macos in each project. Never edit it in a project.
#
#   bash scripts/gate.sh        from anywhere inside the repo
#
# What it builds and checks is set in scripts/gate.conf, the project's own file:
#   1. gate_extra, when gate.conf defines it: the project's own checks, first
#   2. the tests of each Swift package in GATE_PACKAGES, with warnings as errors
#   3. the Xcode project, generated from GATE_SPEC with XcodeGen at the release the kit pins
#   4. a Release build of GATE_SCHEME for Apple silicon and Intel, warnings as errors, signed ad hoc
#   5. scripts/check-entitlements.sh on the built app: the hardened runtime, the entitlements exactly as
#      committed, and none for the network when GATE_NO_NETWORK is 1
#
# Needs Xcode itself, not only the command line tools. XcodeGen comes from scripts/install-xcodegen.sh,
# which downloads the pinned release into .build/tools on the first run and checks its SHA-256, so
# nothing comes from Homebrew. Signs ad hoc, so no certificate is needed. Writes into .build/ and the
# generated project, both kept out of Git, and nowhere else.
#
# Written for the bash that ships with macOS (3.2).

set -u

die() { printf '\ngate: %s\n' "$*" >&2; exit 1; }
step() { printf '\n== %s\n' "$*"; }

ROOT=$(cd "$(dirname "$0")/.." && pwd) || die 'cannot find the root of the repo'
cd "$ROOT" || die "cannot enter $ROOT"
[ -f scripts/gate.conf ] || die 'scripts/gate.conf is missing. kit/install.sh macos places a starting point.'
# shellcheck source=/dev/null
. scripts/gate.conf

need() {
  eval "value=\${$1:-}"
  [ -n "$value" ] || die "scripts/gate.conf does not set $1"
}
for name in GATE_SPEC GATE_PROJECT GATE_SCHEME GATE_APP GATE_PACKAGES GATE_ENTITLEMENTS; do need "$name"; done
[ -f "$GATE_SPEC" ] || die "the spec $GATE_SPEC is not in the repo"
[ -f "$GATE_ENTITLEMENTS" ] || die "the entitlements file $GATE_ENTITLEMENTS is not in the repo"

xcodebuild -version >/dev/null 2>&1 ||
  die 'Xcode is missing or not selected. Install Xcode from the App Store, open it once, then run: sudo xcode-select -s /Applications/Xcode.app'
[ -f scripts/install-xcodegen.sh ] ||
  die 'scripts/install-xcodegen.sh is missing. Run kit/install.sh macos from the root of the repo.'
xcodegen_bin=$(bash scripts/install-xcodegen.sh "$ROOT/.build/tools") ||
  die 'XcodeGen could not be set up. The line above says why.'
XCODEGEN="$xcodegen_bin/xcodegen"

step 'Tools'
xcodebuild -version | head -n 1
swift --version 2>&1 | head -n 1
"$XCODEGEN" --version

if declare -F gate_extra >/dev/null 2>&1; then
  step 'Checks of the project (gate_extra in scripts/gate.conf)'
  gate_extra || die 'a check of the project failed'
fi

for pkg in $GATE_PACKAGES; do
  [ -f "$pkg/Package.swift" ] || die "GATE_PACKAGES names $pkg, which has no Package.swift"
  step "Tests of $pkg"
  swift test --package-path "$pkg" -Xswiftc -warnings-as-errors || die "the tests of $pkg failed"
done

step "Xcode project from $GATE_SPEC"
"$XCODEGEN" generate --spec "$GATE_SPEC" --quiet || die "XcodeGen could not generate the project from $GATE_SPEC"
[ -d "$GATE_PROJECT" ] || die "XcodeGen wrote no $GATE_PROJECT. GATE_PROJECT in scripts/gate.conf has to match the name in $GATE_SPEC."

step "Release build of $GATE_SCHEME for Apple silicon and Intel"
xcodebuild -project "$GATE_PROJECT" -scheme "$GATE_SCHEME" -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath .build/gate/xcode -quiet \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
  SWIFT_TREAT_WARNINGS_AS_ERRORS=YES GCC_TREAT_WARNINGS_AS_ERRORS=YES \
  build || die 'the build failed. The first error above is the one to fix.'

app=".build/gate/xcode/Build/Products/Release/$GATE_APP"
[ -d "$app" ] || die "the build left no $app. GATE_APP in scripts/gate.conf has to match the product's name."

step 'What the built app may do'
network=
[ "${GATE_NO_NETWORK:-0}" = 1 ] && network=--no-network
bash scripts/check-entitlements.sh "$app" "$GATE_ENTITLEMENTS" ${network:+"$network"} ||
  die 'the built app does not match what the entitlements file allows'

printf '\ngate: green\n'

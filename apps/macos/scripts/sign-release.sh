#!/usr/bin/env bash
# apps/macos/scripts/sign-release.sh (envsurance)
# Signs a built Envsurance.app for release with a Developer ID Application identity, from the inside out:
# first each helper in Contents/Helpers, with the hardened runtime, a secure timestamp and exactly
# Config/Helper.entitlements, then the app, with the hardened runtime, a secure timestamp and exactly
# Config/Envsurance-Release.entitlements, which adds the link to envsurance.com that passkeys need. That link
# is an entitlement a provisioning profile has to authorize, so the app carries the Developer ID profile in
# Contents/embedded.provisionprofile, checked first by scripts/provisioning.sh: the team, the app, the expiry,
# the associated domains, and that it was made for the certificate that signs. macOS checks the profile again
# at every launch. Before signing, it sets the build number (CFBundleVersion).
#
#   bash scripts/sign-release.sh APP IDENTITY KEYCHAIN TEAM_ID BUILD_NUMBER PROFILE
#
#   APP           a copy of the app the gate built, which is signed ad hoc
#   IDENTITY      the SHA-1 of the Developer ID Application identity, as security find-identity prints it
#   KEYCHAIN      the keychain that holds the identity
#   TEAM_ID       the team the identity belongs to
#   BUILD_NUMBER  digits only: the release workflow's run number
#   PROFILE       the Developer ID provisioning profile, Config/Envsurance.provisionprofile
#
# .github/workflows/release.yml runs it, in a keychain made for that run. It stops when the app holds code
# it does not know how to sign: anything outside Contents/MacOS and Contents/Helpers, such as a framework.
# It ends by checking every piece of code in the app: the signature verifies, it was made by TEAM_ID's
# Developer ID Application certificate, and it carries a secure timestamp, which notarization requires. And
# the app takes itself for a release: it reads its own signature for that (App/ReleaseSignature.swift), and
# one that didn't would have no switch to open at login.
# scripts/check-entitlements.sh then checks the entitlements, as the gate does.
#
# The timestamps come from a server of Apple's, which is asked again when it gives no answer (scripts/ask-apple.sh).
#
# Changes only the app it is given. Prints no secret: the identity's SHA-1 and the team are public.
#
# Written for the bash that ships with macOS (3.2).

set -u

die() { printf 'sign-release: %s\n' "$*" >&2; exit 1; }

[ "$#" -eq 6 ] || die 'usage: bash scripts/sign-release.sh APP IDENTITY KEYCHAIN TEAM_ID BUILD_NUMBER PROFILE'
app=$1
identity=$2
keychain=$3
team=$4
build=$5
profile=$6

ROOT=$(cd "$(dirname "$0")/.." && pwd) || die 'cannot find the app folder'
app_entitlements="$ROOT/Config/Envsurance-Release.entitlements"
helper_entitlements="$ROOT/Config/Helper.entitlements"
# shellcheck source=provisioning.sh
. "$ROOT/scripts/provisioning.sh" || die 'scripts/provisioning.sh is missing'
# shellcheck source=ask-apple.sh
. "$ROOT/scripts/ask-apple.sh" || die 'scripts/ask-apple.sh is missing'

[ -d "$app/Contents" ] || die "there is no app at $app"
[ -f "$keychain" ] || die "there is no keychain at $keychain"
[ -f "$app_entitlements" ] || die "$app_entitlements is missing"
[ -f "$helper_entitlements" ] || die "$helper_entitlements is missing"
[ -f "$profile" ] ||
  die "there is no provisioning profile at $profile: take it with scripts/take-release-profile.sh, then commit it"
case "$build" in '' | *[!0-9]*) die "the build number has to be digits, not $build" ;; esac
case "$identity" in '' | *[!0-9A-Fa-f]*) die 'IDENTITY has to be the SHA-1 of a signing identity' ;; esac
case "$team" in '' | *[!0-9A-Z]*) die "the team ID has to be capital letters and digits, not $team" ;; esac

WORK=$(mktemp -d "${TMPDIR:-/tmp}/sign-release.XXXXXX") || die 'mktemp failed'
trap 'rm -rf "$WORK"' EXIT

plist="$app/Contents/Info.plist"
bundle_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist" 2> /dev/null) ||
  die "the app's Info.plist names no bundle identifier"
executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$plist" 2> /dev/null) ||
  die "the app's Info.plist names no executable"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist" 2> /dev/null) ||
  die "the app's Info.plist names no version"

# Every file in the app that holds code, by what it is, not by its name
find "$app" -type f -print | sort > "$WORK/files"
: > "$WORK/code"
while IFS= read -r file; do
  case "$(file -b "$file")" in Mach-O*) printf '%s\n' "$file" >> "$WORK/code" ;; esac
done < "$WORK/files"
find "$app/Contents" -mindepth 1 -type d \( -name '*.framework' -o -name '*.xpc' -o -name '*.appex' \
  -o -name '*.bundle' -o -name '*.plugin' -o -name '*.app' -o -name '*.dylib' \) -print > "$WORK/bundles"
if [ -s "$WORK/bundles" ]; then
  cat "$WORK/bundles" >&2
  die 'the app holds the bundles above, which this script does not sign. Sign each from the inside out first.'
fi
while IFS= read -r code; do
  case "$code" in
    "$app/Contents/MacOS/$executable" | "$app"/Contents/Helpers/*) ;;
    *) die "the app holds code this script does not sign: ${code#"$app"/}" ;;
  esac
done < "$WORK/code"
grep -q -x -F -e "$app/Contents/MacOS/$executable" "$WORK/code" ||
  die "the app's executable Contents/MacOS/$executable is not there"

/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build" "$plist" || die 'could not set the build number'
printf 'sign-release: %s %s, build %s\n' "$bundle_id" "$version" "$build"

# The profile that authorizes the link to envsurance.com, made for this team, this app and this certificate
provisioning_read "$profile" "$WORK/profile.plist" || die "$profile is not a provisioning profile"
why=$(provisioning_problem "$WORK/profile.plist" developer-id "$team" "$bundle_id" '' "$identity") ||
  die "the provisioning profile doesn't fit: $why"
cp "$profile" "$app/Contents/embedded.provisionprofile" || die 'could not put the profile into the app'
printf 'sign-release: embedded the profile %s\n' "$(provisioning_describe "$WORK/profile.plist")"

# sign CODE ENTITLEMENTS [more codesign options]: the hardened runtime, a secure timestamp, these entitlements
sign() {
  code=$1
  entitlements=$2
  shift 2
  again timestamp codesign --force --sign "$identity" --keychain "$keychain" --options runtime --timestamp \
    --entitlements "$entitlements" "$@" "$code" || die "codesign could not sign ${code#"$app"/}"
  printf 'sign-release: signed %s\n' "${code#"$app"/}"
}

helpers=0
while IFS= read -r code; do
  case "$code" in
    "$app"/Contents/Helpers/*)
      # The same identifier build-age.sh gives the helper, under the app's bundle identifier
      sign "$code" "$helper_entitlements" --identifier "$bundle_id.${code##*/}"
      helpers=$((helpers + 1)) ;;
  esac
done < "$WORK/code"
[ "$helpers" -gt 0 ] || die 'the app carries no helper in Contents/Helpers, and Envsurance needs age and age-keygen'

sign "$app" "$app_entitlements"

codesign --verify --deep --strict --verbose=2 "$app" 2> "$WORK/verify.txt" || {
  cat "$WORK/verify.txt" >&2
  die 'the signed app does not verify'
}

# The mark the app looks for in its own signature, in the words the app holds
mark=$(sed -n 's/^    private static let requirement = "\(.*\)"$/\1/p' "$ROOT/App/ReleaseSignature.swift")
[ -n "$mark" ] || die 'App/ReleaseSignature.swift does not hold its requirement in one line'
codesign --verify -R="$mark" "$app" 2> "$WORK/mark.txt" || {
  cat "$WORK/mark.txt" >&2
  die 'the signed app would not take itself for a release: App/ReleaseSignature.swift asks for another signature'
}

# Notarization refuses code without a secure timestamp, or signed by anyone but a Developer ID
while IFS= read -r code; do
  label=${code#"$app"/}
  codesign -d --verbose=2 "$code" > "$WORK/info.txt" 2>&1 || die "codesign could not read the signature of $label"
  grep -q -x -F -e "TeamIdentifier=$team" "$WORK/info.txt" || die "$label is not signed by team $team"
  grep -q -e '^Authority=Developer ID Application: ' "$WORK/info.txt" ||
    die "$label is not signed with a Developer ID Application certificate"
  grep -q -e '^Timestamp=' "$WORK/info.txt" || die "$label carries no secure timestamp"
  printf 'sign-release: %s is signed by %s, with a secure timestamp\n' "$label" \
    "$(sed -n 's/^Authority=\(Developer ID Application: .*\)$/\1/p' "$WORK/info.txt" | head -n 1)"
done < "$WORK/code"

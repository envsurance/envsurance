#!/usr/bin/env bash
# apps/macos/scripts/install-test-copy.sh (envsurance)
# Makes a test copy of the app the gate just built and puts it in /Applications, where it runs as users run
# Envsurance. The copy is signed with an Apple Development identity of the team and a development profile that
# lists this Mac, with Config/Envsurance-Test.entitlements: so passkeys work, which need the link to
# envsurance.com that the gate's ad hoc build can't carry, and the Dock shows the app's own icon, which it
# doesn't for a copy run from the gate's build folder. What it can't do is open at login: macOS ties that entry
# to the signature of the copy that made it, and no release could change it afterwards, so the app leaves the
# switch to releases (App/ReleaseSignature.swift).
#
#   bash apps/macos/scripts/install-test-copy.sh           shows what it found, asks, then installs
#   bash apps/macos/scripts/install-test-copy.sh --yes     installs without asking
#   bash apps/macos/scripts/install-test-copy.sh --check   says what a test copy still needs, changes nothing
#
# Needs, once:
#   an Apple Development certificate of team 23AGGU6WG5 in the login keychain: Xcode, Settings, Accounts,
#     the team, Manage Certificates, the plus button, Apple Development
#   this Mac among the team's devices, by the provisioning UDID this script prints, and a macOS App
#     Development profile for com.envsurance.app that lists it, downloaded into Downloads
# It keeps a copy of the profile in .build/signing, which Git ignores, and looks there first next time.
#
# macOS lets the copy use passkeys once it has read envsurance.com's association file, which it takes from
# Apple's servers when the app is installed: that needs the Mac to be online, and nothing else.
#
# The copy is made and signed in a temporary folder, without the extended attributes of the app the gate built:
# codesign refuses a bundle that carries Finder information or a resource fork, and a folder that iCloud syncs
# puts them on every bundle in it (scripts/gate.conf, build_outside_sync).
#
# Exit codes: 0 installed, or left alone when asked to; 1 failed; 2 a test copy can't be made yet, and the
# lines above say what it needs. Writes the profile into .build/signing and the copy into a temporary folder
# it removes, and after asking replaces /Applications/Envsurance.app, whose copy goes to the Trash. Quits
# Envsurance first. Signing asks the login keychain for the identity, which macOS may confirm with a dialog.
# Prints no secret: the identity's SHA-1 and the team are public.
#
# Written for the bash that ships with macOS (3.2).

set -u

die() { printf 'install-test-copy: %s\n' "$*" >&2; exit 1; }
say() { printf 'install-test-copy: %s\n' "$*"; }
# codesign says errSecInternalComponent when it can't reach the identity's private key: the keychain's dialog
# was dismissed or could not show
signing_failed() {
  printf 'install-test-copy: %s\n' "$*" >&2
  printf 'install-test-copy: %s\n' 'If codesign said errSecInternalComponent, run this again in Terminal on the Mac itself, with the' \
    'login keychain unlocked, and choose Always Allow when macOS asks to use the Apple Development key.' >&2
  exit 1
}

TEAM=23AGGU6WG5
BUNDLE=com.envsurance.app
TARGET=/Applications/Envsurance.app

mode=ask
case "${1:-}" in
  '') ;;
  --yes) mode=yes ;;
  --check) mode=check ;;
  *) die 'usage: bash apps/macos/scripts/install-test-copy.sh [--yes | --check]' ;;
esac

ROOT=$(cd "$(dirname "$0")/.." && pwd) || die 'cannot find the app folder'
# shellcheck source=provisioning.sh
. "$ROOT/scripts/provisioning.sh" || die 'scripts/provisioning.sh is missing'
built="$ROOT/.build/gate/xcode/Build/Products/Release/Envsurance.app"
signing="$ROOT/.build/signing"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/install-test-copy.XXXXXX") || die 'mktemp failed'
trap 'rm -rf "$WORK"' EXIT

missing=0

# This Mac, as the team's device list and a development profile name it
udid=$(system_profiler SPHardwareDataType 2> /dev/null | awk -F': ' '/Provisioning UDID/ { print $2; exit }')
[ -n "$udid" ] ||
  udid=$(system_profiler SPHardwareDataType 2> /dev/null | awk -F': ' '/Hardware UUID/ { print $2; exit }')
[ -n "$udid" ] || die "cannot read this Mac's provisioning UDID"
say "this Mac's provisioning UDID: $udid"

# The team's Apple Development identity: a valid identity whose certificate names the team as its unit
identity=
name=
security find-identity -v -p codesigning 2> /dev/null > "$WORK/identities"
while IFS= read -r line; do
  candidate=$(printf '%s\n' "$line" | sed -n 's/^ *[0-9][0-9]*) \([0-9A-F]\{40\}\) "\(Apple Development: .*\)"$/\1/p')
  [ -n "$candidate" ] || continue
  label=$(printf '%s\n' "$line" | sed -n 's/^.*"\(Apple Development: .*\)"$/\1/p')
  security find-certificate -a -Z -c "$label" -p > "$WORK/certificates.pem" 2> /dev/null || continue
  awk -v want="$candidate" '
    /^SHA-1 hash: / { keep = ($3 == want) }
    keep && /-----BEGIN CERTIFICATE-----/ { printing = 1 }
    printing { print }
    printing && /-----END CERTIFICATE-----/ { printing = 0; keep = 0 }
  ' "$WORK/certificates.pem" > "$WORK/certificate.pem"
  if openssl x509 -in "$WORK/certificate.pem" -noout -subject 2> /dev/null | grep -E -q "OU ?= ?$TEAM([,/]|$)"; then
    identity=$candidate
    name=$label
    break
  fi
done < "$WORK/identities"
if [ -n "$identity" ]; then
  say "identity: $name"
else
  missing=1
  say "no Apple Development identity of team $TEAM in the keychains. In Xcode: Settings, Accounts, the team,"
  say 'Manage Certificates, the plus button, Apple Development.'
fi

# A development profile for the app that lists this Mac, made for that identity's certificate
profile=
{
  printf '%s\n' "$signing/test.provisionprofile"
  ls -t "$HOME/Downloads"/*.provisionprofile \
    "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"/*.provisionprofile \
    "$HOME/Library/MobileDevice/Provisioning Profiles"/*.provisionprofile 2> /dev/null
} > "$WORK/candidates"
if [ -n "$identity" ]; then
  while IFS= read -r candidate; do
    [ -f "$candidate" ] || continue
    provisioning_read "$candidate" "$WORK/profile.plist" || continue
    if why=$(provisioning_problem "$WORK/profile.plist" development "$TEAM" "$BUNDLE" "$udid" "$identity"); then
      profile=$candidate
      break
    fi
    # Profiles of other apps are many: only Envsurance's are worth a line
    if [ "$(provisioning_value "$WORK/profile.plist" 'Entitlements:com.apple.application-identifier')" = \
      "$TEAM.$BUNDLE" ]; then
      say "passing over ${candidate##*/}: $why"
    fi
  done < "$WORK/candidates"
fi
if [ -n "$profile" ]; then
  provisioning_read "$profile" "$WORK/profile.plist" || die "cannot read $profile"
  say "profile: $(provisioning_describe "$WORK/profile.plist")"
else
  missing=1
  say 'no development profile for com.envsurance.app that lists this Mac. At developer.apple.com, Certificates,'
  say "Identifiers and Profiles: add this Mac under Devices with the UDID above, then under Profiles the plus"
  say 'button, macOS App Development, com.envsurance.app, the Apple Development certificate and this Mac.'
  say 'Download it, then run this again.'
fi

if [ ! -d "$built" ]; then
  missing=1
  say 'there is no app from the gate yet: run bash apps/macos/scripts/gate.sh first.'
fi

if [ "$mode" = check ] || [ "$missing" = 1 ]; then
  [ "$missing" = 0 ] && say 'everything a test copy needs is here.'
  [ "$missing" = 0 ] || exit 2
  exit 0
fi

# The copy, signed from the inside out, like a release, with the profile in it
mkdir -p "$signing" || die "cannot make $signing"
if [ "$profile" != "$signing/test.provisionprofile" ]; then
  cp -X "$profile" "$signing/test.provisionprofile" || die "cannot keep the profile in $signing"
fi
# Earlier runs signed the copy in .build/signing, inside the repo
rm -rf "$signing/Envsurance.app"
copy="$WORK/Envsurance.app"
ditto --norsrc --noextattr --noqtn --noacl "$built" "$copy" || die 'could not copy the app the gate built'
cp -X "$signing/test.provisionprofile" "$copy/Contents/embedded.provisionprofile" ||
  die 'could not put the profile into the copy'
for helper in "$copy"/Contents/Helpers/*; do
  [ -f "$helper" ] || continue
  codesign --force --sign "$identity" --options runtime --timestamp=none --identifier "$BUNDLE.${helper##*/}" \
    --entitlements "$ROOT/Config/Helper.entitlements" "$helper" || signing_failed "could not sign ${helper##*/}"
done
codesign --force --sign "$identity" --options runtime --timestamp=none \
  --entitlements "$ROOT/Config/Envsurance-Test.entitlements" "$copy" || signing_failed 'could not sign the copy'
codesign --verify --deep --strict "$copy" || die 'the signed copy does not verify'
bash "$ROOT/scripts/check-entitlements.sh" "$copy" "$ROOT/Config/Envsurance-Test.entitlements" --no-network \
  --helpers "$ROOT/Config/Helper.entitlements" || die 'the signed copy does not carry what it should'
say 'the test copy is signed, with the link to envsurance.com for passkeys.'

if [ "$mode" = ask ]; then
  if [ -d "$TARGET" ]; then
    printf 'Put it at %s? The copy there goes to the Trash. [y/N] ' "$TARGET"
  else
    printf 'Put it at %s? [y/N] ' "$TARGET"
  fi
  read -r reply || reply=
  case "$reply" in
    y | Y | yes | Yes) ;;
    *) say "left $TARGET as it was, and kept no copy: run this again to install one."; exit 0 ;;
  esac
fi

# Envsurance quits the way its menu's Quit does; a copy that won't is left to the user.
if pgrep -x Envsurance > /dev/null 2>&1; then
  say 'quitting Envsurance'
  osascript -e "tell application id \"$BUNDLE\" to quit" > /dev/null 2>&1 || true
  waited=0
  while pgrep -x Envsurance > /dev/null 2>&1 && [ "$waited" -lt 15 ]; do
    sleep 1
    waited=$((waited + 1))
  done
  if pgrep -x Envsurance > /dev/null 2>&1; then
    die 'Envsurance is still running. Quit it from its menu, then run this again.'
  fi
fi
if [ -d "$TARGET" ]; then
  trashed="$HOME/.Trash/Envsurance $(date '+%Y-%m-%d %H.%M.%S').app"
  mv "$TARGET" "$trashed" || die "could not move the copy at $TARGET to the Trash"
  say "moved the copy that was there to the Trash"
fi
ditto "$copy" "$TARGET" || die "could not put the test copy at $TARGET"
say "installed at $TARGET. If Open Envsurance when I log in was on, switch it off and on in the new copy."
open "$TARGET" || say "open $TARGET from Finder"

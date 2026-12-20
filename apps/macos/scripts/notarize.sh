#!/usr/bin/env bash
# apps/macos/scripts/notarize.sh (envsurance)
# Sends a signed app or disk image to Apple's notary service, staples the ticket to it once Apple accepts
# it, and checks it the way Gatekeeper will on a user's Mac.
#
#   bash scripts/notarize.sh PATH PROFILE KEYCHAIN
#
#   PATH      a signed .app, which is sent as a zip, or a signed .dmg, which is sent as it is
#   PROFILE   the notarytool profile stored in KEYCHAIN with xcrun notarytool store-credentials
#   KEYCHAIN  the keychain that holds the profile
#
# Waits up to 45 minutes for Apple's answer. When Apple does not accept the file, prints Apple's log of
# why and fails. After stapling, checks the ticket with stapler validate, then with spctl: an app has to be
# accepted to run, and a disk image to open, both as Notarized Developer ID.
#
# .github/workflows/release.yml runs it twice: on the app, then on the disk image that holds it.
# Writes only the ticket into PATH, and a zip into a temporary folder it removes.
#
# Written for the bash that ships with macOS (3.2).

set -u

die() { printf 'notarize: %s\n' "$*" >&2; exit 1; }

[ "$#" -eq 3 ] || die 'usage: bash scripts/notarize.sh PATH PROFILE KEYCHAIN'
path=$1
profile=$2
keychain=$3
name=${path##*/}

case "$path" in
  *.app) kind=app; [ -d "$path/Contents" ] || die "there is no app at $path" ;;
  *.dmg) kind=dmg; [ -f "$path" ] || die "there is no disk image at $path" ;;
  *) die "PATH has to be an .app or a .dmg, not $path" ;;
esac
[ -f "$keychain" ] || die "there is no keychain at $keychain"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/notarize.XXXXXX") || die 'mktemp failed'
trap 'rm -rf "$WORK"' EXIT

upload=$path
if [ "$kind" = app ]; then
  upload="$WORK/${name%.app}.zip"
  ditto -c -k --keepParent "$path" "$upload" || die "ditto could not zip $name"
fi

printf 'notarize: sending %s to Apple and waiting for the answer\n' "$name"
xcrun notarytool submit "$upload" --keychain-profile "$profile" --keychain "$keychain" \
  --wait --timeout 45m --output-format json > "$WORK/result.json" 2> "$WORK/submit.txt"
id=$(plutil -extract id raw -o - "$WORK/result.json" 2> /dev/null) || id=
status=$(plutil -extract status raw -o - "$WORK/result.json" 2> /dev/null) || status=

if [ "$status" != Accepted ]; then
  cat "$WORK/submit.txt" >&2
  if [ -n "$id" ] &&
    xcrun notarytool log "$id" --keychain-profile "$profile" --keychain "$keychain" "$WORK/log.json" \
      > /dev/null 2>&1; then
    printf "Apple's log of submission %s:\n" "$id" >&2
    cat "$WORK/log.json" >&2
  fi
  die "Apple did not accept $name (status: ${status:-none}, submission: ${id:-none})"
fi
printf 'notarize: Apple accepted %s (submission %s)\n' "$name" "$id"

xcrun stapler staple "$path" || die "stapler could not staple the ticket to $name"
xcrun stapler validate "$path" || die "the ticket stapled to $name does not validate"

if [ "$kind" = app ]; then
  assessed=$(spctl --assess --type execute --verbose=4 "$path" 2>&1) || {
    printf '%s\n' "$assessed" >&2
    die "Gatekeeper refuses to run $name"
  }
else
  assessed=$(spctl --assess --type open --context context:primary-signature --verbose=4 "$path" 2>&1) || {
    printf '%s\n' "$assessed" >&2
    die "Gatekeeper refuses to open $name"
  }
fi
case "$assessed" in
  *'source=Notarized Developer ID'*) ;;
  *)
    printf '%s\n' "$assessed" >&2
    die "Gatekeeper accepts $name, but not as Notarized Developer ID"
    ;;
esac
printf '%s\n' "$assessed"
printf 'notarize: %s is notarized, stapled and accepted by Gatekeeper\n' "$name"

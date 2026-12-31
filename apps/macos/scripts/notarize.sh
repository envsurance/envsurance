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
# Sends the file first, then asks every 20 seconds what Apple says of it, for up to 45 minutes. These are requests of
# their own, since notarytool's own way to wait ends at the first one that gets no answer. Sending and stapling are
# tried again when Apple's server gives no answer (scripts/ask-apple.sh), and a question that gets none is asked again.
#
# When Apple does not accept the file, prints Apple's log of why and fails. When the wait ends without a verdict, it
# fails too and says that instead: the file stays in Apple's line, and there is nothing to correct in it. That is
# common for the first files of a new developer team, which can wait for a day or more, and
# .github/workflows/notary.yml shows when Apple has answered.
# After stapling, checks the ticket with stapler validate, then with spctl: an app has to be accepted to run, and a
# disk image to open, both as Notarized Developer ID.
#
# .github/workflows/release.yml runs it twice: on the app, then on the disk image that holds it.
# scripts/test_notarize.py tests it against stand-ins for Apple's tools.
# Writes only the ticket into PATH, and a zip into a temporary folder it removes.
#
# Written for the bash that ships with macOS (3.2).

set -u

die() { printf 'notarize: %s\n' "$*" >&2; exit 1; }

ROOT=$(cd "$(dirname "$0")/.." && pwd) || die 'cannot find the app folder'
# shellcheck source=ask-apple.sh
. "$ROOT/scripts/ask-apple.sh" || die 'scripts/ask-apple.sh is missing'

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

# ask COMMAND [ARGUMENTS]: one request to the notary service
ask() { xcrun notarytool "$@" --keychain-profile "$profile" --keychain "$keychain"; }

printf 'notarize: sending %s to Apple\n' "$name"
again notary ask submit "$upload" --output-format json > "$WORK/sent.json" || die "$name was not sent to Apple"
id=$(plutil -extract id raw -o - "$WORK/sent.json" 2> /dev/null) || id=
if [ -z "$id" ]; then
  cat "$WORK/sent.json" >&2
  die "Apple gave no number for $name, so nothing can be asked about it"
fi
printf 'notarize: Apple has %s (submission %s). Waiting for what it says.\n' "$name" "$id"

# A question that gets no answer says nothing about the file, so it changes nothing here and the next one follows
status=
end=$(($(date +%s) + 45 * 60))
while :; do
  if ask info "$id" --output-format json > "$WORK/info.json" 2> "$WORK/info.txt"; then
    status=$(plutil -extract status raw -o - "$WORK/info.json" 2> /dev/null) || status=
  else
    cat "$WORK/info.txt" >&2
    printf 'notarize: Apple did not say how far it is. The next question follows.\n' >&2
  fi
  case "$status" in Accepted | Invalid | Rejected) break ;; esac
  [ "$(date +%s)" -lt "$end" ] || break
  sleep 20
done

case "$status" in
  Accepted) ;;
  Invalid | Rejected)
    if again notary ask log "$id" "$WORK/log.json" > /dev/null; then
      printf "Apple's log of submission %s:\n" "$id" >&2
      cat "$WORK/log.json" >&2
    fi
    die "Apple did not accept $name (status: $status, submission: $id)"
    ;;
  *)
    waiting="Apple has not answered yet for $name (submission $id). Nothing has to be corrected in it. The first files"
    waiting="$waiting of a new developer team can wait for a day or more. Run Notary under Actions to see Apple's"
    waiting="$waiting answers, and run Release again once one of them says Accepted."
    if [ "${GITHUB_ACTIONS:-}" = true ]; then
      printf '::error title=Apple has not answered yet::%s\n' "$waiting"
    fi
    die "$waiting"
    ;;
esac
printf 'notarize: Apple accepted %s (submission %s)\n' "$name" "$id"

again ticket xcrun stapler staple "$path" || die "stapler could not staple the ticket to $name"
again ticket xcrun stapler validate "$path" || die "the ticket stapled to $name does not validate"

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

#!/usr/bin/env bash
# apps/macos/scripts/take-release-profile.sh (envsurance)
# Finds Envsurance's Developer ID provisioning profile in Downloads, checks it, and puts it at
# Config/Envsurance.provisionprofile, where every release takes it (scripts/sign-release.sh). The profile
# authorizes the link to envsurance.com that passkeys need. It is not a secret: every copy of the app carries it,
# in Contents/embedded.provisionprofile. Commit it once it is in place.
#
#   bash apps/macos/scripts/take-release-profile.sh          from anywhere: shows what it found, asks, copies
#   bash apps/macos/scripts/take-release-profile.sh --yes    copies without asking
#
# The profile is made at developer.apple.com, Certificates, Identifiers and Profiles: Profiles, the plus button,
# Developer ID, the App ID com.envsurance.app (with Associated Domains switched on), and the Developer ID
# Application certificate that the repo's environment release holds. When this Mac's keychain holds a Developer
# ID Application identity of the team, the profile has to be made for one of its certificates; the release
# workflow checks the certificate again in any case.
#
# Writes Config/Envsurance.provisionprofile and nothing else. Written for the bash that ships with macOS (3.2).

set -u

die() { printf 'take-release-profile: %s\n' "$*" >&2; exit 1; }
say() { printf 'take-release-profile: %s\n' "$*"; }

TEAM=23AGGU6WG5
BUNDLE=com.envsurance.app

answer=ask
case "${1:-}" in
  '') ;;
  --yes) answer=yes ;;
  *) die 'usage: bash apps/macos/scripts/take-release-profile.sh [--yes]' ;;
esac

ROOT=$(cd "$(dirname "$0")/.." && pwd) || die 'cannot find the app folder'
# shellcheck source=provisioning.sh
. "$ROOT/scripts/provisioning.sh" || die 'scripts/provisioning.sh is missing'
target="$ROOT/Config/Envsurance.provisionprofile"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/take-release-profile.XXXXXX") || die 'mktemp failed'
trap 'rm -rf "$WORK"' EXIT

# The Developer ID Application identities of the team in this Mac's keychains, by SHA-1, when there are any
security find-identity -v -p codesigning 2> /dev/null | grep -F -e '"Developer ID Application: ' |
  grep -F -e "($TEAM)\"" | awk '{ print $2 }' > "$WORK/identities"

found=
ls -t "$HOME/Downloads"/*.provisionprofile 2> /dev/null > "$WORK/candidates"
while IFS= read -r candidate; do
  [ -f "$candidate" ] || continue
  provisioning_read "$candidate" "$WORK/profile.plist" || continue
  if [ -s "$WORK/identities" ]; then
    why='it was made for another certificate than the Developer ID identities in this keychain'
    while IFS= read -r identity; do
      if reason=$(provisioning_problem "$WORK/profile.plist" developer-id "$TEAM" "$BUNDLE" '' "$identity"); then
        why=
        break
      fi
      why=$reason
    done < "$WORK/identities"
  else
    why=$(provisioning_problem "$WORK/profile.plist" developer-id "$TEAM" "$BUNDLE" '' '') || true
  fi
  if [ -z "$why" ]; then
    found=$candidate
    break
  fi
  say "passing over ${candidate##*/}: $why"
done < "$WORK/candidates"

[ -n "$found" ] || die 'no fitting Developer ID profile for com.envsurance.app in Downloads. Make it at
developer.apple.com (Profiles, the plus button, Developer ID), download it, then run this again.'
provisioning_read "$found" "$WORK/profile.plist" || die "cannot read $found"
say "found ${found##*/}: $(provisioning_describe "$WORK/profile.plist")"
[ -s "$WORK/identities" ] ||
  say 'this keychain holds no Developer ID identity of the team, so the release workflow checks the certificate'

if [ -f "$target" ] && cmp -s "$found" "$target"; then
  say 'Config/Envsurance.provisionprofile is this profile already. Nothing to do.'
  exit 0
fi
if [ "$answer" = ask ]; then
  if [ -f "$target" ]; then
    printf 'Replace Config/Envsurance.provisionprofile with it? [y/N] '
  else
    printf 'Put it at Config/Envsurance.provisionprofile? [y/N] '
  fi
  read -r reply || reply=
  case "$reply" in
    y | Y | yes | Yes) ;;
    *) say 'nothing changed'; exit 0 ;;
  esac
fi
cp "$found" "$target" || die "could not write $target"
say 'done. Commit apps/macos/Config/Envsurance.provisionprofile with this wave.'

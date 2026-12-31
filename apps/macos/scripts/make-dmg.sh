#!/usr/bin/env bash
# apps/macos/scripts/make-dmg.sh (envsurance)
# Makes the disk image a release ships: Envsurance-VERSION.dmg, a compressed read only image named
# "Envsurance VERSION" that holds the app and a link to Applications, so it installs by dragging one onto
# the other. With an identity, signs the image with it and a secure timestamp, which comes from a server of Apple's
# that is asked again when it gives no answer (scripts/ask-apple.sh).
#
#   bash scripts/make-dmg.sh APP VERSION OUT_DIR [IDENTITY KEYCHAIN]
#
#   APP       the signed app, stapled when the image is for a release
#   VERSION   three numbers, such as 0.9.0
#   OUT_DIR   where the image goes; an image of the same name there stops it
#   IDENTITY  the SHA-1 of the Developer ID Application identity that signs the image
#   KEYCHAIN  the keychain that holds the identity
#
# Then checks what it made: the image verifies, its signature verifies when it was signed, and mounted read
# only it holds exactly the app, whose signature still verifies, and the link to Applications.
# .github/workflows/release.yml runs it with an identity, then notarizes and staples the image.
# Writes the image into OUT_DIR, and a copy of the app into a temporary folder it removes.
#
# Written for the bash that ships with macOS (3.2).

set -u

die() { printf 'make-dmg: %s\n' "$*" >&2; exit 1; }

ROOT=$(cd "$(dirname "$0")/.." && pwd) || die 'cannot find the app folder'
# shellcheck source=ask-apple.sh
. "$ROOT/scripts/ask-apple.sh" || die 'scripts/ask-apple.sh is missing'

usage='usage: bash scripts/make-dmg.sh APP VERSION OUT_DIR [IDENTITY KEYCHAIN]'
[ "$#" -eq 3 ] || [ "$#" -eq 5 ] || die "$usage"
app=$1
version=$2
out=$3
identity=${4:-}
keychain=${5:-}
app_name=${app##*/}

[ -d "$app/Contents" ] || die "there is no app at $app"
printf '%s\n' "$version" | grep -q -E '^[0-9]+\.[0-9]+\.[0-9]+$' ||
  die "the version has to be three numbers, not $version"
mkdir -p "$out" || die "cannot create $out"
dmg="$out/Envsurance-$version.dmg"
[ ! -e "$dmg" ] || die "$dmg is there already"
[ -z "$keychain" ] || [ -f "$keychain" ] || die "there is no keychain at $keychain"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/make-dmg.XXXXXX") || die 'mktemp failed'
mounted=
cleanup() {
  if [ -n "$mounted" ]; then
    hdiutil detach "$mounted" -quiet || hdiutil detach "$mounted" -force -quiet
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT

stage="$WORK/stage"
mkdir -p "$stage" || die "cannot create $stage"
ditto "$app" "$stage/$app_name" || die "ditto could not copy $app_name"
ln -s /Applications "$stage/Applications" || die 'cannot make the link to Applications'

hdiutil create -volname "Envsurance $version" -srcfolder "$stage" -fs HFS+ -format UDZO \
  -imagekey zlib-level=9 "$dmg" || die "hdiutil could not make $dmg"

if [ -n "$identity" ]; then
  again timestamp codesign --force --sign "$identity" --keychain "$keychain" --timestamp "$dmg" ||
    die "codesign could not sign $dmg"
  codesign --verify --strict --verbose=2 "$dmg" || die "the signature of $dmg does not verify"
fi

hdiutil verify -quiet "$dmg" || die "$dmg does not verify"

mkdir -p "$WORK/mount" || die "cannot create $WORK/mount"
hdiutil attach "$dmg" -readonly -nobrowse -noautoopen -mountpoint "$WORK/mount" -quiet ||
  die "$dmg does not mount"
mounted="$WORK/mount"

# Exactly the app and the link, apart from the hidden files macOS keeps on every volume
find "$mounted" -mindepth 1 -maxdepth 1 ! -name '.*' -print | sed 's|^.*/||' | sort > "$WORK/held"
printf '%s\n%s\n' "$app_name" Applications | sort > "$WORK/want"
if ! cmp -s "$WORK/want" "$WORK/held"; then
  printf 'The image holds:\n' >&2
  cat "$WORK/held" >&2
  die "the image should hold $app_name and Applications, and nothing else"
fi
if [ ! -L "$mounted/Applications" ] || [ "$(readlink "$mounted/Applications")" != /Applications ]; then
  die 'Applications in the image is not a link to /Applications'
fi
codesign --verify --deep --strict "$mounted/$app_name" || die "the app in the image does not verify"

hdiutil detach "$mounted" -quiet || hdiutil detach "$mounted" -force -quiet || die "cannot eject $dmg"
mounted=

printf 'make-dmg: %s, %s bytes%s\n' "$dmg" "$(stat -f %z "$dmg")" "${identity:+, signed}"

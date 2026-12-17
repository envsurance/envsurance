#!/usr/bin/env bash
# scripts/install-xcodegen.sh · kit: macos/1 · XcodeGen at a pinned release, checked by its SHA-256
# Shared file: change it in the skills repo, then run kit/install.sh macos in each project. Never edit it in a project.
#
#   bash scripts/install-xcodegen.sh DIR      unpacks XcodeGen into DIR and prints the folder that holds it
#
# CI adds the printed folder to PATH. On a Mac, brew install xcodegen does the same job.
# To move to a newer release: take its version and the SHA-256 of xcodegen.zip from
# https://github.com/yonaskolb/XcodeGen/releases, change the two lines below, and run the gate.
# Downloads one file and writes only into DIR.
#
# Written for the bash that ships with macOS (3.2).

set -u

VERSION='2.46.0'
SHA256='4d9e34b62172d645eed6457cac13fc222569974098ef4ee9c3368bedf0196806'

die() { printf 'install-xcodegen: %s\n' "$*" >&2; exit 1; }

[ "$#" -eq 1 ] || die 'name the folder to unpack into: bash scripts/install-xcodegen.sh DIR'
dir=$1
mkdir -p "$dir" || die "cannot create $dir"
zip="$dir/xcodegen-$VERSION.zip"
url="https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip"

curl --fail --silent --show-error --location --retry 3 --max-time 180 --output "$zip" "$url" ||
  die "could not download $url"
if command -v shasum >/dev/null 2>&1; then got=$(shasum -a 256 "$zip" | cut -d ' ' -f 1)
else got=$(sha256sum "$zip" | cut -d ' ' -f 1); fi
if [ "$got" != "$SHA256" ]; then
  rm -f "$zip"
  die "xcodegen.zip $VERSION has the SHA-256 $got where $SHA256 was expected. Nothing was unpacked."
fi

rm -rf "$dir/xcodegen"
unzip -q -o "$zip" -d "$dir" || die "could not unpack $zip"
bin="$dir/xcodegen/bin"
[ -x "$bin/xcodegen" ] || die "the release did not unpack to $bin/xcodegen"
"$bin/xcodegen" --version >&2 || die 'the unpacked xcodegen does not run'
printf '%s\n' "$bin"

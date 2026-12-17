#!/usr/bin/env bash
# apps/macos/scripts/install-xcodegen.sh · kit: macos/2 · XcodeGen at a pinned release, checked by its SHA-256
# Shared file: change it in the skills repo, then run kit/install.sh macos in each project. Never edit it in a project.
#
#   bash scripts/install-xcodegen.sh DIR      puts XcodeGen in DIR and prints the folder that holds it
#
# scripts/gate.sh runs it with .build/tools, on the Mac and in CI, so XcodeGen never comes from Homebrew
# and both run the same release. A second run finds the release it checked before and downloads nothing.
# To move to a newer release: take one at least a day old, with the digest of its xcodegen.zip, from
# GitHub's release record (https://api.github.com/repos/yonaskolb/XcodeGen/releases/latest), change the
# two lines below, and run the gate.
# Downloads one file and writes only into DIR.
#
# Written for the bash that ships with macOS (3.2).

set -u

VERSION='2.49.1'
SHA256='85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b'

die() { printf 'install-xcodegen: %s\n' "$*" >&2; exit 1; }

[ "$#" -eq 1 ] || die 'name the folder to unpack into: bash scripts/install-xcodegen.sh DIR'
dir=$1
bin="$dir/xcodegen/bin"
pinned="$dir/xcodegen/.pinned"

# The release this script checked and unpacked on an earlier run: nothing to download.
if [ -x "$bin/xcodegen" ] && [ -f "$pinned" ] && [ "$(cat "$pinned")" = "$VERSION $SHA256" ]; then
  printf '%s\n' "$bin"
  exit 0
fi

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
rm -f "$zip"
[ -x "$bin/xcodegen" ] || die "the release did not unpack to $bin/xcodegen"
"$bin/xcodegen" --version >/dev/null 2>&1 || die "the unpacked $bin/xcodegen does not run"
printf '%s %s\n' "$VERSION" "$SHA256" > "$pinned" || die "cannot write $pinned"
printf '%s\n' "$bin"

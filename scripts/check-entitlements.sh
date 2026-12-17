#!/usr/bin/env bash
# scripts/check-entitlements.sh · kit: macos/1 · what a built app is allowed to do, read from its signature
# Shared file: change it in the skills repo, then run kit/install.sh macos in each project. Never edit it in a project.
#
#   bash scripts/check-entitlements.sh APP ENTITLEMENTS [--no-network]
#
# Passes when the app's signature verifies, carries the hardened runtime, and holds exactly the
# entitlements of the committed file: no key more, no key less, no value different. With --no-network
# it also fails when the file grants a network connection, so an app that promises never to connect
# cannot be given the right by accident. scripts/gate.sh runs it on every build.
#
# Reads the app and the file, writes only into a temporary folder it removes.
#
# Written for the bash that ships with macOS (3.2).

set -u

die() { printf 'check-entitlements: %s\n' "$*" >&2; exit 1; }

[ "$#" -ge 2 ] || die 'usage: bash scripts/check-entitlements.sh APP ENTITLEMENTS [--no-network]'
app=$1
file=$2
network=allowed
if [ "${3:-}" = --no-network ]; then network=forbidden
elif [ -n "${3:-}" ]; then die "unknown option: $3"; fi
[ -d "$app" ] || die "there is no app at $app"
[ -f "$file" ] || die "there is no entitlements file at $file"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/check-entitlements.XXXXXX") || die 'mktemp failed'
trap 'rm -rf "$WORK"' EXIT

codesign --verify --strict "$app" 2> "$WORK/verify.txt" || {
  cat "$WORK/verify.txt" >&2
  die "the signature of $app does not verify"
}

codesign -d --verbose=2 "$app" > "$WORK/info.txt" 2>&1 || die "codesign could not read the signature of $app"
grep -q -E '^CodeDirectory .*flags=0x[0-9a-f]+\([^)]*runtime' "$WORK/info.txt" ||
  die "$app is not signed with the hardened runtime. ENABLE_HARDENED_RUNTIME has to be YES."

codesign -d --entitlements - --xml "$app" > "$WORK/built.plist" 2> /dev/null ||
  die "codesign could not read the entitlements of $app"
[ -s "$WORK/built.plist" ] || die "the signature of $app carries no entitlements at all"

# Both sides through the same writer, so the comparison is about content, not layout
plutil -convert xml1 -o "$WORK/built.xml" "$WORK/built.plist" || die 'the entitlements in the signature are not a property list'
plutil -convert xml1 -o "$WORK/want.xml" "$file" || die "$file is not a property list"

if ! cmp -s "$WORK/want.xml" "$WORK/built.xml"; then
  printf 'The signature of %s does not carry exactly the entitlements of %s.\n' "$app" "$file" >&2
  printf 'Lines starting with < are in the file only, lines starting with > are in the signature only:\n' >&2
  diff "$WORK/want.xml" "$WORK/built.xml" >&2
  exit 1
fi

if [ "$network" = forbidden ] && grep -q -e 'com\.apple\.security\.network\.' "$WORK/want.xml"; then
  die "$file grants a network entitlement, and this app promises never to use the network"
fi

keys=$(grep -c -e '<key>' "$WORK/want.xml")
printf 'entitlements: %s carries exactly what %s allows (keys: %s), with the hardened runtime' "$app" "$file" "$keys"
[ "$network" = forbidden ] && printf ', and no network'
printf '\n'

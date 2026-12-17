#!/usr/bin/env bash
# apps/macos/scripts/check-entitlements.sh · kit: macos/2 · what a built app and the tools it carries may do, read from their signatures
# Shared file: change it in the skills repo, then run kit/install.sh macos in each project. Never edit it in a project.
#
#   bash scripts/check-entitlements.sh APP ENTITLEMENTS [--no-network] [--helpers HELPER_ENTITLEMENTS]
#
# Passes when the app's signature verifies with everything nested in it, carries the hardened runtime, and
# holds exactly the entitlements of the committed file: no key more, no key less, no value different. With
# --helpers, every executable in the app's Contents/Helpers passes the same three checks against
# HELPER_ENTITLEMENTS, and there has to be at least one. With --no-network it also fails when a file grants a
# network connection, so an app that promises never to connect cannot be given the right by accident.
# scripts/gate.sh runs it on every build.
#
# Reads the app and the files, writes only into a temporary folder it removes.
#
# Written for the bash that ships with macOS (3.2).

set -u

die() { printf 'check-entitlements: %s\n' "$*" >&2; exit 1; }

usage='usage: bash scripts/check-entitlements.sh APP ENTITLEMENTS [--no-network] [--helpers HELPER_ENTITLEMENTS]'
[ "$#" -ge 2 ] || die "$usage"
app=$1
file=$2
shift 2
network=allowed
helper_file=
while [ "$#" -gt 0 ]; do
  case "$1" in
    --no-network) network=forbidden ;;
    --helpers)
      [ "$#" -ge 2 ] || die '--helpers needs the helper entitlements file'
      helper_file=$2
      shift ;;
    *) die "unknown option: $1. $usage" ;;
  esac
  shift
done
[ -d "$app" ] || die "there is no app at $app"
[ -f "$file" ] || die "there is no entitlements file at $file"
[ -z "$helper_file" ] || [ -f "$helper_file" ] || die "there is no helper entitlements file at $helper_file"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/check-entitlements.XXXXXX") || die 'mktemp failed'
trap 'rm -rf "$WORK"' EXIT

# check CODE ENTITLEMENTS LABEL: the signature of CODE verifies, carries the hardened runtime and exactly
# the entitlements of the file, and the file grants no network when none is allowed. Prints the number of keys.
check() {
  code=$1
  want=$2
  label=$3
  codesign --verify --deep --strict "$code" 2> "$WORK/verify.txt" || {
    cat "$WORK/verify.txt" >&2
    die "the signature of $label does not verify"
  }
  codesign -d --verbose=2 "$code" > "$WORK/info.txt" 2>&1 || die "codesign could not read the signature of $label"
  grep -q -E '^CodeDirectory .*flags=0x[0-9a-f]+\([^)]*runtime' "$WORK/info.txt" ||
    die "$label is not signed with the hardened runtime. ENABLE_HARDENED_RUNTIME has to be YES, and a helper signed with --options runtime."
  codesign -d --entitlements - --xml "$code" > "$WORK/built.plist" 2> /dev/null ||
    die "codesign could not read the entitlements of $label"
  [ -s "$WORK/built.plist" ] || die "the signature of $label carries no entitlements at all"
  # Both sides through the same writer, so the comparison is about content, not layout
  plutil -convert xml1 -o "$WORK/built.xml" "$WORK/built.plist" || die "the entitlements in the signature of $label are not a property list"
  plutil -convert xml1 -o "$WORK/want.xml" "$want" || die "$want is not a property list"
  if ! cmp -s "$WORK/want.xml" "$WORK/built.xml"; then
    printf 'The signature of %s does not carry exactly the entitlements of %s.\n' "$label" "$want" >&2
    printf 'Lines starting with < are in the file only, lines starting with > are in the signature only:\n' >&2
    diff "$WORK/want.xml" "$WORK/built.xml" >&2
    exit 1
  fi
  if [ "$network" = forbidden ] && grep -q -e 'com\.apple\.security\.network\.' "$WORK/want.xml"; then
    die "$want grants a network entitlement, and this app promises never to use the network"
  fi
  grep -c -e '<key>' "$WORK/want.xml"
}

keys=$(check "$app" "$file" "$app") || exit 1
printf 'entitlements: %s carries exactly what %s allows (keys: %s), with the hardened runtime' "$app" "$file" "$keys"
[ "$network" = forbidden ] && printf ', and no network'
printf '\n'

helpers="$app/Contents/Helpers"
if [ -n "$helper_file" ]; then
  find "$helpers" -maxdepth 1 -type f -perm -u+x -print 2> /dev/null | sort > "$WORK/helpers.txt"
  [ -s "$WORK/helpers.txt" ] || die "--helpers was given, but $app carries no executable in Contents/Helpers"
  while IFS= read -r helper; do
    name=${helper##*/}
    keys=$(check "$helper" "$helper_file" "the helper $name") || exit 1
    printf 'entitlements: the helper %s carries exactly what %s allows (keys: %s), with the hardened runtime\n' \
      "$name" "$helper_file" "$keys"
  done < "$WORK/helpers.txt"
elif [ -d "$helpers" ] && [ -n "$(find "$helpers" -maxdepth 1 -type f -perm -u+x -print 2> /dev/null)" ]; then
  die "$app carries helpers in Contents/Helpers. Name the entitlements they must carry with --helpers (GATE_HELPER_ENTITLEMENTS in scripts/gate.conf)."
fi

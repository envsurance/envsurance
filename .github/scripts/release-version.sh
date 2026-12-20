#!/usr/bin/env bash
# .github/scripts/release-version.sh (envsurance)
# Prints the version a release of Envsurance carries: MARKETING_VERSION in apps/macos/project.yml, which
# VERSION in apps/cli/envsurance.py has to match. Fails, naming both, when either is missing, when they
# differ, or when the version is not three numbers such as 0.9.0.
#
#   bash .github/scripts/release-version.sh     from anywhere
#
# .github/workflows/release.yml runs it first. Reads the two files and writes nothing.
#
# Written for the bash that ships with macOS (3.2).

set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
spec="$root/apps/macos/project.yml"
cli="$root/apps/cli/envsurance.py"

die() { printf 'release-version: %s\n' "$*" >&2; exit 1; }

[ -f "$spec" ] || die "there is no $spec"
[ -f "$cli" ] || die "there is no $cli"

app_version=$(sed -n -E "s/^[[:space:]]*MARKETING_VERSION:[[:space:]]*'([^']*)'[[:space:]]*$/\1/p" "$spec")
cli_version=$(sed -n -E 's/^VERSION = "([^"]*)"[[:space:]]*$/\1/p' "$cli")

[ "$(printf '%s\n' "$app_version" | grep -c .)" -eq 1 ] ||
  die "apps/macos/project.yml has to set MARKETING_VERSION once, as MARKETING_VERSION: 'X.Y.Z'"
[ "$(printf '%s\n' "$cli_version" | grep -c .)" -eq 1 ] ||
  die 'apps/cli/envsurance.py has to set VERSION once, as VERSION = "X.Y.Z"'
[ "$app_version" = "$cli_version" ] ||
  die "the app is $app_version (apps/macos/project.yml) and the command line version is $cli_version" \
    "(apps/cli/envsurance.py). Set both to the same version."
printf '%s\n' "$app_version" | grep -q -E '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' ||
  die "the version $app_version is not three numbers such as 0.9.0"

printf '%s\n' "$app_version"

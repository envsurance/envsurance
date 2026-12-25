#!/usr/bin/env bash
# apps/cli/scripts/gate.sh (envsurance)
# The gate of the command line version, the same on a computer and in CI: the shared rule and history cases are
# current, the script parses, and its tests pass. The tests that back up and restore through age run when age 1.3
# or later is on the PATH; with ENVSURANCE_REQUIRE_AGE=1, as in CI, a missing age fails them instead.
#
# Run it from anywhere. It writes nothing in the repo: Python keeps no compiled files, and every test works in
# a folder of its own under the temporary directory.
set -euo pipefail

cli="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
root="$(cd "$cli/../.." && pwd)"
export PYTHONDONTWRITEBYTECODE=1

echo '== Shared rule and history cases'
python3 "$root/shared/file-rules/make-vectors.py" --check
python3 "$root/shared/history/make-vectors.py" --check

echo '== Python and age'
python3 --version
if command -v age >/dev/null 2>&1; then
  age --version
else
  echo 'age is not on the PATH: the end to end tests are skipped'
fi

echo '== The script parses'
python3 -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$cli/envsurance.py"

echo '== Tests'
python3 -m unittest discover --start-directory "$cli/tests" --top-level-directory "$cli/tests" --verbose

echo 'gate: green'

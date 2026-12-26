#!/usr/bin/env bash
# .github/scripts/select-xcode.sh (envsurance)
# Switches one of GitHub's macOS 26 runners to the newest Xcode 26 it holds, and prints what the job then builds
# with. .github/workflows/macos.yml, codeql.yml and release.yml run it on the runner macos-26-intel, which holds
# several.
#
#   bash .github/scripts/select-xcode.sh
#
# Fails, naming what the runner holds, when there is no Xcode 26. Changes only which Xcode is selected.

set -euo pipefail

xcode=$(find /Applications -maxdepth 1 -name 'Xcode_26*.app' -print | sort -V | tail -n 1)
if [ -z "$xcode" ]; then
  echo '::error::This runner holds no Xcode 26.'
  find /Applications -maxdepth 1 -name 'Xcode*.app' -print
  exit 1
fi
sudo xcode-select -s "$xcode/Contents/Developer"
sw_vers
uname -m
xcodebuild -version
swift --version

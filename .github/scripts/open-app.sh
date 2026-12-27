#!/usr/bin/env bash
# .github/scripts/open-app.sh (envsurance)
# Opens the app on one of GitHub's Macs, the way a person does, and looks: is it still running, is its first window
# there, and what does the screen show. .github/workflows/macos-15.yml runs it on the oldest macOS the app supports.
#
#   bash .github/scripts/open-app.sh /path/to/Envsurance.app FOLDER_FOR_PICTURES
#
# Fails when the app stops within half a minute or shows no window: a new Mac has to see setup at once.

set -euo pipefail

app=$1
pictures=$2
mkdir -p "$pictures"

sw_vers
uname -m
codesign --verify --deep --strict "$app"
echo "$(basename "$app") $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist") is signed as a whole."

running() { pgrep -f "$app/Contents/MacOS/" > /dev/null; }
picture() { screencapture -x "$pictures/$1.png" || echo "::warning::No picture of the screen could be taken ($1)."; }

picture 0-before
open "$app"
for seconds in 5 15 30; do
  sleep 10
  if ! running; then
    picture "stopped-within-$seconds-seconds"
    echo "::error::The app stopped within $seconds seconds of being opened."
    find "$HOME/Library/Logs/DiagnosticReports" -name 'Envsurance*' -exec tail -n +2 {} \; 2> /dev/null | head -n 80
    exit 1
  fi
  picture "open-for-$seconds-seconds"
done

# The windows macOS draws for the app. Its name and the size of a window need no permission.
cat > "$pictures/windows.swift" <<'SWIFT'
import CoreGraphics
import Foundation

let every = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for window in every where window[kCGWindowOwnerName as String] as? String == "Envsurance" {
    let layer = window[kCGWindowLayer as String] as? Int ?? -1
    let bounds = window[kCGWindowBounds as String] as? [String: Double] ?? [:]
    print("\(layer == 0 ? "window" : "other") \(Int(bounds["Width"] ?? 0)) by \(Int(bounds["Height"] ?? 0))")
}
SWIFT
swift "$pictures/windows.swift" | tee "$pictures/windows.txt"
rm "$pictures/windows.swift"
if ! grep -q '^window ' "$pictures/windows.txt"; then
  echo '::error::The app runs and shows no window. On a new Mac setup has to open by itself.'
  exit 1
fi
echo 'The app runs, and its first window is on the screen. The pictures of this run show it.'

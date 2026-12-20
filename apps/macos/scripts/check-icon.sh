#!/usr/bin/env bash
# apps/macos/scripts/check-icon.sh (envsurance)
# Checks that the app the gate built carries its own icon, compiled from App/AppIcon.icon, the Icon Composer
# file: its Info.plist names AppIcon as the icon, and its asset catalog holds images named AppIcon, which macOS
# 26 and later draw with Liquid Glass and Xcode flattens for macOS 15. Prints the icon file Xcode wrote for older
# readers, when it wrote one.
#
#   bash apps/macos/scripts/check-icon.sh [APP]     from anywhere; APP is the gate's Release build when left out
#
# The macOS CI job and the apply script run it after the gate. Reads the app and changes nothing. Written for the
# bash that ships with macOS (3.2).

set -u

die() { printf 'check-icon: %s\n' "$*" >&2; exit 1; }

ROOT=$(cd "$(dirname "$0")/.." && pwd) || die 'cannot find the app folder'
app=${1:-"$ROOT/.build/gate/xcode/Build/Products/Release/Envsurance.app"}
[ -d "$app/Contents" ] || die "there is no app at $app. Run the gate first."
plist="$app/Contents/Info.plist"

name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconName' "$plist" 2> /dev/null) ||
  die "the app's Info.plist names no icon (CFBundleIconName)"
[ "$name" = AppIcon ] || die "the app's Info.plist names the icon $name, not AppIcon"

catalog="$app/Contents/Resources/Assets.car"
[ -f "$catalog" ] || die 'the app holds no compiled asset catalog (Contents/Resources/Assets.car)'
assetutil --info "$catalog" 2> /dev/null | grep -E -q '"Name" *: *"AppIcon"' ||
  die 'the compiled asset catalog holds no image named AppIcon: App/AppIcon.icon did not compile into it'

file=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$plist" 2> /dev/null) || file=
if [ -n "$file" ] && [ -f "$app/Contents/Resources/${file%.icns}.icns" ]; then
  printf 'check-icon: the app carries AppIcon in its asset catalog, and %s for older readers\n' "${file%.icns}.icns"
else
  printf 'check-icon: the app carries AppIcon in its asset catalog\n'
fi

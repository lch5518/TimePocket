#!/usr/bin/env bash
# Verify what a user actually receives from the mounted image.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
tag=${1:?Expected a Mac release tag}
[[ "$tag" =~ ^mac-v([0-9]+\.[0-9]+\.[0-9]+)(-preview\.[1-9][0-9]*)?$ ]]
[[ "${BASH_REMATCH[1]}" == "$version" ]]
name="TimePocket-${tag#mac-v}-arm64.dmg"
(cd dist && shasum -a 256 -c "$name.sha256")
hdiutil verify "dist/$name"
work=$(mktemp -d "${TMPDIR:-/tmp}/timepocket-verify.XXXXXXXX")
volume="$work/volume"
mkdir "$volume"
cleanup() {
  hdiutil detach "$volume" >/dev/null || return 1
  rmdir "$volume" 2>/dev/null || true
  rmdir "$work"
}
hdiutil attach -readonly -nobrowse -mountpoint "$volume" "dist/$name"
trap cleanup EXIT
.cache/dmg-tools/bin/python script/dmg/installer.py verify "$volume"
cmp Resources/FlameIcon.icns "$volume/.VolumeIcon.icns"
app="$volume/Time Pocket.app"
[[ "$(readlink "$volume/Applications")" == /Applications ]]
[[ -x "$app/Contents/MacOS/TimePocket" ]]
[[ "$(lipo -archs "$app/Contents/MacOS/TimePocket")" == arm64 ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" == "$version" ]]
cmp ../LICENSE "$app/Contents/Resources/LICENSE"
cmp Resources/FlameIcon.icns "$app/Contents/Resources/FlameIcon.icns"
codesign --verify --strict --verbose=2 "$app"
if [[ "$tag" == *-preview.* ]]; then
  codesign -dv --verbose=4 "$app" 2>&1 | grep '^Signature=adhoc$'
else
  codesign -dv --verbose=4 "$app" 2>&1 | grep '^Authority=Developer ID Application:'
  xcrun stapler validate "dist/$name"
  spctl --assess --type execute --verbose=2 "$app"
fi

#!/usr/bin/env bash
# Build in a fresh folder so an installed or running copy is never replaced.
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { echo "Time Pocket: $*" >&2; exit 1; }
tag=${1:-}
pattern='^mac-v([0-9]+\.[0-9]+\.[0-9]+)(-preview\.[1-9][0-9]*)?$'
[[ $# == 1 && "$tag" =~ $pattern ]] || fail "Expected mac-vX.Y.Z or mac-vX.Y.Z-preview.N"
version="${BASH_REMATCH[1]}"
preview="${BASH_REMATCH[2]:-}"
actual=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
[[ "$version" == "$actual" ]] || fail "Tag version $version does not match Info.plist ($actual)."
[[ "$(uname -m)" == arm64 ]] || fail "Build this DMG on Apple Silicon."
if [[ -z "$preview" ]]; then
  : "${DEVELOPER_ID:?Stable releases require a Developer ID Application identity}"
  : "${NOTARY_PROFILE:?Stable releases require a notarytool keychain profile}"
fi

[[ -x .cache/dmg-tools/bin/python ]] || fail "Run ./script/dmg/setup.sh first."
mkdir -p .cache dist
temp=$(mktemp -d "$PWD/.cache/dmg.XXXXXXXX")
trap 'rm -rf "$temp"' EXIT
name="TimePocket-${version}${preview}-arm64.dmg"
image="$temp/$name"
stage="$temp/volume"
app="$stage/Time Pocket.app"
DIST_DIR="$stage" CONFIGURATION=release ./script/build_and_run.sh --package
[[ "$(lipo -archs "$app/Contents/MacOS/TimePocket")" == arm64 ]] || fail "Expected an arm64 executable."
install -m 644 ../LICENSE "$app/Contents/Resources/LICENSE"
# Keep the artwork inside the app so even Finder's Show Hidden Files mode
# only shows the two drop targets. Add it before signing, never afterwards.
swift -module-cache-path "$PWD/.cache/clang" script/dmg/artwork.swift "$temp"
tiffutil -cathidpicheck "$temp/background-1.tiff" "$temp/background-2.tiff" -out "$app/Contents/Resources/Install.tiff"
ln -s /Applications "$stage/Applications"
# Clean only the new staging copy, before it is signed.
xattr -cr "$app"
if [[ -n "$preview" ]]; then
  echo "Test preview: ad hoc signature, no Apple notarization."
  codesign --force --sign - "$app"
else
  codesign --force --sign "$DEVELOPER_ID" --options runtime --timestamp "$app"
  codesign -dv --verbose=4 "$app" 2>&1 | grep '^Authority=Developer ID Application:' || fail "Expected a Developer ID Application signature."
fi
codesign --verify --strict --verbose=2 "$app"

.cache/dmg-tools/bin/python script/dmg/installer.py build "$image" "$stage"
if [[ -z "$preview" ]]; then
  codesign --sign "$DEVELOPER_ID" --identifier app.timepocket.mac.dmg --timestamp "$image"
  auth=(--keychain-profile "$NOTARY_PROFILE")
  if [[ -n "${NOTARY_KEYCHAIN:-}" ]]; then auth+=(--keychain "$NOTARY_KEYCHAIN"); fi
  xcrun notarytool submit "$image" "${auth[@]}" --wait --timeout 30m --output-format plist > "$temp/result.plist"
  status=$(/usr/libexec/PlistBuddy -c 'Print :status' "$temp/result.plist")
  /usr/libexec/PlistBuddy -c 'Print :id' "$temp/result.plist"
  [[ "$status" == Accepted ]] || fail "Notarization status: $status"
  xcrun stapler staple "$image"
  xcrun stapler validate "$image"
  codesign --verify --strict "$image"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$image"
fi
hdiutil verify "$image"
(cd "$temp" && shasum -a 256 "$name" > "$name.sha256")
mv "$image" "$image.sha256" dist/
(cd dist && shasum -a 256 -c "$name.sha256")
echo "$PWD/dist/$name"

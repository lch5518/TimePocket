#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
MODE="${1:-run}"
CONFIG="${CONFIGURATION:-debug}"
APP="${DIST_DIR:-$PWD/dist}/Time Pocket.app"
EXE="$APP/Contents/MacOS/TimePocket"
export CLANG_MODULE_CACHE_PATH="$PWD/.cache/clang"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.cache/swift"
mkdir -p .cache
if [[ "$MODE" != "--package" ]]; then
  # Ask only the instance launched from this project to quit cleanly.
  for pid in $(pgrep -x TimePocket 2>/dev/null || true); do
    if [[ "$(ps -p "$pid" -o command=)" == "$EXE"* ]]; then
      kill -TERM "$pid"
      for i in {1..40}; do kill -0 "$pid" 2>/dev/null || break; sleep .1; done
      if kill -0 "$pid" 2>/dev/null; then echo "Time Pocket 종료 후 다시 시도하세요."; exit 1; fi
    fi
  done
fi
# Give Clang the SDK root explicitly. Otherwise Swift Build can stamp the
# deployment target (14.0) as the linked SDK and macOS uses legacy controls.
SDK="$(xcrun --sdk macosx --show-sdk-path)"
BUILD=(--disable-sandbox --cache-path "$PWD/.cache" -c "$CONFIG" --sdk "$SDK")
SDK_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :Version' "$SDK/SDKSettings.plist")"
if (( ${SDK_VERSION%%.*} >= 26 )); then
  BUILD+=(-Xswiftc -Xclang-linker -Xswiftc -isysroot -Xswiftc -Xclang-linker -Xswiftc "$SDK")
fi
swift build "${BUILD[@]}" --product TimePocket
BIN="$(swift build "${BUILD[@]}" --show-bin-path)/TimePocket"
if (( ${SDK_VERSION%%.*} >= 26 )); then
  linked_sdk="$(otool -l "$BIN" | awk '/LC_BUILD_VERSION/ { found=1 } found && $1=="sdk" { print $2; found=0 }')"
  if [[ -z "$linked_sdk" ]] || (( ${linked_sdk%%.*} < 26 )); then
    echo "Time Pocket requires a linked SDK of 26+ for Liquid Glass (found $linked_sdk)." >&2
    exit 1
  fi
fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/FlameIcon.icns "$APP/Contents/Resources/"
# Remove the legacy icon from previously generated bundles.
rm -f "$APP/Contents/Resources/AppIcon.icns"
install -m755 "$BIN" "$EXE"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
case "$MODE" in
  --package) echo "$APP";;
  --debug|debug) lldb -- "$EXE";;
  run) /usr/bin/open -n "$APP";;
  --verify|verify) /usr/bin/open -n "$APP"; sleep 2; pgrep -x TimePocket;;
  --logs|logs) /usr/bin/open -n "$APP"; /usr/bin/log stream --info --predicate 'process == "TimePocket"';;
  --telemetry|telemetry) /usr/bin/open -n "$APP"; /usr/bin/log stream --info --predicate 'subsystem == "app.timepocket.mac"';;
  *) echo "usage: $0 [run|--verify|--debug|--package|--logs|--telemetry]"; exit 2;;
esac

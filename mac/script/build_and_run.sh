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
swift build --disable-sandbox --cache-path "$PWD/.cache" -c "$CONFIG" --product TimePocket
BIN="$(swift build --disable-sandbox --cache-path "$PWD/.cache" -c "$CONFIG" --show-bin-path)/TimePocket"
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

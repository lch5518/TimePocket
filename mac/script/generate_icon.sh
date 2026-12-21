#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .cache/AppIcon.iconset
export CLANG_MODULE_CACHE_PATH="$PWD/.cache/clang"
swiftc script/icon.swift Sources/TimePocket/Support/MenuBarIcon.swift -o .cache/generate-app-icon
.cache/generate-app-icon "$PWD/.cache/AppIcon.iconset"
python3 - <<'PY'
from pathlib import Path
from struct import pack
items = [(16,'icp4','ic11'),(32,'icp5','ic12'),(128,'ic07','ic13'),(256,'ic08','ic14'),(512,'ic09','ic10')]
def chunk(tag,data):
    return tag.encode('ascii') + pack('>I',len(data)+8) + data
icons = []
for n,one,two in items:
    for tag,suffix in [(one,''),(two,'@2x')]:
        data=Path(f'.cache/AppIcon.iconset/icon_{n}x{n}{suffix}.png').read_bytes()
        icons.append(chunk(tag,data))
Path('Resources/FlameIcon.icns').write_bytes(chunk('icns',b''.join(icons)))
PY

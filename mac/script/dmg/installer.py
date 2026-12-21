"""Create and inspect Time Pocket's Finder window without opening Finder."""

import json
import sys
from pathlib import Path

import dmgbuild
from ds_store import DSStore
from mac_alias import Alias

layout = json.loads(Path(__file__).with_name("layout.json").read_text())
width, height, size = layout["width"], layout["height"], layout["iconSize"]
locations = {
    "Time Pocket.app": (layout["appX"], layout["iconY"]),
    "Applications": (layout["applicationsX"], layout["iconY"]),
}


def build(image, app, background):
    dmgbuild.build_dmg(
        image, "Time Pocket", lookForHiDPI=False,
        settings={
            "format": "UDZO",
            "filesystem": "HFS+",
            "files": [app],
            "symlinks": {"Applications": "/Applications"},
            "icon": "Resources/FlameIcon.icns",
            "background": background,
            "window_rect": ((180, 160), (width, height)),
            "default_view": "icon-view",
            "arrange_by": None,
            "icon_size": size,
            "text_size": 13,
            "icon_locations": locations,
        },
    )


def check(condition, reason):
    if not condition:
        raise SystemExit(f"Invalid Finder layout: {reason}")


def verify(volume):
    root = Path(volume)
    check({p.name for p in root.iterdir() if not p.name.startswith(".")} == set(locations),
          "expected only Time Pocket and Applications")
    with DSStore.open(str(root / ".DS_Store"), "r") as store:
        window, view = store["."]["bwsp"], store["."]["icvp"]
        check(store["."]["icvl"] == (b"type", b"icnv"), "expected icon view")
        check(window["WindowBounds"] == f"{{{{180, 160}}, {{{width}, {height}}}}}", "window bounds")
        for key in ["ShowToolbar", "ShowSidebar", "ShowPathbar", "ShowStatusBar", "ShowTabView"]:
            check(not window[key], key)
        check(view["arrangeBy"] == "none" and view["labelOnBottom"], "automatic sorting or side labels")
        check(view["iconSize"] == size and view["textSize"] == 13, "icon or text size")
        check(view["backgroundType"] == 2, "missing picture")
        alias = Alias.from_bytes(view["backgroundImageAlias"])
        check(alias.target.posix_path == "/.background.tiff", "background alias")
        check((root / ".background.tiff").stat().st_ino == alias.target.cnid, "wrong background file")
        for name, (x, y) in locations.items():
            check(store[name]["Iloc"] == (x, y), f"wrong position for {name}")
            check(size / 2 < x < width - size / 2 and 90 + size / 2 < y < height - size / 2 - 28,
                  f"{name} overlaps the heading or window edge")
        check(layout["appX"] + size + 135 < layout["applicationsX"], "insufficient arrow space")
    print(f"Verified {width}x{height} Finder window, {size} pt icons, background and {locations}")


if __name__ == "__main__":
    if sys.argv[1] == "build":
        build(*sys.argv[2:])
    elif sys.argv[1] == "verify":
        verify(sys.argv[2])
    else:
        raise SystemExit("Expected build or verify")

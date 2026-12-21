"""Create and inspect Time Pocket's Finder window without opening Finder."""

import json
import plistlib
import subprocess
import sys
import time
from pathlib import Path

from ds_store import DSStore
from mac_alias import Alias, Bookmark

layout = json.loads(Path(__file__).with_name("layout.json").read_text())
width, height, size = layout["width"], layout["height"], layout["iconSize"]
locations = {
    "Time Pocket.app": (layout["appX"], layout["iconY"]),
    "Applications": (layout["applicationsX"], layout["iconY"]),
}


# The Finder frame includes its title bar. Allow 22 points on older releases,
# with a little bleed in the bottom margin for the 32-point bar on newer Macs.
frame_height = height + 22
bounds = f"{{{{180, 160}}, {{{width}, {frame_height}}}}}"
background = "Time Pocket.app/Contents/Resources/Install.tiff"


def write_layout(root):
    # The background is a sealed resource in the app. A separate hidden
    # picture or .VolumeIcon creates a second row when hidden files are shown.
    picture = str(root / background)
    with DSStore.open(str(root / ".DS_Store"), "w+") as store:
        store["."]["vSrn"] = ("long", 1)
        store["."]["icvl"] = (b"type", b"icnv")
        store["."]["bwsp"] = {
            "WindowBounds": bounds, "ShowStatusBar": False, "ShowToolbar": False,
            "ShowSidebar": False, "ContainerShowSidebar": False, "SidebarWidth": 180,
            "ShowTabView": False, "ShowPathbar": False, "PreviewPaneVisibility": False,
        }
        store["."]["icvp"] = {
            "viewOptionsVersion": 1, "backgroundType": 2,
            # Finder can discard the entire icon-view configuration without
            # a complete RGB fallback, even when a picture is selected.
            "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
            "backgroundImageAlias": Alias.for_file(picture).to_bytes(),
            "arrangeBy": "none", "showItemInfo": False, "labelOnBottom": True,
            "iconSize": float(size), "textSize": 13.0, "showIconPreview": False,
            "gridOffsetX": 0.0, "gridOffsetY": 0.0, "gridSpacing": 100.0,
            "scrollPositionX": 0.0, "scrollPositionY": 0.0,
        }
        store["."]["pBBk"] = Bookmark.for_file(picture)
        for name, position in locations.items():
            store[name]["Iloc"] = position


def build(image, stage):
    # Derive the background alias from this volume's file IDs, even if another
    # copy of the installer is mounted. Finder never has to run on the builder.
    writable = str(Path(image).with_name("staging.dmg"))
    subprocess.run(["hdiutil", "create", "-format", "UDRW", "-fs", "HFS+",
                    "-volname", "Time Pocket", "-srcfolder", stage, writable], check=True)
    info = subprocess.check_output(["hdiutil", "attach", "-nobrowse", "-noautoopen",
                                    "-owners", "off", "-plist", writable])
    entities = plistlib.loads(info)["system-entities"]
    device = entities[0]["dev-entry"]
    try:
        root = Path(next(e["mount-point"] for e in entities if "mount-point" in e))
        write_layout(root)
        verify(root)
    finally:
        for attempt in range(5):
            detached = subprocess.run(["hdiutil", "detach", device])
            if detached.returncode == 0:
                break
            if attempt == 4:
                detached.check_returncode()
            time.sleep(1)
    subprocess.run(["hdiutil", "convert", writable, "-format", "UDZO", "-o", image], check=True)


def check(condition, reason):
    if not condition:
        raise SystemExit(f"Invalid Finder layout: {reason}")


def verify(volume):
    root = Path(volume)
    check({p.name for p in root.iterdir() if not p.name.startswith(".")} == set(locations),
          "expected only Time Pocket and Applications")
    check(not any(p.is_file() and p.name != ".DS_Store" and p.name.startswith(".")
                  and p.suffix.lower() in {".tiff", ".icns", ".png"} for p in root.iterdir()),
          "stray artwork creates a scrollable row with hidden files enabled")
    with DSStore.open(str(root / ".DS_Store"), "r") as store:
        window, view = store["."]["bwsp"], store["."]["icvp"]
        check(store["."]["icvl"] == (b"type", b"icnv"), "expected icon view")
        check(window["WindowBounds"] == bounds, "window bounds")
        for key in ["ShowToolbar", "ShowSidebar", "ShowPathbar", "ShowStatusBar", "ShowTabView"]:
            check(not window[key], key)
        check(view["arrangeBy"] == "none" and view["labelOnBottom"], "automatic sorting or side labels")
        check(view["iconSize"] == size and view["textSize"] == 13, "icon or text size")
        check(view["backgroundType"] == 2, "missing picture")
        check(all(view.get("backgroundColor" + channel) == 1.0
                  for channel in ("Red", "Green", "Blue")), "missing Finder fallback color")
        alias = Alias.from_bytes(view["backgroundImageAlias"])
        check(alias.target.posix_path == "/" + background, "background alias")
        check((root / background).stat().st_ino == alias.target.cnid, "wrong background file")
        for name, (x, y) in locations.items():
            check(store[name]["Iloc"] == (x, y), f"wrong position for {name}")
            check(size / 2 < x < width - size / 2 and 90 + size / 2 < y < height - size / 2 - 28,
                  f"{name} overlaps the heading or window edge")
        check(layout["appX"] + size + 135 < layout["applicationsX"], "insufficient arrow space")
    print(f"Verified {width}x{frame_height} Finder window, {size} pt icons, background and {locations}")


if __name__ == "__main__":
    if sys.argv[1] == "build":
        build(*sys.argv[2:])
    elif sys.argv[1] == "verify":
        verify(sys.argv[2])
    else:
        raise SystemExit("Expected build or verify")


#!/usr/bin/env python3

"""Generate HANNAH Android and iOS launcher icons."""

from pathlib import Path
from PIL import Image
import json

ROOT = Path(__file__).resolve().parents[1]

SOURCE = ROOT / "assets" / "brand" / "hannah_master.png"

if not SOURCE.exists():
    raise SystemExit(
        "Missing assets/brand/hannah_master.png"
    )

image = Image.open(SOURCE).convert("RGBA")

side = min(image.size)

x = (image.width - side) // 2
y = (image.height - side) // 2

image = image.crop(
    (x, y, x + side, y + side)
).resize(
    (1024, 1024),
    Image.Resampling.LANCZOS
)


def save_icon(path, size):
    path.parent.mkdir(
        parents=True,
        exist_ok=True
    )

    image.resize(
        (size, size),
        Image.Resampling.LANCZOS
    ).save(
        path,
        "PNG",
        optimize=True
    )


# ANDROID

android = ROOT / "android" / "app" / "src" / "main" / "res"

densities = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}

for density, size in densities.items():

    for name in (
        "ic_launcher",
        "ic_launcher_round",
        "ic_launcher_foreground"
    ):

        save_icon(
            android / f"mipmap-{density}" / f"{name}.png",
            size
        )


adaptive_xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/hannah_icon_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
"""

adaptive = android / "mipmap-anydpi-v26"

adaptive.mkdir(
    parents=True,
    exist_ok=True
)

for filename in (
    "ic_launcher.xml",
    "ic_launcher_round.xml"
):

    (adaptive / filename).write_text(
        adaptive_xml,
        encoding="utf-8"
    )


values = android / "values" / "hannah_icon.xml"

values.parent.mkdir(
    parents=True,
    exist_ok=True
)

values.write_text(
    '<resources><color name="hannah_icon_background">#050505</color></resources>\n',
    encoding="utf-8"
)


# IOS

ios = (
    ROOT
    / "ios"
    / "Runner"
    / "Assets.xcassets"
    / "AppIcon.appiconset"
)

ios.mkdir(
    parents=True,
    exist_ok=True
)

specifications = [
    (20, "iphone", "2x"),
    (20, "iphone", "3x"),
    (29, "iphone", "2x"),
    (29, "iphone", "3x"),
    (40, "iphone", "2x"),
    (40, "iphone", "3x"),
    (60, "iphone", "2x"),
    (60, "iphone", "3x"),
    (20, "ipad", "1x"),
    (20, "ipad", "2x"),
    (29, "ipad", "1x"),
    (29, "ipad", "2x"),
    (40, "ipad", "1x"),
    (40, "ipad", "2x"),
    (76, "ipad", "1x"),
    (76, "ipad", "2x"),
    (83.5, "ipad", "2x"),
    (1024, "ios-marketing", "1x"),
]

entries = []

for logical, idiom, scale in specifications:

    factor = int(scale[0])
    pixels = int(logical * factor)

    filename = (
        f"Icon-{str(logical).replace('.5', '_5')}"
        f"-{idiom}-{scale}.png"
    )

    save_icon(
        ios / filename,
        pixels
    )

    entries.append({
        "size": f"{logical}x{logical}",
        "idiom": idiom,
        "filename": filename,
        "scale": scale
    })


contents = {
    "images": entries,
    "info": {
        "author": "xcode",
        "version": 1
    }
}

(ios / "Contents.json").write_text(
    json.dumps(contents, indent=2) + "\n",
    encoding="utf-8"
)

print(
    "Generated HANNAH Android and iOS launcher icons."
)

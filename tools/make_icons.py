#!/usr/bin/env python3
"""Draws the app icon and launch image from the wordmark, at every size the phones want.

    python3 tools/make_icons.py      (needs Pillow)
"""
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT = str(ROOT / "assets/fonts/Outfit.ttf")
IOS = ROOT / "ios/Runner/Assets.xcassets"
RES = ROOT / "android/app/src/main/res"


def block(size, word=0.80, frame=False, background=(0, 0, 0, 255), ink="white"):
    """CHOW over DOWN. `word` is how much of the width the letters take."""
    s = size * 4  # Drawn large and shrunk, for smooth edges.
    image = Image.new("RGBA", (s, s), background)
    draw = ImageDraw.Draw(image)
    font = ImageFont.truetype(FONT, 100)
    font.set_variation_by_axes([800])
    widest = max(font.getlength(w) for w in ("CHOW", "DOWN"))
    font = ImageFont.truetype(FONT, int(100 * s * word / widest))
    font.set_variation_by_axes([800])
    top, bottom = font.getbbox("H", anchor="ls")[1], 0
    height, gap = bottom - top, (bottom - top) * 0.36
    first = (s - height * 2 - gap) / 2 + height
    for word_, y in (("CHOW", first), ("DOWN", first + gap + height)):
        draw.text((s / 2, y), word_, font=font, fill=ink, anchor="ms")
    if frame:
        line = int(s * 0.025)
        draw.rectangle((0, 0, s - 1, s - 1), outline="white", width=line)
    return image.resize((size, size), Image.LANCZOS)


def save(image, path, flat=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    (image.convert("RGB") if flat else image).save(path, optimize=True)


# iOS: no transparency allowed.
icons = IOS / "AppIcon.appiconset"
for entry in json.loads((icons / "Contents.json").read_text())["images"]:
    side = float(entry["size"].split("x")[0]) * int(entry["scale"][0])
    save(block(round(side)), icons / entry["filename"], flat=True)
for scale in (1, 2, 3):
    suffix = "" if scale == 1 else f"@{scale}x"
    save(block(132 * scale, frame=True), IOS / f"LaunchImage.imageset/LaunchImage{suffix}.png")

# Android: the launcher cuts a shape from the middle two thirds of the foreground.
clear = (0, 0, 0, 0)
for name, scale in {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}.items():
    save(block(round(48 * scale)), RES / f"mipmap-{name}/ic_launcher.png")
    save(block(round(108 * scale), word=0.44, background=clear), RES / f"mipmap-{name}/ic_launcher_foreground.png")
    save(block(round(132 * scale), frame=True), RES / f"drawable-{name}/launch_logo.png")

save(block(1024), ROOT / "assets/images/icon.png", flat=True)

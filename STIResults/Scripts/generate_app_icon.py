"""Generate original My Status artwork; no SF Symbol paths or font glyphs are used.

Pillow is a development-only rasterizer. The committed PNG/SVG assets are ready for
Xcode, so neither Python nor Pillow is needed to build or run the iOS application.
From the project root, run: python3 Scripts/generate_app_icon.py
"""

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, PngImagePlugin


PROJECT = Path(__file__).resolve().parent.parent
ASSETS = PROJECT / "STIResults" / "Assets.xcassets"
SIZE = 1024
SCALE = 2

# One geometry definition drives both the intro's vector and every Home Screen
# variant. The faceted lozenge and open orbit are original project artwork.
FACETS = [
    ([(128, 62), (128, 194), (79, 128)], "#99EBD9"),
    ([(128, 62), (177, 128), (128, 194)], "#4EBDA5"),
    ([(128, 62), (177, 128), (128, 130)], "#CBFFF0"),
]
ARC_START, ARC_END = -25, 265
ORBIT = [
    (128 + 92 * math.cos(math.radians(degrees)),
     128 + 92 * math.sin(math.radians(degrees)))
    for degrees in range(ARC_START, ARC_END + 1)
]
DOT = (128 + 92 * math.cos(math.radians(310)),
       128 + 92 * math.sin(math.radians(310)))
ORBIT_COLOR = "#64CBB5"


def rgb(hex_color):
    return tuple(bytes.fromhex(hex_color.removeprefix("#")))


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")


def write_vector():
    """Xcode reads this SVG as a scalable named image for the intro."""
    directory = ASSETS / "StatusEmblem.imageset"
    directory.mkdir(parents=True, exist_ok=True)
    points = " ".join(f"{x:.3f},{y:.3f}" for x, y in ORBIT)
    facets = "\n".join(
        f'  <polygon points="{" ".join(f"{x},{y}" for x, y in vertices)}" fill="{color}"/>'
        for vertices, color in FACETS
    )
    end_caps = "\n".join(
        f'  <circle cx="{x:.3f}" cy="{y:.3f}" r="4" fill="{ORBIT_COLOR}"/>'
        for x, y in (ORBIT[0], ORBIT[-1])
    )
    svg = (
        '<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">\n'
        '  <!-- Original project emblem; shared geometry with the generated app icons. -->\n'
        f'  <polyline points="{points}" fill="none" stroke="{ORBIT_COLOR}" '
        'stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>\n'
        f'{end_caps}\n'
        f'  <circle cx="{DOT[0]:.3f}" cy="{DOT[1]:.3f}" r="10" fill="#CBFFF0"/>\n'
        f'{facets}\n'
        '</svg>\n'
    )
    (directory / "StatusEmblem.svg").write_text(svg, encoding="utf-8")
    write_json(directory / "Contents.json", {
        "images": [{"filename": "StatusEmblem.svg", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": True},
    })


def make_icon(dark=False, tinted=False):
    """Draw a full-bleed, opaque tile. iOS applies the final corner mask itself."""
    low = (6, 16, 28) if dark else (8, 23, 41)
    high = (8, 36, 43) if dark else (15, 48, 64)
    # Compute the navy/teal background at output resolution, then draw antialiased
    # geometry on a larger surface. There are no loaded source bitmaps to modify.
    background = Image.new("RGB", (SIZE, SIZE))
    pixels = []
    for y in range(SIZE):
        for x in range(SIZE):
            blend = (x + y) / (2 * (SIZE - 1))
            radius = math.hypot(x / SIZE - 0.5, y / SIZE - 0.46)
            glow = max(0, 1 - radius / 0.67) ** 2
            color = [round(a + (b - a) * blend + g * glow)
                     for a, b, g in zip(low, high, (0, 18, 13))]
            pixels.append(tuple(color))
    background.putdata(pixels)
    image = background.resize((SIZE * SCALE, SIZE * SCALE), Image.Resampling.BICUBIC)
    draw = ImageDraw.Draw(image)
    unit = SIZE * SCALE / 1024

    # The softly lit disc and restrained rim echo the intro's existing circular
    # badge; the square image remains opaque and unmasked for the asset compiler.
    draw.ellipse((166 * unit, 166 * unit, 858 * unit, 858 * unit),
                 fill=(22, 57, 68) if not dark else (12, 37, 44),
                 outline=(54, 97, 106) if not dark else (35, 73, 80),
                 width=round(3 * unit))

    # Map the exact 256-unit SVG geometry into a centered 560-point icon region.
    factor = 560 / 256
    offset = (1024 - 560) / 2

    def point(value):
        return ((offset + value[0] * factor) * unit,
                (offset + value[1] * factor) * unit)

    def circle(center, radius, fill):
        cx, cy = point(center)
        r = radius * factor * unit
        draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=rgb(fill))

    # Rasterize the circle analytically rather than joining hundreds of tiny
    # segments, which can leave seam pixels at small Home Screen display sizes.
    # Pillow draws the stroke inward; expand the bounds by half its width so the
    # arc's centerline stays on the SVG's 92-unit radius and meets its round caps.
    draw.arc((*point((32, 32)), *point((224, 224))),
             start=ARC_START, end=ARC_END, fill=rgb(ORBIT_COLOR),
             width=round(8 * factor * unit))
    for end in (ORBIT[0], ORBIT[-1]):
        circle(end, 4, ORBIT_COLOR)
    circle(DOT, 10, "#CBFFF0")
    for vertices, color in FACETS:
        draw.polygon([point(p) for p in vertices], fill=rgb(color))

    image = image.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    if tinted:
        # An opaque grayscale master lets iOS apply the user's Home Screen tint
        # while preserving the same silhouette and contrast hierarchy.
        image = image.convert("L").convert("RGB")
    return image


def main():
    write_vector()
    directory = ASSETS / "AppIcon.appiconset"
    directory.mkdir(parents=True, exist_ok=True)
    entries = []
    for appearance, filename in [
        (None, "AppIcon.png"),
        ("dark", "AppIcon-Dark.png"),
        ("tinted", "AppIcon-Tinted.png"),
    ]:
        metadata = PngImagePlugin.PngInfo()
        metadata.add(b"sRGB", b"\0")  # Declare the RGB artwork's intended color space.
        make_icon(dark=appearance == "dark", tinted=appearance == "tinted").save(
            directory / filename, format="PNG", pnginfo=metadata
        )
        entry = {"filename": filename, "idiom": "universal",
                 "platform": "ios", "size": "1024x1024"}
        if appearance:
            entry["appearances"] = [{"appearance": "luminosity", "value": appearance}]
        entries.append(entry)
    write_json(directory / "Contents.json", {
        "images": entries, "info": {"author": "xcode", "version": 1},
    })
    print("Generated shared original emblem and default/dark/tinted app icons.")


if __name__ == "__main__":
    main()

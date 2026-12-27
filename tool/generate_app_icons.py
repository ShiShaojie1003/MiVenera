"""Generate VeneraMi launcher icons from the supplied app icon artwork.

Usage:
    python tool/generate_app_icons.py path/to/icon.png

Requires Pillow. The source artwork should be a square image; it is clipped to
a rounded square for legacy icons and centred inside the adaptive foreground
safe zone.
"""

import io
import os
import struct
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
ASSETS = os.path.join(ROOT, "assets")

MASTER_SIZE = 1024
ICON_BACKGROUND = "#FDFDFD"
ADAPTIVE_SCALE = 0.82
LEGACY_RADIUS = 0.17
CARD_CROP_MARGIN = 0.028
SS = 4


def rounded_mask(size, radius):
    mask = Image.new("L", (size * SS, size * SS), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size * SS - 1, size * SS - 1),
        radius=int(round(radius * SS)),
        fill=255,
    )
    return mask.resize((size, size), Image.LANCZOS)


def make_master(source):
    margin = int(round(source.width * CARD_CROP_MARGIN))
    card = source.crop(
        (margin, margin, source.width - margin, source.height - margin)
    ).convert("RGBA")
    card = card.resize((MASTER_SIZE, MASTER_SIZE), Image.LANCZOS)
    canvas = Image.new("RGBA", (MASTER_SIZE, MASTER_SIZE), (0, 0, 0, 0))
    canvas.paste(card, (0, 0), rounded_mask(MASTER_SIZE, MASTER_SIZE * LEGACY_RADIUS))
    return canvas


def make_foreground(master, size):
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    inner = max(1, int(round(size * ADAPTIVE_SCALE)))
    art = master.resize((inner, inner), Image.LANCZOS)
    offset = (size - inner) // 2
    canvas.alpha_composite(art, (offset, offset))
    return canvas


def save_ico(path, images):
    frames = []
    for image in images:
        buffer = io.BytesIO()
        image.save(buffer, format="PNG")
        frames.append((image, buffer.getvalue()))
    header = struct.pack("<HHH", 0, 1, len(frames))
    offset = 6 + 16 * len(frames)
    entries = b""
    data = b""
    for image, png in frames:
        width = 0 if image.width >= 256 else image.width
        height = 0 if image.height >= 256 else image.height
        entries += struct.pack(
            "<BBBBHHII", width, height, 0, 0, 1, 32, len(png), offset
        )
        offset += len(png)
        data += png
    with open(path, "wb") as handle:
        handle.write(header + entries + data)


def main():
    if len(sys.argv) != 2:
        raise SystemExit("usage: generate_app_icons.py path/to/icon.png")
    source_path = os.path.abspath(sys.argv[1])
    source = Image.open(source_path).convert("RGBA")
    if source.width != source.height:
        raise SystemExit("source icon must be square")

    master = make_master(source)
    master.save(os.path.join(ASSETS, "app_icon.png"))
    foreground = make_foreground(master, MASTER_SIZE)
    foreground.save(os.path.join(ASSETS, "app_icon_foreground.png"))
    save_ico(
        os.path.join(ASSETS, "app_icon.ico"),
        [master.resize((n, n), Image.LANCZOS) for n in (16, 24, 32, 48, 64, 128, 256)],
    )

    densities = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    for name, multiplier in densities.items():
        legacy_size = int(round(48 * multiplier))
        legacy = master.resize((legacy_size, legacy_size), Image.LANCZOS)
        legacy.save(os.path.join(RES, f"mipmap-{name}", "ic_launcher.png"))

        foreground_size = int(round(108 * multiplier))
        adaptive = make_foreground(master, foreground_size)
        adaptive.save(os.path.join(RES, f"mipmap-{name}", "ic_launcher_foreground.png"))
        adaptive.save(os.path.join(RES, f"drawable-{name}", "ic_launcher_foreground.png"))
        Image.new(
            "RGBA", (foreground_size, foreground_size), ICON_BACKGROUND
        ).save(os.path.join(RES, f"mipmap-{name}", "ic_launcher_background.png"))
    print(
        f"generated VeneraMi icons from {source_path}: "
        f"{len(densities)} Android densities, ico and master assets"
    )


if __name__ == "__main__":
    main()

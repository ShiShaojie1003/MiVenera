"""Re-center and add breathing room to the default Android launcher icon.

The stock `assets/app_icon*.png` sources bleed to the edges of their canvas:
  * `app_icon.png` (legacy) fills the whole square, and
  * `app_icon_foreground.png` (adaptive foreground) has its white card at 82%
    of the 108dp canvas, so the launcher mask crops the card and the book logo
    sits almost tangent to the mask.
Other presets (`flat`, `mono`, `illust`, `orig`) already sit well inside the
safe zone and are intentionally not touched here.

This script derives padded, centered Android-only resources from the source
art without modifying the sources:
  * legacy `mipmap-<density>/ic_launcher.png`: rounded card occupies ~78% of
    the canvas (integer, equal transparent margins on all four sides).
  * adaptive `drawable-<density>/ic_launcher_foreground.png` and its duplicate
    `mipmap-<density>/ic_launcher_foreground.png`: white card is scaled to
    <= 66dp (the 66dp adaptive safe zone) and centered on the 108dp canvas;
    background stays full-bleed (#FDFDFD from `values/colors.xml`).
    The visible mask shows the central 72dp, where the book logo then spans
    ~49dp (~69% of the visible width) with equal left/right and top/bottom
    margins.

Requires Pillow and numpy (the workspace toolchain Python has both). Run from
the repo root:
    python tools/gen_default_launcher_icons.py

Note: `flutter_launcher_icons` (configured in pubspec.yaml) regenerates the
mipmap resources from `assets/app_icon*.png`; re-running it would overwrite
these padded outputs unless the source assets are updated the same way.
"""
import os

import numpy as np
from PIL import Image

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(REPO, "android", "app", "src", "main", "res")

# density -> (full legacy canvas px, icon-card px)  (legacy icon = 48dp at mdpi)
LEGACY = {
    "mdpi": (48, 38),     # 5px margins, 79.2% of canvas
    "hdpi": (72, 56),     # 8px margins, 77.8%
    "xhdpi": (96, 76),    # 10px margins, 79.2%
    "xxhdpi": (144, 112), # 16px margins, 77.8%
    "xxxhdpi": (192, 150),# 21px margins, 78.1%
}

# density -> (full 108dp canvas px, foreground card px). Card stays <= 66dp.
FOREGROUND = {
    "mdpi": (108, 64),    # 64.0dp, 22px margins each side
    "hdpi": (162, 98),    # 65.3dp, 32px margins
    "xhdpi": (216, 130),  # 65.0dp, 43px margins
    "xxhdpi": (324, 196), # 65.3dp, 64px margins
    "xxxhdpi": (432, 260),# 65.0dp, 86px margins
}


def alpha_bbox(im):
    bbox = im.getchannel("A").getbbox()
    if bbox is None:
        raise ValueError("source image is fully transparent")
    return bbox


def resize_premultiplied(im, size):
    """High-quality LANCZOS resize in premultiplied-alpha space (no dark fringe)."""
    arr = np.asarray(im.convert("RGBA"), dtype=np.float32) / 255.0
    arr[..., :3] *= arr[..., 3:4]
    resized = np.stack(
        [
            np.asarray(
                Image.fromarray(np.ascontiguousarray(arr[..., i])).resize(
                    size, Image.LANCZOS
                )
            )
            for i in range(4)
        ],
        axis=2,
    )
    alpha = np.clip(resized[..., 3:4], 0.0, 1.0)
    rgb = np.where(alpha > 1e-6, resized[..., :3] / np.maximum(alpha, 1e-6), 0.0)
    out = np.concatenate([np.clip(rgb, 0.0, 1.0), alpha], axis=2)
    return Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA")


def fit_centered(src_path, canvas_px, content_px):
    """Crop source to its alpha bbox, scale to `content_px` square, center."""
    src = Image.open(src_path).convert("RGBA")
    bbox = alpha_bbox(src)
    content = src.crop(bbox)
    if content.size[0] != content.size[1]:
        raise ValueError(f"expected square source content, got {content.size}")
    if (canvas_px - content_px) % 2 != 0:
        raise ValueError("canvas - content must be even for equal margins")
    scaled = resize_premultiplied(content, (content_px, content_px))
    canvas = Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
    margin = (canvas_px - content_px) // 2
    canvas.paste(scaled, (margin, margin))
    return canvas, bbox, margin


def main():
    legacy_src = os.path.join(REPO, "assets", "app_icon.png")
    fg_src = os.path.join(REPO, "assets", "app_icon_foreground.png")

    for dpi, (canvas_px, content_px) in LEGACY.items():
        out = os.path.join(RES, f"mipmap-{dpi}", "ic_launcher.png")
        icon, bbox, margin = fit_centered(legacy_src, canvas_px, content_px)
        icon.save(out, optimize=True)
        print(
            f"legacy  mipmap-{dpi}/ic_launcher.png "
            f"{canvas_px}x{canvas_px}, content {content_px}px, margin {margin}px "
            f"(src bbox {bbox})"
        )

    for dpi, (canvas_px, content_px) in FOREGROUND.items():
        fg, bbox, margin = fit_centered(fg_src, canvas_px, content_px)
        outs = [
            os.path.join(RES, f"drawable-{dpi}", "ic_launcher_foreground.png"),
            os.path.join(RES, f"mipmap-{dpi}", "ic_launcher_foreground.png"),
        ]
        for out in outs:
            fg.save(out, optimize=True)
        print(
            f"fg      drawable/mipmap-{dpi}/ic_launcher_foreground.png "
            f"{canvas_px}x{canvas_px}, card {content_px}px "
            f"({content_px / canvas_px * 108:.2f}dp of 108dp), "
            f"margin {margin}px (src bbox {bbox})"
        )


if __name__ == "__main__":
    main()

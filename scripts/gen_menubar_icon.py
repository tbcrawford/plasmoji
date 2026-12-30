#!/usr/bin/env python3
"""Generate the macOS menu-bar template icon from the app icon.

Apple menu-bar icons are template images: a monochrome silhouette whose
alpha channel is the shape. macOS tints it to match the menu bar (black
on light, white on dark, inverted when the menu is open), so one asset
serves both appearances. We take the droplet silhouette from
assets/icon-1024.png and cut a small highlight notch so it still reads
as a drop at 18pt.
"""
from PIL import Image, ImageChops, ImageDraw, ImageFilter

SRC = "assets/icon-1024.png"
SIZES = {"assets/menubar-drop.png": 18, "assets/menubar-drop@2x.png": 36}


def droplet_mask() -> Image.Image:
    alpha = Image.open(SRC).convert("RGBA").split()[3]
    mask = (
        alpha.point(lambda a: 255 if a > 96 else 0)
        .filter(ImageFilter.GaussianBlur(6))
        .point(lambda a: 255 if a > 128 else 0)
    )
    mask = mask.crop(mask.getbbox())
    side = max(mask.size)
    canvas = Image.new("L", (side, side), 0)
    canvas.paste(mask, ((side - mask.size[0]) // 2, (side - mask.size[1]) // 2))
    w, h = canvas.size
    highlight = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(highlight).ellipse(
        [w * 0.30, h * 0.42, w * 0.44, h * 0.62], fill=255
    )
    highlight = highlight.rotate(
        18, resample=Image.BILINEAR, center=(w * 0.37, h * 0.52)
    ).filter(ImageFilter.GaussianBlur(w * 0.012))
    return ImageChops.subtract(canvas, highlight)


def main() -> None:
    mask = droplet_mask()
    for path, size in SIZES.items():
        icon = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        icon.putalpha(mask.resize((size, size), Image.LANCZOS))
        icon.save(path)
        print(f"wrote {path} ({size}x{size})")


if __name__ == "__main__":
    main()

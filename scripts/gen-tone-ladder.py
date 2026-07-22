#!/usr/bin/env python3
"""Render one artwork at several saturation levels as a single labelled composite.

You cannot judge a colour-prep setting by looking at one image on an unfamiliar panel —
there is nothing to compare it to. So put the SAME work on screen four times at four
saturation multipliers and let the eye pick.

Why this matters: practitioners measuring ACeP/Spectra panels say quantisation whitewashes
colour and recommend 1.6-3x saturation. But those pipelines dither to a 6-7 colour palette
themselves, while Gallery 3 halftones internally — so their number may be far too hot for
us. build-gallery.py currently ships SATURATION = 1.28, which is a guess.

Two composites, because the answer probably differs by material:
  * a PHOTOGRAPHIC oil painting (Vermeer) — the panel's hard case, skin tones and glazes
  * a FLAT woodblock print (Hokusai)      — the panel's easy case, flat inks

Whichever quadrant reads best, put that number in build-gallery.py's SATURATION and rebuild
(the download cache makes a rebuild cheap).

    python3 scripts/gen-tone-ladder.py
"""
from __future__ import annotations

import argparse
import os
import sys

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

PANEL = (954, 1696)
LEVELS = [1.00, 1.28, 1.60, 2.00]
GAMMA = 1.12

SUBJECTS = [
    ("vermeer", "1665-girl-with-a-pearl-earring", "Vermeer - oil, skin tones (the panel's hard case)"),
    ("hokusai", "tsunami-by-hokusai-19th-century", "Hokusai - woodblock, flat inks (the panel's easy case)"),
]


def prep(im: Image.Image, sat: float) -> Image.Image:
    lut = [round(255 * ((i / 255) ** (1 / GAMMA))) for i in range(256)] * 3
    im = im.point(lut)
    im = ImageEnhance.Contrast(im).enhance(1.06)
    return ImageEnhance.Color(im).enhance(sat)


def font(size: int):
    try:
        return ImageFont.load_default(size=size)      # Pillow >= 10.1
    except TypeError:
        return ImageFont.load_default()


def fill_crop(im: Image.Image, size: tuple[int, int], focus_y: float = 0.42) -> Image.Image:
    """Centre-crop to the cell's aspect and fill it. A full painting shrunk into a quadrant
    is mostly white margin and tells you nothing about skin tone or gradient."""
    tw, th = size
    scale = max(tw / im.width, th / im.height)
    im = im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))),
                   Image.LANCZOS)
    left = (im.width - tw) // 2
    top = max(0, min(im.height - th, round(im.height * focus_y - th / 2)))
    return im.crop((left, top, left + tw, top + th))


def build(src_path: str, caption: str, out: str) -> None:
    with Image.open(src_path) as raw:
        src = raw.convert("RGB")

    W, H = PANEL
    header = 92
    lab = 30
    qw, qh = W // 2, (H - header) // 2
    canvas = Image.new("RGB", PANEL, "white")
    d = ImageDraw.Draw(canvas)
    d.text((14, 10), "SATURATION LADDER", fill="black", font=font(28))
    d.text((14, 44), caption, fill="black", font=font(18))
    d.text((14, 68), "same crop, same gamma - pick the one that looks right",
           fill="#555", font=font(16))

    for i, sat in enumerate(LEVELS):
        cell = fill_crop(src, (qw - 6, qh - lab - 6))
        cell = cell.filter(ImageFilter.UnsharpMask(radius=1.2, percent=58, threshold=3))
        cell = prep(cell, sat)

        cx = (i % 2) * qw
        cy = header + (i // 2) * qh
        canvas.paste(cell, (cx + 3, cy + lab))
        label = f"x{sat:.2f}" + ("   <- current" if abs(sat - 1.28) < 1e-6 else "")
        d.text((cx + 8, cy + 4), label, fill="#c4341f", font=font(22))
        d.rectangle([cx + 2, cy, cx + qw - 3, cy + qh - 3], outline="#bbb")

    canvas.save(out, "PNG", optimize=True)
    print(f">> {out}")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", default=".art-cache")
    ap.add_argument("--outdir", default="playground/assets")
    args = ap.parse_args()

    missing = []
    for name, slug, caption in SUBJECTS:
        src = os.path.join(args.cache, f"{slug}.img")
        if not os.path.exists(src):
            missing.append(src)
            continue
        build(src, caption, os.path.join(args.outdir, f"tone-{name}.png"))
    if missing:
        print("!! missing cached sources (run build-gallery.py first):", file=sys.stderr)
        for m in missing:
            print("   " + m, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

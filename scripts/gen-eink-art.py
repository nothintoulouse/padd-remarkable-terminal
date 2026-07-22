#!/usr/bin/env python3
"""Generate art designed FOR this panel, and merge it into the gallery manifest.

Everything else in the gallery is a photograph of something made for paper. These pieces
are made for E Ink Gallery 3 specifically, using what the battery taught us:

  * Flat colour fields with hard edges — the panel's strongest mark.
  * A palette that stays inside CMYW. Warm hues (red/orange/yellow) land close to intent;
    saturated cyan/blue/violet desaturate and darken, so they appear only as accents.
  * Where a gradient is unavoidable, ATKINSON dithering (Bill Atkinson's, from the
    original Macintosh) rather than a smooth ramp: it only propagates 6/8 of the error,
    so it clips to clean black and white and holds its texture under partial refresh.
    Ordered/Bayer would also be refresh-stable; Floyd-Steinberg would not.
  * Mid-to-high key. A darker white point eats low-key art.

Deterministic: fixed seeds, so a rebuild reproduces the same pieces exactly.

Run AFTER build-gallery.py — it merges into the existing gallery.json rather than
replacing it.

    python3 scripts/gen-eink-art.py
"""
from __future__ import annotations

import argparse
import json
import math
import os
import random
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from eink_score import score_image, verdict  # noqa: E402

PORTRAIT = (954, 1696)
LANDSCAPE = (1696, 954)

# CMYW-safe palette. Warm end is faithful; the blue is deliberately dark and unsaturated
# because a bright saturated blue is the panel's single worst case.
PAPER = (250, 248, 242)
INK = (18, 16, 15)
RED = (196, 52, 31)
ORANGE = (224, 122, 31)
YELLOW = (232, 194, 30)
TEAL = (46, 110, 107)
BLUE = (31, 58, 115)
WARM = (232, 214, 186)
GREY = (140, 136, 128)


# --------------------------------------------------------------------------- dither
def atkinson(img: Image.Image, levels: int = 2) -> Image.Image:
    """Atkinson dither on luminance. Propagates 6/8 of the error, so highlights and
    shadows clip clean — which is what keeps it stable on e-ink."""
    g = img.convert("L")
    w, h = g.size
    px = [[float(v) for v in row] for row in
          [list(g.crop((0, y, w, y + 1)).getdata()) for y in range(h)]]
    step = 255 / (levels - 1)
    for y in range(h):
        for x in range(w):
            old = px[y][x]
            new = round(old / step) * step
            px[y][x] = new
            err = (old - new) / 8.0
            for dx, dy in ((1, 0), (2, 0), (-1, 1), (0, 1), (1, 1), (0, 2)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h:
                    px[ny][nx] += err
    out = Image.new("L", (w, h))
    out.putdata([int(max(0, min(255, v))) for row in px for v in row])
    return out.convert("RGB")


def vgrad(size, top, bottom) -> Image.Image:
    w, h = size
    im = Image.new("RGB", size)
    d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / (h - 1)
        d.line([(0, y), (w, y)], fill=tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return im


def tint(mask: Image.Image, dark, light) -> Image.Image:
    """Recolour a dithered black/white mask into two palette colours."""
    m = mask.convert("L").point(lambda v: 255 if v > 127 else 0)
    out = Image.new("RGB", mask.size, dark)
    out.paste(Image.new("RGB", mask.size, light), (0, 0), m)
    return out


# --------------------------------------------------------------------------- pieces
def martian_chronicles(size) -> Image.Image:
    """The brief, literally: warm, flat, optimistic, retro-futurist. A dithered sky so the
    gradient survives; everything else is a hard-edged flat field."""
    w, h = size
    im = Image.new("RGB", size, PAPER)
    d = ImageDraw.Draw(im)

    horizon = int(h * 0.66)
    sky = vgrad((w, horizon), (250, 236, 214), (200, 96, 44))
    im.paste(tint(atkinson(sky, 2), (188, 78, 36), (252, 238, 216)), (0, 0))

    # Sit the disc mostly ABOVE the horizon: the ground is painted over it later, so a
    # low sun loses the flat bands that make it read as a print rather than a circle.
    sun_r = int(min(w, h) * 0.19)
    cx, cy = int(w * 0.5), int(horizon - sun_r * 0.62)

    # Build the sun on its own layer and composite through a circular mask, so the flat
    # bands are clipped to the disc instead of overhanging its edges.
    sun = Image.new("RGB", (sun_r * 2 + 4, sun_r * 2 + 4), RED)
    sd = ImageDraw.Draw(sun)
    for i in range(6):
        y = int(sun_r * 2 * (0.20 + i * 0.11))
        sd.rectangle([0, y, sun.width, y + max(4, sun_r // 20)], fill=ORANGE)
    mask = Image.new("L", sun.size, 0)
    ImageDraw.Draw(mask).ellipse([2, 2, sun.width - 2, sun.height - 2], fill=255)
    im.paste(sun, (cx - sun_r - 2, cy - sun_r - 2), mask)

    for i, (mr, mx, my) in enumerate([(int(sun_r * 0.30), int(w * 0.20), int(h * 0.16)),
                                      (int(sun_r * 0.18), int(w * 0.79), int(h * 0.10))]):
        d.ellipse([mx - mr, my - mr, mx + mr, my + mr], fill=WARM, outline=INK, width=3)

    d.rectangle([0, horizon, w, h], fill=(212, 150, 96))   # ground
    for i, frac in enumerate((0.10, 0.34, 0.62)):          # dune bands
        yy = horizon + int((h - horizon) * frac)
        d.chord([-w * 0.3, yy - int(h * 0.10), w * 1.3, yy + int(h * 0.16)], 180, 360,
                fill=(196 - i * 22, 128 - i * 18, 78 - i * 12))

    bx, by = int(w * 0.72), horizon + int((h - horizon) * 0.20)   # rocket
    bw, bh = max(10, int(w * 0.035)), int(h * 0.22)
    d.polygon([(bx, by - bh), (bx - bw, by - bh * 0.45), (bx - bw, by), (bx + bw, by),
               (bx + bw, by - bh * 0.45)], fill=INK)
    d.polygon([(bx - bw, by), (bx - bw * 2.1, by + bh * 0.16), (bx - bw * 0.2, by)], fill=INK)
    d.polygon([(bx + bw, by), (bx + bw * 2.1, by + bh * 0.16), (bx + bw * 0.2, by)], fill=INK)
    d.ellipse([bx - bw * 0.45, by - bh * 0.72, bx + bw * 0.45, by - bh * 0.52], fill=YELLOW)
    return im


def truchet(size, seed=7) -> Image.Image:
    """Smith-Truchet quarter-arc tiles: two colours, pure curvature, no gradient anywhere."""
    rnd = random.Random(seed)
    w, h = size
    im = Image.new("RGB", size, PAPER)
    d = ImageDraw.Draw(im)
    t = 106
    for gy in range(0, h + t, t):
        for gx in range(0, w + t, t):
            col = INK if rnd.random() < 0.52 else TEAL
            lw = 15
            if rnd.random() < 0.5:
                d.arc([gx - t // 2, gy - t // 2, gx + t // 2, gy + t // 2], 0, 90, fill=col, width=lw)
                d.arc([gx + t // 2, gy + t // 2, gx + t * 3 // 2, gy + t * 3 // 2], 180, 270, fill=col, width=lw)
            else:
                d.arc([gx + t // 2, gy - t // 2, gx + t * 3 // 2, gy + t // 2], 90, 180, fill=col, width=lw)
                d.arc([gx - t // 2, gy + t // 2, gx + t // 2, gy + t * 3 // 2], 270, 360, fill=col, width=lw)
    return im


def moire(size) -> Image.Image:
    """Concentric rings at a pitch near the panel's resolution limit. Deliberately courts
    the moire the dpi-lines test measures — an artefact used as a material."""
    w, h = size
    im = Image.new("RGB", size, PAPER)
    d = ImageDraw.Draw(im)
    for cx, cy, col in ((int(w * 0.36), int(h * 0.40), INK),
                        (int(w * 0.64), int(h * 0.60), RED)):
        r = 6
        while r < max(w, h) * 1.25:
            d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=col, width=3)
            r += 9
    return im


def voronoi(size, seed=11) -> Image.Image:
    """Flat colour cells, hard boundaries — the panel's ideal mark, generated."""
    rnd = random.Random(seed)
    w, h = size
    pal = [RED, ORANGE, YELLOW, WARM, TEAL, PAPER, GREY, INK]
    pts = [(rnd.randrange(w), rnd.randrange(h), pal[rnd.randrange(len(pal))]) for _ in range(26)]
    step = 3                                     # coarse cells, then no resampling needed
    im = Image.new("RGB", size)
    d = ImageDraw.Draw(im)
    for y in range(0, h, step):
        for x in range(0, w, step):
            best, bc = 1e18, PAPER
            for px, py, c in pts:
                dd = (px - x) ** 2 + (py - y) ** 2
                if dd < best:
                    best, bc = dd, c
            d.rectangle([x, y, x + step, y + step], fill=bc)
    return im


def bauhaus(size, seed=3) -> Image.Image:
    """Recursive splits filled with primaries — a Mondrian that is also a gamut test."""
    rnd = random.Random(seed)
    im = Image.new("RGB", size, PAPER)
    d = ImageDraw.Draw(im)
    pal = [RED, YELLOW, BLUE, PAPER, PAPER, INK]

    def split(x0, y0, x1, y1, depth):
        if depth == 0 or (x1 - x0) < 90 or (y1 - y0) < 90:
            d.rectangle([x0, y0, x1, y1], fill=pal[rnd.randrange(len(pal))], outline=INK, width=7)
            return
        if (x1 - x0) > (y1 - y0):
            m = rnd.randint(x0 + 60, x1 - 60)
            split(x0, y0, m, y1, depth - 1); split(m, y0, x1, y1, depth - 1)
        else:
            m = rnd.randint(y0 + 60, y1 - 60)
            split(x0, y0, x1, m, depth - 1); split(x0, m, x1, y1, depth - 1)

    split(0, 0, size[0], size[1], 5)
    return im


def interference(size) -> Image.Image:
    """Contours of two point sources. Pure line art: the strongest thing 264 PPI can show."""
    w, h = size
    im = Image.new("RGB", size, PAPER)
    px = im.load()
    a = (w * 0.34, h * 0.42)
    b = (w * 0.66, h * 0.58)
    for y in range(h):
        for x in range(w):
            d1 = math.hypot(x - a[0], y - a[1])
            d2 = math.hypot(x - b[0], y - b[1])
            v = math.sin(d1 / 7.0) + math.sin(d2 / 7.0)
            if abs(v) < 0.11:
                px[x, y] = INK
            elif v > 1.86:
                px[x, y] = ORANGE
    return im


def cmyw_card(size) -> Image.Image:
    """A test card, composed as a poster. Useful and, arguably, a still life."""
    w, h = size
    im = Image.new("RGB", size, PAPER)
    d = ImageDraw.Draw(im)
    bars = [INK, RED, ORANGE, YELLOW, TEAL, BLUE, GREY, PAPER]
    bw = w // len(bars)
    for i, c in enumerate(bars):
        d.rectangle([i * bw, 0, (i + 1) * bw, int(h * 0.42)], fill=c)
    ramp = vgrad((w, int(h * 0.24)), (0, 0, 0), (255, 255, 255))
    im.paste(atkinson(ramp.rotate(0), 2), (0, int(h * 0.44)))
    for i in range(16):
        v = round(255 * i / 15)
        d.rectangle([i * w // 16, int(h * 0.70), (i + 1) * w // 16, int(h * 0.86)], fill=(v, v, v))
    d.text((16, int(h * 0.90)), "CMYW · 16 STEPS · ATKINSON", fill=INK)
    return im


PIECES = [
    ("martian-dusk", "Martian Dusk", martian_chronicles,
     "The brief, taken literally. Dithered sky, flat everything else."),
    ("truchet", "Truchet Field", truchet, "Two inks, pure curvature, no gradient."),
    ("moire-rings", "Moiré Rings", moire, "Courts the panel's resolution limit on purpose."),
    ("voronoi", "Voronoi Fields", voronoi, "Flat cells, hard boundaries: the ideal e-ink mark."),
    ("bauhaus", "Bauhaus Split", bauhaus, "A Mondrian that doubles as a gamut test."),
    ("interference", "Interference", interference, "Line art from two point sources."),
    ("cmyw-card", "CMYW Card", cmyw_card, "A test card, composed as a poster."),
]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--outdir", default="playground/assets/art")
    ap.add_argument("--manifest", default="playground/assets/gallery.json")
    args = ap.parse_args()
    os.makedirs(args.outdir, exist_ok=True)

    works = []
    for slug, title, fn, note in PIECES:
        variants = {}
        for name, box in (("portrait", PORTRAIT), ("landscape", LANDSCAPE)):
            im = fn(box)
            f = f"art-gen-{slug}-{name[0]}.png"
            im.save(os.path.join(args.outdir, f), "PNG", optimize=True)
            variants[name] = {"file": f, "w": im.width, "h": im.height}
            if name == "portrait":
                # thumb for the room grid, same contract as build-gallery.py
                t = im.copy()
                t.thumbnail((320, 320), Image.LANCZOS)
                tf = f"art-gen-{slug}-t.jpg"
                t.save(os.path.join(args.outdir, tf), "JPEG", quality=82, optimize=True)
                variants["thumb"] = {"file": tf, "w": t.width, "h": t.height}
        probe = os.path.join(args.outdir, variants["portrait"]["file"])
        sc = score_image(probe)
        size = sum(os.path.getsize(os.path.join(args.outdir, v["file"])) for v in variants.values())
        works.append(dict(
            id=f"gen-{slug}", collection="made-for-eink", title=title,
            artist="Generated for this panel", date="2026",
            license="CC0 (generated)", credit="scripts/gen-eink-art.py",
            source="scripts/gen-eink-art.py", curated=True,
            native=f"{PORTRAIT[0]}x{PORTRAIT[1]}", variants=variants,
            score=sc, verdict=note + " — " + verdict(sc), bytes=size,
        ))
        print(f"   [{sc['score']:.3f}] {title:18s} {size/1e6:5.1f}MB  {verdict(sc)}")

    col = {"id": "made-for-eink", "name": "Made for E-Ink",
           "why": "Not photographs of paper. Generated against this panel's real limits: "
                  "flat CMYW-safe fields, hard edges, Atkinson dithering where a gradient "
                  "is unavoidable, mid-to-high key.",
           "count": len(works)}

    man = {}
    if os.path.exists(args.manifest):
        try:
            man = json.load(open(args.manifest))
        except Exception as e:  # noqa: BLE001 - a corrupt manifest shouldn't lose this run
            print(f"!! unreadable manifest ({e}); starting fresh", file=sys.stderr)
            man = {}

    # Tolerate the v1 manifest shape (no `collections`, works lacked `collection`).
    man.setdefault("panel", {"portrait": list(PORTRAIT), "landscape": list(LANDSCAPE), "dpr": 1})
    man.setdefault("collections", [])
    man.setdefault("works", [])

    man["collections"] = [c for c in man["collections"] if c.get("id") != "made-for-eink"] + [col]
    man["works"] = [w for w in man["works"] if w.get("collection") != "made-for-eink"] + works
    man.setdefault("stats", {})
    man["stats"]["works"] = len(man["works"])
    man["stats"]["bytes"] = sum(w.get("bytes", 0) for w in man["works"])
    with open(args.manifest, "w") as f:
        json.dump(man, f, indent=1)

    print(f">> {len(works)} generated pieces merged into {args.manifest} "
          f"({man['stats']['works']} works total)")
    return 0


if __name__ == "__main__":
    sys.exit(main())

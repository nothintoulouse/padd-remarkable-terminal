#!/usr/bin/env python3
"""Render the gallery as GRAYSCALE sleep-screen wallpapers.

Device-verified (2026-07-09): the stock asset `/usr/share/remarkable/suspended.png` is
**954x1696, PNG mode "L"** — 8-bit grayscale, exactly the portrait panel. So the sleep
screen is grayscale, and a colour PNG would either be converted (unpredictably) or trigger
a colour develop flash on the way into suspend. We render grayscale ourselves.

We cannot reuse the gallery's colour variants directly: a naive RGB->L conversion of a
saturated ukiyo-e print flattens its flat colour fields into near-identical greys. So:

  * convert via luminance, then
  * autocontrast (clip 1%) to use the panel's shallow dynamic range, then
  * a mild gamma lift, because the sleep screen has no backlight and a grey "white".

The panel holds the last framebuffer with no power (E Ink is bistable), so this image sits
there for hours. Favour calm, high-key, legible-at-a-glance images: the score's `key` and
`contrast` components already rank for that, and we sort by score and take the best.

Output: playground/assets/sleep/*.png  (954x1696, mode L)

    python3 scripts/gen-sleep-wallpapers.py --limit 60
"""
from __future__ import annotations

import argparse
import json
import os
import sys

from PIL import Image, ImageEnhance, ImageOps

PANEL = (954, 1696)
GAMMA = 1.10


def render(src: str, dest: str) -> tuple[int, int]:
    with Image.open(src) as raw:
        im = raw.convert("L")

    # Contain-fit onto white; never upscale (no detail to invent).
    scale = min(PANEL[0] / im.width, PANEL[1] / im.height)
    if scale < 1.0:
        im = im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))),
                       Image.LANCZOS)

    im = ImageOps.autocontrast(im, cutoff=1)
    lut = [round(255 * ((i / 255) ** (1 / GAMMA))) for i in range(256)]
    im = im.point(lut)
    im = ImageEnhance.Contrast(im).enhance(1.05)

    canvas = Image.new("L", PANEL, 255)
    canvas.paste(im, ((PANEL[0] - im.width) // 2, (PANEL[1] - im.height) // 2))
    canvas.save(dest, "PNG", optimize=True)
    return im.size


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", default="playground/assets/gallery.json")
    ap.add_argument("--artdir", default="playground/assets/art")
    ap.add_argument("--outdir", default="playground/assets/sleep")
    ap.add_argument("--limit", type=int, default=60, help="take the N best-scoring works")
    ap.add_argument("--min-score", type=float, default=0.70)
    args = ap.parse_args()

    if not os.path.exists(args.manifest):
        print(f"!! no {args.manifest} — run build-gallery.py first", file=sys.stderr)
        return 1
    os.makedirs(args.outdir, exist_ok=True)

    works = json.load(open(args.manifest))["works"]
    # Prefer the detail scan when we have it (more pixels to downsample from), else portrait.
    ranked = sorted((w for w in works if w["score"]["score"] >= args.min_score),
                    key=lambda w: -w["score"]["score"])[:args.limit]

    n = 0
    for w in ranked:
        v = w["variants"].get("detail") or w["variants"]["portrait"]
        src = os.path.join(args.artdir, v["file"])
        if not os.path.exists(src):
            continue
        dest = os.path.join(args.outdir, f"{w['id']}.png")
        try:
            render(src, dest)
        except Exception as e:  # noqa: BLE001 - one bad file must not lose the run
            print(f"!! {w['id']}: {e}", file=sys.stderr)
            continue
        n += 1
        print(f"   {w['score']['score']:.3f}  {w['title'][:52]}")

    total = sum(os.path.getsize(os.path.join(args.outdir, f)) for f in os.listdir(args.outdir))
    print(f"\n>> {n} grayscale wallpapers, {total/1e6:.1f} MB -> {args.outdir}")
    print(">> next: sh scripts/install-sleep-wallpaper.sh --dry-run")
    return 0


if __name__ == "__main__":
    sys.exit(main())

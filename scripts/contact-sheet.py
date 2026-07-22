#!/usr/bin/env python3
"""Build a numbered contact sheet of candidate works, so they can be curated BY EYE.

The scoring engine turned out to be a contrast meter (LOG.md 2026-07-10): its `flatness`
component could not tell a Hokusai woodblock (0.36) from a Vermeer oil (0.35), and `edges`
and `gamut` sat at their ceiling for ~75% of works. Ranking by it selected art that was
merely high-contrast. the maintainer's call: stop scoring, curate by hand.

So: fetch small thumbs for a pool of candidates, tile them into a numbered grid, look at
it, and write down the numbers worth keeping. The score still gets computed later — as a
caption label, not a filter.

Two modes:

    # BEFORE a build — judge candidates straight from Commons (costs bandwidth)
    python3 scripts/contact-sheet.py --category "Kunstformen der Natur" --out sheets/haeckel
    python3 scripts/contact-sheet.py --category "Amazing Stories covers" --max-year 1930 \
        --out sheets/pulp

    # AFTER a build — judge what actually SHIPPED, from the 320px thumbs already on disk.
    # No network, and it shows the tone-prepped image, not the raw scan.
    python3 scripts/contact-sheet.py --room blake --out sheets/blake
    python3 scripts/contact-sheet.py --room all --out sheets/corpus

Writes sheets/<name>-01.png ... and sheets/<name>.json (index -> Commons file title).
"""
from __future__ import annotations

import argparse
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib.util

_spec = importlib.util.spec_from_file_location(
    "bg", os.path.join(os.path.dirname(os.path.abspath(__file__)), "build-gallery.py"))
bg = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(bg)

COLS, ROWS = 5, 4          # 20 per sheet: big enough to judge, few enough to see
CELL = 300
LABEL = 34


def font(size: int):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


def sheet(items, out_prefix: str) -> int:
    per = COLS * ROWS
    pages = 0
    for p in range(0, len(items), per):
        chunk = items[p:p + per]
        W = COLS * CELL
        H = ROWS * (CELL + LABEL) + 40
        canvas = Image.new("RGB", (W, H), "white")
        d = ImageDraw.Draw(canvas)
        d.text((8, 8), f"{os.path.basename(out_prefix)}  —  sheet {pages+1}  "
                       f"(#{p+1}-{p+len(chunk)})", fill="black", font=font(22))
        for i, (idx, title, thumb) in enumerate(chunk):
            cx = (i % COLS) * CELL
            cy = 40 + (i // COLS) * (CELL + LABEL)
            if thumb is not None:
                t = thumb.copy()
                t.thumbnail((CELL - 10, CELL - 10), Image.LANCZOS)
                canvas.paste(t, (cx + (CELL - t.width) // 2, cy + (CELL - t.height) // 2))
            d.rectangle([cx + 2, cy, cx + CELL - 2, cy + CELL], outline="#ccc")
            d.text((cx + 6, cy + 4), f"#{idx}", fill="#c4341f", font=font(26))
            d.text((cx + 6, cy + CELL + 4), title[:44], fill="#333", font=font(13))
        out = f"{out_prefix}-{pages+1:02d}.png"
        canvas.save(out, "PNG", optimize=True)
        print(f">> {out}")
        pages += 1
    return pages


def from_gallery(manifest: str, room: str, limit: int) -> tuple[list, dict]:
    """Tile a room that has already been BUILT, from its emitted thumbs.

    This is the sheet worth looking at before shipping: it shows the tone-prepped image the
    panel will actually receive (gamma lift, saturation, unsharp), not the raw Commons scan.
    """
    with open(manifest) as fh:
        man = json.load(fh)
    art = os.path.join(os.path.dirname(manifest), "art")
    items, index, n = [], {}, 0
    for w in man["works"]:
        if room != "all" and w["collection"] != room:
            continue
        thumb_rec = w["variants"].get("thumb")
        if not thumb_rec:
            continue
        n += 1
        path = os.path.join(art, thumb_rec["file"])
        try:
            thumb = Image.open(path).convert("RGB")
        except Exception as e:  # noqa: BLE001
            print(f"!! {w['id'][:40]}: {e}", file=sys.stderr)
            thumb = None
        items.append((n, f"{w['title'][:30]} [{w['score']['score']:.2f}]", thumb))
        index[str(n)] = {"id": w["id"], "title": w["title"], "artist": w["artist"],
                         "collection": w["collection"], "native": w["native"],
                         "license": w["license"], "source": w["source"]}
        if n >= limit:
            break
    return items, index


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--category", action="append", default=[], help="Commons category (repeatable)")
    ap.add_argument("--titles-file", help="newline-separated Commons File: titles")
    ap.add_argument("--room", help="review a BUILT room from gallery.json ('all' for everything)")
    ap.add_argument("--manifest", default="playground/assets/gallery.json")
    ap.add_argument("--out", required=True, help="output prefix, e.g. sheets/haeckel")
    ap.add_argument("--limit", type=int, default=80)
    ap.add_argument("--max-year", type=int)
    ap.add_argument("--min-long", type=int, default=1300)
    ap.add_argument("--cache", default=".sheet-cache")
    args = ap.parse_args()

    os.makedirs(os.path.dirname(args.out) or ".", exist_ok=True)
    os.makedirs(args.cache, exist_ok=True)

    if args.room:
        items, index = from_gallery(args.manifest, args.room, args.limit)
        if not items:
            print(f"!! no works in room {args.room!r} of {args.manifest}", file=sys.stderr)
            return 1
        pages = sheet(items, args.out)
        with open(f"{args.out}.json", "w") as f:
            json.dump(index, f, indent=1)
        print(f">> {len(items)} works on {pages} sheet(s); index -> {args.out}.json")
        return 0

    titles: list[str] = []
    for cat in args.category:
        titles += bg.category_files(cat, args.limit)
    if args.titles_file:
        titles += [l.strip() for l in open(args.titles_file) if l.strip()]
    # dedupe, preserve order
    seen, ordered = set(), []
    for t in titles:
        if t not in seen:
            seen.add(t); ordered.append(t)
    titles = ordered[:args.limit * 3]
    print(f">> {len(titles)} candidates")

    info = bg.imageinfo(titles, 400)
    items, index = [], {}
    n = 0
    for t in titles:
        i = info.get(t)
        if not i:
            continue
        ok, lic = bg.licensed(i)
        if not ok:
            continue
        if args.max_year and not bg.year_ok(t, args.max_year):
            continue
        if max(i.get("width", 0), i.get("height", 0)) < args.min_long:
            continue
        if bg.GLOBAL_EXCLUDE.search(t):
            continue
        n += 1
        raw = os.path.join(args.cache, f"{bg.slugify(t)}.thumb")
        try:
            if not os.path.exists(raw):
                with open(raw, "wb") as fh:
                    fh.write(bg._get(i.get("thumburl") or i["url"], timeout=90))
            thumb = Image.open(raw).convert("RGB")
        except Exception as e:  # noqa: BLE001
            print(f"!! {t[:40]}: {e}", file=sys.stderr)
            thumb = None
        items.append((n, bg.clean_title(t), thumb))
        index[str(n)] = {"title": t, "native": f"{i.get('width')}x{i.get('height')}", "license": lic}
        if n >= args.limit:
            break

    pages = sheet(items, args.out)
    with open(f"{args.out}.json", "w") as f:
        json.dump(index, f, indent=1)
    print(f">> {n} candidates on {pages} sheet(s); index -> {args.out}.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())

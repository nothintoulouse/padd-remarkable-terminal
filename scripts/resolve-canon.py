#!/usr/bin/env python3
"""Resolve a hand-written canon (artist + title) to the best Commons scan of each work.

Hard-coding Commons filenames is brittle: they get renamed, and guessing wastes a fetch.
Instead we search the File: namespace per work, pull imageinfo for the top hits, drop
anything failing the licence gate, and keep the largest *legitimate* scan.

Curation stays human. This only RESOLVES a list you already decided on; review the result
with scripts/contact-sheet.py --titles-file before shipping it.

    python3 scripts/resolve-canon.py --list canon/masters.txt --out canon/masters.json

Input: one work per line, "Artist | Title" or "Artist | Title | Exact Commons filename".

Use the third field when search cannot win. Some works have no good flat scan near the top
of the results: Dürer's Young Hare returns a photo of the framed drawing on a gallery wall
(the artist's name is in the filename, so the artist check passes), and the Sistine ceiling
returns an angled photo of the whole vault rather than the Creation of Adam panel.
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import os
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
_spec = importlib.util.spec_from_file_location(
    "bg", os.path.join(os.path.dirname(os.path.abspath(__file__)), "build-gallery.py"))
bg = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(bg)

# Files that are a scan of something adjacent to the work, not the work.
BAD = re.compile(r"\b(detail|fragment|x-?ray|infrared|reverse|verso|back"
                 r"|before restoration|after cleaning|comparison|diagram|sketch after"
                 r"|copy after|replica|engraving after|print after)\b", re.I)

# Ranking by pixel count rewards PHOTOGRAPHS OF paintings over flat scans: a gallery shot
# including the frame, wall and label out-resolves the clean scan. Verified on the canon
# contact sheet, which returned a framed "Young Hare" hanging on a wall, a keystoned
# "School of Athens" room photo, and Henry Bone's COPY of Titian instead of the Titian.
PHOTO_OF = re.compile(r"(museum|galer[ií]a|gallery|mus[ée]e|mauritshuis|uffizi|louvre"
                      r"|exhibition|installation|\b(19|20)\d\d-\d\d\b|IMG_|DSC_"
                      r"|\bwall\b|\broom\b|interior)", re.I)

PARTICLES = {"van", "de", "der", "den", "da", "di", "the", "elder", "younger", "von", "le", "la"}


def artist_tokens(artist: str) -> list[str]:
    return [t for t in re.split(r"[^A-Za-z]+", artist)
            if len(t) >= 4 and t.lower() not in PARTICLES]


def by_this_artist(artist: str, filename: str, credit: str) -> bool:
    """Commons' `Artist` metadata names the PAINTER for a flat scan and the PHOTOGRAPHER for
    a photo of a painting. Requiring the painter's name rejects both the museum shots and
    the copies-after (Henry Bone's Titian)."""
    toks = artist_tokens(artist)
    if not toks:
        return True
    hay = (filename + " " + credit).lower()
    return any(t.lower() in hay for t in toks)


def best_scan(artist: str, title: str, min_long: int) -> dict | None:
    hits: list[str] = []
    for srsearch in (f"{title} {artist}", title):
        try:
            d = bg.api(list="search", srnamespace=6, srsearch=srsearch, srlimit=12)
        except Exception as e:  # noqa: BLE001
            print(f"   !! search failed: {e}", file=sys.stderr)
            continue
        hits += [h["title"][len("File:"):] for h in d.get("query", {}).get("search", [])]
        time.sleep(0.35)
        if len(hits) >= 12:
            break

    hits = [h for h in dict.fromkeys(hits) if re.search(r"\.(jpe?g|png|tiff?)$", h, re.I)]
    hits = [h for h in hits if not BAD.search(h)]
    if not hits:
        return None
    try:
        info = bg.imageinfo(hits[:12], 4000)
    except Exception as e:  # noqa: BLE001
        print(f"   !! imageinfo failed: {e}", file=sys.stderr)
        return None

    best = None
    for t, i in info.items():
        ok, lic = bg.licensed(i)
        if not ok:
            continue
        w, h = i.get("width", 0), i.get("height", 0)
        if max(w, h) < min_long or PHOTO_OF.search(t):
            continue
        credit = bg._meta(i, "Artist")
        if not by_this_artist(artist, t, credit):
            continue
        rank = w * h
        # Prefer the known-good flat-scan programmes over a bigger unknown file.
        if re.search(r"google art project|c2rmf|rijksmuseum|lukasweb", t + credit, re.I):
            rank = int(rank * 1.6)
        if best is None or rank > best[0]:
            best = (rank, t, i, lic)
    if not best:
        return None
    _, t, i, lic = best
    return {"file": t, "native": f"{i['width']}x{i['height']}", "license": lic,
            "credit": bg._meta(i, "Artist")[:70], "date": bg._meta(i, "DateTimeOriginal")[:30]}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--list", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--min-long", type=int, default=1800,
                    help="below this a canon work serves neither the panel nor the zoom view")
    args = ap.parse_args()

    works = []
    for line in open(args.list):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = [p.strip() for p in line.split("|")]
        artist, title = parts[0], parts[1]
        pinned = parts[2] if len(parts) > 2 else None
        works.append((artist, title, pinned))

    os.makedirs(os.path.dirname(args.out) or ".", exist_ok=True)
    out, missing = [], []
    for artist, title, pinned in works:
        try:
            if pinned:
                info = bg.imageinfo([pinned], 4000)
                i = info.get(pinned)
                if i and bg.licensed(i)[0]:
                    r = {"file": pinned, "native": f"{i['width']}x{i['height']}",
                         "license": bg.licensed(i)[1], "credit": bg._meta(i, "Artist")[:70],
                         "date": bg._meta(i, "DateTimeOriginal")[:30], "pinned": True}
                else:
                    r = None
            else:
                r = best_scan(artist, title, args.min_long)
        except Exception as e:  # noqa: BLE001 - one bad work must not lose the run
            print(f"   !! {title}: {e}", file=sys.stderr)
            r = None
        if r is None:
            print(f"   MISSING  {artist} — {title}")
            missing.append({"artist": artist, "title": title})
            continue
        r.update(artist=artist, title=title)
        out.append(r)
        print(f"   {r['native']:>13s}  {artist[:22]:24s} {title[:38]}")
        # Write incrementally: a crash at the end should not lose an hour of API calls.
        json.dump({"works": out, "missing": missing}, open(args.out, "w"), indent=1)
        time.sleep(0.3)

    print(f"\n>> resolved {len(out)}/{len(works)}; {len(missing)} missing -> {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

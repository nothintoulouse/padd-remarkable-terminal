#!/usr/bin/env python3
"""Fetch an artist's public-domain works from CC0 museum APIs (Art Institute + the Met).

Why not Wikimedia for this: Commons categories are folk taxonomies, so curating from them
means regex whack-a-mole against photos of tombs, murals and book pages (LOG.md 2026-07-10).
Museums expose STRUCTURED metadata — `is_public_domain`, `classification`, `artist_title` —
so the junk filter becomes a field check instead of a guess, and the scans are better.

Both sources here are **CC0**: no attribution required, though we record the credit anyway.
Gallica and the Van Gogh Museum have deeper Lautrec holdings but are non-commercial-with-
credit, NOT CC0 — deliberately excluded so nothing in this room needs an asterisk.

    python3 scripts/fetch-museum.py --artist "Toulouse-Lautrec" --out canon/lautrec.json

Writes metadata only. Nothing is downloaded here; build-gallery consumes the manifest.
"""
from __future__ import annotations

import argparse
import json
import time
import urllib.parse
import urllib.request

UA = {
    "User-Agent": "PADD-playground/3.0 (personal e-ink gallery; non-commercial)",
    "AIC-User-Agent": "PADD-playground/3.0 (personal, non-commercial)",
}

AIC_SEARCH = "https://api.artic.edu/api/v1/artworks/search"
AIC_IIIF = "https://www.artic.edu/iiif/2"
MET_SEARCH = "https://collectionapi.metmuseum.org/public/collection/v1/search"
MET_OBJECT = "https://collectionapi.metmuseum.org/public/collection/v1/objects"


def get(url: str, tries: int = 5):
    delay = 2.0
    for attempt in range(tries):
        try:
            req = urllib.request.Request(url, headers=UA)
            return json.loads(urllib.request.urlopen(req, timeout=60).read())
        except Exception:  # noqa: BLE001 - both APIs rate-limit and reset connections
            if attempt == tries - 1:
                raise
            time.sleep(delay)
            delay *= 1.7
    raise RuntimeError("unreachable")


def aic(artist: str, pages: int, min_long: int) -> list[dict]:
    """AIC's `q=` is a fuzzy match over every field, so filter on artist_title client-side.
    Passing query[term][is_public_domain] does NOT constrain the result set (it returned a
    `total` of 61,659 for a Lautrec search), so check the flag per record instead."""
    out: list[dict] = []
    for page in range(1, pages + 1):
        q = urllib.parse.urlencode({
            "q": artist, "limit": 100, "page": page,
            "fields": "id,title,image_id,date_display,artist_title,classification_title,"
                      "medium_display,is_public_domain,thumbnail",
        })
        try:
            d = get(f"{AIC_SEARCH}?{q}")
        except Exception as e:  # noqa: BLE001
            print(f"   !! AIC page {page}: {e}")
            break
        rows = d.get("data", [])
        if not rows:
            break
        for a in rows:
            if not (a.get("artist_title") and artist.lower() in a["artist_title"].lower()):
                continue
            if not a.get("is_public_domain") or not a.get("image_id"):
                continue
            w = h = 0
            tn = a.get("thumbnail") or {}
            if tn.get("width"):
                w, h = tn["width"], tn["height"]      # thumbnail carries the NATIVE dims
            if max(w, h) and max(w, h) < min_long:
                continue
            out.append({
                "source": "aic", "id": a["id"], "title": a["title"],
                "artist": a["artist_title"], "date": a.get("date_display", ""),
                "classification": a.get("classification_title") or "",
                "medium": (a.get("medium_display") or "")[:70],
                "native": f"{w}x{h}" if w else "?",
                # 1686 is AIC's recommended max width; ask for native when we know it.
                "image_url": f"{AIC_IIIF}/{a['image_id']}/full/{min(w, 4000) if w else 1686},/0/default.jpg",
                "page_url": f"https://www.artic.edu/artworks/{a['id']}",
                "license": "CC0 1.0 (Art Institute of Chicago)",
                "credit": "Art Institute of Chicago, CC0",
            })
        print(f"   AIC page {page}: +{len(rows)} scanned, {len(out)} kept")
        if len(rows) < 100:
            break
        time.sleep(1.1)                                # AIC: 60 req/min
    return out


def met(artist: str, min_long: int) -> list[dict]:
    """Met's `artistOrCulture=true` returns 0 results for 'Toulouse-Lautrec' (objectIDs is
    null). Plain q + hasImages works; filter on artistDisplayName + isPublicDomain."""
    d = get(f"{MET_SEARCH}?q={urllib.parse.quote(artist)}&hasImages=true")
    ids = d.get("objectIDs") or []
    out = []
    for oid in ids:
        try:
            o = get(f"{MET_OBJECT}/{oid}")
        except Exception:  # noqa: BLE001
            continue
        time.sleep(0.25)
        if not o.get("isPublicDomain"):
            continue
        if artist.lower() not in (o.get("artistDisplayName") or "").lower():
            continue
        img = o.get("primaryImage") or ""
        if not img:
            continue
        out.append({
            "source": "met", "id": oid, "title": o.get("title", ""),
            "artist": o.get("artistDisplayName", ""), "date": o.get("objectDate", ""),
            "classification": o.get("classification", ""), "medium": (o.get("medium") or "")[:70],
            "native": "?", "image_url": img, "page_url": o.get("objectURL", ""),
            "license": "CC0 1.0 (The Metropolitan Museum of Art)",
            "credit": "The Metropolitan Museum of Art, CC0",
        })
    print(f"   Met: {len(ids)} matched, {len(out)} kept")
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--artist", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--pages", type=int, default=6, help="AIC pages of 100")
    ap.add_argument("--min-long", type=int, default=1500)
    ap.add_argument("--must-include", nargs="*", default=[],
                    help="titles that MUST appear, else the room is not worth shipping")
    args = ap.parse_args()

    works = aic(args.artist, args.pages, args.min_long) + met(args.artist, args.min_long)
    # de-dupe by (title, source-agnostic)
    seen, uniq = set(), []
    for w in works:
        k = w["title"].strip().lower()
        if k in seen:
            continue
        seen.add(k)
        uniq.append(w)

    json.dump({"artist": args.artist, "works": uniq}, open(args.out, "w"), indent=1)
    print(f"\n>> {len(uniq)} public-domain works -> {args.out}")

    if args.must_include:
        titles = " | ".join(w["title"].lower() for w in uniq)
        print("\n>> coverage of the major works:")
        for m in args.must_include:
            print(f"   {'FOUND  ' if m.lower() in titles else 'MISSING'} {m}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

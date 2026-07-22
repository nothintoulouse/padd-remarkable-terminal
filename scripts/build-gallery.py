#!/usr/bin/env python3
"""Build the PADD art gallery: fetch, license-gate, score, fit, and manifest.

Supersedes scripts/fetch-gallery-art.py (10 works, pre-rotated, one variant).

WHAT CHANGED AND WHY
--------------------
1. The device AUTO-ROTATES. Pre-rotating landscape works was wrong — the app rotates with
   it, so a pre-rotated scan ends up sideways again. Instead every work is emitted in TWO
   panel-fit variants (portrait 954x1696, landscape 1696x954) and the scene picks by
   comparing root.width to root.height, which swaps on rotation. No runtime resampling.

2. "Highest quality perceivable" has a hard ceiling: devicePixelRatio is 1, so a work
   displayed at 954px wide cannot show more than 954 px of detail. Storing a 6000px scan
   to display at 954 is invisible. The honest use of a big disk budget is a third DETAIL
   variant (long edge up to 4000px, JPEG q92) that the scene lets you pan around at 1:1 —
   there a 264 PPI panel genuinely resolves brushwork.

3. The e-ink score (scripts/eink_score.py) is a CAPTION LABEL, not a filter. It was measured
   against the corpus and found to be a contrast meter: `contrast` alone explains 46% of the
   variance, `edges`/`gamut`/`key` sit at their ceiling for 70-81% of works, and `flatness`
   cannot tell a Hokusai (0.36) from a Vermeer (0.35). Selecting on it selected high-contrast
   art, nothing more. Curation is now by hand — `canon/*.json` and per-category `take`s — and
   the review step is a contact sheet (scripts/contact-sheet.py), not a number.

SOURCES
-------
Three ways a work enters a room, all hand-curated, none ranked:
  `canon`      a resolved list of Commons filenames + real titles (scripts/resolve-canon.py)
  `museum`     CC0 museum APIs, direct image URLs + structured metadata (scripts/fetch-museum.py)
  `categories` a Commons category sweep, capped at `take`, in category order

LICENSING
---------
Only Public Domain / CC0 / CC-BY(-SA) pass the gate; everything else is skipped and
reported. Attribution and source URL are recorded per work. Images are NOT committed
(.gitignore) — this script plus gallery.json are the reproducible artifact.

Usage:
    python3 scripts/build-gallery.py                     # full build
    python3 scripts/build-gallery.py --budget-gb 5
    python3 scripts/build-gallery.py --collections ukiyo-e,retro-future
    python3 scripts/build-gallery.py --dry-run           # resolve + license-gate only
    python3 scripts/build-gallery.py --probe-categories  # verify category names yield files
"""
from __future__ import annotations

import argparse
import hashlib
import html
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

from PIL import Image, ImageEnhance, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from eink_score import score_image, verdict  # noqa: E402

API = "https://commons.wikimedia.org/w/api.php"
UA = "PADD-playground/2.0 (https://github.com/; personal e-ink art gallery; non-commercial)"

PORTRAIT = (954, 1696)
LANDSCAPE = (1696, 954)
DETAIL_LONG_EDGE = 4000
DETAIL_MIN_SOURCE = 1500          # below this there is nothing to zoom into
THUMB_LONG_EDGE = 320             # contact-sheet grid in the gallery

OK_LICENSE = re.compile(r"public domain|^pd|cc0|cc[ -]by", re.I)

# Quality gates for SWEPT works (curated `files`/`urls` bypass them).
# Checked against imageinfo BEFORE downloading, so junk costs no bandwidth.
MIN_LONG = 1300     # a 300px scan letterboxes to a stamp on a 954x1696 panel
MIN_SHORT = 700
MAX_ASPECT = 2.45   # panoramas and cropped strips waste the panel

# Categories are full of photographs OF the artwork, and of ephemera about the artist:
# a Little Nemo mural in Cincinnati, a Sotheby's catalogue, Morris's signature, typeface
# specimens. Score cannot tell these apart from the art — they are well-composed images.
# Categories hold photographs OF the artwork and ephemera ABOUT the artist: a Little Nemo
# mural in Cincinnati, a Sotheby's catalogue, Morris's signature, typeface specimens.
# Score cannot tell these from art — they are well-composed images.
#
# Keep this list UNAMBIGUOUS. An earlier version blocked "house", "street", "building",
# "interior" and "museum" and threw out Hokusai's "Tea house at Koishikawa" and every
# "Brooklyn Museum - ..." scan. Words that name a SUBJECT an artwork may legitimately
# depict, or an institution that merely hosts the scan, must never appear here.
GLOBAL_EXCLUDE = re.compile(
    r"\b(murals?|statues?|sculptures?|bust of|plaques?|gravestones?|tomb of|memorials?"
    r"|auctions?|catalogues?|catalogs?|signatures?|typefaces?|colophons?|bookplates?"
    r"|replicas?|screenshots?|wikipedia|wikimedia|wikireader|logos?"
    r"|photograph of|photo of|installation view|exhibition view|gallery view"
    # non-English: Commons titles are not translated. hrobka/hrbitov = tomb/cemetery (cs),
    # cimetiere/tombeau = cemetery/tomb (fr), socha/busta = statue/bust (cs), grab (de).
    r"|hrobka|hřbitov|cimetière|cimetiere|tombeau|socha|busta|grabmal|friedhof)\b", re.I)

# Wikimedia titles carry Wikidata cruft: 'Composition with grid 6 title QS:P1476,en:"..."'
QS_CRUFT = re.compile(r"\s*(title|label)\s+QS:.*$", re.I | re.S)
LANG_PREFIX = re.compile(r"^(English|Dutch|German|French|Italian|Spanish)\s*:\s*", re.I)


def clean_title(t: str) -> str:
    t = re.sub(r"\.(jpe?g|png|tiff?)$", "", t, flags=re.I)
    t = QS_CRUFT.sub("", t)
    t = LANG_PREFIX.sub("", t).strip()
    # Commons `extmetadata` is HTML: stripping the tags leaves the entities behind, so a
    # caption read `Bourgery &amp; Jacob` on the panel. Unescape after the tags are gone.
    t = html.unescape(t)
    t = re.sub(r"\s+", " ", t)
    return t[:90] or "Untitled"


# Commons dates arrive as '1434date QS:P571,+1434-00-00T0' — a human date with a Wikidata
# statement welded to the end. The caption should read '1434'.
DATE_CRUFT = re.compile(r"\s*date\s+QS:.*$", re.I | re.S)


def clean_date(d: str) -> str:
    return DATE_CRUFT.sub("", d or "").strip()[:40]


# One invention, one work. Commons files a patent's figures as separate uploads —
# `102012006940 Fig1` … `Fig5` — and taking them all spent 5 of the patents room's 40 slots
# on a single German patent. Keep the first figure.
#
# ONLY an explicit `Fig N` suffix is safe to collapse on. Matching `plate N` / `sheet N` or a
# bare trailing number looks like the same idea and is a disaster: `Vesalius Plate 3` and
# `Vesalius Plate 12` are two different engravings, and grouping on that basis collapses every
# plate-book — Vesalius, Gray's Anatomy, Gould's Birds — to one work per book. Near-duplicates
# that do NOT say "Fig" are handled by spread() instead, which is lossless.
FIGURE_OF = re.compile(r"^(.*?)[\s\-_]*fig(?:ure)?s?[\s\-_.]*\d+$", re.I)


def work_group(title: str) -> str:
    """The invention a file belongs to, for collapsing an upload split across figures."""
    base = re.sub(r"\.(jpe?g|png|tiff?)$", "", title, flags=re.I)
    base = re.sub(r"\((?:cropped|crop)\)", "", base, flags=re.I).strip()
    m = FIGURE_OF.match(base)
    if m and m.group(1).strip():
        return m.group(1).strip().lower()
    return base.lower()


def spread(items: list, n: int) -> list:
    """Evenly-spaced sample, order preserved. NOT a ranking — the works are unordered and we
    have no basis to prefer one over another (that was the score's job, and it was wrong).

    Commons lists a category alphabetically, so `items[:n]` is not a neutral cut: the patents
    room came out A-through-G and stopped. Striding keeps the same count, covers the whole
    pool, and separates the near-duplicates that sit next to each other alphabetically.
    """
    if n >= len(items) or n <= 0:
        return items[:n] if n > 0 else []
    step = len(items) / n
    return [items[min(len(items) - 1, int(i * step))] for i in range(n)]


def quality_ok(info: dict) -> tuple[bool, str]:
    w, h = info.get("width", 0), info.get("height", 0)
    if not w or not h:
        return False, "no dimensions"
    lo, hi = min(w, h), max(w, h)
    if hi < MIN_LONG or lo < MIN_SHORT:
        return False, f"too small {w}x{h}"
    if hi / lo > MAX_ASPECT:
        return False, f"aspect {hi/lo:.1f}"
    return True, ""

# ---------------------------------------------------------------------------
# Collections.
#   `files`       hand-picked Commons filenames, always kept (subject to license+budget)
#   `canon`       JSON from resolve-canon.py: filenames + curated titles/artists. Always kept.
#   `museum`      JSON from fetch-museum.py: direct CC0 image URLs. Always kept.
#   `categories`  Commons category sweep, capped at `take`, kept in category order
#   `why`         the e-ink bet we are making on that collection
#
# Category sweeps are NOT ranked (see module docstring). `take` is a cap, and the works kept
# are the first `take` that survive the licence/quality/junk gates. Eyeball a contact sheet.
# ---------------------------------------------------------------------------
COLLECTIONS = [
    dict(
        id="ukiyo-e", name="Ukiyo-e",
        why="Woodblock: flat inks, hard edges, a deliberately limited palette. This is "
            "what CMYW e-ink was accidentally designed for. Expect the best results here.",
        files=["Tsunami by hokusai 19th century.jpg",
               "Red Fuji southern wind clear morning.jpg"],
        categories=[("36 Views of Mount Fuji", 20),
                    ("One Hundred Famous Views of Edo", 24),
                    ("Utagawa Kuniyoshi", 12),
                    ("Tsukioka Yoshitoshi", 12)],
    ),
    dict(
        id="retro-future", name="Retro-Future",
        why="The Martian Chronicles bet: warm, flat, poster-like, optimistic. NASA/JPL's "
            "own retro-futurist posters, plus pulp covers from the years that are cleanly "
            "public domain. (Whelan's actual Chronicles cover is still in copyright; this "
            "is the vein it came from.)",
        files=[],
        # Pulp covers are PD by NON-RENEWAL, and only unambiguously so through 1930.
        # 1931-1963 is renewal-dependent per issue, and Commons' PD tags are community
        # claims rather than adjudications. So: hard year gate, skip anything undated.
        max_year=1930,
        categories=[("Amazing Stories covers", 14),
                    ("Amazing Stories illustrations", 10)],
        # NOT public domain: JPL is Caltech-operated, so 17 USC 105 does not auto-apply.
        # The JPL Image Use Policy permits use with credit. We carry the credit.
        urls=[dict(
            url=f"https://archive.org/download/JPLVisionsoftheFuturePosters/{n}.tif",
            title=f"Visions of the Future: {n.replace('_', ' ')}",
            artist="NASA/JPL-Caltech",
            date="2016",
            license="JPL Image Use Policy (credit required, not public domain)",
            credit="Courtesy NASA/JPL-Caltech",
            source="https://www.jpl.nasa.gov/galleries/visions-of-the-future/",
        ) for n in ("Mars", "Ceres", "Europa", "Enceladus", "Titan", "Venus", "Jupiter",
                    "Grand_Tour", "Kepler_186f", "HD_40307g", "Kepler_16b", "PSOJ318_22",
                    "Pegasi_51", "Earth")],
    ),
    dict(
        id="tarot", name="Tarot",
        why="Rider-Waite (1909, PD in the US): black line, flat fields, a five-colour "
            "palette. Almost a purpose-built e-ink test that happens to be beautiful.",
        files=[],
        # The category also holds modern re-dyes and unrelated prints. The canonical
        # 78-card scans are all titled "... (Rider-Waite Smith tarot deck)" at 2100x3600.
        include=r"Rider-Waite Smith tarot deck",
        categories=[("Rider-Waite tarot deck", 40)],
    ),
    dict(
        id="poster", name="Posters",
        why="Lithography is flat colour by construction — few inks, hard boundaries, high "
            "contrast. Mucha's warm palette sits comfortably inside the CMYW gamut.",
        files=[],
        # Toulouse-Lautrec's posters are NOT swept here — they are the `lautrec` room, sourced
        # from CC0 museum APIs. Sweeping them too would emit the same slug into two rooms.
        categories=[("Posters by Alfons Mucha", 18),
                    ("Lithographs by Alfons Mucha", 10),
                    ("Posters by Jules Chéret", 8),
                    ("Work Projects Administration Poster Collection", 20),
                    ("See America posters", 8)],
    ),
    dict(
        id="comics", name="Sunday Pages",
        why="Winsor McCay's Little Nemo and Rarebit Fiend: newspaper colour separations, so "
            "the palette is already quantised to a handful of flat inks. Made for this.",
        files=[],
        # The category is littered with photos of murals and low-res crops; the resolution
        # and junk gates catch most, and we want whole Sunday pages, not panels.
        exclude=r"\b(fool|horse|ice|fall|french|italiano|horizontal|buildings|giant girl)\b",
        categories=[("Little Nemo in Slumberland", 20),
                    ("Dream of the Rarebit Fiend", 10)],
    ),
    dict(
        id="pattern", name="Pattern",
        why="Morris and Owen Jones designed for hand-block printing with a limited pigment "
            "set — the same constraint the panel has. Tiles beautifully at 264 PPI.",
        files=[],
        # "William Morris" sweeps his Kelmscott Press book pages, typeface specimens and
        # an auction catalogue. We want the repeating designs themselves.
        exclude=r"\b(kelmscott|chaucer|ruskin|troilus|beowulf|press|manor|journeys)\b",
        categories=[("Wallpapers by William Morris", 14),
                    ("Textiles by William Morris", 10),
                    ("The Grammar of Ornament", 18)],
    ),
    dict(
        id="cosmos", name="Cosmos",
        why="17th-century celestial atlases: engraved line with flat hand-colouring on warm "
            "paper. Line art is the strongest thing a 264 PPI e-ink panel can show.",
        files=[],
        categories=[("Cellarius Harmonia Macrocosmica", 20),
                    ("Uranometria", 10)],
    ),
    dict(
        id="nature-forms", name="Nature Forms",
        why="Haeckel, Redouté, Gould: dense line work, high local contrast, isolated "
            "subjects on pale grounds. Detail-rich — this is what the zoom view is for.",
        files=[],
        # "The Birds of America" and "Pierre-Joseph Redouté" were guesses and returned little.
        # These names were probed live (docs/GALLERY-SOURCES.md) and hold real counts.
        categories=[("Kunstformen der Natur", 20),
                    ("Les Roses (Redouté)", 24),
                    ("The Birds of Australia (John Gould)", 24)],
    ),
    dict(
        id="anatomy", name="Anatomy",
        why="Vesalius, Gray and Bourgery are engraved and lithographed line — the single "
            "strongest mark a 264 PPI e-ink panel can render. Nearly bitonal already.",
        files=[],
        # The categories hold modern teaching diagrams (a flat-vector brain labelled in French
        # and in Japanese) and a lithographed PORTRAIT of Bourgery himself. Both are
        # well-composed images that no score can tell from an engraving. The Vesalius TEXT
        # pages stay on purpose: they carry an engraved figure beside the Latin, and black
        # line on cream is exactly what this panel renders best.
        exclude=r"\b(diagram|portrait|schema|schematic)\b",
        categories=[("De humani corporis fabrica 1543", 20),
                    ("Gray's Anatomy plates", 20),
                    ("Jean Marc Bourgery", 20)],
    ),
    dict(
        id="blossfeldt", name="Blossfeldt",
        why="Karl Blossfeldt (d. 1932) photographed plants as architecture: monochrome, "
            "one subject, flat grey ground. No colour for the panel to lose.",
        files=[],
        categories=[("Karl Blossfeldt", 40)],
    ),
    dict(
        id="cyanotype", name="Cyanotype",
        why="Anna Atkins, 1843 — the first photographically illustrated book. White silhouette "
            "on Prussian blue. Expect the panel to MUTE the blue: this is the gamut test.",
        files=[],
        # NYPL photographed the BOOK, not just its plates: half the category is front and back
        # wrappers, the dedication, the contents list — and several frames include a colour
        # calibration strip lying next to the book. A blank blue wrapper scores well (flat,
        # high contrast) and is not a cyanotype of anything.
        exclude=r"\b(wrapper|dedication|contents|title[\s-]page|spine|endpaper|flyleaf"
                r"|blank|colou?r chart|calibration)\b",
        categories=[("Photographs of British algae", 40)],
    ),
    dict(
        id="blake", name="Blake",
        why="Relief etching hand-coloured in watercolour: black line carrying flat washes. "
            "Blake printed with a limited palette for the same reason the panel has one.",
        files=[],
        # "Songs of Innocence and of Experience" is the book's title but NOT the Commons
        # category — that one has no second "of" and returns zero files.
        categories=[("Europe a Prophecy", 20),
                    ("Songs of Innocence and Experience", 20),
                    ("The Marriage of Heaven and Hell", 12)],
    ),
    dict(
        id="patents", name="Patents",
        why="Pure black line on white, no tone at all. The one room where the panel is not "
            "making a compromise — a patent drawing on e-ink looks like a patent drawing.",
        files=[],
        categories=[("Patent drawings", 40)],
    ),
    dict(
        id="propaganda", name="Propaganda",
        why="Wartime lithography: few inks, hard edges, screaming contrast, designed to read "
            "across a street. Reads across a 7.3in panel too.",
        files=[],
        # Soviet posters are deliberately absent: the term is life+70, Commons' `PD-Soviet` tag
        # is contested, and the URAA can restore US copyright. That is a per-work adjudication
        # we cannot automate from `extmetadata`. See docs/GALLERY-SOURCES.md.
        categories=[("World War I posters", 30),
                    ("World War II posters from the United States", 30)],
    ),
    dict(
        id="lautrec", name="Toulouse-Lautrec",
        why="A whole room for one artist, because lithography IS this panel: Lautrec drew in "
            "four or five flat inks with a hard black contour. 337 CC0 scans, no asterisks.",
        files=[],
        # CC0 from the Art Institute + the Met. Gallica is deeper but non-commercial-with-
        # credit, so it is excluded on purpose — nothing in this room needs a footnote.
        museum=["canon/lautrec.json"],
        # The six famous posters the museum APIs do not hold, resolved on Commons.
        canon=["canon/lautrec-extra.json"],
        categories=[],
    ),
    dict(
        id="modern", name="Modern",
        why="De Stijl / Bauhaus / Suprematism: primary colours in flat planes. Mondrian is "
            "very nearly a CMYW test card that happens to be art.",
        files=["Piet Mondriaan, 1930 - Mozaïek.jpg"],
        categories=[("Paintings by Piet Mondrian", 10),
                    ("Paintings by Wassily Kandinsky", 10),
                    ("Paintings by Paul Klee", 10)],
    ),
    dict(
        id="masters", name="Masters",
        why="The canon — included knowing oil paint is the panel's hardest case. Dark "
            "grounds and subtle glazes are exactly what a darker white point muddies. "
            "Judge the panel by how much of Vermeer survives.",
        files=[],
        # 57 works, art-history-101 order, median 37 MP. Resolved from canon/masters.txt by
        # resolve-canon.py, which requires the PAINTER's name in the file's `Artist` metadata —
        # otherwise Commons hands back a framed gallery photograph, or Henry Bone's copy of a
        # Titian, both of which out-resolve the flat scan.
        canon=["canon/masters.json"],
        categories=[],
    ),
    dict(
        id="manuscript", name="Illumination",
        why="Gold leaf, vermilion, flat fields, black line. Medieval illuminators worked "
            "with a limited pigment set for the same reason e-ink has one.",
        files=[],
        categories=[("Book of Kells", 14),
                    ("Très Riches Heures du Duc de Berry", 16),
                    ("Persian miniatures", 14)],
    ),
    dict(
        id="maps", name="Cartography",
        why="Engraved line and flat wash. Maps reward the zoom view more than anything "
            "else here — the detail variant is doing real work.",
        files=[],
        categories=[("Atlas Maior", 14),
                    ("Old maps of the world", 12)],
    ),
]


# ---------------------------------------------------------------------------
# Commons API
# ---------------------------------------------------------------------------
def _get(url: str, timeout: int = 60, tries: int = 6) -> bytes:
    delay = 2.0
    for attempt in range(1, tries + 1):
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        try:
            return urllib.request.urlopen(req, timeout=timeout).read()
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 502, 503, 504) and attempt < tries:
                wait = float(e.headers.get("Retry-After") or delay)
                time.sleep(min(wait, 30))
                delay *= 1.8
                continue
            raise
        except (urllib.error.URLError, TimeoutError, OSError):
            # ConnectionResetError is a bare OSError, not a URLError — Commons resets often.
            if attempt < tries:
                time.sleep(delay)
                delay *= 1.8
                continue
            raise
    raise RuntimeError("unreachable")


def api(**params) -> dict:
    params.setdefault("action", "query")
    params.setdefault("format", "json")
    return json.loads(_get(f"{API}?{urllib.parse.urlencode(params)}"))


def _members(cat: str, kind: str) -> list[str]:
    out: list[str] = []
    cont: dict = {}
    while True:
        d = api(list="categorymembers", cmtitle=f"Category:{cat}",
                cmtype=kind, cmlimit="200", **cont)
        out += [m["title"] for m in d.get("query", {}).get("categorymembers", [])]
        if "continue" not in d or len(out) > 600:
            return out
        cont = d["continue"]
        time.sleep(0.35)


def category_files(cat: str, limit: int, depth: int = 2) -> list[str]:
    """File titles in a category, descending into subcategories.

    Commons files usually live in subcategories ("Paintings by X" -> "X 1910s" -> files),
    so a flat categorymembers query returns almost nothing. Over-fetch, because scoring
    then keeps only the best `limit`.
    """
    want = max(limit * 4, limit + 15)
    seen: list[str] = []
    frontier = [cat]
    for level in range(depth + 1):
        next_frontier: list[str] = []
        for c in frontier:
            if len(seen) >= want:
                break
            try:
                for t in _members(c, "file"):
                    if re.search(r"\.(jpe?g|png|tiff?)$", t, re.I):
                        name = t[len("File:"):]
                        if name not in seen:
                            seen.append(name)
                if level < depth:
                    next_frontier += [s[len("Category:"):] for s in _members(c, "subcat")]
            except Exception as e:  # noqa: BLE001
                print(f"   !! subcat {c!r}: {e}", file=sys.stderr)
            time.sleep(0.3)
        frontier = next_frontier[:12]      # keep the sweep bounded
        if not frontier or len(seen) >= want:
            break
    return seen[:want]


def probe_categories(cols: list[dict]) -> int:
    """Verify every configured category name actually yields files before a long fetch."""
    bad = 0
    for c in cols:
        for cat, take in c.get("categories", []):
            try:
                n = len(category_files(cat, take))
            except Exception as e:  # noqa: BLE001
                n, e = 0, e
            flag = "  " if n >= take else "!!"
            if n < take:
                bad += 1
            print(f"{flag} {c['id']:13s} take={take:3d} found={n:4d}  {cat}")
    return bad


def imageinfo(titles: list[str], width: int) -> dict[str, dict]:
    """Batch imageinfo. Commons allows 50 titles per query."""
    got: dict[str, dict] = {}
    for i in range(0, len(titles), 40):
        chunk = titles[i:i + 40]
        d = api(prop="imageinfo", titles="|".join(f"File:{t}" for t in chunk),
                iiprop="url|size|extmetadata", iiurlwidth=str(width))
        for page in d.get("query", {}).get("pages", {}).values():
            if "imageinfo" in page:
                got[page["title"][len("File:"):]] = page["imageinfo"][0]
        time.sleep(0.5)
    return got


def _meta(info: dict, key: str, default: str = "") -> str:
    v = (info.get("extmetadata", {}).get(key, {}) or {}).get("value", default)
    return html.unescape(re.sub(r"<[^>]+>", "", str(v))).strip()


YEAR_RE = re.compile(r"(1[6-9]\d{2}|20[0-2]\d)")


def year_ok(title: str, max_year: int | None) -> bool:
    """Reject works we cannot date, or that postdate the collection's clean-PD cutoff."""
    if not max_year:
        return True
    years = [int(y) for y in YEAR_RE.findall(title)]
    return bool(years) and max(years) <= max_year


def licensed(info: dict) -> tuple[bool, str]:
    lic = _meta(info, "LicenseShortName") or _meta(info, "License")
    return bool(OK_LICENSE.search(lic)), (lic or "unknown")


# ---------------------------------------------------------------------------
# Image processing
# ---------------------------------------------------------------------------
def fit(im: Image.Image, box: tuple[int, int], sharpen: bool) -> Image.Image:
    """Contain-fit into box. Never upscale — there is no detail to invent."""
    bw, bh = box
    scale = min(bw / im.width, bh / im.height)
    if scale < 1.0:
        im = im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))),
                       Image.LANCZOS)
    if sharpen:
        # Downscaling softens; edge crispness matters more on ink than on a backlit panel.
        # Mild on purpose — unsharp halos read as artifacts in ink.
        im = im.filter(ImageFilter.UnsharpMask(radius=1.2, percent=58, threshold=3))
        im = tone(im)
    return im


# Gamma lift + contrast + saturation. Practitioners measuring ACeP/Spectra panels report a
# gamut smaller than cheap CMYK print, a "white" that is light grey, and that quantisation
# visibly whitewashes colour — so open the midtones and push saturation harder than looks
# right on a backlit monitor. Deliberately below the 1.6-3x those writeups suggest: they
# dither to a 6/7-colour palette themselves, whereas Gallery 3 halftones internally. This
# is a judgement call, not a measurement — revisit once the colour scenes are graded.
GAMMA = 1.12
SATURATION = 1.28
CONTRAST = 1.06
_GAMMA_LUT = [round(255 * ((i / 255) ** (1 / GAMMA))) for i in range(256)] * 3


def tone(im: Image.Image) -> Image.Image:
    im = im.point(_GAMMA_LUT)
    im = ImageEnhance.Contrast(im).enhance(CONTRAST)
    return ImageEnhance.Color(im).enhance(SATURATION)


def emit(raw_path: str, slug: str, outdir: str, sharpen: bool) -> dict:
    with Image.open(raw_path) as src:
        src = src.convert("RGB")
        native = (src.width, src.height)

        files: dict[str, dict] = {}
        for name, box in (("portrait", PORTRAIT), ("landscape", LANDSCAPE)):
            im = fit(src.copy(), box, sharpen)
            fn = f"art-{slug}-{name[0]}.png"
            im.save(os.path.join(outdir, fn), "PNG", optimize=True)
            files[name] = {"file": fn, "w": im.width, "h": im.height}

        # Thumb: for the room grid. Small enough that 450 of them load instantly.
        t = src.copy()
        t.thumbnail((THUMB_LONG_EDGE, THUMB_LONG_EDGE), Image.LANCZOS)
        fn = f"art-{slug}-t.jpg"
        t.save(os.path.join(outdir, fn), "JPEG", quality=82, optimize=True)
        files["thumb"] = {"file": fn, "w": t.width, "h": t.height}

        # Detail: only worth it if the source actually has pixels beyond the panel.
        if max(native) >= DETAIL_MIN_SOURCE:
            d = src.copy()
            if max(d.size) > DETAIL_LONG_EDGE:
                s = DETAIL_LONG_EDGE / max(d.size)
                d = d.resize((round(d.width * s), round(d.height * s)), Image.LANCZOS)
            fn = f"art-{slug}-d.jpg"
            # JPEG q92: the panel shows ~20k colours, so the artifacts are far below
            # what the ink can resolve, and PNG here would triple the budget.
            d.save(os.path.join(outdir, fn), "JPEG", quality=92, optimize=True,
                   progressive=True)
            files["detail"] = {"file": fn, "w": d.width, "h": d.height}

    return {"native": f"{native[0]}x{native[1]}", "variants": files}


def bytes_of(outdir: str, entry: dict) -> int:
    return sum(os.path.getsize(os.path.join(outdir, v["file"]))
               for v in entry["variants"].values())


def full_slug(title: str) -> str:
    """The work's IDENTITY. Extension-stripped, so `Foo.jpg` and `Foo.tif` — the same scan
    uploaded twice, which Commons is full of — collapse to one work. Never truncated."""
    s = re.sub(r"\.(jpe?g|png|tiff?)$", "", title, flags=re.I)
    return re.sub(r"[^A-Za-z0-9]+", "-", s).strip("-").lower() or "work"


def slugify(title: str) -> str:
    return full_slug(title)[:58]


def unique_slug(identity: str, taken: dict[str, str]) -> str:
    """A filesystem-safe slug that is unique across the corpus.

    Truncating to 58 chars makes DISTINCT works collide: Atkins uploaded 'Inside front wrapper
    with inscription to Sir John Herschel (a)' and '(b)', identical for 58 characters. Those
    are two different pages, and deduping on the truncated slug silently threw one away — and
    before that, wrote both to the same PNG. Only the colliding work gets a suffix, so every
    other slug (and therefore every cached download) stays stable.
    """
    base = identity[:58]
    if taken.get(base) in (None, identity):
        return base
    return f"{identity[:51]}-{hashlib.sha1(identity.encode()).hexdigest()[:6]}"


# ---------------------------------------------------------------------------
# Curated sources: canon/*.json (Commons filenames) and museum/*.json (direct URLs)
# ---------------------------------------------------------------------------
def load_canon(path: str) -> list[dict]:
    """resolve-canon.py output: Commons filenames with a HUMAN title and artist.

    The point of carrying the title is that Commons filenames are not titles. The file for
    the Ghent Altarpiece is called `Lamgods open.jpg`; clean_title() would caption it that.
    """
    with open(path) as fh:
        return json.load(fh)["works"]


def load_museum(path: str) -> list[dict]:
    """fetch-museum.py output -> the same shape as a hand-written `urls` spec.

    Slugs carry the museum's object id. Two Lautrec works in the AIC set share a title
    ("Rehearsal at the Folies-Bergere...", "Guy and Mealy in Paris qui marche"), so a
    title-only slug would collide: same cache file, same emitted PNGs, one work silently
    overwriting the other.
    """
    with open(path) as fh:
        works = json.load(fh)["works"]
    out = []
    for w in works:
        out.append(dict(
            url=w["image_url"], title=w["title"], artist=w["artist"],
            date=w.get("date", ""), license=w["license"], credit=w["credit"],
            source=w.get("page_url", ""),
            slug=f"{slugify(w['title'])[:44]}-{w['source']}{w['id']}",
        ))
    return out


def expand_sources(c: dict) -> tuple[list[str], dict[str, dict], list[dict]]:
    """-> (commons filenames to keep, filename -> curated metadata, direct-URL specs)."""
    files = list(c.get("files", []))
    overrides: dict[str, dict] = {}
    for p in c.get("canon", []):
        for w in load_canon(p):
            files.append(w["file"])
            overrides[w["file"]] = w
    urls = [dict(spec) for spec in c.get("urls", [])]
    for spec in urls:
        spec.setdefault("slug", slugify(spec["title"]))
    for p in c.get("museum", []):
        urls += load_museum(p)
    return files, overrides, urls


# ---------------------------------------------------------------------------
def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--outdir", default="playground/assets/art")
    ap.add_argument("--cache", default=".art-cache")
    ap.add_argument("--budget-gb", type=float, default=5.0)
    ap.add_argument("--collections", help="comma-separated ids")
    ap.add_argument("--min-score", type=float, default=0.0,
                    help="0 = keep everything (default). The score is a caption label, not a "
                         "filter — it was measured and found to be a contrast meter. Raise "
                         "this only to reproduce an old build.")
    ap.add_argument("--no-sharpen", action="store_true")
    ap.add_argument("--prune", action=argparse.BooleanOptionalAction, default=True,
                    help="delete files in --outdir left behind by a previous build "
                         "(skipped for partial --collections runs, which cannot tell)")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--probe-categories", action="store_true")
    args = ap.parse_args()

    os.makedirs(args.outdir, exist_ok=True)
    os.makedirs(args.cache, exist_ok=True)
    budget = int(args.budget_gb * 1024 ** 3)

    wanted = set(args.collections.split(",")) if args.collections else None
    cols = [c for c in COLLECTIONS if not wanted or c["id"] in wanted]
    if wanted and not cols:
        print(f"!! no collection matches {sorted(wanted)}", file=sys.stderr)
        return 1

    if args.probe_categories:
        return 0 if probe_categories(cols) == 0 else 1

    for c in cols:
        c["_files"], c["_overrides"], c["_urls"] = expand_sources(c)

    # ---- resolve candidates -------------------------------------------------
    # (collection, file title, curated?, source category)
    plan: list[tuple[dict, str, bool, str]] = []
    takes: dict[tuple[str, str], int] = {}
    for c in cols:
        for f in c["_files"]:
            plan.append((c, f, True, "__curated__"))
        for cat, take in c.get("categories", []):
            takes[(c["id"], cat)] = take
            try:
                found = category_files(cat, take)
            except Exception as e:  # noqa: BLE001
                print(f"!! category {cat!r}: {e}", file=sys.stderr)
                continue
            print(f">> {c['id']}: category {cat!r} -> {len(found)} candidates (take {take})")
            for f in found:
                plan.append((c, f, False, cat))

    titles = list({t for _, t, _, _ in plan})
    print(f">> resolving imageinfo for {len(titles)} titles …")
    info = imageinfo(titles, DETAIL_LONG_EDGE)

    skipped_license: list[tuple[str, str]] = []
    skipped_year: list[str] = []
    skipped_quality: list[tuple[str, str]] = []
    usable: list[tuple[dict, str, bool, dict, str]] = []
    for c, t, curated, cat in plan:
        i = info.get(t)
        if not i:
            continue
        ok, lic = licensed(i)
        if not ok:
            skipped_license.append((t, lic))
            continue
        if not curated:
            if not year_ok(t, c.get("max_year")):
                skipped_year.append(t)
                continue
            qok, why = quality_ok(i)
            if not qok:
                skipped_quality.append((t, why))
                continue
            if GLOBAL_EXCLUDE.search(t):
                skipped_quality.append((t, "junk keyword"))
                continue
            inc, exc = c.get("include"), c.get("exclude")
            if inc and not re.search(inc, t, re.I):
                skipped_quality.append((t, "not in include-pattern"))
                continue
            if exc and re.search(exc, t, re.I):
                skipped_quality.append((t, "exclude-pattern"))
                continue
        usable.append((c, t, curated, i, cat))
    if skipped_year:
        print(f">> {len(skipped_year)} skipped by year gate (unclear copyright)")
    if skipped_quality:
        print(f">> {len(skipped_quality)} skipped by quality/junk gates")
        for t, why in skipped_quality[:12]:
            print(f"     {why:26s} {t[:58]}")

    # Cap each category at its own `take`. This is where the old collection-wide quota starved
    # late categories: the poster room came out 74/74 Mucha with zero Toulouse-Lautrec, and
    # ukiyo-e was 100% Hokusai with no Hiroshige. A per-category cap cannot starve, because
    # categories no longer compete for one budget.
    #
    # Two things happen before the cap, both learned from the patents contact sheet:
    #   1. collapse multi-sheet uploads of ONE work to their first sheet
    #   2. take an evenly-spaced sample rather than the alphabetical head
    by_cat: dict[tuple[str, str], list] = {}
    capped: list = []
    for u in usable:
        if u[2]:
            capped.append(u)                       # curated: never capped, never sampled
        else:
            by_cat.setdefault((u[0]["id"], u[4]), []).append(u)

    collapsed_figures = 0
    for key, items in by_cat.items():
        groups: dict[str, list] = {}
        for u in items:
            groups.setdefault(work_group(u[1]), []).append(u)
        firsts = [g[0] for g in groups.values()]
        collapsed_figures += len(items) - len(firsts)
        capped += spread(firsts, takes.get(key, 0))
    if collapsed_figures:
        print(f">> {collapsed_figures} extra sheets of an already-included work collapsed")

    # Restore the original plan order so rooms read in category order, not dict order.
    order = {id(u): n for n, u in enumerate(usable)}
    usable = sorted(capped, key=lambda u: order[id(u)])

    # Interleave the swept works by source category so that a room reads Hokusai, Hiroshige,
    # Kuniyoshi, Hokusai … and so that a budget cut-off trims every category, not the last one.
    buckets: dict[tuple[str, str], list] = {}
    curated_commons: list = []
    for u in usable:
        if u[2]:
            curated_commons.append(u)
        else:
            buckets.setdefault((u[0]["id"], u[4]), []).append(u)
    interleaved: list = []
    while buckets:
        for key in list(buckets):
            interleaved.append(buckets[key].pop(0))
            if not buckets[key]:
                del buckets[key]

    print(f">> {len(usable)} pass the license gate; {len(skipped_license)} rejected")
    for c in cols:
        n_cur = sum(1 for u in curated_commons if u[0]["id"] == c["id"])
        n_swp = sum(1 for u in interleaved if u[0]["id"] == c["id"])
        n_url = len(c["_urls"])
        print(f"   {c['id']:14s} canon={n_cur:4d} museum={n_url:4d} swept={n_swp:4d}")
    if args.dry_run:
        for t, lic in skipped_license[:25]:
            print(f"   rejected: {lic:28s} {t[:70]}")
        return 0

    # ---- one queue, round-robin across rooms --------------------------------
    # Curated works lead each room, then museum URLs, then the swept remainder. The direct-URL
    # works used to be fetched in a loop of their own BEFORE any Commons work, so a 337-work
    # CC0 Lautrec room would consume the entire byte budget and every later room came out
    # empty. Round-robin means a budget stop degrades all rooms evenly, and we say which.
    room_jobs: dict[str, list[dict]] = {c["id"]: [] for c in cols}
    for c in cols:
        cid = c["id"]
        room_jobs[cid] = (
            [dict(kind="commons", cid=cid, identity=full_slug(t), file=t, curated=True,
                  cat=cat, info=i, override=c["_overrides"].get(t))
             for cc, t, curated, i, cat in curated_commons if cc["id"] == cid]
            + [dict(kind="url", cid=cid, identity=spec["slug"], curated=True,
                    cat="__museum__", spec=spec) for spec in c["_urls"]]
            + [dict(kind="commons", cid=cid, identity=full_slug(t), file=t, curated=False,
                    cat=cat, info=i, override=None)
               for cc, t, curated, i, cat in interleaved if cc["id"] == cid]
        )

    # Dedupe on IDENTITY (the full, untruncated name), not on the truncated filename slug.
    # Identity collapses `Foo.jpg` / `Foo.tif` — one scan uploaded twice — into one work,
    # which is what we want. The truncated slug ALSO collapsed distinct works that happen to
    # share 58 characters, which is not.
    queue: list[dict] = []
    seen_identity: dict[str, str] = {}
    taken: dict[str, str] = {}
    dupes: list[tuple[str, str, str]] = []
    collisions: list[str] = []
    lists = [room_jobs[c["id"]] for c in cols]
    for row in range(max((len(x) for x in lists), default=0)):
        for lst in lists:
            if row >= len(lst):
                continue
            job = lst[row]
            ident = job["identity"]
            if ident in seen_identity:
                dupes.append((ident, seen_identity[ident], job["cid"]))
                continue
            seen_identity[ident] = job["cid"]
            slug = unique_slug(ident, taken)
            if slug != ident[:58]:
                collisions.append(slug)
            taken[slug] = ident
            job["slug"] = slug
            queue.append(job)
    if dupes:
        print(f">> {len(dupes)} duplicate works dropped (same scan reached twice)")
        for s, first, second in dupes[:8]:
            print(f"     {s[:50]:52s} kept in {first}, dropped from {second}")
    if collisions:
        print(f">> {len(collisions)} distinct works needed a hash-suffixed slug (58-char clash)")

    # ---- fetch, score, emit -------------------------------------------------
    per_collection: dict[str, list[dict]] = {c["id"]: [] for c in cols}
    used = 0
    dropped_score: list[tuple[str, float]] = []
    skipped_budget: list[dict] = []
    failed: list[tuple[str, str]] = []

    print(f">> fetching {len(queue)} works into a {args.budget_gb} GB budget …")
    for job in queue:
        if used >= budget:
            skipped_budget.append(job)
            continue

        slug = job["slug"]
        raw = os.path.join(args.cache, f"{slug}.img")
        if job["kind"] == "url":
            url, timeout, nap = job["spec"]["url"], 600, 0.5
        else:
            url, timeout, nap = (job["info"].get("thumburl") or job["info"]["url"]), 240, 0.8
        try:
            if not os.path.exists(raw):
                with open(raw, "wb") as fh:
                    fh.write(_get(url, timeout=timeout))
                time.sleep(nap)                       # be a good Commons/museum citizen

            sc = score_image(raw)
            if not job["curated"] and sc["score"] < args.min_score:
                dropped_score.append((slug, sc["score"]))
                continue

            entry = emit(raw, slug, args.outdir, not args.no_sharpen)
        except Exception as e:  # noqa: BLE001 - one bad work must not lose the run
            print(f"!! {slug}: {e}", file=sys.stderr)
            failed.append((slug, str(e)[:60]))
            # A truncated download is worse than none: it would be cached and reused forever.
            if os.path.exists(raw) and os.path.getsize(raw) < 20_000:
                os.remove(raw)
            continue

        size = bytes_of(args.outdir, entry)
        used += size
        cid = job["cid"]

        if job["kind"] == "url":
            s = job["spec"]
            entry.update(title=s["title"], artist=s["artist"], date=clean_date(s.get("date")),
                         license=s["license"], credit=s["credit"], source=s["source"])
        else:
            i, ov, title = job["info"], job["override"], job["file"]
            if ov:
                # The canon carries a human title and the painter's name; Commons metadata
                # carries a filename and, on a photographed work, the photographer's.
                entry.update(title=ov["title"], artist=ov["artist"],
                             date=clean_date(ov.get("date")),
                             license=ov.get("license") or licensed(i)[1],
                             credit=ov.get("credit") or "Wikimedia Commons")
            else:
                entry.update(title=clean_title(_meta(i, "ObjectName") or title),
                             artist=(_meta(i, "Artist") or "Unknown")[:80],
                             date=clean_date(_meta(i, "DateTimeOriginal")),
                             license=licensed(i)[1],
                             credit=_meta(i, "Credit")[:120] or "Wikimedia Commons")
            entry["source"] = ("https://commons.wikimedia.org/wiki/File:"
                               + urllib.parse.quote(title.replace(" ", "_")))

        entry.update(id=slug, collection=cid, curated=job["curated"], source_category=job["cat"],
                     score=sc, verdict=verdict(sc), bytes=size)
        per_collection[cid].append(entry)
        print(f"   [{sc['score']:.3f}] {cid:13s} {entry['title'][:40]:42s} "
              f"{size/1e6:5.1f}MB  {job['cat'][:22]:24s}")

    # No silent caps: say exactly what the byte budget cost, and where.
    if skipped_budget:
        by_room: dict[str, int] = {}
        for job in skipped_budget:
            by_room[job["cid"]] = by_room.get(job["cid"], 0) + 1
        print(f"\n!! budget exhausted — {len(skipped_budget)} works never fetched:",
              file=sys.stderr)
        for cid, n in sorted(by_room.items(), key=lambda kv: -kv[1]):
            print(f"     {cid:14s} {n:4d} skipped", file=sys.stderr)
    if failed:
        print(f"\n!! {len(failed)} works failed to fetch/emit:", file=sys.stderr)
        for slug, why in failed[:12]:
            print(f"     {slug[:46]:48s} {why}", file=sys.stderr)

    # ---- manifest -----------------------------------------------------------
    # Insertion order, curated first. NOT sorted by score: the score is a caption label and
    # ranking by it just puts the highest-contrast work first (see the module docstring).
    # Canon order is art-historical order, which is a better reading order than any metric.
    works = []
    for c in cols:
        got = sorted(per_collection[c["id"]], key=lambda w: not w["curated"])
        works.extend(got)

    manifest = {
        "panel": {"portrait": list(PORTRAIT), "landscape": list(LANDSCAPE), "dpr": 1},
        "collections": [{"id": c["id"], "name": c["name"], "why": c["why"],
                         "count": len(per_collection[c["id"]])} for c in cols],
        "works": works,
        "stats": {"works": len(works), "bytes": used,
                  "rejected_license": len(skipped_license),
                  "rejected_quality": len(skipped_quality),
                  "dropped_low_score": len(dropped_score),
                  "skipped_over_budget": len(skipped_budget),
                  "failed": len(failed)},
    }
    # A --collections run builds a PARTIAL corpus. Writing it to gallery.json would silently
    # delete every other room from the manifest while their images sit on disk as orphans.
    man = os.path.join(os.path.dirname(args.outdir), "gallery.json")
    if wanted and os.path.exists(man):
        man = os.path.join(os.path.dirname(args.outdir),
                           "gallery." + "-".join(sorted(wanted))[:40] + ".json")
        print(f"!! partial build (--collections): NOT overwriting gallery.json", file=sys.stderr)
    with open(man, "w") as f:
        json.dump(manifest, f, indent=1)

    # Every build re-decides which works are in. Files emitted by a PREVIOUS build whose work
    # is no longer selected sit in outdir forever — 1.75 GB of them after the v4 reshuffle —
    # and pg-sync-scenes.sh would happily stream them to the device.
    if not wanted:
        referenced = {v["file"] for w in works for v in w["variants"].values()}
        orphans = [f for f in os.listdir(args.outdir) if f not in referenced]
        freed = sum(os.path.getsize(os.path.join(args.outdir, f)) for f in orphans)
        if orphans and args.prune:
            for f in orphans:
                os.remove(os.path.join(args.outdir, f))
            print(f">> pruned {len(orphans)} orphaned files from a previous build "
                  f"({freed/1024**3:.2f} GB)")
        elif orphans:
            print(f"!! {len(orphans)} orphaned files ({freed/1024**3:.2f} GB) — pass --prune",
                  file=sys.stderr)

    print(f"\n>> {len(works)} works, {used/1024**3:.2f} GB of {args.budget_gb} GB")
    for c in cols:
        print(f"     {c['id']:14s} {len(per_collection[c['id']]):4d}")
    print(f">> {len(skipped_license)} license-rejected, {len(skipped_quality)} quality/junk, "
          f"{len(skipped_budget)} over budget, {len(failed)} failed")
    print(f">> wrote {man}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

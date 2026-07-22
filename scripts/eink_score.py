"""Score how well an image should reproduce on E Ink Gallery 3 (CMYW).

Used by build-gallery.py to rank candidate artworks. The weights encode what we know
about this panel (LOG.md, docs/DISPLAY-INTERNALS.md, docs/PLAYGROUND-TESTS.md):

  * ~8-16 native gray levels; smooth low-contrast gradients band.
  * CMYW subtractive ink set: reds/oranges/yellows land close to intent; saturated
    blues and greens are desaturated and go dark. A saturated cyan-blue is the single
    worst case.
  * Darker white point than paper, so low-key images lose their shadows into mud.
    High-key, high-local-contrast art reads far better.
  * No backlight and hard-edged ink: flat colour fields with crisp boundaries
    (woodblock prints, posters, comics) beat continuous-tone photography.

So the score rewards: contrast, edge density, palette flatness, a mid-to-high key, and
hues inside the gamut. It is a heuristic for RANKING candidates, not a physical model —
the panel is the authority, and `gallery.json` records every component so a bad ranking
can be argued with rather than trusted.
"""
from __future__ import annotations

from PIL import Image, ImageFilter

# Work at a small fixed size: we are measuring image statistics, not detail.
ANALYSIS_PX = 320


def _prep(im: Image.Image) -> Image.Image:
    im = im.convert("RGB")
    im.thumbnail((ANALYSIS_PX, ANALYSIS_PX), Image.LANCZOS)
    return im


def _contrast(gray: Image.Image) -> float:
    """Std-dev of luminance, normalised. Flat/washed art scores low."""
    hist = gray.histogram()
    total = sum(hist) or 1
    mean = sum(i * n for i, n in enumerate(hist)) / total
    var = sum((i - mean) ** 2 * n for i, n in enumerate(hist)) / total
    return min(1.0, (var ** 0.5) / 72.0)


def _key(gray: Image.Image) -> tuple[float, float]:
    """Mean luminance, and a score peaking in the mid-to-high key band."""
    hist = gray.histogram()
    total = sum(hist) or 1
    mean = sum(i * n for i, n in enumerate(hist)) / total / 255.0
    # ideal 0.50-0.78; fall off outside. Dark art muddies; blown-out art has no ink.
    if mean < 0.50:
        score = max(0.0, 1.0 - (0.50 - mean) / 0.38)
    elif mean > 0.78:
        score = max(0.0, 1.0 - (mean - 0.78) / 0.20)
    else:
        score = 1.0
    return mean, score


def _edges(gray: Image.Image) -> float:
    """Mean edge magnitude. Hard-edged ink art (prints, posters) scores high."""
    e = gray.filter(ImageFilter.FIND_EDGES)
    hist = e.histogram()
    total = sum(hist) or 1
    mean = sum(i * n for i, n in enumerate(hist)) / total
    return min(1.0, mean / 26.0)


def _flatness(im: Image.Image) -> float:
    """Share of pixels held by the 8 most common colours after 32-colour quantisation.
    Flat-colour art (ukiyo-e, posters) concentrates; photographs spread out."""
    q = im.quantize(colors=32, method=Image.MEDIANCUT)
    counts = sorted(q.histogram()[:32], reverse=True)
    total = sum(counts) or 1
    return sum(counts[:8]) / total


def _gamut(im: Image.Image) -> tuple[float, float]:
    """Fraction of pixels that are saturated AND cool-hued (the CMYW failure zone),
    and a score that punishes it. Hue 150-290 deg covers cyan->blue->violet."""
    hsv = im.convert("HSV")
    h, s, v = hsv.split()
    hd, sd, vd = h.getdata(), s.getdata(), v.getdata()
    bad = 0
    lit = 0
    for hh, ss, vv in zip(hd, sd, vd):
        if vv < 40:          # near-black pixels carry no hue information
            continue
        lit += 1
        deg = hh * 360 / 255
        if ss > 150 and 150 <= deg <= 290:
            bad += 1
    frac = bad / lit if lit else 0.0
    return frac, max(0.0, 1.0 - frac * 3.2)


WEIGHTS = {
    "contrast": 0.26,
    "edges": 0.22,
    "flatness": 0.20,
    "key": 0.16,
    "gamut": 0.16,
}


def score_image(path: str) -> dict:
    """Return the composite e-ink suitability score plus every component."""
    with Image.open(path) as raw:
        im = _prep(raw)
    gray = im.convert("L")

    contrast = _contrast(gray)
    mean_lum, key = _key(gray)
    edges = _edges(gray)
    flat = _flatness(im)
    bad_frac, gamut = _gamut(im)

    parts = {"contrast": contrast, "edges": edges, "flatness": flat, "key": key, "gamut": gamut}
    total = sum(WEIGHTS[k] * v for k, v in parts.items())

    return {
        "score": round(total, 4),
        "contrast": round(contrast, 3),
        "edges": round(edges, 3),
        "flatness": round(flat, 3),
        "key": round(key, 3),
        "mean_luminance": round(mean_lum, 3),
        "gamut": round(gamut, 3),
        "out_of_gamut_fraction": round(bad_frac, 3),
    }


def verdict(s: dict) -> str:
    """One-line human summary for the manifest / caption."""
    bits = []
    if s["flatness"] > 0.72:
        bits.append("flat colour fields")
    if s["edges"] > 0.55:
        bits.append("hard edges")
    if s["contrast"] > 0.62:
        bits.append("strong contrast")
    if s["out_of_gamut_fraction"] > 0.14:
        bits.append("saturated blues may go grey")
    if s["mean_luminance"] < 0.42:
        bits.append("dark — shadows may muddy")
    if s["mean_luminance"] > 0.82:
        bits.append("very high key")
    return ", ".join(bits) if bits else "middling — should read like a matte print"

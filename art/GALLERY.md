# The Gallery

A large, browsable art gallery for the reMarkable Paper Pro Move, built on what the test
battery taught us about the panel. Not a test — but it doubles as the most honest colour
test in the repo.

## Build it

```bash
python3 scripts/build-gallery.py --budget-gb 4.5   # fetch, license-gate, score, fit
python3 scripts/gen-eink-art.py                    # generate pieces made FOR the panel
sh scripts/pg-sync-scenes.sh                       # stream to device (size-diffed, tarred)
```

Images are **gitignored** (multiple GB, and we don't redistribute museum scans).
the playground (not published — see `PROVENANCE.md`) **is** committed: it records every work's provenance,
licence, credit, source URL, and e-ink score. The gallery is reproducible from the scripts.

## Using it on device

Open **Playground → Art Gallery**.

| gesture | effect |
|---|---|
| tap left third | previous work |
| tap right third | next work |
| tap centre | caption on/off |
| **☰ ROOMS** | pick a collection |
| **⤢ ZOOM** | 1:1 detail view, drag to pan |

Each page turn full-flashes the panel a few times. That is the Gallery 3 colour develop
sequence, not a bug. Tap, wait, look.

## Why three variants per work

`devicePixelRatio` is **1**, so a work displayed at 954 px wide cannot reveal more than
954 px of detail — storing a 6000 px scan to show at 954 is invisible. So each work ships:

- **portrait** fit (954×1696) and **landscape** fit (1696×954) — the device rotates, and
  the scene re-sources by binding to `width > height`. Nothing is resampled at runtime.
- **detail** (long edge ≤4000 px, JPEG q92) — shown 1:1 in the zoom view, where 264 PPI
  genuinely resolves brushwork. This is what the disk budget actually buys.

## Where the works come from

Three hand-curated sources. **Nothing is selected by a metric.**

| source | what it is | script |
|---|---|---|
| `canon` | a hand-written list of works, resolved to the best Commons scan | `resolve-canon.py` |
| `museum` | CC0 museum APIs (Art Institute, the Met): structured metadata, better scans | `fetch-museum.py` |
| `categories` | a Commons category sweep, capped at `take`, kept in category order | `build-gallery.py` |

`canon` exists because Commons filenames are not titles — the Ghent Altarpiece's file is
`Lamgods open.jpg` — and because ranking a search by pixel count returns **photographs of
paintings** ahead of flat scans: a framed *Young Hare* on a gallery wall, a keystoned
*School of Athens*, and Henry Bone's copy of a Titian instead of the Titian. The resolver
requires the **painter's** name in the file's `Artist` metadata, which rejects all three.

`museum` exists because Commons categories are folk taxonomies, so curating from them is
regex whack-a-mole against tombs, murals and auction catalogues. A museum API has an
`is_public_domain` field.

**Always eyeball a contact sheet before shipping a room:** `scripts/contact-sheet.py`.
Verify the category names first — `build-gallery.py --probe-categories` — because a wrong
name yields zero files silently, and "Songs of Innocence and of Experience" is the book's
title but not its category (Commons drops the second *of*).

## The e-ink score is a label, not a filter

`scripts/eink_score.py` scores each work on contrast (0.26), edges (0.22), flatness (0.20),
key (0.16) and gamut (0.16), and every component lands in `gallery.json` and in the caption.

It **does not select anything.** Measured against the corpus, it is a contrast meter:
`contrast` alone explains **46%** of the variance; `edges`, `gamut` and `key` sit at their
ceiling for 70–81% of works; and `flatness` cannot tell a Hokusai (0.36) from a Vermeer
(0.35). Selecting on it selected high-contrast art and called that taste. `--min-score`
defaults to `0`; raise it only to reproduce an old build.

The panel is the authority, and the reading order is the canon's — art-historical — not any
metric's descending sort.

## Colour preparation

Contain-fit with Lanczos, **never upscaled**. Then a light unsharp mask (downscaling
softens, and edge crispness matters more on ink than on a backlit panel), a midtone gamma
lift, and a saturation boost — practitioners measuring ACeP/Spectra panels report a gamut
smaller than cheap CMYK print and that quantisation visibly whitewashes colour.

Our boost (`SATURATION = 1.28`) is far below the 1.6–3× those writeups recommend, because
they dither to a 6–7 colour palette themselves while **Gallery 3 halftones internally**.
This is a judgement call, not a measurement. Revisit once the colour scenes are graded.

## Licensing — read before adding works

The gate accepts only Public Domain / CC0 / CC-BY(-SA). Two deliberate exceptions and
cautions, both recorded per-work in `gallery.json`:

- **NASA/JPL "Visions of the Future"** are **NOT public domain.** JPL is Caltech-operated,
  so 17 USC §105 does not automatically apply. The JPL Image Use Policy permits use **with
  credit** — "Courtesy NASA/JPL-Caltech" — which the manifest carries.
- **Pulp sci-fi covers** are PD by copyright **non-renewal**, and only unambiguously so
  **through 1930**. 1931–1963 is renewal-dependent per issue, and Commons' PD tags are
  community claims, not adjudications. `max_year=1930` enforces this; undated files are
  skipped.
- **Dalí's *The Persistence of Memory*** (the melting clocks) is under copyright until
  ~2060 and is deliberately absent. Bosch's *Garden of Earthly Delights* takes the
  surrealist slot.

Three things are deliberately **excluded** rather than filed optimistically:

- **Soviet posters.** Russian term is life+70, Commons' `PD-Soviet` tag is contested, and
  the URAA can restore US copyright. That is a per-work adjudication we cannot read out of
  `extmetadata`, so the propaganda room is WWI + WWII-US only.
- **Gallica / BnF Lautrec.** The deepest lithograph trove, but non-commercial with required
  credit — not CC0. The Lautrec room is AIC + Met only, so nothing in it needs an asterisk.
- **Bourgery's anatomy plates** under `Licence Ouverte` (the French open licence, from BIU
  Santé) are rejected by the gate. This is conservative, not settled: Etalab presents the
  licence as CC-BY-compatible. It costs the anatomy room ~17 plates. Left as a maintainer decision.

## Rooms

Curated for what the panel does well, not for art-historical tidiness.

`ukiyo-e` · `retro-future` · `tarot` · `poster` · `comics` · `pattern` · `cosmos` ·
`nature-forms` · `anatomy` · `blossfeldt` · `cyanotype` · `blake` · `patents` ·
`propaganda` · `lautrec` · `modern` · `masters` · `manuscript` · `maps` · `made-for-eink`

Some are bets on the panel's strengths — `patents` is pure black line on white, the one
room where nothing is compromised; `blossfeldt` is monochrome, so there is no colour to
lose. Two are deliberate stress tests: `masters` (oil paint's dark grounds and subtle
glazes are exactly what a grey white point muddies — judge the panel by how much of Vermeer
survives) and `cyanotype` (Anna Atkins' Prussian blue sits in the gamut's weakest corner;
expect the panel to mute it).

**`made-for-eink`** is generated against the panel's real limits (flat CMYW-safe fields,
hard edges, Atkinson dithering where a gradient is unavoidable). Atkinson, not
Floyd–Steinberg: it propagates only 6/8 of the error, so it clips clean and holds its
texture under partial refresh.

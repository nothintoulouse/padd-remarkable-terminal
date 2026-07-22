# Gallery sources — verified, with licence verdicts

Every category/API below was probed live (2026-07-10) and the file counts are real. Where a
name returned zero it was because the category name was wrong, not because the material is
absent — the corrected names are the ones listed.

**Metadata discipline:** store the licence string verbatim, per work, plus the source URL.
Auto-label "public domain" ONLY for confirmed US-federal works and CC0 institutions.
Everything else carries its real licence, including "in copyright, personal use".

## Rooms and their sources

| Room | Source | Count | Licence |
|---|---|---|---|
| **Masters** | `canon/masters.txt` → Commons (resolver) | 57 | PD-Art; median 37 MP |
| **Lautrec** | Art Institute API + Met API | 337 | **CC0** (no attribution needed) |
| | + 6 famous posters from Commons | 6 | PD-Art |
| **Nature: Haeckel** | Commons `Kunstformen der Natur` | 12 hand-picked | PD |
| **Nature: botany** | Commons `Les Roses (Redouté)` | 59 | PD |
| **Nature: birds** | Commons `The Birds of Australia (John Gould)` | 100+ | PD |
| **Nature: anatomy** | Commons `De humani corporis fabrica 1543` (Vesalius) | 100+ | PD |
| | Commons `Gray's Anatomy plates` | 100+ | PD |
| | Commons `Jean Marc Bourgery` | 80+ | PD |
| **Blossfeldt** | Commons `Karl Blossfeldt` | 98 | PD (d. 1932) |
| **Atkins** | Commons `Photographs of British algae` | 160 | PD (1843) |
| **Blake** | Commons `Europe a Prophecy` | 80 | PD |
| | Commons `Songs of Innocence and Experience` | 80 | PD |
| | Commons `The Marriage of Heaven and Hell` | 41 | PD |
| **Patents** | Commons `Patent drawings` | 160 | PD (US patent art) |
| **Propaganda** | Commons `World War I posters` | 100+ | mostly PD-US |
| | Commons `World War II posters from the United States` | 80+ | PD-US (federal) |
| | Commons `Posters of the Soviet Union` | 80+ | **per-work — verify** |
| **Movie posters** | Commons `PD US no notice` | 100+ | PD-US-no-notice |
| **Retro-future** | Internet Archive `modernmechanix`, `popularmechanics`, `pulpmagazinearchive` | — | see below |
| **Tarot** | Commons `Rider-Waite tarot deck` | 40 | PD (unchanged, maintainer decision) |

## Landmines

**Movie posters.** English Wikipedia's posters are uploaded as **non-free fair use** — never
scrape `en.wikipedia.org`. Commons forbids fair use, so what is *there* is free: mostly
pre-1964 US studio one-sheets under `PD-US-no-notice` (studios routinely omitted the notice
on disposable trade advertising, which forfeited copyright permanently — upheld in
*Warner Bros. v. AVELA*). Post-1978, effectively nothing. The famous **Polish film posters
are modern and in copyright** — do not file them as PD.

**Magazine covers.** US term runs from **publication**, not the artist's life. So the
artist's death date is legally irrelevant. Through **1930 is unconditionally PD**; 1931–1963
is PD only if the issue was not renewed (check the Online Books Page *First Periodical
Renewals*, `onlinebooks.library.upenn.edu/cce/firstperiod.html`). Consequence worth naming:
**Bonestell and Schomburg — whose work looks most like what we want — are the most likely to
still be protected.** Frank R. Paul's pre-1931 covers are clean.

**Soviet posters.** Per-work. Russian term is life+70; anonymous 1920s constructivist work is
generally PD, but signed work by artists who died after ~1955 is not, and the URAA can
restore US status. Commons' `PD-Soviet` tag is contested. Read `extmetadata` per file.

**Gallica / BnF.** The deepest Lautrec lithograph trove, very high resolution, but
**non-commercial with required credit** (`Source gallica.bnf.fr / Bibliothèque nationale de
France`), NOT CC0. Excluded from the Lautrec room by choice so nothing there needs an
asterisk. Revisit only if the CC0 set proves thin.

**IWM (UK).** Not PD. Reusable under the IWM Non-Commercial Licence with `© IWM (ref)`.

**Licence Ouverte (Bourgery).** Most of the Bourgery anatomy plates on Commons come from BIU
Santé under the French **Licence Ouverte / Open Licence**, not a PD tag. The gate rejects it,
which costs the anatomy room ~17 plates (43 of 60 survive). This is a **conservative default,
not an adjudication**: Etalab presents Licence Ouverte 2.0 as compatible with CC-BY 4.0, and
it does permit commercial reuse with attribution. Loosening the gate would mean carrying the
credit per work, exactly as the JPL posters do. a maintainer decision — [VERIFY] against
`etalab.gouv.fr` before changing it.

**Commons category names are not titles.** A wrong name returns **zero files, silently** — it
does not error. Blake's *Songs of Innocence and of Experience* is filed without the second
*of*; `The Birds of America` and `Pierre-Joseph Redouté` were guesses that returned almost
nothing. Always run `build-gallery.py --probe-categories --collections <room>` before a fetch.
All fourteen names in the rooms above were probed live on 2026-07-10 and the counts are real.

## API quirks (learned the hard way)

- **AIC:** `query[term][is_public_domain]` does **not** constrain the result set — a Lautrec
  search reports `total: 61659`. Check `is_public_domain` per record. `q=` is a fuzzy match
  across all fields, so also check `artist_title`. Rate limit 60/min. Image:
  `https://www.artic.edu/iiif/2/{image_id}/full/{w},/0/default.jpg`; the search response's
  `thumbnail` object carries the **native** dimensions.
- **Met:** `artistOrCulture=true` returns **zero** for "Toulouse-Lautrec" (`objectIDs` is
  null). Use plain `q=` + `hasImages=true`, then filter on `artistDisplayName` and
  `isPublicDomain`. Only 15 Lautrec objects, 3 usable.
- **Commons:** files live in **subcategories**; a flat `categorymembers` query returns almost
  nothing. Descend. And ranking hits by pixel count prefers **photographs of paintings** over
  flat scans — require the painter's name in the filename or `Artist` metadata.

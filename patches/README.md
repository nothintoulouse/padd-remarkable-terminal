# Patches — GPL-2.0 change notice

## `literm-eink-colourtable.patch`

**Derived from:** [asivery/rm-literm](https://github.com/asivery/rm-literm)
**Upstream tag:** `v0.1.6`
**Upstream file modified:** `parser.cpp`
**Upstream licence:** GNU General Public License, version 2 — see `../LICENSES/GPL-2.0.txt`
**Modified by:** Brayden Toulouse
**Date of modification:** 2026-07-07

This patch is a derivative work of rm-literm and is distributed under the **GPL-2.0**,
not under this repository's default MIT licence. This file is the change notice
required by GPLv2 §2(a).

### What was changed and why

On the E Ink Gallery 3 panel with a white background, mid-grey text is nearly
unreadable in the same conditions where black is crisp. Three changes address that:

1. **Removed the bold→bright foreground promotion for 16-colour SGR (cases 30–37).**
   Upstream adds 8 to the colour index when the bold attribute is set, so *bold black*
   (index 0) becomes index 8 = `(127, 127, 127)`. Emphasis is still applied through
   font weight in `textrender.cpp`, so removing the promotion loses no information and
   restores contrast for every session without per-session colour hacks.
2. **Removed the same promotion in the 256-colour path** (`colorIndex += 8` for
   indices below 9), for the same reason.
3. **Darkened ColourTable index 8 ("bright black") from `(127,127,127)` to
   `(90,90,90)`.** That entry is used for dim/secondary text, TUI borders, and
   git-diff context. Indices 7 and 15 were deliberately left alone, because those
   light greys also serve as default background colours.

### Reproducing the build

`../scripts/build-literm.sh` clones rm-literm at tag `v0.1.6`, applies this patch, and
builds inside `eeems/remarkable-toolchain:latest-rmpp` — the same container image
upstream CI uses. Build serially: `make -j` races the `xovi.h` generation step.

The build requires Docker and produces an aarch64 shared object.

### Why no binary is shipped here

A compiled artifact built from this patch is a modified GPL-2.0 work. Distributing it
would trigger GPLv2 §3 — the complete corresponding source for *that exact binary*
must accompany it (or a valid written offer must). Rather than partially satisfy that,
this repository ships **no binary**: only the patch, the exact upstream tag, and a
reproducible build.

If you decide to publish a binary release later, it must be accompanied by: the exact
upstream source at `v0.1.6`, this patch, `build-literm.sh`, the full GPL-2.0 text, and
these change notices.

### Unresolved: relationship to the public fork

A public fork exists at `nothintoulouse/rm-literm` carrying a branch named
`padd-eink-crisp`. **It has not been demonstrated that this branch and this `v0.1.6`
patch are the same change set.** They are recorded here as separate artifacts and are
deliberately not conflated. Resolve the relationship (and, if they diverge, say which
one a binary was built from) before pointing anyone at the fork as the corresponding
source for anything.

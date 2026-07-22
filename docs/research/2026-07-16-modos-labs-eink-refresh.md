# Modos Labs — what transfers to PADD, what doesn't

**Date:** 2026-07-16
**Question:** Do any Modos Labs technologies inform or control refresh on the rMPPM?
**Method:** deep-research fan-out (102 agents, adversarial 3-vote verification), cross-referenced
against `docs/DISPLAY-INTERNALS.md`.

**Bottom line:** none of Modos' *code* is deployable — Caster **is** an EPDC, it doesn't talk to
one. But Modos independently validated the exact control model reMarkable's own
`libqsgepaper` already exposes, and that validation is worth more than the code would have been.
It turns Route B (rebuild `literm.so`, PR #15) from "a thing we could try" into "the known-correct
shape, proven by someone who built the panel driver from scratch."

---

## 1. Repo inventory (finding #1, #2, #3 — all high confidence, 3-0)

Five repos, not the set the question assumed:

| Repo | What | License | Stars |
|---|---|---|---|
| **Glider** | E-ink monitor controller board (the product) | Other / CERN-OHL-S | 2478 |
| **Caster** | Verilog EPD controller gateware | CERN-OHL-P v2 (core) | 291 |
| **Lancer** | — | — | 66 |
| **glider-api** | — | — | 25 |
| **Concept-Designs** | — | — | 10 |

**There is no `Latency-Test` repo** — probed all casings, 404 across the board (GitHub redirects
renamed repos, so 404 means it never existed here). Any latency work lives upstream at
`gitlab.com/zephray/caster`, which is canonical; GitHub is a mirror.

Caster: authored ~95% by Wenting Zhang (zephray, Modos Tech Inc), created 2021-11-16, 116 commits,
still pushed 2026-07-11, **zero releases and zero tags**. Licensing is not monolithic — core is
CERN-OHL-P v2, `sim/` is MIT, Xilinx DDR/FIFO/PLL IP cores are carved out under Xilinx terms.

### Why none of it is deployable here

Caster's top-level port list, verbatim from `rtl/caster.v`:

```verilog
output wire epd_gdoe, epd_gdclk, epd_gdsp, epd_sdclk, epd_sdle, epd_sdoe,
output wire [15:0] epd_sd, epd_sdce0
```

Those are **gate-driver and source-driver lines**. Caster emits raw panel timing into a
controller-less panel. It doesn't layer on top of an EPDC — it replaces one. Its only build target
is Spartan-6 on the legacy ISE toolchain (`caster.xise`, `constraint.ucf`, MIG DDR3 `.xco`); there
is no ECP5/Artix/Efinix sibling. Glider is the matching board: Spartan-6 LX16 + DDR3-800 framebuffer
+ STM32H750 + DisplayPort-Alt-Mode input + ±15V/1A e-paper PMIC.

On the rMPPM the panel is driven by fixed vendor silicon behind `imx-drm` → `imx-lcdifv3-crtc` →
`cumulus-panel`. There is no insertion point. **Q3's hardware half is closed: nothing in Caster's
RTL or Glider's PCB is usable.**

---

## 2. What DOES transfer — the per-region mode model (finding #4, high, 3-0)

This is the payload. Caster's `OP_EXT_SETMODE`:

- A rectangle is defined by `CSR_OP_LEFT/RIGHT/TOP/BOTTOM` (hi/lo pairs).
- `OP_EXT_SETMODE` optionally white-flashes that rect for `op_length` frames, then latches the mode
  in `op_param`.
- Mode is **per-pixel state stored in VRAM** — a property of a screen rectangle, not a flag on a
  draw call.
- Rect/param/cmd are double-buffered and latched at vsync (`caster.v:269-295`) to avoid tearing.

Verified at source (`pixel_processing.v:176-179`, `caster.v:364`, `sim/intapi.cpp:69-79`). Note:
the `defines.vh` comment claiming "op_param frames" is **stale and contradicted by the RTL** —
`op_length` is the frame count, `op_param` is the mode. Don't cite that comment.

### The mapping that matters

`docs/DISPLAY-INTERNALS.md:210-228` already documents our device's surface:

```
EPContentMap::setTypeForRect(QRect, EPContentType)   // Mono | FastGrayscale | Color
EPScreenModeMap::setModeForRegion(QRegion, EPScreenMode)
```

That is **structurally the same model as `OP_EXT_SETMODE`**: assign a persistent update mode to a
screen rectangle. reMarkable and Modos arrived at the same abstraction independently. So our API
isn't a limited vendor afterthought — it's the shape a from-scratch EPDC designer also chose. That
materially raises confidence that `setTypeForRect` is the right lever rather than a dead end.

### Mode taxonomy (finding #5, medium, 2-1)

Caster defines eight modes, and **notably does not use E Ink's A2/DU/GC16 naming**:

```
SETMODE_MANUAL_LUT_NO_DITHER(0)  MANUAL_LUT_BLUE_NOISE(1)
FAST_MONO_NO_DITHER(2)  FAST_MONO_BAYER(3)  FAST_MONO_BLUE_NOISE(4)
FAST_GREY(5)  AUTO_LUT_NO_DITHER(6)  AUTO_LUT_BLUE_NOISE(7)
```

**Dithering is bound to the region's mode, not an independent global knob** — dither selection
travels with the mode as per-pixel state. `bayer_dithering.v`, `blue_noise_dithering.v`,
`error_diffusion_dithering.v` and `noise.mem` all exist in-tree.

Downgraded to medium for three imprecisions the verifier caught: it is *not* a clean cross-product
(MANUAL_LUT and AUTO_LUT have no Bayer variant, FAST_GREY has no dither variant,
`error_diffusion_dithering.v` has no corresponding SETMODE, `USE_BLUE_NOISE` is a commented-out
build-time switch); "GC16 mode" *does* appear once in an `OP_EXT_REDRAW` comment; and forced-B/W-
during-clearing covers fast grey too, not just fast mono. **"Fast mono ≈ A2" is our analogy, not a
source statement.**

Relevant to us: we have **no dithering config at all** (DISPLAY-INTERNALS.md:143 — KOReader has its
own engine; our stack has nothing). Caster says that's a mode-level property, so if we ever get
mode control we get the dither question with it, not separately.

---

## 3. The idle-promotion pattern (finding #6, high, 3-0) — the most portable idea

Modos ships **task-specific** refresh modes, not one generic path. From the Glider README
(corroborated by the Crowd Supply deep dive):

- "binary, 4-level grayscale, and 16-level grayscale output modes"
- "Latency-optimized binary and 4-level grayscale driving modes"
- "Hybrid automatic binary and 16-level grayscale driving mode" — which
  "switch[es] between the fast binary mode and slow greyscale mode automatically on a per-pixel
  basis... When the input image is changed, it switches to binary mode and does the update. When
  the image hasn't changed for a while, it re-renders the image in greyscale."

And explicitly task-tuned: *"Writing/Coding: Glider offers a low-latency, 4-level greyscale mode
specially tailored for typing."*

**This is the design precedent for PADD**: drive the terminal region in fast binary while keystrokes
arrive, promote to greyscale after an idle timeout. Someone who built the whole driver stack
concluded that typing wants fast-binary and settled content wants greyscale — which is exactly the
"coalesce redraws, then settle" instinct in DISPLAY-INTERNALS.md:189 (~4-8 Hz target), but with the
mode-switch made explicit rather than just rate-limiting.

It also reframes docs/LAB-NOTEBOOK.md:89 — your *"definitely darker but not as dark as the split-second true-black
on full refresh"* is precisely the fast-mode-vs-settled-mode distinction Modos handles with
idle-promotion. That symptom has a named solution shape now.

**Scope caveat the verifier insisted on:** this is precedent for the *pattern* only. It is **not**
evidence that equivalent mode switching is reachable through the rMPPM's vendor EPDC.

---

## 4. The reMarkable side is undocumented publicly (finding #7, medium, 2-1; finding #8, high, 3-0)

- remarkable.guide's device **Display page is an explicit stub**: "⚠️ FIXME. ⚠️ This page is just a
  stub that needs to be completed." There is exactly one Display page in the tree.
- Eeems-Org issue **#74 "Document rM Paper Pro" is still OPEN** since 2024-09-13, labeled
  documentation / help wanted — an acknowledged gap.
- Scoping caveat: this is true *of remarkable.guide only*. ddvk/remarkable2-framebuffer, FBInk, and
  asivery's rm-literm are public and document real behavior; they weren't fetched in this pass.
  The guide does document `/sys/class/backlight/rm_frontlight/brightness` (0-2047) with separate
  preset tables for Paper Pro **and** Paper Pro Move — frontlight, not refresh.

The rM1-era corpus (ichaozi/RemarkableFramebuffer, canselcik/libremarkable) documents i.MX6SL +
Carta ES103CS1 + **armv7** + mxcfb ioctls — different SoC family, panel generation, and
architecture. ~2017-era work predating rMPP/rMPPM and Gallery 3 entirely. Baseline and analogy,
**not a transferable driver path**. This independently confirms what DISPLAY-INTERNALS.md:68-74
already says.

### Two tempting ideas that were REFUTED 0-3 — do not carry these forward as fact

1. The `mxcfb_update_data` struct shape (waveform_mode GC16=0x0002, update_mode, temp 0x1001,
   update_marker) as "the API shape any software-side refresh tuning on a reMarkable would target."
   **Refuted.** Matches our own DISPLAY-INTERNALS.md:171-172 which already marks this REFUTED —
   do not reintroduce.
2. The "FrameBuffer Spy" `spy.so` LD_PRELOAD ioctl-logging technique as "directly applicable to a
   jailbroken rMPPM via XOVI." **Refuted as stated.** The idea is methodologically appealing and
   XOVI does give us LD_PRELOAD — but nothing established that the rMPPM's stack is MXCFB-compatible
   at all. Treat as an untested hypothesis, not a finding. (An LD_PRELOAD shim around
   *`libqsgepaper`'s C++ symbols* is a different and still-live idea — that's Route B, not this.)

---

## 5. Q5 (Gallery 3 vs Carta) — UNRESOLVED. Largest gap. (finding #9, low)

The research **failed to answer** whether Gallery 3 waveform behavior differs fundamentally from
Carta. Both candidate claims were refuted 0-3:

- "Glider/Caster explicitly targets Spectra/Gallery/Kaleido/Triton, so Modos' waveform knowledge
  covers the Gallery family" — **refuted 0-3**.
- The entire `inkwave` line collapsed: claims that the workflow is "read `.wbf` from panel SPI flash
  → convert to `.wrf` with inkwave → hand to the EPDC kernel module, i.e. waveform swapping is a
  software-level operation needing no custom hardware" (0-3), that inkwave's format gaps exclude
  Gallery 3 (0-3), and that inkwave contains no reMarkable/Gallery 3 references (0-3) were **all**
  refuted. The corpus produced no reliable position on inkwave either way.

Only defensible statement: Caster ships a `waveform/` directory, and the Glider README's open TODOs
concern **ACeP waveform mechanics and higher color counts** — signalling Modos itself treats
non-Carta multi-pigment waveforms as unfinished work. Gallery 3 is multi-pigment. So the honest read
is that Modos' waveform work is Carta-shaped and their own color-panel waveform story is incomplete.

**This matters for the parked waveform-file override** (DISPLAY-INTERNALS.md:227-228, the
`"Using user defined waveform file."` string). Q5 being open means we have no basis to believe a
hand-rolled Gallery 3 waveform is tractable. **Keep it parked.** Modos' precedent supports the
*mode-switching* lever, not the *waveform-authoring* lever.

---

## Recommendation

**Modos changes the priority of Route B, and nothing else.**

The one lever worth pulling is the one already identified: cherry-pick rm-literm **PR #15
(`EPScreenModeItem`)** and rebuild `literm.so`. Modos' contribution is confidence, not code — an
independent EPDC designer built the same per-region-mode abstraction reMarkable exposes, and shipped
the fast-mono-while-typing / greyscale-when-settled pattern as their flagship coding mode. That's
the strongest available evidence PR #15 is aimed at the right thing.

Concretely, in priority order:

1. **Measure first — close Q5-adjacent open item Q5/DISPLAY-INTERNALS.md:260-263.** We still have
   *zero* measured DU/GC16/color latency on the Move's actual panel; the numbers on record were
   formally refuted. Modos' whole design rests on latency deltas between modes. Without our own
   numbers we can't tune a coalesce rate or evaluate whether a mode switch helped. This is cheap and
   unblocks everything.
2. **Then PR #15**, with the Modos hybrid as the target behavior: `Mono`/`FastGrayscale` on the
   terminal rect while input is arriving, promote to `Color` after idle. `setTypeForRect` takes a
   `QRect` — so this is per-region by construction, same as Caster.
3. **Leave the waveform override parked.** Q5 unresolved + Modos' own ACeP TODOs = no basis.
4. **Don't chase the ioctl-spy route.** Refuted; and `literm.so` contains zero `EP*`/`drm` strings
   anyway (DISPLAY-INTERNALS.md:230-243) — there are no ioctls of ours to spy on.

## Sources

- https://github.com/orgs/Modos-Labs/repositories · https://api.github.com/orgs/Modos-Labs/repos
- https://github.com/Modos-Labs/Caster — `rtl/caster.v`, `rtl/defines.vh`, `rtl/pixel_processing.v`, `sim/intapi.cpp`
- https://gitlab.com/zephray/caster (canonical upstream)
- https://github.com/Modos-Labs/Glider — README
- https://www.crowdsupply.com/modos-tech/modos-paper-monitor/updates/a-technical-deep-dive-into-glider
- https://www.cnx-software.com/2025/08/06/fpga-based-modos-paper-dev-kit/
- https://spectrum.ieee.org/e-paper-display-modos
- https://remarkable.guide/devel/device/display.html · https://github.com/Eeems-Org/remarkable.guide/issues/74
- https://github.com/ichaozi/RemarkableFramebuffer · https://github.com/canselcik/libremarkable/wiki/Hardware-Overview
- https://github.com/fread-ink/inkwave

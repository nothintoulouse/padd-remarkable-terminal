# PADD — Display Internals & The Render-Control Surface

How the Move's e-ink actually works, and **how a custom app controls what it
shows** — palette, grayscale, waveform, partial refresh. This is the knowledge
backing the grayscale/black-text work and any future AppLoad apps.

> **Status discipline (read this first).** Almost everything below about the
> device *internals* is **ASSUMED**, not CONFIRMED-on-Move. The reverse-engineered
> sources target the **larger Paper Pro (rMPP)** or the older **rM1/rM2** — not the
> **Move (rMPPM) on 3.24.2.0** specifically. Applicability rests on the rMPP↔Move
> shared aarch64 / Gallery-3 / i.MX9 architecture: a strong inference, not a
> measurement. Items marked **[VERIFY]** need on-device proof before you build on
> them. The repo's "live source wins" rule applies — if the device disagrees, the
> device wins. Source: deep-research run `wf_7962e474-c05` (2026-06-24), 22/25
> claims survived 3-vote adversarial verification; 3 were refuted (see end).
>
> **UPDATE — many of these are now CONFIRMED on the actual Move (2026-06-24).** See
> **Part F** for the on-device probe results: no `/dev/fb0` (it's `imx-drm`/DRM),
> `libqsgepaper.so` present with the real `EPContentMap`/`EPScreenMode` control
> surface, the full `qtfb-shim` env knobs, and the correction that **literm does not
> call `swapBuffers` itself**. Where Part F and the web research disagree, Part F
> (the device) wins.

---

## Part A — How the tech works (Gallery 3 physics)

- **Panel:** E Ink **Gallery 3** ("Canvas Color"), ACeP-class. Color is generated
  **per pixel** by a **four-particle CMYW ink system** (cyan/magenta/yellow/white)
  in trapezoidal microcups — **no color filter array** (unlike Kaleido). A pixel's
  color comes from a *multi-step waveform* that drives pigments to different
  vertical positions to mix a shade (~50,000 colors).
  [E Ink](https://www.eink.com/news/detail/E%20Ink_Launches_E%20Ink_Gallery_3_Color_ePaper_for_Sustainable_Digital_Reading) ·
  [IEEE Spectrum](https://spectrum.ieee.org/how-e-ink-developed-full-color-epaper)
- **Why color = full flash + slow:** moving multiple pigment types into precise
  vertical positions needs long, fine-grained waveforms, and adjacent pixels
  interfere — so color updates flash the region. **This is the physical reason a
  terminal must stay monochrome.**
- **Speed tiers (panel-class spec, 2022 — not Move-measured [VERIFY]):**
  **~350 ms B&W**, ~500 ms fast color, ~750–1000 ms standard color, ~1500 ms best
  color. Grayscale paths are **~2–4× faster** than color. → staying on the B&W
  waveform is the single biggest latency win.
- **Waveform-mode taxonomy** (E Ink AF spec; what the driver layer selects from):
  `INIT(0)`, `DU(1)`, `GC16(2)`, `GL16(3)`, `GLR16(4)`, `GLD16(5)`, `A2(6)`,
  `DU4(7)`. The ones that matter for text:
  - **DU** — fast, non-flashy, **black/white only** (any gray → pure B/W). The
    workhorse for menus, text, pen input. Low ghosting per-update.
  - **A2** — fastest, B&W only, for rapid page-flip / scrolling. **Ghosts** if used
    on static text; fine for fast-scrolling output.
  - **GC16** — 16 gray levels, high quality, very low ghosting, slow. Use for the
    occasional **full-screen clear** to wipe accumulated ghosting.
  - **GL16/GLR16/GLD16** — grayscale variants (GLR/GLD do region/"dark" cleanup).
  [Waveshare AF spec](https://www.waveshare.com/w/upload/c/c4/E-paper-mode-declaration.pdf) ·
  [rmkit notes](https://rmkit.dev/eink-dev-notes/)
  Caveat: the 8-mode layout is waveform-version-specific; Gallery 3 adds **color**
  waveforms beyond these.

## Part B — The Move's display stack (NOT the rM2 world)

This is the most important structural fact for the whole project:

- **The Move is a distinct hardware generation.** NXP **i.MX93** (dual Cortex-A55),
  kernel config **`chiappa_defconfig`** (the larger Paper Pro is `ferrari`), modern
  **Linux 6.x** (3.24.2.0 ≈ branch `rmpp_6.12.20_v3.24.x`, kernel ~6.12.20). This is
  far newer than the i.MX6/i.MX7 + Linux 4.14 **mxcfb** era of rM1/rM2.
  [reMarkable/linux-imx-rm](https://github.com/reMarkable/linux-imx-rm)
  (Matches our Phase-0 capture: `imx93-chiappa`, kernel line confirmed on device.)
- **Therefore the classic e-ink interface does NOT apply here.** The
  `/dev/fb0` + `MXCFB_SEND_UPDATE` ioctl path (magic `0x4048462e`, the same as the
  Kindle), and the **`rm2fb` shim** that rmkit/reStream/etc. depend on, are
  **rM1/rM2 lineage** — *background, not the Move's control surface.* Tools built on
  `rm2fb`/`/dev/fb0` should be assumed **not to work** on the Move until proven.
  **[VERIFY]** whether `/dev/fb0` exists at all on the Move (even as a dead/compat
  node) — open question, see Part E.
  [libremarkable fb overview](https://github.com/canselcik/libremarkable/wiki/Framebuffer-Overview) ·
  [libqsgepaper-snoop](https://github.com/pl-semiotics/libqsgepaper-snoop)
- **What drives the panel instead:** the **Qt Scene Graph "epaper" backend**,
  `libqsgepaper`, the reMarkable-proprietary QPA/scenegraph plugin. Apps render
  through Qt Quick; libqsgepaper turns scene-graph damage into panel updates. Only
  **pure Qt Quick** (no Qt Widgets) is supported.
  [reMarkable Qt epaper docs](https://developer.remarkable.com/documentation/qt_epaper) ·
  [qt5-qpa-epaper](https://github.com/reMarkable/qt5-qpa-epaper)
  (rm-literm is a QtQuick/QML app — consistent with this.)

## Part C — The render-control surface (the answer to "render how I want")

There are **two distinct paths** on this device. Know which one your app uses.

### Path 1 — XOVI-injected QtQuick apps → `swapBuffers` (this is literm)

`literm.so` is a XOVI extension injected **into xochitl's own process** (`docs/LAB-NOTEBOOK.md`
Phase 4), so it renders through xochitl's in-process `libqsgepaper`. The
reverse-engineered per-update call — by **asivery**, author of our exact stack —
is the real lever:

```cpp
// asivery/epfb-re — epframebuffer.h  (the Paper Pro generation)
unsigned long EPFramebuffer::swapBuffers(
    QRect region,                       // 1. tight DAMAGE rectangle (not full screen)
    EPContentType epct,                 // 2. Mono = 0 | Color = 1   ← force Mono!
    EPScreenMode  type,                 // 3. quality/waveform tier (below)
    QFlags<UpdateFlag> flags);          // 4. NoRefresh=0 | CompleteRefresh=1

enum EPContentType { Mono = 0, Color = 1 };
enum EPScreenMode  { QualityFastest = 0, QualityFast = 1,
                     Quality3 = 3, QualityFull = 4, Quality5 = 5 };  // RE-derived names
```
[asivery/epfb-re](https://github.com/asivery/epfb-re/blob/master/epframebuffer.h)

Semantic waveform mapping the Qt backend uses
([Eeems template](https://github.com/Eeems-Org/remarkable-template-qt-app/blob/main/src/vendor/epaper/epframebuffer.h)):
`Mono→DU`, `Grayscale→GL16`, `HighQualityGrayscale→GC16`, `Initialize→INIT`.

**The recipe for a calm, high-contrast, low-ghost terminal** (medium-confidence
engineering inference over verified primitives — **[VERIFY] on the Move**):
1. Render through the epaper Qt Quick backend (the only supported path).
2. **Declare `EPContentType::Mono` on every update** → stays on the fast B&W
   waveform, never triggers a color full-flash. *This is the structural fix for
   "everything pure black, no gray dither," upstream of the literm palette work.*
3. Text/cursor regions → **fastest / DU-class** tier.
4. **Tight damage `QRect`** per update, not full-screen.
5. Periodic **GC16 / QualityFull full-screen clear** to wipe ghosting.
6. Avoid A2 for *static* text (ghosts); A2 is fine for fast-scrolling output.

This is the concrete content of OPERATIONS.md's deferred **"Route B — rebuild
`literm.so`"**: the hook point is literm's `swapBuffers` call-site (content type +
screen mode). **[VERIFY]** what literm currently passes — open question, Part E.

### Path 2 — AppLoad *external* apps → `qtfb-shim` env vars (this is KOReader)

External AppLoad apps (not injected into xochitl) render to a **virtual framebuffer**
via `qtfb-shim.so` (`LD_PRELOAD`). These env knobs are **CONFIRMED present on-device**
by `strings` in `docs/LAB-NOTEBOOK.md` Phase 3 — the research run missed them, but they are the
real control surface for this path:

- `QTFB_SHIM_MODE` — pixel/refresh mode (e.g. `N_RGB565`)
- `QTFB_SHIM_INPUT_MODE`
- `QTFB_SHIM_RESPECT_FULL_REFRESH_REQUESTS` — honor app full-refresh requests
- `QTFB_KEY` — shared-memory key

→ For an external app, **palette/dither/refresh control is the app's own job plus
these env knobs**, not `swapBuffers`. (KOReader has its own e-ink refresh engine and
dithering; this is why its tuning lives in KOReader, not in our stack.) **[VERIFY]**
the full `QTFB_SHIM_MODE` value set and whether a mono mode exists.

### Which path is which

| App | Path | Control surface |
|---|---|---|
| **rm-literm** | XOVI-injected into xochitl | `swapBuffers(region, EPContentType, EPScreenMode, flags)` |
| **KOReader** | AppLoad external (qtfb) | `QTFB_SHIM_*` env + KOReader's own refresh/dither engine |
| Stock **xochitl** | native | libqsgepaper directly |

## Part D — Confirmed vs inferred (carry these caveats)

- **High confidence (verified, but rMPP/rM2-sourced):** Gallery-3 CMYW physics;
  color=slow/flash; the DU/A2/GC16 waveform semantics; the Move being i.MX9 /
  `chiappa` / Linux 6.x and **not** the mxcfb/rm2fb generation; the Qt-epaper /
  `libqsgepaper` rendering model; the `swapBuffers(region, contentType, screenMode,
  flags)` signature and `EPContentType{Mono,Color}`.
- **Medium / RE-derived:** `EPScreenMode` tier names (`Quality3/5`), the exact
  quality→waveform mapping, the "calm terminal recipe."
- **CONFIRMED on our device (from `docs/LAB-NOTEBOOK.md`, stronger than the web research):**
  i.MX93/`chiappa`; the `qtfb-shim` env contract; literm injecting into xochitl;
  KOReader as an external qtfb app.
- **REFUTED — do not reintroduce these (failed verification):**
  1. That `sendUpdate(QRect, WaveformMode, UpdateMode, bool)` is the entry point —
     **no**, that's the **rM1/rM2** API, superseded by `swapBuffers` on this gen.
  2. Concrete per-waveform latency numbers (DU ~260 ms, A2 ~120 ms, GC16 ~480 ms) —
     **unverified**, don't quote as fact.
  3. The mxcfb update-struct field encoding (`waveform_mode=0x0002=GC16`,
     `TEMP_USE_PAPYRUS`) — belongs to the `/dev/fb0` path the Move **doesn't use**.

## Part E — Open questions → on-device experiments

These are the things to actually test on PADD to upgrade ASSUMED → CONFIRMED:

1. **Does `/dev/fb0` exist on the Move?** `ls -l /dev/fb*` over SSH. Settles whether
   any `rm2fb`-class tool (screen streamers, reSnap) has a prayer. (Tracks
   `docs/ECOSYSTEM-APPS.md` screen-view 🟡 items.)
2. **What does literm pass to `swapBuffers`?** Inspect `literm.so` / `epfb-re` symbols
   and, if feasible, snoop the call — does it already declare `Mono`, or `Color`?
   This decides whether the gray-text fix needs a literm rebuild or just config.
3. **Do `EPContentType::Mono` + the quality tiers behave on the Move's Gallery-3 EPDC**
   the way the rMPP RE implies? Smallest real test: a minimal AppLoad QtQuick app that
   calls `swapBuffers` with Mono + QualityFastest and observe the panel.
4. **Full `QTFB_SHIM_MODE` value set** — is there a mono/1-bit mode for external apps?
5. **Measured** DU vs GC16 vs color latency on *this* panel, to tune the redraw-
   coalescing rate (the ~4–8 Hz target) against real hardware, not spec sheets.

---

## Part F — On-device verification (2026-06-24, over USB)

Read-only probes on the actual Move (`imx93-chiappa`, 3.24.2.0). These promote the
big ASSUMED items to **CONFIRMED** and correct one wrong assumption. Probe scripts
were run via `remote host → USB-attached laptop → `root@10.11.99.1` (device).

### CONFIRMED — the display is DRM/KMS, not a framebuffer
- **No `/dev/fb*` exists** (`ls /dev/fb*` → not found). The display node is
  **`/dev/dri/card0`**, driver **`imx-drm`**, pipeline
  **`imx-lcdifv3-crtc` → DPI → `cumulus-panel`** (panel codename "cumulus"), plus a
  **`regulator-epd-pmic`** (e-paper HV rails on i2c `0-0048`). dmesg:
  `[drm] Initialized imx-drm 1.0.0 for display-subsystem on minor 0`.
- **Consequence (now hard fact):** every `rm2fb` / `/dev/fb0` / `mxcfb`-based tool —
  screen streamers (reStream, rMview, goMarkableStream), reSnap — **cannot work
  unmodified** on the Move. This closes `docs/ECOSYSTEM-APPS.md`'s screen-view 🟡 items as
  "blocked, needs a DRM-aware path." Tracks open-question Q1 → **answered: no fb0.**

### CONFIRMED — `libqsgepaper.so` is the real control surface (and it's per-rectangle)
`/usr/lib/plugins/scenegraph/libqsgepaper.so` and
`/usr/lib/plugins/platforms/libepaper.so` are present (Dec 2025 build). Symbols
inside `libqsgepaper.so` reveal the actual mechanism — **more precise than the RE
guessed**:
- **`EPFramebuffer`** owns the panel; singleton, guarded by `/tmp/epframebuffer.lock`
  → **xochitl holds the one instance**; other in-process code shares it, external
  apps go via qtfb (below).
- **`EPContentMap::setTypeForRect(QRect, EPContentType)`** — content type
  (**`Mono`** / **`Color`** / **`FastGrayscale`**) is set **per screen rectangle**
  via a content map, not one global flag per update.
- **`EPScreenModeItem` / `EPScreenModeNode`** — these are **QML/QSG node types**: a
  Qt Quick app can attach a screen/waveform mode to an *item's area*. **This — not
  `swapBuffers` — is the lever a QtQuick app actually has.**
- Capabilities include **`GhostControlMode`**; backends **`EPFramebufferAcep2`**
  (Gallery-3 color) and **`EPFramebufferSwtcon`**.
- **Waveforms load from a file** (`"Loading waveforms from: %s"`,
  `"Using user defined waveform file."`) → a **user-defined waveform file can
  override** the table. Powerful and risky; parked.

### CORRECTED — literm does NOT drive the EPD (research assumption was wrong)
`literm.so` contains **zero** `EP*`/`swapBuffers`/`waveform`/`mxcfb`/`drm` strings.
Its only render-relevant symbols are `QQuickItem::updatePaintNode(QSGNode*)` and
`import QtQuick 2.0`. **literm is a pure Qt Quick scene-graph item injected into
xochitl** — it emits QSG nodes and lets xochitl + `libqsgepaper` rasterize and push
to the panel. So:
- literm has **no direct waveform/content-type call** (Part C "Path 1 → swapBuffers"
  was wrong — that path lives in libqsgepaper, owned by xochitl).
- **To force Mono/fast waveform for the terminal area**, the real options are:
  (a) wrap literm's content in an **`EPScreenModeItem`** (QML-level, if exposed/
  injectable) to declare its rect Mono/FastGrayscale; or
  (b) **interpose `libqsgepaper.so`** (the `libqsgepaper-snoop` technique) as a
  separate XOVI extension to override content type / screen mode for literm's region.
  Patching literm's (nonexistent) `swapBuffers` is not a thing. Tracks Q2/Q3.

### CONFIRMED — qtfb-shim env control surface (external AppLoad apps, e.g. KOReader)
Full knob set from `strings /home/root/shims/qtfb-shim.so`:
- **`QTFB_SHIM_MODE`** — pixel mode: **`N_8`** (8-bit grayscale!), `N_RGB565`,
  `N_RGB888`, `N_RGBA8888`. → an external app can request a **grayscale** buffer.
- **`QTFB_SHIM_INITIAL_DISPLAY_MODE`** — initial waveform/refresh mode.
- **`QTFB_SHIM_RESPECT_APP_REFRESH_MODES`** — let the app drive waveform per update.
- **`QTFB_SHIM_RESPECT_FULL_REFRESH_REQUESTS`**, `QTFB_KEY`, `QTFB_SHIM_FB`,
  `QTFB_SHIM_MODEL`, `QTFB_SHIM_INPUT*` (input device routing).
- Tracks Q4 → **answered:** external-app rendering is controlled by these env vars,
  set in the app's `external.manifest.json` / launch env. A grayscale terminal-style
  external app would set `QTFB_SHIM_MODE=N_8`.

### Still open (revised)
- **Q3 (was):** cleanest hook to force Mono for literm — now scoped to
  `EPScreenModeItem` (QML) vs `libqsgepaper` interpose. Needs a build experiment.
- **Q5:** measured DU/GC16/color latency on the Move's panel (for the redraw-coalesce
  rate). Still requires runtime instrumentation.
- **New:** can a XOVI/qmldiff injection add an `EPScreenModeItem` wrapper around the
  literm view to force `Mono`/`FastGrayscale` without recompiling literm?

---

## Part G — The QML mono lever, device-verified (2026-06-24)

On-device symbol dump of `/usr/lib/plugins/scenegraph/libqsgepaper.so` and
`/usr/bin/xochitl` (3.24.2.0). This **answers the "force Mono without rebuilding
literm" question: yes, via a QML item xochitl already registers.**

**1. `EPScreenModeItem` is a real `QQuickItem`** (libqsgepaper.so), not just an
internal struct:
- `_ZN16EPScreenModeItem15updatePaintNodeEP7QSGNode...` → has `updatePaintNode` (a
  QQuickItem)
- `_ZN16EPScreenModeItemC1EP10QQuickItem` → constructible with a `QQuickItem*` parent
- `setMode(EPScreenModeItem::Mode)`, `mode()`, `modeChanged()` → a `mode`
  Q_PROPERTY with change signal
- `EPScreenModeItem::Mode` enum value strings present: **`Mono`, `FastGrayscale`,
  `Color`** (also a `FAST` token)

**2. xochitl re-exposes it to QML** as `xofm::libs::epaper::ScreenModeItem` via the
`QML_ELEMENT` macro under module **`xofm.libs.epaper`**:
- `N11QQmlPrivate11QQmlElementIN4xofm4libs6epaper14ScreenModeItemEEE` + a literal
  `QML.Element` tag next to the class → auto-registered QML type
- exposes a `screenMode` property and a `QQmlListProperty<ScreenModeItem>` (can host
  child mode items)
- **in-tree usage example:** the virtual-keyboard QML sets `screenMode` /
  `EPScreenMode` (strings cluster `screenMode` ↔ `VirtualKeyboard` ↔ `KeyboardSettings`)

**3. Backing primitives (the real per-rect control surface):**
- `EPContentMap::setTypeForRect(QRect, EPContentType)` — per-rectangle Mono/Color
- `EPScreenModeMap::setModeForRegion(QRegion, EPScreenMode)`
- both `swapBuffers` overloads: `(QRect, EPContentType, EPScreenMode, flags)` and
  `(QRegion, EPContentMap, EPScreenModeMap, flags)`
- `epimageutils::convertToMonoInPlace_rgb16(QImage*, QRect)` — a built-in mono path
- waveform loader (`Loading waveforms from: %s`, `Using user defined waveform file`,
  `wf_search: unable to find correct waveform...`)

**4. literm is a pure QML item in xochitl's engine** → the `xofm.libs.epaper` types
are in its QML scope. Installed `literm.so` (`extensions.d/literm.so`) loads
`qrc:///literm/qml/mobile/Main.qml`, which currently imports only `QtQuick 2.0` +
`literm 1.0` and references **no** `screenMode` — the wrapper is genuinely unbuilt.

**5. Injection path = no literm rebuild needed.** `qt-resource-rebuilder.so` is
installed and already loads `/home/root/xovi/exthome/appload/literm/resources.rcc`.
Overriding `Main.qml` in that `.rcc` (wrap `TextRender` in a `ScreenModeItem { mode:
Mono }`) forces the fast B&W waveform for the terminal rect without recompiling
literm. There is also a working swap rig at `/home/root/padd/` (`literm-swap.sh`,
`literm.so.orig`, `literm-rollback.sh`) for the rebuild route if ever needed.

**Remaining unknowns (no on-device QML runtime — `qml`/`qmlscene` absent, so each
test = a literm reload):**
- exact QML type name (`ScreenModeItem` vs `EPScreenModeItem` as registered)
- module version string for the import (`import xofm.libs.epaper ?.?`)
- the `Mode` enum's QML spelling (`ScreenModeItem.Mono` vs `EPScreenMode.Mono`)

Evidence: `strings` of the two binaries, captured 2026-06-24 from the remote host over the
tailnet (`ssh root@padd`). See `docs/LAB-NOTEBOOK.md` same-date CONFIRMED entry.

### On-device attempt (2026-06-24) — qmldiff route did NOT bite
Deployed a minimal `.qmd` (`AFFECT /literm/qml/mobile/Main.qml` → `IMPORT
xofm.libs.epaper 1.0`) into `exthome/qt-resource-rebuilder/` and restarted xochitl.
Result: **qmldiff never processed literm's `Main.qml`** — the journal shows
`[qmldiff]: Processing file …` only for **xochitl's own** QML (all hashtab-known);
no `…/literm/…` line ever appears. literm opened normally because the diff simply
**did not apply**, NOT because the import resolved. So:
- **Correction to point 5 above:** the qmldiff override is *not* free. It only
  patches resources present in the rebuilder's **hashtab**, which is built from
  xochitl's resources — literm's baked qrc isn't in it. Making it apply would likely
  need `rebuild_hashtable` run **with literm loaded** (so literm's QML strings get
  hashed) — and that script is **interactive + stops xochitl** (on-device password
  prompt; do NOT background it). This is *more* work than "no rebuild," not less.
- **Still unverified:** whether `import xofm.libs.epaper 1.0` resolves in literm's
  scope, the registered type name, and the enum spelling — none were actually tested.
- **Project decision:** the maintainer prefers literm's **default colour** output (folders
  blue, executables red, text black — readable enough on Gallery 3, and he likes it).
  The Mono-waveform lever is therefore **deferred by preference, not blocked.** If
  ever resumed, the rebuild route (`literm-swap.sh` rig) sidesteps the hashtab
  problem entirely — edit `Main.qml` in-source and rebuild `literm.so`.

The probe `.qmd` was removed; the device is left pristine (stock literm).

---

### Primary sources
- asivery/epfb-re (RE'd EPFramebuffer for the Paper Pro gen — our stack's author): https://github.com/asivery/epfb-re
- reMarkable Qt epaper docs: https://developer.remarkable.com/documentation/qt_epaper
- reMarkable kernel repo (chiappa/ferrari defconfigs): https://github.com/reMarkable/linux-imx-rm
- Eeems Qt epaper template (WaveformMode mapping): https://github.com/Eeems-Org/remarkable-template-qt-app
- libqsgepaper-snoop (damage/sendUpdate hooking, rM2): https://github.com/pl-semiotics/libqsgepaper-snoop
- E Ink Gallery 3 launch: https://www.eink.com/news/detail/E%20Ink_Launches_E%20Ink_Gallery_3_Color_ePaper_for_Sustainable_Digital_Reading
- E Ink AF waveform spec: https://www.waveshare.com/w/upload/c/c4/E-paper-mode-declaration.pdf
- rmkit e-ink dev notes: https://rmkit.dev/eink-dev-notes/

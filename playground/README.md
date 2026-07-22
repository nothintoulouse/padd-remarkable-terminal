# playground/ — an e-ink test harness

> ## ⚖️ THIS DIRECTORY IS LICENSED GPL-2.0
>
> **Everything under `playground/` is licensed under the GNU General Public License,
> version 2** — see [`../LICENSES/GPL-2.0.txt`](../LICENSES/GPL-2.0.txt).
>
> This is **not** the licence of the rest of the repository. The root project is MIT.
> If you copy code out of this directory, GPL-2.0 travels with it.

## Why GPL-2.0, when most of this is original work

**Because the strictest licence that could plausibly apply was chosen deliberately,
rather than the most convenient one.**

This component is built as an [XOVI](https://github.com/asivery/xovi) extension with an
[rm-appload](https://github.com/asivery/rm-appload) frontend. Its build scaffold follows
the structure those projects define, and that structure is closely comparable to
[rm-literm](https://github.com/asivery/rm-literm), which is **GPL-2.0**.

**It could not be positively verified, offline, whether the scaffold files below were
written from the upstream documentation or adapted from upstream template files.** If
they were adapted from rm-literm's build files, GPL-2.0 applies and nothing else would
be lawful. Rather than assert MIT and hope, this directory is published under GPL-2.0 —
the strictest applicable terms — with full attribution and change notices.

This is a conservative default. **It is not a finding that any specific upstream file
was copied.** See `../PROVENANCE.md` for the per-file record, which states plainly what
is asserted versus what is verified.

## Change notices (GPL-2.0 §2(a))

The following files carry the structure of upstream XOVI / rm-appload / rm-literm
templates. Each has been **modified** for this project. Each file also carries this
notice in its own header.

| File | Change | Date of change |
|---|---|---|
| `playground.pro` | qmake project retargeted to this extension: target name `playground`, this project's sources and headers, this project's `qml.qrc`, and the `xovigen.py` invocation pointed at `playground.xovi`. Derived from the XOVI extension build structure. | 2026-07-08 |
| `playground.xovi` | XOVI extension descriptor written for this extension, in the descriptor format XOVI defines. | 2026-07-08 |
| `src/xovibase.c` | XOVI construction entry point: calls this project's `registerQMLTypes()` from `_xovi_construct()`. Follows the XOVI extension-entry pattern. | 2026-07-08 |
| `appload/manifest.json` | Application manifest written for this app, in the manifest schema rm-appload defines. | 2026-07-08 |
| `appload/application.qrc`, `qml.qrc` | Qt resource collections listing this project's own QML. Trivial, but listed for completeness. | 2026-07-08 |

**Not derived from any upstream file** — original work, GPL-2.0 here only because it
lives in and links against this directory: `src/entry.cpp`, `src/metrics.cpp`,
`src/metrics.h`, `qml/Main.qml`, `appload/ui/main.qml`, all 18 files under `scenes/`,
and `appload/icon.png`.

## What it is

A hot-reloading QML test harness that runs on the device as a launcher app, for
characterizing what the E Ink Gallery 3 panel actually does. A native shared object is
injected to register a `Metrics` singleton; the shell then loads scene files by reading
their text and instantiating them with `Qt.createQmlObject`, which bypasses QML's
component-URL cache — so a scene can be edited on a laptop, pushed over SSH, and
re-rendered **without restarting the host UI process**. One restart to install; none
after that.

### Scenes

| Scene | Characterizes |
|---|---|
| `index` | Touch hub — launches the others on-device, no laptop needed |
| `waveforms` | `Mono` / `FastGrayscale` / `Color` side by side on identical content |
| `ghosting` | Tap-driven A→B transitions, Mono vs Color flush |
| `grays`, `tone-ladder`, `gradients` | Grey reproduction and banding |
| `color-swatches`, `photo` | Colour gamut and photographic content |
| `dpi-lines`, `dpi-text`, `checkers`, `text-matrix` | Real-pixel resolution limits and text legibility |
| `newspaper` | A dense realistic layout |
| `dither` | Flat / ordered-Bayer / Floyd–Steinberg, from a pre-rendered PNG |
| `putimage` | **Standing regression check** — see below |
| `probe`, `rotprobe` | Geometry, pixel ratio, and rotation behavior |

### Two findings baked into this code

1. **`Canvas.putImageData()` never renders on this device.** It writes the canvas image
   but never marks the item dirty, so the panel is never told to update. It returns
   success, throws nothing, and logs nothing. `putimage.qml` exists as a permanent
   regression check: a circle only means still broken; a triangle means a platform
   update fixed it.
2. **`import QtQuick 2.0` is a trap under Qt6.** The host links Qt 6.8.2. Qt6 accepts
   the 2.0 import and then hides every property added after 2.0 at runtime, so scenes
   render *nothing* while `qmllint` passes. Scenes here import a version that works.

Also: inline QML components (`component Foo: …`) cannot be used in scenes, because
scenes are compiled with `Qt.createQmlObject` and have no file URL for the type to
resolve against. Use `Component` + `Loader`, or a plain JS function.

## Building

Requires Docker; builds in the same toolchain container upstream CI uses.

```sh
sh scripts/build-playground.sh
```

The script clones XOVI at build time to generate the extension glue. **Build serially —
`make -j` races the generated `xovi.h`.**

**No compiled artifact is distributed in this repository**, deliberately — that applies
to this directory as it does to the terminal patch. Build it yourself.

## Assets not included

| Not included | Why | How to get it |
|---|---|---|
| `assets/dither.png` | Generated, not authored | `python3 scripts/gen-dither-png.py` |
| `assets/gallery.json` | A 1.4 MB generated manifest referencing an image corpus that is not published | `python3 scripts/build-gallery.py` — see `art/` for the curation metadata and licence verdicts |

`dither.qml` and `gallery.qml` will show their "missing asset" state until you generate
these. That is expected in a fresh clone.

## Deploying

`scripts/deploy-playground.sh` pushes over the tailnet or USB, then **stops** and prints
the gate command. `scripts/gate-and-start-playground.sh` runs the crash-safe foreground
launch, checks its log for fatal markers, and only then commits to a service-managed
start. Do not skip the gate: a bad extension crashes the host UI process, and on this
device that means an emergency reboot.

**Never run the gate or start from the device's own terminal** — the terminal is hosted
inside the process being restarted.

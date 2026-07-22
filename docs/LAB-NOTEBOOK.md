# Lab notebook — confirmed vs. assumed

A condensed, curated extract of a running ledger kept during the build. The full
ledger is private; this is the part that is useful to someone else and safe to
publish.

**The distinction is load-bearing and is preserved exactly as it was kept:**

- **CONFIRMED** — observed on the actual device, with the command or artifact that
  proves it, on the stated date.
- **ASSUMED** — from documentation, upstream source, or a community report, and *not*
  device-verified.
- **CORRECTION** — a previously recorded conclusion that the hardware later
  contradicted. These are kept, not deleted. Several of them correct confident
  agent-produced research.
- **OPEN** — known to be unverified.

Hardware: reMarkable Paper Pro Move, i.MX93 aarch64, 7.3" 1696×954 E Ink Gallery 3,
264 PPI. Firmware 3.24.2.0, deliberately frozen. Nothing here is claimed for any other
device or firmware.

---

## Platform and filesystem

| Date | Status | Finding |
|---|---|---|
| 2026-06-23 | CONFIRMED | `/` is ext4, **read-only**, ~441 MB with only ~94 MB free — stage everything in `/home`. `/home` is a LUKS-encrypted device mapper volume; swap is encrypted too. |
| 2026-06-23 | CONFIRMED | `/etc`, `/var/cache`, `/var/spool`, `/var/lib`, `/srv` are **tmpfs-backed overlays** wiped on reboot. Persistent writes must land in `/home`. Autostart must not depend on `/etc`. |
| 2026-06-23 | CONFIRMED | A/B partition layout: `root_a` active, `root_b` standby, plus data, encrypted swap, encrypted home, and a small persist partition. An OTA writes the standby slot and a service flips the active slot on the next graceful reboot. |
| 2026-06-23 | CONFIRMED | `/var/lib/bluetooth` is its own mount on the encrypted home — **not** the tmpfs `/var/lib` overlay. This is why a Bluetooth bond survives reboot when almost nothing else does. |
| 2026-07-09 | CORRECTION | The UI process links **Qt 6.8.2**, not Qt5. Read from the live process map; the libraries are not findable by name on disk. Earlier documents said Qt5 — the binary-analysis conclusions stand, only the version label was wrong. |
| 2026-06-24 | CORRECTION | The kernel is **6.12.20**, not 5.4. The 5.4.107 seen everywhere is the *distribution* version, not the kernel. This voids any reasoning of the form "that keycode does not exist in 5.4". |

## Firmware freeze

| Date | Status | Finding |
|---|---|---|
| 2026-06-23 | CONFIRMED | The update server URL is **runtime-injected**, regenerated into a temp config every boot — so editing a static config file is futile. The freeze has to disable the flasher itself. |
| 2026-06-23 | CONFIRMED | Replacing the updater binary on the read-only rootfs with a no-op stub that answers the service-manager readiness protocol **survives reboot** and leaves the service healthy rather than failed. The original is kept alongside; undo is a remount and a rename. |
| 2026-06-23 | CONFIRMED | This works precisely because `/usr` is *real rootfs*, not an overlay — the same reason the `/etc` route fails. |
| 2026-06-23 | CONFIRMED | The stock Settings → Software screen still renders correctly after the neuter. |
| 2026-06-23 | ASSUMED | A regression in the 3.27 series breaks extension injection on this device; 3.24.2.0 is below that boundary. Well-supported by community reports, but not positively certified — the reboot-persistence test is the real proof. |

## Extension runtime and apps

| Date | Status | Finding |
|---|---|---|
| 2026-06-23 | CONFIRMED | The app launcher's main-UI hook is **hardcoded per firmware with no version gating**. v0.5.x targets identifiers that do not exist on 3.24, producing a Rust panic in the resource rebuilder → the UI process aborts → an emergency reboot loop. Pinning to **v0.4.2** fixed it. Working window for 3.24.2.0 is v0.4.1–v0.4.2. |
| 2026-06-23 | CONFIRMED | The correct way to test a risky extension is the runtime's **foreground debug launch** with the UI service stopped: a panic then exits cleanly instead of triggering the emergency-reboot path. This gate caught every subsequent bad change. |
| 2026-06-23 | CONFIRMED | Power-button re-injection (triple press) survives reboot because its unit is written to the *real* rootfs. It deliberately does **not** auto-inject at boot — a bad extension therefore cannot boot-loop the device on its own. |
| 2026-06-23 | CONFIRMED | The reader app runs as a child process rather than hooking the UI, so it cannot crash-loop the device the way a UI hook can. Stock notes, PDF markup, and EPUB reading remained completely unaffected. |
| 2026-07-07 | CONFIRMED | **The extension runtime loads every `.so` in its extensions directory.** A backup file left there registers as a second extension with the same name → fatal "processed more than once" → injection aborts entirely and the launcher vanishes. Keep backups outside that directory. |
| 2026-07-07 | CONFIRMED | **Never trigger a UI restart from the device's own terminal** — the terminal is hosted inside the UI process, so the command kills the shell issuing it. Drive restarts over SSH. |

## Display

| Date | Status | Finding |
|---|---|---|
| 2026-06-24 | CONFIRMED | **No `/dev/fb*`.** The panel is `/dev/dri/card0` under `imx-drm`, pipeline `imx-lcdifv3-crtc` → DPI → panel, with a dedicated EPD PMIC regulator. Every `rm2fb` / `mxcfb` / `/dev/fb0`-based tool from the rM2 era therefore **cannot work unmodified**. This corrects a widely repeated assumption. |
| 2026-06-24 | CONFIRMED | The vendor scenegraph plugin exposes the real control surface: a per-rectangle content-type map (`Mono` / `Color` / `FastGrayscale`), screen-mode scenegraph node types, and a user-overridable waveform file. |
| 2026-06-24 | CONFIRMED | The terminal extension contains **zero** display-control symbols — it is a plain QtQuick item and does not drive the panel. So forcing a waveform mode for the terminal means wrapping it in a screen-mode item or interposing the plugin, *not* patching the terminal. |
| 2026-06-24 | CONFIRMED | The QML resource-diff route does **not** reach the terminal's baked-in QML: the resource rebuilder only patches resources present in its hash table, which is built from the host UI's resources. The terminal's own resources are not in it. |
| 2026-07-09 | CONFIRMED | `Screen.devicePixelRatio == 1` — one QML logical pixel is one panel pixel. **264.0 PPI device-confirmed** (previously spec-sheet only). |
| 2026-07-09 | CONFIRMED | **The device has no rotation accelerometer.** Orientation is a software state in the UI process; `Screen.orientation` never changes and there is no orientation signal a QML app can observe. The larger sibling device's "auto-rotate" is keyboard-folio attach detection, which this device does not have. |
| 2026-07-09 | CORRECTION | An earlier claim that the app container "collapses to square on rotation, leaving dead panel" was an **instrumentation artifact** — the container resizes in two steps, width first, and the probe fired mid-resize. |
| 2026-07-09 | CONFIRMED | **QML Canvas `putImageData()` never renders on this device.** It writes the canvas image but never marks the item dirty, so the panel is never told to update. It returns success, throws nothing, and logs nothing; its output appears only if something else forces a refresh over the same region. Isolated with an A/B at identical size in one scene: `fillRect` renders, `putImageData` does not. |
| 2026-07-09 | CONFIRMED | Under Qt6, `import QtQuick 2.0` is accepted but **version-gates newer API at runtime** — properties added after 2.0 are hidden and the scene renders nothing. Static QML linting passes all of it. This class of bug is invisible to lint and only appears on the real engine. |

## Colour on Gallery 3

| Date | Status | Finding |
|---|---|---|
| 2026-07-09 | CONFIRMED | The panel is **ACeP** (four-particle subtractive with internal halftoning), **not Spectra 6**. Consequence: image-prep advice from Spectra 6 / 7-colour-frame communities transfers, but their **palette maths does not** — do not dither to a 6-colour palette; the panel halftones itself. |
| 2026-07-09 | CONFIRMED | The measured gamut is **smaller than cheap CMYK print**. Weakest hues are saturated blue, green, cyan, and violet — reflective subtractive pigments cannot strongly absorb two primaries and stay bright. High-key images beat low-key ones decisively; there is no backlight, so "white" is whatever light you brought. |
| 2026-07-09 | CONFIRMED | **Saturation boost costs clipping, and the cost is material-dependent — a single global constant is the wrong shape.** Measured clipping at saturation 1.00 / 1.28 / 1.60 / 2.00: an oil painting clips 0.4 / 1.3 / 2.7 / 4.4 %, a woodblock print clips 0.6 / 21.4 / 38.7 / 45.5 %. The oil clips little by area but loses exactly the lit skin and fabric gradients — where the gradient *is* the painting. The woodblock loses a fifth of its colour and barely cares, because a flat ink field has no gradient to destroy. Scale by flatness, not globally. |
| 2026-07-09 | CONFIRMED | A settled static black-and-white image looks **identical** in Mono and Color modes — the mode difference is in the *transition*, not the settled image. Any test that only characterizes a settled frame cannot see the waveform lever at all. |

## Input

| Date | Status | Finding |
|---|---|---|
| 2026-06-23 | CONFIRMED | The Bluetooth driver is **blacklisted by default** and never auto-loads; an explicit load by name works. Before it loads, the controller is down with an all-zero address. |
| 2026-06-23 | CONFIRMED | Bond persists across reboot (encrypted-home mount). The UI process takes an exclusive evdev grab, so an SSH-side `evtest` sees nothing while it runs — expected, not a fault. |
| 2026-06-23 | CONFIRMED | A wake-lock udev rule keyed to the keyboard's name holds the lock on connect and releases on disconnect. Proven in both directions. |
| 2026-06-23 | CONFIRMED | Backtick, tilde, and caret produce nothing — and **it is not a keycode problem.** `evtest` shows the kernel emitting the correct codes. The character is dropped downstream. |
| 2026-06-24 | CORRECTION | First hypothesis — "the vendor loads a Qt keymap file that replaces the default" — was **wrong**. |
| 2026-06-25 | CONFIRMED | Root cause pinned by reverse-engineering the vendor Qt platform plugin: they replaced Qt's evdev keyboard handler with their own carrying **hardcoded per-locale keymap tables**. There is no keymap file and no `keymap=` parameter — the upstream token was removed. The US table maps the backtick keycode to *unknown* deliberately. **No udev, hwdb, or Qt-level remap can fix this.** |
| 2026-06-25 | CONFIRMED | Fix deployed as an in-place binary patch of the keymap tables (backtick, caret, Caps→Escape), verified by on-device hexdump. Reversible: the original file is kept. Must be re-applied after any firmware change, since it lives on `/usr`. |
| 2026-07-07 | CONFIRMED | **The first patch was incomplete and produced an intermittent bug.** The plugin embeds **nine** keymap tables; only one had been patched. When the keyboard re-enumerates after sleep/wake a *different* table can bind, restoring Caps Lock — which then cannot be turned off, because the active layout maps Caps to Escape. Rewriting the entry in all nine tables removes every producer. This is why "restarting fixed it" felt like a coin flip. |
| 2026-06-25 | OPEN | **Tilde is still not fixed.** There is no shift-level row for that keycode to rewrite in place — it needs a row insertion or an interpose. |

## Transport and session

| Date | Status | Finding |
|---|---|---|
| 2026-06-23 | CONFIRMED | **The kernel has no TUN driver** — not built in, not loadable. The mesh VPN can only run in userspace-networking mode, which carries TCP but **cannot carry a UDP-based roaming terminal protocol**. Plain SSH tunnelled through the userspace netstack is the working path. |
| 2026-06-23 | CONFIRMED | The device's SSH client is a lightweight embedded implementation that **ignores `~/.ssh/config` and cannot parse OpenSSH private keys** — it needs a key generated in its own native format. |
| 2026-06-23 | CONFIRMED | End-to-end chain proven on screen: terminal → VPN → SSH → persistent session on the remote host. |
| 2026-06-24 | CONFIRMED | Inbound SSH over the tailnet needed the VPN's own SSH server enabled, because the stock SSH daemon binds only the USB interface. The device is reachable only while **awake**, which the keyboard wake-lock governs. |
| 2026-07-07 | CONFIRMED | The agent runtime has its own background-session supervisor, and it is **per-configuration-directory** — so device sessions under a separate profile are cleanly isolated from desktop sessions. Verified by inspection, and two verbs guessed by an earlier research pass were confirmed **not to exist**. |
| 2026-06-23 | CONFIRMED | Terminal auto-launch on app open does not work: the setting is read once at UI-process init, not per window. |

## Contrast — the long one

| Date | Status | Finding |
|---|---|---|
| 2026-06-23 | CONFIRMED | Setting `NO_COLOR` and a light theme left text **grey, not black**. Two stacked causes. |
| 2026-06-23 | CONFIRMED | **(1)** A terminal multiplexer applied a global foreground style at *client render time* — never as an escape sequence in the pane buffer. This explains the paradox where capturing the pane showed no colour codes yet every character drew tinted. |
| 2026-07-07 | CONFIRMED | **(2)** The terminal's hardcoded palette promotes bold 16-colour foregrounds by +8, so bold black becomes index 8 = `(127,127,127)` grey. Truecolour black is never promoted — which is exactly why one session that force-fed truecolour looked fine while every other session looked washed out, and why a bare `ls` looked great (its colours are non-bold and never promoted). |
| 2026-07-07 | CONFIRMED | Fixed at the source: remove both promotions, darken "bright black" to `(90,90,90)`, leave the light greys alone (they double as default backgrounds). Built reproducibly in the same container image upstream CI uses. |
| 2026-07-07 | CONFIRMED | A hand-built intermediate binary carried an **uncommitted** experimental change that underlined every cell — never in the repository. Found by binary hash genealogy and rolled back. Lesson: an artifact that is not reproducible from the repository is not a known quantity. |
| 2026-07-07 | CONFIRMED | Patched extension deployed and injecting cleanly. |
| 2026-07-07 | **OPEN** | **Whether bold text now visually renders black rather than grey has not been confirmed by eye.** The build is correct and loads; the visual outcome is unverified. |

## Content workflow

| Date | Status | Finding |
|---|---|---|
| 2026-06-25 | CONFIRMED | A PDF can be placed into the **stock** library by writing the document plus its sidecar set (metadata, content descriptor, per-page data) into the UI's content store and restarting it. The live schema was read off a document created through the stock UI rather than assumed from older-generation documentation. Reversible: delete the file set. |
| 2026-07-09 | CONFIRMED | The stock suspend image is a 954×1696 grayscale PNG. There is **no** `/dev/fb0` route to draw it ourselves, and neither the sleep-hook directory (read-only rootfs) nor `/etc` (tmpfs) can hold a persistent hook — so rotation has to work through the config value the UI already reads. |

## Method notes worth stealing

| Date | Status | Finding |
|---|---|---|
| 2026-07-09 | CORRECTION | **A smoke test that proves a scene "loads" is not evidence that it renders.** A test scene had rendered blank since it was written, and the harness reported PASS twice. It surfaced only when a human looked at the panel. The wrong prior then sent the investigation through four wrong mechanisms before the real one. |
| 2026-07-10 | CONFIRMED | **A contact sheet finds what no validation can.** A generated collection validated perfectly — zero missing files, zero orphans, zero duplicate identifiers — and was still wrong: an alphabetical API listing meant a sample of 40 from 160 candidates ran A→G and stopped, and one item's five figures consumed five slots. Both invisible to schema validation, both obvious to an eye. |
| 2026-07-10 | CONFIRMED | Two silent data-corruption bugs were found only by making the script **report what it drops**: a slug collision where two works shared a title and overwrote each other, and a truncation collision where deduplication keyed on a shortened name merged two distinct works. |
| 2026-07-10 | CONFIRMED | A filter blocklist was tested **in both directions** and caught throwing out legitimate items — words that name a subject a work may depict, or an institution that merely hosts the scan. Testing only that the filter blocks is half a test. |
| 2026-07-09 | DECISION | Two licence exceptions were recorded **per work rather than laundered into "public domain"**: one government-adjacent image set that is use-with-credit rather than public domain, and a pulp-magazine set that is only unambiguously public domain up to a specific year — later years are renewal-dependent per issue, and community licence tags are claims, not adjudications. |
| 2026-07-10 | NOTE | One institution's scans under a national open licence are **rejected by the gate by default**, costing real content. That is a conservative default, explicitly *not* an adjudication, and it is recorded as an open question rather than resolved by convenience. |

## Still open

- Visual confirmation that the contrast patch renders bold text black.
- Tilde on the physical keyboard.
- No instrumented refresh-latency measurement exists — **no latency or refresh-rate
  number is claimed anywhere in this repository.**
- Nothing tests incremental partial redraw under repeated small updates, which is
  exactly the terminal-typing case that matters most for this project.
- A UDP-capable transport would need a public-IP path; the userspace VPN cannot carry
  it.

# PADD — a reMarkable Paper Pro Move as a sun-readable agent terminal

> **Hero image / demo clip: not yet included.** No photograph or screen capture in
> this repository has been cleared for publication. See
> [Media placeholder](#media-placeholder) for what needs to be shot and how it must
> be sanitized before it goes in.

**The outcome in one sentence:** a reMarkable Paper Pro Move that stays a completely
stock reader and notebook when you pick it up, and becomes a docked, sun-readable
terminal attached to a long-running coding-agent session when you set it in a stand
with a Bluetooth keyboard.

This repository is the sanitized public extract of a private build log. It contains
the scripts, patches, configuration, and reverse-engineering notes — not the raw lab
notebook, device state dumps, or personal infrastructure.

---

## What works now

Everything below was observed on real hardware, on firmware **3.24.2.0**, and is
dated in [`docs/LAB-NOTEBOOK.md`](docs/LAB-NOTEBOOK.md). Anything not on this list is
either explicitly marked *assumed* in the notebook or is not claimed at all.

| Capability | Status |
|---|---|
| Auto-updater neutralized, proven across reboot | Confirmed 2026-06-23 |
| XOVI + AppLoad injecting, surviving reboot via triple-tap power | Confirmed 2026-06-23 |
| Stock notes / PDF markup / EPUB reading untouched | Confirmed 2026-06-23 |
| KOReader running as an AppLoad app | Confirmed 2026-06-23 |
| `rm-literm` terminal running, on-screen keyboard → shell → render | Confirmed 2026-06-23 |
| Bluetooth keyboard paired, bond persists across reboot | Confirmed 2026-06-23 |
| Kernel wake-lock held while the keyboard is connected | Confirmed 2026-06-23 (both directions) |
| Device → remote host over Tailscale (userspace) + dropbear SSH → persistent agent session | Confirmed on screen 2026-06-23 |
| Autostart after reboot (BT driver, hostname, wake-lock, tailscaled) via triple-tap hook | Confirmed across a real reboot 2026-06-23 |
| Dead keys fixed by binary-patching the vendor Qt platform plugin (`` ` ``, `^`, Caps→Esc) | Confirmed by on-device hexdump 2026-06-25 / hardened 2026-07-07 |
| High-contrast terminal via a patched `rm-literm` colour table | Patch built and deployed; **contrast not yet eyes-on confirmed** |
| PDF/EPUB drop into the *stock* library via reconstructed sidecar files | Confirmed 2026-06-25 |
| Tilde `~` on the physical keyboard | **Not fixed** — needs a keymap row insertion |
| `mosh` | **Not possible** on this path — see below |

## Why this was difficult

1. **The filesystem fights persistence.** `/` is read-only, `/usr` is fully
   read-only, and `/etc` is a tmpfs-backed overlay that is *wiped on every reboot*.
   The community's canonical XOVI install writes a systemd drop-in into `/etc` —
   which silently evaporates. Every persistent change here had to be designed around
   `/home` (the only normally-persistent mount, and it is LUKS-encrypted) or written
   to the real rootfs deliberately.
2. **Firmware is a landmine.** A known regression in the 3.27 series breaks XOVI
   injection on this device. The build therefore begins by *disabling the updater and
   proving it stays disabled across a reboot* before the device is ever allowed on a
   network.
3. **E Ink Gallery 3 punishes colour.** The panel full-flashes on colour change, and
   mid-grey text is nearly unreadable in the same light where black is crisp. The
   terminal's palette turned out to be hardcoded in C++ with a bold→bright promotion
   that silently mapped bold black to 50% grey.
4. **The keyboard layer is not where you think it is.** The vendor replaced Qt's
   evdev keyboard handler with their own, with hardcoded per-locale keymaps compiled
   into a shared object — so no `.qmap`, no udev hwdb remap, and no environment knob
   can fix a dead key.
5. **Sleep, wake, and network all interact.** The device is only reachable while
   awake; the wake-lock is what keeps a session alive; and the Tailscale daemon has
   to run in userspace mode because the kernel has no TUN driver.
6. **Everything had to be reversible.** Every mutation in this repo keeps the
   original file, states its undo, and was gated behind a crash-safe debug launch
   before being committed to a service-managed start.

## Architecture

```mermaid
flowchart LR
  Keyboard[Bluetooth keyboard] --> Device[reMarkable Paper Pro Move]
  Device --> Terminal[rm-literm + PADD e-ink adaptations]
  Terminal --> SecureTransport[Secure remote transport]
  SecureTransport --> Session[Persistent terminal session]
  Session --> Agent[Coding agent runtime]
```

The device is a **viewport**. The shell, the agent, and all work run on a separate
always-on host; the tablet renders bytes. Closing the terminal, losing the keyboard,
sleeping the tablet, or dropping the network does not kill the session — reattaching
returns to the same screen. Full detail in
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Six findings other e-ink developers can reuse

1. **The Paper Pro Move is DRM, not framebuffer.** There is no `/dev/fb*`; the panel
   is `/dev/dri/card0` behind `imx-drm` → `imx-lcdifv3-crtc` → DPI → panel. Every
   `rm2fb` / `mxcfb` / `/dev/fb0`-based tool from the rM2 era therefore cannot work
   unmodified. The real control surface is the vendor's Qt scenegraph plugin, which
   exposes per-rectangle content types and a QML-reachable screen-mode item with a
   `{Mono, FastGrayscale, Color}` enum.
   → [`docs/DISPLAY-INTERNALS.md`](docs/DISPLAY-INTERNALS.md)
2. **Dead keys are compiled into the vendor's Qt platform plugin.** The stock
   keyboard handler is a vendor replacement carrying nine hardcoded keymap tables;
   the US table deliberately maps `KEY_GRAVE` to `Key_unknown`. Patching only the
   first table produces an intermittent bug that reappears after keyboard sleep/wake
   because a *different* table binds. The reproducible, offset-independent fix is in
   [`scripts/patch-libepaper-caps-to-esc.py`](scripts/patch-libepaper-caps-to-esc.py).
   → [`docs/INPUT-INTERNALS.md`](docs/INPUT-INTERNALS.md)
3. **Terminal contrast on e-ink is a palette bug, not a display setting.** The
   terminal emulator promotes bold 16-colour foregrounds by +8, so *bold black*
   renders as `(127,127,127)`. Removing the promotion and darkening "bright black"
   fixes every session at once, instead of forcing truecolour per session.
   → [`patches/`](patches/)
4. **Overlay-aware persistence beats clever `/etc` tricks.** Writes to `/etc` land in
   a volatile tmpfs. Re-applying state on a user-triggered hook (a triple-press of
   the power button) is safer than editing the display-server unit, which bootloops an
   encrypted device.
   → [`scripts/install-autostart.sh`](scripts/install-autostart.sh)
5. **Persistence belongs server-side, not in the multiplexer.** Once the agent
   runtime supervises its own background sessions, the terminal multiplexer's only
   remaining job on this link disappears — and dropping it removes a whole class of
   e-ink redraw and colour-styling problems.
   → [`docs/research/2026-07-07-multiplexer-native-stack.md`](docs/research/2026-07-07-multiplexer-native-stack.md)

6. **Two QML traps specific to this platform.** `Canvas.putImageData()` *never
   renders* — it writes the canvas but never marks the item dirty, so the panel is
   never told to update, and it fails silently. And under Qt6, `import QtQuick 2.0` is
   accepted but hides every property added after 2.0 at runtime, so scenes render
   nothing while `qmllint` passes clean. Both cost a debugging session; both now have
   standing regression scenes.
   → [`playground/`](playground/)

## Repository map

| Path | What is in it |
|---|---|
| `docs/ARCHITECTURE.md` | The stack, generic labels, keystroke path, failure modes |
| `docs/OPERATIONS.md` | Operator manual: connect, keyboard, display, sleep, recovery |
| `docs/DISPLAY-INTERNALS.md` | Reverse-engineering notes on the display pipeline |
| `docs/INPUT-INTERNALS.md` | Bluetooth → HID → evdev → Qt → PTY, and where keys die |
| `docs/LAB-NOTEBOOK.md` | Condensed ledger: confirmed vs. assumed, with dates |
| `docs/RECOVERY.md` | Backup and restore approach, generalized |
| `docs/ECOSYSTEM-APPS.md` | Survey of community tooling and what applies to this device |
| `docs/research/` | Dated research reports with cited sources |
| `playground/` | **GPL-2.0** — a hot-reloading QML/C++ e-ink test harness (18 scenes) |
| `patches/` | **GPL-2.0** — the terminal patch and its change notice |
| `scripts/` | Install, build, deploy, diagnostic, and content scripts |
| `configs/` | Device and host configuration templates |
| `art/` | Wallpaper/gallery **metadata only** — creator, source, licence |
| `PROVENANCE.md` | Per-component origin, licence, modifications |
| `NOTICE.md` | Third-party attribution |
| `AGENTS.example.md` | The agent working contract, with private infrastructure removed |

## Safe quick start

> ### ⚠️ Read this first
> These steps modify a device the manufacturer does not intend you to modify. They
> **void your warranty**, can leave the device in a boot loop, and are specific to
> firmware **3.24.2.0** on the Paper Pro Move. Newer firmware is known to break this
> approach. Nothing here is endorsed by reMarkable. There is no warranty; you accept
> all risk. If you are not comfortable recovering a device over SSH, stop here.

**Read-only inspection first — do this before mutating anything:**

```sh
# 1. Enable Developer Mode on the device, then connect it over USB.
# 2. Capture the device's state read-only. This writes nothing to the device.
sh scripts/capture-state.sh
```

Review the capture. Confirm your firmware version, that `/` is read-only, and which
mounts are overlays. **Do not join Wi-Fi yet.** Only after the updater is frozen
(`scripts/freeze-swupdate.sh`) and the freeze is proven across a reboot should the
device see a network.

Installation order, each step independently verifiable:
`freeze-swupdate` → `install-xovi-appload` → `install-tripletap-offline` →
`install-koreader-appload` → `install-literm-appload` → `install-bt-keyboard` →
`install-tailscale-ssh` → `install-autostart`.

Host-side settings are environment variables, not baked-in values — set
`REMOTE_HOST`, `REMOTE_USER`, and `USB_HOST` before running anything that talks to
your own machines.

## Reproducibility and evidence

- **Confirmed** means observed on the device, with the command or artifact that
  proves it recorded in `docs/LAB-NOTEBOOK.md` on a specific date.
- **Assumed** means sourced from documentation, upstream code, or a community report
  and *not yet* verified on hardware. The notebook keeps these separate on purpose,
  and this README does not promote any assumed item to confirmed.
- Timings and "feel" claims are deliberately absent: no instrumented latency
  measurement has been completed, so no refresh-rate or latency numbers are claimed.
- The terminal patch is reproducible: `scripts/build-literm.sh` clones the exact
  upstream tag, applies the patch in this repo, and builds in the same container
  image upstream CI uses. **This repository intentionally ships no compiled
  binary** — see [`patches/README.md`](patches/README.md) for why.
- The e-ink playground (`playground/`) is published and buildable the same way. It
  ships **no** compiled artifact either.
- **Licensing is mixed and deliberate:** `playground/` and `patches/` are **GPL-2.0**;
  everything else is MIT. The playground is GPL-2.0 because its build scaffold follows
  upstream structure whose provenance could not be verified offline, so the strictest
  applicable licence was adopted on purpose. See `LICENSE` and `playground/README.md`.

## How AI assisted

I defined the product goal, safety constraints, research questions, acceptance
criteria, and on-device verification process. I used coding agents to investigate
sources, propose implementations, generate and review changes, and maintain
documentation. I personally operated the hardware, selected trade-offs, verified
results, rejected incorrect assumptions, and kept confirmed behavior separate from
speculation.

Concretely, the workflow that produced this repository was:

- A written agent contract (`AGENTS.example.md`) with hard constraints — never
  recommend an irreversible action without stating its undo, never trust a version
  number or "it works" claim without re-checking the live source, and treat a
  conflict between a stale brief and a live source as the live source winning.
- A ledger discipline where every claim is tagged confirmed-on-device or assumed,
  with its evidence. Several entries in that ledger are agents' conclusions being
  *corrected* by what the hardware actually did — those corrections were kept, not
  edited out.
- Agents did the source reading, binary symbol analysis, and first-draft
  implementation. I ran every device-touching step myself, decided what was
  acceptable risk, and made every publication decision.

## Limitations and risks

- **Firmware-specific.** Verified only on 3.24.2.0 on the Paper Pro Move. The 3.27
  series is known to break XOVI injection on this device. "Works on the larger Paper
  Pro" does not imply "works on Move."
- **Unsupported modification.** Warranty-voiding, vendor-unsupported, and capable of
  bricking or boot-looping a device.
- **Some fixes live on the read-only rootfs** and must be re-applied after any
  firmware change.
- **Not a laptop replacement.** This is a companion terminal: no browser, a small
  landscape viewport, and an e-ink panel that is calm but not fast.
- **No warranty of any kind.** See `LICENSE`.

## Upstream projects and licences

| Project | Used for | Version referenced | Licence |
|---|---|---|---|
| [asivery/rm-literm](https://github.com/asivery/rm-literm) | The terminal emulator; the patch in `patches/` targets it | tag `v0.1.6` | GPL-2.0 |
| [asivery/xovi](https://github.com/asivery/xovi) | Extension injection runtime | v0.3.3 | see upstream |
| [asivery/rm-xovi-extensions](https://github.com/asivery/rm-xovi-extensions) | `qt-resource-rebuilder` | v19-23052026 | see upstream |
| [asivery/rm-appload](https://github.com/asivery/rm-appload) | App launcher | v0.4.2 (pinned; v0.5.x is 3.26/3.27-only) | see upstream |
| [rmitchellscott/xovi-tripletap](https://github.com/rmitchellscott/xovi-tripletap) | Power-button re-injection | v1.1.0 | see upstream |
| [koreader/koreader](https://github.com/koreader/koreader) | Reader app | v2026.03 aarch64 release | AGPL-3.0 |
| [Tailscale](https://tailscale.com) | Userspace-mode transport | 1.92.5 arm64 | BSD-3-Clause |
| [Eeems-Org/remarkable.guide](https://remarkable.guide) | Community reference | — | — |

Nothing from these projects is redistributed here. `patches/` contains a diff against
rm-literm and is therefore GPL-2.0; `playground/` is GPL-2.0 by deliberate conservative
choice because its build scaffold follows XOVI / rm-appload structure whose provenance
could not be verified. See `LICENSE`, `NOTICE.md`, and `PROVENANCE.md`.

## Media placeholder

A hero image is the single highest-value missing piece. Before adding one:

- Photograph the device in a stand, in daylight, showing a readable terminal.
- The terminal must show a **synthetic** session — no real hostnames, usernames,
  paths, repository names, tokens, notifications, or scrollback.
- Strip EXIF (including GPS) from any photograph before committing.
- No QR codes, no serial numbers, no Wi-Fi/Tailscale names, no visible faces.

---

Built by **Brayden Toulouse**. Questions, corrections, and reproduction reports are
welcome — see `CONTRIBUTING.md` and `SECURITY.md`.

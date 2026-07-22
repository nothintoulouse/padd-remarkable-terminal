# PADD — App & Tool Knowledge Base

Curated from [awesome-reMarkable](https://github.com/reHackable/awesome-remarkable),
filtered for **this build's reality**, not the whole ecosystem. The list there is
fantastic but most of it is for rM1/rM2 and/or assumes the cloud — neither of which
fits PADD. This file is the shortlist that actually serves the mission: a **calm
e-ink reader/notebook + a docked offline terminal**, on a **frozen 3.24.2.0 Move**.

> Functionality, not flavors. Templates, planners, games, RSS/news/calendar/email
> syncers, and academic reference managers are deliberately **excluded** — they don't
> serve the reader-or-terminal mission. If you want one, it's in awesome-reMarkable.

## The three filters every tool must pass

1. **Move-compatible.** The Move (`chiappa`, i.MX93, aarch64) is in the **Paper Pro
   family**, *not* rM1/rM2. Anything rM1/rM2-only is out. AppLoad apps must support
   the `move` aspect ratio. PP-family ≠ Move-confirmed — verify the Move specifically.
2. **Offline / no-cloud.** PADD's whole premise is a firmware-frozen device that
   **never phones the reMarkable cloud** (`device.cloud.remarkable.com`). Any tool
   whose transport *is* the cloud (rmapi, pdf2remarkable, rmfakecloud clients) fights
   the freeze. Prefer SSH, the USB web interface, or P2P.
3. **Install it our way.** We run **manual XOVI/AppLoad with pinned versions**
   (AppLoad v0.4.2 for the 3.24 hash window — see `docs/LAB-NOTEBOOK.md` Phase 2). Many community
   installers (incl. the Syncthing one) bootstrap via **Vellum** and pull the
   *latest* AppLoad — which crash-loops 3.24 (the v0.5.x lesson). **Never run an
   app's auto-installer blind; extract the app payload and drop it into AppLoad
   manually**, keeping our pinned `appload.so`.

## Transport options (how anything gets to/from the device)

| Transport | Reachable? | Use for | Notes |
|---|---|---|---|
| **SSH-over-USB** `root@10.11.99.1` | ✅ always | scp/rsync, admin | The baseline. No network needed. |
| **Tailscale tailnet** | ✅ (userspace tailscaled) | scp/rsync, Syncthing, screen view | Same path the `move` session uses. |
| **USB web interface** (`10.11.99.1` web UI) | 🟡 needs `webinterface-rmpp` mod on PP | drag-drop PDF/EPUB | Stock web UI isn't guaranteed on PP — see below. |
| **reMarkable cloud** | ❌ avoided | — | Conflicts with the freeze. Don't. |

**Bottom line on file transfer:** for an SSH-rich offline build, `scp`/`rsync` over
USB or the tailnet already works and is the simplest thing. Add **Syncthing** when you
want continuous, hands-off sync. Reach for the cloud ecosystem (rmapi et al.) only if
you stand up **rmfakecloud** on the remote host — possible, but heavy; not recommended yet.

## Status legend

- ✅ **on device** — installed and confirmed (see `docs/LAB-NOTEBOOK.md`)
- 🟡 **candidate** — fits the mission + plausibly Move-compatible, **needs on-device
  verification** before trusting (the repo's CONFIRMED-vs-ASSUMED rule applies)
- 🔴 **avoid / blocked** — incompatible with Move, or cloud-dependent (fights the freeze)

---

## Reader / notebook (the calm side)

| Tool | Status | Why it matters | Verify / notes |
|---|---|---|---|
| **KOReader** ([url](https://github.com/koreader/koreader)) | ✅ on device | PDF/EPUB/DjVu reader via AppLoad; mission win #1 | v2026.03, pinned-shim install — `docs/LAB-NOTEBOOK.md` Phase 3 |
| Stock xochitl | ✅ on device | Handwritten notes / PDF markup — **untouched, non-negotiable** | Constraint #1 |

## Terminal / remote (the work side)

| Tool | Status | Why it matters | Verify / notes |
|---|---|---|---|
| **rm-literm** ([url](https://github.com/asivery/rm-literm)) | ✅ on device | The terminal viewport → tmux `move` → Claude Code | `docs/LAB-NOTEBOOK.md` Phase 4–6 |
| **remarkable-ssh / remt / rmtree** | 🟡 candidate | small on-device CLI niceties | Entware-dependent; low priority |

## File transfer & sync

| Tool | Status | Why it matters | Verify / notes |
|---|---|---|---|
| `scp` / `rsync` over SSH | ✅ works | The baseline transfer, offline, already proven | Use USB or tailnet |
| **Syncthing-for-reMarkable** ([url](https://github.com/paviro/Syncthing-for-reMarkable)) | 🟡 candidate (★ recommended) | **Offline P2P sync** to the remote host, no cloud; **explicit Move support** (`syncthing-rm-appload-aarch64.zip`) | Install **manually** — skip its Vellum auto-installer (pins our AppLoad) |
| **rmWebUiTools** ([url](https://github.com/JCN-9000/rmWebUiTools)) | 🟡 candidate | file tree / stats / backup over the **USB web UI** (offline) | Depends on the web UI existing — needs `webinterface-rmpp` on PP |
| **webinterface-rmpp** | 🟡 candidate | brings the stock drag-drop web UI to the Paper Pro family | Enables the above; XOVI/qmd mod — check 3.24 hash compat |
| **rmapi** ([url](https://github.com/ddvk/rmapi)) | 🔴 cloud | Go cloud CLI — only viable against self-hosted **rmfakecloud** | Fights the freeze as-is |
| **pdf2remarkable** | 🔴 cloud | uploads via rmapi → same cloud dependency | Use `scp` + KOReader instead |

## Backup & recovery (the safety net — core mandate)

| Tool | Status | Why it matters | Verify / notes |
|---|---|---|---|
| Phase-0 state capture | ✅ on device | the device-state capture (private) + `docs/RECOVERY.md` — our baseline restore path | Already have it |
| **RCU — reMarkable Connection Utility** ([url](http://www.davisr.me/projects/rcu/)) | 🟡 candidate | offline host-side **full backups, screenshots, templates, firmware** mgmt | Paid; verify Move/3.24 support before relying |
| **reManager** ([url](https://github.com/rmitchellscott/reManager)) | 🟡 candidate | Linux/Mac/Win mod manager (Vellum-based) | Vellum caveat (filter #3) |

## Screen view / streaming (offline, SSH-based — for docs & pairing)

| Tool | Status | Why it matters | Verify / notes |
|---|---|---|---|
| **reSnap** ([url](https://github.com/cloudsftp/reSnap)) | 🟡 candidate (★ for this repo) | one-shot SSH **screenshot** → capture device state into our docs | Reads the framebuffer — PP/Move fb differs from rM2 |
| **goMarkableStream** ([url](https://github.com/owulveryck/goMarkableStream)) | 🟡 candidate | live screen mirror to the Mac, color, actively maintained | fb access — see below |
| **rMview / reStream** | 🟡 candidate | live SSH/VNC screen mirror | older; fb access |

> ⚠ **CONFIRMED BLOCKED (2026-06-24).** All these read `/dev/fb0` — which **does not
> exist on the Move.** The display is `imx-drm`/DRM (`/dev/dri/card0`), not `rm2fb`/
> `mxcfb` (see `docs/DISPLAY-INTERNALS.md` Part F). So reStream/rMview/goMarkableStream/
> reSnap **cannot work unmodified** — they'd need a DRM-aware capture path. Demote from
> 🟡 to 🔴 until someone writes that. The closest working idea on this generation is
> capturing via the Qt/`libqsgepaper` layer, not the framebuffer.

## Package management

| Tool | Status | Why it matters | Verify / notes |
|---|---|---|---|
| **rmpp-entware** ([url](https://github.com/hmenzagh/rmpp-entware)) | 🟡 candidate (★ the answer) | `opkg` + Unix tools (rsync, git, …) into `/opt`→`/home/root/.entware`; **survives firmware updates**; ~13MB | Targets rMPP — packages are generic aarch64, the **installer** is what needs Move verification. Bootstraps from Entware's repo → needs a net path (tailnet/USB-NAT, not WiFi) |
| **Vellum** | 🟡 reference only | the modern PP-family package/mod manager (Toltec's successor) | We chose **manual** XOVI on purpose; know it exists, don't let installers pull it silently |
| **Toltec** ([url](https://github.com/toltec-dev/toltec)) | 🔴 incompatible | rM1/rM2 only — **no Paper Pro / Move** (different SoC; maintainers redirect to Vellum) | Confirmed [#910](https://github.com/toltec-dev/toltec/discussions/910) |

## Note extraction (.rm → PDF/SVG, host-side on the remote host, offline)

| Tool | Status | Why it matters | Verify / notes |
|---|---|---|---|
| **remarks** ([url](https://github.com/lucasrla/remarks)) / **rmrl** / **rmscene** / **lines-are-rusty** | 🟡 candidate | pull handwritten notes off the device into PDF/SVG programmatically | PP uses a newer `.rm` (v6+) variant — verify the parser handles it |

## Display / refresh mods (feed the rendering work; xochitl-side)

> These tune the **stock xochitl** experience (the calm-reader side) and several
> directly touch refresh/palette — relevant to the grayscale/black-text work. All are
> qmd/XOVI mods of the **main UI**, the same injection class as `literm.so`/`appload.so`
> → each needs **3.24.2.0 hash compatibility** checked before loading (the v0.5.x lesson).

| Tool | Status | Why it matters |
|---|---|---|
| **asivery rm-xovi-extensions** ([url](https://github.com/asivery/rm-xovi-extensions)) | 🟡 candidate | framebuffer / Qt / resource / webserver extensions — our base XOVI extension set |
| **ingatellent xovi-qmd-extensions** ([url](https://github.com/ingatellent/xovi-qmd-extensions)) | 🟡 candidate | **color-palette**, stroke-refresh, scroll-distance tweaks |
| **Samarkin / rmitchellscott / StarNumber12046 / NohamR / FouzR** qmd extensions | 🟡 candidate | screen-refresh, gestures, toolbar, clock — pick functionality as needed |

---

## How to add to this kbase

When you trial a tool: move it ✅ only after it's confirmed on the Move, add a
matching `docs/LAB-NOTEBOOK.md` CONFIRMED line with the evidence, and write the install runbook to
`scripts/`. Until then it stays 🟡. Cite the source URL. Keep the three filters above
as the gate — most of awesome-reMarkable fails at least one of them for this build.

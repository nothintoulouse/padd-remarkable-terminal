# Provenance

Every file in this repository is one of:

- **Original** work by Brayden Toulouse, MIT-licensed (`LICENSES/MIT.txt`);
- a **derivative** of an upstream project, governed by that project's licence;
- **generated** from a documented source with reproducible steps; or
- **excluded** (listed at the bottom, with the reason).

Nothing here redistributes third-party source or binaries. Where a file describes
third-party behavior, it is a description written from observation — not a copy.

This is a good-faith compliance record, not legal advice. Unresolved items are
listed as unresolved rather than guessed.

## Matrix

| Public path / component | Original source | Original author / project | Upstream commit / tag | Licence | Local modifications | Required notices | Publish action |
|---|---|---|---|---|---|---|---|
| `README.md`, `PROVENANCE.md`, `NOTICE.md`, `CONTRIBUTING.md`, `SECURITY.md`, `LICENSE` | Written for this repository | Brayden Toulouse | — | MIT | n/a | — | Publish |
| `AGENTS.example.md` | Private `AGENTS.md`, rewritten | Brayden Toulouse | — | MIT | Private host, network, and account details removed; device-specific facts generalized | — | Publish |
| `docs/ARCHITECTURE.md` | Private `docs/STACK-ARCHITECTURE.md`, rewritten | Brayden Toulouse | — | MIT | Rewritten with generic labels; all host/IP/user detail removed | — | Publish |
| `docs/OPERATIONS.md` | Private `docs/OPERATIONS.md`, rewritten | Brayden Toulouse | — | MIT | Personal-automation section removed entirely; hosts/IPs/tokens removed | — | Publish |
| `docs/LAB-NOTEBOOK.md` | Condensed from the private 125 KB `LOG.md` | Brayden Toulouse | — | MIT | Curated; confirmed/assumed distinction preserved verbatim in meaning; identifiers removed | — | Publish |
| `docs/RECOVERY.md` | Private `docs/recovery-restore.md`, rewritten | Brayden Toulouse | — | MIT | Storage locations, host names, and backup inventory removed | — | Publish |
| `docs/DISPLAY-INTERNALS.md` | Original observation notes | Brayden Toulouse | — | MIT | Host/route identifiers replaced with generic labels | Describes vendor binaries; contains no vendor code | Publish |
| `docs/INPUT-INTERNALS.md` | Original observation notes | Brayden Toulouse | — | MIT | Bluetooth device address redacted | Describes vendor binaries; contains no vendor code | Publish |
| `docs/ECOSYSTEM-APPS.md` | Original survey (was `docs/APPS.md`) | Brayden Toulouse | — | MIT | Host names generalized | Links to third-party projects; no code copied | Publish |
| `docs/SLEEP-WALLPAPER.md` | Original notes | Brayden Toulouse | — | MIT | Host names generalized | — | Publish |
| `docs/research/2026-07-07-eink-tui-scrolling-landscape.md` | Original agent-assisted research report | Brayden Toulouse (agent-assisted; sources cited in-document) | — | MIT | Name/host references generalized | Cites third-party docs by URL | Publish |
| `docs/research/2026-07-07-multiplexer-native-stack.md` | Original agent-assisted research report | Brayden Toulouse (agent-assisted) | — | MIT | Host references generalized | Cites third-party docs by URL | Publish |
| `docs/research/2026-07-16-modos-labs-eink-refresh.md` | Original agent-assisted research report | Brayden Toulouse (agent-assisted) | — | MIT | none needed | Cites Modos Labs public material by URL | Publish |
| **`patches/literm-eink-colourtable.patch`** | **Diff against `rm-literm` `parser.cpp`** | **asivery / rm-literm** | **tag `v0.1.6`** | **GPL-2.0** | **This IS the modification: removes two bold→bright foreground promotions; changes ColourTable[8] from (127,127,127) to (90,90,90)** | **GPLv2 text + change notice — see `patches/README.md`** | **Publish as GPL-2.0** |
| `patches/README.md` | Written for this repository | Brayden Toulouse | — | GPL-2.0 (travels with the patch) | n/a | Serves as the GPLv2 §2(a) change notice | Publish |
| `scripts/build-literm.sh` | Original build driver | Brayden Toulouse | Clones rm-literm `v0.1.6`; uses container `eeems/remarkable-toolchain:latest-rmpp` | MIT (invokes GPL-2.0 sources it does not contain) | n/a | Names the exact upstream tag and toolchain image | Publish |
| `scripts/deploy-literm-eink.sh` | Original | Brayden Toulouse | — | MIT | Host, user, and artifact paths converted to required environment variables | — | Publish |
| `scripts/install-xovi-appload.sh`, `install-tripletap-offline.sh`, `install-koreader-appload.sh`, `install-literm-appload.sh` | Original install runbooks | Brayden Toulouse | Fetch upstream release assets at run time; nothing vendored | MIT | Host names generalized | Each names its upstream project + version | Publish |
| `scripts/install-bt-keyboard.sh` | Original | Brayden Toulouse | — | MIT | Bluetooth device address replaced with a placeholder | — | Publish |
| `scripts/install-tailscale-ssh.sh` | Original | Brayden Toulouse | Downloads Tailscale 1.92.5 arm64 static at run time | MIT | Host/IP/user replaced with required environment variables | Tailscale is BSD-3-Clause; not vendored | Publish |
| `scripts/install-autostart.sh` | Original | Brayden Toulouse | Configures `xovi-tripletap`'s documented `PRE_START_COMMANDS` hook | MIT | Host names generalized | Names xovi-tripletap v1.1.0 | Publish |
| `scripts/freeze-swupdate.sh`, `capture-state.sh`, `gate-and-start.sh`, `padd-net-diag.sh`, `padd-stay-awake.sh` | Original | Brayden Toulouse | — | MIT | Host names → `$USB_HOST` / generic | — | Publish |
| `scripts/patch-libepaper-caps-to-esc.py` | Original | Brayden Toulouse | — | MIT | none needed | Operates on a vendor binary **on the user's own device**; contains no vendor bytes or code | Publish |
| `scripts/install-sleep-wallpaper.sh`, `test-sleepscreen-reread.sh` | Original | Brayden Toulouse | — | MIT | Host names → `$USB_HOST` | — | Publish |
| `scripts/drop-pdf-to-remarkable.sh`, `drop-epub-to-remarkable.sh`, `fix-pdf-rotation.sh` | Original | Brayden Toulouse | Writes the vendor's documented-by-observation sidecar format | MIT | Host names generalized | — | Publish |
| `scripts/setup-eink-claude-config.sh` | Original | Brayden Toulouse | — | MIT | Host/user generalized | Configures a third-party CLI; no third-party code | Publish |
| `scripts/build-gallery.py`, `fetch-museum.py`, `resolve-canon.py`, `contact-sheet.py`, `eink_score.py`, `gen-*.py` | Original | Brayden Toulouse | Query public APIs (Wikimedia Commons, Art Institute of Chicago, The Met) at run time | MIT | none needed | Sets a descriptive User-Agent per Wikimedia policy | Publish |
| `configs/95-ktg2-wakelock.rules` | Original udev rule, modeled on the stock `43-charger.rules` *pattern* | Brayden Toulouse | — | MIT | Written from scratch against the observed pattern; no vendor rule text copied | — | Publish |
| `configs/literm-settings.ini`, `literm-menu.xml` | Original configuration for rm-literm | Brayden Toulouse | Consumed by rm-literm v0.1.6 | MIT (configuration data, not code) | Host label genericized | — | Publish |
| `configs/remote-connect.sh`, `remote-menu.sh`, `move-session.sh`, `padd-agent.sh`, `literm-launch.sh`, `device-profile.sh`, `device-setup.sh`, `rotate-sleep.sh`, `capsfix` | Original | Brayden Toulouse | — | MIT | Hosts/users/IPs converted to environment variables or generic labels | — | Publish |
| `configs/qr`, `qr-browser`, `qr-login` | Original | Brayden Toulouse | Optional runtime dependency on `qrencode` (not vendored) | MIT | Host names generalized | — | Publish |
| `configs/known-hotspots.conf.example` | Original template | Brayden Toulouse | — | MIT | Template only; never held a real value | — | Publish |
| `art/sheets/*.json`, `art/canon/*.json`, `art/canon/*.txt` | Original curation manifests | Brayden Toulouse (curation); the works themselves are third-party | Records `title`, `artist`, `license`, and `source` URL per work | MIT (the *manifest*); each listed work carries its own stated licence | none needed | Preserves creator, title, licence, and source URL per work | Publish (metadata only) |
| `art/GALLERY.md`, `art/GALLERY-SOURCES.md` | Original | Brayden Toulouse | — | MIT | Name references generalized | Records per-source licence verdicts, including unresolved ones | Publish |
| `LICENSES/GPL-2.0.txt` | Verbatim GNU GPL v2 | Free Software Foundation | 1991 | Verbatim-copy permitted | None (verbatim; MD5 `59530bdf33659b29e73d4adb9f9f6552`) | — | Publish |
| `LICENSES/MIT.txt` | MIT licence text | — | — | — | Copyright line set to Brayden Toulouse, 2026 | — | Publish |

## Unresolved — requires a decision before publication

### 1. The e-ink playground (`playground/`) — HELD BACK

The private repository contains a QML/C++ e-ink test harness (18 test scenes, a
metrics API, hot-reloading) built as an XOVI extension with an AppLoad frontend. It is
the most reusable single artifact in the project and it is **deliberately absent from
this candidate**, because four scaffold files follow upstream templates whose licences
were not verified:

| File | Concern |
|---|---|
| `playground/src/xovibase.c` | 8-line XOVI construction glue including the generated `xovi.h`; follows the XOVI extension pattern. Written or copied? |
| `playground/playground.pro` | qmake project invoking `xovigen.py` from the XOVI repo; structurally the documented XOVI extension build |
| `playground/playground.xovi` | XOVI extension descriptor — a format defined by XOVI |
| `playground/appload/manifest.json` | AppLoad manifest — a schema defined by rm-appload |

**To clear it:** confirm the licence declared by `asivery/xovi` and `asivery/rm-appload`,
and diff these four files against the upstream templates and against `rm-literm`'s
`.pro` (rm-literm is GPL-2.0 — if the build files were adapted from it, the playground
inherits GPL-2.0, not MIT). The scene `.qml` files and `src/metrics.cpp` appear to be
original and would be publishable under either outcome; the whole directory is held
until the scaffold question is answered.

### 2. The compiled terminal extension — OMITTED BY DECISION

`dist/literm-aarch64-eink.so` is a compiled, modified GPL-2.0 work. Redistributing it
triggers the complete corresponding-source and written-offer obligations of GPLv2 §3.
It is **not** in this repository. The patch and a reproducible build script are
provided instead. Do not add the binary without deliberately satisfying §3 —
"we linked to upstream" is not sufficient, and the public fork branch
`nothintoulouse/rm-literm@padd-eink-crisp` has **not** been shown to be the same change
set as this `v0.1.6` patch. That relationship is documented as *unresolved* in
`patches/README.md` rather than asserted.

### 3. `dist/playground-aarch64.so`, `dist/playground-resources.rcc` — OMITTED

Compiled artifacts with the same unresolved scaffold provenance as item 1.

### 4. Gallery image files — NOT INCLUDED, BY DESIGN

The image corpus (approximately 5.22 GB, 1133 works) is untracked in the private
repository and is not included here. Only metadata is published. `art/GALLERY-SOURCES.md`
records per-source licence verdicts including the ones the private notes flag as
unverified — those flags are preserved, not resolved. Do not publish any image file
without verifying redistribution rights work by work.

## Deliberately excluded private material

| Excluded | Why |
|---|---|
| The entire private Git history, branches, PR refs, and deleted objects | Fresh history only; deleted objects included the compiled playground extension |
| `LOG.md` (125 KB raw ledger) | Contains host names, tailnet and LAN addresses, one public WAN endpoint, Bluetooth addresses, hotspot SSID, personal document titles, and personal-workflow detail. Condensed into `docs/LAB-NOTEBOOK.md` instead |
| `docs/state/**` (24 raw device dumps) | Raw system state: hostname, partition map, running process list, systemd unit inventory, DNS resolver, mount table |
| `docs/00-agent-brief.md` | Founding brief; superseded, and contains personal infrastructure |
| `.agent/handoffs/**` (13 files) | Private session-handoff records |
| `.claude/**` | Private agent commands, skills, and session configuration |
| `docs/superpowers/**` | Private internal specs and plans |
| `backups/` (untracked, gitignored) | Full `/home/root` tarball and a 141 MB rootfs image. **Contains an SSH host private key, `authorized_keys`, and the Wi-Fi supplicant configuration.** Never committed; must never be |
| `configs/known-hotspots.conf`, `wifi_networks.conf` | Filled configuration holding a Wi-Fi PSK. Gitignored upstream; only the `.example` template is published |
| `configs/sf-menu.sh` personal session names, `padd-agent.sh` prompt text | Rewritten to remove personal session and repository names |
| `docs/OPERATIONS.md` §8b (phone-shortcut automation) | Documents a personal HTTP trigger service, its port, its token file path, and a tailnet address |
| `docs/qr-login-design.md`, `docs/captive-portal-viability.md` | Describe a specific employer's captive portal and a personal OAuth workflow |
| `docs/PLAYGROUND-API.md`, `docs/PLAYGROUND-TESTS.md` | Documentation for the held-back playground; will follow it if item 1 resolves |
| Personal document titles and file names in the PDF-drop examples | Replaced with generic examples |

# INPUT-INTERNALS — the keyboard & keystroke path

Everything about how a key on the Keys-To-Go 2 becomes a byte in Claude Code:
what the keyboard sends on the wire, how the kernel, Qt, and literm transform it,
why `` ` `` `~` `^` and the iPad function row behave the way they do, and exactly
what to capture on-device to close the remaining gaps. This is the **input**
companion to `docs/DISPLAY-INTERNALS.md` (display) and `docs/ARCHITECTURE.md`
(shell→ssh→tmux→claude). The transport/tmux half of the keystroke path lives in
STACK-ARCHITECTURE Part E; this doc owns keyboard → literm-PTY.

> **Status & provenance.** Web/source claims were verified against the Linux
> 6.12 kernel source, Qt5 qtbase source, Logitech docs, and the BlueZ/HID specs
> (cited inline). On-device facts come from `docs/LAB-NOTEBOOK.md` (Phase 5 + the issue-#7
> evtest capture) and the device-state capture (private). **The full in-situ capture
> — the HID report descriptor + an `evtest` sweep of every special key in both
> Easy-Switch modes — is DEFERRED by request** (it needs xochitl stopped to drop
> its evdev grab; disruptive). Part I is the capture plan for that session.
> Anything not yet observed is tagged **[CAPTURE]**; corrections to older repo
> notes are in Part G.

---

## Part A — The keyboard: Logitech Keys-To-Go 2 (Apple/iPad variant)

**Identity (CONFIRMED on-device + product docs):** BLE HID keyboard, USB-style
**VID `0x046D` (Logitech) / PID `0xB38D`**, Bluetooth bus `0x0005`, modalias
`input:b0005v046DpB38D…`. BD address **`AA:BB:CC:DD:EE:FF`**, paired/bonded/
trusted, HID service `0x1812`, LE passkey-entry pairing (docs/LAB-NOTEBOOK.md Phase 5). evdev
nodes: **`event4` = "Keys-To-Go 2 Keyboard"** (the keyboard collection) plus
**`event5`/`event6` = media** (the consumer collection surfaces as separate
nodes — see Part B).

**This is the iPad/Apple SKU, not the universal one** (B38D, part numbers in the
920-012xxx family, e.g. 920-012866 graphite). The distinguishing tells, all
matching what we see: top-left key is **Home** (not Esc), modifier row is
**Globe 🌐 · Control · Option ⌥ · Command ⌘ with NO separate Fn** (the universal
SKU instead prints an Esc + an Fn key). 2×CR2032 cells, scissor switches,
3-device Easy-Switch.
([Logitech iPad page](https://www.logitech.com/en-us/products/tablet-keyboards/keys-to-go2-apple.html),
[Macworld review](https://www.macworld.com/article/2371543/logitech-keys-to-go-2-review.html).)

**The function/shortcut row** (from the Logitech setup-guide PDF; the iPad SKU's
macOS/iPadOS assignment):

| Pos | Keycap | Action | Track keys? |
|---|---|---|---|
| F1 | **Home** (house) | Home | |
| F2–F4 | Easy-Switch 1/2/3 | BT device select | |
| F5 / F6 | Brightness −/+ | screen brightness | |
| F7 | **Mission Control** | Exposé/app switcher | |
| F8 | **Emoji** | emoji picker | |
| F9 | **Screenshot** | screen capture | |
| F10 | Play/Pause | media | **no prev/next** — only play/pause |
| F11 | Mute | | |
| F12 / (F13) | Volume −/+ | | |
| del | Screen Lock (long-press) | lock | |

There is **no dedicated Dictation, Spotlight, or Focus key** — on iPadOS those
are Globe-combos, synthesized host-side by Apple, not separate keycaps.

**BLE HOGP shape (predicted, [CAPTURE] to confirm exact reports):** a standard
HID-over-GATT service exposing a boot-protocol keyboard report (modifier byte +
6 keycodes) plus ≥1 Consumer Control collection for the function row. **No HID
report-descriptor dump for `046D:B38D` exists anywhere online** — searched USB-ID
DBs, kernel hwdb, forums, GitHub. The descriptor must be captured locally
(Part I).

---

## Part B — Receive path: BLE radio → evdev keycode (the kernel)

The device's kernel is **Linux `6.12.20+git-imx93-chiappa`** (NOT 5.4 — see
Part G correction), aarch64. The BT side of the NXP IW612 combo chip is driven
by **`btnxpuart`** (mainline since kernel 6.4, so present here; blacklisted by
default, `modprobe`d by `setup.sh` — docs/LAB-NOTEBOOK.md Phase 5/7). For **BLE / HID-over-GATT
there is no `hidp` module**; the HID transport runs in userspace inside
`bluetoothd`'s HoG plugin and injects through `/dev/uhid`:

```
KTG2 radio ─ BLE L2CAP/ATT/GATT ─▶ btnxpuart (HCI/UART) ─▶ bluetooth.ko (core)
   ─▶ bluetoothd HoG plugin: reads Report Map (GATT 0x2A4B), opens /dev/uhid,
       UHID_CREATE2(descriptor), forwards each report as UHID_INPUT2
   ─▶ uhid.ko ─▶ hid core (parses descriptor) ─▶ hid-generic ─▶ hid-input.c
       (usage → KEY_*) ─▶ input core ─▶ evdev ─▶ /dev/input/event4 (+5/6)
```
([BlueZ hog.c](https://github.com/bluez/bluez/blob/master/profiles/input/hog.c),
[kernel HID intro](https://docs.kernel.org/hid/hidintro.html).) The keyboard
binds **`hid-generic`**, NOT `hid-apple` — `hid-apple`'s device table is keyed to
Apple's VID `0x05AC`, so a Logitech-VID keyboard gets none of the Apple
vendor-page handling. This single fact governs Part F.

**Three independent mapping layers — do not conflate them:**

| Layer | Owner | Maps | Tunable by |
|---|---|---|---|
| 1 | **kernel `hid-input.c`** | HID usage → `KEY_*` keycode | per-device quirk drivers only |
| 2 | **udev hwdb** | scancode → keycode (`KEYBOARD_KEY_…`) | `/etc/udev/hwdb.d` |
| 3 | **Qt (xochitl)** | keycode → character/text | a `.qmap` (Part C) |

`evtest` reads the output of layers 1+2 (the `KEY_*`). The literm/character
behavior is layer 3. **For our `` ` `` bug, evtest already proves layers 1+2 are
correct** (it shows `KEY_GRAVE(41)`), so the fault is layer 3 — not the kernel,
not hwdb. A hwdb remap **cannot** help here; it only changes *which keycode* a
scancode yields, and the keycode is already right.

**`MSC_SCAN` decoding** (what evtest prints alongside each key): it's the HID
usage as `page<<16 | usage`. So our captured `` ` ``→`70035` = page `0x07`
(keyboard) usage `0x35` (grave); Globe→`c029d` = page `0x0C` (consumer) usage
`0x29D`. This lets a capture tell standard-page keys from Apple-vendor-page ones
at a glance.

---

## Part C — evdev keycode → Qt character (where `` ` `` `~` die)

xochitl is a Qt5 app on eglfs/linuxfb reading the keyboard through Qt's
**`QEvdevKeyboardHandler`**. Per keypress it scans its active keymap for an entry
matching `(keycode, current-modifier-level)`; from the matched `Mapping` it takes
`unicode` (the character) and `qtcode` (the `Qt::Key`), and builds a
`QKeyEvent`. If **no entry matches**, it logs *"Could not find a suitable mapping
for keycode: N"* and **emits no event at all**. If an entry matches but
`unicode == 0xffff`, it emits the `Qt::Key` with **empty text()** (normal for
modifiers, F-keys, arrows, and Ctrl+letter — the app generates the control char
itself).
([qtbase qevdevkeyboardhandler.cpp](https://code.qt.io/cgit/qt/qtbase.git/tree/src/platformsupport/input/evdevkeyboard/qevdevkeyboardhandler.cpp).)

**The corrected root cause of the dropped backtick** (this supersedes docs/LAB-NOTEBOOK.md's
"Qt's keymap lacks KEY_GRAVE"): Qt5's *built-in default* keymap **does** contain
`KEY_GRAVE(41) → grave / asciitilde` (verified in qtbase 5.12 & 5.15
`qevdevkeyboard_defaultmap_p.h`). So a vanilla Qt app would type `` ` `` fine.
The reMarkable instead launches xochitl with
`QT_QPA_EVDEV_KEYBOARD_PARAMETERS=…:keymap=<their .qmap>`, and **a loaded `.qmap`
fully *replaces* the default (Qt never merges)**. reMarkable's whole Type-Folio
layout system is built on per-layout `.qmap` files, so xochitl is firmly on the
evdev/qmap path. The active `.qmap` either omits keycode 41's plain level or
models it as a **dead key** → the press resolves to nothing committed. Because
the loss is in this shared QPA layer, it shows up in **both** stock xochitl text
fields *and* literm — exactly the observed symptom.
([Qt5 default map](https://raw.githubusercontent.com/qt/qtbase/5.15/src/platformsupport/input/evdevkeyboard/qevdevkeyboard_defaultmap_p.h),
[reMarkable keymap/qmap usage](https://dragly.org/2017/12/01/developing-for-the-remarkable/).)

**The fix (still a `.qmap`, but built right):** generate a corrected `.qmap` with
`kmap2qmap` (a **host** tool from qttools — build it on the Mac, copy only the
binary `.qmap` to the device; do not cross-compile/run it on-device) from a kmap
fragment like:
```
keycode 41 = grave asciitilde
    shift   keycode 41 = asciitilde
```
point xochitl's `keymap=` at it (deploy in `/home`). **Risk:** a malformed-but-
valid `.qmap` that passes the magic/version check can leave *all* keys dead —
test over SSH, keep the env-var/file revert handy. A clean load *failure* is safe
(Qt falls back to the built-in default).

---

## Part D — Qt → literm → PTY bytes (boundary 4)

literm receives the `QKeyEvent` (`TextRender::keyPressEvent` →
`Terminal::keyPress(key, mods, text)`) and runs a **hardcoded legacy VT/xterm
encoder** (`terminal.cpp`). It is **not** a modern terminal: **no
modifyOtherKeys, no CSI-u, no kitty protocol, no extended keys** (confirmed by
source — there is no such code path). The repertoire it can emit:

| Key class | Bytes |
|---|---|
| Ctrl + letter | `0x01–0x1A` (uppercase ASCII − 0x40) |
| Enter / Shift+Enter | `CR 0x0D` / **`LF 0x0A`** |
| Backspace / Ctrl+BS | `0x7F` / `0x1F` |
| Tab / Shift+Tab | `0x09` / `CSI Z` |
| Esc | `0x1B` |
| Arrows (plain) | `CSI A/B/C/D` (or `SS3` in app-cursor mode) |
| Arrows / Home/End/PgUp/Dn/F-keys **+ modifiers** | `CSI 1;<m>X` / `CSI n;<m>~`, where `m = 1+(Shift1|Alt2|Ctrl4)` |
| Home/End/F1–F4 (plain) | `SS3 H/F/P/Q/R/S` |
| Alt + key | the key's bytes, **ESC-prefixed** |
| printable | UTF-8 of `text()` |

PTY setup: `forkpty()`, child env `TERM=<envVarTERM>` (= `xterm-256color` from
settings.ini) + `LD_PRELOAD` cleared, runs the login shell (`-sh --login`);
resize via `TIOCSWINSZ`. `keyloader.cpp` is the **on-screen** keyboard layout
loader only — it is **not** in the physical-key path. literm also auto-answers a
Primary-DA query (`ESC[c`) with a static `ESC[?1;2c` (the `1;2c` artifact origin;
see STACK-ARCHITECTURE D-d).

**Consequence:** any keystroke that has no legacy encoding (Ctrl+digit,
Ctrl+punctuation, Shift as a distinct flag on printables) **cannot leave literm**
as a distinct sequence — it collapses to the base key or nothing. tmux downstream
can only re-encode what literm sent, so this is a hard ceiling fixable only by
patching literm (add CSI-u output). The lucky exception: **Shift+Enter works as a
newline in Claude Code** because literm sends `LF (0x0A)` = Claude's universal
`Ctrl+J` newline.

---

## Part E — Stock xochitl vs literm: why they differ

The keyboard feeds the **same Qt layer** (Part C) to both stock text fields and
literm; they diverge only *after* the `QKeyEvent`. This splits the issue-#7 keys
into two distinct bugs (docs/LAB-NOTEBOOK.md, on-device tested):

| Key | Stock xochitl | literm | Diagnosis |
|---|---|---|---|
| `` ` `` / `~` (KEY_GRAVE) | ❌ fails | ❌ fails | **Layer 3 (Qt .qmap)** — shared, so both fail. Fix = `.qmap` (Part C) |
| `^` (Shift+KEY_6) | ✅ works | ❌ fails | KEY_6 *is* mapped (stock proves it), so this is a **literm-specific** Qt-key→PTY bug for caret. Fix = literm patch. Exact mechanism **[VERIFY]** (check `Terminal::keyPress` text handling when Shift is set) |

"Stock seems to work fine" is therefore only *mostly* true: stock shares the
backtick/tilde gap; it just doesn't expose the caret bug because stock isn't
turning keys into PTY bytes.

---

## Part F — Special keys & modifiers: HID usage → KEY_* (kernel 6.12) → does it reach the terminal

Built on kernel **6.12** `hid-input.c` + `input-event-codes.h` (verified), with
on-device evtest where we have it. "Reaches terminal?" = whether the resulting
`KEY_*` produces useful bytes through Qt→literm→tmux→Claude. **Most function-row
keys produce a `KEY_*` that no terminal app consumes → inert in our chain even
when the kernel maps them.**

### Modifiers

| Key | HID usage | evdev KEY_* | In terminal |
|---|---|---|---|
| Control ⌃ | Kbd 0xE0 | `KEY_LEFTCTRL` (29) | ✅ the essential terminal modifier |
| Option ⌥ | Kbd 0xE2 | `KEY_LEFTALT` (56) | ✅ acts as Meta/Alt (ESC-prefix) |
| Command ⌘ | Kbd 0xE3 | `KEY_LEFTMETA` (125) | ⚪ inert — no Super bindings in literm/tmux/Claude |
| Globe 🌐 | **Consumer 0x29D** (CONFIRMED, scan `c029d`) | `KEY_KBD_LAYOUT_NEXT` (584) | ⚪ inert — single keypress, no chord; not an Apple-vendor drop |

Globe is **confirmed** as Consumer `0x29D` (so the "Apple-vendor-page drop" risk
is moot for this unit) — but `KEY_KBD_LAYOUT_NEXT` is a single keypress no
terminal layer listens to, and **it is not a modifier on Linux** (the Globe-as-
layer behavior is Apple host-side only). To get Globe-as-Fn you'd synthesize it
(keyd/xkb/.qmap).

### Function row (kernel 6.12 maps far more than 5.4 would have)

| Keycap | HID usage | evdev KEY_* (6.12) | Status |
|---|---|---|---|
| Brightness −/+ | Consumer 0x070 / 0x06F (CONFIRMED `c0070`/`c006f`) | `KEY_BRIGHTNESSDOWN/UP` (224/225) | ✅ kernel maps; ⚪ inert in terminal |
| Play/Pause | Consumer 0xCD (CONFIRMED `c00cd`) | `KEY_PLAYPAUSE` (164) | ✅ maps; ⚪ inert |
| Mute | Consumer 0xE2 (CONFIRMED `c00e2`) | `KEY_MUTE` (113) | ✅ maps; ⚪ inert |
| Volume −/+ | Consumer 0xEA / 0xE9 (CONFIRMED `c00ea`/`c00e9`) | `KEY_VOLUMEDOWN/UP` (114/115) | ✅ maps; ⚪ inert |
| Home (F1) | Consumer 0x223 *(or* Kbd 0x29 Esc *— [CAPTURE])* | `KEY_HOMEPAGE` (172) | ✅ if 0x223; **NOT Escape** |
| Mission Control (F7) | Consumer 0x29F | `KEY_SCALE` (120) | ✅ maps on 6.12 (was "nothing" on 5.4); ⚪ inert. [CAPTURE] usage |
| Emoji (F8) | Consumer 0x0D9 | `KEY_EMOJI_PICKER` (0x249) | ✅ maps on 6.12; ⚪ inert. [CAPTURE] |
| Screenshot (F9) | (no stable usage) | — | ❌ 6.12 has **no** HID→`KEY_SELECTIVE_SCREENSHOT` mapping → `KEY_UNKNOWN`. The one key that's nothing regardless |
| Easy-Switch (F2–F4) | handled in keyboard firmware | — | ⚪ never reaches the host (BT device switch) |

**Buckets, corrected for 6.12 + hid-generic:**
- **(a) work cleanly:** all alphanumerics, Ctrl/Option/Command/Shift, Esc,
  arrows, Tab; the media/brightness/volume block; Home & Spotlight *if* sent as
  AC usages.
- **(b) map in-kernel but inert in a terminal:** brightness/media/volume,
  Mission Control, Emoji, Dictation, Globe — they become valid `KEY_*` no
  terminal app acts on. Useful only if you wire them to actions (keyd/udev →
  scripts) on-device.
- **(c) nothing at all:** Screenshot (no kernel mapping); any key the KTG2
  happens to send on the **Apple Vendor page 0xFF** (hid-generic drops it) —
  none observed so far, but only a descriptor dump rules it out.

The KTG2 **swaps its HID descriptor per Easy-Switch OS mode**, so capture in both
the Mac and iPad modes (Part I).

---

## Part G — Corrections to existing repo notes

1. **Kernel is 6.12.20, not 5.4.** `os-release VERSION_ID=5.4.107` is the Codex
   Linux *distro* version; `uname -a` = `6.12.20+git-imx93-chiappa`. Earlier
   input analysis seeded with "5.4" wrongly concluded several function keys
   "produce nothing because the keycode doesn't exist" — on 6.12 those keycodes
   *and* their `hid-input.c` mappings exist (Part F). — the device-state capture (private)
2. **Backtick cause tightened** (Part C): not "Qt lacks KEY_GRAVE" but
   "reMarkable's `.qmap` replaces Qt's (complete) default and drops keycode 41."
   Same fix family, sharper diagnosis + a concrete on-device check. Update
   docs/LAB-NOTEBOOK.md:43/83, OPERATIONS.md §3.
3. **Globe is Consumer 0x29D (confirmed)** → `KEY_KBD_LAYOUT_NEXT(584)`, matching
   the LOG scancode `c029d`. No Apple-vendor-page ambiguity for this unit.

---

## Part H — Fixes, ranked

1. **`` ` `` `~`: corrected `.qmap`** loaded via `QT_QPA_EVDEV_KEYBOARD_PARAMETERS`
   `keymap=` (Part C). Fixes both stock + literm. Risk: a bad qmap kills all keys
   — test over SSH. *First confirm what `keymap=` xochitl currently uses (Part I)
   so you extend the right file, not replace a working multi-layout one.*
2. **`^`: literm patch** to its Qt-key→PTY caret handling (Part E) — only after
   pinning the exact mechanism. Bundles naturally with…
3. **modifyOtherKeys/CSI-u in literm** (boundary-4 ceiling, STACK-ARCHITECTURE
   G): a larger literm patch to emit extended keys, then `set -s extended-keys
   always` + `extended-keys-format csi-u` on the remote host. Only worth it if richer
   Claude key combos are actually needed.
4. **Globe/function-row → actions** (optional): map `KEY_KBD_LAYOUT_NEXT` /
   Mission-Control / Emoji `KEY_*` to device scripts via `keyd` or a udev/evdev
   handler — they're inert otherwise.
5. **NOT a fix:** udev hwdb keycode remap (the keycodes are already correct) and
   any hid-apple ISO-tilde quirk (hid-apple never binds this keyboard).

---

## Part I — On-device capture plan (the deferred in-situ work)

Run with the device awake on WiFi + KTG2 connected (`ssh root@padd`). xochitl
holds an **exclusive evdev grab**, so for live key events either stop xochitl
(`systemctl stop xochitl`; disruptive — coordinate) or use `evtest --grab` on the
specific node after stopping xochitl. Capture in **both** Easy-Switch Mac and
iPad modes (the descriptor changes).

**1. HID report descriptor (no xochitl stop needed):**
```sh
ls -l /sys/bus/hid/devices/                  # find 0005:046D:B38D.*
hexdump -C /sys/bus/hid/devices/0005:046D:B38D.*/report_descriptor
# decode offline with hidrd-convert / usb.org parser (hid-tools unlikely on-device)
```
**2. Full evtest sweep** (xochitl stopped) of every special key + modifier on
`event4` (and `event5/6` for consumer): Home/F1, Easy-Switch, Brightness,
Mission Control, Emoji, Screenshot, Play/Mute/Vol, del/lock, Globe, ⌘/⌥/⌃, and
re-confirm `` ` `` `~` `^` `6`. Record `MSC_SCAN` (HID usage) + resulting `KEY_*`
(or silence) per key. (Several already done — Part F "CONFIRMED" rows.)
**3. Which `.qmap` xochitl uses (resolves Part C):**
```sh
PID=$(pidof xochitl); tr '\0' '\n' < /proc/$PID/environ | grep -i QT_QPA
find / -name '*.qmap' 2>/dev/null
# optional: relaunch a Qt app with QT_LOGGING_RULES='qt.qpa.input*=true' and press `
```
**4. Verify `^`-in-literm mechanism** (Part E): with literm open, `cat -v` and
press Shift+6 vs the on-screen `^`; compare bytes.

### Characterization tests (the "unit tests" the charge asked for)
Design now, execute on-device. A keystroke→byte harness, two levels:
- **Layer-1/2 (kernel):** a script asserting `evtest` emits the expected
  `KEY_*`/`MSC_SCAN` for a fixed key list (a golden table = Part F "CONFIRMED"
  rows). Regression-guards a kernel/hwdb change.
- **Boundary-4 (literm→PTY):** run a shell in literm under `cat -v` (or `showkey
  -a` / a tiny `read`-and-`od -An -tx1` harness), press each key from a fixed
  list, assert the emitted bytes equal the Part D table (e.g. `Ctrl+C`→`03`,
  `Up`→`1b 5b 41`, `Shift+Enter`→`0a`, `` ` ``→ *nothing* until the `.qmap` fix,
  then→`60`). This characterizes behavior instead of guessing and proves a fix
  without re-reasoning. Store golden bytes in the repo so the `.qmap`/literm
  patches can be validated against it.

---

### Primary sources
- Linux 6.12 `hid-input.c` (Consumer 0x0C switch: 0x29d/0x29f/0x0d8/0x0d9/0x2a2; DND on GenDesk 0x90): https://raw.githubusercontent.com/torvalds/linux/v6.12/drivers/hid/hid-input.c
- Linux 6.12 `input-event-codes.h` (KEY_* values): https://raw.githubusercontent.com/torvalds/linux/v6.12/include/uapi/linux/input-event-codes.h
- hid-apple binds Apple VID 0x05AC only → Logitech = hid-generic: https://github.com/free5lot/hid-apple-patched/blob/master/hid-ids.h
- BlueZ HoG (BLE HID → uhid): https://github.com/bluez/bluez/blob/master/profiles/input/hog.c · kernel HID intro: https://docs.kernel.org/hid/hidintro.html
- Qt5 evdev keyboard handler + default map: https://code.qt.io/cgit/qt/qtbase.git/tree/src/platformsupport/input/evdevkeyboard/ · kmap2qmap: https://doc.qt.io/qt-5/qt-embedded-kmap2qmap.html · embedded input env: https://doc.qt.io/qt-6/inputs-linux-device.html
- udev hwdb (60-keyboard.hwdb / format): https://github.com/systemd/systemd/blob/main/hwdb.d/60-keyboard.hwdb · https://wiki.archlinux.org/title/Map_scancodes_to_keycodes
- rm-literm source: `/private/tmp/rm-literm` (terminal.cpp / ptyiface.cpp / keyloader.cpp) — github.com/asivery/rm-literm · issue #7: https://github.com/asivery/rm-literm/issues/7
- Logitech Keys-To-Go 2 (Apple) docs: https://www.logitech.com/en-us/products/tablet-keyboards/keys-to-go2-apple.html
- On-device: `docs/LAB-NOTEBOOK.md` Phase 5 + issue-#7 evtest entry; the device-state capture (private)

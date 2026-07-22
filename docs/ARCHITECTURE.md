# Architecture

Generic labels throughout. No host names, addresses, account names, or topology
details from any real deployment appear in this document.

```mermaid
flowchart LR
  Keyboard[Bluetooth keyboard] --> Device[reMarkable Paper Pro Move]
  Device --> Terminal[rm-literm + PADD e-ink adaptations]
  Terminal --> SecureTransport[Secure remote transport]
  SecureTransport --> Session[Persistent terminal session]
  Session --> Agent[Coding agent runtime]
```

## The one idea that explains the design

**The device is a viewport; the work lives on the remote host.** Nothing you type is
interpreted on the tablet. The terminal emulator encodes keystrokes to bytes, ships
them over an encrypted link, and paints back whatever bytes come home. Every shell,
every editor, every agent process runs on the remote host.

This is what makes the whole thing usable on hardware this constrained:

- Closing the terminal, the keyboard dying, the tablet sleeping, the network dropping
  — none of it kills the work. The session outlives the connection.
- Reconnecting returns to the same screen and scrollback.
- The tablet needs no toolchain, no language runtime, and no project checkout.

## The five layers

| Layer | What it is | Where it runs |
|---|---|---|
| **Input** | Bluetooth LE keyboard → HOGP → evdev → the vendor's Qt keyboard handler → terminal key encoder → PTY bytes | Device |
| **Terminal** | An injected QtQuick terminal emulator hosted inside the vendor's UI process, plus a launcher app entry | Device |
| **Transport** | A userspace-mode mesh VPN daemon, with a lightweight SSH client tunnelled through it | Device → network |
| **Session** | A long-lived session on the remote host that survives disconnects | Remote host |
| **Agent** | The coding-agent runtime, with its own configuration profile for e-ink | Remote host |

## Layer notes that cost real time to learn

### Input

The vendor replaced Qt's stock evdev keyboard handler with their own implementation
carrying **hardcoded per-locale keymap tables compiled into a shared object**. There is
no `.qmap` file and no `keymap=` environment parameter, so the usual Linux remapping
routes — udev hwdb, `kmap2qmap`, Qt keymap files — cannot fix a dead key on this
device. Details and the specific dead keys in
[`INPUT-INTERNALS.md`](INPUT-INTERNALS.md).

### Terminal

The terminal is not a standalone application. It is a shared object injected into the
vendor's UI process, registering QML types that the launcher's frontend loads. Two
consequences: a crash in the terminal is a crash of the whole UI (so every change is
gated behind a crash-safe foreground launch first), and the terminal cannot be
restarted independently — restarting it means restarting the UI process.

Its colour palette is hardcoded in C++. There is no palette setting, no contrast
setting, and no refresh or waveform knob. Changing any of that requires rebuilding the
extension — which is exactly what `patches/` does for contrast.

### Transport

The device kernel has **no TUN driver**. The mesh VPN therefore runs in
userspace-networking mode, which carries TCP but *cannot* carry UDP-based transports —
so a roaming-friendly UDP terminal protocol is off the table on this path, and plain
SSH tunnelled through the userspace netstack is the working route.

The device's SSH client is a lightweight embedded implementation that ignores
`~/.ssh/config` and cannot parse standard OpenSSH private keys; it needs a key
generated in its own native format.

### Session

Historically this was a terminal multiplexer. Once the agent runtime grew its own
background-session supervisor, the multiplexer's only remaining job on this link
disappeared, and removing it eliminated a class of e-ink problems at once: no status
line redrawing, no render-time window styling silently tinting every character, no
second `TERM` boundary. The reasoning and the verification are in
[`research/2026-07-07-multiplexer-native-stack.md`](research/2026-07-07-multiplexer-native-stack.md).

### Persistence and boot

`/` and `/usr` are read-only; `/etc` is a tmpfs-backed overlay wiped on every reboot;
only `/home` persists normally, and it is encrypted. So:

- Anything that must survive a reboot lives in `/home`.
- Nothing modifies the UI process's service unit — doing that on an encrypted device
  is a documented way to produce a boot loop.
- Boot-time setup is re-applied by a **user-triggered hook** (a triple-press of the
  power button, which also re-injects the extension runtime). Failure is therefore
  never silent and never automatic: if the user does not trigger it, the device is
  simply stock.

## Failure modes and what they look like

| Symptom | Cause | Response |
|---|---|---|
| Launcher missing from the sidebar after a reboot | Extension runtime is not injected — this is the *normal* post-reboot state | Triple-press power |
| Launcher missing after triple-press | Two shared objects claiming the same extension name in the extensions directory (e.g. a backup file left there) | Move backups out of the extensions directory; re-run the gated start |
| Everything types in capitals and Caps will not clear it | Caps was remapped to Escape, so there is no key that toggles the lock off; the keyboard re-enumerated onto a different keymap table after sleep | Restart the UI process; permanent fix is patching all keymap tables |
| Session unreachable | Device is asleep, or off the network — it is reachable only while awake | Wake it; the wake-lock holds while the keyboard is connected |
| Text renders grey instead of black | Bold→bright colour promotion in the terminal's palette | The patch in `patches/` |

## What is deliberately *not* here

No private host names, no addresses, no account names, no VPN topology, no SSID, and
no device identifiers. Host-specific values in the scripts are required environment
variables (`REMOTE_HOST`, `REMOTE_USER`, `USB_HOST`), not defaults.

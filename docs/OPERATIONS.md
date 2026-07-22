# Operations manual

How to use and extend the device once it is built. Facts here are confirmed on
hardware unless tagged **[assumed]**. The dated evidence is in
[`LAB-NOTEBOOK.md`](LAB-NOTEBOOK.md).

## 1. Why your work is never lost

The shell and the agent run **on the remote host**, not on the tablet. The terminal is
a viewport. Closing it, losing the keyboard, sleeping the device, or dropping the
network does not stop anything — reconnecting reattaches to the same screen and
scrollback.

To get a genuinely clean slate, end the session on the remote host explicitly; simply
closing the terminal will not do it.

## 2. Connecting

From a local shell on the device, any of these dial out:

- the `sf` shell function in the device's `/home/root/.profile`
  (see `configs/device-profile.sh`);
- the in-app menu button (see `configs/literm-menu.xml`);
- running `/home/root/.config/literm/connect.sh` directly.

The connect script brings up the VPN daemon if it is down, dials the remote host over
the tailnet using the device's native-format SSH key, and lands in the agent's session
view. On failure it drops you back to a local device shell rather than hanging.

**Auto-launch on app open does not work.** The terminal reads its `execCmd` setting
once, when the host UI process starts — not per window. Use the shell function or the
menu button instead.

## 3. Keyboard

- **Pairing is permanent.** The bond lives on the encrypted `/home` mount, not in the
  volatile `/etc` overlay, so it survives reboots. You do not re-pair.
- **After a reboot, Bluetooth is dead until the driver is loaded.** The driver is
  blacklisted by default and never auto-loads. The boot hook
  (`scripts/install-autostart.sh`) handles this; the manual equivalent is
  `modprobe btnxpuart && hciconfig hci0 up`.
- **Dead keys.** On a stock device, backtick, tilde, and caret produce nothing from a
  physical keyboard, and there is no Escape key on some keyboard SKUs. This is not a
  keycode problem — the kernel emits the correct codes. It is a vendor keymap table
  compiled into the Qt platform plugin. `scripts/patch-libepaper-caps-to-esc.py`
  fixes backtick, caret, and remaps Caps Lock to Escape across **all** keymap tables.
  **Tilde is still unfixed** — it needs a shift-level row inserted, not a byte
  rewritten in place.
- **Stuck Caps Lock.** If Caps is remapped to Escape, a latched caps-lock has no key
  that turns it off. Patching every keymap table (not just the first) removes the
  producer entirely. If it ever recurs, restarting the UI process clears the latched
  Qt state.

## 4. Display and the on-screen keyboard

All of these are terminal settings in `/home/root/.config/literm/settings.ini`
(template: `configs/literm-settings.ini`). Several are read **once at startup** —
changing those requires fully closing and relaunching the terminal.

| Setting | Values | Notes |
|---|---|---|
| `orientationLockMode` | `landscape`, `portrait`, `auto` | There is **no real auto-rotate** — the terminal reads no accelerometer; `auto` falls back to portrait. Treat it as a manual choice. |
| `vkbShowMethod` | `move`, `off` | No swipe or gesture dismisses the on-screen keyboard. Keep it available — it is the workaround for any remaining dead key. |
| `fontSize` | integer | The only legibility knob. The font itself is fixed. |
| `backgroundWhite` | `true` / `false` | The only colour lever the terminal exposes; the rest of the palette is hardcoded. |

**E-ink refresh:** the terminal exposes **no** waveform, grayscale, or refresh-rate
setting. Confirmed by reading its source. The only available tuning is *removing
sources of redraw*. Anything more requires rebuilding the extension.

## 5. Sleep and wake

- A udev rule (`configs/95-ktg2-wakelock.rules`) takes a kernel wake-lock whenever the
  keyboard connects and releases it on disconnect, so the device will not auto-suspend
  mid-session. Proven in both directions.
- **Leaving a wake-lock held costs real battery.** Release it when you are done. The
  helper is `scripts/padd-stay-awake.sh`.
- **After suspend → wake:** the bond is intact, the keyboard wakes on a keypress, and
  because the session lives on the remote host, everything is exactly as you left it.
- **After a full reboot:** triple-press power. That re-injects the extension runtime
  *and* runs the boot hook (keyboard driver, hostname, wake-lock rule, VPN daemon).

## 6. Contrast on the panel

Mid-grey text is nearly unreadable on this panel in conditions where black is crisp.
Two independent causes, both diagnosed on hardware:

1. **Render-time styling in a terminal multiplexer.** A global foreground style is
   applied at client render time and never appears as an escape sequence in the pane
   buffer — which is why capturing the pane looked clean while every character still
   drew tinted. Dropping the multiplexer from this path removed the whole class.
2. **A palette bug in the terminal.** Bold 16-colour foregrounds are promoted by +8,
   so bold black becomes 50% grey. Fixed properly by the patch in `patches/`;
   the config-level workaround was to force truecolour black, which only helped the
   one session that did it.

Agent CLIs that emit their own colours may ignore `NO_COLOR`. A dedicated
configuration profile with an all-black theme is the reliable route
(`scripts/setup-eink-claude-config.sh`).

## 7. Extending — where to change what

| To change… | Edit | Takes effect |
|---|---|---|
| Font size, orientation, on-screen keyboard, background | `configs/literm-settings.ini` | Restart the terminal (menu items are live) |
| `TERM`, scrollback, shell command | `configs/literm-settings.ini` | Restart the terminal (read once) |
| The connect chain | `configs/remote-connect.sh` | Next launch |
| Boot-time setup | `configs/device-setup.sh` | Next triple-press |
| Keyboard wake-lock | `configs/95-ktg2-wakelock.rules` | udev reload or reboot |
| Terminal colours or refresh behavior | `patches/` + rebuild | New build deployed |

**Hard limits — know these before promising anything:**

- No accelerometer-driven rotation.
- No e-ink refresh tuning without rebuilding the terminal extension.
- No terminal palette control without rebuilding the terminal extension.
- No UDP-based roaming terminal protocol over the userspace VPN path.
- The terminal cannot be minimized when launched from the app launcher.

## 8. Deploying changes safely

Two rules learned the hard way:

1. **Never keep backup shared objects inside the extensions directory.** The extension
   runtime loads *every* `.so` there, so a backup registers as a second extension with
   the same name and the runtime aborts injection entirely — the launcher then
   vanishes from the sidebar. Keep backups elsewhere.
2. **Never trigger a UI restart from the device's own terminal.** The terminal is
   hosted *inside* the UI process, so restarting it kills the shell issuing the
   command, mid-command. Drive restarts over SSH from another machine.

`scripts/gate-and-start.sh` implements the safe sequence: run the crash-safe
foreground launch, check its log for fatal markers, and only then commit to a
service-managed start.

## 9. Recovery

**"The launcher vanished after a reboot."** That is the normal post-reboot state — the
extension runtime is not auto-started, deliberately, because auto-starting it on an
encrypted device is a documented boot-loop risk. Triple-press power.

**"It vanished after a firmware update."** Stop. This build is verified on one
firmware version, and a later series is known to break injection on this device. That
is a downgrade-or-restore conversation, not a re-injection.

**Device access** is over USB at `root@10.11.99.1` (the standard reMarkable USB
gadget address; the password is shown on-device under Settings → Help → Copyrights and
licences), or over the tailnet once the VPN daemon is up. Keep the USB route working —
it is independent of every modification here and it is what saves you.

See [`RECOVERY.md`](RECOVERY.md) for backup and restore.

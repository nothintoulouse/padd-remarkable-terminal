# Backup and recovery

Read this **before** any irreversible step. This describes the approach and the
device facts that govern it. It deliberately does not describe where any particular
person keeps their backups.

## Take these two backups before the first modification

| Backup | What it covers | Roughly |
|---|---|---|
| A tarball of `/home/root` | Notebook data, all configuration, SSH material. The pristine baseline. | A few MB on a clean device |
| A raw image of the **active rootfs partition** | Full OS restore | ~140 MB compressed |

Both are captured **read-only** — nothing is written to the device to make them.
Record checksums and verify them before ever trusting a backup. Keep a copy on a
second machine: a single-machine backup is not a backup.

Do not commit backups to a repository. A `/home/root` tarball contains SSH host
**private keys**, `authorized_keys`, and the Wi-Fi supplicant configuration
(including the pre-shared key). Treat the file as credential material.

## Device facts that govern restore

- **A/B rootfs.** One partition is the active root; the other is a standby slot. The
  kernel command line pins the active one by partition label.
- `/` is **ext4 and read-only** while running. `/home` is **LUKS-encrypted**.
- `/etc` and most of `/var` are **tmpfs overlays** — changes there evaporate on
  reboot unless deliberately written through a persistent path.

## Restoring `/home/root` — low risk

`/home` is writable at runtime. Inspect the archive first, then extract it back over
the device's `/home`, and restart the UI process (or reboot). To recover a single
file, extract locally and copy just that file.

**This covers most real-world "I broke a mod" situations**, because everything this
project installs lives in `/home`, and the updater and overlay changes are
non-persistent by nature.

## Restoring the full rootfs image — the dangerous one

> ⚠️ **You cannot write over the running root partition while booted from it.** It is
> the mounted, read-only root.

Two routes, neither of which should be attempted casually:

1. **Write to the standby slot, then switch to it.** Flash the image to the
   *inactive* slot and change the active slot, rather than overwriting the running
   one. **[assumed]** — the manual slot-switch mechanism has not been established on
   this device. Verify it before relying on this route.
2. **Vendor recovery mode.** Enter recovery and write the image where root is not
   mounted. **[assumed]** — the exact key combination for this device model has not
   been verified.

Both open items are recorded here rather than guessed at, because a wrong guess is
how a device becomes a brick.

## Stock-firmware fallback

The device can be re-flashed to stock through vendor recovery, and the inactive slot
is an additional fallback.

**Keep the device offline during any recovery.** Do not let a recovery flow pull a
newer over-the-air update — that lands you on a firmware series known to break
extension injection on this device, and this project's entire approach with it.

## Keep the USB route alive

SSH over the USB gadget interface is independent of every modification in this
repository. It is what saves you when the launcher vanishes, the UI process will not
start, or the terminal is unusable. Never take an action that could disable it
without a tested way back.

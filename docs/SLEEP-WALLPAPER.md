# Random art on the sleep screen

**Status: scaffolded, NOT installed.** One assumption is unverified and it decides whether
the design works at all. Everything below is reversible and touches nothing outside `/home`.

## What the device actually does

Device-verified 2026-07-09 (not taken from blog posts):

- The stock asset is `/usr/share/remarkable/suspended.png` — **954×1696, PNG mode `L`**
  (8-bit **grayscale**), exactly the portrait panel. So the sleep screen is grayscale; a
  colour PNG is the wrong input. `scripts/gen-sleep-wallpapers.py` renders grayscale.
- **No `/dev/fb0`.** The Paper Pro uses a custom EPDC. `rm2fb` and `FBInk` target the rM2
  and do not apply. **Do not try to blit the panel yourself** — let xochitl draw it.
- **No 3.25 `carousel/` overlay** on this firmware (3.24.2.0). Good: nothing composites on
  top of our image. If the device is ever updated to 3.25+, that overlay would fight us.
- `/lib/systemd/system-sleep` **exists**, but it is on the read-only rootfs (lost on
  firmware update) and `/etc` is a tmpfs overlay wiped every boot. **Neither can hold a
  persistent hook.** `/home` persists — so everything lives there, started by
  `/home/root/padd/setup.sh`, which the tripletap already runs on every boot.

## The mechanism

xochitl reads `SleepScreenPath=` from `~/.config/remarkable/xochitl.conf` and draws that PNG
to the panel **itself**, just before it triggers the kernel suspend. E Ink is bistable, so
the image then sits there drawing no power.

Point that key at one fixed file and rotate the **file** behind it:

```
[General]
SleepScreenPath=/home/root/playground/assets/sleep/current.png
```

### Why a poll loop, not a suspend hook

Because xochitl draws the image **before** it suspends, any pre-suspend hook
(`system-sleep`, logind `PrepareForSleep=true`) runs **too late** — the picture is already
on the glass. So `configs/rotate-sleep.sh` keeps the *next* image staged at all times while
the device is awake (every ~25 s, atomic `rename(2)`). Userspace is frozen during suspend,
so whatever was last staged is what gets drawn. Simple, dependency-free, no D-Bus.

## The one thing that is NOT proven

> Does xochitl re-read the image at `SleepScreenPath` on **every** suspend, or decode and
> cache it once when the config loads?

Every source confirming `SleepScreenPath` is for the 11.8" Paper Pro. The per-suspend
re-read is only demonstrated on the **rM1's legacy `/usr` path**. Nobody has shown it for
the Move. If xochitl caches, the wallpaper never changes and the daemon is pointless.

```sh
sh scripts/test-sleepscreen-reread.sh A     # stage A, sleep the device, note the image
sh scripts/test-sleepscreen-reread.sh B     # stage B, sleep AGAIN (no restart), compare
```

- **2nd sleep shows B** → re-reads per suspend. Ship it.
- **2nd sleep shows A** → cached. Fallbacks, in order: (a) point `SleepScreenPath` at a
  **symlink** and swap the target (may defeat a path cache); (b) rotate on the logind
  `PrepareForSleep` *resume* edge with one `xochitl` restart per wake — heavier but exact.

## Install

```sh
python3 scripts/gen-sleep-wallpapers.py --limit 60     # grayscale, best-scoring works
sh scripts/install-sleep-wallpaper.sh --dry-run        # show what would change
sh scripts/install-sleep-wallpaper.sh                  # do it
sh scripts/test-sleepscreen-reread.sh A                # then the crux test
```

Two gotchas the installer handles for you:

- **xochitl rewrites `xochitl.conf` on exit**, so an edit made while it runs can be
  clobbered. The installer stops xochitl, backs the file up to `xochitl.conf.bak-sleepwp`,
  edits, then starts it.
- **Restarting xochitl drops XOVI/AppLoad.** It comes back via `/home/root/xovi/start`,
  never a bare `systemctl restart`.

## Persistence

Add to `/home/root/padd/setup.sh` (canonical: `configs/device-setup.sh`) so it survives
reboot and the `/etc` wipe:

```sh
[ -x /home/root/padd/rotate-sleep.sh ] && ! pgrep -f rotate-sleep.sh >/dev/null 2>&1 \
  && ( setsid /home/root/padd/rotate-sleep.sh >/dev/null 2>&1 & )
```

## Undo

```sh
sh scripts/install-sleep-wallpaper.sh --uninstall
```

Restores the backed-up `xochitl.conf`, kills the daemon, removes the wallpapers. The stock
`/usr/share/remarkable/suspended.png` is **never modified** — `/usr` is never remounted rw,
so a firmware update cannot lose anything here.

## Risk

Nothing touches `/usr`, boot, partitions, or the updater. The firmware-landmine rules are
not engaged. Worst case is a sleep screen that doesn't change, fixed by `--uninstall`.

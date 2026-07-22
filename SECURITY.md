# Security policy

## Scope

This repository contains scripts and documentation for modifying a reMarkable Paper
Pro Move. It ships **no compiled binaries** and no services that run on your network.
The realistic risk surface is:

- scripts that run as root on your device and on your own machines;
- scripts that download release assets over the network at run time;
- a binary patcher that modifies a vendor file on your device.

## Reporting a vulnerability

Open a GitHub issue for anything non-sensitive. For something you would rather not
post publicly, use GitHub's private vulnerability reporting on this repository.

Please include what you ran, on which firmware version, and what happened. Do not
include device serial numbers, network addresses, keys, or screenshots containing
your own scrollback.

## Things you should know before running anything here

- **These scripts modify a device in ways the vendor does not support.** They void
  warranty and can leave a device boot-looping. See the warning in `README.md`.
- **Take the backups described in `docs/RECOVERY.md` first.** A `/home/root` tarball
  contains SSH host private keys and your Wi-Fi pre-shared key — treat that file as
  credential material and never commit it anywhere.
- **Host-specific values are required environment variables**, not defaults.
  `REMOTE_HOST`, `REMOTE_USER`, and `USB_HOST` must be set by you. If you fork this,
  do not hardcode your own values back in.
- **`configs/known-hotspots.conf.example` is a template.** The filled-in version holds
  a Wi-Fi pre-shared key. Keep it out of version control — the shipped `.gitignore`
  blocks the obvious names, but that is a safety net, not a substitute for care.
- **Installers fetch upstream release assets at run time.** Verify checksums against
  the upstream project before trusting a download, especially if you are running as
  root.
- **The binary patcher rewrites a vendor library on your device.** It keeps the
  original and its changes are reversible, but a bad keymap patch can leave you unable
  to type. Keep the USB access route working.

## Supported versions

Only the current `main` branch. Everything here was verified against **one** firmware
version on **one** device model; a later firmware series is known to break the
underlying injection mechanism. There is no backport policy and no warranty.

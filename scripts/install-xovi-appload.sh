#!/bin/sh
# Phase 2 — XOVI + qt-resource-rebuilder + AppLoad on the rMPPM (fw 3.24.2.0).
#
# Reproducible record of the install that is PROVEN WORKING on-device
# (AppLoad appears in the sidebar AND survives a full reboot — the 3.27
# failure mode, beaten). Runs ON THE DEVICE as root (busybox sh + /usr/bin/bash
# for the xovi/* scripts). Files are staged in /home (root fs has only ~94M free).
#
# ── Verified components (re-checked live 2026-06-23) ───────────────────────────
#   XOVI core ............ v0.3.3            (bundled inside the extensions tarball)
#   rm-xovi-extensions ... v19-23052026      asset: xovi-aarch64.tar.gz
#       https://github.com/asivery/rm-xovi-extensions/releases
#       sha256(xovi-aarch64.tar.gz)        = 32d64d1262ddc984e3235c7d0340a398fe6d5b3efa6a979865f5977b32630d27
#       → bundles qt-resource-rebuilder in xovi/extensions.d/ by default
#   AppLoad .............. v0.4.2  (NOT v0.5.x!)  asset: appload-aarch64.zip
#       https://github.com/asivery/rm-appload/releases/tag/v0.4.2
#       sha256(v0.4.2 appload.so)          = 3fd5659d5240e2032764330caec3fb13a3284a59a329c003b89b9aa5f7144675
#
# ── WHY AppLoad v0.4.2 and not the latest ──────────────────────────────────────
#   AppLoad's appload.qmd main-UI hook is hardcoded per-firmware with NO version
#   gating. The first AFFECT target changed across releases:
#       v0.4.1 / v0.4.2 → 4373388956279153257   (fw 3.24)  ✅ this device
#       v0.5.0 / v0.5.1 → 16055804229128197180  (fw 3.26)
#       v0.5.2 / v0.5.3 → 17477757197668945522  (fw 3.26/3.27)
#   On 3.24.2.0, a v0.5.x hook references a QML identifier that does not exist in
#   this firmware's home screen. qt-resource-rebuilder then panics
#   ("Couldn't resolve the hashed identifier ... required by AppLoad hooks in main
#   UI", common_util.rs) → xochitl SIGABRT → rm-emergency.sh REBOOTS the device.
#   Result: a reboot loop on every xovi/start. v0.4.2 is the last 3.24-compatible
#   release. Verify with: strings appload.so | grep 4373388956279153257  (present)
#                         strings appload.so | grep 17477757197668945522 (absent)
#
# ── Staging (done from the remote host through the SSH-over-USB chain) ────────────────
#   The two binaries are pushed to the device, then this runs on-device:
#     cat xovi-aarch64.tar.gz | ssh usb-host "ssh root@10.11.99.1 'cat > /home/root/xovi.tar.gz'"
#     # appload.so extracted from v0.4.2 appload-aarch64.zip, pushed to extensions.d after extract
#
# ── HARD SAFETY NOTE ───────────────────────────────────────────────────────────
#   XOVI is TETHERED by design: do NOT autostart it by editing xochitl systemd
#   units (bootloop risk — XOVI README). After a reboot the device is plain stock
#   until xovi/start runs again. Use xovi-tripletap (triple-press power) as the
#   re-trigger. Do NOT install tripletap unless AppLoad is the 3.24-compatible
#   v0.4.2 — otherwise every boot-trigger crash-reboots.
#
# ── TEST SAFELY before service-level start ─────────────────────────────────────
#   xovi/debug runs xochitl in the FOREGROUND with the service stopped, so an
#   AppLoad/qmldiff panic just exits cleanly with NO emergency reboot. Always gate
#   a new AppLoad/firmware combo through xovi/debug first; only run xovi/start
#   (service-managed, which DOES trigger rm-emergency on failure) once debug is clean.

set -u

XOVI_TARBALL=/home/root/xovi.tar.gz       # rm-xovi-extensions xovi-aarch64.tar.gz
APPLOAD_SO=/home/root/appload-0.4.2.so    # extracted appload.so from v0.4.2 zip

echo "== 1. extract XOVI + qt-resource-rebuilder to /home/root"
tar xzf "$XOVI_TARBALL" -C /home/root

echo "== 2. place AppLoad v0.4.2 into the active extensions dir"
cp "$APPLOAD_SO" /home/root/xovi/extensions.d/appload.so
chmod 755 /home/root/xovi/extensions.d/appload.so

echo "== 3. build the qmldiff hashtable against THIS firmware's live QML"
echo "       (interactive: press enter; enter device passcode on-screen if asked;"
echo "        wait for '[qmldiff]: Hashtab saved to ...'). Independent of AppLoad"
echo "        version — the table is firmware-derived. Skip if already built."
# /home/root/xovi/rebuild_hashtable

echo "== 4. SAFE TEST via debug (service stopped; a panic exits, no reboot)"
echo "       /home/root/xovi/debug   # watch for 'Loaded external AppLoad hooks in main UI'"
echo "       and that xochitl stays alive. Ctrl-C / kill it when satisfied."

echo "== 5. real, service-managed inject (ONLY after debug is clean)"
echo "       /home/root/xovi/start    # mounts the LD_PRELOAD drop-in via a tmpfs"
echo "       over /etc/systemd/system/xochitl.service.d (bypasses the /etc overlay —"
echo "       XOVI's own 3.27 workaround) and restarts xochitl with XOVI."

echo "== revert paths: xovi/stock (back to stock this boot) or just reboot."

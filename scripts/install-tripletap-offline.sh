#!/bin/sh
# Phase 2 (resilience) — xovi-tripletap, OFFLINE install on the rMPPM (fw 3.24.2.0).
#
# PROVEN WORKING on-device: after a reboot the device is plain stock; triple-press
# the power button → main.sh runs /home/root/xovi/start → XOVI+AppLoad load, with
# NO computer attached. Survives reboot (unit persisted to the real rootfs /etc).
#
# Upstream installer (rmitchellscott/xovi-tripletap install.sh) wgets the release
# from GitHub ON THE DEVICE. This does it OFFLINE: stage the v1.1.0 source through
# the SSH-over-USB chain, then run the same local steps minus the wget.
#
#   Source: https://github.com/rmitchellscott/xovi-tripletap  (tag v1.1.0)
#   archive: https://github.com/rmitchellscott/xovi-tripletap/archive/refs/tags/v1.1.0.zip
#   README badge: "rMPPMove — supported"
#
# ── Device facts that made this work ───────────────────────────────────────────
#   model: "reMarkable Chiappa"  → enable.sh's PP-family branch fires.
#   power key: 44440000.bbnsm:pwrkey → Handler event0 (EV_KEY code 116). main.sh's
#     default INPUT_DEVICE=/dev/input/event0 is correct for the Move. (rM1 uses event1.)
#   config defaults used as-is: TRIGGER_ACTION=start, REQUIRED_PRESSES=3,
#     TIME_THRESHOLD=2, ENABLE_VERSION_SWITCHING=false.
#
# ── HARD PREREQUISITE ──────────────────────────────────────────────────────────
#   Tripletap only re-triggers xovi/start; it does NOT make XOVI safe. Install it
#   ONLY once AppLoad is the 3.24-compatible v0.4.2 and xovi/start is proven not to
#   crash (see install-xovi-appload.sh). With a bad AppLoad, every triple-press
#   crash-reboots. (Note: the service does NOT auto-run xovi/start at boot — it only
#   monitors the button — so a bad AppLoad won't boot-loop on its own, but any press
#   would.)
#
# ── THE /etc UNMOUNT CAVEAT (why enable runs detached + reboots) ────────────────
#   enable.sh persists the unit by: mount -o remount,rw / ; umount -R /etc ; copy
#   the .service to the REAL rootfs /etc/systemd/system ; systemctl enable --now.
#   The umount -R /etc also drops the /etc/dropbear bind (persistent SSH host keys)
#   and any live XOVI tmpfs mount under /etc. Existing SSH sessions survive (keys are
#   already in the running dropbear's memory); only NEW connections in the window
#   before reboot would see a different host key. So: run enable.sh detached (nohup)
#   and reboot immediately. After reboot the dropbear bind is restored → same host
#   key as before → the SSH-over-USB chain reconnects normally.
#   ⚠ If `umount -R /etc` fails (EBUSY), enable.sh tolerates it (|| true) but the unit
#   then lands on the VOLATILE overlay and will NOT survive reboot. ALWAYS verify
#   after reboot: systemctl is-enabled xovi-tripletap == enabled AND the unit file
#   exists. (Confirmed persisted on 2026-06-23.)
#
# ── STAGING (from the remote host) ───────────────────────────────────────────────────
#   tar czf - -C xovi-tripletap-1.1.0 . | ssh usb-host \
#     "ssh root@10.11.99.1 'mkdir -p /home/root/xovi-tripletap && tar xzf - -C /home/root/xovi-tripletap'"
#
# ── ON-DEVICE (this script) ────────────────────────────────────────────────────
set -eu
cd /home/root/xovi-tripletap

cp evtest.arm64 evtest && chmod +x evtest   # aarch64 build for the Move
chmod +x ./*.sh
[ -f config ] || ./migrate-to-config.sh     # create config from defaults (non-interactive)
echo "v1.1.0" > version.txt
chown -R root:root /home/root/xovi-tripletap

echo "== files staged. Now enable + reboot DETACHED (see caveat above):"
echo "   nohup sh -c '/home/root/xovi-tripletap/enable.sh > enable.log 2>&1; sync; sleep 2; reboot' >/dev/null 2>&1 &"
echo "== After reboot, VERIFY persistence:"
echo "   systemctl is-active xovi-tripletap   # active"
echo "   systemctl is-enabled xovi-tripletap  # enabled"
echo "   test -f /etc/systemd/system/xovi-tripletap.service && echo persisted"
echo "== Then triple-press power → xochitl reloads (~7s) → AppLoad in sidebar."
echo "== Uninstall: /home/root/xovi-tripletap/uninstall.sh"

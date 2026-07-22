#!/bin/sh
# PADD — hold (or release) a kernel wake-lock so the device stays reachable.
#
# WHY: the Move runs kernel autosleep (`/sys/power/autosleep` == "mem"). Whenever
# NO wake-lock is held it deep-suspends on idle, and a suspended device has no
# network: the tailnet node goes `offline` and SSH times out. On resume, tailscaled
# needs ~10-15s to rebind (`LinkChange: major, rebinding` -> `post-rebind ping ... okay`),
# which is the window where `tailscale ping` pongs but SSH still fails. None of this
# is a Tailscale or WiFi fault.
#
# Stock locks that already do this incidentally: `udev.charger` (on charger) and
# `btkbd` (Keys-To-Go 2 connected, via configs/95-ktg2-wakelock.rules). This script
# is the explicit, keyboard-free, charger-free way to pin it awake for a dev session.
#
# COST: the device will not sleep -> battery drains. Release when you're done.
# The lock is kernel state: it does NOT survive a reboot.
#
# Usage: padd-stay-awake.sh [on|off|status]     (default: status)
set -eu

# SSH alias of the laptop the device is USB-attached to (override: USB_HOST=myhost ...)
USB_HOST="${USB_HOST:-usb-host}"
LOCK=padd-session
ACTION="${1:-status}"

if ssh -o ConnectTimeout=6 -o BatchMode=yes root@padd true 2>/dev/null; then ROUTE=tailnet
elif ssh -o ConnectTimeout=6 -o BatchMode=yes "$USB_HOST" "ssh -o ConnectTimeout=6 -o BatchMode=yes root@10.11.99.1 true" 2>/dev/null; then ROUTE=usb
else echo "!! device unreachable (tailnet or USB) — wake it first"; exit 2; fi
dev_sh(){ if [ "$ROUTE" = tailnet ]; then ssh root@padd 'sh -s'; else ssh "$USB_HOST" "ssh root@10.11.99.1 'sh -s'"; fi; }

case "$ACTION" in
  on)
    dev_sh <<EOF
echo $LOCK > /sys/power/wake_lock
echo "wake_lock: [\$(cat /sys/power/wake_lock)]"
EOF
    echo ">> holding '$LOCK' — device will stay awake (and reachable). Release with: $0 off"
    ;;
  off)
    dev_sh <<EOF
echo $LOCK > /sys/power/wake_unlock 2>/dev/null || true
echo "wake_lock: [\$(cat /sys/power/wake_lock)]"
EOF
    echo ">> released '$LOCK' — device will autosleep again (and drop off the tailnet when it does)."
    ;;
  status)
    dev_sh <<'EOF'
echo "autosleep : $(cat /sys/power/autosleep 2>/dev/null)"
echo "wake_lock : [$(cat /sys/power/wake_lock 2>/dev/null)]"
EOF
    ;;
  *) echo "usage: $0 [on|off|status]"; exit 1 ;;
esac

#!/bin/sh
# PADD — crash-safe XOVI gate + start. RUN OVER SSH (never from the device's own
# literm shell — xovi/debug and xovi/start restart xochitl, which hosts literm,
# so an in-literm run kills its own shell mid-command; that stranded us 2026-07-07).
#
# Usage from the remote host (device USB-linked to `usb-host`):
#     ssh usb-host "ssh root@10.11.99.1 'sh -s'" < scripts/gate-and-start.sh
#
# It launches xochitl under xovi/debug, checks the log for a fatal ([F]) — the
# classic one is "Extension literm has been processed more than once!", caused by
# a stray literm.so.bak-* left INSIDE xovi/extensions.d (XOVI loads every .so
# there). If clean, it commits to a normal xovi/start; if not, it aborts WITHOUT
# starting so you can fix and re-run.
set -u
EXTDIR=/home/root/xovi/extensions.d

echo "=== extensions.d (there must be exactly ONE literm*.so — no .bak here) ==="
ls -la "$EXTDIR"
if ls "$EXTDIR"/literm*.bak* "$EXTDIR"/*.bak* >/dev/null 2>&1; then
  echo "!! ABORT: a .bak file is inside extensions.d — move it out first:"
  echo "     mkdir -p /home/root/literm-backups && mv $EXTDIR/*.bak* /home/root/literm-backups/"
  exit 2
fi

echo "=== gate: launching xochitl via xovi/debug ==="
: > /tmp/gate.log
setsid /home/root/xovi/debug > /tmp/gate.log 2>&1 &
sleep 12

if grep -iqE '\[F\]|panic|processed more than once|segmentation|abort' /tmp/gate.log; then
  echo "!! FATAL detected — NOT starting. Log:"; grep -iE '\[F\]|panic|processed more than once|segmentation|abort' /tmp/gate.log
  pkill -f xovi/debug 2>/dev/null; kill "$(pidof xochitl)" 2>/dev/null
  echo ">> aborted safely. Fix the cause, then re-run this script."
  exit 3
fi
if ! grep -iqE 'loaded external terminal|appload' /tmp/gate.log; then
  echo "?? inconclusive — expected load markers missing. Not starting. Tail:"; tail -20 /tmp/gate.log
  pkill -f xovi/debug 2>/dev/null; kill "$(pidof xochitl)" 2>/dev/null
  exit 4
fi

echo "=== gate CLEAN — committing to normal xovi/start ==="
pkill -f xovi/debug 2>/dev/null; kill "$(pidof xochitl)" 2>/dev/null; sleep 3
setsid /home/root/xovi/start > /tmp/xovistart.log 2>&1 &
sleep 10
X=$(pidof xochitl)
echo "xochitl: ${X:-DOWN}"
echo "injected:"; grep -oE '[a-z-]+\.so' /proc/"$X"/maps 2>/dev/null | sort -u | grep -iE 'literm|appload|qt-resource' || echo "(none!)"
echo ">> done. Check the device: AppLoad in sidebar, open literm, verify contrast."

#!/bin/sh
# PADD — crash-safe XOVI gate + start for the Playground extension. RUN OVER SSH,
# reading this file on stdin (NEVER from an on-device app shell — xovi/debug and
# xovi/start restart xochitl, which would kill an in-app shell mid-command):
#
#   tailnet:  ssh root@padd 'sh -s'                              < scripts/gate-and-start-playground.sh
#   USB:      ssh usb-host "ssh root@10.11.99.1 'sh -s'"       < scripts/gate-and-start-playground.sh
#
# Playground takes the AppLoad-frontend path (NO custom .qmd), so unlike literm
# there is no "Loaded external Terminal" qmldiff marker. The safety gate is:
# xovi/debug shows NO fatal ([F]/panic/abort), xochitl stays ALIVE, and after
# xovi/start the playground.so is mapped into the running xochitl.
set -u
EXTDIR=/home/root/xovi/extensions.d

echo "=== extensions.d (there must be NO *.bak* here — XOVI loads every .so) ==="
ls -la "$EXTDIR"
if ls "$EXTDIR"/*.bak* >/dev/null 2>&1; then
  echo "!! ABORT: a .bak file is inside extensions.d — move it out first:"
  echo "     mkdir -p /home/root/playground-backups && mv $EXTDIR/*.bak* /home/root/playground-backups/"
  exit 2
fi
if [ ! -f "$EXTDIR/playground.so" ]; then
  echo "!! ABORT: $EXTDIR/playground.so not present — run scripts/deploy-playground.sh first."
  exit 2
fi

echo "=== gate: launching xochitl via xovi/debug (foreground; a panic exits clean, no reboot) ==="
: > /tmp/pg-gate.log
setsid /home/root/xovi/debug > /tmp/pg-gate.log 2>&1 &
sleep 12

if grep -iqE '\[F\]|panic|processed more than once|segmentation|abort' /tmp/pg-gate.log; then
  echo "!! FATAL detected — NOT starting. Offending lines:"
  grep -iE '\[F\]|panic|processed more than once|segmentation|abort' /tmp/pg-gate.log
  pkill -f xovi/debug 2>/dev/null; kill "$(pidof xochitl)" 2>/dev/null
  echo ">> aborted safely. To restore XOVI+AppLoad WITHOUT playground:"
  echo "     mv $EXTDIR/playground.so /home/root/xovi/inactive-extensions/ 2>/dev/null; /home/root/xovi/start &"
  exit 3
fi
if [ -z "$(pidof xochitl)" ]; then
  echo "?? xochitl not alive under debug — inconclusive. Tail:"; tail -20 /tmp/pg-gate.log
  pkill -f xovi/debug 2>/dev/null
  exit 4
fi
echo ">> gate clean (no fatal, xochitl alive). AppLoad markers seen:"
grep -iE 'appload|loaded external' /tmp/pg-gate.log | tail -5 || echo "   (none printed — check on-panel that the sidebar lists Playground)"

echo "=== committing to normal xovi/start ==="
pkill -f xovi/debug 2>/dev/null; kill "$(pidof xochitl)" 2>/dev/null; sleep 3
setsid /home/root/xovi/start > /tmp/pg-xovistart.log 2>&1 &
sleep 10
X=$(pidof xochitl)
echo "xochitl: ${X:-DOWN}"
echo "injected .so's:"; grep -oE '[a-z-]+\.so' /proc/"$X"/maps 2>/dev/null | sort -u | grep -iE 'playground|appload|qt-resource' || echo "(none!)"
if grep -q 'playground.so' /proc/"$X"/maps 2>/dev/null; then
  echo ">> OK: playground.so is mapped into xochitl."
else
  echo "?? playground.so NOT mapped — check /tmp/pg-xovistart.log"
fi
echo ">> Now look at the device: AppLoad sidebar should list 'Playground'; open it and confirm it renders."

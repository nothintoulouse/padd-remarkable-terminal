#!/bin/sh
# PADD — deploy the Playground extension + AppLoad frontend TO THE DEVICE.
# RUN THIS ON the remote host/Mac (NOT on the device). It is route-flexible: it auto-
# detects whether the device is reachable over the tailnet (root@padd) or over
# USB via the MacBook `usb-host` (root@10.11.99.1), and pushes over whichever
# works. Nothing goes live until you run scripts/gate-and-start-playground.sh.
#
# Artifacts (built by scripts/build-playground.sh):
#   dist/playground-aarch64.so       -> /home/root/xovi/extensions.d/playground.so
#   dist/playground-resources.rcc    -> exthome/appload/playground/resources.rcc
#   playground/appload/manifest.json -> exthome/appload/playground/manifest.json
#   playground/appload/icon.png      -> exthome/appload/playground/icon.png
#
# Backups: any existing playground.so is copied to /home/root/playground-backups/
# (OUTSIDE extensions.d — a .so.bak left inside makes XOVI load it twice and abort).
set -eu

# SSH alias of the laptop the device is USB-attached to (override: USB_HOST=myhost ...)
USB_HOST="${USB_HOST:-usb-host}"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SO="$REPO_ROOT/dist/playground-aarch64.so"
RCC="$REPO_ROOT/dist/playground-resources.rcc"
MANIFEST="$REPO_ROOT/playground/appload/manifest.json"
ICON="$REPO_ROOT/playground/appload/icon.png"

for f in "$SO" "$RCC" "$MANIFEST" "$ICON"; do
  [ -f "$f" ] || { echo "!! missing artifact: $f  (run scripts/build-playground.sh first)"; exit 1; }
done
EXPECT_SIZE=$(wc -c < "$SO" | tr -d ' ')

# ── route detection ───────────────────────────────────────────────────────────
if ssh -o ConnectTimeout=6 -o BatchMode=yes root@padd true 2>/dev/null; then
  ROUTE=tailnet
elif ssh -o ConnectTimeout=6 -o BatchMode=yes "$USB_HOST" \
       "ssh -o ConnectTimeout=6 -o BatchMode=yes root@10.11.99.1 true" 2>/dev/null; then
  ROUTE=usb
else
  echo "!! device unreachable over tailnet (root@padd) OR USB (usb-host -> 10.11.99.1)."
  echo "   Bring it online: USB into the MacBook, or WiFi + wake + triple-tap (setup.sh)."
  exit 2
fi
echo ">> route: $ROUTE"

dev_sh(){   # run the shell script on stdin, on the device
  if [ "$ROUTE" = tailnet ]; then ssh root@padd 'sh -s'
  else ssh "$USB_HOST" "ssh root@10.11.99.1 'sh -s'"; fi
}
dev_put(){  # $1 local file -> $2 remote path
  if [ "$ROUTE" = tailnet ]; then ssh root@padd "cat > '$2'" < "$1"
  else ssh "$USB_HOST" "ssh root@10.11.99.1 'cat > \"$2\"'" < "$1"; fi
}

echo ">> pushing artifacts to staging on device"
dev_put "$SO"       /home/root/playground.so.new
dev_put "$RCC"      /home/root/pg-resources.rcc
dev_put "$MANIFEST" /home/root/pg-manifest.json
dev_put "$ICON"     /home/root/pg-icon.png

echo ">> arranging on device (size-check, backup, swap, frontend, scenes dir)"
dev_sh <<EOF
set -eu
EXPECT=$EXPECT_SIZE
GOT=\$(wc -c < /home/root/playground.so.new | tr -d ' ')
echo ">> staged \$GOT bytes (expected \$EXPECT)"
[ "\$GOT" = "\$EXPECT" ] || { echo "!! size mismatch — aborting, not swapping"; rm -f /home/root/playground.so.new; exit 3; }

EXTDIR=/home/root/xovi/extensions.d
LIVE=\$EXTDIR/playground.so
STAMP=\$(date +%Y%m%d-%H%M%S 2>/dev/null || echo manual)
BAKDIR=/home/root/playground-backups
mkdir -p "\$BAKDIR"
if [ -f "\$LIVE" ]; then
  cp "\$LIVE" "\$BAKDIR/playground.so.bak-\$STAMP"
  echo ">> backed up existing playground.so -> \$BAKDIR/playground.so.bak-\$STAMP"
fi
mv /home/root/playground.so.new "\$LIVE"
chmod 755 "\$LIVE"

APPDIR=/home/root/xovi/exthome/appload/playground
mkdir -p "\$APPDIR"
mv /home/root/pg-resources.rcc "\$APPDIR/resources.rcc"
mv /home/root/pg-manifest.json "\$APPDIR/manifest.json"
mv /home/root/pg-icon.png      "\$APPDIR/icon.png"
echo ">> frontend bundle in place: \$APPDIR"

mkdir -p /home/root/playground/scenes
[ -f /home/root/playground/scenes/active.qml ] || cat > /home/root/playground/scenes/active.qml <<'SCENE'
import QtQuick 2.0
Rectangle { anchors.fill: parent; color: "white"
    Text { anchors.centerIn: parent; text: "active.qml (edit me)"; font.pixelSize: 32 } }
SCENE
: > /home/root/playground/metrics.log
echo ">> scenes dir + metrics.log ready"
EOF

cat <<EOF

>> STAGED (not live — playground.so loads when xochitl (re)starts).
>> Next: gate + start OVER SSH (never from an on-device app shell):
EOF
if [ "$ROUTE" = tailnet ]; then
  echo "     ssh root@padd 'sh -s' < $REPO_ROOT/scripts/gate-and-start-playground.sh"
else
  echo "     ssh "$USB_HOST" \"ssh root@10.11.99.1 'sh -s'\" < $REPO_ROOT/scripts/gate-and-start-playground.sh"
fi

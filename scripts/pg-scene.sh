#!/bin/sh
# PADD Playground — activate ONE scene by name (push it to active.qml).
# Run on the remote host/Mac. Route-flexible. Usage: pg-scene.sh <name-without-.qml>
# The app hot-reloads within ~0.5s if it's open. Also tails metrics.log briefly.
set -eu

# SSH alias of the laptop the device is USB-attached to (override: USB_HOST=myhost ...)
USB_HOST="${USB_HOST:-usb-host}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NAME="${1:?usage: pg-scene.sh <scene-name-without-.qml>}"
NAME="${NAME%.qml}"
SRC="$REPO_ROOT/playground/scenes/$NAME.qml"
[ -f "$SRC" ] || { echo "!! no such scene: $SRC"; echo "available:"; ls "$REPO_ROOT/playground/scenes/" 2>/dev/null; exit 1; }

if ssh -o ConnectTimeout=6 -o BatchMode=yes root@padd true 2>/dev/null; then ROUTE=tailnet
elif ssh -o ConnectTimeout=6 -o BatchMode=yes "$USB_HOST" "ssh -o ConnectTimeout=6 -o BatchMode=yes root@10.11.99.1 true" 2>/dev/null; then ROUTE=usb
else echo "!! device unreachable (tailnet or USB)"; exit 2; fi
dev_put(){ if [ "$ROUTE" = tailnet ]; then ssh root@padd "cat > '$2'" < "$1"; else ssh "$USB_HOST" "ssh root@10.11.99.1 'cat > \"$2\"'" < "$1"; fi; }
dev_sh(){ if [ "$ROUTE" = tailnet ]; then ssh root@padd 'sh -s'; else ssh "$USB_HOST" "ssh root@10.11.99.1 'sh -s'"; fi; }

# ensure the scene is also present under its own name (so index/back can reach it)
dev_put "$SRC" "/home/root/playground/scenes/$NAME.qml"
dev_put "$SRC" "/home/root/playground/scenes/active.qml"
echo ">> active = $NAME ($ROUTE)"
sleep 2
echo ">> metrics.log (last 3 lines):"
dev_sh <<'EOF'
tail -n 3 /home/root/playground/metrics.log 2>/dev/null || echo "(no metrics yet — is the app open?)"
EOF

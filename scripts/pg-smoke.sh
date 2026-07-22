#!/bin/sh
# PADD Playground — headless smoke test of the whole scene battery.
#
# Loads every scenes/*.qml in turn and reads the shell's metrics.log to decide
# PASS (sceneLoaded) vs FAIL (sceneError). This is the eyes-free half of the
# suite: it proves each scene COMPILES AND INSTANTIATES on-device. It cannot
# judge what the panel looks like — that stays a human call (docs/PLAYGROUND-TESTS.md).
#
# Requires: the Playground app OPEN on the device (the shell polls active.qml
# every 400ms). A scene error is non-fatal — the shell shows a red HUD and keeps
# polling — so a failing scene never wedges the run.
#
# Run on the remote host/Mac. Route-flexible (tailnet root@padd OR USB via usb-host).
# Restores index.qml as the active scene on exit, so the device lands on the hub.
#
# Exit: 0 = all scenes loaded; 1 = >=1 scene failed; 2 = unreachable; 3 = app not open.
set -eu

# SSH alias of the laptop the device is USB-attached to (override: USB_HOST=myhost ...)
USB_HOST="${USB_HOST:-usb-host}"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRCDIR="$REPO_ROOT/playground/scenes"
LOG=/home/root/playground/metrics.log
TIMEOUT="${PG_TIMEOUT:-15}"  # max seconds to wait for a scene's load/error event

[ -d "$SRCDIR" ] || { echo "!! no $SRCDIR"; exit 1; }

if ssh -o ConnectTimeout=6 -o BatchMode=yes root@padd true 2>/dev/null; then ROUTE=tailnet
elif ssh -o ConnectTimeout=6 -o BatchMode=yes "$USB_HOST" \
       "ssh -o ConnectTimeout=6 -o BatchMode=yes root@10.11.99.1 true" 2>/dev/null; then ROUTE=usb
else echo "!! device unreachable (tailnet or USB)"; exit 2; fi
echo ">> route: $ROUTE"

dev_put(){ if [ "$ROUTE" = tailnet ]; then ssh root@padd "cat > '$2'" < "$1";
           else ssh "$USB_HOST" "ssh root@10.11.99.1 'cat > \"$2\"'" < "$1"; fi; }
dev_sh(){  if [ "$ROUTE" = tailnet ]; then ssh root@padd 'sh -s';
           else ssh "$USB_HOST" "ssh root@10.11.99.1 'sh -s'"; fi; }

# ── liveness: the shell must be polling, else every scene "passes" silently ────
mark0=$(dev_sh <<EOF
wc -l < $LOG 2>/dev/null || echo 0
EOF
)
mark0=$(echo "$mark0" | tr -dc '0-9')
: "${mark0:=0}"

PASS=0; FAIL=0; FAILED=""

for f in "$SRCDIR"/*.qml; do
  [ -e "$f" ] || continue
  b=$(basename "$f" .qml)
  [ "$b" = "active" ] && continue

  before=$(dev_sh <<EOF
wc -l < $LOG 2>/dev/null || echo 0
EOF
)
  before=$(echo "$before" | tr -dc '0-9'); : "${before:=0}"

  dev_put "$f" "/home/root/playground/scenes/$b.qml"
  dev_put "$f" "/home/root/playground/scenes/active.qml"

  # Poll until the shell reports a verdict for THIS scene. A fixed sleep races:
  # a slow scene's event lands after the window and gets misattributed to the
  # next scene, which then double-counts as a pass.
  new=""
  waited=0
  while [ "$waited" -lt "$TIMEOUT" ]; do
    sleep 1; waited=$((waited+1))
    new=$(dev_sh <<EOF
sed -n "\$((${before}+1)),\\\$p" $LOG 2>/dev/null
EOF
)
    echo "$new" | grep -q '"kind":"sceneLoaded"\|"kind":"sceneError"' && break
  done

  if echo "$new" | grep -q '"kind":"sceneError"'; then
    detail=$(echo "$new" | grep '"kind":"sceneError"' | tail -n 1 \
             | sed 's/.*"detail":"//; s/"}$//' | cut -c1-160)
    printf '  FAIL  %-16s %s\n' "$b" "$detail"
    FAIL=$((FAIL+1)); FAILED="$FAILED $b"
  elif echo "$new" | grep -q '"kind":"sceneLoaded"'; then
    printf '  PASS  %-16s\n' "$b"
    PASS=$((PASS+1))
  else
    printf '  ????  %-16s no verdict in %ss — app closed, or the scene hangs the QML engine\n' "$b" "$TIMEOUT"
    FAIL=$((FAIL+1)); FAILED="$FAILED $b(no-event)"
  fi
done

# ── restore the hub ───────────────────────────────────────────────────────────
if [ -f "$SRCDIR/index.qml" ]; then
  dev_put "$SRCDIR/index.qml" "/home/root/playground/scenes/active.qml"
  echo ">> active.qml restored to index.qml"
fi

echo
echo ">> smoke: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then echo ">> failing:$FAILED"; exit 1; fi
echo ">> all scenes instantiate on-device. Visual grading is still a human call."

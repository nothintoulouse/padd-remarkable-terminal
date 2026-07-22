#!/bin/sh
# PADD Playground — push the whole scene battery to the device.
# Run on the remote host/Mac. Route-flexible (tailnet root@padd OR USB via usb-host).
# Copies every playground/scenes/*.qml to /home/root/playground/scenes/ and sets
# active.qml = index.qml so the on-device menu shows on next open (or hot-reloads
# live if the app is already open).
set -eu

# SSH alias of the laptop the device is USB-attached to (override: USB_HOST=myhost ...)
USB_HOST="${USB_HOST:-usb-host}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRCDIR="$REPO_ROOT/playground/scenes"
[ -d "$SRCDIR" ] || { echo "!! no $SRCDIR"; exit 1; }

# PG_ROUTE=usb|tailnet forces a route. Worth doing for big pushes: the tailnet hop runs
# over an iPhone hotspot that idles out mid-transfer, while USB is ~0.8ms and stable.
if [ "${PG_ROUTE:-}" = usb ]; then ROUTE=usb
elif [ "${PG_ROUTE:-}" = tailnet ]; then ROUTE=tailnet
elif ssh -o ConnectTimeout=6 -o BatchMode=yes root@padd true 2>/dev/null; then ROUTE=tailnet
elif ssh -o ConnectTimeout=6 -o BatchMode=yes "$USB_HOST" "ssh -o ConnectTimeout=6 -o BatchMode=yes root@10.11.99.1 true" 2>/dev/null; then ROUTE=usb
else echo "!! device unreachable (tailnet or USB)"; exit 2; fi
echo ">> route: $ROUTE"
dev_put(){ if [ "$ROUTE" = tailnet ]; then ssh root@padd "cat > '$2'" < "$1"; else ssh "$USB_HOST" "ssh root@10.11.99.1 'cat > \"$2\"'" < "$1"; fi; }
dev_sh(){ if [ "$ROUTE" = tailnet ]; then ssh root@padd 'sh -s'; else ssh "$USB_HOST" "ssh root@10.11.99.1 'sh -s'"; fi; }

dev_sh <<'EOF'
mkdir -p /home/root/playground/scenes /home/root/playground/assets
EOF

# Assets (pre-rendered PNGs/JPEGs, incl. assets/art/ for the gallery). Some scenes cannot
# compute their pixels on-device: QML Canvas putImageData is a silent no-op here
# (LOG.md 2026-07-09), so dither and the gallery ship images. A scene without its asset
# renders a red "MISSING" banner rather than a blank panel.
#
# The gallery is hundreds of files / GBs, so: diff by size, then stream ONLY the changed
# files through a single tar pipe. One ssh connection per file would take an hour.
ASSETS="$REPO_ROOT/playground/assets"
dev_pipe(){ if [ "$ROUTE" = tailnet ]; then ssh root@padd "$1"; \
            else ssh "$USB_HOST" "ssh root@10.11.99.1 '$1'"; fi; }

if [ -d "$ASSETS" ]; then
  remote_sizes=$(dev_sh <<'EOF'
cd /home/root/playground/assets 2>/dev/null || exit 0
find . -type f | while read -r f; do echo "${f#./} $(wc -c < "$f" | tr -d ' ')"; done
EOF
)
  list=$(mktemp); : > "$list"
  a=0; skip=0; bytes=0
  # -print0 would be safer, but every generated name is a slug: no spaces, no newlines.
  for f in $(cd "$ASSETS" && find . -type f | sed 's|^\./||' | sort); do
    lsize=$(wc -c < "$ASSETS/$f" | tr -d ' ')
    rsize=$(echo "$remote_sizes" | awk -v n="$f" '$1 == n { print $2 }')
    if [ "$lsize" = "$rsize" ]; then skip=$((skip+1)); continue; fi
    echo "$f" >> "$list"
    a=$((a+1)); bytes=$((bytes + lsize))
  done

  if [ "$a" -gt 0 ]; then
    echo ">> assets: streaming $a file(s), $((bytes / 1000000)) MB ($skip already current)"
    dev_sh <<'EOF'
mkdir -p /home/root/playground/assets/art
EOF
    tar cf - -C "$ASSETS" -T "$list" \
      | dev_pipe "tar xf - -C /home/root/playground/assets"
    echo ">> assets: done"
  else
    echo ">> assets: all $skip already current"
  fi
  rm -f "$list"
fi

n=0
for f in "$SRCDIR"/*.qml; do
  [ -e "$f" ] || continue
  b=$(basename "$f")
  dev_put "$f" "/home/root/playground/scenes/$b"
  echo "   pushed $b"
  n=$((n+1))
done
echo ">> pushed $n scene(s)"

# set active = index if it exists, else leave active alone
if [ -f "$SRCDIR/index.qml" ]; then
  dev_put "$SRCDIR/index.qml" "/home/root/playground/scenes/active.qml"
  echo ">> active.qml = index.qml"
fi
echo ">> done. Open Playground (or it hot-reloads if already open)."

#!/bin/sh
# PADD — THE CRUX TEST for the random sleep wallpaper.
#
# The whole design (stage a file, let xochitl draw it) rests on ONE unverified assumption:
#
#   Does xochitl re-read the image at SleepScreenPath on EVERY suspend,
#   or does it decode and cache it once when the config loads at startup?
#
# Every source that confirms SleepScreenPath is for the 11.8" Paper Pro. The per-suspend
# re-read is only demonstrated on the rM1 legacy /usr path. Nobody has shown it for the
# Move. So we test it rather than ship on a guess.
#
# This script only STAGES images and tells you what to look for; it changes no config and
# restarts nothing. Run scripts/install-sleep-wallpaper.sh first.
#
#   sh scripts/test-sleepscreen-reread.sh A     # stage image A, then sleep the device
#   sh scripts/test-sleepscreen-reread.sh B     # stage image B, then sleep it AGAIN
#
# Result:
#   sleep 2 shows B  -> re-reads per suspend. The rotation daemon works as designed.
#   sleep 2 shows A  -> caches at config load. Fall back to: symlink swap, or rotate on the
#                       logind PrepareForSleep resume edge with one xochitl restart.
set -eu

# SSH alias of the laptop the device is USB-attached to (override: USB_HOST=myhost ...)
USB_HOST="${USB_HOST:-usb-host}"

WHICH="${1:-}"
[ "$WHICH" = A ] || [ "$WHICH" = B ] || { echo "usage: $0 A|B"; exit 2; }

if [ "${PG_ROUTE:-}" = usb ]; then ROUTE=usb
elif ssh -o ConnectTimeout=6 -o BatchMode=yes root@padd true 2>/dev/null; then ROUTE=tailnet
elif ssh -o ConnectTimeout=6 -o BatchMode=yes "$USB_HOST" "ssh -o ConnectTimeout=6 root@10.11.99.1 true" 2>/dev/null; then ROUTE=usb
else echo "!! device unreachable"; exit 2; fi
dev_sh(){ if [ "$ROUTE" = tailnet ]; then ssh root@padd 'sh -s'; else ssh "$USB_HOST" "ssh root@10.11.99.1 'sh -s'"; fi; }

echo ">> route: $ROUTE — staging image $WHICH"

# Stop the rotation daemon first, or it will overwrite our test image mid-experiment.
dev_sh <<EOF
SLEEPDIR=/home/root/playground/assets/sleep
TARGET=\$SLEEPDIR/current.png

if [ -f /home/root/padd/rotate-sleep.pid ]; then
  kill "\$(cat /home/root/padd/rotate-sleep.pid)" 2>/dev/null && echo "   paused rotation daemon"
fi

# Deterministic A/B: first and last wallpaper by name, so both runs pick the same pair.
A=\$(ls -1 \$SLEEPDIR/*.png 2>/dev/null | grep -v current | head -n 1)
B=\$(ls -1 \$SLEEPDIR/*.png 2>/dev/null | grep -v current | tail -n 1)
[ -n "\$A" ] && [ -n "\$B" ] || { echo "!! no wallpapers in \$SLEEPDIR"; exit 1; }

SRC=\$( [ "$WHICH" = A ] && echo "\$A" || echo "\$B" )
cp "\$SRC" "\$TARGET.tmp" && mv "\$TARGET.tmp" "\$TARGET"
echo "   staged: \$(basename "\$SRC")"
echo "   SleepScreenPath in config:"
grep -i SleepScreenPath /home/root/.config/remarkable/xochitl.conf 2>/dev/null | sed 's/^/     /' || echo "     !! NOT SET — run install-sleep-wallpaper.sh"
echo "   xochitl pid: \$(pidof xochitl)"
EOF

cat <<TXT

>> Now: put the device to sleep (power button), wait a beat, and look at the panel.
   Note WHICH image you see.

   Then run:  sh $0 $( [ "$WHICH" = A ] && echo B || echo A )
   ...WITHOUT restarting xochitl, and sleep it again.

   different image the 2nd time -> per-suspend re-read. Daemon design is sound.
   same image both times        -> xochitl cached it. Tell me; there are two fallbacks.
TXT

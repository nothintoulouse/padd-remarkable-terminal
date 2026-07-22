#!/bin/sh
# PADD — install the random sleep-screen wallpaper. Run on the remote host/Mac.
#
# WHAT IT DOES (all inside /home; nothing in /usr, boot, or the updater):
#   1. pushes playground/assets/sleep/*.png  -> /home/root/playground/assets/sleep/
#   2. pushes configs/rotate-sleep.sh        -> /home/root/padd/rotate-sleep.sh
#   3. adds  SleepScreenPath=<current.png>   to ~/.config/remarkable/xochitl.conf
#   4. seeds an initial random current.png and starts the rotation daemon
#
# REVERSIBLE: `--uninstall` restores the backed-up xochitl.conf, kills the daemon and
# removes the files. The stock /usr/share/remarkable/suspended.png is never touched.
#
# TWO REAL GOTCHAS, handled:
#   * xochitl REWRITES xochitl.conf on exit, so an edit made while it runs can be clobbered.
#     We stop xochitl, edit, then start it — and back the file up first.
#   * Restarting xochitl drops XOVI/AppLoad, so we bring it back through /home/root/xovi/start
#     (the same path scripts/gate-and-start.sh uses), never a bare systemctl restart.
#
# UNVERIFIED, and the reason this is a scaffold rather than a finished feature:
#   whether xochitl re-reads the PNG at every suspend or caches it at config load.
#   Run scripts/test-sleepscreen-reread.sh after installing. See docs/SLEEP-WALLPAPER.md.
set -eu

# SSH alias of the laptop the device is USB-attached to (override: USB_HOST=myhost ...)
USB_HOST="${USB_HOST:-usb-host}"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SLEEPDIR="$REPO_ROOT/playground/assets/sleep"
DAEMON="$REPO_ROOT/configs/rotate-sleep.sh"
CONF=/home/root/.config/remarkable/xochitl.conf
TARGET=/home/root/playground/assets/sleep/current.png

UNINSTALL=0; DRYRUN=0
for a in "$@"; do
  case "$a" in
    --uninstall) UNINSTALL=1 ;;
    --dry-run)   DRYRUN=1 ;;
    *) echo "usage: $0 [--dry-run] [--uninstall]"; exit 2 ;;
  esac
done

if [ "${PG_ROUTE:-}" = usb ]; then ROUTE=usb
elif ssh -o ConnectTimeout=6 -o BatchMode=yes root@padd true 2>/dev/null; then ROUTE=tailnet
elif ssh -o ConnectTimeout=6 -o BatchMode=yes "$USB_HOST" "ssh -o ConnectTimeout=6 root@10.11.99.1 true" 2>/dev/null; then ROUTE=usb
else echo "!! device unreachable (tailnet or USB)"; exit 2; fi
echo ">> route: $ROUTE"

dev_sh(){ if [ "$ROUTE" = tailnet ]; then ssh root@padd 'sh -s'; else ssh "$USB_HOST" "ssh root@10.11.99.1 'sh -s'"; fi; }
dev_pipe(){ if [ "$ROUTE" = tailnet ]; then ssh root@padd "$1"; else ssh "$USB_HOST" "ssh root@10.11.99.1 '$1'"; fi; }

# ---------------------------------------------------------------- uninstall
if [ "$UNINSTALL" = 1 ]; then
  echo ">> uninstalling (restoring stock sleep screen)"
  dev_sh <<EOF
set -u
[ -f /home/root/padd/rotate-sleep.pid ] && kill "\$(cat /home/root/padd/rotate-sleep.pid)" 2>/dev/null && echo "   daemon stopped"
rm -f /home/root/padd/rotate-sleep.pid /home/root/padd/rotate-sleep.sh
if [ -f $CONF.bak-sleepwp ]; then
  systemctl stop xochitl 2>/dev/null; sleep 2
  cp $CONF.bak-sleepwp $CONF && echo "   restored $CONF from backup"
  ( setsid /home/root/xovi/start >/dev/null 2>&1 & ) ; sleep 6
  echo "   xochitl pid: \$(pidof xochitl)"
else
  echo "   !! no backup found; leaving $CONF alone. Remove SleepScreenPath by hand."
fi
rm -rf /home/root/playground/assets/sleep
echo "   stock /usr/share/remarkable/suspended.png was never modified."
EOF
  exit 0
fi

# ---------------------------------------------------------------- preflight
[ -d "$SLEEPDIR" ] || { echo "!! no $SLEEPDIR — run: python3 scripts/gen-sleep-wallpapers.py"; exit 1; }
n=$(find "$SLEEPDIR" -name '*.png' | wc -l | tr -d ' ')
[ "$n" -gt 0 ] || { echo "!! no wallpapers in $SLEEPDIR"; exit 1; }
[ -f "$DAEMON" ] || { echo "!! missing $DAEMON"; exit 1; }
echo ">> $n wallpapers, $(du -sh "$SLEEPDIR" | cut -f1)"

if [ "$DRYRUN" = 1 ]; then
  echo ">> DRY RUN. Would:"
  echo "   push $n PNGs -> /home/root/playground/assets/sleep/"
  echo "   push rotate-sleep.sh -> /home/root/padd/"
  echo "   back up $CONF -> $CONF.bak-sleepwp"
  echo "   stop xochitl, add 'SleepScreenPath=$TARGET' under [General], restart via xovi/start"
  echo "   seed current.png, start the rotation daemon"
  echo ">> nothing changed."
  exit 0
fi

# ---------------------------------------------------------------- push
echo ">> streaming wallpapers"
dev_sh <<'EOF'
mkdir -p /home/root/playground/assets/sleep /home/root/padd
EOF
tar cf - -C "$SLEEPDIR" . | dev_pipe "tar xf - -C /home/root/playground/assets/sleep"
if [ "$ROUTE" = tailnet ]; then ssh root@padd "cat > /home/root/padd/rotate-sleep.sh" < "$DAEMON"
else ssh "$USB_HOST" "ssh root@10.11.99.1 'cat > /home/root/padd/rotate-sleep.sh'" < "$DAEMON"; fi

# ---------------------------------------------------------------- config + start
dev_sh <<EOF
set -u
chmod +x /home/root/padd/rotate-sleep.sh

if grep -qi '^SleepScreenPath=' $CONF 2>/dev/null; then
  echo "   SleepScreenPath already set:"; grep -i '^SleepScreenPath=' $CONF | sed 's/^/     /'
else
  [ -f $CONF.bak-sleepwp ] || cp $CONF $CONF.bak-sleepwp
  echo "   backed up -> $CONF.bak-sleepwp"

  # xochitl rewrites its config on exit: edit only while it is STOPPED.
  systemctl stop xochitl 2>/dev/null; sleep 2

  # Insert under [General]; create the section if somehow absent.
  if grep -q '^\[General\]' $CONF; then
    sed -i "/^\[General\]/a SleepScreenPath=$TARGET" $CONF
  else
    printf '\n[General]\nSleepScreenPath=%s\n' "$TARGET" >> $CONF
  fi
  echo "   added SleepScreenPath"

  # Bring xochitl back WITH xovi/appload injected — never a bare systemctl restart.
  ( setsid /home/root/xovi/start >/dev/null 2>&1 & )
  sleep 8
  echo "   xochitl pid: \$(pidof xochitl)"
fi

# seed an initial image so the very first sleep is already randomised
SRC=\$(ls -1 /home/root/playground/assets/sleep/*.png | grep -v current | head -n 1)
cp "\$SRC" $TARGET.tmp && mv $TARGET.tmp $TARGET
echo "   seeded \$(basename "\$SRC")"

pgrep -f rotate-sleep.sh >/dev/null 2>&1 || ( setsid /home/root/padd/rotate-sleep.sh >/dev/null 2>&1 & )
sleep 1
pgrep -f rotate-sleep.sh >/dev/null 2>&1 && echo "   rotation daemon running" || echo "   !! daemon did not start"
EOF

cat <<'TXT'

>> installed. Sleep the device and look.

   NOT YET PROVEN: whether xochitl re-reads the PNG on every suspend, or caches it at
   config load. Until that is answered the wallpaper may never change. Test it:

       sh scripts/test-sleepscreen-reread.sh A     # sleep, note the image
       sh scripts/test-sleepscreen-reread.sh B     # sleep again, compare

   To make this survive reboot, add to /home/root/padd/setup.sh (see docs/SLEEP-WALLPAPER.md):
       [ -x /home/root/padd/rotate-sleep.sh ] && ! pgrep -f rotate-sleep.sh >/dev/null 2>&1 \
         && ( setsid /home/root/padd/rotate-sleep.sh >/dev/null 2>&1 & )

   Undo everything:  sh scripts/install-sleep-wallpaper.sh --uninstall
TXT

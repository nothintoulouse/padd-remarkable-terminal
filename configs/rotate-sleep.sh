#!/bin/sh
# PADD — rotate the sleep-screen wallpaper.  DEVICE-SIDE daemon.
# Canonical copy; deployed to /home/root/padd/rotate-sleep.sh by
# scripts/install-sleep-wallpaper.sh, and started from /home/root/padd/setup.sh.
#
# HOW THIS WORKS
#   xochitl reads `SleepScreenPath=` from ~/.config/remarkable/xochitl.conf and draws that
#   PNG to the panel *itself*, just before it triggers the kernel suspend. E Ink is
#   bistable, so the image then sits there with no power.
#
# WHY A POLL LOOP AND NOT A SUSPEND HOOK
#   Because xochitl draws the image BEFORE it suspends, any pre-suspend hook
#   (/lib/systemd/system-sleep, logind PrepareForSleep=true) runs too late — the picture is
#   already on the glass. So we keep the *next* image staged at all times while awake.
#   Userspace is frozen during suspend, so whatever we last staged is what gets drawn.
#
#   /lib/systemd/system-sleep exists on this device, but it lives on the READ-ONLY rootfs
#   (lost on firmware update) and /etc is a tmpfs overlay wiped every boot. Neither is a
#   place a persistent hook can live. /home persists — so we live here, started by setup.sh
#   on every boot/tripletap.
#
# Atomic swap: write to a temp file on the same filesystem, then rename(2). xochitl must
# never observe a half-written PNG.
#
# Reversible: kill this process, remove SleepScreenPath from xochitl.conf, restart xochitl.
set -u

DIR="${PADD_SLEEP_DIR:-/home/root/playground/assets/sleep}"
TARGET="${PADD_SLEEP_TARGET:-/home/root/playground/assets/sleep/current.png}"
INTERVAL="${PADD_SLEEP_INTERVAL:-25}"
LOG="${PADD_SLEEP_LOG:-/home/root/padd/sleep-wallpaper.log}"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null; }

[ -d "$DIR" ] || { log "FATAL: no wallpaper dir $DIR"; exit 1; }

# One instance only. setup.sh runs on every tripletap, and taps happen more than once.
PIDFILE=/home/root/padd/rotate-sleep.pid
if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE" 2>/dev/null)" 2>/dev/null; then
  log "already running (pid $(cat "$PIDFILE")); exiting"
  exit 0
fi
echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT INT TERM

log "start: dir=$DIR target=$TARGET interval=${INTERVAL}s"

pick() {
  # BusyBox has no `shuf`. Count, then index with $RANDOM (BusyBox ash provides it).
  n=$(ls -1 "$DIR"/*.png 2>/dev/null | grep -v '/current\.png$' | wc -l | tr -d ' ')
  [ "${n:-0}" -gt 0 ] || return 1
  i=$(( RANDOM % n + 1 ))
  ls -1 "$DIR"/*.png 2>/dev/null | grep -v '/current\.png$' | sed -n "${i}p"
}

while :; do
  src=$(pick)
  if [ -n "${src:-}" ] && [ -f "$src" ]; then
    tmp="${TARGET}.tmp.$$"
    if cp "$src" "$tmp" 2>/dev/null && mv "$tmp" "$TARGET" 2>/dev/null; then
      log "staged $(basename "$src")"
    else
      rm -f "$tmp" 2>/dev/null
      log "WARN: could not stage $src"
    fi
  else
    log "WARN: no wallpapers in $DIR"
  fi
  sleep "$INTERVAL"
done

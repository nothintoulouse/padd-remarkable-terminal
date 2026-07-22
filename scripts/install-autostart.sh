#!/bin/sh
# PADD Phase 7 — install boot autostart via the xovi-tripletap PRE_START hook.
# RUN THIS ON THE DEVICE (ssh root@10.11.99.1). Idempotent. Self-contained.
#
# What it does (all in /home/root, ZERO edits to xochitl.service -> no bootloop):
#   1. Writes /home/root/padd/setup.sh        (boot-setup payload; mirrors configs/padd-setup.sh)
#   2. Writes /home/root/padd/95-ktg2-wakelock.rules (mirrors configs/95-ktg2-wakelock.rules)
#   3. Wires PRE_START_COMMANDS in /home/root/xovi-tripletap/config to run setup.sh
#      on every triple-tap (the action the user already does once per boot).
#   4. Restarts xovi-tripletap so the daemon reloads the config.
#   5. Runs setup.sh once now (so it takes effect without waiting for a reboot).
#
# Reverse: remove the PRE_START_COMMANDS line from the config and `rm -rf /home/root/padd`.
set -e

PADD_DIR=/home/root/padd
TT_CONFIG=/home/root/xovi-tripletap/config
mkdir -p "$PADD_DIR"

echo "== 1. write setup.sh =="
cat > "$PADD_DIR/setup.sh" <<'PADDEOF'
#!/bin/sh
# PADD Phase 7 — boot-time setup. Run by xovi-tripletap PRE_START_COMMANDS each
# triple-tap. Idempotent + non-fatal. (Canonical: configs/padd-setup.sh.)
PADD_DIR=/home/root/padd
LOG=$PADD_DIR/setup.log
RULE=95-ktg2-wakelock.rules
TS=/home/root/tailscale
SOCK=$TS/tailscaled.sock
mkdir -p "$PADD_DIR"
log() { echo "[$(date 2>/dev/null || echo boot)] $*" >> "$LOG"; }

log "=== padd setup start ==="

# 1. Bluetooth (btnxpuart is blacklisted but explicit modprobe loads it).
if ! lsmod 2>/dev/null | grep -q '^btnxpuart'; then
  modprobe btnxpuart 2>>"$LOG" && log "bt: btnxpuart loaded" || log "bt: modprobe btnxpuart FAILED"
fi
i=0
while [ $i -lt 6 ] && ! hciconfig hci0 >/dev/null 2>&1; do sleep 1; i=$((i+1)); done
if hciconfig hci0 >/dev/null 2>&1; then
  hciconfig hci0 up 2>>"$LOG" && log "bt: hci0 up" || log "bt: hci0 up FAILED"
else
  log "bt: hci0 never appeared after modprobe (waited ${i}s)"
fi

# 2. Hostname (BusyBox hostname; systemd-hostnamed is inactive here).
hostname PADD 2>>"$LOG" && log "hostname: $(hostname)" || log "hostname FAILED"

# 3. KTG2 wake-lock udev rule (re-seed wiped overlay; fire add for paired kbd).
if [ -f "$PADD_DIR/$RULE" ]; then
  if cp "$PADD_DIR/$RULE" /etc/udev/rules.d/ 2>>"$LOG"; then
    udevadm control --reload 2>>"$LOG"
    udevadm trigger --subsystem-match=input 2>>"$LOG"
    log "wakelock: rule installed + udev reloaded"
  else
    log "wakelock: cp into /etc/udev/rules.d FAILED"
  fi
else
  log "wakelock: $PADD_DIR/$RULE missing — skipped"
fi

# 4. Tailscale userspace daemon (no kernel TUN; state persists in /home).
if [ -x "$TS/tailscale" ]; then
  if "$TS/tailscale" --socket="$SOCK" status >/dev/null 2>&1; then
    log "tailscale: already up"
  else
    nohup "$TS/tailscaled" --tun=userspace-networking --state="$TS/tailscaled.state" \
      --statedir="$TS/ts-state" --socket="$SOCK" >>"$TS/tailscaled.log" 2>&1 &
    log "tailscale: userspace tailscaled started"
  fi
else
  log "tailscale: $TS/tailscale missing — skipped"
fi

log "=== padd setup done ==="
PADDEOF
chmod +x "$PADD_DIR/setup.sh"

echo "== 2. write wake-lock rule =="
cat > "$PADD_DIR/95-ktg2-wakelock.rules" <<'RULEEOF'
# Keys-To-Go 2 BT keyboard: hold a wake-lock while connected so the device does
# not slumber and drop the BT link mid-terminal-session. Modeled on the stock
# 43-charger.rules wake_lock idiom. ATTRS{name} matches event4 only (the kbd
# interface, not the event5/6 media nodes); on remove ATTRS is gone, so match
# the ENV keys udev persists in its device db.
ACTION=="add", SUBSYSTEM=="input", ENV{ID_INPUT_KEYBOARD}=="1", ENV{ID_BUS}=="bluetooth", ATTRS{name}=="Keys-To-Go 2 Keyboard", RUN+="/bin/sh -c 'echo btkbd >> /sys/power/wake_lock'"
ACTION=="remove", SUBSYSTEM=="input", ENV{ID_INPUT_KEYBOARD}=="1", ENV{ID_BUS}=="bluetooth", RUN+="/bin/sh -c 'echo btkbd >> /sys/power/wake_unlock'"
RULEEOF

echo "== 3. wire PRE_START_COMMANDS in tripletap config =="
if [ ! -f "$TT_CONFIG" ]; then
  echo "!! $TT_CONFIG not found — is xovi-tripletap installed? Aborting." >&2; exit 1
fi
cp "$TT_CONFIG" "$TT_CONFIG.padd-bak.$$"   # backup before edit
if grep -q '/home/root/padd/setup.sh' "$TT_CONFIG"; then
  echo "   already wired — skipping"
elif grep -q '^PRE_START_COMMANDS=()' "$TT_CONFIG"; then
  sed -i 's#^PRE_START_COMMANDS=()#PRE_START_COMMANDS=( "/home/root/padd/setup.sh" )#' "$TT_CONFIG"
  echo "   set PRE_START_COMMANDS -> setup.sh"
else
  echo "!! PRE_START_COMMANDS is not the empty default; not auto-editing." >&2
  echo "   Add manually:  PRE_START_COMMANDS=( \"/home/root/padd/setup.sh\" )" >&2
fi

echo "== 4. restart xovi-tripletap (reload config; does NOT touch xochitl) =="
systemctl restart xovi-tripletap 2>/dev/null && echo "   restarted" || echo "   (restart skipped/failed — config still read on next trigger)"

echo "== 5. run setup.sh once now =="
"$PADD_DIR/setup.sh" || true
echo "--- setup.log ---"; cat "$PADD_DIR/setup.log" 2>/dev/null | tail -n 12

cat <<'NEXT'

DONE (deployed). PROOF TEST (do this to confirm boot-persistence):
  1. Reboot the device.
  2. Triple-press the power button (restores XOVI/AppLoad as usual).
  3. Confirm WITHOUT any other action:
       - keyboard types in literm        (BT came up)
       - `hostname`                       -> PADD
       - tailscale status                 -> node up
       - launch the terminal / `sf`       -> attaches `move` on the remote host
       - cat /home/root/padd/setup.log    -> all steps OK
NEXT

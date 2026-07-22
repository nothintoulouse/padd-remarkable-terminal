#!/bin/sh
# PADD Phase 7 — boot-time setup. Run by xovi-tripletap's PRE_START_COMMANDS on
# every triple-tap (i.e. once per boot, when the user re-injects XOVI/AppLoad).
#
# WHY here: `/etc` is a tmpfs overlay wiped each boot; only `/home` persists, and
# auto-starting anything via xochitl.service risks a bootloop. The tripletap
# PRE_START hook runs as root, on the tap the user already does each boot, with
# failures logged-but-non-blocking — so this script is the safe "triple-tap =
# everything" point. It touches NOTHING in xochitl.service. Fully reversible.
#
# Idempotent + non-fatal by design (each step guarded; a failure just logs).
# Device-verified facts baked in (2026-06-23, reMarkable Chiappa / 3.24.2.0):
#   - btnxpuart is blacklisted (/etc/modprobe.d/btnxpuart.conf) but an explicit
#     `modprobe btnxpuart` by name still loads it (blacklist only blocks autoload).
#   - hostnamectl exists but systemd-hostnamed is INACTIVE -> use BusyBox hostname.
#   - tailscaled has NO system unit; it's our userspace daemon in /home/root/tailscale.
#
# Canonical copy; deployed to /home/root/padd/setup.sh by
# scripts/install-phase7-autostart.sh.

PADD_DIR=/home/root/padd
LOG=$PADD_DIR/setup.log
RULE=95-ktg2-wakelock.rules
TS=/home/root/tailscale
SOCK=$TS/tailscaled.sock

mkdir -p "$PADD_DIR"
log() { echo "[$(date 2>/dev/null || echo boot)] $*" >> "$LOG"; }

log "=== padd setup start ==="

# 1. Bluetooth — load the NXP UART driver (blacklisted: explicit modprobe still
#    works), then bring the controller up. Wait for hci0 to appear after load.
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

# 2. Hostname — BusyBox hostname sets the live kernel hostname (hostnamed is off).
#    Re-run each boot keeps it PADD without a persistent /etc write. (Router/DHCP
#    name may lag until the next lease renewal; live hostname is PADD immediately.)
hostname PADD 2>>"$LOG" && log "hostname: $(hostname)" || log "hostname FAILED"

# 3. KTG2 wake-lock udev rule — re-seed the wiped overlay, reload, and fire `add`
#    retroactively for an already-paired keyboard.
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

# 4. Tailscale — userspace daemon (no kernel TUN on this device); state persists
#    in /home so no re-auth. Idempotent: only start if not already up. (launch.sh
#    also does this on connect; starting it here means the tailnet is up right
#    after the triple-tap.)
if [ -x "$TS/tailscale" ]; then
  if "$TS/tailscale" --socket="$SOCK" status >/dev/null 2>&1; then
    log "tailscale: already up"
  else
    nohup "$TS/tailscaled" --tun=userspace-networking --state="$TS/tailscaled.state" \
      --statedir="$TS/ts-state" --socket="$SOCK" >>"$TS/tailscaled.log" 2>&1 &
    log "tailscale: userspace tailscaled started"
  fi
  # Keep Tailscale SSH enabled so the remote host can `ssh root@padd` over the tailnet
  # WITHOUT USB. RunSSH persists in tailscaled.state, but assert it each boot so a
  # state reset can't silently disable it. NOTE: this only works when (a) the device
  # is on WiFi with a real internet route — USB-only = no tailnet path — and (b) an
  # `ssh` ACL rule permits the login (admin console; see docs/OPERATIONS.md §SSH).
  "$TS/tailscale" --socket="$SOCK" set --ssh=true 2>>"$LOG" \
    && log "tailscale: ssh enabled" || log "tailscale: set --ssh FAILED"
else
  log "tailscale: $TS/tailscale missing — skipped"
fi

# 5. WiFi — re-seed known HIDDEN hotspots (Phase 8g). A non-beaconing SSID (e.g. an
#    iPhone Personal Hotspot, which stops broadcasting when idle) NEVER appears in
#    the scan list, so it must be saved with `scan_ssid=1` to be found by directed
#    probe — and the stock UI's "add hidden network" path is flaky, so the entry can
#    get lost, forcing a manual re-type each time. This guards that entry: it keeps a
#    pristine copy of the hidden-hotspot block(s) in a /home master and re-appends any
#    that have gone missing from wpa_supplicant's live conf, so the device
#    auto-connects without ever re-typing the SSID. The MASTER holds the PSK and is
#    DEVICE-ONLY (never committed; repo ships known-hotspots.conf.example). Idempotent:
#    if the block is already present (normal case) nothing is written and wpa is not
#    poked, so an active connection is never disturbed.
WIFI_MASTER=$PADD_DIR/known-hotspots.conf
WIFI_LIVE=/home/root/.config/remarkable/wifi_networks.conf
if [ -f "$WIFI_MASTER" ] && [ -f "$WIFI_LIVE" ]; then
  # Print any master block whose ssid="..." is absent from the live conf (BusyBox awk).
  missing=$(awk '
    FNR==NR { if (match($0,/ssid="[^"]*"/)) live[substr($0,RSTART+6,RLENGTH-7)]=1; next }
    { blk=blk $0 "\n"; if (match($0,/ssid="[^"]*"/)) cur=substr($0,RSTART+6,RLENGTH-7) }
    /^}/ { block[cur]=blk; blk="" }
    END { for (s in block) if (!(s in live)) printf "%s", block[s] }
  ' "$WIFI_LIVE" "$WIFI_MASTER")
  if [ -n "$missing" ]; then
    printf '\n%s' "$missing" >> "$WIFI_LIVE"
    wpa_cli -i wlan0 reconfigure >>"$LOG" 2>&1
    log "wifi: re-seeded missing hidden hotspot(s) + wpa reconfigure"
  else
    log "wifi: known hidden hotspot(s) already present"
  fi
else
  log "wifi: master or live conf missing — skipped ($WIFI_MASTER)"
fi

log "=== padd setup done ==="

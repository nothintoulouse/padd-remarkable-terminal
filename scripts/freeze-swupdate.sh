#!/bin/sh
# Phase 1 — Firmware freeze: neuter the OTA flasher on the rMPPM (fw 3.24.2.0).
#
# Runs ON THE DEVICE as root (busybox sh). It replaces /usr/bin/swupdate — the
# actual SWUpdate flasher — with a no-op stub, so NO firmware update can ever be
# applied regardless of which WiFi network the device joins. The original binary
# is preserved as /usr/bin/swupdate.real so this is fully reversible.
#
# Why the binary and not systemd masking: /etc is a tmpfs overlay that wipes on
# reboot (the 3.27 landmine), so `systemctl mask` would not persist. /usr is the
# real read-only rootfs and DOES persist across reboot — proven on 2026-06-23.
#
# Why not a router/DNS block: the maintainer wants to join ANY network. The suricatta
# server URL is also runtime-injected into /tmp/swupdate.cfg
# (device.cloud.remarkable.com/api/v0/hawkbit), not a static file. Killing the
# flasher is the only network-independent, persistent lever.
#
# The stub must send systemd-notify --ready: swupdate.service is Type=notify with
# no Restart=, so a bare `exit 0` would be killed on start-timeout and marked
# failed. Sending READY then idling keeps the unit active (running) and healthy.
#
# Usage (on device):     sh freeze-swupdate.sh [freeze|undo|verify]   (default: freeze)
# From the remote host:        cat scripts/freeze-swupdate.sh | ssh usb-host "ssh root@10.11.99.1 'sh -s' -- freeze"
# Direct (from the Air): ssh root@10.11.99.1 'sh -s' -- freeze  < scripts/freeze-swupdate.sh
#
# Undo: `sh freeze-swupdate.sh undo` then reboot. Backup of original is also held
# off-device (root_a image + this stub recorded in LOG.md).

set -u

BIN=/usr/bin/swupdate
REAL=/usr/bin/swupdate.real
ACTION="${1:-freeze}"

remount_rw() { mount -o remount,rw / || { echo "!! remount rw failed"; exit 1; }; }
remount_ro() { sync; mount -o remount,ro / || echo "!! remount ro failed (reboot will restore ro)"; }

case "$ACTION" in
  freeze)
    if [ -f "$REAL" ]; then
      echo "== already frozen: $REAL exists. Run 'verify'."
      exit 0
    fi
    echo "== freezing: $BIN -> $REAL, installing no-op stub"
    remount_rw
    # mv (not overwrite) so the currently-running daemon keeps its open inode
    # (no ETXTBSY); the new stub takes effect on next service restart / reboot.
    mv "$BIN" "$REAL"
    cat > "$BIN" <<'STUB'
#!/bin/sh
# PADD firmware freeze (3.24.2.0): OTA flasher neutered. Original: swupdate.real
case "$1" in -g) exit 0 ;; esac
systemd-notify --ready 2>/dev/null
while :; do sleep 86400; done
STUB
    chmod 755 "$BIN"
    remount_ro
    echo "== done. REBOOT and run 'verify' to prove persistence."
    ;;

  undo)
    if [ ! -f "$REAL" ]; then
      echo "== nothing to undo: $REAL not present."
      exit 0
    fi
    echo "== restoring original swupdate"
    remount_rw
    mv -f "$REAL" "$BIN"
    chmod 755 "$BIN"
    remount_ro
    echo "== restored. REBOOT to resume the stock updater."
    ;;

  verify)
    echo "-- firmware:        $(grep IMG_VERSION /etc/os-release)"
    echo "-- swupdate (stub): $(ls -l "$BIN")"
    echo "-- swupdate.real:   $(ls -l "$REAL" 2>&1)"
    echo "-- service active:  $(systemctl is-active swupdate.service)"
    echo "-- service result:  $(systemctl show swupdate.service -p Result --value)"
    echo "-- fakeupdateengine:$(systemctl is-active update-engine.service)"
    echo "-- / mount:         $(mount | grep -E ' / ')"
    head -n 2 "$BIN"
    ;;

  *)
    echo "usage: $0 [freeze|undo|verify]"; exit 2 ;;
esac

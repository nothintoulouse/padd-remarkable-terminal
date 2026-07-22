#!/usr/bin/env bash
# Phase 0 — Access & safety net: read-only device state capture.
#
# Runs FROM the Mac, over SSH-over-USB. Touches NOTHING on the device:
# every command below is a read or a status query. No remount, no write,
# no service change. Produces a timestamped snapshot under docs/state/.
#
# Usage:   ./scripts/00-capture-state.sh
# Device:  ssh root@10.11.99.1  (password: Settings > Help > Copyrights and licenses)
#
# Why this exists: teardown issue #99 is an empty stub — there is no published
# partition/boot map for the Move. This captures our own, and records the
# baseline we must be able to restore to.

set -uo pipefail

DEV="root@10.11.99.1"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STAMP="$(date +%Y-%m-%d-%H%M%S)"
OUT="$REPO_ROOT/docs/state/$STAMP"
mkdir -p "$OUT"

echo "==> Capturing rMPPM state to docs/state/$STAMP/"

# Fail fast if the device isn't reachable.
if ! ssh -o ConnectTimeout=5 -o BatchMode=no "$DEV" true 2>/dev/null; then
  echo "!! Cannot reach $DEV over SSH."
  echo "   - Is the device plugged in via USB?"
  echo "   - Is USB web/SSH access enabled (Settings > ... > Storage / Developer)?"
  echo "   - Try manually: ssh $DEV"
  exit 1
fi

# Each entry: "filename|command". All read-only.
run() {
  local file="$1"; shift
  echo "    - $file"
  # shellcheck disable=SC2029
  ssh "$DEV" "$*" > "$OUT/$file" 2>&1 || echo "(command returned non-zero — see file)" >> "$OUT/$file"
}

echo "==> Identity & firmware"
run firmware.txt          "cat /etc/version 2>/dev/null; echo '---'; cat /usr/share/remarkable/update.conf 2>/dev/null"
run os-release.txt        "cat /etc/os-release 2>/dev/null"
run hostname.txt          "hostname; echo '---'; cat /proc/device-tree/model 2>/dev/null; echo"

echo "==> Filesystem & overlays (the persistence reality)"
run df.txt                "df -h"
run mount.txt             "mount"
run mount-overlay.txt     "mount | grep -i overlay"
run proc-mounts.txt       "cat /proc/mounts"

echo "==> Partition / boot map (#99 is empty — this is our copy)"
run proc-cmdline.txt      "cat /proc/cmdline"
run lsblk.txt             "lsblk 2>/dev/null || echo 'lsblk not present'"
run fdisk.txt             "fdisk -l 2>/dev/null || echo 'fdisk not present'"
run proc-mtd.txt          "cat /proc/mtd 2>/dev/null || echo 'no /proc/mtd'"
run fw-printenv.txt       "fw_printenv 2>/dev/null || echo 'fw_printenv not present (no U-Boot env tools)'"
run blkid.txt             "blkid 2>/dev/null || echo 'blkid not present'"

echo "==> Kernel modules (BT driver presence, etc.)"
run lsmod.txt             "lsmod"
run uname.txt             "uname -a"

echo "==> systemd units (updater, xochitl, anything update/swupdate-named)"
run units-all.txt         "systemctl list-units --all --no-pager"
run units-update.txt      "systemctl list-units --all --no-pager | grep -i -E 'update|swupdate|fakeupdate' || echo 'no update-named units matched'"
run update-engine.txt     "systemctl status update-engine.service --no-pager 2>&1; echo '---is-enabled---'; systemctl is-enabled update-engine.service 2>&1"
run xochitl-status.txt    "systemctl status xochitl --no-pager 2>&1; echo '---cat---'; systemctl cat xochitl 2>&1"

echo "==> Running processes (update daemons, etc.)"
run processes.txt         "ps aux 2>/dev/null || ps -ef 2>/dev/null || ps w"

echo "==> Network / update host reachability (does NOT change anything)"
run hosts.txt             "cat /etc/hosts 2>/dev/null"
run update-host-dns.txt   "nslookup updates.cloud.remarkable.engineering 2>&1 || getent hosts updates.cloud.remarkable.engineering 2>&1 || echo 'no resolver tool'"

echo "==> Existing mods (is anything already installed?)"
run home-root.txt         "ls -la /home/root 2>/dev/null"
run xovi-dir.txt          "ls -laR /home/root/xovi 2>/dev/null || echo 'no /home/root/xovi — clean slate'"

echo
echo "==> Done. Review:  $OUT"
echo "    Key files: firmware.txt, mount-overlay.txt, units-update.txt, lsblk.txt"
echo
echo "    NEXT (not done here, requires your go-ahead): full backup before any write."
echo "    Nothing in this script modified the device."

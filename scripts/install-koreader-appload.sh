#!/bin/sh
# Phase 3 — KOReader via AppLoad on the rMPPM (fw 3.24.2.0).
#
# Reproducible record of the install that is PROVEN WORKING on-device: KOReader
# launches from the AppLoad sidebar, renders + touch work, and stock notes/PDF
# markup are untouched (mission constraint #1). KOReader is an AppLoad *external*
# app — a child process spawned via launchExternal — so it does NOT hook xochitl
# and CANNOT crash-loop the device the way the AppLoad v0.5.x main-UI hook did.
#
# ── Verified components (re-checked live 2026-06-23) ───────────────────────────
#   KOReader ........ v2026.03 "Snowflake"   asset: koreader-remarkable-aarch64-v2026.03.zip
#       https://github.com/koreader/koreader/releases/tag/v2026.03
#       sha256(zip) = 56621d5ee66ad94f4f3e2e6d204e8c34be730343f915edc36bb076a043a2e468
#       → MUST be the *aarch64* asset. The plain koreader-remarkable-* is 32-bit
#         ARM (rM1/rM2) and is the WRONG arch for the Move. Binaries inside are
#         ELF 64-bit ARM aarch64 (verified: file fbink → "ARM aarch64").
#   AppLoad ......... v0.4.2  (UNCHANGED — see install-xovi-appload.sh for the pin)
#   qtfb-shim.so .... the one bundled in AppLoad v0.4.2's appload-aarch64.zip
#       (245592 bytes), already staged at /home/root/xovi/qtfb-shim.so.
#
# ── WHY no AppLoad bump and no KOReader downgrade ──────────────────────────────
#   KOReader 2026.03's external.manifest.json was updated for the post-PR#14162
#   (merged 2025-08-12) qtfb-shim contract: it LD_PRELOADs qtfb-shim.so with
#   QTFB_SHIM_MODE=N_RGB565, QTFB_SHIM_INPUT_MODE=NATIVE,
#   QTFB_SHIM_RESPECT_FULL_REFRESH_REQUESTS=1, KO_DONT_GRAB_INPUT=1,
#   KO_DONT_SET_DEPTH=1. AppLoad v0.4.2 (published 2026-03-20, ~7 months AFTER
#   that PR) bundles a shim that already speaks this contract — proven on-device:
#       strings /home/root/xovi/qtfb-shim.so | grep -E 'N_RGB565|QTFB_SHIM_MODE|QTFB_KEY'
#   v0.4.2's appload.so also reads external.manifest.json and implements the
#   EXTERNAL_QTFB type-2 handshake (random qtfbKey → QTFB_KEY env → shim
#   shm_open("/qtfb_<key>")) and is Move-aware (deviceAspectRatio="move").
#   So the pinned 3.24-safe AppLoad + current KOReader are contract-compatible.
#   Do NOT pull the v0.5.3 shim — same QTFB protocol symbols, zero benefit, and it
#   reintroduces a cross-generation variable on a frozen build.
#
# ── KEY GOTCHA: the shim path ──────────────────────────────────────────────────
#   KOReader's external.manifest.json HARDCODES LD_PRELOAD=/home/root/shims/qtfb-shim.so.
#   Our shim was staged at /home/root/xovi/qtfb-shim.so. It MUST be copied to
#   /home/root/shims/qtfb-shim.so or KOReader's framebuffer goes nowhere.
#   (64-bit shim only — the aarch64 KOReader build does not use qtfb-shim-32bit.so.)
#
# ── Staging (done from the remote host through the SSH-over-USB chain) ────────────────
#   Fetch on the remote host (NEVER on the device — the updater is frozen but we still
#   keep the device offline), then push over USB and extract on-device:
#     curl -fL -o ko.zip \
#       https://github.com/koreader/koreader/releases/download/v2026.03/koreader-remarkable-aarch64-v2026.03.zip
#     cat ko.zip | ssh usb-host "ssh root@10.11.99.1 'cat > /home/root/ko.zip'"
#   Then run this ON THE DEVICE as root (busybox sh; busybox unzip is present).

set -eu

KO_ZIP=/home/root/ko.zip                       # koreader-remarkable-aarch64-v2026.03.zip, pushed over USB
APPLOAD_HOME=/home/root/xovi/exthome/appload   # AppLoad's external-app directory
STAGED_SHIM=/home/root/xovi/qtfb-shim.so       # the v0.4.2-bundled shim, already on device
SHIM_DEST=/home/root/shims/qtfb-shim.so        # the path KOReader's manifest hardcodes

echo "== 1. extract KOReader (zip contains a top-level koreader/ dir)"
cd /home/root
unzip -oq "$KO_ZIP"

echo "== 2. place KOReader into AppLoad's external-app dir"
mkdir -p "$APPLOAD_HOME"
rm -rf "$APPLOAD_HOME/koreader"
mv /home/root/koreader "$APPLOAD_HOME/koreader"

echo "== 3. stage the qtfb shim where KOReader's manifest expects it"
mkdir -p "$(dirname "$SHIM_DEST")"
cp "$STAGED_SHIM" "$SHIM_DEST"

echo "== 4. sanity checks"
test -x "$APPLOAD_HOME/koreader/koreader.sh"     || { echo "FAIL: koreader.sh not executable"; exit 1; }
test -f "$APPLOAD_HOME/koreader/external.manifest.json" || { echo "FAIL: manifest missing"; exit 1; }
test -f "$SHIM_DEST"                              || { echo "FAIL: shim not in place"; exit 1; }
echo "   git-rev: $(cat "$APPLOAD_HOME/koreader/git-rev" 2>/dev/null)"
echo "   footprint: $(du -sh "$APPLOAD_HOME/koreader" | cut -f1)"

echo "== 5. tidy"
rm -f "$KO_ZIP"

echo
echo "== DONE. Launch from the device: sidebar -> AppLoad -> (reload) -> KOReader."
echo "   KOReader is an AppLoad child process; a failure is a dead window, NOT a"
echo "   xochitl crash/reboot. Verify from SSH while launching:"
echo "     pgrep -f reader.lua        # KOReader alive"
echo "     ls -l /tmp/qtfb.sock       # framebuffer bridge up"
echo "     pidof xochitl              # stock UI still healthy"
echo
echo "== revert: rm -rf $APPLOAD_HOME/koreader $SHIM_DEST   (stock + other apps untouched)"

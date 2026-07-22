#!/bin/sh
# Phase 4 — rm-literm (terminal) via XOVI on the rMPPM (fw 3.24.2.0).
#
# Reproducible record of the install PROVEN WORKING on-device: LiTerm launches
# from AppLoad (and adds a "Terminal" sidebar entry), the on-screen keyboard
# appears, and `ls` renders. literm.qmd needed NO tuning for 3.24.2.0.
#
# ── ARCHITECTURE — rm-literm is NOT like KOReader ──────────────────────────────
#   rm-literm does NOT use qtfb / qtfb-shim.so. It ships as TWO pieces:
#     1. literm.so  — a XOVI extension (goes in xovi/extensions.d/). It embeds the
#        terminal UI under qrc prefix /literm/ AND injects literm.qmd into the
#        *main xochitl UI* via qt-resource-rebuilder (sidebar "Terminal" entry +
#        a terminalView Loader of qrc:///literm/qml/mobile/Main.qml).
#     2. the AppLoad frontend bundle — exthome/appload/literm/{manifest.json,
#        icon.png,resources.rcc}. A thin Loader of the qrc the .so registers;
#        NON-FUNCTIONAL without literm.so (manifest: "loadsBackend": false).
#   Because literm.qmd touches the MAIN UI, it is the SAME crash-class as the
#   AppLoad main-UI hook that crash-looped this device on the wrong firmware.
#   → ALWAYS gate through xovi/debug before xovi/start (see step 3).
#
# ── Verified components (re-checked live 2026-06-23) ───────────────────────────
#   rm-literm ... v0.1.6 (pub 2026-01-23, = master HEAD). aarch64 build (CI image
#       eeems/remarkable-toolchain:latest-rmpp). https://github.com/asivery/rm-literm/releases/tag/v0.1.6
#       literm-aarch64.so              sha256 ea573cbde208cbb3b4ed85262f9386c903d85d389e7a846f707546c6394859d2
#       literm-appload-app-aarch64.tar.gz sha256 a8a6f0d4b7aa19afc3d6e308fed97fab438c0a9b7d115bd913b6f1e18ca6cb74
#   Dependency: qt-resource-rebuilder >=0.2.0 — already present from rm-xovi-extensions
#       v19-23052026 (literm.xovi declares depends-on qt-resource-rebuilder:0.2.0). AppLoad uses it too.
#   AppLoad ..... v0.4.2 (UNCHANGED — the 3.24 pin; see install-xovi-appload.sh).
#
# ── WHY no literm.qmd patch on 3.24.2.0 (the Phase 4 [VERIFY], now closed) ──────
#   The "Add support for version 3.24" commit (d02f5f7b, 2025-12-12) is a one-line
#   anchor change in literm.qmd; v0.1.6 ships it. On-device xovi/debug showed the
#   anchor RESOLVES against 3.24.2.0 — `[qmldiff]: Loaded external Terminal` with
#   NO "Couldn't resolve the hashed identifier" panic. The existing Phase-2 hashtab
#   (19439 entries) sufficed; rebuild_hashtable was NOT needed. v0.1.6 also fixed
#   the rMPP-hardcoded panel size (issue #6), so the 1696x954 Move panel sizes right.
#
# ── Staging (from the remote host, over the SSH-over-USB chain; device stays OFFLINE) ─
#   On the remote host:
#     curl -fL -o literm.so          https://github.com/asivery/rm-literm/releases/download/v0.1.6/literm-aarch64.so
#     curl -fL -o literm-appload.tgz https://github.com/asivery/rm-literm/releases/download/v0.1.6/literm-appload-app-aarch64.tar.gz
#     cat literm.so          | ssh usb-host "ssh root@10.11.99.1 'cat > /home/root/xovi/extensions.d/literm.so'"
#     cat literm-appload.tgz | ssh usb-host "ssh root@10.11.99.1 'cat > /home/root/literm-appload.tar.gz'"
#   Then run this ON THE DEVICE as root.

set -eu

echo "== 1. permissions + AppLoad frontend bundle"
chmod 755 /home/root/xovi/extensions.d/literm.so
cd /home/root/xovi/exthome/appload/
tar xzf /home/root/literm-appload.tar.gz          # -> exthome/appload/literm/{manifest.json,icon.png,resources.rcc}

echo "== 2. pre-create literm config dir (literm QFile::copy's defaults without mkdir;"
echo "      absent dir => harmless 'Failed to copy default config' warnings)"
mkdir -p /home/root/.config/literm

echo "== 3. CRASH-SAFE GATE — test literm.qmd via xovi/debug BEFORE xovi/start"
echo "   xovi/debug stops the service and runs xochitl in the FOREGROUND, so a"
echo "   qmldiff panic exits cleanly with NO rm-emergency reboot. Procedure:"
echo "     setsid /home/root/xovi/debug > /home/root/literm-debug.log 2>&1 &"
echo "     sleep 30"
echo "     grep -iE \"Couldn.t resolve|panic|hashed identifier\" /home/root/literm-debug.log  # must be EMPTY"
echo "     grep -iE \"Loaded external Terminal|Set system version\" /home/root/literm-debug.log # must be PRESENT"
echo "     pidof xochitl   # must be ALIVE; then: pkill -9 -f xochitl"
echo "   Only if the panic grep is EMPTY and Terminal loaded -> proceed to step 4."
echo "   If it panics: mv /home/root/xovi/extensions.d/literm.so /home/root/xovi/inactive-extensions/"
echo "   then xovi/start to restore XOVI+AppLoad without literm, and re-check the anchor."

echo "== 4. real, service-managed inject (ONLY after the debug gate is clean)"
echo "   Run from a CLEAN state (ideally a fresh stock boot — do NOT leave a"
echo "   foreground debug xochitl running, or the two instances fight and a"
echo "   watchdog can force a one-shot reboot). Then:"
echo "     /home/root/xovi/start"
echo "   Verify: grep -c literm.so /proc/\$(pidof xochitl)/maps   # expect 4"

echo
echo "== DONE. Launch: sidebar -> AppLoad -> LiTerm (preferred; less reliant on the"
echo "   main-UI diff than the sidebar Terminal button). On-screen keyboard auto-opens;"
echo "   tap the top-right corner for the toolbar. literm rides the same tripletap"
echo "   re-injection as AppLoad after a reboot (it lives in xovi/extensions.d)."
echo
echo "== Open upstream caveats (test with the BT keyboard in Phase 5):"
echo "   #7  physical-keyboard \` ~ ^ may not register (on-screen kb unaffected)"
echo "   #10 can't minimize when launched via AppLoad — tap-hold the icon to open minimized"
echo
echo "== revert: mv extensions.d/literm.so inactive-extensions/ ; rm -rf exthome/appload/literm ; xovi/start"

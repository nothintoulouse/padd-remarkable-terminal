#!/bin/sh
# Phase 5 — Bluetooth keyboard (Logitech Keys-To-Go 2 for Apple) on the rMPPM.
#
# Reproducible record of the PROVEN-WORKING pairing + wake-lock. The keyboard
# pairs over raw bluetoothctl (NOT MoveWriter — MoveWriter bundles its own
# XOVI+AppLoad tested only on 3.26 and would collide with our 3.24-pinned v0.4.2
# stack). Driven over the SSH-over-USB chain (the remote host -> usb-host -> device).
#
# ── Device facts discovered on-device (2026-06-23) ─────────────────────────────
#   * BT driver is BLACKLISTED by default: /etc/modprobe.d/btnxpuart.conf says
#     "blacklist btnxpuart" -> it does NOT auto-load; you must `modprobe` it.
#     (reMarkable loads it on demand when BT is enabled in Settings.)
#   * The NXP controller comes up only after the firmware downloads on the first
#     `hciconfig hci0 up` (nxp/uartspi_n61x_v1.bin.se, ChipID 7601). Before that
#     hci0 is DOWN INIT with BD address 00:00:00:00:00:00 and bluetoothctl says
#     "No default controller available".
#   * BT bonds PERSIST across reboot: /var/lib/bluetooth is its OWN ext4 mount on
#     the encrypted home (/dev/mapper/home-encrypted-disk), NOT the tmpfs /var/lib
#     overlay. So you pair ONCE.
#   * xochitl takes an exclusive evdev grab on the keyboard (so it feeds the
#     focused app, e.g. literm). SSH-side evtest/od on the event node sees nothing
#     while xochitl holds it — that's expected, not a failure.
#   * Keys-To-Go 2 is an LE keyboard: after a clean `disconnect` it stops
#     advertising; it RECONNECTS when you press a key (bond is trusted).
#
# ── 1. Bring up the BT stack (every boot until Phase 7 autostart) ──────────────
modprobe btnxpuart                 # blacklisted by default; manual load still works
sleep 1
hciconfig hci0 up                  # triggers NXP FW download; hci0 -> UP RUNNING, real BD addr
#
# ── 2. Pair (ONE TIME; bond then persists on the encrypted home) ───────────────
#   Keys-To-Go 2 advertises as "Keys-To-Go 2" (MAC e.g. AA:BB:CC:DD:EE:FF). It is
#   an LE keyboard with PASSKEY-ENTRY pairing: BlueZ DISPLAYS a 6-digit code that
#   you TYPE ON THE KEYBOARD then Enter. The code regenerates per attempt, so keep
#   one bluetoothctl session open while relaying it. Easy-Switch: hold a device
#   slot key until it blinks fast to make it discoverable.
#
#     KB=AA:BB:CC:DD:EE:FF   # <-- your KTG2 MAC from `scan on` / `devices`
#     # persistent session via FIFO so the pairing window stays open:
#     mkfifo /tmp/btf; setsid sh -c 'sleep 600 > /tmp/btf' &
#     setsid sh -c 'bluetoothctl < /tmp/btf > /tmp/btlog 2>&1' &
#     printf 'power on\nagent KeyboardDisplay\ndefault-agent\nscan on\n' > /tmp/btf
#     printf "pair $KB\n" > /tmp/btf
#     grep -i Passkey /tmp/btlog          # <-- TYPE this 6-digit code on the KTG2 + Enter
#     printf "trust $KB\nconnect $KB\n" > /tmp/btf
#     bluetoothctl info $KB | grep -E 'Paired|Bonded|Trusted|Connected'  # expect all yes
#     pkill -f bluetoothctl; pkill -f 'sleep 600'; rm -f /tmp/btf /tmp/btlog
#
# ── 3. Wake-lock udev rule (no slumber -> no mid-session disconnect) ────────────
#   Install configs/95-ktg2-wakelock.rules to /etc/udev/rules.d/ and reload.
#   Modeled on the stock 43-charger.rules wake_lock idiom. Verify:
#     udevadm control --reload
#     udevadm trigger --action=add /dev/input/event4 ; cat /sys/power/wake_lock   # -> "btkbd ..."
#     bluetoothctl disconnect $KB ; cat /sys/power/wake_lock                       # -> btkbd gone
#     # press a key to reconnect ; cat /sys/power/wake_lock                        # -> btkbd back
#
# ── PERSISTENCE (deferred to Phase 7 autostart, on purpose) ────────────────────
#   /etc is a tmpfs overlay -> this rule and the modprobe/hci-up are wiped on
#   reboot. Because btnxpuart is BLACKLISTED, the keyboard can't connect on a
#   fresh boot until a boot script runs `modprobe btnxpuart` + `hciconfig hci0 up`
#   anyway. So the single Phase-7 boot oneshot (persisted on real rootfs, like the
#   tripletap unit) will BOTH bring up BT AND re-drop this udev rule into the fresh
#   overlay /etc/udev/rules.d/. Persisting the rule alone now (risky real-rootfs
#   /etc write) would be pointless without that boot script. The BOND itself
#   already persists (encrypted home), so no re-pairing.
#
# ── KNOWN LIMITATION (upstream rm-literm issue #7) ─────────────────────────────
#   Backtick (`), tilde (~), and caret (^) produce NOTHING in literm with this
#   Apple-layout KTG2 on the US keymap (dead-key+Space compose also fails).
#   Everything else (letters, Ctrl, Esc, arrows, Tab, Enter, pipes, digits) works.
#   Practical substitutes: $HOME for ~, $(...) instead of backticks. A keyboard
#   OS-mode switch or a kernel hwdb keycode remap may fix it (under investigation).
#   https://github.com/asivery/rm-literm/issues/7

#!/bin/sh
# PADD — network / Tailscale control-plane diagnostic. RUN ON THE DEVICE:
#   over tailnet: ssh root@padd 'sh -s'                        < scripts/padd-net-diag.sh
#   over USB:     ssh usb-host "ssh root@10.11.99.1 'sh -s'" < scripts/padd-net-diag.sh
#
# WHY: on the home WiFi the tailnet node goes `offline` while the device is awake,
# on WiFi, and `tailscaled` is still running (pid unchanged for days). The WireGuard
# DATA path keeps working (`tailscale ping` pongs direct over the LAN) but the
# CONTROL connection to the coordination server dies, so Tailscale SSH stops
# accepting. Works fine on the phone hotspot. Hypothesis to confirm/refute here:
# the device has no usable internet egress or DNS on this WiFi, so tailscaled
# cannot hold its control connection. (Alternative: userspace tailscaled fails to
# rebind after a suspend/resume or WiFi reassociation.)
#
# Read-only. Busybox-safe (no `head -N`, use `head -n N`).
echo "===== date / uptime ====="
date; uptime; echo "wake_lock: $(cat /sys/power/wake_lock 2>/dev/null)"

echo; echo "===== interfaces ====="
(ip -o addr show 2>/dev/null || ifconfig 2>/dev/null) | head -n 20

echo; echo "===== default route ====="
(ip route 2>/dev/null || route -n 2>/dev/null) | head -n 10
GW=$(ip route 2>/dev/null | awk '/default/ {print $3; exit}')
echo "gateway=${GW:-unknown}"

echo; echo "===== DNS config ====="
cat /etc/resolv.conf 2>/dev/null || echo "(no /etc/resolv.conf)"

echo; echo "===== L3 reachability ====="
[ -n "$GW" ] && { ping -c2 -W2 "$GW" >/dev/null 2>&1 && echo "gateway $GW: OK" || echo "gateway $GW: FAIL"; }
ping -c2 -W2 1.1.1.1 >/dev/null 2>&1 && echo "1.1.1.1 (raw IP egress): OK" || echo "1.1.1.1 (raw IP egress): FAIL"

echo; echo "===== DNS resolution ====="
if command -v nslookup >/dev/null 2>&1; then
  nslookup controlplane.tailscale.com 2>&1 | tail -n 6
else
  echo "(no nslookup)"
fi

echo; echo "===== HTTPS to the coordination server ====="
# busybox wget; -T timeout. A 200/301/400 all prove egress+TLS reached it.
if command -v wget >/dev/null 2>&1; then
  wget -S -T 8 -O /dev/null https://controlplane.tailscale.com/ 2>&1 | head -n 8
else
  echo "(no wget)"
fi

echo; echo "===== tailscale status ====="
TS=/home/root/tailscale
SOCK=$TS/tailscaled.sock
"$TS/tailscale" --socket="$SOCK" status 2>&1 | head -n 10

echo; echo "===== tailscale netcheck (DERP / UDP blocked?) ====="
"$TS/tailscale" --socket="$SOCK" netcheck 2>&1 | head -n 25

echo; echo "===== tailscaled: process age + control errors ====="
ps 2>/dev/null | grep "[t]ailscaled" | head -n 3
echo "--- log lines mentioning control/derp/auth/error ---"
grep -iE "control|derp|auth|expired|logged out|health|state:" "$TS/tailscaled.log" 2>/dev/null | tail -n 25

echo; echo "===== wpa_supplicant / wifi state ====="
(wpa_cli status 2>/dev/null || iw dev 2>/dev/null) | head -n 12

echo; echo "===== suspend/resume events (did it sleep?) ====="
(dmesg 2>/dev/null | grep -iE "suspend|resume|PM:" | tail -n 12) || echo "(dmesg unavailable)"

echo; echo "===== DONE ====="

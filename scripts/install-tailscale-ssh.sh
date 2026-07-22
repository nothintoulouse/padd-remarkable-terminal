#!/bin/sh
# PADD Phase 6 — device->the remote host transport: Tailscale (userspace) + dropbear SSH.
# Reproducible runbook for what was proven on-device 2026-06-23 over a cellular hotspot.
#
# CONTEXT / why this shape:
#   - The rMPPM kernel has NO TUN driver (no module, not built-in; /dev/net/tun = ENODEV).
#     => Tailscale can only run in --tun=userspace-networking mode.
#   - Userspace netstack cannot carry mosh's UDP. SSH works via `tailscale nc` as a
#     ProxyCommand. So: plain-ssh over the tailnet now; mosh stays a future public-IP path.
#   - Device ssh client is Dropbear v2025.88 (/usr/bin/ssh -> dropbearmulti). It IGNORES
#     ~/.ssh/config and CANNOT parse OpenSSH-format private keys ("String too long").
#     => generate the key NATIVELY with `dropbearkey`; pass everything as explicit flags.
#
# RUN THIS on the device (ssh root@10.11.99.1). Idempotent. Needs network for step 2-3.
set -e
TS=/home/root/tailscale
SOCK=$TS/tailscaled.sock
TSVER=1.92.5          # match the remote host's tailscale version
SF="${REMOTE_HOST:?set REMOTE_HOST (tailnet IP or MagicDNS name of your always-on host)}"
SFUSER="${REMOTE_USER:?set REMOTE_USER (login on the remote host)}"

echo "== 1. download + place tailscale ${TSVER} arm64 (static) =="
mkdir -p "$TS"; cd "$TS"
if [ ! -x "$TS/tailscaled" ]; then
  wget -q -T 60 -O ts.tgz "https://pkgs.tailscale.com/stable/tailscale_${TSVER}_arm64.tgz"
  gunzip -c ts.tgz | tar -xf -
  cp "tailscale_${TSVER}_arm64/tailscale" "tailscale_${TSVER}_arm64/tailscaled" .
  chmod +x tailscale tailscaled
fi
"$TS/tailscale" version | head -n 1

echo "== 2. start tailscaled (userspace; state persists in /home) =="
if ! "$TS/tailscale" --socket="$SOCK" status >/dev/null 2>&1; then
  nohup "$TS/tailscaled" --tun=userspace-networking --state="$TS/tailscaled.state" \
        --statedir="$TS/ts-state" --socket="$SOCK" >"$TS/tailscaled.log" 2>&1 &
  sleep 4
fi

echo "== 3. join the tailnet (prints a login URL -> approve on phone) =="
if "$TS/tailscale" --socket="$SOCK" status 2>&1 | grep -q "Logged out"; then
  "$TS/tailscale" --socket="$SOCK" up --hostname=rmppmove --accept-routes=false
fi
"$TS/tailscale" --socket="$SOCK" status | head -n 3

echo "== 4. native dropbear key (OpenSSH keys break dbclient) =="
mkdir -p /home/root/.ssh && chmod 700 /home/root/.ssh
if [ ! -f /home/root/.ssh/id_dropbear ]; then
  dropbearkey -t ed25519 -f /home/root/.ssh/id_dropbear
fi
echo "   >>> Add this pubkey to the remote host's ~/.ssh/authorized_keys:"
dropbearkey -y -f /home/root/.ssh/id_dropbear | grep '^ssh-ed25519'

echo "== 5. smoke-test the chain =="
dbclient -y -i /home/root/.ssh/id_dropbear \
  -J "$TS/tailscale --socket=$SOCK nc $SF 22" \
  -l "$SFUSER" "$SF" 'echo CONNECTED_OK $(whoami)@$(hostname)'

echo "== done. literm execCmd -> /home/root/.config/literm/launch.sh drives this chain. =="
# NOTE persistence: tailscaled + dropbear key live in /home (survive reboot), but
# tailscaled must be (re)started each boot -> folds into Phase 7 autostart, same as
# `modprobe btnxpuart`. The tailnet STATE persists, so no re-auth after reboot.

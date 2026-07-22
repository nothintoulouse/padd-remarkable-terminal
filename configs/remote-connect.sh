#!/bin/sh
# PADD — `sf` connect logic (device side). Deployed to /home/root/.config/literm/connect.sh
# and invoked by the `sf` function in /home/root/.profile (and the literm menu button).
# Brings up userspace tailscaled if needed, then SSHes over the tailnet to the remote host
# and drops STRAIGHT INTO Claude Code's native agent view (`claude agents`) from ~/Code
# (the maintainer 2026-07-07: "sf = ssh the remote host, cwd ~/Code, claude agents"). The agent view
# IS the session picker — it lists every running session, dispatches new ones, and
# attaches live (Enter/→). This supersedes the custom sf-menu.sh selector on the `sf`
# path. On disconnect, control returns to the local shell (this script does NOT exec,
# so `sf` drops you back at the prompt).
TS=/home/root/tailscale
SOCK=$TS/tailscaled.sock
SF="${REMOTE_HOST:?set REMOTE_HOST (tailnet IP or MagicDNS name of your always-on host)}"
SFUSER="${REMOTE_USER:?set REMOTE_USER (login on the remote host)}"
KEY=/home/root/.ssh/id_dropbear
# Remote command: cd into the repos root and launch the native agent view. Full paths
# because a non-interactive ssh command doesn't get the login PATH. `claude` is the
# self-contained native build, so no node/PATH plumbing needed. Runs under the DEFAULT
# config (~/.claude) so it shows ALL of the maintainer's work sessions, not just PADD's.
REMOTE_CMD='cd $HOME/Code && exec $HOME/.local/bin/claude agents'
LOG=/home/root/.config/literm/launch.log

{ echo "=== sf connect $(date 2>/dev/null) term=$TERM ==="; } >> "$LOG" 2>&1

# ensure tailscaled (userspace; state persists in /home)
if ! "$TS/tailscale" --socket="$SOCK" status >/dev/null 2>&1; then
  echo "starting tailscale…"
  echo "tailscaled down -> starting" >> "$LOG"
  nohup "$TS/tailscaled" --tun=userspace-networking --state="$TS/tailscaled.state" \
        --statedir="$TS/ts-state" --socket="$SOCK" >>"$TS/tailscaled.log" 2>&1 &
  i=0; while [ $i -lt 12 ] && ! "$TS/tailscale" --socket="$SOCK" status >/dev/null 2>&1; do sleep 1; i=$((i+1)); done
fi
echo "ts: $("$TS/tailscale" --socket="$SOCK" status 2>&1 | head -n 1)" >> "$LOG"

# -K 30: send a keepalive every 30s so a briefly-stalled tailnet pipe doesn't get
# torn down. Durability is now server-side (Claude Code's background supervisor keeps
# the session alive regardless), so this is comfort, not correctness — a dropped pipe
# just means `sf` again and re-attach the still-running session.
dbclient -y -t -K 30 -i "$KEY" -J "$TS/tailscale --socket=$SOCK nc $SF 22" -l "$SFUSER" "$SF" "$REMOTE_CMD" 2>>"$LOG"
rc=$?
echo "dbclient exited rc=$rc -> back to local shell" >> "$LOG"
[ "$rc" -ne 0 ] && echo "(disconnected from the remote host — back at local shell; type 'sf' to reconnect)"

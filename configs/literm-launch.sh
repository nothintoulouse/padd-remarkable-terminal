#!/bin/sh
# PADD — literm launch wrapper (device side). Deployed to /home/root/.config/literm/launch.sh
# (literm general/execCmd points here).
#
# Behavior (the maintainer 2026-07-07): AUTO-DIAL to the remote host's session SELECTOR on
# launch — fewest keystrokes. This lands on the menu, NOT a fixed session, so the
# terminal is never locked to one destination: pick a session, `m` for the Claude
# `move` session, or `s` for a device-local shell. On disconnect you drop to a
# local shell here; type `sf` to redial. (Supersedes the 2026-06-25 local-shell-
# first default now that every session renders high-contrast via the patched
# literm ColourTable.)
/home/root/.config/literm/connect.sh
echo
echo "PADD local shell — type 'sf' to reconnect to the remote host."
exec /bin/sh --login

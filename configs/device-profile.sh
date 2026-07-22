# PADD — deployed to /home/root/.profile (sourced by the local `/bin/sh --login`
# that literm opens). literm opens a LOCAL shell by design; `sf` dials the remote host
# on-demand and drops straight into Claude Code's agent view (`claude agents` in
# ~/Code), returning you to this local shell on disconnect. `capsfix` unsticks a
# latched Caps Lock (see below).

sf() {
  /home/root/.config/literm/connect.sh
  # Clean up terminal state a fullscreen session (Claude Code) can leave behind —
  # especially when the pipe drops without the app running its own cleanup: exit
  # alt-screen, disable mouse reporting, show the cursor, and reset SGR. The SGR
  # reset (\033[0m) clears the stuck UNDERLINE attribute literm leaves in its pen
  # after an attached session (LOG task #7). All idempotent — harmless on a clean
  # detach. So `sf` always drops you back into a sane, un-underlined local shell.
  printf '\033[?1049l\033[?1000l\033[?1002l\033[?1003l\033[?1006l\033[?25h\033[0m'
}

# capsfix — unstick a latched Caps Lock (literm Qt keyboard state) by re-injecting
# XOVI + restarting xochitl. Detached (nohup) so it survives xochitl killing this
# shell. Defined in BOTH cases so it works even while input is stuck in ALL CAPS
# (Caps is remapped to Esc, so there's no toggle-off key). See LOG 2026-07-07.
capsfix() { echo "capsfix: restarting xochitl..."; nohup /home/root/xovi/start >/home/root/padd/capsfix.log 2>&1 & }
CAPSFIX() { capsfix; }

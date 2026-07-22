#!/bin/bash
# PADD — the remote host session selector (v3). Runs ON the remote host; invoked as the ssh
# remote command from the device `sf` (configs/sf-connect.sh) and by literm's
# auto-dial launcher (configs/literm-launch.sh). Installed at ~/bin/sf-menu.sh.
#
# CHANGE FROM v2 (2026-07-07): dropped tmux. The layer that kept a session alive
# across an SSH drop now lives inside Claude Code (server-side supervisor:
# `claude --bg` + `claude attach`), which is app-aware and forces the e-ink
# fullscreen renderer. So this selector lists Claude BACKGROUND SESSIONS and
# attaches them directly — no multiplexer. Decision + verification:
# docs/research/2026-07-07-multiplexer-native-stack.md.
#
# CONFIG ISOLATION: everything here runs under ~/.claude-eink (light/mono theme,
# own auth, own agent-list namespace — the supervisor is per-config-dir, verified).
# So the device only ever sees PADD/e-ink sessions, never the maintainer's desktop work.
#
#   single keypress, NO Enter:
#     1-9  attach that session          m  move (persistent Claude terminal)
#     a    agent view (dashboard)       n  new Claude session
#     t    tmux (fallback)              s  device local shell (exit)
#     q    quit (exit)                  Enter  most-recent session, else move
#
# Numbers list every session EXCEPT move, most-recently-STARTED first — so digits
# are "my other sessions" and `m` is always the persistent Claude terminal
# regardless of whether it's running yet (move-session.sh find-or-creates it).

set -u
export CLAUDE_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude-eink}"
CLAUDE="${CLAUDE:-$HOME/.local/bin/claude}"
MOVE_HELPER="$HOME/bin/move-session.sh"

attach() {  # $1 = short session id
  exec "$CLAUDE" attach "$1"
}

# Gather sessions (everything but move), most-recently-started first.
ids=(); names=(); metas=()
while IFS='|' read -r sid name status cwd; do
  [ -z "$sid" ] && continue
  ids+=("$sid"); names+=("$name"); metas+=("$(basename "$cwd") · $status")
done < <("$CLAUDE" agents --json 2>/dev/null | jq -r '
    map(select(.name != "move"))
    | sort_by(.startedAt) | reverse
    | .[] | "\(.sessionId[0:8])|\(.name)|\(.status)|\(.cwd)"')

printf '\n  PADD · the remote host\n\n'
if [ "${#ids[@]}" -eq 0 ]; then
  printf '   (no other sessions running)\n'
else
  i=1
  for idx in "${!ids[@]}"; do
    printf '    %d) %-14s %s\n' "$i" "${names[$idx]}" "${metas[$idx]}"
    i=$(( i+1 ))
  done
fi
printf '   ──────────────────────────────\n'
printf '    m) move (Claude)   a) agents   n) new   t) tmux   s) shell   q) quit\n\n'
printf '    ▸ '

# single keypress; fall back to a line read if -n/-s unsupported
IFS= read -rsn1 key 2>/dev/null || read -r key
printf '%s\n' "$key"

case "$key" in
  ''      ) [ "${#ids[@]}" -gt 0 ] && attach "${ids[0]}"; exec "$MOVE_HELPER" ;;  # Enter -> most recent, else move
  m|M     ) exec "$MOVE_HELPER" ;;
  a|A     ) exec "$CLAUDE" agents ;;                       # full dashboard: dispatch/manage
  n|N     ) cd "${PADD_REPO_DIR:-$HOME/Code/PADD}" && exec "$CLAUDE" ;;  # fresh interactive session (/bg it to persist)
  t|T     ) exec tmux new-session -A -s move-tmux ;;      # fallback: bare tmux during transition
  s|S     ) exit 0 ;;                                     # drop to device local shell
  q|Q     ) exit 0 ;;
  [1-9]   )
    sel=$key
    if [ "$sel" -ge 1 ] && [ "$sel" -le "${#ids[@]}" ]; then attach "${ids[$(( sel-1 ))]}"; fi
    [ "${#ids[@]}" -gt 0 ] && attach "${ids[0]}"; exec "$MOVE_HELPER"
  ;;
  *       ) [ "${#ids[@]}" -gt 0 ] && attach "${ids[0]}"; exec "$MOVE_HELPER" ;;
esac

#!/bin/sh
# PADD — find-or-create the persistent 'move' background Claude session on the remote host.
# Prints the session's SHORT id (the 8-char handle `claude attach` accepts) on stdout.
# Runs ON the remote host. Installed at ~/bin/padd-agent.sh.
#
# WHY (2026-07-07, supersedes the tmux 'move' session):
# The one job tmux did in our stack — keep a Claude session alive across an SSH drop —
# now lives INSIDE Claude Code as a server-side supervisor (`claude --bg` + `claude
# attach`), which is app-aware and forces the e-ink-friendly fullscreen renderer.
# See docs/research/2026-07-07-multiplexer-native-stack.md (decision) and the
# 2026-07-07 handoff.
#
# CONFIG ISOLATION (verified: the supervisor is per-CLAUDE_CONFIG_DIR):
# Every PADD/device session lives under ~/.claude-eink — light/mono theme, its own
# auth, and its OWN agent-list namespace — so `claude agents` on the device never
# shows (or clobbers) the maintainer's desktop sessions, and vice versa. Keep this export
# in lock-step with sf-menu.sh and move-session.sh: list + attach + create MUST all
# run under the same config dir or they won't see the same supervisor.
set -u

export CLAUDE_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude-eink}"
CLAUDE="${CLAUDE:-$HOME/.local/bin/claude}"
NAME=move
DIR="${PADD_REPO_DIR:-$HOME/Code/PADD}"

# Print the short id of the newest running session named $NAME in $DIR (empty if none).
# `claude attach` takes the short id = first 8 chars of the full sessionId.
resolve() {
  "$CLAUDE" agents --json 2>/dev/null | jq -r --arg n "$NAME" --arg d "$DIR" '
      map(select(.name == $n and .cwd == $d))
      | sort_by(.startedAt) | (last // {}) | (.sessionId // "")
    ' | cut -c1-8
}

id=$(resolve)
if [ -z "$id" ]; then
  # Create it. The prompt makes the agent idle immediately (no autonomous work) so it
  # behaves like a persistent terminal you attach to and drive, not a fire-and-forget task.
  ( cd "$DIR" && "$CLAUDE" --bg -n "$NAME" \
      "You are the maintainer's persistent PADD e-ink terminal session on the remote host. Reply with a single short line confirming you are ready, then wait for instructions. Do not use any tools or take any action until asked." \
      >/dev/null 2>&1 )
  # The supervisor registers the session asynchronously; poll until it appears.
  i=0
  while [ "$i" -lt 15 ] && [ -z "$id" ]; do
    sleep 1
    id=$(resolve)
    i=$((i + 1))
  done
fi

[ -n "$id" ] && printf '%s\n' "$id"

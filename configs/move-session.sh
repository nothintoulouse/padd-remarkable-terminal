#!/bin/sh
# PADD — attach (or create) the persistent 'move' Claude terminal on the remote host.
# Installed at ~/bin/move-session.sh. Invoked by sf-menu.sh (`m` / Enter default)
# and reachable directly.
#
# CHANGE FROM Phase 6 (2026-07-07): this used to build a bespoke tmux 'move'
# session with a stack of e-ink options (status off, truecolour #000000 window-
# style hack, mono env). ALL of that is gone:
#   - The tmux layer is dropped — Claude Code's own background-session supervisor
#     keeps the session alive across SSH drops (`claude --bg` + `claude attach`),
#     and attached sessions render fullscreen with atomic redraws. See
#     docs/research/2026-07-07-multiplexer-native-stack.md.
#   - The truecolour window-style hack is obsolete: the e-ink-patched literm
#     ColourTable (dist/literm-aarch64-eink.so) now renders high-contrast mono at
#     the emulator, so we no longer force-feed #000000 through tmux.
#   - Theme/auth isolation is preserved via CLAUDE_CONFIG_DIR=~/.claude-eink
#     (light theme, own login), handled by padd-agent.sh.
#
# padd-agent.sh find-or-creates the named 'move' background agent (under the e-ink
# config) and prints its short id; we attach it. Attaching under the SAME config
# dir is mandatory — the supervisor is per-config-dir.

set -u
export CLAUDE_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude-eink}"
CLAUDE="${CLAUDE:-$HOME/.local/bin/claude}"

id=$("$HOME/bin/padd-agent.sh")
if [ -z "$id" ]; then
  echo "move: could not find or create the PADD Claude session." >&2
  echo "Try 'a' (agent view) from the menu, or check: CLAUDE_CONFIG_DIR=$CLAUDE_CONFIG_DIR claude agents" >&2
  exit 1
fi

exec "$CLAUDE" attach "$id"

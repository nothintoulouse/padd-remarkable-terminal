#!/bin/sh
# PADD — set up the reMarkable-only ("e-ink") Claude Code config on the remote host.
#
# WHY a separate config dir: Claude Code's `theme` is global per config dir and
# there is NO per-session env override for it (verified against the 2.1.x CLI).
# the maintainer wants the reMarkable strictly black-and-white (light theme, dark text on
# the white Gallery 3 panel) while his MacBook sessions keep the dark theme. The
# only clean isolation is a second CLAUDE_CONFIG_DIR that the `move` tmux session
# points at (see configs/move-session.sh -> EINK_ENV).
#
# Run on the remote host:  sh scripts/setup-eink-claude-config.sh
set -e

SRC="$HOME/.claude"
DST="$HOME/.claude-eink"

mkdir -p "$DST"

# settings.json = copy of the main one + theme=light (B&W-friendly on e-ink).
if command -v jq >/dev/null 2>&1; then
  jq '.theme="light"' "$SRC/settings.json" > "$DST/settings.json"
else
  python3 - "$SRC/settings.json" "$DST/settings.json" <<'PY'
import json,sys
d=json.load(open(sys.argv[1])); d["theme"]="light"
json.dump(d,open(sys.argv[2],"w"),indent=2)
PY
fi

# carry hooks/permissions and trust/MCP/project state (point-in-time snapshot).
cp "$SRC/settings.local.json" "$DST/settings.local.json" 2>/dev/null || true
cp "$HOME/.claude.json"       "$DST/.claude.json"

# Seed auth. NOTE: a symlink to the main creds does NOT survive — claude rewrites
# .credentials.json atomically (tmp+rename), replacing the symlink with a real file
# on the first token refresh. So this is an independent copy: the e-ink config is
# its own login. If it ever expires, run `/login` once from the device. Harmless.
cp "$SRC/.credentials.json" "$DST/.credentials.json"
chmod 600 "$DST/.credentials.json"

echo "e-ink Claude config ready at $DST (theme=$(jq -r .theme "$DST/settings.json" 2>/dev/null || echo light))"
echo
echo "REQUIRED companion edit (personal dotfile, not in this repo):"
echo "  ~/.zshrc must contain, right after the PROMPT= definition:"
cat <<'EOF'

    # PADD e-ink: move session sets PADD_EINK=1 -> colorless prompt.
    if [[ -n "$PADD_EINK" ]]; then
        PROMPT='the remote host:%~${vcs_info_msg_0_}
    %# '
    fi
EOF

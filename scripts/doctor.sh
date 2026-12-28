#!/usr/bin/env bash
# Check that agent-forge is wired into ~/.claude and that the live checkout is safe to load.
# Silent when healthy. Problems go to stderr with exit 2, which a SessionStart hook shows
# to the user.
set -uo pipefail

FORGE=${FORGE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd -P)}
problems=""
add() { problems+="  - $1"$'\n'; }

if [[ ! -d $FORGE/scripts ]]; then
  add "$FORGE is missing, so the global rules, skills and git guard are not loading."
else
  out=$("$FORGE/scripts/link.sh" --check 2>&1) || add "links or copies are missing or wrong; run $FORGE/scripts/link.sh in your own terminal: ${out//$'\n'/; }"

  if git -C "$FORGE" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    branch=$(git -C "$FORGE" branch --show-current)
    if git -C "$FORGE" show-ref -q --verify refs/heads/dev && [[ $branch != dev ]]; then
      add "the live checkout is on '$branch', not dev. Every session is loading that branch."
    fi
    if [[ -n $(git -C "$FORGE" status --porcelain) ]]; then
      add "the live checkout has uncommitted changes. They block updates. Those in a file that ~/.claude links to and those in scripts/ are live now; the copies of git-guard.sh, home-guard and home-guard.sb in ~/.claude/hooks stay as they were. Move the changes to a worktree."
    fi
  fi

  state=$("$FORGE/scripts/settings.sh" status 2>&1)
  case $state in
    in-sync|unpushed) ;;
    drift:*) add "settings.json changed outside agent-forge: ${state#drift: }. Run $FORGE/scripts/settings.sh diff." ;;
    *) add "settings check failed: $state" ;;
  esac
  out=$("$FORGE/scripts/settings.sh" wrapper 2>&1)
  [[ -z $out || $out == "$state" ]] || add "$out"
fi
[[ -n $(find "$HOME/Backups/" -maxdepth 1 -name 'claude-*.tar.gz' -mtime -14 2>/dev/null) ]] ||
  add "$HOME/Backups has no full archive from the last 14 days. Run $FORGE/scripts/backup.sh."

[[ -z $problems ]] && exit 0
printf 'agent-forge needs attention:\n%s' "$problems" >&2
exit 2

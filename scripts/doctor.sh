#!/usr/bin/env bash
# Check that agent-forge is wired into ~/.claude and that the live checkout is safe to load.
# Silent when healthy. Problems go to stderr with exit 2, which a SessionStart hook shows
# to the user. A git that is too old for review/refs-guard breaks nothing, so when it is all there is to say, that is one
# line on stdout with exit 0.
set -uo pipefail

FORGE=${FORGE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd -P)}
problems="" note=""
add() { problems+="  - $1"$'\n'; }

if [[ ! -d $FORGE/scripts ]]; then
  add "$FORGE is missing, so the global rules, skills and git guard are not loading."
else
  out=$("$FORGE/scripts/link.sh" --check 2>&1) || add "links or copies are missing or wrong; run $FORGE/scripts/link.sh in your own terminal: ${out//$'\n'/; }"

  if git -C "$FORGE" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    branch=$(git -C "$FORGE" branch --show-current)
    if [[ $branch != dev ]]; then
      add "the live checkout is on '${branch:-no branch}', not dev. Every session is loading that branch."
    fi
    if [[ -n $(git -C "$FORGE" status --porcelain) ]]; then
      add "the live checkout has uncommitted changes. They block updates. Those in a file that ~/.claude links to, in scripts/ and in review/settings-guard are live now. Those in git-guard.sh, home-guard, home-guard.sb and refs-guard don't reach the copies in ~/.claude/hooks. Move the changes to a worktree."
    fi
  else
    add "git can't read $FORGE, so no update comes in."
  fi

  # Only stdout counts when it works. A tool can print a warning on stderr that says nothing about the settings.
  state=$("$FORGE/scripts/settings.sh" status 2>/dev/null) || state=$("$FORGE/scripts/settings.sh" status 2>&1)
  case $state in
    in-sync) out=$("$FORGE/review/settings-guard" "${CLAUDE_DIR:-$HOME/.claude}/settings.json" 2>&1) || add "sync.sh keeps no copies of these settings: ${out#settings-guard: }" ;;
    unpushed) ;;
    drift:*) add "settings.json changed outside agent-forge: ${state#drift: }. Run $FORGE/scripts/settings.sh diff." ;;
    *) add "settings check failed: $state" ;;
  esac
  if "$FORGE/review/settings-guard" /dev/null >/dev/null 2>&1; then
    add "$FORGE/review/settings-guard is damaged and takes every file, so nothing notices settings without the guard, and sync.sh keeps no copies."
  fi
  for about in wrapper hook; do
    out=$("$FORGE/scripts/settings.sh" "$about" 2>/dev/null)
    if [[ $? == 3 ]]; then note=$out; elif [[ -n $out ]]; then add "$out"; fi
  done
fi
[[ -n $(find "$HOME/Backups/" -maxdepth 1 -name 'claude-*.tar.gz' -mtime -14 2>/dev/null) ]] ||
  add "$HOME/Backups has no full archive from the last 14 days. Run $FORGE/scripts/backup.sh."

if [[ -z $problems ]]; then
  [[ -z $note ]] || echo "agent-forge: $note"
  exit 0
fi
[[ -z $note ]] || add "$note"
printf 'agent-forge needs attention:\n%s' "$problems" >&2
exit 2

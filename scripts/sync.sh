#!/usr/bin/env bash
# SessionStart hook. Brings the live checkout up to date with origin/dev, keeps a copy of the settings, then runs doctor.
# It only fast-forwards: no commit, rebase or reset. Updating is off until the checkout has
#   git config forge.autosync true
# which is set once GitHub enforces the rulesets on dev, because whatever is on origin/dev
# becomes the rules and hooks of every session.
# settings/claude.json starts it with "args", so that it runs without review/home-guard: it writes what that protects.
set -uo pipefail

FORGE=${FORGE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)}
CLAUDE=${CLAUDE_DIR:-$HOME/.claude}
stamp="$CLAUDE/.forge-sync-stamp"

# keep_settings: copies settings.json to ~/Backups/claude-settings/ when it has the guard and differs from the newest copy there.
# The last 20 copies stay.
keep_settings() {
  local live="$CLAUDE/settings.json" dir="$HOME/Backups/claude-settings" copies new
  "$FORGE/review/settings-guard" "$live" >/dev/null 2>&1 || return 0
  shopt -s nullglob
  copies=("$dir"/settings-*.json)
  if (( ${#copies[@]} )) && cmp -s "$live" "${copies[${#copies[@]}-1]}"; then return 0; fi
  new="$dir/settings-$(date +%Y%m%d-%H%M%S).json"
  (umask 077; mkdir -p "$dir" && cp "$live" "$new") || { rm -f "$new"; return 1; }
  copies=("$dir"/settings-*.json)
  while (( ${#copies[@]} > 20 )); do rm -f "${copies[0]}"; copies=("${copies[@]:1}"); done
}

# Everything runs inside main, so bash has read the whole file before a merge replaces it.
main() {
  [[ -t 0 ]] || cat >/dev/null   # the hook's JSON input is not needed

  # In a session that a command of another session started, home-guard still holds. An update there could not reach the
  # settings, and no later start would make up for it.
  if [[ -w $CLAUDE/settings.json && $(git -C "$FORGE" config --get forge.autosync 2>/dev/null) == true ]] &&
     [[ ! -f $stamp || -n $(find "$stamp" -mmin +10 2>/dev/null) ]]; then
    touch "$stamp"
    if [[ $(git -C "$FORGE" branch --show-current) == dev && -z $(git -C "$FORGE" status --porcelain) ]]; then
      before=$(git -C "$FORGE" rev-parse HEAD)
      perl -e 'alarm shift; exec @ARGV' 5 git -C "$FORGE" fetch -q origin dev 2>/dev/null
      if git -C "$FORGE" merge -q --ff-only origin/dev 2>/dev/null; then
        after=$(git -C "$FORGE" rev-parse HEAD)
        if [[ $before != "$after" ]]; then
          "$FORGE/scripts/link.sh" >/dev/null 2>&1
          n=$(git -C "$FORGE" rev-list --count "$before..$after")
          echo "agent-forge updated: $n new commit(s) on dev are live from this session."
        fi
      fi
    fi
  fi

  keep_settings || echo "agent-forge: settings.json could not be copied to ~/Backups/claude-settings."
  "$FORGE/scripts/doctor.sh"
}
main "$@"
exit $?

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
# The last 20 copies stay. Other files in that folder are left alone.
keep_settings() {
  local live="$CLAUDE/settings.json" dir="$HOME/Backups/claude-settings" copies new part=''
  "$FORGE/review/settings-guard" "$live" >/dev/null 2>&1 || return 0
  shopt -s nullglob
  copies=("$dir"/settings-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9].json)
  if (( ${#copies[@]} )) && cmp -s "$live" "${copies[${#copies[@]}-1]}"; then return 0; fi
  new="$dir/settings-$(date +%Y%m%d-%H%M%S).json"
  part=$(umask 077; mkdir -p "$dir" && mktemp "$dir/.settings.XXXXXX") && (umask 077; cp "$live" "$part") && mv "$part" "$new" ||
    { [[ -z $part ]] || rm -f "$part"; return 1; }
  copies+=("$new")
  while (( ${#copies[@]} > 20 )); do rm -f "${copies[0]}"; copies=("${copies[@]:1}"); done
}

linked() { "$FORGE/scripts/link.sh" --check >/dev/null 2>&1; }
settings() { "$FORGE/scripts/settings.sh" status 2>/dev/null; }

# update: fast-forwards the checkout, at most once in 10 minutes. Then it brings ~/.claude up to date with the checkout, also
# when somebody else has moved that. Status 1 when something in the checkout isn't live.
update() {
  local before n='' why
  [[ $(git -C "$FORGE" branch --show-current) == dev && -z $(git -C "$FORGE" status --porcelain) ]] || return 0
  if [[ $(git -C "$FORGE" config --get forge.autosync 2>/dev/null) == true ]] &&
     [[ ! -f $stamp || -n $(find "$stamp" -mmin +10 2>/dev/null) ]]; then
    touch "$stamp"
    before=$(git -C "$FORGE" rev-parse HEAD)
    perl -e 'alarm shift; exec @ARGV' 5 git -C "$FORGE" fetch -q origin dev 2>/dev/null
    git -C "$FORGE" merge -q --ff-only origin/dev 2>/dev/null
    n=$(git -C "$FORGE" rev-list --count "$before..HEAD")
    if [[ $n == 0 ]]; then n=''; fi
  fi
  if [[ -z $n ]] && linked && [[ $(settings) != unpushed ]]; then return 0; fi
  # Several sessions can start at once. When another one was faster, link.sh fails here although all is in place.
  if ! why=$("$FORGE/scripts/link.sh" 2>&1 >/dev/null); then
    if ! linked || [[ $(settings) != in-sync ]]; then
      echo "agent-forge: ${n:+$n new commit(s) came in on dev, but }not everything in the checkout is live: $why"
      return 1
    fi
    why=''
  fi
  if [[ -n $n ]]; then echo "agent-forge updated: $n new commit(s) on dev are live from this session.${why:+ $why}"
  else echo "agent-forge: ${why:-~/.claude was behind the checkout. It is up to date from this session.}"
  fi
}

# work: does all of it and prints what there is to say. Status 2 when something needs the owner.
work() {
  local rc=0
  # In a session that a command of another session started, home-guard still holds, and none of this could be written.
  if [[ -w $CLAUDE/settings.json ]]; then
    update || rc=2
    keep_settings || { echo "agent-forge: settings.json could not be copied to ~/Backups/claude-settings."; rc=2; }
  elif [[ -e $CLAUDE/settings.json && -w $CLAUDE/hooks ]]; then   # doctor.sh names a file that is gone
    echo "agent-forge: nothing was updated, because $CLAUDE/settings.json is locked. In your own terminal, chflags nouchg $CLAUDE/settings.json && chmod u+w $CLAUDE/settings.json undoes that."
    rc=2
  fi
  "$FORGE/scripts/doctor.sh" 2>&1 || rc=2
  return "$rc"
}

# Everything runs inside main, so bash has read the whole file before a merge replaces it.
main() {
  local said rc=0
  [[ -t 0 ]] || cat >/dev/null   # the hook's JSON input is not needed
  said=$(work) || rc=2
  [[ -n $said ]] || return "$rc"
  # After status 2 Claude Code shows the owner stderr, and after status 0 systemMessage. Claude reads additionalContext after both,
  # and never stderr. https://code.claude.com/docs/en/hooks#exit-code-output
  (( rc == 0 )) || printf '%s\n' "$said" >&2
  jq -n --arg said "$said" --argjson rc "$rc" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $said}}
    + if $rc == 0 then {systemMessage: $said} else {} end'
  return "$rc"
}
main "$@"
exit $?

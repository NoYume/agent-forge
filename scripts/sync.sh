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
  # A damaged settings-guard can take every file, also an empty one. doctor.sh reports that.
  ! "$FORGE/review/settings-guard" /dev/null >/dev/null 2>&1 || return 0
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

# pulls: whether starts bring in new commits at all: a clean checkout on dev, with updating switched on.
pulls() {
  [[ $(git -C "$FORGE" branch --show-current) == dev && -z $(git -C "$FORGE" status --porcelain) ]] &&
    [[ $(git -C "$FORGE" config --get forge.autosync 2>/dev/null) == true ]]
}

# pull: fast-forwards the checkout, at most once in 10 minutes. Sets n to the number of new commits. Status 1 when it
# couldn't, with the reason on stdout.
pull() {
  local before why
  pulls || return 0
  [[ ! -f $stamp || -n $(find "$stamp" -mmin +10 2>/dev/null) ]] || return 0
  before=$(git -C "$FORGE" rev-parse HEAD)
  # What git says goes into the stamp and not through a pipe, which a process that git leaves behind could hold open. Another
  # session can fetch and merge at the same moment, and that is no failure.
  if ! LC_ALL=C perl -e 'alarm shift; exec @ARGV' 5 git -C "$FORGE" fetch -q origin dev 2>"$stamp" && ! grep -q 'cannot lock ref' "$stamp"; then
    why=$(cat "$stamp"); echo "agent-forge: GitHub couldn't be asked for new commits on dev: ${why:-no answer within 5 seconds}"
    return 1
  fi
  if ! why=$(git -C "$FORGE" merge -q --ff-only origin/dev 2>&1) && sleep 1 && ! git -C "$FORGE" merge-base --is-ancestor origin/dev HEAD; then
    echo "agent-forge: the new commits on dev can't be brought in: $(grep -v '^hint:' <<<"$why")"
    return 1
  fi
  n=$(git -C "$FORGE" rev-list --count "$before..HEAD")
  if [[ $n == 0 ]]; then n=''; fi
}

# committed: whether scripts/ and settings/ are as on dev, and the commit's guards too. Another branch and a change that isn't
# committed don't reach ~/.claude from here. link.sh leaves out a guard with uncommitted changes itself.
committed() {
  [[ -z $(git -C "$FORGE" diff --name-only dev -- scripts settings 2>&1
          git -C "$FORGE" diff --name-only dev HEAD -- review/git-guard.sh review/home-guard review/home-guard.sb review/refs-guard 2>&1) ]]
}

# update: pulls, and brings ~/.claude up to date with the checkout, also when somebody else has moved that or a copy is damaged.
# Status 1 when something isn't live, and when a file was moved aside, because it can hold what the owner wrote.
update() {
  local n='' why moved rc=0
  pull || rc=1
  if ! committed; then return "$rc"; fi   # doctor.sh names the branch and the changes
  if [[ -z $n ]] && linked && [[ $(settings) != unpushed ]]; then return "$rc"; fi
  # Several sessions can start at once. When another one was faster, link.sh fails here although all is in place.
  if ! why=$("$FORGE/scripts/link.sh" 2>&1 >/dev/null); then
    if ! linked || [[ $(settings) != in-sync ]]; then
      echo "agent-forge: ${n:+$n new commit(s) came in on dev, but }not everything in the checkout is live: $why"
      return 1
    fi
  fi
  # All is in place, so of link.sh's words only those on a changed copy, a moved file and a restart count, and no warning of a tool.
  moved=$(grep '^moved aside: ' <<<"$why")
  why=$(grep -e 'had been changed there' -e 'Restart the sessions' <<<"$why")
  if [[ -n $n ]]; then echo "agent-forge updated: $n new commit(s) on dev are live from this session.${why:+ $why}"
  else echo "agent-forge: ${why:-~/.claude was behind the checkout. It is up to date from this session.}"
  fi
  if [[ -n $moved ]]; then
    echo "These files were in the way of agent-forge's, so nothing reads them any more. Look whether you need what they say:"$'\n'"$moved"
    rc=1
  fi
  return "$rc"
}

# work: does all of it and prints what there is to say. Status 2 when something needs the owner.
work() {
  local out rc=0
  # In a session that a command of another session started, home-guard still holds, and none of this could be written.
  if [[ -w $CLAUDE/settings.json ]]; then
    update || rc=2
    keep_settings || { echo "agent-forge: settings.json could not be copied to ~/Backups/claude-settings."; rc=2; }
    # For a while, until the owner decides what the guard does with a command that is too long for it. The script says more.
    [[ ! -e $FORGE/review/long-commands ]] || out=$("$FORGE/review/long-commands" collect 2>&1) || echo "agent-forge: the history of long commands could not be written: $(tail -n 1 <<<"$out")"
  elif [[ -e $CLAUDE/settings.json && -w $CLAUDE/hooks ]]; then   # doctor.sh names a file that is gone
    echo "agent-forge: nothing was updated, because $CLAUDE/settings.json is locked. In your own terminal, chflags nouchg $CLAUDE/settings.json && chmod u+w $CLAUDE/settings.json undoes that."
    rc=2
  elif pulls && [[ -n $(find "$stamp" -mmin +1440 2>/dev/null) ]]; then
    echo "agent-forge: no session start has asked GitHub for new commits on dev for a day or longer. A command of another session started this one, perhaps through tmux, so it can't write $CLAUDE/settings.json and hooks/. Start a session in a terminal of your own."
    rc=2
  fi
  # What it says on stdout is shown too, and isn't a problem. After status 0 its stderr holds at most a warning of a tool.
  { out=$("$FORGE/scripts/doctor.sh" 2>&1 >&3) || { echo "$out"; rc=2; }; } 3>&1
  return "$rc"
}

# Everything runs inside main, so bash has read the whole file before a merge replaces it.
main() {
  local said rc=0
  unset GIT_CONFIG_COUNT         # review/refs-guard is on in here too, and a broken one would keep its own repair away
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

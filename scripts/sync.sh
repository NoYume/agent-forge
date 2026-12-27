#!/usr/bin/env bash
# SessionStart hook. Brings the live checkout up to date with origin/dev, says when the lint
# loop's routine is due, then runs doctor.
# It only fast-forwards: no commit, rebase or reset. Updating is off until the checkout has
#   git config forge.autosync true
# which is set once GitHub enforces the rulesets on dev, because whatever is on origin/dev
# becomes the rules and hooks of every session.
set -uo pipefail

FORGE=${FORGE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)}
CLAUDE=${CLAUDE_DIR:-$HOME/.claude}
stamp="$CLAUDE/.forge-sync-stamp"

# Everything runs inside main, so bash has read the whole file before a merge replaces it.
main() {
  [[ -t 0 ]] || cat >/dev/null   # the hook's JSON input is not needed

  if [[ $(git -C "$FORGE" config --get forge.autosync 2>/dev/null) == true ]] &&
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

  "$FORGE/scripts/lint-loop-due.sh"
  "$FORGE/scripts/doctor.sh"
}
main "$@"
exit $?

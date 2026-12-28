#!/usr/bin/env bash
# SessionStart hook. Prints one line in a session in agent-forge when the lint loop's routine is due, or when that can't be
# found out. It is due when ten or more PRs were merged into dev after the PR in the line above the table,
# or when the last round is more than 50 days old. It has a hook of its own, because a session gets no
# output from sync.sh's hook when doctor.sh ends with 2. It runs at every session start, so it always ends
# with 0 and waits at most 5 seconds for GitHub. FORGE_DIR picks the checkout.
set -uo pipefail

FORGE=${FORGE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)}
# A session in agent-forge or in one of its worktrees shares the live checkout's .git.
[[ $(git rev-parse --git-common-dir 2>/dev/null) -ef $FORGE/.git ]] || exit 0

table=evals/lint-loop/agent-forge.md
say() { echo "lint loop: $1"; exit 0; }
due() { say "$1, so the routine is due. Give evals/lint-loop/README.md to a background agent."; }
unknown() { say "couldn't find out whether the routine is due: $1"; }
bad_line() { unknown "can't read the line 'Read up to PR #...' in $table"; }

[[ -f $FORGE/$table ]] || unknown "$table is missing"
command -v jq >/dev/null || unknown "jq is missing"
stamp='[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z'
form="^Read up to PR #([0-9]+), merged ($stamp)\. Last round: ([0-9]{4}-[0-9]{2}-[0-9]{2})\.\$"
[[ $(grep -m1 '^Read up to PR #' "$FORGE/$table") =~ $form ]] || bad_line
pr=${BASH_REMATCH[1]} since=${BASH_REMATCH[2]} round=${BASH_REMATCH[3]}
# The days since the last round. jq turns 30 February into 2 March, so each time has to come back as it was.
age=$(jq -n --arg since "$since" --arg round "${round}T00:00:00Z" '
  def seconds: . as $t | fromdateiso8601 | if todateiso8601 == $t then . else error("no such time") end;
  ($since | seconds) as $_ | (now - ($round | seconds)) / 86400 | floor' 2>/dev/null) || bad_line
(( age <= 50 )) || due "the last round was $age days ago"

command -v gh >/dev/null || unknown "gh is missing"
tmp=$(mktemp -d) || unknown "mktemp failed"
trap 'rm -rf "$tmp"' EXIT
# gh is a Go program, which SIGALRM doesn't end, so a parent kills it after 5 seconds and ends with 142.
# gh writes to files, because a process that it leaves behind would hold a pipe open past the limit.
perl -e 'my $pid = fork // exit 127; if (!$pid) { exec @ARGV; exit 127 }
  $SIG{ALRM} = sub { kill "KILL", $pid; waitpid $pid, 0; exit 142 };
  alarm 5; waitpid $pid, 0; exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' \
  gh pr list --base dev --state merged --limit 100 --json number,mergedAt </dev/null >"$tmp/prs" 2>"$tmp/err"
status=$?
(( status != 142 )) || unknown "GitHub gave no answer within 5 seconds"
if (( status != 0 )); then
  reason=$(head -n 1 "$tmp/err")
  unknown "${reason:-gh pr list ended with status $status}"
fi
count=$(jq -s --arg since "$since" --arg stamp "^$stamp\$" '
  if length == 1 and (.[0] | type == "array" and all(.[]; .mergedAt | type == "string" and test($stamp)))
  then [.[0][] | select(.mergedAt > $since)] | length
  else error("not a list of merged PRs") end' "$tmp/prs" 2>/dev/null)
[[ $count =~ ^[0-9]+$ ]] || unknown "can't read the list of merged PRs from gh"
(( count < 10 )) || due "$count PRs were merged into dev since #$pr"
exit 0

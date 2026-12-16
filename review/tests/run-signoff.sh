#!/usr/bin/env bash
# Tests for review/signoff-agent-pr. Nothing here talks to GitHub or needs a fingerprint: gh and
# swift are the stubs in signoff-cases/bin, and the Touch ID helper is signoff-cases/touchid.
# SIGNOFF picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
script=${SIGNOFF:-$here/../signoff-agent-pr}
stub=$here/signoff-cases/bin
fake=$here/signoff-cases/touchid
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unset STUB_FAIL FAKE_RC FAKE_MOVE SIGNOFF_TOUCHID

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
check_not() { local name=$1; shift; n=$((n + 1)); if "$@" >/dev/null 2>&1; then bad "$name"; fi; }
want_rc() { n=$((n + 1)); (( rc == $3 )) || bad "$1: exit $rc, want $3  $(head -c 300 "$2/err" 2>/dev/null | tr '\n' ' ')"; }

head1=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
# A world: o/r, PR 12 open at head1, no comments yet.
new_world() {
  local c; c=$(mktemp -d "$tmp/case.XXXXXX")
  printf 'o/r' >"$c/repo.txt"
  jq -n --arg h "$head1" '{number: 12, title: "Add the thing", state: "OPEN", headRefOid: $h}' >"$c/pr.json"
  : >"$c/log"
  printf '%s' "$c"
}
# so <case> [VAR=value ...] -- <args>: run the script. Output goes to <case>/out and <case>/err.
so() {
  local c=$1; shift; local envs=()
  while [[ $1 != -- ]]; do envs+=("$1"); shift; done
  shift; rc=0
  env PATH="$stub:$PATH" STUB_DIR="$c" SIGNOFF_TOUCHID="$fake" ${envs[@]+"${envs[@]}"} "$script" "$@" >"$c/out" 2>"$c/err" || rc=$?
}
logged() { grep -Fxq -- "$2" "$1/log"; }
labelled() { grep -q -- '--add-label' "$1/log"; }
helper_ran() { [[ -s $1/touchid.log ]]; }
# comment <case> <id> <login> <first line>: add a PR comment.
comment() {
  local f=$1/comments.json
  [[ -f $f ]] || echo '[]' >"$f"
  jq --argjson id "$2" --arg l "$3" --arg b "$4" '. + [{id: $id, user: {login: $l}, body: $b}]' "$f" >"$f.tmp" && mv "$f.tmp" "$f"
}
marker() { # marker <tier> <head> <reasons json>
  printf '<!-- agent-gate {"v":1,"mode":"report-only","tier":"%s","reasons":%s,"signoff":"needed","head":"%s"} -->\nGate report' "$1" "$3" "$2"
}
reasons='[{"code":"risky-path","detail":"review/git-guard.sh"},{"code":"size","detail":"120 files"}]'

# --- the helper approves: the label is added, the helper was asked for the reason, exit 0.
c=$(new_world)
comment "$c" 1 'github-actions[bot]' "$(marker flagged "$head1" "$reasons")"
so "$c" -- 12; want_rc "approved" "$c" 0
check "approved: the label is added" logged "$c" 'pr edit 12 --add-label approved'
check "approved: the helper gets the reason" grep -Fxq 'Sign off PR #12 in o/r' "$c/touchid.log"
check "approved: the repo is shown" grep -q 'o/r' "$c/out"
check "approved: the number is shown" grep -q '#12' "$c/out"
check "approved: the title is shown" grep -q 'Add the thing' "$c/out"
check "approved: the head is shown" grep -q "$head1" "$c/out"
check "approved: the reasons are shown" grep -q 'risky-path.*review/git-guard.sh' "$c/out"
check "approved: every reason is shown" grep -q 'size.*120 files' "$c/out"
check "approved: nothing on stderr" test ! -s "$c/err"

# --- the helper refuses: no label, exit 1.
c=$(new_world)
so "$c" FAKE_RC=1 -- 12; want_rc "refused" "$c" 1
check_not "refused: no label" labelled "$c"
check "refused: the helper was asked" helper_ran "$c"

# --- no Touch ID: no label, exit 2, and the user is told to add the label on GitHub.
c=$(new_world)
so "$c" FAKE_RC=2 -- 12; want_rc "no touch id" "$c" 2
check_not "no touch id: no label" labelled "$c"
check "no touch id: stderr names the label" grep -q 'approved' "$c/err"
check "no touch id: stderr names GitHub" grep -q 'GitHub' "$c/err"

# --- any other helper result is a refusal, a missing helper too.
for rc_h in 3 70 127 255; do
  c=$(new_world)
  so "$c" FAKE_RC=$rc_h -- 12; want_rc "helper exit $rc_h" "$c" 1
  check_not "helper exit $rc_h: no label" labelled "$c"
done
c=$(new_world)
so "$c" SIGNOFF_TOUCHID="$tmp/no-such-helper" -- 12; want_rc "missing helper" "$c" 1
check_not "missing helper: no label" labelled "$c"

# --- the argument: digits or nothing. Anything else is refused before any gh call or helper run.
for arg in '12; rm -rf x' 'abc' '-1' '1x' '1.5' ' 12' '12 ' '$(id)' '12
13' '--help' '0x10'; do
  c=$(new_world)
  so "$c" -- "$arg"; want_rc "argument [$arg]" "$c" 1
  check "argument [$arg]: gh was never called" test ! -s "$c/log"
  check "argument [$arg]: the helper was never run" test ! -e "$c/touchid.log"
  check "argument [$arg]: stderr says why" test -s "$c/err"
done
c=$(new_world)
so "$c" -- 12 13; want_rc "two arguments" "$c" 1
check "two arguments: gh was never called" test ! -s "$c/log"
check "two arguments: the helper was never run" test ! -e "$c/touchid.log"
so "$c" -- 12 'x'; want_rc "a number and a word" "$c" 1
check "a number and a word: gh was never called" test ! -s "$c/log"

# --- no argument, and an empty one: the number comes from gh pr view.
c=$(new_world)
jq '.number = 34' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
so "$c" --; want_rc "no argument" "$c" 0
check "no argument: the PR is read without a number" grep -q '^pr view --json' "$c/log"
check "no argument: the label goes on that PR" logged "$c" 'pr edit 34 --add-label approved'
check "no argument: the reason names that PR" grep -Fxq 'Sign off PR #34 in o/r' "$c/touchid.log"
c=$(new_world)
jq '.number = 34' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
so "$c" -- ''; want_rc "empty argument" "$c" 0
check "empty argument: the label goes on that PR" logged "$c" 'pr edit 34 --add-label approved'

# --- a PR that isn't open: refused, helper not asked, no label.
for state in CLOSED MERGED DRAFT ''; do
  c=$(new_world)
  jq --arg s "$state" '.state = $s' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
  so "$c" -- 12; want_rc "state [$state]" "$c" 1
  check_not "state [$state]: no label" labelled "$c"
  check "state [$state]: the helper was never run" test ! -e "$c/touchid.log"
  check "state [$state]: stderr says it is not open" grep -qi 'not open' "$c/err"
done

# --- the head moves while the fingerprint is being given: no label.
c=$(new_world)
so "$c" FAKE_MOVE=1 -- 12; want_rc "head moved" "$c" 1
check_not "head moved: no label" labelled "$c"
check "head moved: the helper was asked" helper_ran "$c"
check "head moved: stderr says so" grep -qi 'head' "$c/err"
check "head moved: the head is read again after the helper" test "$(grep -c '^pr view' "$c/log")" -eq 2

# --- no gate comment: said so, and the sign-off goes on.
c=$(new_world)
so "$c" -- 12; want_rc "no gate comment" "$c" 0
check "no gate comment: said so" grep -qi 'no gate comment' "$c/out"
check "no gate comment: the label is added" logged "$c" 'pr edit 12 --add-label approved'

# --- which comment counts: the gate's newest by the bot. A person's copy of the marker, the digest
# comment and an unreadable marker are not it.
c=$(new_world)
comment "$c" 1 'github-actions[bot]' "$(marker flagged "$head1" '[{"code":"old-reason","detail":"x"}]')"
comment "$c" 2 'github-actions[bot]' "$(marker flagged "$head1" '[{"code":"new-reason","detail":"y"}]')"
comment "$c" 3 'someone' "$(marker auto "$head1" '[{"code":"faked","detail":"z"}]')"
comment "$c" 4 'github-actions[bot]' '<!-- agent-gate-digest -->
digest'
so "$c" -- 12; want_rc "which comment" "$c" 0
check "which comment: the newest gate comment is used" grep -q 'new-reason' "$c/out"
check_not "which comment: an older one is not" grep -q 'old-reason' "$c/out"
check_not "which comment: a person's is not" grep -q 'faked' "$c/out"
c=$(new_world)
comment "$c" 1 'github-actions[bot]' '<!-- agent-gate {not json} -->'
so "$c" -- 12; want_rc "unreadable marker" "$c" 0
check "unreadable marker: said so" grep -qi 'unreadable' "$c/out"
c=$(new_world)
comment "$c" 1 'github-actions[bot]' "$(marker flagged "$head1" '[]')"
so "$c" -- 12; want_rc "no reasons" "$c" 0
check "no reasons: tier shown" grep -q 'flagged' "$c/out"

# --- a gate comment about another commit is said to be.
c=$(new_world)
comment "$c" 1 'github-actions[bot]' "$(marker flagged bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb "$reasons")"
so "$c" -- 12; want_rc "old gate comment" "$c" 0
check "old gate comment: said so" grep -qi 'other commit\|older commit\|another commit' "$c/out"
c=$(new_world)
comment "$c" 1 'github-actions[bot]' "$(marker flagged "$head1" "$reasons")"
so "$c" -- 12
check_not "current gate comment: no such note" grep -qi 'other commit\|older commit\|another commit' "$c/out"

# --- text from the PR can't change the screen: control characters in the title and the reasons go.
c=$(new_world)
jq '.title = "Hi\u001b[2J\u0007there"' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
comment "$c" 1 'github-actions[bot]' "$(marker flagged "$head1" '[{"code":"risky-path","detail":"a\u001b[31mred"}]')"
so "$c" -- 12; want_rc "control characters" "$c" 0
check_not "control characters: none on stdout" grep -q "$(printf '[\001-\010\013-\037]')" "$c/out"
check "control characters: the rest of the title is kept" grep -q 'there' "$c/out"

# --- a gh call that fails stops the run: exit 1, a message, no label, and no helper before the failure.
for call in 'repo view' 'pr view 12 --json number' 'issues/12/comments' 'pr view 12 --json headRefOid' 'pr edit'; do
  c=$(new_world)
  so "$c" STUB_FAIL="$call" -- 12; want_rc "failing [$call]" "$c" 1
  check "failing [$call]: stderr says something" test -s "$c/err"
  if [[ $call == 'pr edit' ]]; then
    check "failing [$call]: the label was tried" labelled "$c"
    check "failing [$call]: it does not say signed off" bash -c '! grep -qi "signed off" "$1"' _ "$c/out"
  else
    check_not "failing [$call]: no label" labelled "$c"
  fi
  case $call in
    'repo view'|'pr view 12 --json number'|'issues/12/comments')
      check "failing [$call]: the helper was never run" test ! -e "$c/touchid.log" ;;
  esac
done
c=$(new_world)
rm "$c/repo.txt"
so "$c" -- 12; want_rc "no repo" "$c" 1
check "no repo: gh was asked for the repo and nothing else" test "$(wc -l <"$c/log" | tr -d ' ')" -eq 1

# --- a PR that gh can't find, or an answer that isn't a PR.
c=$(new_world)
so "$c" -- 99; want_rc "unknown PR" "$c" 1
check_not "unknown PR: no label" labelled "$c"
c=$(new_world)
echo '{"number": 12}' >"$c/pr.json"
so "$c" -- 12; want_rc "odd PR answer" "$c" 1
check_not "odd PR answer: no label" labelled "$c"
check "odd PR answer: the helper was never run" test ! -e "$c/touchid.log"

# --- the default helper is `swift <real folder of the script>/touchid.swift`, also through a link.
c=$(new_world)
mkdir "$c/links"; ln -s "$(cd "$(dirname "$script")" && pwd -P)/$(basename "$script")" "$c/links/signoff"
real=$(cd "$(dirname "$script")" && pwd -P)
rc=0; env PATH="$stub:$PATH" STUB_DIR="$c" "$c/links/signoff" 12 >"$c/out" 2>"$c/err" || rc=$?
want_rc "default helper" "$c" 0
check "default helper: swift runs the helper next to the script" grep -Fxq "$real/touchid.swift Sign off PR #12 in o/r" "$c/swift.log"
check "default helper: the label is added" logged "$c" 'pr edit 12 --add-label approved'
rc=0; env PATH="$stub:$PATH" STUB_DIR="$c" SIGNOFF_TOUCHID= "$script" 12 >"$c/out" 2>"$c/err" || rc=$?
want_rc "empty SIGNOFF_TOUCHID means the default" "$c" 0

echo "$((n - fail)) of $n signoff checks pass"
(( fail == 0 ))

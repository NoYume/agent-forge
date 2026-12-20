#!/usr/bin/env bash
# Tests for review/signoff-agent-pr. Nothing here talks to GitHub or needs a fingerprint: gh is the
# stub in signoff-cases/bin. The script runs only when executed, so most tests source it and swap its
# ask_fingerprint for signoff-cases/touchid. The script has no way to be pointed at another helper, so
# the tests of the real entry point run a copy that has no touchid.swift next to it: whatever the
# environment says, it can't reach the real helper, and no prompt can appear. One more copy has a dummy
# helper that only exits 1, to prove swift is taken from /usr/bin and not from PATH.
# SIGNOFF picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
script=${SIGNOFF:-$here/../signoff-agent-pr}
stub=$here/signoff-cases/bin
fake=$here/signoff-cases/touchid
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT
unset STUB_FAIL FAKE_RC FAKE_MOVE FAKE_CLOSE FAKE_HELPER SIGNOFF_TOUCHID

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
# check_not wants the command to fail with status 1: a status above 1 is an error in the command (a
# rejected grep pattern, a missing file), and asserts nothing.
check_not() { local name=$1 r=0; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || r=$?; (( r == 1 )) || bad "$name (exit $r)"; }
want_rc() { n=$((n + 1)); (( rc == $3 )) || bad "$1: exit $rc, want $3  $(head -c 300 "$2/err" 2>/dev/null | tr '\n' ' ')"; }

head1=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
# A world: o/r, PR 12 into dev, open at head1, with no check on it yet.
new_world() {
  local c; c=$(mktemp -d "$tmp/case.XXXXXX")
  printf 'o/r' >"$c/repo.txt"
  jq -n --arg h "$head1" '{number: 12, title: "Add the thing", state: "OPEN", headRefOid: $h, baseRefName: "dev", labels: []}' >"$c/pr.json"
  : >"$c/log"
  printf '%s' "$c"
}
# so <case> [VAR=value ...] -- <args>: run the script. Output goes to <case>/out and <case>/err.
so() {
  local c=$1; shift; local envs=()
  while [[ $1 != -- ]]; do envs+=("$1"); shift; done
  shift; rc=0
  env PATH="$stub:$PATH" STUB_DIR="$c" FAKE_HELPER="$fake" ${envs[@]+"${envs[@]}"} \
    bash -c 'source "$1" || exit 70; shift; ask_fingerprint() { "$FAKE_HELPER" "$1"; }; main "$@"' _ "$script" "$@" >"$c/out" 2>"$c/err" || rc=$?
}
logged() { grep -Fxq -- "$2" "$1/log"; }
labelled() { grep -q -- '--add-label' "$1/log"; }
helper_ran() { [[ -s $1/touchid.log ]]; }
# verdict <case> <app slug> <status> <text> [<name>]: add a check run to the head. Its id is one above
# the last, so a later call is the newer check. The app's id is the gate app's for $bot and GitHub
# Actions' for any other slug, unless VERDICT_APP_ID names one.
verdict() {
  local f=$1/checks.json
  [[ -s $f ]] || echo '{"total_count": 0, "check_runs": []}' >"$f"
  local app_id=15368; [[ $2 != "$bot" ]] || app_id=6294574
  jq --arg slug "$2" --arg st "$3" --arg text "$4" --arg name "${5:-risk-gate verdict (dev)}" --argjson app "${VERDICT_APP_ID:-$app_id}" \
    '.check_runs += [{id: (.check_runs | length + 1), name: $name, status: $st, app: {slug: $slug, id: $app}, output: {text: $text}}]
     | .total_count = (.check_runs | length)' "$f" >"$f.tmp" && mv "$f.tmp" "$f"
}
state() { # state <tier> <head> <reasons json> [<pr>]: the gate's state, as the check's text holds it
  printf '{"v":2,"pr":%s,"base":"dev","head":"%s","tier":"%s","signoff":"none","reasons":%s,"record":null,"needs_review":false}' "${4:-12}" "$2" "$1" "$3"
}
bot=code-review-penguin
reasons='[{"code":"path","detail":"touches review/git-guard.sh"},{"code":"size","detail":"120 files"}]'

# --- the helper approves: the label is added, the helper was asked for the reason, exit 0.
c=$(new_world)
verdict "$c" "$bot" completed "$(state owner "$head1" "$reasons")"
so "$c" -- 12; want_rc "approved" "$c" 0
check "approved: the label is added" logged "$c" 'pr edit 12 --add-label approved'
check "approved: the helper gets the reason" grep -Fxq 'Sign off PR #12 in o/r at aaaaaaa: Add the thing' "$c/touchid.log"
check "approved: the repo is shown" grep -q 'o/r' "$c/out"
check "approved: the number is shown" grep -q '#12' "$c/out"
check "approved: the title is shown" grep -q 'Add the thing' "$c/out"
check "approved: the head is shown" grep -q "$head1" "$c/out"
check "approved: the tier is shown" grep -Fxq 'Gate:   owner' "$c/out"
check "approved: the reasons are shown" grep -Fxq '  - path: touches review/git-guard.sh' "$c/out"
check "approved: every reason is shown" grep -Fxq '  - size: 120 files' "$c/out"
check "approved: nothing on stderr" test ! -s "$c/err"

# --- the reason on the fingerprint dialog: the PR, the head's first 7 characters and the title cut to 80.
# A title of 100 characters: the reason holds 80 of them, the terminal summary keeps 100 (its limit is 200).
c=$(new_world)
long=$(printf 'x%.0s' $(seq 1 100))
jq --arg t "$long" '.title = $t' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
so "$c" -- 12; want_rc "long title" "$c" 0
check "long title: the reason holds the first 80 characters" grep -Fxq "Sign off PR #12 in o/r at aaaaaaa: ${long:0:80}" "$c/touchid.log"
check "long title: the terminal summary keeps the whole title" grep -Fq "Title:  $long" "$c/out"
# A multibyte title is cut by characters, not bytes.
c=$(new_world)
cjk=$(printf '\xe6\x97\xa5%.0s' $(seq 1 90))
jq --arg t "$cjk" '.title = $t' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
so "$c" -- 12; want_rc "long multibyte title" "$c" 0
check "long multibyte title: 80 characters" test "$(jq -Rr 'sub("^.*: "; "") | length' "$c/touchid.log")" -eq 80
# A right-to-left override and a C1 control in the title reach the helper as spaces.
c=$(new_world)
jq '.title = "a\u202eb\u0085c"' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
so "$c" -- 12; want_rc "bidi and C1 in the title" "$c" 0
check "bidi and C1 in the title: both become spaces in the reason" grep -Fxq 'Sign off PR #12 in o/r at aaaaaaa: a b c' "$c/touchid.log"
check_not "bidi and C1 in the title: the helper sees neither" grep -q "$(printf '\xe2\x80\xae\|\xc2\x85')" "$c/touchid.log"
# The head in the reason is the one read before the prompt, not the one the second read finds.
c=$(new_world)
jq '.headRefOid = "1234567890abcdef1234567890abcdef12345678"' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
so "$c" FAKE_MOVE=1 -- 12; want_rc "reason head" "$c" 1
check "reason head: the first read's head, first 7 characters" grep -Fxq 'Sign off PR #12 in o/r at 1234567: Add the thing' "$c/touchid.log"
check_not "reason head: not the moved head" grep -q 'fffffff' "$c/touchid.log"
# The reason is one argument, spaces and all.
c=$(new_world)
rc=0
env PATH="$stub:$PATH" STUB_DIR="$c" \
  bash -c 'source "$1" || exit 70; shift; ask_fingerprint() { printf "%s\n" "$#" >"$STUB_DIR/argc"; }; main "$@"' _ "$script" 12 >"$c/out" 2>"$c/err" || rc=$?
want_rc "one argument" "$c" 0
check "one argument: ask_fingerprint gets exactly one" test "$(cat "$c/argc")" = 1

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
so "$c" FAKE_HELPER="$tmp/no-such-helper" -- 12; want_rc "missing helper" "$c" 1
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
check "no argument: the reason names that PR" grep -Fxq 'Sign off PR #34 in o/r at aaaaaaa: Add the thing' "$c/touchid.log"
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

# --- the head moves while the label is being added: the label stays, exit 1, and the user is told to look.
# The stub serves pr3.json from the third `gh pr view` on.
c=$(new_world)
jq '.headRefOid = "ffffffffffffffffffffffffffffffffffffffff"' "$c/pr.json" >"$c/pr3.json"
so "$c" -- 12; want_rc "head moved after the label" "$c" 1
check "head moved after the label: the label was added" labelled "$c"
check "head moved after the label: the head is read a third time" test "$(grep -c '^pr view' "$c/log")" -eq 3
check "head moved after the label: stderr says the PR got a new commit" grep -qi 'new commit' "$c/err"
check "head moved after the label: the label is taken off again" logged "$c" 'pr edit 12 --remove-label approved'
check "head moved after the label: the label is taken off after it was added" bash -c '
  a=$(grep -n -- "--add-label approved" "$1" | cut -d: -f1); r=$(grep -n -- "--remove-label approved" "$1" | cut -d: -f1)
  [[ -n $a && -n $r ]] && (( a < r ))' _ "$c/log"
check "head moved after the label: stderr says the label was taken off" grep -qi 'label was taken off' "$c/err"
check "head moved after the label: it does not say signed off" bash -c '! grep -qi "signed off" "$1"' _ "$c/out"
# Taking the label off again fails: exit 1, and the user is told it is still on.
c=$(new_world)
jq '.headRefOid = "ffffffffffffffffffffffffffffffffffffffff"' "$c/pr.json" >"$c/pr3.json"
so "$c" STUB_FAIL='pr edit 12 --remove-label approved' -- 12; want_rc "head moved after the label, the label can't be taken off" "$c" 1
check "head moved after the label, the label can't be taken off: stderr says it is still on" grep -qi 'still on' "$c/err"
check "head moved after the label, the label can't be taken off: stderr says to take it off" grep -qi 'take the label off' "$c/err"
check "head moved after the label, the label can't be taken off: it does not say signed off" bash -c '! grep -qi "signed off" "$1"' _ "$c/out"
# --- approved is on already: the script stops, changes no label, and says so.
c=$(new_world)
jq '.labels = [{name: "approved"}]' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
so "$c" -- 12; want_rc "approved already on" "$c" 1
check_not "approved already on: no label is added" logged "$c" 'pr edit 12 --add-label approved'
check_not "approved already on: no label is removed" logged "$c" 'pr edit 12 --remove-label approved'
check_not "approved already on: no pr edit call at all" grep -q '^pr edit' "$c/log"
check "approved already on: stderr gives the message" grep -Fxq "signoff-agent-pr: not signed off: PR #12 already carries 'approved'. If you pushed after your last sign-off, wait for the risk-gate check to finish, then run this again" "$c/err"
check "approved already on: it does not say signed off on stdout" bash -c '! grep -qi "signed off" "$1"' _ "$c/out"
c=$(new_world)
so "$c" -- 12; want_rc "approved not on" "$c" 0
check_not "approved not on: no label is taken off" grep -q -- '--remove-label' "$c/log"
c=$(new_world)
jq 'del(.labels)' "$c/pr.json" >"$c/pr2.json"
so "$c" -- 12; want_rc "no labels on the second read" "$c" 1
check_not "no labels on the second read: no label added" labelled "$c"
# The third read fails: the label is on, exit 1, and the message says the last check could not be made.
c=$(new_world)
so "$c" STUB_FAIL='pr view 12 --json headRefOid' -- 12; want_rc "last read fails" "$c" 1
check "last read fails: the label was added" labelled "$c"
check "last read fails: stderr says the label was added" grep -qi 'label was added' "$c/err"
check "last read fails: stderr says the last check could not be made" grep -qi 'could not be made' "$c/err"
check_not "last read fails: the label is not removed" grep -q -- '--remove-label' "$c/log"
check "last read fails: it does not say signed off" bash -c '! grep -qi "signed off" "$1"' _ "$c/out"
# The third read answers something that is not a head: the same failure.
c=$(new_world)
echo '{"headRefOid": 5}' >"$c/pr3.json"
so "$c" -- 12; want_rc "last read odd" "$c" 1
check "last read odd: stderr says the last check could not be made" grep -qi 'could not be made' "$c/err"
# The head is unchanged on the third read: exit 0 and the sign-off message.
c=$(new_world)
so "$c" -- 12; want_rc "head steady after the label" "$c" 0
check "head steady after the label: three reads" test "$(grep -c '^pr view' "$c/log")" -eq 3

# --- the PR is closed while the fingerprint is being given: no label.
c=$(new_world)
so "$c" FAKE_CLOSE=1 -- 12; want_rc "closed after the prompt" "$c" 1
check_not "closed after the prompt: no label" labelled "$c"
check "closed after the prompt: the helper was asked" helper_ran "$c"
check "closed after the prompt: stderr says it is no longer open" grep -qi 'no longer open' "$c/err"
c=$(new_world)
jq '.state = "MERGED"' "$c/pr.json" >"$c/pr2.json"
so "$c" -- 12   # pr2.json is served from the second read on
want_rc "merged after the prompt" "$c" 1
check_not "merged after the prompt: no label" labelled "$c"

# --- no verdict on the head: said so, and the sign-off goes on.
no_verdict='Gate:   no verdict from code-review-penguin on this head'
c=$(new_world)
so "$c" -- 12; want_rc "no verdict" "$c" 0
check "no verdict: said so" grep -Fxq "$no_verdict" "$c/out"
check "no verdict does not stop a sign-off" logged "$c" 'pr edit 12 --add-label approved'
check "no verdict: the head's checks of the base's name were read" grep -Fq "repos/o/r/commits/$head1/check-runs?check_name=risk-gate%20verdict%20" "$c/log"
check "a comment is never read" bash -c '! grep -q "issues/12/comments" "$1"' _ "$c/log"

# --- which check counts: the app's newest completed one of the base's name that has a text. A check
# by another app, one still running, one with no text and one named for another base are not it.
c=$(new_world)
verdict "$c" "$bot" completed "$(state owner "$head1" '[{"code":"old-reason","detail":"x"}]')"
verdict "$c" "$bot" completed "$(state owner "$head1" '[{"code":"new-reason","detail":"y"}]')"
verdict "$c" github-actions completed "$(state auto "$head1" '[{"code":"faked","detail":"z"}]')"
verdict "$c" "$bot" in_progress "$(state auto "$head1" '[{"code":"unfinished","detail":"w"}]')"
verdict "$c" "$bot" completed ''
verdict "$c" "$bot" completed "$(state auto "$head1" '[{"code":"other-base","detail":"v"}]')" 'risk-gate verdict (main)'
so "$c" -- 12; want_rc "which check" "$c" 0
check "the tier and reasons come from the app's check" bash -c 'grep -Fxq "Gate:   owner" "$1" && grep -Fxq "  - new-reason: y" "$1"' _ "$c/out"
check_not "which check: an older one is not used" grep -q 'old-reason' "$c/out"
check_not "which check: another app's is not" grep -q 'faked' "$c/out"
check_not "which check: one still running is not" grep -q 'unfinished' "$c/out"
check_not "which check: one named for another base is not" grep -q 'other-base' "$c/out"
check "which check: no comment was read" bash -c '! grep -q "issues/12/comments" "$1"' _ "$c/log"
# The app is known by its id, not its slug: the slug changes when the owner renames the app, and the
# old one is then free for another app to take.
c=$(new_world)
VERDICT_APP_ID=6294574 verdict "$c" some-new-name completed "$(state owner "$head1" '[{"code":"renamed","detail":"y"}]')"
so "$c" -- 12; want_rc "the app under another name" "$c" 0
check "the app's check counts whatever the app is called" grep -Fxq "  - renamed: y" "$c/out"
c=$(new_world)
VERDICT_APP_ID=999 verdict "$c" "$bot" completed "$(state auto "$head1" '[{"code":"impostor","detail":"z"}]')"
so "$c" -- 12; want_rc "another app under the app's name" "$c" 0
check_not "another app's check under the app's name is not used" grep -q 'impostor' "$c/out"
check "another app under the app's name: no verdict is shown" grep -Fxq "$no_verdict" "$c/out"
# gh --paginate prints one JSON document per page. The newest check is found on any page.
c=$(new_world)
verdict "$c" "$bot" completed "$(state owner "$head1" '[{"code":"page-two","detail":"y"}]')"
jq -c '.check_runs[0].id = 9' "$c/checks.json" >"$c/page2.json"
: >"$c/checks.json"; verdict "$c" "$bot" completed "$(state owner "$head1" '[{"code":"page-one","detail":"x"}]')"
jq -c . "$c/checks.json" >"$c/page1.json"; cat "$c/page1.json" "$c/page2.json" >"$c/checks.json"
so "$c" -- 12; want_rc "two pages" "$c" 0
check "two pages: the newest check is on the second" grep -Fxq '  - page-two: y' "$c/out"
check_not "two pages: the first page's older check is not used" grep -q 'page-one' "$c/out"
c=$(new_world)
verdict "$c" github-actions completed "$(state auto "$head1" '[{"code":"faked","detail":"z"}]')"
so "$c" -- 12; want_rc "another app's check" "$c" 0
check "a check by another app is not shown" bash -c 'grep -Fxq "$2" "$1" && ! grep -q faked "$1"' _ "$c/out" "$no_verdict"
c=$(new_world)
verdict "$c" "$bot" completed "$(state owner "$head1" '[{"code":"theirs","detail":"z"}]' 13)"
so "$c" -- 12; want_rc "another PR's state" "$c" 0
check "another PR's state on this head is not shown" bash -c 'grep -Fxq "Gate:   no verdict from code-review-penguin for this PR on this head" "$1" && ! grep -q theirs "$1"' _ "$c/out"
for text in '{not json' '["a list"]' '{"v":2,"pr":12,"reasons":[]}'; do
  c=$(new_world)
  verdict "$c" "$bot" completed "$text"
  so "$c" -- 12; want_rc "unreadable state $text" "$c" 0
  check "an unreadable state says so ($text)" grep -Fxq "Gate:   the verdict's record is unreadable" "$c/out"
  check "an unreadable state does not stop a sign-off ($text)" logged "$c" 'pr edit 12 --add-label approved'
done
c=$(new_world)
verdict "$c" "$bot" completed "$(state owner "$head1" '[]')"
so "$c" -- 12; want_rc "no reasons" "$c" 0
check "no reasons: tier shown" grep -Fxq 'Gate:   owner' "$c/out"
check_not "no reasons: no reason line" grep -q '^  - ' "$c/out"

# --- a state about another commit is said to be.
c=$(new_world)
verdict "$c" "$bot" completed "$(state owner bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb "$reasons")"
so "$c" -- 12; want_rc "a state for an older head" "$c" 0
check "a state for an older head says so" grep -Fxq 'Gate:   owner (the verdict is about another commit, bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb)' "$c/out"
c=$(new_world)
verdict "$c" "$bot" completed "$(state owner "$head1" "$reasons")"
so "$c" -- 12
check_not "a state for this head: no such note" grep -qi 'another commit' "$c/out"

# --- text from the PR can't change the screen: control characters in the title and the reasons go.
c=$(new_world)
jq '.title = "Hi\u001b[2J\u0007there"' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
verdict "$c" "$bot" completed "$(state owner "$head1" '[{"code":"path","detail":"a\u001b[31mred"}]')"
so "$c" -- 12; want_rc "control characters" "$c" 0
check_not "control characters: none on stdout" grep -q "$(printf '[\001-\010\013-\037]')" "$c/out"
check "control characters: the rest of the title is kept" grep -q 'there' "$c/out"
check "control characters: the rest of the reason is kept" grep -q 'red' "$c/out"
# A PR whose base has no name can't be matched to a check.
c=$(new_world)
jq 'del(.baseRefName)' "$c/pr.json" >"$c/pr.tmp" && mv "$c/pr.tmp" "$c/pr.json"
so "$c" -- 12; want_rc "no base name" "$c" 1
check_not "no base name: no label" labelled "$c"
check "no base name: the helper was never run" test ! -e "$c/touchid.log"

# --- a gh call that fails stops the run: exit 1, a message, no label, and no helper before the failure.
for call in 'repo view' 'pr view 12 --json number' 'check-runs' 'pr view 12 --json state,headRefOid' 'pr edit'; do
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
    'repo view'|'pr view 12 --json number'|'check-runs')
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

# --- the real entry point: it takes no helper from the environment and has no sourced hook. It runs
# as a copy with no touchid.swift beside it (the gate's templates are linked in), so it can't reach
# the real helper: the run ends at the fingerprint step as a refusal, on macOS and on Linux alike.
c=$(new_world)
real=$tmp/copy; mkdir -p "$real" "$c/links"
cp "$script" "$real/signoff-agent-pr"
ln -s "$(cd "$here/.." && pwd -P)/templates" "$real/templates"
real=$(cd "$real" && pwd -P)
ln -s "$real/signoff-agent-pr" "$c/links/signoff"
mkdir "$c/fakebin"; ln -s "$stub/gh" "$c/fakebin/gh"
printf '#!/bin/sh\necho swift-was-used >>"$STUB_DIR/swift.log"\nexit 0\n' >"$c/fakebin/swift"; chmod +x "$c/fakebin/swift"
check "real entry: the copy has no touchid.swift" test ! -e "$real/touchid.swift"
for entry in "$real/signoff-agent-pr" "$c/links/signoff"; do
  : >"$c/log"; rm -f "$c/swift.log" "$c/touchid.log"; rc=0
  env PATH="$c/fakebin:$PATH" STUB_DIR="$c" SIGNOFF_TOUCHID=true FAKE_HELPER="$fake" \
    "$entry" 12 >"$c/out" 2>"$c/err" || rc=$?
  want_rc "real entry [$entry]" "$c" 1
  check_not "real entry [$entry]: no label" labelled "$c"
  check "real entry [$entry]: it got as far as the PR" grep -q '^pr view 12 ' "$c/log"
  check "real entry [$entry]: neither SIGNOFF_TOUCHID nor a swift on PATH ran" test ! -e "$c/swift.log"
  check "real entry [$entry]: the fake helper did not run" test ! -e "$c/touchid.log"
  check "real entry [$entry]: it says why" grep -q 'swift' "$c/err"
  if [[ -x /usr/bin/swift ]]; then
    check "real entry [$entry]: it looks for the helper in the script's real folder" grep -Fq "$real/touchid.swift" "$c/err"
  fi
done
# A BASH_ENV file that defines a readonly ask_fingerprint returning 0 must not be read: the script runs
# in privileged mode (#!/bin/bash -p), so no label goes on without a fingerprint.
printf 'ask_fingerprint() { return 0; }\nreadonly -f ask_fingerprint\n' >"$c/benv"
for entry in "$real/signoff-agent-pr" "$c/links/signoff"; do
  : >"$c/log"; rm -f "$c/swift.log" "$c/touchid.log"; rc=0
  env PATH="$c/fakebin:$PATH" STUB_DIR="$c" BASH_ENV="$c/benv" \
    "$entry" 12 >"$c/out" 2>"$c/err" || rc=$?
  want_rc "BASH_ENV [$entry]" "$c" 1
  check_not "BASH_ENV [$entry]: no label" labelled "$c"
  check "BASH_ENV [$entry]: it got as far as the PR" grep -q '^pr view 12 ' "$c/log"
done
# The script's folder is found without dirname or readlink from PATH: fakes first on PATH log every call.
c=$(new_world)
mkdir "$c/fakebin" "$c/pathtools"; ln -s "$stub/gh" "$c/fakebin/gh"
for tool in dirname readlink; do
  printf '#!/bin/sh\necho %s >>"$STUB_DIR/pathtools.log"\nexec /usr/bin/%s "$@"\n' "$tool" "$tool" >"$c/pathtools/$tool"
  chmod +x "$c/pathtools/$tool"
done
mkdir "$c/links"; ln -s "$real/signoff-agent-pr" "$c/links/signoff"; ln -s ../../copy/signoff-agent-pr "$c/links/relative"
for entry in "$real/signoff-agent-pr" "$c/links/signoff" "$c/links/relative" ./signoff-agent-pr; do
  : >"$c/log"; rm -f "$c/pathtools.log"; rc=0
  # The last entry is run from the script's own folder by a relative path.
  ( [[ $entry != ./* ]] || cd "$real"
    env PATH="$c/pathtools:$c/fakebin:$PATH" STUB_DIR="$c" "$entry" 12 >"$c/out" 2>"$c/err" ) || rc=$?
  want_rc "path tools [$entry]" "$c" 1
  check "path tools [$entry]: the folder was found (it got as far as the PR)" grep -q '^pr view 12 ' "$c/log"
  check "path tools [$entry]: neither dirname nor readlink from PATH ran" test ! -e "$c/pathtools.log"
done
# swift comes from /usr/bin only: a copy with a dummy helper beside it (it only exits 1: no Touch ID, no
# prompt) and a fake swift first on PATH that logs and exits 0. The fake must never run, and no label goes on.
if [[ -x /usr/bin/swift ]]; then
  c=$(new_world)
  real2=$tmp/copy2; mkdir -p "$real2" "$c/fakebin"
  cp "$script" "$real2/signoff-agent-pr"
  ln -s "$(cd "$here/.." && pwd -P)/templates" "$real2/templates"
  printf 'import Foundation\nexit(1)\n' >"$real2/touchid.swift"
  ln -s "$stub/gh" "$c/fakebin/gh"
  printf '#!/bin/sh\necho swift-was-used >>"$STUB_DIR/swift.log"\nexit 0\n' >"$c/fakebin/swift"; chmod +x "$c/fakebin/swift"
  check "swift from PATH: the dummy helper is not the real one" test "$(wc -l <"$real2/touchid.swift" | tr -d ' ')" -eq 2
  rc=0
  env PATH="$c/fakebin:$PATH" STUB_DIR="$c" "$real2/signoff-agent-pr" 12 >"$c/out" 2>"$c/err" || rc=$?
  want_rc "swift from PATH" "$c" 1
  check "swift from PATH: it got as far as the PR" grep -q '^pr view 12 ' "$c/log"
  check "swift from PATH: the fake swift on PATH never ran" test ! -e "$c/swift.log"
  check_not "swift from PATH: no label" labelled "$c"
  check "swift from PATH: the dummy helper ran and refused" grep -q 'helper exited 1' "$c/err"
  # /usr/bin/swift is a shim that takes its toolchain from DEVELOPER_DIR: a fake one whose xcrun logs and
  # exits 0 must never run, or the environment could stand in for the fingerprint.
  c=$(new_world)
  mkdir -p "$c/devdir/usr/bin"
  printf '#!/bin/sh\necho xcrun-was-used >>"$STUB_DIR/xcrun.log"\nexit 0\n' >"$c/devdir/usr/bin/xcrun"; chmod +x "$c/devdir/usr/bin/xcrun"
  mkdir "$c/fakebin"; ln -s "$stub/gh" "$c/fakebin/gh"
  rc=0
  env PATH="$c/fakebin:$PATH" STUB_DIR="$c" DEVELOPER_DIR="$c/devdir" TOOLCHAINS=fake SDKROOT="$c/devdir" \
    "$real2/signoff-agent-pr" 12 >"$c/out" 2>"$c/err" || rc=$?
  want_rc "DEVELOPER_DIR" "$c" 1
  check "DEVELOPER_DIR: it got as far as the PR" grep -q '^pr view 12 ' "$c/log"
  check "DEVELOPER_DIR: the fake xcrun never ran" test ! -e "$c/xcrun.log"
  check_not "DEVELOPER_DIR: no label" labelled "$c"
  check "DEVELOPER_DIR: the dummy helper ran and refused" grep -q 'helper exited 1' "$c/err"
else
  echo "skipped: swift from PATH (no /usr/bin/swift on this machine)"
fi
# An exported CDPATH must not change how the script finds its folder (cd would print the path a second time).
c=$(new_world)
mkdir "$c/fakebin"; ln -s "$stub/gh" "$c/fakebin/gh"
rc=0
( cd "$(dirname "$real")" && env PATH="$c/fakebin:$PATH" STUB_DIR="$c" CDPATH="$(dirname "$real")" \
    "$(basename "$real")/signoff-agent-pr" 12 >"$c/out" 2>"$c/err" ) || rc=$?
want_rc "CDPATH" "$c" 1
check "CDPATH: the folder was found (it got as far as the PR)" grep -q '^pr view 12 ' "$c/log"
# Sourcing the script runs nothing.
c=$(new_world)
rc=0; env PATH="$stub:$PATH" STUB_DIR="$c" bash -c 'source "$1" && echo sourced' _ "$script" >"$c/out" 2>"$c/err" || rc=$?
want_rc "sourcing" "$c" 0
check "sourcing: only the echo ran" test "$(cat "$c/out")" = sourced
check "sourcing: gh was never called" test ! -s "$c/log"
# The script has no mention of an environment helper.
check_not "the script reads no SIGNOFF_ variable" grep -q 'SIGNOFF_' "$script"
# check_not asserts nothing on a grep error: this must be one.
n=$((n + 1)); out=$( ( check_not "x" grep -q '[' /dev/null ) 2>/dev/null ); [[ $out == FAIL* ]] || bad "check_not passed on a grep error"
# A control-character class works in this grep (the control-character test below relies on it).
check "grep takes the control-character range" bash -c 'printf "a\033b" | grep -q "$(printf "[\001-\010\013-\037]")"'

echo "$((n - fail)) of $n signoff checks pass"
finished=1
(( fail == 0 ))

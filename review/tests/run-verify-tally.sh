#!/usr/bin/env bash
# Tests for review/verify-tally. Nothing here talks to GitHub: gh is the stub in verify-tally-cases/bin,
# which serves the PRs, comments, reactions and checks that each case writes. Every date is counted back
# from today. TALLY picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
script=${TALLY:-$here/../verify-tally}
stub=$here/verify-tally-cases/bin
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT
unset STUB_FAIL STUB_SAYS STUB_HALF STUB_NO_COMMIT STUB_NO_COMMIT_SAYS STUB_NO_CHECKS_OF STUB_EDITS

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
# check_not wants the command to fail with status 1: a status above 1 is an error in the command.
check_not() { local name=$1 r=0; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || r=$?; (( r == 1 )) || bad "$name (exit $r)"; }
want_rc() { n=$((n + 1)); (( rc == $2 )) || bad "$1: exit $rc, want $2  $(head -c 300 "$d/err" 2>/dev/null | tr '\n' ' ')"; }
# has <name> <file> <line>: the file holds exactly that line.
has() { check "$1" grep -qxF -- "$3" "$2"; }
# row <name> <file> <pr> <line>: the PR's one row is that line.
row() { n=$((n + 1)); local got; got=$(grep "^| #$3 |" "$2" || true); [[ $got == "$4" ]] || bad "$1: got ${got:-no row}"; }
norow() { check_not "$1" grep -q "^| #$3 |" "$2"; }

APP=6294574
PLAN=$(printf '%064d' 7)
# sha <7 hex>: a full commit id that starts with them.
sha() { printf '%s%033d' "$1" 0; }
# The days are worked out once: a jq for each would be most of the run.
days=()
while read -r day; do days+=("$day"); done < <(jq -nr 'range(201) as $n | now - $n * 86400 | strftime("%Y-%m-%d")')
ago() { printf '%s\n' "${days[$1]}"; }

# setup <name>: an empty GitHub.
setup() { d=$tmp/$1; mkdir -p "$d"; : >"$d/log"; echo '[]' >"$d/prs.json"; }
# add <file> <object>: appends to a list of the stub.
add() {
  local list='[]'
  [[ ! -f $d/$1 ]] || list=$(<"$d/$1")
  list=${list%]}
  [[ $list == '[' ]] || list+=,
  printf '%s%s]\n' "$list" "$2" >"$d/$1"
}
# pr <number> <OPEN|CLOSED|MERGED>
pr() { add prs.json "{\"number\": $1, \"state\": \"$2\", \"headRefOid\": \"$(printf '%040d' "$1")\"}"; }
# comment <pr> <id> <first line> <days old> [app id]
comment() {
  add "comments-$1.json" "$(jq -nc --argjson id "$2" --arg line "$3" --arg day "$(ago "$4")" --arg app "${5:-$APP}" \
    '{id: $id, node_id: "IC_\($id)", body: ($line + "\n**Verifier: 9 of 9 claims held for every input tried.**"), created_at: ($day + "T12:00:00Z"),
      user: {login: "code-review-penguin[bot]"}, performed_via_github_app: (if $app == "none" then null else {id: ($app | tonumber)} end),
      reactions: {"+1": 0, "-1": 0}}')"
}
# verified <pr> <id> <commit> <days old>: a finished report's comment.
verified() { push "$1" "$3"; comment "$1" "$2" "<!-- agent-verify $(sha "$3") $PLAN -->" "$4"; }
# push <pr> <commit>: the commit is one of the PR's from then on, and its head when it is new.
push() {
  local list
  list=$d/commits-$1.json
  [[ -f $list && $(<"$list") == *"\"$(sha "$2")\""* ]] || add "commits-$1.json" "{\"sha\": \"$(sha "$2")\"}"
}
# replaced <pr> <commit>: a force-push takes the commit off the PR.
replaced() {
  add "pushes-$1.json" "{\"sha\": \"$(sha "$2")\"}"
  jq -c --arg sha "$(sha "$2")" 'map(select(.sha != $sha))' "$d/commits-$1.json" >"$d/new" && mv "$d/new" "$d/commits-$1.json"
}
# chk <commit> <check id> <pr> <days old> <confirmed> <contradicted> <unchecked> <held> <look> <edge unchecked> [jq change]
chk() {
  push "$3" "$1"
  add "checks-$(sha "$1").json" "$(jq -nc --argjson id "$2" --argjson pr "$3" --arg day "$(ago "$4")" --arg new "$(sha "$1")" --arg plan "$PLAN" \
    --argjson app "$APP" --argjson c "$5" --argjson x "$6" --argjson u "$7" --argjson h "$8" --argjson l "$9" --argjson eu "${10}" '
    {v: 1, pr: $pr, new: $new, plan: $plan, status: "done", earlier: {contradicted: 0, look: 0},
     counts: {claims: ($c + $x + $u), confirmed: $c, contradicted: $x, unchecked: $u, edge_held: $h, edge_look: $l, edge_unchecked: $eu}} as $s
    | {id: $id, name: "verifier report", status: "completed", conclusion: "neutral", completed_at: ($day + "T12:00:00Z"),
       app: {id: $app}, state: $s}'" | ${11:-.}" | jq -c '.output = {text: (.state | tojson)} | del(.state)')"
}
# report <pr> <id> <commit> <days old> <the six counts>: the comment and its check.
report() { verified "$1" "$2" "$3" "$4"; chk "$3" "$2" "$1" "$4" "$5" "$6" "$7" "$8" "$9" "${10}"; }
# react <pr> <comment id> <login> <+1|-1>
react() {
  add "reactions-$2.json" "{\"user\": {\"login\": \"$3\"}, \"content\": \"$4\"}"
  jq -c --argjson id "$2" --arg c "$4" 'map(if .id == $id then .reactions[$c] += 1 else . end)' "$d/comments-$1.json" >"$d/new" &&
    mv "$d/new" "$d/comments-$1.json"
}
# edit <pr> <comment id> <login>...: each of them edits the comment, in that order. - is an edit with no editor.
# With the first edit, GitHub lists the first version too.
edit() {
  local id=$2 who; shift 2
  [[ -f $d/edits-$id.json ]] || add "edits-$id.json" '"code-review-penguin"'
  for who; do
    if [[ $who == - ]]; then add "edits-$id.json" null; else add "edits-$id.json" "\"$who\""; fi
  done
}
# gone <pr> <comment id>: somebody deletes the comment.
gone() {
  jq -c --argjson id "$2" 'map(select(.id != $id))' "$d/comments-$1.json" >"$d/new" && mv "$d/new" "$d/comments-$1.json"
}
forget() { rm -f "$d"/checks-*.json; }
run() { rc=0; PATH="$stub:$PATH" STUB_DIR=$d "$script" NoYume/x "$@" >"$d/out" 2>"$d/err" || rc=$?; }
# saved <pr> <commit> <days old> <held> <contradicted> <not checked> <edge cases> <any> <marked> <last cell, with its spaces>
saved() { printf '| #%s | %s | %s | %s | %s | %s | %s | %s | %s |%s|\n' "$1" "$2" "$(ago "$3")" "$4" "$5" "$6" "$7" "$8" "$9" "${10}"; }
# table <row>...: writes a saved table with those rows.
table() {
  { echo 'The record.'; echo
    echo '| PR | commit | reported | held | contradicted | not checked | edge cases | any result | marked | fixed later by |'
    echo '| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |'
    printf '%s\n' "$@"; } >"$d/table.md"
}

# --- The last report's counts, and the reactions on every finished report.
setup basic
pr 10 MERGED
report 10 100 aaaaaa1 9 1 1 1 1 1 1
report 10 101 aaaaaa2 8 3 0 2 1 1 0
react 10 100 NoYume -1
react 10 101 noyume +1
pr 9 MERGED
report 9 90 bbbbbb1 7 2 0 0 0 0 0
react 9 90 NOYUME +1
react 9 90 NOYUME -1
pr 8 MERGED
report 8 80 cccccc1 6 1 0 0 0 0 0
comment 8 81 "<!-- agent-verify $(sha cccccc2) -->" 5
comment 8 82 "<!-- agent-verify $(sha cccccc3) $PLAN -->" 5 none
comment 8 83 "<!-- agent-verify $(sha cccccc4) $PLAN -->" 5 999
comment 8 84 "Quoting: <!-- agent-verify $(sha cccccc5) $PLAN -->" 5
comment 8 85 "<!-- agent-verify $(sha cccccc6) failed $PLAN -->" 5
react 8 81 NoYume -1
react 8 82 NoYume -1
react 8 83 NoYume -1
react 8 84 NoYume -1
react 8 85 NoYume -1
react 8 80 someone -1
react 8 80 someone-else +1
pr 7 OPEN
comment 7 70 "<!-- agent-verify $(sha dddddd1) -->" 3
pr 6 MERGED
run
want_rc "a first run" 0
o=$d/out
has "the head" "$o" "| PR | commit | reported | held | contradicted | not checked | edge cases | any result | marked | fixed later by |"
row "the last report's counts, and a 👎 on the first beats a 👍 on the last" "$o" 10 \
  "| #10 | aaaaaa2 | $(ago 8) | 3 | 0 | 2 | 1 held, 1 worth a look, 0 not checked | yes | 👎 |  |"
row "both on one report give 👎, and no edge case is a -" "$o" 9 "| #9 | bbbbbb1 | $(ago 7) | 2 | 0 | 0 | - | yes | 👎 |  |"
row "other users, and comments that are no finished report, count for nothing" "$o" 8 "| #8 | cccccc1 | $(ago 6) | 1 | 0 | 0 | - | yes |  |  |"
norow "a PR with only a not-verified report has no row" "$o" 7
norow "a PR with no report has no row" "$o" 6
check "the rows are sorted by the PR's number, the highest first" test "$(sed -n 's/^| #\([0-9]*\) .*/\1/p' "$o" | tr '\n' ' ')" = "10 9 8 "
has "the line under the table" "$o" "Right: 0. Wrong: 2. Not marked yet: 1. That makes 2 of the 20 reports that decide about the second stage."
check_not "reactions are asked only where there are some" grep -qE 'comments/70/reactions' "$d/log"

# --- Only the check with this PR, commit, plan, the status done and the app's id counts.
setup checks
pr 12 MERGED
report 12 120 aaaaaa1 4 1 0 0 0 0 0
chk aaaaaa1 121 99 4 5 5 0 0 0 0
chk aaaaaa1 122 12 4 6 6 0 0 0 0 '.app.id = 1'
chk aaaaaa1 123 12 4 7 7 0 0 0 0 '.state.plan = "other"'
chk aaaaaa1 124 12 4 8 8 0 0 0 0 '.state.new = "other"'
chk aaaaaa1 125 12 4 9 9 0 0 0 0 '.state.status = "failed"'
chk aaaaaa1 126 12 4 9 9 0 0 0 0 '.status = "in_progress"'
chk aaaaaa1 127 12 4 9 9 0 0 0 0 '.name = "review verdict"'
run
want_rc "other checks on the commit" 0
row "none of them is taken" "$d/out" 12 "| #12 | aaaaaa1 | $(ago 4) | 1 | 0 | 0 | - | yes |  |  |"

setup noday; pr 14 MERGED
verified 14 140 aaaaa14 4
chk aaaaa14 140 14 4 1 0 0 0 0 0 '.started_at = .completed_at | .completed_at = null'
run
want_rc "a check with no completed_at" 0
row "the day it started" "$d/out" 14 "| #14 | aaaaa14 | $(ago 4) | 1 | 0 | 0 | - | yes |  |  |"
jq -c 'map(.completed_at = "")' "$d/checks-$(sha aaaaa14).json" >"$d/new" && mv "$d/new" "$d/checks-$(sha aaaaa14).json"
run
want_rc "an empty completed_at" 0
jq -c 'map(del(.started_at))' "$d/checks-$(sha aaaaa14).json" >"$d/new" && mv "$d/new" "$d/checks-$(sha aaaaa14).json"
run
want_rc "a check with neither" 1
check "it names that PR" grep -q '#14' "$d/err"

setup badcounts
pr 14 MERGED
verified 14 140 aaaaa14 4
chk aaaaa14 140 14 4 1 0 0 0 0 0 '.state.counts.confirmed = "1"'
run
want_rc "a count that is no number" 1
check "it names the PR" grep -q '#14' "$d/err"

# --- A check holds what the reports before it found. More than the PR's comments have means one is gone.
# found <pr> <id> <commit> <days old> <contradicted> <look> <earlier contradicted> <earlier look>: a
# report with its comment. unseen is the same with no comment, as when somebody edited it away.
unseen() { chk "$3" "$2" "$1" "$4" 0 "$5" 0 0 "$6" 0 ".state.earlier = {contradicted: $7, look: $8}"; }
found() { verified "$1" "$2" "$3" "$4"; unseen "$@"; }
# missing <name>: the table is written, the PR's row says so, and stderr has a line for it.
missing() {
  run --table "$d/table.md"
  want_rc "$1" 0
  check "$1: the row says so" grep -q '^| #15 |.*| report missing |  |$' "$d/table.md"
  check "$1: stderr says so, and what to do" grep -q '^verify-tally: PR #15: a report is missing\..*run the report job again' "$d/err"
  check "$1: in one line" test "$(wc -l <"$d/err" | tr -d ' ')" = 1
}
setup hidden; pr 15 MERGED
unseen 15 150 aaaaa15 6 1 0 0 0
found 15 151 bbbbb15 5 0 0 1 0
missing "a hidden report with a contradicted claim"
has "it counts as wrong" "$d/table.md" "Right: 0. Wrong: 1. Not marked yet: 0. That makes 1 of the 20 reports that decide about the second stage."
react 15 151 NoYume +1
missing "with a 👍 on what is left"
react 15 151 NoYume -1
missing "with a 👎 on what is left"
run
check "without --table stderr says it too" grep -q '^verify-tally: PR #15: a report is missing' "$d/err"
jq -c 'map(.state = "OPEN")' "$d/prs.json" >"$d/new" && mv "$d/new" "$d/prs.json"
missing "on an open PR"
has "an open PR counts for nothing yet" "$d/table.md" "Right: 0. Wrong: 0. Not marked yet: 0. That makes 0 of the 20 reports that decide about the second stage. Not in these: 1 PR that is open or has no claim that held or was contradicted."
# The comment is back.
jq -c 'map(.state = "MERGED")' "$d/prs.json" >"$d/new" && mv "$d/new" "$d/prs.json"
verified 15 150 aaaaa15 6
run --table "$d/table.md"
want_rc "a run with the comment back" 0
row "the mark is gone" "$d/table.md" 15 "| #15 | bbbbb15 | $(ago 5) | 0 | 0 | 0 | - | yes | 👎 |  |"
check_not "and nothing is said" test -s "$d/err"
setup hiddenlook; pr 15 MERGED
unseen 15 150 aaaaa15 6 0 1 0 0
found 15 151 bbbbb15 5 0 0 0 1
missing "a hidden report with an edge case worth a look"
setup hiddenfirst; pr 15 MERGED
unseen 15 150 aaaaa15 7 2 0 0 0
found 15 151 bbbbb15 6 1 0 2 0
found 15 152 ccccc15 5 0 0 3 0
missing "a hidden first report of three"
# The last check was written from a list that didn't have the one before it yet.
setup hiddenlate; pr 15 MERGED
unseen 15 150 aaaaa15 7 2 0 0 0
found 15 151 bbbbb15 6 1 0 2 0
found 15 152 ccccc15 5 0 0 0 0
missing "a hidden report that only an earlier check shows"

setup lower; pr 15 MERGED
found 15 150 aaaaa15 6 2 1 0 0
found 15 151 bbbbb15 5 0 0 1 0
run
want_rc "a lower number than the reports before add up to" 0

# The comments are listed in another order than the checks: the order of the checks counts.
setup normal; pr 15 MERGED
found 15 150 aaaaa15 7 1 1 0 0
chk ddddd15 151 15 6 0 0 0 0 0 0 '.state.status = "failed" | .state.earlier = {contradicted: 1, look: 1}'
comment 15 151 "<!-- agent-verify $(sha ddddd15) -->" 6
unseen 15 152 bbbbb15 5 2 0 1 1
found 15 153 ccccc15 4 0 1 3 1
verified 15 154 bbbbb15 5
run
want_rc "three reports and a failed run between them" 0
row "the last comment's counts" "$d/out" 15 "| #15 | bbbbb15 | $(ago 5) | 0 | 2 | 0 | - | yes |  |  |"

setup oldgone; pr 15 MERGED
verified 15 150 aaaaa15 100
found 15 151 bbbbb15 5 0 0 1 0
run
want_rc "a report before it with an old check that is gone" 0

setup noearlier; pr 15 MERGED
verified 15 150 aaaaa15 4
chk aaaaa15 150 15 4 1 0 0 0 0 0 'del(.state.earlier)'
run
want_rc "a check with no earlier numbers" 1

# --- Every page of the comments, the reactions and the checks.
setup pages
pr 13 MERGED
jq -nc '[range(100) | {id: (. + 1), body: "talk", created_at: "2000-01-01T00:00:00Z", performed_via_github_app: null, reactions: {"+1": 0, "-1": 0}}]' >"$d/comments-13.json"
report 13 1300 aaaaaa1 4 0 0 1 0 0 0
jq -nc '[range(100) | {user: {login: "someone"}, content: "+1"}]' >"$d/reactions-1300.json"
react 13 1300 NoYume -1
jq -nc --argjson app "$APP" '[range(100) | {id: (. + 1), name: "verifier report", status: "completed", app: {id: $app}, output: {text: "{}"}}] | map(.app.id = 1)' >"$d/new"
jq -c -s 'add' "$d/new" "$d/checks-$(sha aaaaaa1).json" >"$d/all" && mv "$d/all" "$d/checks-$(sha aaaaaa1).json"
run
want_rc "lists of more than one page" 0
row "what is on the second page counts" "$d/out" 13 "| #13 | aaaaaa1 | $(ago 4) | 0 | 0 | 1 | - | no | 👎 |  |"

# --- What counts as right, wrong and unmarked. The table is saved and read again.
setup counts
for i in 21 22 23 24 25 26 27 28; do
  state=MERGED
  [[ $i != 27 ]] || state=OPEN
  [[ $i != 28 ]] || state=CLOSED
  pr "$i" "$state"
done
report 21 210 aaaaa21 5 2 0 0 0 0 0; react 21 210 NoYume +1     # right
report 22 220 aaaaa22 5 2 0 0 0 0 0                             # filled below, no mark: wrong
report 23 230 aaaaa23 5 2 0 0 0 0 0; react 23 230 NoYume +1     # filled below, 👍: wrong
report 24 240 aaaaa24 5 2 0 0 0 0 0                             # no mark: unmarked
report 25 250 aaaaa25 5 0 0 2 1 0 0; react 25 250 NoYume +1     # no claim held or was contradicted
report 26 260 aaaaa26 5 0 0 0 0 2 0; react 26 260 NoYume -1     # two edge cases to look at, 👎: wrong
report 27 270 aaaaa27 5 2 0 0 0 0 0; react 27 270 NoYume -1     # open
report 28 280 aaaaa28 5 0 1 0 0 0 0; react 28 280 NoYume +1     # right, closed
run --table "$d/table.md"
want_rc "--table on a file that does not exist" 0
t=$d/table.md
row "an open PR has its row" "$t" 27 "| #27 | aaaaa27 | $(ago 5) | 2 | 0 | 0 | - | yes | 👎 |  |"
has "it says where the rows went" "$d/out" "verify-tally: 8 PRs listed in $t"
sed -e 's/^\(| #22 .*\)|  |$/\1| #31, the guard  |/' -e 's/^\(| #23 .*\)|  |$/\1|#32|/' "$t" >"$d/new" && mv "$d/new" "$t"
filled22=$(grep '^| #22 ' "$t"); filled23=$(grep '^| #23 ' "$t")
run --table "$t"
want_rc "a second run" 0
has "a hand-filled cell is kept byte for byte" "$t" "$filled22"
has "one with no spaces too" "$t" "$filled23"
has "the counts" "$t" "Right: 2. Wrong: 3. Not marked yet: 1. That makes 5 of the 20 reports that decide about the second stage. Not in these: 2 PRs that are open or have no claim that held or was contradicted."

# --- A dropped row and a changed count come back.
grep -v '^| #21 ' "$t" | sed 's/^\(| #24 | aaaaa24 | [0-9-]* | \)2 |/\199 |/' >"$d/new"
check "the edit took" grep -q '| 99 |' "$d/new"
cp "$t" "$d/good.md"; cp "$d/new" "$t"
run --table "$t"
check "both are built again from GitHub" cmp -s "$t" "$d/good.md"

# --- With no list of PRs, or when no PR with a report can be read, the run ends and the file is as it was.
cp "$t" "$d/before.md"
for call in "pr list" graphql; do
  STUB_FAIL=$call run --table "$t"
  want_rc "$call refused" 1
  check "$call refused: the file is as it was" cmp -s "$t" "$d/before.md"
  check "$call refused: one line on stderr" test "$(wc -l <"$d/err")" -eq 1
done
has "graphql refused: it says that no PR was read, and why the first was not" "$d/err" \
  "verify-tally: not one PR with a report could be read, so nothing is written. PR #28: can't read the reports of PR #28: can't read PR #28's force-pushes: gh: Server Error (HTTP 500)"

# --- A call that fails or is half read for one PR leaves the row of that PR as it was, and the others are read.
# skips <name> <pr> <reason>: every row and count is as in before.md, and stderr and a line under the table name the
# PR and the reason.
skips() {
  want_rc "$1" 0
  check "$1: the rows and the counts are as they were" test "$(head -n "$(($(wc -l <"$d/before.md")))" "$t")" = "$(<"$d/before.md")"
  has "$1: stderr says so" "$d/err" "verify-tally: PR #$2 could not be read: $3. Its row is the saved one."
  has "$1: a line under the table says so" "$t" "- PR #$2 could not be read: $3. Its row is the saved one."
}
refusal="gh: Server Error (HTTP 500)"
while IFS='|' read -r call pr reason; do
  for how in STUB_FAIL STUB_HALF; do
    # Only a list can be half read.
    [[ $how == STUB_FAIL || $call != pulls/24 ]] || continue
    cp "$d/before.md" "$t"
    if [[ $how == STUB_FAIL ]]; then STUB_FAIL=$call run --table "$t"; else STUB_HALF=$call run --table "$t"; fi
    skips "$how $call" "$pr" "$reason: $refusal"
  done
done <<EOF
issues/24/comments|24|can't list the comments of PR #24
comments/230/reactions|23|can't list the reactions on PR #23
$(sha aaaaa25)/check-runs|25|can't list the checks of PR #25
pulls/24|24|can't read the reports of PR #24: can't read PR #24
EOF
# A broken connection's error names an address of this machine's network. The table is public, so it is cut off there.
for says in 'read tcp 192.168.1.23:50312->140.82.112.5:443: read: connection reset by peer' \
  'write tcp 192.168.1.23:50312->140.82.112.5:443: write: broken pipe' 'dial tcp: lookup api.github.com on 192.168.1.1:53: no such host'; do
  cp "$d/before.md" "$t"
  STUB_FAIL=issues/24/comments STUB_SAYS="Get \"https://api.github.com/x\": $says" run --table "$t"
  skips "a connection that breaks, ${says%% tcp*}" 24 "can't list the comments of PR #24: Get \"https://api.github.com/x\": the connection failed"
done
run --table "$t"
check "the next run reads them all again" cmp -s "$t" "$d/before.md"
check "no temp file is left beside it" test "$(find "$d" -name 'table.md*' | wc -l | tr -d ' ')" = 1

# --- A saved table with a line the script can't place is refused.
refused() { # refused <name> <word the message must hold>
  cp "$t" "$d/edited.md"
  run --table "$t"
  want_rc "$1" 1
  check "$1: the file is left as it was" cmp -s "$t" "$d/edited.md"
  check "$1: the message says where" grep -qF -- "$2" "$d/err"
}
line=$(grep -n '^| #22 ' "$d/good.md" | cut -d: -f1)
sed 's/^\(| #22 .*\)|$/\1 and | more |/' "$d/good.md" >"$t"
refused "a | in the last cell" "line $line "
sed 's/^| #22 /  | #22 /' "$d/good.md" >"$t"
refused "an indented row" "line $line "
{ cat "$d/good.md"; grep '^| #22 ' "$d/good.md"; } >"$t"
refused "a PR with two rows" "#22"
sed 's/^| #22 /#22 /' "$d/good.md" >"$t"
refused "a row that lost its first |" "line $line "
awk '{ printf "%s\r\n", $0 }' "$d/good.md" >"$t"
refused "a file with CRLF line ends" "line "
echo 'notes to self' >"$t"
refused "a file that is no record" "no line"
: >"$t"
run --table "$t"
want_rc "an empty file is a fresh table" 0

# --- A saved row of a PR that has no finished report any more.
cp "$d/good.md" "$t"
cp "$d/comments-24.json" "$d/comments-24.kept"
for i in 24 21; do jq -c 'map(.body = "edited")' "$d/comments-$i.json" >"$d/new" && mv "$d/new" "$d/comments-$i.json"; done
sed 's/^\(| #24 .*\)|  |$/\1| #50 |   /' "$d/good.md" >"$t"
old24=$(grep '^| #24 ' "$t")
run --table "$t"
want_rc "reports that were edited away" 0
has "only the marked cell of the row changes" "$t" "$(sed 's/|  | #50 |/| report missing | #50 |/' <<<"$old24")"
row "a 👍 gives way to it" "$t" 21 "$(grep '^| #21 ' "$d/good.md" | sed 's/| 👍 |/| report missing |/')"
has "both count as wrong" "$t" "Right: 1. Wrong: 5. Not marked yet: 0. That makes 6 of the 20 reports that decide about the second stage. Not in these: 2 PRs that are open or have no claim that held or was contradicted."
check "one line on stderr for each" test "$(grep -c '^verify-tally: PR #2[14]: a report is missing' "$d/err")" = 2
cp "$d/comments-24.kept" "$d/comments-24.json"
run --table "$t"
check_not "a comment that is back clears the mark" grep -q '^| #24 .*report missing' "$t"

# --- The saved row's report is gone and the PR has another one: the row stays, marked.
# keeps <name> <pr>: the run leaves the PR's saved row as it was but for "marked", and counts it as wrong.
keeps() {
  local want
  want=$(grep "^| #$2 |" "$d/table.md" | awk -F'|' -v OFS='|' '{ $10 = " report missing "; print }')
  run --table "$d/table.md"
  want_rc "$1" 0
  row "$1: the row stays" "$d/table.md" "$2" "$want"
  check "$1: stderr says so" grep -q "^verify-tally: PR #$2: a report is missing" "$d/err"
  has "$1: it counts as wrong" "$d/table.md" "Right: 0. Wrong: 1. Not marked yet: 0. That makes 1 of the 20 reports that decide about the second stage."
}
# In A two claims held, and it got a 👎. Its comment was deleted, and a new report B has a 👍.
setup deleted; pr 16 MERGED
chk aaaaa16 160 16 9 2 0 0 0 0 0
report 16 161 bbbbb16 2 1 0 0 0 0 0; react 16 161 NoYume +1
table "$(saved 16 aaaaa16 9 2 0 0 - yes 'report missing' '  ')"
keeps "a new report doesn't clear the mark of a deleted one" 16
# The last report B contradicted a claim and got a 👎. Its comment was edited away, A had a 👍.
setup edited; pr 17 MERGED
report 17 170 aaaaa17 9 2 0 0 0 0 0; react 17 170 NoYume +1
chk bbbbb17 171 17 5 0 1 0 0 0 0
table "$(saved 17 bbbbb17 5 0 1 0 - yes '👎' '  ')"
keeps "the last report edited away doesn't bring the one before it back" 17
# The mark's check is gone after 90 days, the PR was reopened and a new report came.
setup reopened; pr 18 MERGED
report 18 181 bbbbb18 2 1 0 0 0 0 0; react 18 181 NoYume +1
table "$(saved 18 aaaaa18 100 0 1 0 - yes 'report missing' '  ')"
keeps "a new report after the mark's check is gone" 18
# The owner takes the row out, and it is built from what is there.
table
run --table "$d/table.md"
row "a row the owner took out is built again" "$d/table.md" 18 "| #18 | bbbbb18 | $(ago 2) | 1 | 0 | 0 | - | yes | 👍 |  |"

# --- The newest check of the PR's reports, wherever it is.
# A had a 👍, B contradicted a claim and was never posted, and the run after it was not verified.
setup failedrun; pr 15 MERGED
found 15 150 aaaaa15 7 0 0 0 0; react 15 150 NoYume +1
unseen 15 151 bbbbb15 6 1 0 0 0
chk ccccc15 152 15 5 0 0 0 0 0 0 '.state.status = "failed" | .state.plan = "" | .state.earlier = {contradicted: 1, look: 0}'
comment 15 152 "<!-- agent-verify $(sha ccccc15) -->" 5
missing "a failed run's check counts a failure that no comment has"
setup hiddenlast; pr 15 MERGED
found 15 150 aaaaa15 7 0 0 0 0; react 15 150 NoYume +1
unseen 15 151 bbbbb15 5 0 0 0 0
missing "a hidden last report in which nothing failed"

# Only the comment of a failed run is left, so the row is made of nothing but the mark.
setup onlyfailed; pr 15 MERGED
unseen 15 150 aaaaa15 7 1 0 0 0
chk ccccc15 151 15 5 0 0 0 0 0 0 '.state.status = "failed" | .state.earlier = {contradicted: 1, look: 0}'
comment 15 151 "<!-- agent-verify $(sha ccccc15) -->" 5
table
missing "no finished comment and no saved row"
row "the row is all ?" "$d/table.md" 15 "| #15 | 0000000 | $(ago 5) | ? | ? | ? | ? | ? | report missing |  |"
missing "and on the next run"
# A rerun posts the comment days after its check.
comment 15 149 "<!-- agent-verify $(sha aaaaa15) $PLAN -->" 1
run --table "$d/table.md"
row "the comment that is back builds the row" "$d/table.md" 15 "| #15 | aaaaa15 | $(ago 7) | 0 | 1 | 0 | - | yes |  |  |"

# The first line of the failed run names its plan. The plan may be the hidden report's too.
setup onlyfailedplan; pr 15 MERGED
unseen 15 150 aaaaa15 7 1 0 0 0
chk ccccc15 151 15 5 0 0 0 0 0 0 '.state.status = "failed" | .state.earlier = {contradicted: 1, look: 0}'
comment 15 151 "<!-- agent-verify $(sha ccccc15) failed $PLAN -->" 5
table
missing "no finished comment, and a failed run's that names its plan"
row "that row is all ? too" "$d/table.md" 15 "| #15 | 0000000 | $(ago 5) | ? | ? | ? | ? | ? | report missing |  |"

setup between; pr 15 MERGED
found 15 150 aaaaa15 7 0 0 0 0
verified 15 151 bbbbb15 100
found 15 152 ccccc15 5 0 0 2 0
run
want_rc "a gone check between two that are there" 0
check_not "they aren't compared" grep -q 'report missing' "$d/out"

setup aftergone; pr 15 MERGED
verified 15 150 aaaaa15 100
found 15 151 bbbbb15 7 0 0 1 0
found 15 152 ccccc15 5 0 0 2 0
table
missing "two checks after a gone one are still compared"

setup failedshape; pr 15 MERGED
chk ccccc15 151 15 5 0 0 0 0 0 0 '.state.status = "failed" | del(.state.earlier)'
comment 15 151 "<!-- agent-verify $(sha ccccc15) -->" 5
run
want_rc "a newest check with no earlier numbers" 1
check "it names that PR too" grep -q '#15' "$d/err"

# --- The missing report is the newest: the row is made from its check, and stays when another arrives.
# Z has a 👍. In A two claims held, and no comment shows it.
setup newestgone; pr 15 MERGED
report 15 150 aaaaa15 9 1 0 0 0 0 0; react 15 150 NoYume +1
chk bbbbb15 151 15 7 2 0 0 0 0 0
table
missing "the newest report has no comment"
row "the row is that report's" "$d/table.md" 15 "| #15 | bbbbb15 | $(ago 7) | 2 | 0 | 0 | - | yes | report missing |  |"
report 15 152 ccccc15 2 1 0 0 0 0 0; react 15 152 NoYume +1
missing "another report arrives"
row "the row stays" "$d/table.md" 15 "| #15 | bbbbb15 | $(ago 7) | 2 | 0 | 0 | - | yes | report missing |  |"
has "and stays wrong" "$d/table.md" "Right: 0. Wrong: 1. Not marked yet: 0. That makes 1 of the 20 reports that decide about the second stage."
verified 15 151 bbbbb15 7
run --table "$d/table.md"
row "the comment that is back clears the mark" "$d/table.md" 15 "| #15 | ccccc15 | $(ago 2) | 1 | 0 | 0 | - | yes | 👍 |  |"

# With no other report, and a newest check in which no claim held.
setup newestonly; pr 15 MERGED
chk aaaaa15 150 15 7 0 0 1 0 0 0
chk ccccc15 151 15 5 0 0 0 0 0 0 '.state.status = "failed"'
comment 15 151 "<!-- agent-verify $(sha ccccc15) -->" 5
chk bbbbb15 152 15 4 0 0 1 0 0 0
table
missing_no() {
  run --table "$d/table.md"
  want_rc "$1" 0
  row "$1" "$d/table.md" 15 "| #15 | bbbbb15 | $(ago 4) | 0 | 0 | 1 | - | no | report missing |  |"
}
missing_no "only a done check and a failed run's comment"
# The check can't be read on its own commit: the two answers don't agree.
table
STUB_NO_CHECKS_OF=$(sha bbbbb15) run --table "$d/table.md"
want_rc "the newest check is not on its commit" 1
check "it names the PR then" grep -q "can't find the newest check of PR #15" "$d/err"

# --- A row made of no report stays while every finished report on the PR is newer than it.
# Only a failed run's comment is there, and a later report's check was written without the failure.
setup placeholder; pr 15 MERGED
chk aaaaa15 150 15 7 0 1 0 0 0 0
chk ccccc15 151 15 5 0 0 0 0 0 0 '.state.status = "failed" | .state.earlier = {contradicted: 1, look: 0}'
comment 15 151 "<!-- agent-verify $(sha ccccc15) -->" 5
table
missing "a row of no report"
report 15 152 bbbbb15 2 1 0 0 0 0 0; react 15 152 NoYume +1
missing "a newer report arrives"
row "the row stays as it was" "$d/table.md" 15 "| #15 | 0000000 | $(ago 5) | ? | ? | ? | ? | ? | report missing |  |"
comment 15 150 "<!-- agent-verify $(sha aaaaa15) $PLAN -->" 1
run --table "$d/table.md"
row "the older comment comes back and the row is built" "$d/table.md" 15 "| #15 | bbbbb15 | $(ago 2) | 1 | 0 | 0 | - | yes | 👍 |  |"

# The checks are gone, the PR was reopened and a new report starts from nothing.
setup placeholderold; pr 15 MERGED
table "$(saved 15 0000000 100 '?' '?' '?' '?' '?' 'report missing' '  ')"
report 15 152 bbbbb15 2 1 0 0 0 0 0; react 15 152 NoYume +1
missing "a report after the checks are gone"
row "that row stays too" "$d/table.md" 15 "| #15 | 0000000 | $(ago 100) | ? | ? | ? | ? | ? | report missing |  |"

# --- A report posted while the script reads: its comment comes after the comments were read.
setup posted; pr 15 MERGED
report 15 150 aaaaa15 9 1 0 0 0 0 0
chk bbbbb15 151 15 1 1 0 0 0 0 0
verified 15 151 bbbbb15 1
mv "$d/comments-15.json" "$d/late-15.json"
jq -c '.[:1]' "$d/late-15.json" >"$d/comments-15.json"
run
want_rc "a report posted while the script reads" 0
row "it is read the second time" "$d/out" 15 "| #15 | bbbbb15 | $(ago 1) | 1 | 0 | 0 | - | yes |  |  |"
check_not "and nothing is called missing" test -s "$d/err"

# A hidden report in the middle with only an edge case worth a look: the two around it show it.
setup middlelook; pr 15 MERGED
found 15 150 aaaaa15 7 0 0 0 0
unseen 15 151 bbbbb15 6 0 1 0 0
found 15 152 ccccc15 5 0 0 0 1
table
missing "a look between two neighbours"

# --- A force-push took the hidden report's commit off the PR.
setup forced; pr 15 MERGED
report 15 150 aaaaa15 7 1 0 0 0 0 0; react 15 150 NoYume +1
chk bbbbb15 151 15 5 1 0 0 0 0 0
replaced 15 bbbbb15
push 15 ccccc15
table
missing "a hidden report on a commit a force-push replaced"
check "its history is read through the force-push" grep -q "compare/0*\.\.\.$(sha bbbbb15)" "$d/log"

# --- Checks that GitHub has deleted.
setup gone
pr 31 OPEN; pr 32 MERGED; pr 33 CLOSED
verified 31 310 aaaaa31 100
verified 32 320 aaaaa32 100
verified 33 330 aaaaa33 81
report 31 311 bbbbb31 100 0 0 1 0 0 0
report 32 321 bbbbb32 100 2 1 0 1 0 0
report 33 331 bbbbb33 81 3 0 0 0 0 0
# The first report of PR 31 contradicted a claim.
chk aaaaa31 310 31 100 0 1 0 0 0 0
chk aaaaa32 320 32 100 0 0 1 0 0 0
chk aaaaa33 330 33 81 0 0 1 0 0 0
run --table "$d/table.md"
want_rc "old reports with their checks" 0
t=$d/table.md
row "a first report that contradicted gives yes, though the last has neither" "$t" 31 "| #31 | bbbbb31 | $(ago 100) | 0 | 0 | 1 | - | yes |  |  |"
cp "$t" "$d/before.md"
forget
run --table "$t"
want_rc "a run after the checks are gone" 0
check "open, merged and closed rows keep their counts, and yes stays" cmp -s "$t" "$d/before.md"

# --- The same with no saved row: a ? where nobody can know.
run
want_rc "old reports with no check and no saved row" 0
row "it is not dropped" "$d/out" 32 "| #32 | bbbbb32 | $(ago 100) | ? | ? | ? | ? | ? |  |  |"
row "81 days is old enough" "$d/out" 33 "| #33 | bbbbb33 | $(ago 81) | ? | ? | ? | ? | ? |  |  |"
react 32 321 NoYume +1
run
has "a ? under any result counts like no" "$d/out" "Right: 0. Wrong: 0. Not marked yet: 1. That makes 0 of the 20 reports that decide about the second stage. Not in these: 2 PRs that are open or have no claim that held or was contradicted."

# --- A saved yes stays beside a ?, and a new report on the PR brings its own counts.
report 32 322 ccccc32 2 0 0 1 0 0 0
run --table "$t"
want_rc "a new report after old ones without checks" 0
row "the new counts, the saved yes" "$t" 32 "| #32 | ccccc32 | $(ago 2) | 0 | 0 | 1 | - | yes | 👍 |  |"

# --- A saved no stays when nothing new is known.
setup savedno; pr 36 MERGED
verified 36 360 aaaaa36 100
verified 36 361 bbbbb36 95
table "$(saved 36 bbbbb36 95 0 0 1 - no '' '  ')"
cp "$d/table.md" "$d/before.md"
run --table "$d/table.md"
want_rc "two old reports with both checks gone" 0
check "the row keeps its no" grep -qxF -- "$(grep '^| #36 ' "$d/before.md")" "$d/table.md"
# A new report: the saved no already covered the old ones.
report 36 362 ccccc36 2 0 0 1 0 0 0
run --table "$d/table.md"
row "it stays after a new report" "$d/table.md" 36 "| #36 | ccccc36 | $(ago 2) | 0 | 0 | 1 | - | no |  |  |"
# An old report that came after the saved row, with no check: nobody knows what it found.
verified 36 363 ddddd36 90
report 36 364 eeeee36 1 0 0 1 0 0 0
run --table "$d/table.md"
row "an unread one gives ?" "$d/table.md" 36 "| #36 | eeeee36 | $(ago 1) | 0 | 0 | 1 | - | ? |  |  |"

# --- A young report with no check is an error.
for days in 10 80; do
  setup young$days
  pr 34 MERGED
  verified 34 340 aaaaa34 "$days"
  run
  want_rc "a report of $days days with no check" 1
  check "$days days: it names the PR" grep -q 'PR #34: its report on aaaaa34 has no check' "$d/err"
  check_not "$days days: nothing on stdout" test -s "$d/out"
  table "$(saved 34 aaaaa34 "$days" 1 0 0 - yes '' '  ')"
  cp "$d/table.md" "$d/before.md"
  run --table "$d/table.md"
  want_rc "a saved row of $days days with no check" 1
  check "$days days, saved: it names the PR" grep -q '#34' "$d/err"
  check "$days days, saved: the file is as it was" cmp -s "$d/table.md" "$d/before.md"
done
setup youngfirst
pr 35 MERGED
verified 35 350 aaaaa35 10
report 35 351 bbbbb35 5 1 0 0 0 0 0
run
want_rc "an earlier young report with no check" 1
check "it names that PR" grep -q '#35' "$d/err"

# --- A commit GitHub no longer has has no check, so the age of its report decides.
setup nocommit; pr 37 MERGED
verified 37 370 aaaaa37 100
report 37 371 bbbbb37 3 1 0 0 0 0 0
STUB_NO_COMMIT=$(sha aaaaa37) run
want_rc "an old report on a commit that is gone" 0
row "the others are read" "$d/out" 37 "| #37 | bbbbb37 | $(ago 3) | 1 | 0 | 0 | - | yes |  |  |"
setup nocommityoung; pr 37 MERGED
verified 37 370 aaaaa37 10
STUB_NO_COMMIT=$(sha aaaaa37) run
want_rc "a young report on a commit that is gone" 1
check "it is the 80-day rule" grep -q 'not more than 80 days old' "$d/err"
for other in "Validation Failed (HTTP 422)" "No commit found for SHA: x (HTTP 500)" "Not Found (HTTP 404)"; do
  STUB_NO_COMMIT=$(sha aaaaa37) STUB_NO_COMMIT_SAYS=$other run
  want_rc "$other" 1
  check "$other: it is a failed call" grep -q "can't list the checks of PR #37" "$d/err"
done

# --- An edge case worth a look is no claim that held or was contradicted.
setup edgeonly; pr 51 MERGED
report 51 510 aaaaa51 3 0 0 1 0 1 0; react 51 510 NoYume +1
run
row "only a look: any result is no" "$d/out" 51 "| #51 | aaaaa51 | $(ago 3) | 0 | 0 | 1 | 0 held, 1 worth a look, 0 not checked | no | 👍 |  |"
has "so the 👍 makes it nothing" "$d/out" "Right: 0. Wrong: 0. Not marked yet: 0. That makes 0 of the 20 reports that decide about the second stage. Not in these: 1 PR that is open or has no claim that held or was contradicted."

# --- A comment that was edited on GitHub's page ends its lines with \r\n.
setup crlf; pr 52 MERGED
report 52 520 aaaaa52 3 1 0 0 0 0 0
jq -c 'map(.body |= gsub("\n"; "\r\n"))' "$d/comments-52.json" >"$d/new" && mv "$d/new" "$d/comments-52.json"
edit 52 520 NoYume
run
row "it is read all the same" "$d/out" 52 "| #52 | aaaaa52 | $(ago 3) | 1 | 0 | 0 | - | yes | report changed |  |"

# --- An open PR counts for nothing yet, whatever its row holds.
setup openfilled; pr 53 OPEN; pr 54 OPEN
report 53 530 aaaaa53 3 1 0 0 0 0 0
table "$(saved 53 aaaaa53 3 1 0 0 - yes '' ' #60 ')" "$(saved 54 aaaaa54 3 1 0 0 - yes '👍' '  ')"
run --table "$d/table.md"
has "neither a filled last column nor a missing report" "$d/table.md" "Right: 0. Wrong: 0. Not marked yet: 0. That makes 0 of the 20 reports that decide about the second stage. Not in these: 2 PRs that are open or have no claim that held or was contradicted."
check "the second has its mark all the same" grep -q '^| #54 |.*| report missing |' "$d/table.md"

# --- The age of a saved row is its own, not the comment's.
setup rowyoung; pr 55 MERGED
verified 55 550 aaaaa55 100
table "$(saved 55 aaaaa55 10 1 0 0 - yes '' '  ')"
run --table "$d/table.md"
want_rc "a young row whose comment is old" 1
setup rowold; pr 55 MERGED
verified 55 550 aaaaa55 10
table "$(saved 55 aaaaa55 100 1 0 0 - yes '' '  ')"
run --table "$d/table.md"
want_rc "an old row whose comment is young" 0

# --- A saved yes stays when its report is old, or a check is gone. Otherwise GitHub has the answer.
setup yesyoung; pr 56 MERGED
report 56 560 aaaaa56 10 0 0 1 0 0 0
table "$(saved 56 aaaaa56 10 0 0 1 - yes '' '  ')"
run --table "$d/table.md"
row "a young yes with every check there" "$d/table.md" 56 "| #56 | aaaaa56 | $(ago 10) | 0 | 0 | 1 | - | no |  |  |"
setup yesold; pr 56 MERGED
report 56 560 aaaaa56 85 0 0 1 0 0 0
table "$(saved 56 aaaaa56 85 0 0 1 - yes '' '  ')"
run --table "$d/table.md"
row "an old yes with every check there" "$d/table.md" 56 "| #56 | aaaaa56 | $(ago 85) | 0 | 0 | 1 | - | yes |  |  |"

# --- Of two checks of one report, the newest.
setup twochecks; pr 57 MERGED
report 57 570 aaaaa57 4 1 0 0 0 0 0
chk aaaaa57 571 57 3 2 0 0 0 0 0
run
row "the counts and the day of the newest" "$d/out" 57 "| #57 | aaaaa57 | $(ago 3) | 2 | 0 | 0 | - | yes |  |  |"

# --- reported is the day of the check, not of the comment.
setup days; pr 58 MERGED
verified 58 580 aaaaa58 2
chk aaaaa58 580 58 9 1 0 0 0 0 0
run
row "the check's day" "$d/out" 58 "| #58 | aaaaa58 | $(ago 9) | 1 | 0 | 0 | - | yes |  |  |"

# --- The table is moved into place, so a run that dies never leaves half of one.
setup staged; pr 59 MERGED
report 59 590 aaaaa59 4 1 0 0 0 0 0
table
cp "$d/table.md" "$d/before.md"
ln "$d/table.md" "$d/link.md"
run --table "$d/table.md"
want_rc "a table with a second name" 0
check "the old file was not written into" cmp -s "$d/link.md" "$d/before.md"

# --- A PR older than the ones --limit lists.
setup limit
pr 41 MERGED; pr 42 MERGED; pr 43 MERGED
report 43 430 aaaaa43 3 1 0 0 0 0 0
report 41 410 aaaaa41 3 1 0 0 0 0 0
kept="$(saved 40 eeeee40 200 5 0 0 - yes 👍 '  ')   "
table "$kept" "$(saved 41 fffff41 90 7 0 0 - yes 👎 ' #44 ')"
old41=$(grep '^| #41 ' "$d/table.md")
run --table "$d/table.md" --limit 2
want_rc "--limit 2" 0
has "a row outside the limit stays byte for byte" "$d/table.md" "$kept"
has "so does another, though GitHub has more on it" "$d/table.md" "$old41"
check "the rows stay in order" test "$(sed -n 's/^| #\([0-9]*\) .*/\1/p' "$d/table.md" | tr '\n' ' ')" = "43 41 40 "
has "kept rows count too" "$d/table.md" "Right: 1. Wrong: 1. Not marked yet: 1. That makes 2 of the 20 reports that decide about the second stage."
check_not "and that PR is not read" grep -q 'issues/41/' "$d/log"
has "stderr names the rows it left unread" "$d/err" "verify-tally: saved rows of PRs that are not among the 2 newest stay as they are: #41 #40. A larger --limit reads them again."
table "$(saved 43 aaaaa43 3 1 0 0 - yes '' '  ')"
run --table "$d/table.md"
check_not "with every saved row listed it says nothing of the kind" grep -q 'not among' "$d/err"

table "$(saved 40 eeeee40 200 5 0 0 - yes 'report missing' '  ')"
kept=$(grep '^| #40 ' "$d/table.md")
run --table "$d/table.md" --limit 2
want_rc "a saved mark outside the limit" 0
has "it stays" "$d/table.md" "$kept"
check "and counts as wrong" grep -q '^Right: 0\. Wrong: 1\. ' "$d/table.md"
check "and is said" grep -q '^verify-tally: PR #40: a report is missing' "$d/err"

# --- With a check gone there is no sum to compare with, so a saved mark stays.
setup marked; pr 15 MERGED
verified 15 150 aaaaa15 100
found 15 151 bbbbb15 5 0 0 1 0
table "$(saved 15 bbbbb15 5 0 0 1 - no 'report missing' '  ')"
run --table "$d/table.md"
want_rc "a saved mark when a check is gone" 0
check "it stays" grep -q '^| #15 |.*| report missing |  |$' "$d/table.md"

# --- A comment of the app that anybody else has edited. The owner may have marked a text the verifier didn't write.
edit_calls() { grep -c 'nodes(ids:' "$d/log" || true; }
edited_line='verify-tally: PR #15: a comment of the app was edited by somebody else. The row counts as wrong.'
missing_line='verify-tally: PR #15: a report is missing. If its comment was never posted, run the report job again. If it was deleted or edited, the row counts as wrong.'
# marks <name>: the table is written, and the PR's row says so and counts as wrong.
marks() {
  before=$(edit_calls)
  run --table "$d/table.md"
  want_rc "$1" 0
  check "$1: the row says so" grep -q '^| #15 |.*| report changed |  |$' "$d/table.md"
  has "$1: it counts as wrong" "$d/table.md" "Right: 0. Wrong: 1. Not marked yet: 0. That makes 1 of the 20 reports that decide about the second stage."
}
# changed <name>: marks, and stderr has one line for it. both <name>: a report is missing too, and stderr says that as well.
changed() { marks "$1"; n=$((n + 1)); [[ $(<"$d/err") == "$edited_line" ]] || bad "$1: stderr is $(<"$d/err")"; }
both() { marks "$1"; n=$((n + 1)); [[ $(<"$d/err") == "$edited_line"$'\n'"$missing_line" ]] || bad "$1: stderr is $(<"$d/err")"; }
# right <name>: the 👍 stands.
right() {
  before=$(edit_calls)
  run --table "$d/table.md"
  want_rc "$1" 0
  check "$1: the 👍 stands" grep -q '^| #15 |.*| 👍 |  |$' "$d/table.md"
  has "$1: it counts as right" "$d/table.md" "Right: 1. Wrong: 0. Not marked yet: 0. That makes 1 of the 20 reports that decide about the second stage."
  check_not "$1: nothing on stderr" test -s "$d/err"
}
# asked <name> <how often>: the calls for the edits of comments in the last run.
asked() { n=$((n + 1)); local got=$(( $(edit_calls) - before )); [[ $got == "$2" ]] || bad "$1: $got calls for the edits, want $2"; }
# marked15 <name>: PR 15, with one report in which a claim held and that has a 👍.
marked15() { setup "$1"; pr 15 MERGED; report 15 150 aaaaa15 7 1 0 0 0 0 0; react 15 150 NoYume +1; }

marked15 unedited
right "a report nobody edited"
asked "a report nobody edited" 1
edit 15 150 code-review-penguin
right "an edit by the app alone"
asked "an edit by the app alone" 1

marked15 refolded; edit 15 150 NoYume code-review-penguin
changed "an edit by the owner, and the app folded the comment after it"
asked "an edit by the owner" 1
react 15 150 NoYume -1
changed "with a 👎"
jq -c 'map(.state = "OPEN")' "$d/prs.json" >"$d/new" && mv "$d/new" "$d/prs.json"
run --table "$d/table.md"
has "on an open PR it counts for nothing yet" "$d/table.md" "Right: 0. Wrong: 0. Not marked yet: 0. That makes 0 of the 20 reports that decide about the second stage. Not in these: 1 PR that is open or has no claim that held or was contradicted."
marked15 lastedit; edit 15 150 code-review-penguin NoYume
changed "an edit by the owner after the app's"
marked15 noeditor; edit 15 150 - code-review-penguin
changed "an edit with no editor"

# The app's login is the author's, whatever it is.
for each in new-name code-review-penguin; do
  marked15 "renamed-$each"
  jq -c 'map(.user.login = "new-name[bot]")' "$d/comments-15.json" >"$d/new" && mv "$d/new" "$d/comments-15.json"
  echo "[\"new-name\", \"$each\"]" >"$d/edits-150.json"
  if [[ $each == new-name ]]; then right "an app with another name"; else changed "somebody with the app's old name"; fi
done

for many in 100 101; do
  marked15 "edits$many"
  jq -nc --argjson n "$many" '[range($n) | "code-review-penguin"]' >"$d/edits-150.json"
  if [[ $many == 100 ]]; then right "$many edits by the app"; else changed "$many edits by the app, of which GitHub gives 100"; fi
done

# Every finished report on the PR counts, not only the last one, and one call asks about them all.
setup firstchanged; pr 15 MERGED
report 15 150 aaaaa15 9 1 0 0 0 0 0
report 15 151 bbbbb15 7 2 0 0 0 0 0; react 15 151 NoYume +1
edit 15 150 NoYume
changed "a changed first report and an untouched last one"
row "the row is the last report's" "$d/table.md" 15 "| #15 | bbbbb15 | $(ago 7) | 2 | 0 | 0 | - | yes | report changed |  |"
asked "two reports" 1
check "both are asked about" grep -q 'nodes(ids: \["IC_150","IC_151"\])' "$d/log"

# So does every other comment of the app: the gate's, the review's, or a report on a run that was not verified.
marked15 others
comment 15 151 "<!-- agent-gate -->" 5; edit 15 151 code-review-penguin code-review-penguin
comment 15 152 "<!-- agent-verify $(sha ccccc15) -->" 5
comment 15 153 "<!-- agent-verify $(sha ddddd15) $PLAN -->" 5 none; edit 15 153 NoYume
comment 15 154 "<!-- agent-verify $(sha ddddd15) $PLAN -->" 5 999; edit 15 154 NoYume
right "the app's own edits, and what others wrote"
check "only the app's comments are asked about" grep -q 'nodes(ids: \["IC_150","IC_151","IC_152"\])' "$d/log"
edit 15 152 NoYume
changed "an edit of a report on a run that was not verified"
marked15 gatecomment
comment 15 151 "<!-- agent-gate -->" 5; edit 15 151 NoYume
changed "an edit of the gate's comment"

# A jq that fails says nothing about the report or the edit.
# jq_fails <argument> <line on stderr>: a run in which each jq call with that argument fails. It ends with 1.
jq_fails() {
  mkdir -p "$d/bin"
  printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ $a != %q ]] || { echo "jq: error (at /a/path:0)" >&2; exit 5; }; done\nexec %q "$@"\n' "$1" "$(command -v jq)" >"$d/bin/jq"
  chmod +x "$d/bin/jq"
  PATH="$d/bin:$PATH" run
  want_rc "a jq that fails on $1" 1
  has "a jq that fails on $1: the reason" "$d/err" "verify-tally: $2"
}
none='not one PR with a report could be read, so nothing is written. PR #15: '
marked15 jqfails; edit 15 150 NoYume
jq_fails '$c | @uri' "${none}can't encode the check's name"
jq_fails '"\(.id) \(.commit) \(.plan) \(.reacted)"' "${none}can't read a report of PR #15"
jq_fails length "${none}can't count the app's comments on PR #15"
# The script says nothing about this one. The reason can go into the table, so it is no line of jq.
jq_fails '.[] | select(.number == $n) | .headRefOid' "${none}a call failed without a reason"
has "and stderr has jq's own line" "$d/err" "jq: error (at /a/path:0)"
jq_fails '.changed[]' "can't read which PRs have an edited comment"
jq_fails '.missing[]' "can't read which PRs miss a report"
setup jqfailsrow; pr 15 MERGED
jq_fails 'has($n)' "${none}can't tell whether PR #15 has a saved row"

# GitHub takes 100 ids in one call.
marked15 manycomments
jq -c '. + [range(120) | {id: (1000 + .), node_id: "IC_\(1000 + .)", body: "x", created_at: "2000-01-01T00:00:00Z", user: {login: "code-review-penguin[bot]"},
  performed_via_github_app: {id: 6294574}, reactions: {"+1": 0, "-1": 0}}]' "$d/comments-15.json" >"$d/new" && mv "$d/new" "$d/comments-15.json"
right "121 comments of the app"
asked "121 comments of the app" 2
edit 15 1119 NoYume
changed "an edit of the last of them"
cp "$d/table.md" "$d/before.md"
STUB_FAIL=IC_1119 run --table "$d/table.md"
want_rc "the second call fails" 1
check "the second call fails: the file is as it was" cmp -s "$d/table.md" "$d/before.md"

# A PR with no report's comment and no saved row is none of the verifier's.
setup noreport; pr 15 MERGED
comment 15 151 "<!-- agent-gate -->" 5; edit 15 151 NoYume
before=$(edit_calls)
run
norow "a PR with no report has no row, whatever was edited" "$d/out" 15
asked "a PR with no report" 0
# With a saved row and no comment of the app left there is nothing to ask about.
table "$(saved 15 aaaaa15 9 1 0 0 - yes '👍' '  ')"
rm "$d/comments-15.json"
missing "a saved row and no comment at all"
asked "a saved row and no comment at all" 0

# --- A first line that was rewritten hides the report from the script, but not the edit.
# rewrite <pr> <comment id> <first line>: the owner gives the comment another first line.
rewrite() {
  jq -c --argjson id "$2" --arg line "$3" 'map(if .id == $id then .body |= ([$line] + (split("\n") | .[1:]) | join("\n")) else . end)' "$d/comments-$1.json" >"$d/new" &&
    mv "$d/new" "$d/comments-$1.json"
  edit "$1" "$2" NoYume
}
other=$(printf '%064d' 8)
# hides <name> <first line>: the first of two reports, which had a 👎 and in which nothing failed, gets that line.
hides() {
  setup "$1"; pr 15 MERGED
  report 15 150 aaaaa15 9 1 0 0 0 0 0; react 15 150 NoYume -1
  report 15 151 bbbbb15 7 2 0 0 0 0 0; react 15 151 NoYume +1
  run --table "$d/table.md"
  check "$1: the 👎 is saved" grep -q '^| #15 |.*| 👎 |  |$' "$d/table.md"
  rewrite 15 150 "$2"
  changed "$1, with a saved 👎"
  row "$1: the last report's row" "$d/table.md" 15 "| #15 | bbbbb15 | $(ago 7) | 2 | 0 | 0 | - | yes | report changed |  |"
  table
  changed "$1, with no saved row"
}
hides "a first line that says nothing" "All good."
hides "a first line of a run that was not verified" "<!-- agent-verify $(sha aaaaa15) -->"
hides "a first line of such a run with its plan" "<!-- agent-verify $(sha aaaaa15) failed $PLAN -->"
hides "a first line with another plan" "<!-- agent-verify $(sha aaaaa15) $other -->"
hides "a first line with another commit" "<!-- agent-verify $(sha ccccc15) $PLAN -->"
hides "the first line of the other report" "<!-- agent-verify $(sha bbbbb15) $PLAN -->"
# The PR's only report. Its check is still there, so the row is made from that and says that no comment shows it.
for each in "nothing" "another plan" "another commit"; do
  case $each in
    nothing) line="All good." ;;
    'another plan') line="<!-- agent-verify $(sha aaaaa15) $other -->" ;;
    *) line="<!-- agent-verify $(sha ccccc15) $PLAN -->" ;;
  esac
  marked15 "only ${each}"
  table "$(saved 15 aaaaa15 7 1 0 0 - yes '👍' '  ')"
  rewrite 15 150 "$line"
  both "the only report, with a saved row [$each]"
  row "the only report [$each]: its row stays" "$d/table.md" 15 "| #15 | aaaaa15 | $(ago 7) | 1 | 0 | 0 | - | yes | report changed |  |"
  [[ $each != nothing ]] || continue   # with no saved row, nothing on this PR says that it had a report
  table
  both "the only report, with no saved row [$each]"
  row "the only report [$each]: the row is made from its check" "$d/table.md" 15 "| #15 | aaaaa15 | $(ago 7) | 1 | 0 | 0 | - | yes | report changed |  |"
done
# The last report of two, whose check is the newest.
setup lastplan; pr 15 MERGED
report 15 150 aaaaa15 9 1 0 0 0 0 0; react 15 150 NoYume +1
report 15 151 bbbbb15 7 0 1 0 0 0 0
rewrite 15 151 "<!-- agent-verify $(sha bbbbb15) $other -->"
both "the last report with another plan"
row "its row is made from its check" "$d/table.md" 15 "| #15 | bbbbb15 | $(ago 7) | 0 | 1 | 0 | - | yes | report changed |  |"
# Only the comment of a failed run is left beside it, and no check tells of the hidden one.
setup onlyfailedleft; pr 15 MERGED
report 15 150 aaaaa15 7 1 0 0 0 0 0
chk ccccc15 151 15 5 0 0 0 0 0 0 '.state.status = "failed"'
comment 15 151 "<!-- agent-verify $(sha ccccc15) -->" 5
rewrite 15 150 "All good."
changed "a hidden report and a failed run"
row "that row is all ?" "$d/table.md" 15 "| #15 | 0000000 | $(ago 5) | ? | ? | ? | ? | ? | report changed |  |"
changed "a hidden report and a failed run, on the next run"
# A report that nobody touched still needs its check.
setup untouched; pr 15 MERGED
report 15 150 aaaaa15 9 1 0 0 0 0 0; edit 15 150 NoYume
verified 15 151 bbbbb15 5
run
want_rc "a young report with no check beside a changed one" 1
check "it is the one that nobody touched" grep -q 'PR #15: its report on bbbbb15 has no check' "$d/err"

# --- A failed call for the edits, or an answer of another shape. Here every PR has a report, so none can be read.
setup editsfail; pr 15 MERGED; pr 16 MERGED
report 15 150 aaaaa15 7 1 0 0 0 0 0; react 15 150 NoYume +1
report 16 160 aaaaa16 7 1 0 0 0 0 0
table "$(saved 15 aaaaa15 7 1 0 0 - yes '👍' '  ')"
cp "$d/table.md" "$d/before.md"
# stops <name>: exit 1, the PR's number on stderr, and the file as it was.
stops() {
  want_rc "$1" 1
  check "$1: it names the PR" grep -q '^verify-tally: .*edits of the comments on PR #1[56]' "$d/err"
  check "$1: the file is as it was" cmp -s "$d/table.md" "$d/before.md"
}
STUB_FAIL='nodes(ids:' run --table "$d/table.md"
stops "the edits can't be read"
one='"totalCount": 1, "nodes": [{"editor": {"login": "a"}}]'
for answer in '' '{}' '{"data": null}' '{"data": {"nodes": null}}' '{"data": {"nodes": []}}' '{"data": {"nodes": [null]}}' '{"data": {"nodes": [{}]}}' \
  '{"data": {"nodes": [{"author": {"login": "a"}, "userContentEdits": null}]}}' \
  '{"data": {"nodes": [{"author": {"login": "a"}, "userContentEdits": {"totalCount": 0, "nodes": null}}]}}' \
  '{"data": {"nodes": [{"author": {"login": "a"}, "userContentEdits": {"nodes": [{"editor": {"login": "a"}}]}}]}}' \
  '{"data": {"nodes": [{"author": {"login": "a"}, "userContentEdits": {"totalCount": 1, "nodes": [null]}}]}}' \
  '{"data": {"nodes": [{"author": {"login": "a"}, "userContentEdits": {"totalCount": 1, "nodes": [{}]}}]}}' \
  '{"data": {"nodes": [{"author": {"login": "a"}, "userContentEdits": {"totalCount": 1, "nodes": [{"editor": {}}]}}]}}' \
  "{\"data\": {\"nodes\": [{\"author\": null, \"userContentEdits\": {$one}}]}}" \
  "{\"data\": {\"nodes\": [{\"author\": {\"login\": \"a\"}, \"userContentEdits\": {$one}}, {\"author\": {\"login\": \"a\"}, \"userContentEdits\": {$one}}]}}"; do
  STUB_EDITS=$answer run --table "$d/table.md"
  stops "the answer [$answer]"
done
STUB_EDITS="{\"data\": {\"nodes\": [{\"author\": {\"login\": \"a\"}, \"userContentEdits\": {$one}}]}}" run --table "$d/table.md"
want_rc "the shape those miss" 0
marked15 nonode
jq -c 'map(del(.node_id))' "$d/comments-15.json" >"$d/new" && mv "$d/new" "$d/comments-15.json"
run
want_rc "a comment with no node_id" 1
check "a comment with no node_id: it says what" grep -q 'the comments of PR #15 are not in the shape' "$d/err"

# --- "report changed" stays from then on, whatever becomes of the comments. Here nothing else would tell of it.
setup changedgone; pr 15 MERGED
report 15 150 aaaaa15 9 1 0 0 0 0 0
report 15 151 bbbbb15 7 2 0 0 0 0 0; react 15 151 NoYume +1
edit 15 150 NoYume
table
changed "a changed report before its comment is deleted"
line=$(grep '^| #15 ' "$d/table.md")
gone 15 150
changed "the changed report's comment is deleted"
row "the row stays as it was" "$d/table.md" 15 "$line"
verified 15 152 aaaaa15 1
changed "the report is posted again"
marked15 lastgone; edit 15 150 NoYume
table
changed "a changed last report before its comment is deleted"
line=$(grep '^| #15 ' "$d/table.md")
gone 15 150
both "the changed last report's comment is deleted"
row "the last one's row stays as it was" "$d/table.md" 15 "$line"
report 15 151 bbbbb15 2 1 0 0 0 0 0; react 15 151 NoYume +1
both "a new report after it"
row "that row stays too" "$d/table.md" 15 "$line"
verified 15 152 aaaaa15 1; react 15 152 NoYume +1
changed "the last report is posted again"

# It wins over a missing report, which stderr still names. A is changed, B has no comment.
setup changedmissing; pr 15 MERGED
report 15 150 aaaaa15 9 1 0 0 0 0 0; edit 15 150 NoYume
chk bbbbb15 151 15 7 2 0 0 0 0 0
table
both "a changed report and a missing one"
table "$(saved 15 aaaaa15 9 1 0 0 - yes 'report missing' '  ')"
both "a changed report after a saved missing one"
gone 15 150
both "the changed one is deleted"
verified 15 151 bbbbb15 7; react 15 151 NoYume +1
marks "the missing one is posted and has a 👍"
marks "and on the next run"

# Saved rows that aren't read again.
setup changedkept; pr 41 MERGED; pr 42 MERGED
kept=$(saved 40 eeeee40 200 5 0 0 - yes 'report changed' ' #44 ')
table "$kept"
run --table "$d/table.md" --limit 2
want_rc "a saved changed row outside the limit" 0
has "a saved changed row outside the limit stays" "$d/table.md" "$kept"
check "a saved changed row outside the limit counts as wrong" grep -q '^Right: 0\. Wrong: 1\. ' "$d/table.md"
has "a saved changed row outside the limit is said" "$d/err" "${edited_line/15/40}"
check_not "and not called missing" grep -q 'a report is missing' "$d/err"

# --- A PR that can't be read for good, here because it has more commits than GitHub lists.
unreadable() { jq -nc --arg head "$(sha "$2")" '[range(250) | {sha: (("d" * 36) + (. + 1000 | tostring))}] + [{sha: $head}]' >"$d/commits-$1.json"; }
readable() { echo "[{\"sha\": \"$(sha "$2")\"}]" >"$d/commits-$1.json"; }
many() { printf "PR #%s could not be read: can't read the reports of PR #%s: PR #%s has 251 commits, over the 250 GitHub lists. %s" "$1" "$1" "$1" "$2"; }
stays="Its row is the saved one." blank="Its row has only ? until a run can read it."
# rows_of <file>: the PRs that have a row.
rows_of() { sed -n 's/^| #\([0-9]*\) .*/\1/p' "$1" | tr '\n' ' '; }
setup unread
for i in 61 62 63 64; do pr "$i" MERGED; done
report 61 610 aaaaa61 5 1 0 0 0 0 0; react 61 610 NoYume +1
report 62 620 aaaaa62 5 2 0 0 0 0 0; react 62 620 NoYume -1; unreadable 62 aaaaa62
report 63 630 aaaaa63 5 3 0 0 0 0 0; react 63 630 NoYume +1; unreadable 63 aaaaa63
kept=$(saved 62 bbbbb62 9 7 0 0 - yes 👍 ' ')
table "$kept"
for each in "a run" "the next one"; do
  run --table "$d/table.md"
  want_rc "unreadable PRs, $each" 0
  row "unreadable PRs, $each: the others are read" "$d/table.md" 61 "| #61 | aaaaa61 | $(ago 5) | 1 | 0 | 0 | - | yes | 👍 |  |"
  has "unreadable PRs, $each: a saved row stays byte for byte" "$d/table.md" "$kept"
  row "unreadable PRs, $each: with no saved row it is a row of ?" "$d/table.md" 63 "| #63 | ? | ? | ? | ? | ? | ? | ? |  |  |"
  check "unreadable PRs, $each: no other row" test "$(rows_of "$d/table.md")" = "63 62 61 "
  has "unreadable PRs, $each: the row of ? counts for nothing" "$d/table.md" "Right: 2. Wrong: 0. Not marked yet: 0. That makes 2 of the 20 reports that decide about the second stage."
  check "unreadable PRs, $each: the lines under the table" test "$(tail -n 3 "$d/table.md")" = $'\n'"- $(many 63 "$blank")"$'\n'"- $(many 62 "$stays")"
  check "unreadable PRs, $each: stderr" test "$(<"$d/err")" = "verify-tally: $(many 63 "$blank")"$'\n'"verify-tally: $(many 62 "$stays")"
done
# Without a table the line is on stdout too.
run
want_rc "unreadable PRs, with no table" 0
has "unreadable PRs, with no table: the line" "$d/out" "- $(many 62 "$blank")"
# Outside --limit nobody asks, and the row of ? stays and counts for nothing.
run --table "$d/table.md" --limit 1
row "a row of ? outside the limit" "$d/table.md" 63 "| #63 | ? | ? | ? | ? | ? | ? | ? |  |  |"
has "a row of ? outside the limit counts for nothing" "$d/table.md" "Right: 2. Wrong: 0. Not marked yet: 0. That makes 2 of the 20 reports that decide about the second stage."
# The last column can be filled while nobody can read the PR. It counts, and it is kept.
sed 's/^\(| #63 .*\)|  |$/\1| #70 |/' "$d/table.md" >"$d/new" && mv "$d/new" "$d/table.md"
run --table "$d/table.md"
row "a row of ? with a later fix" "$d/table.md" 63 "| #63 | ? | ? | ? | ? | ? | ? | ? |  | #70 |"
check "a row of ? with a later fix counts as wrong" grep -q '^Right: 2\. Wrong: 1\. ' "$d/table.md"
readable 62 aaaaa62; readable 63 aaaaa63
run --table "$d/table.md"
want_rc "readable again" 0
row "readable again: a real row, with the later fix" "$d/table.md" 63 "| #63 | aaaaa63 | $(ago 5) | 3 | 0 | 0 | - | yes | 👍 | #70 |"
row "readable again: the saved row is built again too" "$d/table.md" 62 "| #62 | bbbbb62 | $(ago 9) | 7 | 0 | 0 | - | yes | report missing | |"
check_not "readable again: no line under the table" grep -q 'could not be read' "$d/table.md"
check_not "readable again: none on stderr" grep -q 'could not be read' "$d/err"

# A row of ? for a PR that turns out to have no report goes. One whose comment is gone by then is a missing report.
setup unreadnone; pr 65 MERGED; pr 66 MERGED; pr 67 MERGED
report 65 650 aaaaa65 5 1 0 0 0 0 0; react 65 650 NoYume +1
report 67 670 aaaaa67 5 1 0 0 0 0 0
STUB_FAIL=issues/66/comments run --table "$d/table.md"
row "comments that can't be read: a row of ?" "$d/table.md" 66 "| #66 | ? | ? | ? | ? | ? | ? | ? |  |  |"
STUB_FAIL=issues/67/comments run --table "$d/table.md"
norow "a PR with no report has no row once it is read" "$d/table.md" 66
row "a PR with a saved row keeps it" "$d/table.md" 67 "| #67 | aaaaa67 | $(ago 5) | 1 | 0 | 0 | - | yes |  |  |"
rm -f "$d/table.md"; STUB_FAIL=issues/67/comments run --table "$d/table.md"
gone 67 670
run --table "$d/table.md"
row "a report deleted while its PR had a row of ?" "$d/table.md" 67 "| #67 | aaaaa67 | $(ago 5) | 1 | 0 | 0 | - | yes | report missing |  |"

# A row of ? with a later fix stays when the PR can be read and has no report. An open PR counts for nothing yet.
setup unreadfixed; pr 65 MERGED; pr 66 MERGED; pr 67 OPEN
kept="| #66 | ? | ? | ? | ? | ? | ? | ? |  |#70 |"
table "| #67 | ? | ? | ? | ? | ? | ? | ? |  | #71 |" "$kept" "| #65 | ? | ? | ? | ? | ? | ? | ? |  |   |"
for each in "a run" "the next one"; do
  run --table "$d/table.md"
  want_rc "a later fix and no report, $each" 0
  check "a later fix and no report, $each: the row stays and the one with no fix goes" test "$(rows_of "$d/table.md")" = "67 66 "
  has "a later fix and no report, $each: byte for byte" "$d/table.md" "$kept"
  has "a later fix and no report, $each: it counts as wrong, the open one doesn't" "$d/table.md" \
    "Right: 0. Wrong: 1. Not marked yet: 0. That makes 1 of the 20 reports that decide about the second stage. Not in these: 1 PR that is open or has no claim that held or was contradicted."
done
report 66 660 aaaaa66 5 1 0 0 0 0 0
run --table "$d/table.md"
row "a later fix, and then a report: a real row with the fix" "$d/table.md" 66 "| #66 | aaaaa66 | $(ago 5) | 1 | 0 | 0 | - | yes |  |#70 |"

# A PR with no report is nearly always readable. It doesn't hide that no PR with one could be read.
setup unreadall; pr 65 MERGED; pr 66 MERGED; pr 67 MERGED
report 66 660 aaaaa66 5 1 0 0 0 0 0; react 66 660 NoYume -1
table "$(saved 66 aaaaa66 5 1 0 0 - yes 👍 '  ')"; cp "$d/table.md" "$d/before.md"
STUB_FAIL=graphql run --table "$d/table.md"
want_rc "no PR with a report can be read, and others can" 1
check "no PR with a report can be read, and others can: the file is as it was" cmp -s "$d/table.md" "$d/before.md"
has "no PR with a report can be read, and others can: it says so" "$d/err" "verify-tally: not one PR with a report could be read, so nothing is written. PR #66: can't read the reports of PR #66: can't read PR #66's force-pushes: gh: Server Error (HTTP 500)"
# PR 67 fails before the script knows whether it has a report. It may be the only one that has.
rm "$d/comments-66.json" "$d/table.md"
STUB_FAIL=issues/67/comments run --table "$d/table.md"
want_rc "the one PR that may have a report can't be read" 1
check_not "the one PR that may have a report can't be read: no file" test -e "$d/table.md"
has "the one PR that may have a report can't be read: it says so" "$d/err" "verify-tally: not one PR with a report could be read, so nothing is written. PR #67: can't list the comments of PR #67: gh: Server Error (HTTP 500)"
run --table "$d/table.md"
want_rc "no PR has a report, and all can be read" 0
# A saved row that the run doesn't look at is no PR that was read.
table "$(saved 60 aaaaa60 5 1 0 0 - yes 👍 '  ')"; cp "$d/table.md" "$d/before.md"
STUB_FAIL=issues/67/comments run --table "$d/table.md"
want_rc "a saved row outside the list is no PR that was read" 1
check "a saved row outside the list is no PR that was read: the file is as it was" cmp -s "$d/table.md" "$d/before.md"

# An open PR counts for nothing yet, whatever its saved row says.
setup unreadopen; pr 65 MERGED; pr 68 OPEN
report 65 650 aaaaa65 5 1 0 0 0 0 0
report 68 680 aaaaa68 5 1 0 0 0 0 0; unreadable 68 aaaaa68
table "$(saved 68 aaaaa68 5 1 0 0 - yes 👎 '  ')"
run --table "$d/table.md"
has "an open PR that can't be read counts for nothing" "$d/table.md" \
  "Right: 0. Wrong: 0. Not marked yet: 1. That makes 0 of the 20 reports that decide about the second stage. Not in these: 1 PR that is open or has no claim that held or was contradicted."

# Data of one PR that has another shape, and a young report with no check, stop no other PR either.
setup unreadshape; for i in 65 71 72 73; do pr "$i" MERGED; done
report 65 650 aaaaa65 5 1 0 0 0 0 0
verified 71 710 aaaaa71 5; chk aaaaa71 710 71 5 1 0 0 0 0 0 '.state.counts.confirmed = "1"'
verified 72 720 aaaaa72 5
verified 73 730 aaaaa73 5; jq -c 'map(.created_at = null)' "$d/comments-73.json" >"$d/new" && mv "$d/new" "$d/comments-73.json"
run --table "$d/table.md"
want_rc "PRs with odd data" 0
check "PRs with odd data: a row each" test "$(rows_of "$d/table.md")" = "73 72 71 65 "
check "PRs with odd data: three rows of ?" test "$(grep -c '| ? | ? | ? | ? | ? | ? | ? |  |  |$' "$d/table.md")" = 3
has "a young report with no check: the reason" "$d/err" "verify-tally: PR #72 could not be read: its report on aaaaa72 has no check, though it is not more than 80 days old. $blank"
has "a count that is no number: the reason" "$d/err" "verify-tally: PR #71 could not be read: can't read the checks of PR #71. $blank"
check "a comment with no day: a reason" grep -q '^verify-tally: PR #73 could not be read: [^ ].*\. Its row has only ?' "$d/err"

# --- Nothing is written, and the arguments.
cat "$tmp"/*/log >"$tmp/calls"
check_not "no case writes to GitHub" grep -qE -- '^api [^g].* (-X|--method|-f|-F|--field|--raw-field|--input)( |$)' "$tmp/calls"
check_not "nor asks GraphQL to" grep -q mutation "$tmp/calls"
setup args
rc=0; PATH="$stub:$PATH" STUB_DIR=$d "$script" not-a-repo >"$d/out" 2>"$d/err" || rc=$?
want_rc "a repo that is not owner/name" 1
check_not "and gh is never called" test -s "$d/log"
run --help
check "--help prints the whole opening comment" test "$(tail -n 1 "$d/out")" = "$(awk 'NR > 1 && !/^#/ { print last; exit } { last = $0 }' "$script")"
run --limit 0
want_rc "--limit 0" 1
run --nope
want_rc "an unknown option" 1

finished=1
if (( fail )); then printf '%s of %s verify-tally checks failed\n' "$fail" "$n"; exit 1; fi
printf '%s of %s verify-tally checks pass\n' "$n" "$n"

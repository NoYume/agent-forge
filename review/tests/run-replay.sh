#!/usr/bin/env bash
# Tests for review/review-replay. No model and no GitHub: the CLI is the stub the review's tests use
# (review-cases/claude), and gh and curl are the stubs in review-cases/bin. The real review-read runs
# under the script, so the tests cover the call the replay makes.
# REPLAY picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
script=${REPLAY:-$here/../review-replay}
cases=$here/replay-cases
claude=$here/review-cases/claude
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT
unset STUB_FAIL STUB_CLAUDE GH_TOKEN GITHUB_TOKEN

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
# check_not wants the command to fail with status 1: a status above 1 is an error in the command (a
# rejected grep pattern, a missing file), and asserts nothing.
check_not() { local name=$1 r=0; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || r=$?; (( r == 1 )) || bad "$name (exit $r)"; }
want_rc() { n=$((n + 1)); (( rc == $2 )) || bad "$1: exit $rc, want $2  $(head -c 300 "$d/err" 2>/dev/null | tr '\n' ' ')"; }
has() { check "$1" grep -qxF -- "$3" "$2"; }
calls() { if [[ -f $d/claude.calls ]]; then wc -l <"$d/claude.calls" | tr -d ' '; else echo 0; fi; }

# setup <name>: a stub folder with a copy of the two rows and the list the stub answers with.
setup() {
  d=$tmp/$1
  mkdir -p "$d"; rm -f "$d/claude.calls"
  rm -rf "$d/rows"; cp -R "$cases/rows" "$d/rows"
  cp "$cases/list.json" "$d/list.json"
}
# run [VAR=value ...] -- <arguments>: runs the script. stdout and stderr go to $d/out and $d/err.
run() {
  local envs=()
  while [[ $1 != -- ]]; do envs+=("$1"); shift; done
  shift; rc=0
  env STUB_DIR="$d" REVIEW_CLAUDE="$claude" ${envs[@]+"${envs[@]}"} "$script" "$@" >"$d/out" 2>"$d/err" || rc=$?
}
row_a="| a-review | review | A report with one finding still open | f1 fixed, f2 open | 1 important, 2 nit | true |  |"
row_b="| b-settle | settle | Replies only / no report | f1 fixed, f2 open | 1 important, 2 nit | true |  |"

# --- Two rows, one of each plan.
setup two
run -- --rows "$d/rows"
want_rc "a replay of two rows" 0
has "a review row" "$d/out" "$row_a"
has "a settle row, with the pipe in its note shown as a slash" "$d/out" "$row_b"
check "the first line names the model and the CLI's version" grep -q '^Replay of the review.s second call: 2 rows, model claude-sonnet-5-6, CLI 2\.1\.0 (Claude Code)\.$' "$d/out"
check "the CLI ran once for its version and once for each row" test "$(calls)" = 3
# The stub keeps the last call's input, so the report is checked on a run of the review row alone,
# with a word that is in the report and nowhere else.
setup report
rm -rf "$d/rows/b-settle"
printf 'Only the report says pelican.\n' >>"$d/rows/a-review/report.txt"
run -- --rows "$d/rows"
want_rc "a replay of the review row alone" 0
check "the second call got the row's report" grep -q 'Only the report says pelican' "$d/claude.in"
setup two
run -- --rows "$d/rows" --model claude-opus-5-5
check "--model reaches the first line" grep -q ', model claude-opus-5-5, CLI ' "$d/out"
check "and the call" grep -qx 'arg claude-opus-5-5' "$d/claude.args"

# --- What the last push changed: a row may hold it, and the new cell shows what the call said of it.
setup push
rm -rf "$d/rows/b-settle"
run -- --rows "$d/rows"
want_rc "a row without a push.diff still runs" 0
check_not "and its call has no part on the push" grep -qx '## What changed since the last review' "$d/claude.in"
printf 'diff --git a/src/a.ts b/src/a.ts\n--- a/src/a.ts\n+++ b/src/a.ts\n@@ -1 +1 @@\n+a pelican\n' >"$d/rows/a-review/push.diff"
run -- --rows "$d/rows"
want_rc "a row with a push.diff" 0
check "a row's push.diff reaches the call" grep -qx '> +a pelican' "$d/claude.in"
jq '.findings |= (map(select(.ref != "new")) + [(map(select(.ref == "new"))[0]) | (. + {from_push: true, returns: null}), (. + {from_push: false, returns: "f1"})])' \
  "$cases/list.json" >"$d/list.json"
run -- --rows "$d/rows"
has "the new cell names a finding the push caused and one that returns" "$d/out" \
  "| a-review | review | A report with one finding still open | f1 fixed, f2 open | 1 important (from push), 1 important (returns f1) | true |  |"
jq '.findings |= map(if .ref == "new" and .severity == "important" then . + {from_push: true, returns: "f1"} else . + {from_push: null, returns: null} end)' \
  "$cases/list.json" >"$d/list.json"
run -- --rows "$d/rows"
has "a marked finding follows the plain counts, and may carry both marks" "$d/out" \
  "| a-review | review | A report with one finding still open | f1 fixed, f2 open | 2 nit, 1 important (from push, returns f1) | true |  |"

# --- The saved table: the owner's column is carried by row name, and the script writes the file.
setup saved
t=$d/replay.md
run -- --rows "$d/rows" --table "$t"
want_rc "--table on a file that does not exist" 0
has "it writes the file" "$t" "$row_a"
has "and says so" "$d/out" "review-replay: wrote 2 rows to $t"
sed "s/^\(| a-review .*\)|  |\$/\1| agree |/" "$t" >"$t.new" && mv "$t.new" "$t"
cp -R "$d/rows/b-settle" "$d/rows/c-new"
run -- --rows "$d/rows" --table "$t"
want_rc "a second run with --table" 0
has "the owner's answer is carried" "$t" "| a-review | review | A report with one finding still open | f1 fixed, f2 open | 1 important, 2 nit | true | agree |"
has "a row the saved table lacks has an empty cell" "$t" "| c-new | settle | Replies only / no report | f1 fixed, f2 open | 1 important, 2 nit | true |  |"
has "a row he left empty stays empty" "$t" "$row_b"
# A row he ended without its closing pipe still carries his answer.
sed "s/^\(| b-settle .*\)|  |\$/\1| no: f2 was fixed/" "$t" >"$t.new" && mv "$t.new" "$t"
check "the edit left the row open-ended" grep -q '| true | no: f2 was fixed$' "$t"
run -- --rows "$d/rows" --table "$t"
has "an answer in a row with no closing pipe is carried" "$t" "| b-settle | settle | Replies only / no report | f1 fixed, f2 open | 1 important, 2 nit | true | no: f2 was fixed |"
# When the call answers differently, his answer was about the old one: it is kept and marked.
jq '.findings[0].state = "wrong"' "$cases/list.json" >"$d/list.json"
run -- --rows "$d/rows" --table "$t"
want_rc "a run in which the answers changed" 0
has "an agree on an answer that changed is marked" "$t" "| a-review | review | A report with one finding still open | f1 wrong, f2 open | 1 important, 2 nit | true | answer changed; was: agree |"
has "and so is a correction" "$t" "| b-settle | settle | Replies only / no report | f1 wrong, f2 open | 1 important, 2 nit | true | answer changed; was: no: f2 was fixed |"
has "an empty cell stays empty" "$t" "| c-new | settle | Replies only / no report | f1 wrong, f2 open | 1 important, 2 nit | true |  |"
run -- --rows "$d/rows" --table "$t"
has "a second run with the same answers marks nothing twice" "$t" "| a-review | review | A report with one finding still open | f1 wrong, f2 open | 1 important, 2 nit | true | answer changed; was: agree |"
cp "$cases/list.json" "$d/list.json"
run -- --rows "$d/rows" --table "$t"
sed "s/^\(| a-review .*\)| answer changed; was: agree |\$/\1| agree |/" "$t" >"$t.new" && mv "$t.new" "$t"
# A failed call is no new answer: the cell is carried as it is.
rm -f "$d/claude.calls"   # the stub counts calls from the start of the folder
run STUB_CLAUDE=ok,exit1,exit1,ok -- --rows "$d/rows" --table "$t"
check "a row whose call failed keeps his answer unmarked" grep -q '^| a-review | review | A report with one finding still open | error: .* | agree |$' "$t"
run -- --rows "$d/rows" --table "$t"
has "and so does the run after it" "$t" "| a-review | review | A report with one finding still open | f1 fixed, f2 open | 1 important, 2 nit | true | agree |"
cp "$t" "$d/before.md"
run STUB_CLAUDE=ok,exit1 -- --rows "$d/rows" --table "$t"
want_rc "a run in which every call fails" 1
check "leaves the file unchanged" cmp -s "$t" "$d/before.md"
check "and leaves no temp file beside it" test "$(find "$d" -maxdepth 1 -name 'replay.md*' | wc -l | tr -d ' ')" = 1

# A failed call keeps the last real answer beside the error, so his answer is still compared with it.
failed_row() { grep -q "^| a-review | review | A report with one finding still open | error: .*; last answer: f1 fixed, f2 open | 1 important, 2 nit | true | agree |\$" "$t"; }
rm -f "$d/claude.calls"
run STUB_CLAUDE=ok,exit1,exit1,ok -- --rows "$d/rows" --table "$t"
check "a failed call keeps the last answer beside the error" failed_row
rm -f "$d/claude.calls"
run STUB_CLAUDE=ok,exit1,exit1,ok -- --rows "$d/rows" --table "$t"
check "and so does a second failed call" failed_row
jq '.findings[0].state = "wrong"' "$cases/list.json" >"$d/list.json"
run -- --rows "$d/rows" --table "$t"
has "an agree on an answer that changed across a failed call is marked" "$t" "| a-review | review | A report with one finding still open | f1 wrong, f2 open | 1 important, 2 nit | true | answer changed; was: agree |"

# --- A saved table the script can't carry over in full is refused before any call.
# refused <name> <word the message must hold>: runs with --table and wants the file left alone.
refused() {
  cp "$t" "$d/before.md"
  run -- --rows "$d/rows" --table "$t"
  want_rc "$1" 1
  check "$1: the message says what is wrong" grep -q -- "$2" "$d/err"
  check "$1: the file is unchanged" cmp -s "$t" "$d/before.md"
  check "$1: the CLI is never called" test "$(calls)" = 0
}
saved_table() { # saved_table <name>: two rows, a saved table with his answer on the first
  setup "$1"; t=$d/replay.md
  run -- --rows "$d/rows" --table "$t"
  sed "s/^\(| a-review .*\)|  |\$/\1| agree |/" "$t" >"$t.new" && mv "$t.new" "$t"
  rm -f "$d/claude.calls"
}
saved_table renamed
mv "$d/rows/a-review" "$d/rows/a-renamed"
refused "a saved row whose folder is gone" a-review
saved_table note
printf '\nMy own note.\n' >>"$t"
refused "a line that is no row" 'line 8'
saved_table short
sed 's/^| a-review .*/| a-review | review | agree |/' "$t" >"$t.new" && mv "$t.new" "$t"
refused "a row with cells missing" 'line 5'
saved_table twice
grep '^| a-review ' "$t" >"$d/again"; cat "$d/again" >>"$t"
refused "a row listed twice" a-review
saved_table crlf
sed 's/$/'$'\r''/' "$t" >"$t.new" && mv "$t.new" "$t"
run -- --rows "$d/rows" --table "$t"
want_rc "a saved table with CRLF line ends" 0
has "keeps his answer" "$t" "| a-review | review | A report with one finding still open | f1 fixed, f2 open | 1 important, 2 nit | true | agree |"

# --- One failing row does not stop the others.
setup failing
run STUB_CLAUDE=ok,exit1,exit1,ok -- --rows "$d/rows"
want_rc "a run with one failed call" 1
check "the failed row says error" grep -q '^| a-review | review | A report with one finding still open | error: ' "$d/out"
has "the next row still prints" "$d/out" "$row_b"

# --- Rows that are refused before anything is read or called.
setup dotdot
mkdir "$d/elsewhere"; cp -R "$d/rows/a-review" "$d/elsewhere/x"
ln -s ../elsewhere/x "$d/rows/linked"
run -- --rows "$d/rows"
want_rc "a row folder that is a symlink" 1
check "is named" grep -q 'linked' "$d/err"
check "and the CLI is never called" test "$(calls)" = 0
setup badname
mv "$d/rows/a-review" "$d/rows/A_review"
run -- --rows "$d/rows"
want_rc "a row name with other characters" 1
check "and the CLI is never called" test "$(calls)" = 0
setup symlink
rm "$d/rows/a-review/report.txt"; ln -s /etc/hosts "$d/rows/a-review/report.txt"
run -- --rows "$d/rows"
want_rc "a row with a symlinked report" 1
check "is named" grep -q 'a-review' "$d/err"
check "and the CLI is never called" test "$(calls)" = 0
check_not "and nothing is printed" test -s "$d/out"
setup noreport
rm "$d/rows/a-review/report.txt"
run -- --rows "$d/rows"
want_rc "a review row with no report" 1
check "and the CLI is never called" test "$(calls)" = 0
setup settleonly
rm -rf "$d/rows/a-review"
run -- --rows "$d/rows"
want_rc "a settle row with no report runs" 0
has "and prints its row" "$d/out" "$row_b"
setup badplan
printf 'everything' >"$d/rows/a-review/plan"
run -- --rows "$d/rows"
want_rc "a plan that is neither review nor settle" 1
setup norows
rm -rf "$d/rows"/*
run -- --rows "$d/rows"
want_rc "a rows folder with no row" 1
run -- --nope
want_rc "an unknown option" 1

# --- --capture: a row from an open PR. The fixtures are the review tests' own: PR 7 of o/r, a checkout
# whose origin/HEAD holds a REVIEW.md, and the archives of the head and the base.
capcase() {
  setup "$1"
  cp "$here/apply-cases/api"/* "$d/"; mkdir -p "$d/checks"; : >"$d/log"
  jq '.user = {login: "author"} | .draft = false | .head.repo = {full_name: "o/r"} | .base.repo += {full_name: "o/r", owner: {login: "o"}} | .base.sha = "ba5e00" | .number = 7' \
    "$here/apply-cases/api/pr.json" >"$d/pr.json"
  mkdir -p "$d/src/o-r-abc123/src" "$d/src/o-r-ba5e00/src"
  echo 'export const a = 2' >"$d/src/o-r-abc123/src/a.ts"
  echo 'export const a = 1' >"$d/src/o-r-ba5e00/src/a.ts"
  tar -czf "$d/tarball.abc123" -C "$d/src" o-r-abc123
  tar -czf "$d/tarball.ba5e00" -C "$d/src" o-r-ba5e00
  git -c init.defaultBranch=main init -q "$d/checkout"
  echo 'Do not report findings in ignored/.' >"$d/checkout/REVIEW.md"
  git -C "$d/checkout" add REVIEW.md
  local tree sha
  tree=$(git -C "$d/checkout" write-tree)
  sha=$(git -C "$d/checkout" -c user.name=t -c user.email=t@example.com commit-tree "$tree" -m rules)
  git -C "$d/checkout" update-ref refs/remotes/origin/main "$sha"
  git -C "$d/checkout" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  git -C "$d/checkout" remote add origin "${2:-https://github.com/o/r.git}"
  printf '%s' "$sha" >"$d/rules-sha"
  rm -f "$d/list.json"
}
# cap <arguments>: runs --capture from the checkout, with the stubs for gh and curl.
cap() {
  rc=0
  ( cd "$d/checkout" && env PATH="$here/review-cases/bin:$PATH" STUB_DIR="$d" GH_TOKEN=ghs_readToken REVIEW_CLAUDE="$claude" \
      "$script" --capture "$@" ) >"$d/out" 2>"$d/err" || rc=$?
}
capcase capture
cap o/r 7 pr-7-review --about 'A plain PR | with a pipe' --rows "$d/rows"
want_rc "--capture" 0
r=$d/rows/pr-7-review
check "it writes the five files" test -s "$r/input.json" -a -s "$r/raw.diff" -a -s "$r/report.txt" -a -f "$r/plan" -a -f "$r/about"
check "and nothing else" test "$(ls "$r" | wc -l | tr -d ' ')" = 5
check "the plan is review" test "$(cat "$r/plan")" = review
check "the note is one line with no pipe" test "$(cat "$r/about")" = 'A plain PR / with a pipe'
check "the input names the PR's head" test "$(jq -r .head "$r/input.json")" = abc123
check "the report is the review's" grep -q 'Followed REVIEW.md' "$r/report.txt"
check "/code-review ran once" test "$(calls)" = 1
check "at the level medium" grep -q '^arg /code-review medium ' "$d/claude.args"
check_not "the model never saw the GitHub token" grep -q '^gh-token set' "$d/claude.args"
cap o/r 7 pr-7-review --about 'again' --rows "$d/rows"
want_rc "--capture onto a name that exists" 1
check "changes nothing" test "$(cat "$r/about")" = 'A plain PR / with a pipe'
check "and calls no model" test "$(calls)" = 1

# A PR with an earlier review: the row keeps what changed since the commit that review read.
capcase later
mkdir -p "$d/src/o-r-1a57ed/src"
echo 'export const a = 3' >"$d/src/o-r-1a57ed/src/app.ts"
mkdir -p "$d/src/o-r-abc123/src" "$d/src/o-r-abc123/public"; echo 'export const a = 4' >"$d/src/o-r-abc123/src/app.ts"
# The PR's other files. The push's diff is made only when the head has each file the PR adds.
echo logo >"$d/src/o-r-abc123/public/logo.png"; echo 'export const b = 1' >"$d/src/o-r-abc123/src/new.ts"
echo 'export const b = 0' >"$d/src/o-r-1a57ed/src/old.ts" # src/new.ts is a rename of it
tar -czf "$d/tarball.abc123" -C "$d/src" o-r-abc123
tar -czf "$d/tarball.1a57ed" -C "$d/src" o-r-1a57ed
jq -cn '{v: 1, pr: 7, base: "dev", head: "abc123", run: 70, verdict: "pass", cause: "clean", mode: "observe", level: "medium",
    reviewed: {head: "1a57ed", files: {}}, next_id: 1, findings: [], notes: {nits: [], pre_existing: [], not_checked: "", left_out: 0}, signoff: null}
  | {total_count: 1, check_runs: [{id: 20, name: "review verdict", status: "completed", app: {slug: "code-review-penguin"},
      output: {title: "t", summary: "s", text: tojson}}]}' >"$d/checks/abc123.json"
cap o/r 7 later-review --about 'A second review' --rows "$d/rows"
want_rc "--capture of a PR an earlier review read" 0
check "the row keeps the push's diff" grep -qx '+export const a = 4' "$d/rows/later-review/push.diff"

# --capture runs only from a clone of the PR's repo: the review takes REVIEW.md from the clone.
capcase otherclone https://github.com/o/another.git
cap o/r 7 wrong-clone --about 'x' --rows "$d/rows"
want_rc "--capture from a clone of another repo" 1
check "says which repo the folder is" grep -q 'o/another' "$d/err"
check "reads nothing from GitHub" test ! -s "$d/log"
check "and calls no model" test "$(calls)" = 0
check "and makes no row" test ! -e "$d/rows/wrong-clone"
capcase noclone
git -C "$d/checkout" remote remove origin
cap o/r 7 no-clone --about 'x' --rows "$d/rows"
want_rc "--capture from a folder with no origin" 1
capcase sshclone git@github.com:O/R.git
cap o/r 7 ssh-clone --about 'x' --rows "$d/rows"
want_rc "--capture from a clone over ssh, whatever the case of the name" 0

capcase settle
cap o/r 7 pr-7-settle --about 'Replies only' --settle --rows "$d/rows"
want_rc "--capture --settle" 0
r=$d/rows/pr-7-settle
check "it writes four files" test -s "$r/input.json" -a -s "$r/raw.diff" -a -f "$r/plan" -a -f "$r/about" -a ! -e "$r/report.txt"
check "the plan is settle" test "$(cat "$r/plan")" = settle
check "and /code-review never ran" test "$(calls)" = 0

capcase capargs
cap o/r 7 Bad_Name --about 'x' --rows "$d/rows"
want_rc "--capture with a name that has other characters" 1
cap o/r 7 no-about --rows "$d/rows"
want_rc "--capture with no --about" 1
cap o/r 7 bad-level --about 'x' --level low --rows "$d/rows"
want_rc "--capture at the level low" 1
cap o/r seven some-row --about 'x' --rows "$d/rows"
want_rc "--capture with a PR that is not a number" 1
check "none of them made a row" test "$(ls "$d/rows" | wc -l | tr -d ' ')" = 2
STUB_FAIL='GET repos/o/r/tarball/abc123' cap o/r 7 half-done --about 'x' --rows "$d/rows"
want_rc "--capture when GitHub fails" 1
check "leaves no row behind" test ! -e "$d/rows/half-done" -a "$(ls -A "$d/rows" | wc -l | tr -d ' ')" = 2

finished=1
if (( fail )); then printf '%s of %s replay checks failed\n' "$fail" "$n"; exit 1; fi
printf '%s of %s replay checks pass\n' "$n" "$n"

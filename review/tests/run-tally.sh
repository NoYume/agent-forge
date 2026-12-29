#!/usr/bin/env bash
# Tests for review/review-tally. Nothing here talks to GitHub: gh is the stub in tally-cases/bin, which
# serves the PRs in tally-cases/prs.json and the records in tally-cases/record-<n>.json. The real
# checks script reads the records through that stub, so the tests cover the path the tally takes.
# TALLY picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
script=${TALLY:-$here/../review-tally}
cases=$here/tally-cases
stub=$cases/bin
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT
unset STUB_FAIL STUB_SAYS

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
# check_not wants the command to fail with status 1: a status above 1 is an error in the command (a
# rejected grep pattern, a missing file), and asserts nothing.
check_not() { local name=$1 r=0; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || r=$?; (( r == 1 )) || bad "$name (exit $r)"; }
want_rc() { n=$((n + 1)); (( rc == $2 )) || bad "$1: exit $rc, want $2  $(head -c 300 "$d/err" 2>/dev/null | tr '\n' ' ')"; }
# has <name> <file> <line>: the file holds exactly that line.
has() { check "$1" grep -qxF -- "$3" "$2"; }
hasnt() { check_not "$1" grep -qxF -- "$3" "$2"; }
# What a row shows in place of a text: thread <pr> <comment id>, or review <commit>.
thread() { printf 'see [its thread](https://github.com/NoYume/x/pull/%s#discussion_r%s)' "$1" "$2"; }
review() { printf 'see the review of %s' "$1"; }

# setup <name> <pr>...: a stub folder that serves those PRs, each with its record when the fixtures have one.
setup() {
  d=$tmp/$1; shift
  mkdir -p "$d"; : >"$d/log"
  jq --argjson ns "$(printf '%s\n' "$@" | jq -s '.')" '[.[] | select(.number as $n | $ns | index($n))]' "$cases/prs.json" >"$d/prs.json"
  local p
  for p in "$@"; do
    rm -f "$d/record-$p.json"
    [[ ! -f $cases/record-$p.json ]] || cp "$cases/record-$p.json" "$d/record-$p.json"
  done
}
run() { rc=0; PATH="$stub:$PATH" STUB_DIR=$d "$script" "$@" >"$d/out" 2>"$d/err" || rc=$?; }

# --- One run with no saved table: five PRs, four with a record.
setup first 104 103 102 101 100
run NoYume/x
want_rc "a first run" 0
o=$d/out
has "an open finding didn't matter" "$o" "| #104 | f1 | important | src/a.sh:12 | didn't matter | 2 | $(thread 104 11) |  |"
has "a fixed finding" "$o" "| #104 | f2 | important | src/b.sh:3 | fixed | 1 | $(thread 104 12) |  |"
has "a finding fixed by a reply" "$o" "| #104 | f3 | important | src/c.sh:4 | fixed, by reply | 1 | $(thread 104 13) |  |"
has "a wrong finding" "$o" "| #104 | f4 | important | src/d.sh:5 | wrong | 1 | $(thread 104 14) |  |"
has "an intentional finding" "$o" "| #104 | f5 | important | src/e.sh:6 | intentional | 1 | $(thread 104 15) |  |"
has "a dismissed finding" "$o" "| #104 | f6 | important | src/f.sh:7 | dismissed by the author | 3 | $(thread 104 16) |  |"
has "a finding open at the sign-off has no outcome" "$o" "| #104 | f7 | important | src/g.sh:8 |  | 3 | $(thread 104 17) |  |"
has "a nit open at the sign-off has no outcome" "$o" "| #104 | f8 | nit | src/h.sh:9 |  | 0 | $(thread 104 18) |  |"
check_not "a finding never posted has no row" grep -q '| f9 |' "$o"
has "a clean PR has one row" "$o" "| #103 | - | - | - | clean | - | - |  |"
has "a PR signed off with no review has one row" "$o" "| #102 | - | - | - | signed off, no review | - | - |  |"
has "an old record's finding reads with 0 rounds" "$o" "| #101 | f1 | important | lib/x.sh:3 | fixed | 0 | $(thread 101 21) |  |"
check_not "a PR with no record has no row" grep -q '^| #100 ' "$o"
has "a PR with no record is named under the tables" "$o" "No record: #100"
has "the PR table: the most rounds and the hold come from the findings, since a sign-off zeroes the PR's own" "$o" "| #104 | 3 | yes | 1 | 3 | no | ? |"
has "the PR table: a clean PR" "$o" "| #103 | 0 | no | 0 | 0 | no | ? |"
has "the PR table: signed off with no review" "$o" "| #102 | 0 | no | 0 | 0 | signed off | ? |"
has "the PR table: an old record reads as zero" "$o" "| #101 | 0 | no | 0 | 0 | no | ? |"
has "the first line names the listed findings too" "$o" "Review tally of NoYume/x: what happened to each finding the review posted or listed on a PR merged into dev, read from the review's records."
has "the two headings" "$o" "## Findings"
has "the second heading" "$o" "## PRs"
has "the PR table's head ends in the count of reviews" "$o" "| PR | most rounds | held | never posted | notes | no review | reviews |"
has "the totals line" "$o" "Totals: 4 PRs. Findings: 3 fixed (1 by reply), 1 wrong, 1 intentional, 1 dismissed by the author, 1 didn't matter, 2 left for the owner, 0 listed (0 fixed later). PRs by the most rounds on a finding: 3 at 0, 0 at 1, 0 at 2, 1 at 3 or more. PRs held: 1. Withdrawn on a reply: 3 (0 agreed). Dismissed by the author: 1 (0 agreed). Signed off with no review: 1. Merged with no review and no sign-off: 0. Findings never posted: 1. Nits and Pre-existing notes: 3. Reverts among the 5 merged PRs read: 1. Later fixes: not counted."
has "a fix PR is a candidate" "$o" "Candidates for the eval: #104"
check "every table row is one line of eight or seven cells" awk -F'|' '/^\| #/ && NF != 10 && NF != 9 { bad = 1 } END { exit bad }' "$o"

# --- A PR whose only finding was never posted.
setup unposted 106
run NoYume/x
want_rc "a PR with one unposted finding" 0
has "it gets the clean row" "$d/out" "| #106 | - | - | - | clean | - | - |  |"
has "and counts the finding as never posted" "$d/out" "| #106 | 0 | no | 1 | 0 | no | ? |"

# --- A PR that merged with no review and no sign-off is not called signed off.
setup unsigned 107 103
run NoYume/x
want_rc "a PR whose review failed and nobody signed" 0
has "its row says no review" "$d/out" "| #107 | - | - | - | no review | - | - |  |"
has "the PR table says unsigned" "$d/out" "| #107 | 0 | no | 0 | 0 | unsigned | ? |"
check "the totals count it apart from the signed-off ones" grep -q 'Signed off with no review: 0\. Merged with no review and no sign-off: 1\.' "$d/out"

# --- A review ran on a PR whose record had to go without the files it saw.
setup cut 107 103
jq '.reviewed = {head: "a107", files: null}' "$d/record-107.json" >"$d/new.json" && mv "$d/new.json" "$d/record-107.json"
run NoYume/x
want_rc "a PR whose record has no files" 0
has "its row doesn't say that no review ran" "$d/out" "| #107 | - | - | - | clean | - | - |  |"
has "nor does the PR table" "$d/out" "| #107 | 0 | no | 0 | 0 | no | ? |"

# --- Late findings: listed ones have a row like posted ones, and the PR table counts the reviews.
setup late 108 104
h108=$(jq -r '.[] | select(.number == 108) | .headRefOid' "$d/prs.json")
e108=$(printf 'e108%.0s' $(seq 10))   # the commit before it, when a test gives it a record
run NoYume/x
want_rc "a PR with late findings" 0
o=$d/out
has "a listed finding" "$o" "| #108 | f1 | important | src/k.sh:4 | listed | 0 | $(review "$h108") |  |"
has "a listed finding fixed by a later push" "$o" "| #108 | f2 | important | src/l.sh:5 | listed, fixed | 0 | $(review "$h108") |  |"
has "a listed finding that got a thread is like any posted one" "$o" "| #108 | f3 | important | src/m.sh:6 | didn't matter | 0 | $(thread 108 21) |  |"
has "the PR table: no listed finding counts as never posted, and the reviews are counted" "$o" "| #108 | 0 | no | 0 | 0 | no | 3 |"
has "a record with no count of reviews shows ?" "$o" "| #104 | 3 | yes | 1 | 3 | no | ? |"
has "the totals count the listed ones apart from the fixed" "$o" "Totals: 2 PRs. Findings: 2 fixed (1 by reply), 1 wrong, 1 intentional, 1 dismissed by the author, 2 didn't matter, 2 left for the owner, 2 listed (1 fixed later). PRs by the most rounds on a finding: 1 at 0, 0 at 1, 0 at 2, 1 at 3 or more. PRs held: 1. Withdrawn on a reply: 3 (0 agreed). Dismissed by the author: 1 (0 agreed). Signed off with no review: 0. Merged with no review and no sign-off: 0. Findings never posted: 1. Nits and Pre-existing notes: 3. Reverts among the 2 merged PRs read: 0. Later fixes: not counted."

# --- A late finding that blocked and got no thread has the outcome of its state, not "listed".
setup unthreaded 108
jq -c '.findings += [["open", "overridden", "wrong"] | to_entries[] | {id: "f\(.key + 4)", state: .value, late: true, severity: "important",
    path: "src/n.sh", line: (.key + 7), text: "Blocked with no thread.", rounds: 0, comment: null}]' "$cases/record-108.json" >"$d/record-108.json"
run NoYume/x
want_rc "late findings that blocked with no thread" 0
o=$d/out
has "one merged open didn't matter" "$o" "| #108 | f4 | important | src/n.sh:7 | didn't matter | 0 | $(review "$h108") |  |"
has "one the owner signed off is left for him" "$o" "| #108 | f5 | important | src/n.sh:8 |  | 0 | $(review "$h108") |  |"
has "a withdrawn one is wrong" "$o" "| #108 | f6 | important | src/n.sh:9 | wrong | 0 | $(review "$h108") |  |"
has "none of them counts as never posted" "$o" "| #108 | 0 | no | 0 | 0 | no | 3 |"
has "and the totals count them by their state" "$o" "Totals: 1 PR. Findings: 0 fixed (0 by reply), 1 wrong, 0 intentional, 0 dismissed by the author, 2 didn't matter, 1 left for the owner, 2 listed (1 fixed later). PRs by the most rounds on a finding: 1 at 0, 0 at 1, 0 at 2, 0 at 3 or more. PRs held: 0. Withdrawn on a reply: 1 (0 agreed). Dismissed by the author: 0 (0 agreed). Signed off with no review: 0. Merged with no review and no sign-off: 0. Findings never posted: 0. Nits and Pre-existing notes: 0. Reverts among the 1 merged PRs read: 0. Later fixes: not counted."

# --- A finding from a review that finished after the owner signed has no thread and isn't late.
setup signed 108
jq -c '.findings = [{id: "f1", state: "overridden", severity: "important", path: "src/n.sh", line: 7, text: "Found after the sign-off.", rounds: 0, comment: null}]
  | .cause = "signed-off" | .signoff = {head: "a108", covers: [], no_review: false}' "$cases/record-108.json" >"$d/record-108.json"
run NoYume/x
want_rc "a finding found after the sign-off" 0
o=$d/out
has "it has a row and is left for the owner" "$o" "| #108 | f1 | important | src/n.sh:7 |  | 0 | $(review "$h108") |  |"
has "it doesn't count as never posted" "$o" "| #108 | 0 | no | 0 | 0 | no | 3 |"
jq -c '.findings[0] += {state: "fixed", line: null} | .cause = "clean"' "$d/record-108.json" >"$d/r.json" && mv "$d/r.json" "$d/record-108.json"
run NoYume/x
has "once a push fixes it, it keeps its row" "$d/out" "| #108 | f1 | important | src/n.sh:? | fixed | 0 | $(review "$h108") |  |"
has "and still doesn't count as never posted" "$d/out" "| #108 | 0 | no | 0 | 0 | no | 3 |"

# --- Pre-existing findings come from every review of the PR. Each names the review that has its text.
setup pre 108
run NoYume/x
totals=$(grep '^Totals: ' "$d/out")
jq -c '.head = "e108" | .notes.pre_existing = [
    {path: "src/o.sh", line: 9, text: "Only in the first review."},
    {path: "src/p.sh", line: 4, text: "In both reviews."},
    {path: "src/q.sh", line: 3, text: "One of two in a file."},
    {path: "src/q.sh", line: 3, text: "The other one."}]' "$cases/record-108.json" >"$d/earlier-108.json"
jq -c '.notes.pre_existing = [{path: "src/p.sh", line: 5, text: "In both reviews."}, {path: "src/r.sh", line: 6, text: "Only in the last review."}]' \
  "$cases/record-108.json" >"$d/record-108.json"
t=$d/tally.md
run NoYume/x --table "$t"
want_rc "a PR with pre-existing findings in two reviews" 0
has "one that only the first review has names that review" "$t" "| #108 | - | pre-existing | src/o.sh:9 | pre-existing | 0 | $(review "$e108") |  |"
has "one that only the last review has names the last" "$t" "| #108 | - | pre-existing | src/r.sh:6 | pre-existing | 0 | $(review "$h108") |  |"
has "one in both reviews has a row" "$t" "| #108 | - | pre-existing | src/p.sh:4 | pre-existing | 0 | $(review "$e108") |  |"
check "and only one" test "$(grep -c 'src/p.sh' "$t")" = 1
check "two at the same place have a row each" test "$(grep -cxF "| #108 | - | pre-existing | src/q.sh:3 | pre-existing | 0 | $(review "$e108") |  |" "$t")" = 2
check_not "no text of one is anywhere" grep -Eq 'Only in the|In both|One of two|The other one' "$t"
has "a listed finding that both reviews have names the first" "$t" "| #108 | f1 | important | src/k.sh:4 | listed | 0 | $(review "$e108") |  |"
has "the totals are the same, but for the notes of the last review" "$t" "${totals/Pre-existing notes: 0./Pre-existing notes: 2.}"
grep 'pre-existing |' "$t" >"$d/rows.before" || true
run NoYume/x --table "$t"
want_rc "a second run on a table with pre-existing rows" 0
grep 'pre-existing |' "$t" >"$d/rows.after" || true
check "keeps them as they are" cmp -s "$d/rows.before" "$d/rows.after"
# Two reviews of one commit: the second doesn't name what the first did.
rm "$d/earlier-108.json"
{ jq -c '.notes.pre_existing = [{path: "src/o.sh", line: 9, text: "Only in the first review."}]' "$cases/record-108.json"
  jq -c '.notes.pre_existing = [{path: "src/r.sh", line: 6, text: "Only in the last review."}] | .findings = [.findings[0]]' "$cases/record-108.json"; } >"$d/record-108.json"
run NoYume/x
want_rc "two reviews of one commit" 0
has "what only the first one names has a row" "$d/out" "| #108 | - | pre-existing | src/o.sh:9 | pre-existing | 0 | $(review "$h108") |  |"
has "and what only the second one names" "$d/out" "| #108 | - | pre-existing | src/r.sh:6 | pre-existing | 0 | $(review "$h108") |  |"
check "the posted findings are the second one's" test "$(grep -c '^| #108 | f' "$d/out")" = 1
# Notes the tally can't read are an error, not a PR with no finding.
jq -c '.notes.pre_existing = "not a list"' "$cases/record-108.json" >"$d/earlier-108.json"
run NoYume/x
check "pre-existing notes in an odd shape fail the run" test "$rc" -ne 0
check "and name the PR" grep -q '#108' "$d/err"

# --- A review that finds no earlier record starts a new one at f1. The findings of the one before keep their rows.
setup restarted 108
# record_of <reviews> <commit it read> <findings>: a record of PR 108
record_of() { jq -c --argjson reviews "$1" --arg head "$2" ".reviews = \$reviews | .reviewed = {head: \$head, files: {}}
  | .findings = (${3} | map({severity: \"important\", line: 1, text: \"t\", rounds: 0, comment: null} + .))" "$cases/record-108.json"; }
older='[{id: "f1", path: "src/a.sh", state: "fixed", comment: 41, rounds: 2, held: true}, {id: "f2", path: "src/b.sh", state: "open", comment: 42},
  {id: "f3", path: "src/c.sh", state: "listed", late: true}, {id: "f4", path: "src/d.sh", state: "open"}]'
newer='[{id: "f1", path: "src/a.sh", state: "fixed", comment: 51}]'
{ record_of 1 aaa "$older | .[0].state = \"open\""; record_of 2 bbb "$older"; record_of 2 bbb "$older"; } >"$d/earlier-108.json"
{ record_of 1 ccc "$newer"; record_of 2 ddd "$newer"; } >"$d/record-108.json"
run NoYume/x
want_rc "a PR whose record was started again" 0
o=$d/out
has "a finding of the new record" "$o" "| #108 | f1 | important | src/a.sh:1 | fixed | 0 | $(thread 108 51) |  |"
has "one of the older record with the same id" "$o" "| #108 | f1 | important | src/a.sh:1 | fixed | 2 | $(thread 108 41) |  |"
has "one that was open when the older record ended has no outcome" "$o" "| #108 | f2 | important | src/b.sh:1 |  | 0 | $(thread 108 42) |  |"
has "one with no thread names the older record's commit" "$o" "| #108 | f3 | important | src/c.sh:1 | listed | 0 | $(review "$e108") |  |"
check "each has one row" test "$(grep -c '^| #108 | f' "$o")" = 4
has "the PR table counts both records" "$o" "| #108 | 2 | yes | 1 | 0 | no | 4 |"
# The new record has as many reviews as the older one, but its review read another commit.
record_of 1 aaa "$older" >"$d/earlier-108.json"
record_of 1 ccc "$newer" >"$d/record-108.json"
run NoYume/x
check "a new record is known at the same count too" test "$(grep -c '^| #108 | f' "$d/out")" = 4
# A run on a reply leaves the count and what was read as they are.
record_of 1 ccc "$newer | .[0].state = \"open\"" >"$d/earlier-108.json"
run NoYume/x
check "a run that read no new code starts no record" test "$(grep -c '^| #108 | f' "$d/out")" = 1
# What the record says of a review can change with no other review: a run after a change of the base drops the list of files,
# a rerun puts back the list that a too large record went without, and a record can name the base or not.
while IFS='|' read -r what was now; do
  record_of 2 bbb "$older" | jq -c ".reviewed = $was" >"$d/earlier-108.json"
  record_of 2 bbb "$older" | jq -c ".reviewed = $now" >"$d/record-108.json"
  run NoYume/x
  check "$what is the same review, so each finding has one row" test "$(grep -c '^| #108 | f' "$d/out")" = 3
  has "$what: its reviews count once" "$d/out" "| #108 | 2 | yes | 1 | 0 | no | 2 |"
done <<'CASES'
a record that lost its files after a change of the base|{head: "bbb", base: "main", files: {"src/a.sh": "a1 modified -"}}|{head: "bbb", base: "main", files: null}
a record that got its files back|{head: "bbb", base: "dev", files: null}|{head: "bbb", base: "dev", files: {"src/a.sh": "a1 modified -"}}
a record that names its base now|{head: "bbb", files: {"src/a.sh": "a1 modified -"}}|{head: "bbb", base: "dev", files: {"src/a.sh": "a1 modified -"}}
a record that no longer names its base|{head: "bbb", base: "dev", files: {}}|{head: "bbb", files: {}}
CASES
# A new record is still known when the one before it lost its files or named no base.
record_of 1 aaa "$older" | jq -c '.reviewed.files = null' >"$d/earlier-108.json"
record_of 1 ccc "$newer" | jq -c '.reviewed.base = "dev"' >"$d/record-108.json"
run NoYume/x
check "a new record is known after one without files or a base" test "$(grep -c '^| #108 | f' "$d/out")" = 4
# The review ran again on the commit that the last one read, so only the count falls.
{ record_of 1 aaa "$older"; record_of 2 bbb "$older"; } >"$d/earlier-108.json"
record_of 1 bbb "$newer" >"$d/record-108.json"
run NoYume/x
check "a new record on the same commit is known when the count falls" test "$(grep -c '^| #108 | f' "$d/out")" = 4
# A finding with no thread names the first review of its own record that has it, because the last one can have read the fix.
record_of 1 aaa "$older" >"$d/earlier-108.json"
{ record_of 2 bbb "$older | .[2].state = \"fixed\""; record_of 1 ccc "$newer + [{id: \"f3\", path: \"src/e.sh\", state: \"listed\", late: true}]"; } >"$d/record-108.json"
run NoYume/x
has "one that a later push fixed names the review that found it" "$d/out" "| #108 | f3 | important | src/c.sh:1 | listed, fixed | 0 | $(review "$e108") |  |"
has "one of the new record with the same id names its own review" "$d/out" "| #108 | f3 | important | src/e.sh:1 | listed | 0 | $(review "$h108") |  |"

# --- No row shows a finding's text, whatever its state, because a gap that was fixed once can be open again.
setup states 108
gap="'x' still gets through"
at='src/a|b`c<d.sh'
cell="src/a/b'c&lt;d.sh:40"   # a path is one line with nothing that ends a cell
all_in='.findings = ([
    {state: "listed", late: true}, {state: "open"}, {state: "wrong"}, {state: "intentional"}, {state: "dismissed"}, {state: "overridden"},
    {state: "a new one"}, {}, {state: "fixed", by_reply: true}, {state: "fixed"}, {state: "fixed", late: true}]
  | to_entries | map({id: "f\(.key + 1)", severity: "important", path: $at, line: 40, rounds: 0, comment: (.key + 31), text: $text} + .value))
  | .notes.pre_existing = [{path: $at, line: 40, text: $text}]'
# record <reviews> <version of the file> <jq filter>: a record of PR 108 after that many reviews
record() { jq -c --argjson reviews "$1" --arg version "$2" --arg at "$at" --arg text "$gap" ".reviews = \$reviews
  | .reviewed = {head: .head, files: {(\$at): (\$version + \" modified -\")}} | $3" "$cases/record-108.json"; }
# The review before had all of them open, in another version of the file.
record 1 aaa "$all_in | .findings[] |= (del(.by_reply) | .state = \"open\")" >"$d/earlier-108.json"
record 2 bbb "$all_in" >"$d/record-108.json"
run NoYume/x
want_rc "one finding in each state, with a thread" 0
o=$d/out i=0
for outcome in listed "didn't matter" wrong intentional "dismissed by the author" "" "unknown state" "unknown state" "fixed, by reply" fixed fixed; do
  i=$((i + 1))
  has "f$i, '$outcome', links to its thread" "$o" "| #108 | f$i | important | $cell | $outcome | 0 | $(thread 108 $((i + 30))) |  |"
done
has "a pre-existing one names its review" "$o" "| #108 | - | pre-existing | $cell | pre-existing | 0 | $(review "$e108") |  |"
check_not "the text is nowhere" grep -qF "still gets through" "$o"
# An id that is no number makes no link.
no_thread='.findings |= (to_entries | map(.value + {comment: (if .key == 1 then "31) x" else null end), late: true}))'
record 2 bbb "$all_in | $no_thread" >"$d/record-108.json"
run NoYume/x
want_rc "one finding in each state, with no thread" 0
i=0
for outcome in listed "didn't matter" wrong intentional "dismissed by the author" "" "unknown state" "unknown state" "listed, fixed" "listed, fixed" "listed, fixed"; do
  i=$((i + 1))
  has "f$i, '$outcome', names the review that found it" "$o" "| #108 | f$i | important | $cell | $outcome | 0 | $(review "$e108") |  |"
done
check_not "the text is nowhere without a thread either" grep -qF "still gets through" "$o"

# --- A saved table from before the column gets a ?, and keeps every word of the owner's.
setup old 108
t=$d/tally.md
cat >"$t" <<'OLD'
Review tally of NoYume/x: what happened to each finding the review posted on a PR merged into dev, read from the review's records.

## Findings

| PR | finding | severity | where | outcome | rounds | text | yours |
| --- | --- | --- | --- | --- | --- | --- | --- |
| #104 | f4 | important | src/d.sh:5 | wrong | 1 | The finding was wrong. | agree   |   
| #104 | f6 | important | src/f.sh:7 | dismissed by the author | 3 | Closed on the reason. | no: the bug was real |
| #103 | - | - | - | clean | - | - |  |

## PRs

| PR | most rounds | held | never posted | notes | no review |
| --- | --- | --- | --- | --- | --- |
| #104 | 3 | yes | 1 | 3 | no |
| #103 | 0 | no | 0 | 0 | no |   
| #102 | 0 | no | 0 | 0 | signed off |
| #101 | 0 | no | 0 | 0 | no | ask about this one
OLD
grep -E '^\| #[0-9]+ \| (f[0-9]+|-) \|' "$t" >"$d/findings.before"
run NoYume/x --table "$t"
want_rc "a saved table from before the column" 0
has "its PR rows get a ?" "$t" "| #104 | 3 | yes | 1 | 3 | no | ? |"
has "a row with spaces after it too" "$t" "| #103 | 0 | no | 0 | 0 | no | ? |"
has "a signed-off row too" "$t" "| #102 | 0 | no | 0 | 0 | signed off | ? |"
has "a row the owner wrote after is left as it is" "$t" "| #101 | 0 | no | 0 | 0 | no | ask about this one"
has "the new PR has its count" "$t" "| #108 | 0 | no | 0 | 0 | no | 3 |"
has "the head has the column" "$t" "| PR | most rounds | held | never posted | notes | no review | reviews |"
grep -E '^\| #(104|103) \| (f[0-9]+|-) \|' "$t" >"$d/findings.after"
check "the saved finding rows stay byte for byte" cmp -s "$d/findings.before" "$d/findings.after"
cp "$t" "$d/once.md"
run NoYume/x --table "$t"
want_rc "a second run on the table with the column" 0
check "adds no second ?" cmp -s "$t" "$d/once.md"

# --- The saved table: rows the owner edited stay byte for byte, and only a new PR is read.
setup saved 104 103 102 101 100
t=$d/tally.md
run NoYume/x --table "$t"
want_rc "--table on a file that does not exist" 0
check "it creates the file" test -s "$t"
has "and says so on stdout" "$d/out" "review-tally: added 4 PRs to $t, 4 listed"
check "the file has the rows" grep -q '^| #104 | f4 ' "$t"
# The owner fills his column, one cell with spaces after it and one with a sentence.
sed -e "s/^\(| #104 | f4 .*\)|  |\$/\1| agree   |   /" -e "s/^\(| #104 | f6 .*\)|  |\$/\1| no: the bug was real |/" "$t" >"$t.new" && mv "$t.new" "$t"
agreed=$(grep '^| #104 | f4 ' "$t"); kept=$(grep '^| #104 | f6 ' "$t")
cp "$t" "$d/before.md"
setup saved 105 104 103 102 101 100
: >"$d/log"
run NoYume/x --table "$t"
want_rc "a second run with --table" 0
has "the edited row is kept byte for byte" "$t" "$agreed"
has "the second edited row too" "$t" "$kept"
has "the new PR is added" "$t" "| #105 | - | - | - | clean | - | - |  |"
check "no row is written twice" test "$(grep -c '^| #104 | f4 ' "$t")" = 1
check_not "a listed PR's record is not read again" grep -q 'a104a104' "$d/log"
check "the new PR's record is read" grep -q 'a105a105' "$d/log"
has "an agree is counted" "$t" "Totals: 5 PRs. Findings: 3 fixed (1 by reply), 1 wrong, 1 intentional, 1 dismissed by the author, 1 didn't matter, 2 left for the owner, 0 listed (0 fixed later). PRs by the most rounds on a finding: 4 at 0, 0 at 1, 0 at 2, 1 at 3 or more. PRs held: 1. Withdrawn on a reply: 3 (1 agreed). Dismissed by the author: 1 (0 agreed). Signed off with no review: 1. Merged with no review and no sign-off: 0. Findings never posted: 1. Nits and Pre-existing notes: 3. Reverts among the 6 merged PRs read: 1. Later fixes: not counted."
has "only the new fix PR is a candidate" "$t" "Candidates for the eval: #105"
has "it says how many it added" "$d/out" "review-tally: added 1 PR to $t, 5 listed"

# --- GitHub has deleted every record: the totals stay what the saved tables give.
totals=$(grep '^Totals: ' "$t")
rm -f "$d"/record-*.json
run NoYume/x --table "$t"
want_rc "a run after the records are gone" 0
has "the totals are the same" "$t" "$totals"
has "nothing was added" "$d/out" "review-tally: added 0 PRs to $t, 5 listed"

# --- A saved table the script can't read in full is refused, not rewritten without its rows.
refused() { # refused <name> <word the message must hold>
  cp "$d/tally.md" "$d/edited.md"
  run NoYume/x --table "$d/tally.md"
  check "$1 is refused" test "$rc" -ne 0
  check "$1: the file is left as it was" cmp -s "$d/tally.md" "$d/edited.md"
  check_not "$1: nothing on stdout" test -s "$d/out"
  check "$1: the message says why" grep -q -- "$2" "$d/err"
  check "$1: no temp file is left" test "$(find "$d" -name 'tally.md*' | wc -l | tr -d ' ')" = 1
}
setup unreadable 105 104 103 102 101 100
sed 's/^## Findings$/## Findings (reviewed)/' "$tmp/saved/before.md" >"$d/tally.md"
refused "a renamed heading" "## Findings"
awk '{ printf "%s\r\n", $0 }' "$tmp/saved/before.md" >"$d/tally.md"
refused "a file with CRLF line ends" "## Findings"
sed 's/^| #104 | f4 /  | #104 | f4 /' "$tmp/saved/before.md" >"$d/tally.md"
refused "an indented row" "line "
printf 'notes to self\n' >"$d/tally.md"
refused "a file that is no tally" "## Findings"
: >"$d/tally.md"
run NoYume/x --table "$d/tally.md"
want_rc "an empty file is a fresh table" 0

# --- A PR that can't be read stops no other PR. It gets no row, so the next run reads it.
failed="could not be read: can't list PR #102's commits: gh: Server Error (HTTP 500)."
setup unread 104 103 102 101 100
t=$d/tally.md
STUB_FAIL=pulls/102/commits run NoYume/x --table "$t"
want_rc "one PR that can't be read" 0
check "the others have their rows" test "$(grep -oE '^\| #[0-9]+' "$t" | sort -u | tr -d '|\n ')" = '#101#103#104'
has "it is named under the tables, with the reason" "$t" "- PR #102 $failed It has no row, and the next run tries it again."
has "stderr names it too" "$d/err" "review-tally: PR #102 $failed It has no row, and the next run tries it again."
has "a PR with no record is something else" "$t" "No record: #100"
has "it doesn't count as listed" "$d/out" "review-tally: added 3 PRs to $t, 3 listed"
run NoYume/x --table "$t"
want_rc "the next run" 0
has "adds its row" "$t" "| #102 | - | - | - | signed off, no review | - | - |  |"
check_not "and names no unread PR" grep -q 'could not be read' "$t"
check_not "nor on stderr" test -s "$d/err"
# A broken connection's error names an address of this machine's network. The table is public, so it is cut off there.
for says in 'read tcp 192.168.1.23:50312->140.82.112.5:443: read: connection reset by peer' \
  'write tcp 192.168.1.23:50312->140.82.112.5:443: write: broken pipe' 'dial tcp: lookup api.github.com on 192.168.1.1:53: no such host'; do
  rm -f "$t"
  STUB_FAIL=pulls/102/commits STUB_SAYS="Get \"https://api.github.com/x\": $says" run NoYume/x --table "$t"
  want_rc "a connection that breaks, ${says%% tcp*}" 0
  has "a connection that breaks, ${says%% tcp*}: the reason has no address" "$t" \
    "- PR #102 could not be read: can't list PR #102's commits: Get \"https://api.github.com/x\": the connection failed. It has no row, and the next run tries it again."
done
# A PR that no run can read: more commits than GitHub lists, or a record in an odd shape.
setup unread-for-good 104 103 102
echo '{"102": 251}' >"$d/totals.json"
jq -c '.notes.pre_existing = "not a list"' "$cases/record-103.json" >"$d/record-103.json"
run NoYume/x
want_rc "PRs that no run can read" 0
has "one has too many commits" "$d/out" "- PR #102 could not be read: PR #102 has 251 commits, over the 250 GitHub lists. It has no row, and the next run tries it again."
has "one has a record in an odd shape" "$d/out" "- PR #103 could not be read: its record is not in the shape the review writes. It has no row, and the next run tries it again."
check "the third one is read" grep -q '^| #104 | f1 ' "$d/out"
# Nothing is written when not one could be read.
cp "$tmp/saved/before.md" "$d/tally.md"
STUB_FAIL='api ' run NoYume/x --table "$d/none.md"
check "a run that can read no PR fails" test "$rc" -ne 0
check_not "and prints nothing on stdout" test -s "$d/out"
check "and says why" grep -q "^review-tally: not one of the 3 PRs to add could be read, so nothing is written. PR #104 could not be read: .*HTTP 500" "$d/err"
check_not "and makes no file" test -e "$d/none.md"
cp "$tmp/saved/before.md" "$d/tally.md"
setup unread-for-good 105 104 103 102 101
STUB_FAIL=pulls/105/commits run NoYume/x --table "$d/tally.md"
check "so does one whose only new PR can't be read" test "$rc" -ne 0
check "and leaves the file as it was" cmp -s "$d/tally.md" "$tmp/saved/before.md"
check "and leaves no temp file beside it" test "$(find "$d" -name 'tally.md*' | wc -l | tr -d ' ')" = 1
setup unread-beside-no-record 105 104 103 102 101 100
cp "$tmp/saved/before.md" "$d/tally.md"
STUB_FAIL=pulls/105/commits run NoYume/x --table "$d/tally.md"
check "a PR with no record doesn't count as read" test "$rc" -ne 0
check "the error counts only the unread one" grep -q '^review-tally: not one of the 1 PR to add could be read' "$d/err"
check "the file stays as it was then too" cmp -s "$d/tally.md" "$tmp/saved/before.md"
run NoYume/x --table "$tmp/saved/tally.md"
want_rc "a run with no new PR" 0

# --- The later-fix count names no PR.
setup counted 103
run NoYume/x --cases "$cases/cases.yaml"
want_rc "--cases" 0
check "two bug cases are counted" grep -q 'Later fixes: 2\.$' "$d/out"
check_not "and no PR of a case is named" grep -Eq '90[0-2]|95[01]' "$d/out"
run NoYume/x --cases "$d/missing.yaml"
check "a cases file that is missing is refused" test "$rc" -ne 0

# --- Arguments.
setup args 103
run not-a-repo
check "a repo that is not owner/name is refused" test "$rc" -ne 0
check_not "and gh is never called" test -s "$d/log"
run NoYume/x --limit 0
check "--limit 0 is refused" test "$rc" -ne 0
run NoYume/x
check "without --limit it asks for 1000 PRs, more than are merged in 90 days" grep -q '^pr list .*--limit 1000 ' "$d/log"
run NoYume/x --nope
check "an unknown option is refused" test "$rc" -ne 0
run --help
want_rc "--help" 0
check "--help prints the header and nothing after it" cmp -s "$d/out" <(awk 'NR > 1 && !/^#/ { exit } NR > 1' "$script")

finished=1
if (( fail )); then printf '%s of %s tally checks failed\n' "$fail" "$n"; exit 1; fi
printf '%s of %s tally checks pass\n' "$n" "$n"

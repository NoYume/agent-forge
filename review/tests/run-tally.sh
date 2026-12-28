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
unset STUB_FAIL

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
has "an open finding didn't matter" "$o" "| #104 | f1 | important | src/a.sh:12 | didn't matter | 2 | A pipe / in the text, then a second line and a fence '''sh rm''' here. |  |"
has "a fixed finding, with its < made harmless" "$o" "| #104 | f2 | important | src/b.sh:3 | fixed | 1 | Fixed in the code &lt;!-- here. |  |"
has "a finding fixed by a reply" "$o" "| #104 | f3 | important | src/c.sh:4 | fixed, by reply | 1 | Marked fixed after a reply. |  |"
has "a wrong finding" "$o" "| #104 | f4 | important | src/d.sh:5 | wrong | 1 | The finding was wrong. |  |"
has "an intentional finding" "$o" "| #104 | f5 | important | src/e.sh:6 | intentional | 1 | The behaviour is intended. |  |"
has "a dismissed finding" "$o" "| #104 | f6 | important | src/f.sh:7 | dismissed by the author | 3 | Closed on the reason. |  |"
has "a finding open at the sign-off has no outcome" "$o" "| #104 | f7 | important | src/g.sh:8 |  | 3 | Open at the sign-off. |  |"
has "a nit open at the sign-off has no outcome" "$o" "| #104 | f8 | nit | src/h.sh:9 |  | 0 | A nit open at the sign-off. |  |"
check_not "a finding never posted has no row" grep -q '| f9 |' "$o"
has "a clean PR has one row" "$o" "| #103 | - | - | - | clean | - | - |  |"
has "a PR signed off with no review has one row" "$o" "| #102 | - | - | - | signed off, no review | - | - |  |"
has "an old record's finding reads with 0 rounds" "$o" "| #101 | f1 | important | lib/x.sh:3 | fixed | 0 | An old finding. |  |"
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

# --- Late findings: listed ones have a row like posted ones, and the PR table counts the reviews.
setup late 108 104
run NoYume/x
want_rc "a PR with late findings" 0
o=$d/out
has "a listed finding" "$o" "| #108 | f1 | important | src/k.sh:4 | listed | 0 | Listed and still listed. |  |"
has "a listed finding fixed by a later push" "$o" "| #108 | f2 | important | src/l.sh:5 | listed, fixed | 0 | Listed, then fixed by a later push. |  |"
has "a listed finding that got a thread is like any posted one" "$o" "| #108 | f3 | important | src/m.sh:6 | didn't matter | 0 | Listed, then given a thread. |  |"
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
has "one merged open didn't matter" "$o" "| #108 | f4 | important | src/n.sh:7 | didn't matter | 0 | Blocked with no thread. |  |"
has "one the owner signed off is left for him" "$o" "| #108 | f5 | important | src/n.sh:8 |  | 0 | Blocked with no thread. |  |"
has "a withdrawn one is wrong" "$o" "| #108 | f6 | important | src/n.sh:9 | wrong | 0 | Blocked with no thread. |  |"
has "none of them counts as never posted" "$o" "| #108 | 0 | no | 0 | 0 | no | 3 |"
has "and the totals count them by their state" "$o" "Totals: 1 PR. Findings: 0 fixed (0 by reply), 1 wrong, 0 intentional, 0 dismissed by the author, 2 didn't matter, 1 left for the owner, 2 listed (1 fixed later). PRs by the most rounds on a finding: 1 at 0, 0 at 1, 0 at 2, 0 at 3 or more. PRs held: 0. Withdrawn on a reply: 1 (0 agreed). Dismissed by the author: 0 (0 agreed). Signed off with no review: 0. Merged with no review and no sign-off: 0. Findings never posted: 0. Nits and Pre-existing notes: 0. Reverts among the 1 merged PRs read: 0. Later fixes: not counted."

# --- A finding from a review that finished after the owner signed has no thread and isn't late.
setup signed 108
jq -c '.findings = [{id: "f1", state: "overridden", severity: "important", path: "src/n.sh", line: 7, text: "Found after the sign-off.", rounds: 0, comment: null}]
  | .cause = "signed-off" | .signoff = {head: "a108", covers: [], no_review: false}' "$cases/record-108.json" >"$d/record-108.json"
run NoYume/x
want_rc "a finding found after the sign-off" 0
o=$d/out
has "it has a row and is left for the owner" "$o" "| #108 | f1 | important | src/n.sh:7 |  | 0 | Found after the sign-off. |  |"
has "it doesn't count as never posted" "$o" "| #108 | 0 | no | 0 | 0 | no | 3 |"
jq -c '.findings[0] += {state: "fixed", line: null} | .cause = "clean"' "$d/record-108.json" >"$d/r.json" && mv "$d/r.json" "$d/record-108.json"
run NoYume/x
has "once a push fixes it, it keeps its row" "$d/out" "| #108 | f1 | important | src/n.sh:? | fixed | 0 | Found after the sign-off. |  |"
has "and still doesn't count as never posted" "$d/out" "| #108 | 0 | no | 0 | 0 | no | 3 |"

# --- Pre-existing findings come from every review of the PR, with their whole text.
setup pre 108
run NoYume/x
totals=$(grep '^Totals: ' "$d/out")
long=$(printf 'p%.0s' $(seq 200))
jq -c --arg long "$long" '.head = "e108" | .notes.pre_existing = [
    {path: "src/o.sh", line: 9, text: $long},
    {path: "src/p.sh", line: 4, text: "In both reviews | once."},
    {path: "review/git-guard.sh", line: 3, text: "How to get past it."}]' "$cases/record-108.json" >"$d/earlier-108.json"
jq -c '.notes.pre_existing = [{path: "src/p.sh", line: 5, text: "In both reviews | once."}]' "$cases/record-108.json" >"$d/record-108.json"
t=$d/tally.md
run NoYume/x --table "$t"
want_rc "a PR with pre-existing findings in two reviews" 0
has "one that only the first review has gets a row with its whole text" "$t" "| #108 | - | pre-existing | src/o.sh:9 | pre-existing | 0 | $long |  |"
has "one in both reviews has a row" "$t" "| #108 | - | pre-existing | src/p.sh:4 | pre-existing | 0 | In both reviews / once. |  |"
check "and only one" test "$(grep -c 'src/p.sh' "$t")" = 1
has "one on the guard has no text" "$t" "| #108 | - | pre-existing | review/git-guard.sh:3 | pre-existing | 0 | a finding on the guard, see the review of e108 |  |"
check_not "the guard's text is nowhere" grep -q 'get past it' "$t"
has "the posted findings are the last review's" "$t" "| #108 | f1 | important | src/k.sh:4 | listed | 0 | Listed and still listed. |  |"
has "the totals are the same, but for the notes of the last review" "$t" "${totals/Pre-existing notes: 0./Pre-existing notes: 1.}"
grep 'pre-existing |' "$t" >"$d/rows.before" || true
run NoYume/x --table "$t"
want_rc "a second run on a table with pre-existing rows" 0
grep 'pre-existing |' "$t" >"$d/rows.after" || true
check "keeps them as they are" cmp -s "$d/rows.before" "$d/rows.after"
# The text stays out for every file of the guard, and wherever it names the guard.
jq -c '.head = "e108" | .notes.pre_existing = ([
    "review/tests/cases.tsv", "review/tests/run.sh", "review/tests/run-guard-check.sh", "review/tests/guard-faults.tsv", "review/checks/guard/commands.py"
    | {path: ., line: 1, text: "How to get past it."}]
    + [{path: "docs/x.md", line: 2, text: "the Guard lets one command through."},
       {path: "docs/x.md", line: 3, text: "A step is missing."}])' "$cases/record-108.json" >"$d/earlier-108.json"
run NoYume/x
want_rc "pre-existing findings about the guard" 0
for p in tests/cases.tsv tests/run.sh tests/run-guard-check.sh tests/guard-faults.tsv checks/guard/commands.py; do
  has "one in review/$p has no text" "$d/out" "| #108 | - | pre-existing | review/$p:1 | pre-existing | 0 | a finding on the guard, see the review of e108 |  |"
done
has "one that names the guard has no text" "$d/out" "| #108 | - | pre-existing | docs/x.md:2 | pre-existing | 0 | a finding on the guard, see the review of e108 |  |"
has "one in the same file that does not keeps its text" "$d/out" "| #108 | - | pre-existing | docs/x.md:3 | pre-existing | 0 | A step is missing. |  |"
# So does the text of one in the file with the deny rules and auto mode's rules, and of one that reads like a way past them.
jq -c '.head = "e108" | .notes.pre_existing = ([
    "The deny rule lets one form through.", "It is Denied only with one blank.", "Auto mode runs it.", "The permissions miss a form.",
    "Bash(x *) does not match it.", "settings.json has no line for it.", "Another flag gets past it.", "This bypasses the rule."]
  | to_entries | map({path: "docs/x.md", line: (.key + 1), text: .value}))
  + [{path: "settings/claude.json", line: 1, text: "A line is too narrow."},
     {path: "docs/x.md", line: 9, text: "The denominator is wrong in this setting."}]' "$cases/record-108.json" >"$d/earlier-108.json"
run NoYume/x
want_rc "pre-existing findings about the deny rules" 0
for at in settings/claude.json:1 docs/x.md:{1,2,3,4,5,6,7,8}; do
  has "the one at $at has no text" "$d/out" "| #108 | - | pre-existing | $at | pre-existing | 0 | a finding on the guard, see the review of e108 |  |"
done
has "one with like words keeps its text" "$d/out" "| #108 | - | pre-existing | docs/x.md:9 | pre-existing | 0 | The denominator is wrong in this setting. |  |"
# Notes the tally can't read are an error, not a PR with no finding.
jq -c '.notes.pre_existing = "not a list"' "$cases/record-108.json" >"$d/earlier-108.json"
run NoYume/x
check "pre-existing notes in an odd shape fail the run" test "$rc" -ne 0
check "and name the PR" grep -q '#108' "$d/err"

# --- A posted or listed finding on the guard keeps its text only when the record says it is fixed.
setup guard 108
jq -c '.findings = ([
    {state: "listed", late: true, comment: null, path: "review/git-guard.sh", text: "How to get past it."},
    {state: "open", path: "docs/x.md", text: "The guard lets one through."},
    {state: "dismissed", path: "review/tests/cases.tsv", text: "A line that gets past."},
    {state: "a new one", path: "review/git-guard.sh", text: "A state the tally does not know."},
    {state: "fixed", path: "review/git-guard.sh", text: "The guard let one through."},
    {state: "listed", late: true, comment: null, path: "src/k.sh", text: "Listed and still listed."},
    {state: "open", path: "settings/claude.json", text: "A line is too narrow."},
    {state: "dismissed", path: "docs/x.md", text: "The deny rule lets one form through."},
    {state: "fixed", path: "settings/claude.json", text: "The deny rule let one form through."}]
  | to_entries | map({id: "f\(.key + 1)", severity: "important", line: 7, rounds: 0, comment: 21} + .value))' "$cases/record-108.json" >"$d/record-108.json"
run NoYume/x
want_rc "findings on the guard" 0
o=$d/out
gone="a finding on the guard, see the review of $(jq -r '.[] | select(.number == 108) | .headRefOid' "$d/prs.json")"
has "a listed one has no text" "$o" "| #108 | f1 | important | review/git-guard.sh:7 | listed | 0 | $gone |  |"
has "an open one that names the guard has no text" "$o" "| #108 | f2 | important | docs/x.md:7 | didn't matter | 0 | $gone |  |"
has "a dismissed one has no text" "$o" "| #108 | f3 | important | review/tests/cases.tsv:7 | dismissed by the author | 0 | $gone |  |"
has "one in a state the tally does not know has no text" "$o" "| #108 | f4 | important | review/git-guard.sh:7 | unknown state | 0 | $gone |  |"
has "a fixed one keeps its text" "$o" "| #108 | f5 | important | review/git-guard.sh:7 | fixed | 0 | The guard let one through. |  |"
has "a listed one elsewhere keeps its text" "$o" "| #108 | f6 | important | src/k.sh:7 | listed | 0 | Listed and still listed. |  |"
has "an open one in the settings has no text" "$o" "| #108 | f7 | important | settings/claude.json:7 | didn't matter | 0 | $gone |  |"
has "a dismissed one on a deny rule has no text" "$o" "| #108 | f8 | important | docs/x.md:7 | dismissed by the author | 0 | $gone |  |"
has "a fixed one in the settings keeps its text" "$o" "| #108 | f9 | important | settings/claude.json:7 | fixed | 0 | The deny rule let one form through. |  |"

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

# --- A failure halfway leaves nothing behind.
setup broken 104 103 102 101 100
STUB_FAIL=pulls/102/commits run NoYume/x
check "a gh failure fails the run" test "$rc" -ne 0
check_not "and prints nothing on stdout" test -s "$d/out"
check "and names the PR" grep -q '#102' "$d/err"
cp "$tmp/saved/before.md" "$d/tally.md"
setup broken 105 104 103 102 101 100
STUB_FAIL=pulls/105/commits run NoYume/x --table "$d/tally.md"
check "a gh failure with --table fails the run" test "$rc" -ne 0
check "and leaves the file as it was" cmp -s "$d/tally.md" "$tmp/saved/before.md"
check "and leaves no temp file beside it" test "$(find "$d" -name 'tally.md*' | wc -l | tr -d ' ')" = 1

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
run NoYume/x --nope
check "an unknown option is refused" test "$rc" -ne 0

finished=1
if (( fail )); then printf '%s of %s tally checks failed\n' "$fail" "$n"; exit 1; fi
printf '%s of %s tally checks pass\n' "$n" "$n"

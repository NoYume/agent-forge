#!/usr/bin/env bash
# Run every case in review-cases.json against the review's rules and report the ones that disagree.
#
# Each case is {"name", "kind", "want"} and any of the keys below. kind is "plan" or "outcome", and
# picks the form of review-rules that runs.
#   record      true: the facts hold a record with one open finding, f1, in src/a.ts, and its thread.
#               The record's files differ from the PR's, so the plan is a review.
#   same_files  true: the record's files are the PR's, so nothing changed since the last review.
#   reply       a text: the PR's author answered in f1's thread, after everything the review has seen.
#   f1, f2      an object merged into that finding. f2 also adds the finding, with its own thread.
#   facts       merged over the facts, after the keys above.
#   result      merged over the model step's result: a finished run with an empty list.
#   list        the list's findings, each merged over a new Important finding in src/a.ts.
#   list_repeat [n, item]: n findings like item, each with its own text.
#   long_text   n: one new Important finding whose text is n characters.
# A value of "__absent__" anywhere deletes its key after the merge, to test a missing one.
# want maps a jq expression to the value it must give on what review-rules printed. $facts[0] is the
# facts the rules read.
# REVIEW_RULES picks the script under test; the default is the template's copy.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
rules=${REVIEW_RULES:-$here/../templates/agent-repo/.github/agent-gate/review-rules}
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }

# build <case file>: writes $tmp/facts.json and $tmp/result.json for one case.
build() {
  jq '
    def item: {ref: "new", severity: "important", category: "other", path: "src/a.ts", line: 3, text: "A bug.", state: "open", reply: ""};
    def finding: {id: "f1", severity: "important", category: "other", path: "src/a.ts", line: 3, text: "The loop skips the last item.",
      state: "open", rounds: 0, comment: 4711, seen: 4711, held: false, author_reason: "", reviewer_reason: ""};
    def absent: del(.. | select(. == "__absent__"));
    . as $c
    | {pr: 12, base: "dev", default_branch: "main", head: "h2", state: "open", draft: false, fork: false, description: "Adds a.",
       files: {"src/a.ts": "a1 modified -"}, flagged: [], gate_reasons: [], mode: "observe", default_level: "medium", signoff: false,
       record: null, same_head: [], head_record: null, threads: {}, rules_sha: "r1", run: 77}
    | if $c.record then
        .record = {v: 1, pr: 12, base: "dev", head: "h1", run: 70, verdict: "fail", cause: "open-findings", mode: "observe", level: "medium",
          reviewed: {head: "h1", files: (if $c.same_files then .files else {"src/a.ts": "a0 modified -"} end)}, next_id: 2,
          findings: [finding * ($c.f1 // {})], notes: {nits: [], pre_existing: [], not_checked: "", left_out: 0}, signoff: null}
        | .threads = {"4711": {thread: "T1", resolved: false, replies: (if $c.reply then [{id: 4800, body: $c.reply}] else [] end)}}
        | if $c.f2 then
            .record.findings += [finding * {id: "f2", comment: 4712, seen: 4712, path: "src/b.ts"} * $c.f2]
            | .record.next_id = 3 | .threads["4712"] = {thread: "T2", resolved: false, replies: []}
          else . end
      else . end
    | . * ($c.facts // {}) | absent' "$1" > "$tmp/facts.json"
  jq '
    def item: {ref: "new", severity: "important", category: "other", path: "src/a.ts", line: 3, text: "A bug.", state: "open", reply: ""};
    def absent: del(.. | select(. == "__absent__"));
    . as $c
    | {status: "ok", read_head: "h2", report_ok: true, list: {findings: [], not_checked: ""}}
    | if $c.list then .list.findings = [$c.list[] | item * .] else . end
    | if $c.list_repeat then .list.findings = [range($c.list_repeat[0]) | item * $c.list_repeat[1] * {text: "Finding \(. + 1)."}] else . end
    | if $c.long_text then .list.findings = [item * {text: ("x" * $c.long_text)}] else . end
    | . * ($c.result // {}) | absent' "$1" > "$tmp/result.json"
}

while IFS= read -r line; do
  n=$((n + 1))
  printf '%s\n' "$line" > "$tmp/case.json"
  name=$(jq -r '.name' "$tmp/case.json")
  kind=$(jq -r '.kind' "$tmp/case.json")
  build "$tmp/case.json"
  args=("$tmp/facts.json")
  [[ $kind == plan ]] || args+=("$tmp/result.json")
  if ! "$rules" "$kind" "${args[@]}" > "$tmp/out.json" 2>"$tmp/err"; then
    bad "$name: review-rules $kind exited non-zero  $(head -n 1 "$tmp/err")"
    continue
  fi
  miss=
  while IFS= read -r key; do
    want=$(jq -c --arg k "$key" '.want[$k]' "$tmp/case.json")
    got=$(jq -c --slurpfile facts "$tmp/facts.json" "$key" "$tmp/out.json" 2>&1) || true
    [[ $got == "$want" ]] || miss+=$'\n'"      $key: want $want, got ${got:0:300}"
  done < <(jq -r '.want | keys_unsorted[]' "$tmp/case.json")
  [[ -z $miss ]] || bad "$name$miss"
done < <(jq -c '.[]' "$here/review-cases.json")

# The wrapper prints nothing and exits non-zero unless each file holds exactly one JSON object.
printf '{"name": "plain", "kind": "outcome"}\n' > "$tmp/case.json"; build "$tmp/case.json"
cp "$tmp/facts.json" "$tmp/good-facts.json"; cp "$tmp/result.json" "$tmp/good-result.json"
printf '' > "$tmp/empty.json"
printf '{' > "$tmp/invalid.json"
printf '{}\n{}\n' > "$tmp/two.json"
printf '[]\n' > "$tmp/array.json"
refuses() { # <name> <review-rules arguments>: non-zero exit and nothing on stdout
  local name=$1; shift
  n=$((n + 1))
  if "$rules" "$@" > "$tmp/out" 2>/dev/null; then bad "wrapper: $name: exit 0"
  elif [[ -s $tmp/out ]]; then bad "wrapper: $name: something was printed"; fi
}
for w in empty invalid two array missing; do
  refuses "plan with facts that are $w" plan "$tmp/$w.json"
  refuses "outcome with facts that are $w" outcome "$tmp/$w.json" "$tmp/good-result.json"
  refuses "outcome with a result that is $w" outcome "$tmp/good-facts.json" "$tmp/$w.json"
done
refuses "outcome with no result file" outcome "$tmp/good-facts.json"
refuses "plan with two files" plan "$tmp/good-facts.json" "$tmp/good-result.json"
refuses "a form it doesn't have" verdict "$tmp/good-facts.json"
refuses "no arguments"
n=$((n + 1))
"$rules" plan /dev/stdin < "$tmp/good-facts.json" > "$tmp/out" 2>/dev/null && [[ $(jq -r .plan "$tmp/out") == review ]] ||
  bad "wrapper: facts piped through /dev/stdin gave no plan"

# The summary fits in one comment whatever the record holds: 40 findings in every state, each with
# the longest text and reasons the record can store.
n=$((n + 1))
jq '
  ["open", "fixed", "wrong", "intentional", "dismissed", "overridden"] as $states
  | ("word " * 240) as $long
  | .record = {v: 1, pr: 12, base: "dev", head: "h1", run: 70, verdict: "fail", cause: "open-findings", mode: "observe", level: "medium",
      reviewed: {head: "h1", files: .files}, next_id: 41,
      findings: [range(40) | {id: "f\(. + 1)", severity: "important", category: (if . % 3 == 0 then "security" else "other" end), path: ("src/" + ("d/" * 60) + "a.ts"),
        line: 3, text: $long[:1000], state: $states[. % 6], rounds: (. % 4), comment: (5000 + .), seen: (5000 + .), held: (. % 2 == 0),
        author_reason: $long[:500], reviewer_reason: $long[:500]}],
      notes: {nits: [range(5) | {path: "a", line: 1, text: $long[:1000]}], pre_existing: [range(5) | {path: "a", line: 1, text: $long[:1000]}],
        not_checked: $long[:600], left_out: 7}, signoff: null}' "$tmp/good-facts.json" > "$tmp/facts.json"
printf '{"status": "none", "read_head": "h2", "report_ok": true}\n' > "$tmp/result.json"
if ! "$rules" outcome "$tmp/facts.json" "$tmp/result.json" > "$tmp/out.json" 2>"$tmp/err"; then
  bad "summary size: review-rules exited non-zero  $(head -n 1 "$tmp/err")"
elif ! jq -e '.post.summary | startswith("<!-- agent-review -->\n") and length < 60000 and length > 2000' "$tmp/out.json" >/dev/null; then
  bad "summary size: the summary of 40 findings is $(jq '.post.summary | length' "$tmp/out.json") characters, or doesn't start with the marker"
fi

# review-gather, against a stub gh (review-cases/bin/gh over the gate tests' stub). It answers for PR 7 of
# o/r from the gate tests' fixtures in apply-cases/api and logs its calls. Nothing here talks to GitHub.
unset GATE_EVENT_ACTION GATE_EVENT_LABEL GATE_EVENT_SENDER GATE_EVENT_BASE GATE_EVENT_BEFORE GATE_REPO_OWNER GATE_RUN_ATTEMPT
unset PR_HEAD_SHA AGENT_AUTOMERGE GITHUB_ACTIONS AGENT_REVIEW_MODE AGENT_REVIEW_LEVEL STUB_FAIL STUB_NOT_FOUND
gatedir=$(dirname "$rules")
rgather=$gatedir/review-gather
fx=$here/apply-cases
bot=penguin-review-bot
rc=0
# gcase: a new case folder with the fixtures, and the PR fields the review reads that the gate doesn't.
gcase() {
  local c; c=$(mktemp -d "$tmp/gather.XXXXXX"); cp "$fx"/api/* "$c/"; mkdir "$c/checks"; : > "$c/log"
  jq '.user = {login: "author"} | .draft = false | .head.repo = {full_name: "o/r"} | .base.repo += {full_name: "o/r", owner: {login: "o"}}' \
    "$fx/api/pr.json" > "$c/pr.json"
  printf '%s' "$c"
}
# grun <case> [VAR=value ...]: runs review-gather for PR 7. stdout and stderr go to <case>/out and <case>/err, the status to rc.
grun() {
  local c=$1; shift; rc=0
  env PATH="$here/review-cases/bin:$PATH" STUB_DIR="$c" GH_TOKEN=ghs_appToken GATE_APP_SLUG=$bot GITHUB_RUN_ID=77 "$@" \
    "$rgather" o/r 7 > "$c/out" 2>"$c/err" || rc=$?
}
# gwant <name> <case> <jq test on the facts>: the last run exited 0 and the test holds.
gwant() {
  n=$((n + 1))
  if (( rc != 0 )); then bad "gather: $1: exit $rc  $(head -n 1 "$2/err" 2>/dev/null)"
  elif ! jq -e "$3" "$2/out" >/dev/null 2>&1; then bad "gather: $1: got $(jq -c "${4:-.}" "$2/out" 2>&1 | head -c 300)"; fi
}
# a_run <id> <status> <app slug> <name> <text>: one check run, as GitHub lists it. on_commit <case> <sha> takes them on stdin.
a_run() { jq -cn --argjson id "$1" --arg st "$2" --arg app "$3" --arg n "$4" --arg text "$5" \
  '{id: $id, name: $n, status: $st, app: {slug: $app}, output: {title: "t", summary: "s", text: (if $text == "" then null else $text end)}}'; }
on_commit() { jq -s '{total_count: length, check_runs: .}' > "$1/checks/$2.json"; }
gname='risk-gate verdict (dev)'
gate_state() { # gate_state <pr> <head> <signoff>: the gate's state as its check holds it
  jq -cn --argjson pr "$1" --arg h "$2" --arg s "$3" '{v: 2, pr: $pr, base: "dev", head: $h, tier: "owner", signoff: $s,
    reasons: [{code: "needs-review"}], record: (if $s == "stands" or $s == "fresh" then {files: {"src/app.ts": "b1 modified -", "public/logo.png": "b2 added -", "src/new.ts": "b3 renamed -"}, reasons: ["needs-review"]} else null end), needs_review: true}'; }
record() { jq -cn --argjson pr "$1" '{v: 1, pr: $pr, base: "dev", head: "abc123", run: 70, verdict: "pass", cause: "clean", mode: "observe", level: "medium",
    reviewed: {head: "abc123", files: {}}, next_id: 1, findings: [], notes: {nits: [], pre_existing: [], not_checked: "", left_out: 0}, signoff: null}'; }

c=$(gcase); grun "$c"
gwant "a plain PR" "$c" '.pr == 7 and .base == "dev" and .default_branch == "main" and .head == "abc123" and .state == "open"
  and .draft == false and .fork == false and (.description | startswith("## Verification")) and .mode == "observe" and .default_level == "medium"
  and .signoff == false and .record == null and .head_record == null and .same_head == [] and .threads == {} and .rules_sha == "d0d0d0" and .run == 77'
gwant "the gate's reasons come from its rules: the label" "$c" '.gate_reasons == ["needs-review"]' .gate_reasons
gwant "a path nothing protects isn't flagged" "$c" '.flagged == []' .flagged

c=$(gcase); grun "$c" PR_HEAD_SHA=ffff999
gwant "the head comes from the API" "$c" '.head == "abc123" and (.gate_reasons | index("gate-unread") | not)' '[.head, .gate_reasons]'

c=$(gcase); grun "$c"
PATH="$fx/bin:$PATH" STUB_DIR=$c GH_TOKEN=ghs_appToken GATE_APP_SLUG=$bot "$gatedir/gather" o/r 7 2>/dev/null |
  jq -L "$gatedir" 'include "common"; [.files[] | {key: .path, value: fingerprint}] | from_entries' > "$c/prints.json"
n=$((n + 1))
jq -e --slurpfile want "$c/prints.json" '.files == $want[0] and (.files | length) == 3' "$c/out" >/dev/null 2>&1 ||
  bad "gather: the files carry the gate's fingerprint: got $(jq -c .files "$c/out" 2>&1 | head -c 300)"

c=$(gcase); jq '.[0].filename = ".github/x.yml" | .[0].contents_url = "https://api.github.com/repos/o/r/contents/.github/x.yml?ref=abc123"
                | .[2].previous_filename = "docs/old.ts"' "$fx/api/files.json" > "$c/files.json"; grun "$c"
gwant "a protected path is flagged, and a file renamed out of one" "$c" '.flagged == [".github/x.yml", "src/new.ts"] and (.gate_reasons | index("path") != null)' '[.flagged, .gate_reasons]'

c=$(gcase); jq '.[0].additions = 3000' "$fx/api/files.json" > "$c/files.json"; grun "$c"
gwant "the gate's reasons come from its rules: a 3,000-line PR" "$c" '.gate_reasons | index("size") != null' .gate_reasons

c=$(gcase); grun "$c" STUB_FAIL='GET repos/o/r/issues/7/events?per_page=100'
gwant "a failed gate read is said" "$c" '.gate_reasons == ["gate-unread"] and (.files | keys) == ["public/logo.png", "src/app.ts", "src/new.ts"]
  and .files["src/app.ts"] == "b1 modified -" and .same_head == []' '[.gate_reasons, .files, .same_head]'
c=$(gcase); echo '[{"number": 7, "head": {"sha": "abc123"}}, {"number": 12, "head": {"sha": "abc123"}}]' > "$c/open-pulls.json"
jq '.[0].filename = ".github/x.yml" | .[0].contents_url = "https://api.github.com/repos/o/r/contents/.github/x.yml?ref=abc123"' "$fx/api/files.json" > "$c/files.json"
grun "$c" STUB_FAIL='GET repos/o/r/issues/7/events?per_page=100'
gwant "a failed gate read still finds the shared head and the protected paths" "$c" '.gate_reasons == ["gate-unread"] and .same_head == [12] and .flagged == [".github/x.yml"]' '[.gate_reasons, .same_head, .flagged]'

for s in stands fresh; do
  c=$(gcase); a_run 10 completed "$bot" "$gname" "$(gate_state 7 abc123 "$s")" | on_commit "$c" abc123; grun "$c"
  gwant "a sign-off on this head counts ($s)" "$c" '.signoff == true' .signoff
done
for s in none dropped; do
  c=$(gcase); a_run 10 completed "$bot" "$gname" "$(gate_state 7 abc123 "$s")" | on_commit "$c" abc123; grun "$c"
  gwant "a gate state with no sign-off is none ($s)" "$c" '.signoff == false' .signoff
done
c=$(gcase); echo '[{"sha": "aaa111"}, {"sha": "abc123"}]' > "$c/pr-commits.json"
a_run 10 completed "$bot" "$gname" "$(gate_state 7 aaa111 stands)" | on_commit "$c" aaa111; grun "$c"
gwant "a sign-off on an earlier head doesn't" "$c" '.signoff == false' .signoff
c=$(gcase); a_run 10 completed "$bot" "$gname" "$(gate_state 7 aaa111 stands)" | on_commit "$c" abc123; grun "$c"
gwant "a state that names another head doesn't" "$c" '.signoff == false' .signoff
c=$(gcase); a_run 10 completed "$bot" "$gname" "$(gate_state 13 abc123 stands)" | on_commit "$c" abc123; grun "$c"
gwant "another PR's state doesn't" "$c" '.signoff == false' .signoff
c=$(gcase); a_run 10 completed github-actions "$gname" "$(gate_state 7 abc123 stands)" | on_commit "$c" abc123; grun "$c"
gwant "a state another app wrote doesn't" "$c" '.signoff == false' .signoff

c=$(gcase); a_run 20 completed "$bot" 'review verdict' "$(record 7)" | on_commit "$c" abc123; grun "$c"
gwant "the record comes from the app's check" "$c" '.record.pr == 7 and .record.cause == "clean" and .head_record == .record' '[.record, .head_record]'
c=$(gcase); a_run 20 completed github-actions 'review verdict' "$(record 7)" | on_commit "$c" abc123; grun "$c"
gwant "a check named review verdict from github-actions is ignored" "$c" '.record == null and .head_record == null' '[.record, .head_record]'
c=$(gcase); a_run 20 completed "$bot" 'review verdict' "$(record 13)" | on_commit "$c" abc123; grun "$c"
gwant "another PR's record isn't this PR's" "$c" '.record == null and .head_record.pr == 13' '[.record, .head_record]'
c=$(gcase); echo '[{"sha": "aaa111"}, {"sha": "abc123"}]' > "$c/pr-commits.json"
a_run 20 completed "$bot" 'review verdict' "$(record 7)" | on_commit "$c" aaa111; grun "$c"
gwant "the record on an earlier head is this PR's" "$c" '.record.pr == 7 and .head_record == null' '[.record, .head_record]'
c=$(gcase); a_run 20 completed "$bot" 'review verdict' "$(record 7 | jq -c '.v = 9')" | on_commit "$c" abc123; grun "$c"
gwant "a record of a version the review doesn't know is none" "$c" '.record == null' .record

c=$(gcase); echo '[{"number": 7, "head": {"sha": "abc123"}}, {"number": 12, "head": {"sha": "abc123"}}, {"number": 8, "head": {"sha": "fff999"}}]' > "$c/open-pulls.json"; grun "$c"
gwant "the other PRs on this head are listed" "$c" '.same_head == [12]' .same_head

c=$(gcase)
jq -n --arg b "${bot}[bot]" '[
  {id: 4711, user: {login: $b}, author_association: "NONE", body: "The loop skips the last item."},
  {id: 4800, in_reply_to_id: 4711, user: {login: "author"}, author_association: "CONTRIBUTOR", body: "It is intended."},
  {id: 4801, in_reply_to_id: 4711, user: {login: $b}, author_association: "MEMBER", body: "Still open."},
  {id: 4802, in_reply_to_id: 4711, user: {login: "stranger"}, author_association: "NONE", body: "Looks fine to me."},
  {id: 4803, in_reply_to_id: 4711, user: {login: "regular"}, author_association: "CONTRIBUTOR", body: "Same."},
  {id: 4804, in_reply_to_id: 4711, user: {login: "helper"}, author_association: "COLLABORATOR", body: "I agree with the author."},
  {id: 4805, in_reply_to_id: 4711, user: null, author_association: "NONE", body: "A deleted account."},
  {id: 4900, user: {login: "author"}, author_association: "OWNER", body: "A thread a person started."},
  {id: 4901, in_reply_to_id: 4900, user: {login: "author"}, author_association: "OWNER", body: "And answered."},
  {id: 4950, user: {login: $b}, author_association: "NONE", body: "A second finding."}]' > "$c/review-comments.json"
echo '{"data": {"repository": {"pullRequest": {"reviewThreads": {"pageInfo": {"hasNextPage": false, "endCursor": null}, "nodes": [
  {"id": "T1", "isResolved": false, "comments": {"nodes": [{"databaseId": 4711}]}},
  {"id": "T9", "isResolved": false, "comments": {"nodes": [{"databaseId": 4900}]}},
  {"id": "T2", "isResolved": true, "comments": {"nodes": [{"databaseId": 4950}]}}]}}}}}' > "$c/threads.json"
grun "$c"
gwant "the app's own comments aren't replies, nor a stranger's, and a collaborator's is" "$c" '.threads == {
  "4711": {thread: "T1", resolved: false, replies: [{id: 4800, body: "It is intended."}, {id: 4804, body: "I agree with the author."}]},
  "4950": {thread: "T2", resolved: true, replies: []}}' .threads
for assoc in OWNER MEMBER; do
  c=$(gcase)
  jq -n --arg b "${bot}[bot]" --arg a "$assoc" '[{id: 4711, user: {login: $b}, body: "x"}, {id: 4800, in_reply_to_id: 4711, user: {login: "someone"}, author_association: $a, body: "No."}]' > "$c/review-comments.json"
  grun "$c"
  gwant "a comment from an account with write access is a reply ($assoc)" "$c" '.threads["4711"] == {thread: null, resolved: false, replies: [{id: 4800, body: "No."}]}' .threads
done

c=$(gcase); grun "$c" AGENT_REVIEW_MODE=enforce AGENT_REVIEW_LEVEL=xhigh
gwant "enforce and xhigh are read" "$c" '.mode == "enforce" and .default_level == "xhigh"' '[.mode, .default_level]'
c=$(gcase); grun "$c" AGENT_REVIEW_MODE='ENFORCE ' AGENT_REVIEW_LEVEL=low
gwant "a mode that isn't exactly enforce is observe, and an unknown level is medium" "$c" '.mode == "observe" and .default_level == "medium"' '[.mode, .default_level]'
c=$(gcase); grun "$c" AGENT_REVIEW_LEVEL=high
gwant "high is read" "$c" '.default_level == "high"' .default_level

c=$(gcase); : > "$c/no-review-md"; grun "$c"
gwant "no REVIEW.md gives null" "$c" '.rules_sha == null' .rules_sha
c=$(gcase); : > "$c/no-review-md"; grun "$c" STUB_FAIL='GET repos/o/r/contents?ref=d0d0d0'
n=$((n + 1)); (( rc == 2 )) && [[ ! -s $c/out ]] || bad "gather: a missing REVIEW.md on a branch that can't be read: exit $rc, want 2 and nothing printed"

c=$(gcase); jq '.draft = true | .head.repo.full_name = "fork/r"' "$c/pr.json" > "$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"; grun "$c"
gwant "a draft and a fork are said" "$c" '.draft == true and .fork == true' '[.draft, .fork]'
c=$(gcase); jq '.head.repo = null' "$c/pr.json" > "$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"; grun "$c"
gwant "a head whose repo is gone is a fork" "$c" '.fork == true' .fork

c=$(gcase); jq '.state = "closed"' "$c/pr.json" > "$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"; grun "$c"
n=$((n + 1)); (( rc == 1 )) && [[ ! -s $c/out && $(cat "$c/err") == 'PR #7 is closed. The review judges open PRs only.' ]] ||
  bad "gather: a closed PR stops it: exit $rc, stderr $(head -c 200 "$c/err")"
n=$((n + 1)); [[ $(wc -l < "$c/log") -eq 1 ]] || bad "gather: a closed PR stops it: more than one call was made"
c=$(gcase); grun "$c" STUB_FAIL='GET repos/o/r/pulls/7/comments?per_page=100'
n=$((n + 1)); (( rc == 2 )) && [[ ! -s $c/out ]] || bad "gather: a failed call: exit $rc, want 2 and nothing printed"
c=$(gcase); jq '.head.sha = "def456"' "$c/pr.json" > "$c/pr.second.json"; grun "$c"
n=$((n + 1)); (( rc == 2 )) && [[ ! -s $c/out ]] || bad "gather: a head that moved while it was read: exit $rc, want 2 and nothing printed"
c=$(gcase); grun "$c" GATE_APP_SLUG=
n=$((n + 1)); (( rc == 2 )) && [[ ! -s $c/out ]] || bad "gather: no app slug: exit $rc, want 2 and nothing printed"
c=$(gcase); grun "$c"
n=$((n + 1)); ! grep -qvE '^GET ' "$c/log" || bad "gather: it made a call that is not a read: $(grep -vE '^GET ' "$c/log" | head -n 1)"

echo "$((n - fail)) of $n review checks pass"
finished=1
(( fail == 0 ))

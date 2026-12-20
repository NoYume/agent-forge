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

echo "$((n - fail)) of $n review checks pass"
finished=1
(( fail == 0 ))

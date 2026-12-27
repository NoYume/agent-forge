#!/usr/bin/env bash
# Tests for the first and the last of the verifier's jobs: verify-pick, which picks the PR, and
# verify-post, which posts the report and writes the check "verifier report". GitHub is the stand-in for
# gh in verify-cases/bin and the one for curl in verify-cases/post. No model is called and no container
# starts.
# VERIFY_DIR_UNDER_TEST picks the folder of the scripts under test; the default is this checkout's
# .github/verifier. A folder of its own needs the gate's scripts in ../agent-gate.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
vdir=${VERIFY_DIR_UNDER_TEST:-$here/../../.github/verifier}
stub=$here/verify-cases/bin
# curl has a folder of its own, because the other tests of the verifier use a curl of their own.
curl_stub=$here/verify-cases/post
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
# is <name> <want> <got>: two whole strings.
is() { n=$((n + 1)); [[ $3 == "$2" ]] || bad "$1: want $2, got ${3:0:400}"; }
# has <name> <text> <part>, lacks <name> <text> <part>
has() { n=$((n + 1)); [[ $2 == *"$3"* ]] || bad "$1: no \"$3\" in: ${2:0:400}"; }
lacks() { n=$((n + 1)); [[ $2 != *"$3"* ]] || bad "$1: \"$3\" is in: ${2:0:400}"; }

sha() { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi < "$1" | cut -d' ' -f1; }
# id <number>: a commit's full id.
id() { printf 'c%039d' "$1"; }
base=$(printf 'b%039d' 0)
old=$(printf 'a%039d' 0)
app=6294574
app_token=ghs_made-up-app-token
model_token=made-up-model-token
# A credential's shape, put together here so that this file holds none.
key=ghp_$(printf '%036d' 0)
withheld="This output held what looks like a credential, so it isn't shown."

# === Cases

# newcase <name>: a folder of its own, in $c, with PR 7 open on commit 1.
newcase() {
  c=$tmp/cases/$1
  mkdir -p "$c/in"
  : > "$c/log"; : > "$c/argv"; : > "$c/sent"; : > "$c/commits"
  head_is 1
}
# pr_json <number> <head> [jq filter]: a PR as GitHub lists it.
pr_json() {
  jq -nc --argjson n "$1" --arg head "$2" --arg base "$base" \
    '{number: $n, state: "open", commits: 1, head: {sha: $head, repo: {full_name: "o/r"}}, base: {ref: "dev", sha: $base},
      labels: [{name: "awaiting-owner"}]}' | jq -c "${3:-.}"
}
# head_is <commit number> [jq filter]: PR 7's head from here on, with one history behind it. The file commits
# holds the branch's commits, oldest first, and the PR counts as many. A head that is not one of them is
# pushed on top. A head that goes back to one of them is a force-push, which names the commit it replaced,
# and that commit still compares to the list it headed.
head_is() {
  local new last
  new=$(id "$1") last=$(tail -n 1 "$c/commits")
  if ! grep -qx "$new" "$c/commits"; then
    printf '%s\n' "$new" >> "$c/commits"
  elif [[ $last != "$new" ]]; then
    mkdir -p "$c/compare"
    cp "$c/commits" "$c/compare/$last"
    printf '%s\n' "$last" >> "$c/pushed"
    sed "/^$new\$/q" "$c/compare/$last" > "$c/commits"
  fi
  pr_json 7 "$new" "${2:-.}" | jq -c --argjson n "$(( $(wc -l < "$c/commits") ))" '.commits = $n' > "$c/pr.json"
}

# run3 <claim> <old status> <new status>: two runs on each side.
run3() {
  local side status try
  for side in old new; do
    status=$2; [[ $side == old ]] || status=$3
    for try in 1 2; do
      printf '{"claim": %s, "side": "%s", "try": %s, "status": %s, "timed_out": false, "ms": 210, "output": "OUTPUTMARK %s %s", "cut": false}\n' \
        "$1" "$side" "$try" "$status" "$1" "$side"
    done
  done
}
# files <commit number> [new status of claim 1] [of claim 2] [of claim 3]: the three files of a run on that
# commit. Claim 1 is new, 2 is kept and 3 an edge case. By default they end as confirmed, contradicted and
# worth a look.
files() {
  jq -nc --arg old "$old" --arg new "$(id "$1")" '{v: 1, repo: "o/r", pr: 7, old: $old, new: $new, status: "ok",
    claims: [["new", "one"], ["kept", "two"], ["edge", "three"]] | to_entries | map({id: (.key + 1), kind: .value[0],
      text: "CLAIMMARK \(.value[1]).", expect: "The expected.", probe: "#!/bin/bash\nexit 40\n", why_not: null, tried: ["TRIEDMARK \(.value[1])."], untried: null})}' > "$c/in/plan.json"
  { run3 1 41 "${2:-40}"; run3 2 40 "${3:-41}"; run3 3 40 "${4:-41}"; } |
    jq -sc --arg sha "$(sha "$c/in/plan.json")" '{v: 1, plan_sha: $sha, image: "sha256:0", runs: .}' > "$c/in/record.json"
  jq -nc '{v: 1, status: "ok", answers: [range(1; 4) | {claim: ., tests_claim: true, reason: "REASONMARK."}]}' > "$c/in/judge.json"
}
# edit <file> <jq filter>: changes one of the files.
edit() { jq -c "$2" "$c/in/$1" > "$c/edited"; mv "$c/edited" "$c/in/$1"; }
# replan <jq filter>: changes the plan, and the record with it.
replan() {
  edit plan.json "$1"
  edit record.json ".plan_sha = \"$(sha "$c/in/plan.json")\""
}
# shas: what the jobs passed on, as the files stand. The job's results are success unless a case sets them.
shas() {
  psha=$(sha "$c/in/plan.json")
  jshas=$(sha "$c/in/record.json"):$(sha "$c/in/judge.json")
}
plan_job=success run_job=success judge_job=success
# send <commit number> [NAME=value]...: runs verify-post with psha, jshas and the job results as they are.
send() {
  local commit=$1; shift
  rc=0
  env PATH="$curl_stub:$stub:$PATH" STUB_DIR="$c" GH_TOKEN="$app_token" STUB_TOKEN="$app_token" REVIEW_TOKEN_CHECK="$model_token" GITHUB_RUN_ID=86 CHECKS_READ_PAUSE=0 "$@" \
    "$vdir/verify-post" o/r 7 "$(id "$commit")" "$c/in" "$psha" "$jshas" "$plan_job" "$run_job" "$judge_job" > "$c/stdout" 2> "$c/err" || rc=$?
}
# post <commit number> [NAME=value]...: send, with the shas of the files.
post() { shas; send "$@"; }
# report <commit number> [new statuses]: a whole report on a new head.
report() { head_is "$1"; files "$@"; post "$1"; }

# state <commit number>: the text of the newest check on the commit.
state() { jq -r --arg sha "$(id "$1")" '[.[] | select(.head_sha == $sha)] | max_by(.id) | .output.text // ""' "$c/checks.json" 2>/dev/null || true; }
# of <commit number> <jq filter>: a value of that text.
of() { state "$1" | jq -c "$2" 2>&1 || true; }
# title <commit number>: the title of that check.
title() { jq -r --arg sha "$(id "$1")" '[.[] | select(.head_sha == $sha)] | max_by(.id) | .output.title' "$c/checks.json" 2>&1 || true; }
checks() { jq 'length' "$c/checks.json" 2>/dev/null || echo 0; }
comments() { jq 'length' "$c/comments.json" 2>/dev/null || echo 0; }
# body [index]: a comment's text, the last by default.
body() { jq -r ".[${1:--1}].body" "$c/comments.json" 2>/dev/null || true; }
writes() { grep -cE '^(POST|PATCH) repos' "$c/log" || true; }
ran() { is "$1: it ends well" "0 " "$rc $(head -c 300 "$c/err")"; }
# neutral <name>: no check is red or green.
neutral() { is "$1: every check is grey" '["neutral"]' "$(jq -c '[.[].conclusion] | unique' "$c/checks.json" 2>&1)"; }
# quiet <name>: nothing of the PR or a model is printed, and nothing secret goes to GitHub.
quiet() {
  is "$1: nothing of the PR in the log" 0 "$(cat "$c/stdout" "$c/err" | grep -cE 'CLAIMMARK|TRIEDMARK|OUTPUTMARK|REASONMARK|ghp_|made-up' || true)"
  is "$1: no token in an argument or a body" 0 "$(cat "$c/argv" "$c/sent" | grep -cE "ghp_|$app_token|$model_token" || true)"
}
# unverified <name> <cause's words> <commit number>: a report that says the PR was not verified, with its
# check, and nothing of the files.
unverified() {
  ran "$1"
  has "$1: the comment says why" "$(body)" "was not verified.** $2"
  is "$1: the check says it failed" '["failed",0,0,""]' "$(of "$3" '[.status, .counts.claims, .counts.contradicted, .results]')"
  is "$1: one comment and one check" "1 1" "$(comments) $(checks)"
  lacks "$1: nothing of the files is shown" "$(body)" MARK
  neutral "$1"
}
plan_words="The claims or the probes could not be written."
run_words="The probes could not be run."
text_words="The report held what looks like a credential"
none_words="The PR's description claims nothing"
headline="**Verifier: 1 of 2 claims held for every input tried, 1 contradicted. Edge cases: 1 worth a look.**"

# === verify-post

ptest_whole() {
  newcase whole; files 1; post 1
  ran "a whole run"
  is "a whole run: the check is written before the comment" "check comment" \
    "$(grep -E '^POST repos' "$c/log" | sed -E 's|.*/check-runs.*|check|; s|.*/comments.*|comment|' | tr '\n' ' ' | sed 's/ $//')"
  neutral "a whole run"
  "$vdir/verify-rules" results "$c/in/plan.json" "$c/in/record.json" "$c/in/judge.json" > "$c/results.json"
  is "a whole run: the check's text" "$(jq -nc --arg old "$old" --arg new "$(id 1)" --arg plan "$psha" --arg results "$(sha "$c/results.json")" \
    '{v: 1, pr: 7, old: $old, new: $new, plan: $plan, results: $results, status: "done",
      counts: {claims: 2, confirmed: 1, contradicted: 1, unchecked: 0, edge_held: 0, edge_look: 1, edge_unchecked: 0},
      earlier: {contradicted: 0, look: 0}}')" "$(state 1)"
  is "a whole run: the check's name, commit, title and summary" \
    "[\"verifier report\",\"$(id 1)\",\"1 of 2 held, 1 contradicted; edge cases: 1 worth a look\",\"The report is the PR's comment for this commit.\\n\"]" \
    "$(jq -c '.[0] | [.name, .head_sha, .output.title, .output.summary]' "$c/checks.json")"
  is "a whole run: the comment names the commit and the plan" "<!-- agent-verify $(id 1) $psha -->" "$(body | head -n 1)"
  has "a whole run: the comment's counts" "$(body)" "$headline"
  has "a whole run: the comment has the output of a failure" "$(body)" "OUTPUTMARK 2 new"
  lacks "a whole run: the comment has no output of what held" "$(body)" "OUTPUTMARK 1"
  has "a whole run: the comment lists the inputs of what held" "$(body)" "Tried (1): TRIEDMARK one."
  has "a whole run: the comment links to the run" "$(body)" "[run's artifacts](https://github.com/o/r/actions/runs/86)"
  quiet "a whole run"

  # The same files again: the report is there.
  : > "$c/log"; post 1
  is "a second run: it says so and writes nothing" "0 0 1 1" "$rc $(writes) $(comments) $(checks)"
  has "a second run: what it says" "$(cat "$c/stdout")" "has the report on"
  # Another plan for the same commit: a new run.
  files 1 41; replan '.claims[0].expect = "Other."'; : > "$c/log"; post 1
  is "a new run after a finished report: nothing" "0 0 1 1" "$rc $(writes) $(comments) $(checks)"
  has "a new run after a finished report: what it says" "$(cat "$c/stdout")" "has a finished report"
  plan_job=failure; psha='' jshas=''; send 1
  is "a plan job that failed after a finished report: nothing" "0 1 1" "$rc $(comments) $(checks)"
}

ptest_plan() {
  local status words
  for status in failure cancelled skipped; do
    newcase "plan-job-$status"; files 1; plan_job=$status run_job=skipped judge_job=skipped
    psha='' jshas=''; rm "$c/in/"*; send 1
    unverified "a plan job that ended in $status" "$plan_words" 1
    is "a plan job that ended in $status: the check names no plan" '["",""]' "$(of 1 '[.plan, .old]')"
    plan_job=success run_job=success judge_job=success
  done
  for status in failed timeout refused no-claims; do
    case $status in refused) words=$text_words ;; no-claims) words=$none_words ;; *) words=$plan_words ;; esac
    newcase "plan-$status"; files 1; edit plan.json ".status = \"$status\" | .claims = []"; rm "$c/in/record.json" "$c/in/judge.json"
    run_job=skipped judge_job=skipped psha=$(sha "$c/in/plan.json") jshas=''; send 1
    unverified "a plan that is $status" "$words" 1
    is "a plan that is $status: the check names the plan" "[\"$psha\",\"$old\"]" "$(of 1 '[.plan, .old]')"
    run_job=success judge_job=success
  done
  newcase plan-swapped; files 1; shas; edit plan.json '.claims[0].text = "CLAIMMARK swapped."'; send 1
  unverified "a plan with another sha" "$run_words" 1
  is "a plan with another sha: no old commit from it" '""' "$(of 1 .old)"
  newcase plan-link; files 1; shas; mv "$c/in/plan.json" "$c/plan.real"; ln -s "$c/plan.real" "$c/in/plan.json"; send 1
  unverified "a plan that is a symlink" "$run_words" 1
  newcase plan-missing; files 1; shas; rm "$c/in/plan.json"; send 1
  unverified "a plan that is missing" "$run_words" 1
}

ptest_record() {
  newcase run-failed; files 1; run_job=failure judge_job=skipped; psha=$(sha "$c/in/plan.json") jshas=''; send 1
  unverified "a run job that failed" "$run_words" 1
  run_job=success judge_job=success
  newcase record-swapped; files 1; shas; edit record.json '.runs[0].output = "OUTPUTMARK swapped"'; send 1
  unverified "a record with another sha" "$run_words" 1
  newcase answers-swapped; files 1; shas; edit judge.json '.answers[0].tests_claim = false'; send 1
  unverified "answers with another sha" "$run_words" 1
  newcase no-shas; files 1; shas; jshas=''; send 1
  unverified "a judge that ended well and passed no shas" "$run_words" 1
  newcase answers-gone; files 1; shas; rm "$c/in/judge.json"; send 1
  unverified "answers that are missing" "$run_words" 1
  newcase record-link; files 1; shas; mv "$c/in/record.json" "$c/record.real"; ln -s "$c/record.real" "$c/in/record.json"; send 1
  unverified "a record that is a symlink" "$run_words" 1
  newcase answers-link; files 1; shas; mv "$c/in/judge.json" "$c/judge.real"; ln -s "$c/judge.real" "$c/in/judge.json"; send 1
  unverified "answers that are a symlink" "$run_words" 1
  newcase record-large; files 1; { cat "$c/in/record.json"; head -c 5000001 /dev/zero | tr '\0' ' '; } > "$c/large"; mv "$c/large" "$c/in/record.json"
  # No sha is compared for a judge that failed, so only the size can refuse it.
  judge_job=failure psha=$(sha "$c/in/plan.json") jshas=''; send 1; judge_job=success
  unverified "a record over 5 MB" "$run_words" 1
  newcase record-two; files 1; cat "$c/in/record.json" "$c/in/record.json" > "$c/two"; mv "$c/two" "$c/in/record.json"; post 1
  unverified "a record with two documents" "$run_words" 1
  newcase record-missing; files 1; shas; rm "$c/in/record.json"; judge_job=failure jshas=''; send 1
  unverified "a record that is missing" "$run_words" 1
  judge_job=success
  newcase record-other-plan; files 1; edit record.json ".plan_sha = \"$(printf '%064d' 0)\""; post 1
  unverified "a record of another plan" "$run_words" 1

  # An output longer than verify-run writes: the record is not its record. text-check would take longer
  # than the job has on this one, so the run is stopped after a minute.
  newcase record-long; files 1; edit record.json '.runs[0].output = "eyJ" * 1600000'; shas
  set -m
  ( send 1; echo "$rc" > "$c/rc" ) &
  local pid=$! k=0
  set +m
  while kill -0 "$pid" 2>/dev/null && (( k++ < 60 )); do sleep 1; done
  kill -KILL -- "-$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  rc=$(cat "$c/rc" 2>/dev/null || echo "stopped after a minute")
  unverified "an output of 4.8 MB" "$run_words" 1

  # 32 runs that each print 20,000 NUL bytes, which JSON writes as six characters each.
  newcase record-nul; files 1
  replan '.claims += [range(4; 9) | {id: ., kind: "new", text: "T", expect: "E", probe: "exit 40\n", why_not: null, tried: ["I"], untried: null}]'
  edit record.json '([range(0; 20000) | 0] | implode) as $nul
    | .runs = [range(1; 9) as $claim | ("old", "new") as $side | (1, 2) as $try
        | {claim: $claim, $side, $try, status: 41, timed_out: false, ms: 1, output: $nul, cut: false}]'
  is "32 long outputs: the file is over 3.8 MB" yes "$([[ $(wc -c < "$c/in/record.json") -gt 3800000 ]] && echo yes || echo no)"
  post 1
  ran "32 long outputs"
  is "32 long outputs: a finished report" '"done"' "$(of 1 .status)"

  # 32 outputs of nothing but line breaks, which once took text-check minutes.
  newcase record-lines; files 1
  replan '.claims += [range(4; 9) | {id: ., kind: "new", text: "T", expect: "E", probe: "exit 40\n", why_not: null, tried: ["I"], untried: null}]'
  edit record.json "(\"x\\n\" * 9970 + \"$key\") as \$o
    | .runs = [range(1; 9) as \$claim | (\"old\", \"new\") as \$side | (1, 2) as \$try
        | {claim: \$claim, side: \$side, try: \$try, status: 41, timed_out: false, ms: 1, output: \$o, cut: false}]"
  SECONDS=0; post 1
  ran "32 outputs of line breaks, each with a credential"
  is "32 outputs of line breaks: under a minute" yes "$( (( SECONDS < 60 )) && echo yes || echo "$SECONDS s")"
}

ptest_judge() {
  local unjudged='{"claims":2,"confirmed":0,"contradicted":1,"unchecked":1,"edge_held":0,"edge_look":1,"edge_unchecked":0}'
  newcase judge-failed; files 1; judge_job=failure; psha=$(sha "$c/in/plan.json") jshas=''; send 1
  ran "a judge job that failed"
  is "a judge job that failed: no answers count, whatever the file says" "$unjudged" "$(of 1 .counts)"
  judge_job=success
  newcase judge-no-file; files 1; rm "$c/in/judge.json"; psha=$(sha "$c/in/plan.json") jshas=$(sha "$c/in/record.json"):; send 1
  ran "a judge that left no file"
  is "a judge that left no file: no answers" "$unjudged" "$(of 1 .counts)"
  newcase judge-lowers; files 1; edit judge.json '.answers[0].tests_claim = false'; post 1
  is "a judge's false lowers a result" '[0,1,1]' "$(of 1 '.counts | [.confirmed, .contradicted, .unchecked]')"
}

ptest_text() {
  local results
  newcase clean; files 1; post 1; results=$(of 1 .results)
  newcase one-output; files 1; edit record.json "(.runs[] | select(.claim == 2 and .side == \"new\") | .output) = \"OUTPUTMARK $key\""; post 1
  ran "a credential in one output"
  is "a credential in one output: every result and count" "[\"done\",$results]" "$(of 1 '[.status, .results]')"
  has "a credential in one output: the failure is shown" "$(body)" "**Contradicted:** \"CLAIMMARK two.\""
  has "a credential in one output: what stands in its place" "$(body)" "$withheld"
  has "a credential in one output: the other outputs stay" "$(body)" "OUTPUTMARK 3 new"
  quiet "a credential in one output"

  # 8 claims, so 32 runs: 7 claims that held or were contradicted, and one edge case.
  local name output results_of
  for name in every-clean every-output; do
    if [[ $name == every-clean ]]; then output=OUTPUTMARK; else output=$key; fi
    newcase "$name"; files 1
    replan '.claims += [range(4; 9) | {id: ., kind: "new", text: "T", expect: "E", probe: "exit 40\n", why_not: null, tried: ["I"], untried: null}]'
    edit record.json "[.runs[0]] as [\$run] | .runs = [range(1; 9) as \$claim | (\"old\", \"new\") as \$side | (1, 2) as \$try
        | \$run + {claim: \$claim, side: \$side, try: \$try, status: (if (\$side == \"old\") == (\$claim != 2) then 41 else 40 end), output: \"$output\"}]"
    edit judge.json '.answers = [range(1; 9) | {claim: ., tests_claim: true, reason: "R"}]'
    post 1
    [[ $name != every-clean ]] || results_of=$(of 1 .results)
  done
  ran "a credential in each of 32 outputs"
  is "a credential in each of 32 outputs: every result and count" \
    "[\"done\",$results_of,{\"claims\":7,\"confirmed\":6,\"contradicted\":1,\"unchecked\":0,\"edge_held\":1,\"edge_look\":0,\"edge_unchecked\":0}]" \
    "$(of 1 '[.status, .results, .counts]')"
  quiet "a credential in each of 32 outputs"

  newcase model-token; files 1; edit record.json ".runs[6].output = \"it is $model_token\""; post 1
  ran "the model token in an output"
  is "the model token in an output: a finished report" '"done"' "$(of 1 .status)"
  has "the model token in an output: it is replaced" "$(body)" "$withheld"
  quiet "the model token in an output"

  # A key split by characters that the report takes out would reach the comment whole. The walk goes over
  # every character that visible.jq takes out, so the two lists stay in step.
  local def
  def=$(sed -n '/^def visible:/,/| implode;$/p' "$vdir/visible.jq")
  # In blocks of 256, because taking one long list from another takes too long.
  jq -n --arg key "$key" "$def"'
    [range(4352) as $block | [range($block * 256; $block * 256 + 256) | select(. < 55296 or . > 57343)] as $all
     | ($all | implode | visible | explode) as $kept | select(($all | length) != ($kept | length)) | $all - $kept] | add
    | {gone: length, text: ($key[:4] + implode + $key[4:])}' > "$tmp/hidden.json"
  is "text-check: visible takes out what the walk expects" yes "$(jq -r 'if .gone > 4000 then "yes" else "\(.gone)" end' "$tmp/hidden.json")"
  rc=0; "$vdir/../agent-gate/text-check" "$tmp/hidden.json" > /dev/null 2>&1 || rc=$?
  is "text-check: a key split by every character the report takes out is found" 3 "$rc"
  for def in 10240 917569 113824 119155; do
    jq -n --arg key "$key" --argjson c "$def" '[$key[:4] + ([$c] | implode) + $key[4:]]' > "$tmp/split.json"
    rc=0; "$vdir/../agent-gate/text-check" "$tmp/split.json" > /dev/null 2>&1 || rc=$?
    is "text-check: a key split by character $def is found" 3 "$rc"
  done

  newcase key-plan; files 1; replan ".claims[0].text = \"CLAIMMARK $key\""; post 1
  unverified "a credential in the plan" "$text_words" 1
  quiet "a credential in the plan"
  newcase key-tried; files 1; replan ".claims[0].tried = [\"TRIEDMARK $key\"]"; post 1
  unverified "a credential in the list of inputs" "$text_words" 1
  quiet "a credential in the list of inputs"
  newcase key-reason; files 1; edit judge.json ".answers[0].reason = \"REASONMARK $key\""; post 1
  unverified "a credential in the answers" "$text_words" 1
  quiet "a credential in the answers"
  newcase key-elsewhere; files 1; edit record.json ".image = \"$key\""; post 1
  unverified "a credential in the record outside an output" "$text_words" 1
  quiet "a credential in the record outside an output"

  # A name from the record can be longer than a command line holds.
  mkdir "$tmp/long-key"
  jq -nc --arg key "$key" '{runs: [{(("k" * 1500000)): $key}]}' > "$tmp/long-key/record.json"
  rc=0
  (
    . "$vdir/withhold.sh"
    clean() { "$vdir/../agent-gate/text-check" "$1"; }
    withhold "$tmp/long-key/record.json"
  ) 2> "$tmp/long-key/err" || rc=$?
  is "a long name from the record: no credential in an output, and no error" "3 " "$rc $(head -c 300 "$tmp/long-key/err")"

  # A path that jq can't read takes nothing more out of the report.
  newcase path-unread; files 1; edit record.json "(.runs[] | select(.claim == 2 and .side == \"new\") | .output) = \"OUTPUTMARK $key\""
  mkdir "$c/bin"; printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ $a != *%q* ]] || exit 5; done\nexec %q "$@"\n' '$path[0]' "$(command -v jq)" > "$c/bin/jq"; chmod 755 "$c/bin/jq"
  PATH="$c/bin:$PATH" post 1
  ran "a credential at a path that can't be read"
  is "a credential at a path that can't be read: every result and count" "[\"done\",$results]" "$(of 1 '[.status, .results]')"
  has "a credential at a path that can't be read: the output is withheld" "$(body)" "$withheld"
  quiet "a credential at a path that can't be read"

  # A check of the verifier's own that fails says nothing about the PR.
  newcase broken; files 1
  mkdir -p "$c/tree"; cp -R "$vdir" "$c/tree/verifier"; cp -R "$vdir/../agent-gate" "$c/tree/agent-gate"
  printf '#!/usr/bin/env bash\necho "text-check: a bug" >&2\nexit 2\n' > "$c/tree/agent-gate/text-check"
  vdir=$c/tree/verifier post 1
  is "text-check that fails: exit 2 and nothing posted" "2 0 0" "$rc $(comments) $(checks)"
}

ptest_late() {
  newcase late; report 1; head_is 2; files 2 40 40 40; post 2
  # The report on commit 3 comes after the push of commit 4.
  head_is 3; files 3; head_is 4; : > "$c/log"; post 3
  ran "a head that moved on"
  is "a head that moved on: the check is on the commit it is about" '["done",1,1]' "$(of 3 '[.status, .counts.contradicted, .earlier.contradicted]')"
  is "a head that moved on: the comment is folded" "<details> <summary>Earlier report, for commit \`$(id 3 | cut -c1-7)\`</summary>" \
    "$(body | sed -n '2,3p' | tr '\n' ' ' | sed 's/ $//')"
  is "a head that moved on: its first line stays" "<!-- agent-verify $(id 3) $psha -->" "$(body | head -n 1)"
  is "a head that moved on: no other report is folded" 0 "$(grep -c '^PATCH repos/o/r/issues' "$c/log" || true)"
  files 4 40 40 40; post 4
  is "the next report counts its failures" '{"contradicted":2,"look":2}' "$(of 4 .earlier)"
  has "the next report says so" "$(body)" "Earlier reports on this PR: 2 contradicted, 2 worth a look."

}

ptest_chain() {
  local k
  newcase chain
  report 1; ran "the first of three"
  report 2; is "the second report adds the first" '{"contradicted":1,"look":1}' "$(of 2 .earlier)"
  report 3; is "the third adds both" '{"contradicted":2,"look":2}' "$(of 3 .earlier)"
  # A failed run between.
  head_is 4; files 4; plan_job=failure; psha='' jshas=''; send 4; plan_job=success
  is "a failed run keeps the earlier failures" '["failed",0,{"contradicted":3,"look":3}]' "$(of 4 '[.status, .counts.contradicted, .earlier]')"
  has "a failed run names them" "$(body)" "Earlier reports on this PR: 3 contradicted, 3 worth a look."
  # A force-push replaces them all.
  mkdir "$c/compare"; { id 1; echo; id 2; echo; id 3; echo; id 4; echo; } > "$c/compare/$(id 4)"
  id 4 > "$c/pushed"; : > "$c/commits"
  report 5; is "after a force-push" '{"contradicted":3,"look":3}' "$(of 5 .earlier)"
  for (( k = 100; k < 140; k++ )); do id "$k"; echo; done >> "$c/commits"
  report 6 40 40 40; is "with 40 commits after the last report" '{"contradicted":4,"look":4}' "$(of 6 .earlier)"
  neutral "a chain of reports"
}

# The PR's list of checks shows the title, so it names the earlier failures as the sign-off's line does.
ptest_title() {
  local none='[0,0,0,0,0,0,0]'
  # fail_run <commit number>: a run on that commit whose plan job failed.
  fail_run() { head_is "$1"; files "$1"; plan_job=failure; psha='' jshas=''; send "$1"; plan_job=success; }

  newcase title; report 1
  is "title: a first report with a failure" "1 of 2 held, 1 contradicted; edge cases: 1 worth a look" "$(title 1)"
  report 2 40 40 40
  is "title: a clean report after a failure" "2 of 2 held; edge cases: 1 held; earlier: 1 contradicted, 1 worth a look" "$(title 2)"
  of 2 .counts > "$c/counts.json"
  is "title: it is the sign-off's line" "$("$vdir/verify-rules" line "$c/counts.json" --earlier 1 1)" "$(title 2)"
  fail_run 3
  is "title: a failed run after a failure" "Not verified; earlier: 1 contradicted, 1 worth a look" "$(title 3)"
  report 4 40 41 40
  is "title: a failure of its own and an earlier one" "1 of 2 held, 1 contradicted; edge cases: 1 held; earlier: 1 contradicted, 1 worth a look" "$(title 4)"

  newcase title-clean; report 1 40 40 40; report 2 40 40 40
  is "title: two clean reports" "2 of 2 held; edge cases: 1 held" "$(title 2)"
  fail_run 3
  is "title: a failed run with no earlier failure" "Not verified" "$(title 3)"
  is "title: that run has no counts" "$none" "$(of 3 '[.counts[]]')"
}

ptest_replaced() {
  # The report is on the first of two commits that one force-push replaced, and GitHub names the second.
  newcase replaced; report 1
  mkdir "$c/compare"; { id 1; echo; id 2; echo; } > "$c/compare/$(id 2)"
  id 2 > "$c/pushed"; : > "$c/commits"
  report 3
  is "a report on a replaced commit is found" '{"contradicted":1,"look":1}' "$(of 3 .earlier)"

  newcase many-commits; files 1; pr_json 7 "$(id 1)" '.commits = 251' > "$c/pr.json"; post 1
  is "more commits than GitHub lists: nothing is posted" "2 0 0" "$rc $(comments) $(checks)"
  newcase last-fails; files 1; post 1 STUB_FAIL_CALL="GET graphql"
  is "earlier reports that can't be read: nothing is posted" "2 0 0" "$rc $(comments) $(checks)"
  has "earlier reports that can't be read: what it says" "$(cat "$c/err")" "can't read the PR's earlier reports"
}

ptest_failures() {
  newcase check-fails; files 1; post 1 STUB_FAIL_CALL="POST repos/o/r/check-runs"
  is "a check that can't be written: no comment" "2 0 0" "$rc $(comments) $(checks)"
  newcase check-unread; files 1; post 1 STUB_FAIL_CALL="GET repos/o/r/check-runs/*"
  is "a check that can't be read back: no comment" "2 0 1" "$rc $(comments) $(checks)"
  neutral "a check that can't be read back"
  newcase comments-unread; files 1; post 1 STUB_CURL=500
  is "comments that can't be read: the check stands and no comment" "2 0 1" "$rc $(comments) $(checks)"
  newcase pr-unread; files 1; post 1 STUB_FAIL_CALL="GET repos/o/r/pulls/7"
  is "a PR that can't be read: nothing" "2 0 0" "$rc $(comments) $(checks)"

  # The comment can't be posted. A failed run has left a comment for the commit before.
  newcase comment-fails; report 1; head_is 2; files 2; plan_job=failure; psha='' jshas=''; send 2; plan_job=success
  files 2; post 2 STUB_FAIL_CALL="POST repos/o/r/issues/7/comments"
  is "a comment that can't be posted: it fails and the check is done" '2 2 "done"' "$rc $(comments) $(of 2 .status)"
  neutral "a comment that can't be posted"
  cp "$c/in/record.json" "$c/record.first"
  # A new record that changes a result.
  edit record.json '(.runs[] | select(.claim == 1 and .side == "new") | .status) = 41'; : > "$c/log"; post 2
  is "the same job with other results: it fails and writes nothing" "2 0 2" "$rc $(writes) $(comments)"
  has "the same job with other results: what it says" "$(cat "$c/err")" "has other results than this run"
  cp "$c/record.first" "$c/in/record.json"; : > "$c/log"; post 2
  ran "the same job again"
  is "the same job again: the comment and no new check" "3 3" "$(comments) $(checks)"
  has "the same job again: the earlier failures of the first try" "$(body)" "Earlier reports on this PR: 1 contradicted, 1 worth a look."
  is "the same job again: the older reports are folded" "2" "$(jq '[.[] | select(.body | split("\n")[1] == "<details>")] | length' "$c/comments.json")"

  # A judge job that failed leaves a finished report, and a second try of it changes the results.
  newcase judge-again; files 1 40 40; judge_job=failure; post 1; judge_job=success; : > "$c/log"; post 1
  is "the judge job again, now well: it fails and the first report stays" '2 0 "done"' "$rc $(writes) $(of 1 .status)"
  has "the judge job again, now well: it says why" "$(cat "$c/err")" "has other results than this run. A commit gets only one finished report, so nothing is posted"

  newcase after-failed; files 1; plan_job=failure; psha='' jshas=''; send 1; plan_job=success; post 1
  ran "a run after a failed one"
  is "a run after a failed one: a second comment and a second check" "2 2" "$(comments) $(checks)"
  is "a run after a failed one: the failed comment is folded" \
    "$(printf '<!-- agent-verify %s -->\n<details>\n<summary>Earlier report, for commit `%s`</summary>' "$(id 1)" "$(id 1 | cut -c1-7)")" "$(body 0 | head -n 3)"
  neutral "a run after a failed one"

  # The report job runs again and the PR is still not verified. The first try couldn't post the comment.
  newcase failed-again; report 1; head_is 2; files 2; run_job=failure judge_job=skipped
  post 2 STUB_FAIL_CALL="POST repos/o/r/issues/7/comments"; post 2
  ran "a failed run's report job again"
  is "a failed run's report job again: the comment and no new check" "2 2" "$(comments) $(checks)"
  is "a failed run's report job again: the first line names the commit and the plan" "<!-- agent-verify $(id 2) failed $psha -->" "$(body | head -n 1)"
  has "a failed run's report job again: the comment says why" "$(body)" "was not verified.** $run_words"
  has "a failed run's report job again: it names the earlier failures" "$(body)" "Earlier reports on this PR: 1 contradicted, 1 worth a look."
  : > "$c/log"; post 2
  ran "a failed run's report job a third time"
  is "a failed run's report job a third time: no comment and no check" "0 2 2" "$(writes) $(comments) $(checks)"
  run_job=success judge_job=success; post 2
  is "the same plan, run well: a report and a check of its own" '3 3 "done"' "$(comments) $(checks) $(of 2 .status)"
  is "the same plan, run well: the failed run's comment is folded" "<details>" "$(body 1 | sed -n 2p)"
  # The second of two failed runs couldn't post its comment, and its report job runs again.
  newcase failed-lost; files 1; run_job=failure judge_job=skipped; post 1
  edit plan.json '.status = "no-claims" | .claims = []'; run_job=skipped
  post 1 STUB_FAIL_CALL="POST repos/o/r/issues/7/comments"; post 1
  ran "a lost comment beside another failed run's"
  is "a lost comment beside another failed run's: it is posted, and no new check" "2 2" "$(comments) $(checks)"
  has "a lost comment beside another failed run's: it gives its own reason" "$(body)" "was not verified.** $none_words"
  is "a lost comment beside another failed run's: the other one is folded" "<details>" "$(body 0 | sed -n 2p)"
  : > "$c/log"; post 1
  is "a lost comment beside another failed run's: it is posted once" "0 0" "$rc $(writes)"
  newcase failed-twice; files 1; run_job=failure judge_job=skipped; post 1; replan '.claims[0].expect = "Other."'; post 1
  is "a second failed run with another plan: a comment and a check of its own" "0 2 2" "$rc $(comments) $(checks)"
  run_job=success judge_job=success plan_job=failure psha='' jshas=''
  newcase no-plan-twice; files 1; send 1; send 1; plan_job=success
  is "a second run with no plan: a comment and a check of its own" "0 2 2" "$rc $(comments) $(checks)"
  is "a run with no plan: the first line names the commit alone" "<!-- agent-verify $(id 1) -->" "$(body | head -n 1)"

  newcase shared; report 1
  jq -c 'map(.output.text = (.output.text | sub("\"pr\":7,"; "\"pr\":8,")))' "$c/checks.json" > "$c/edited"; mv "$c/edited" "$c/checks.json"
  echo '[]' > "$c/comments.json"; post 1
  is "a report of another PR on the commit doesn't count" "0 1 2" "$rc $(comments) $(checks)"
  jq -c 'map(.app.id = 15368)' "$c/checks.json" > "$c/edited"; mv "$c/edited" "$c/checks.json"; : > "$c/log"; post 1
  is "a check of another app doesn't count" "0 2 3" "$rc $(comments) $(checks)"
}

ptest_fold() {
  local first tail older wrapped others
  newcase fold
  # Text that gh would give back changed: an escape that is only text, a caret, and a line break of its own.
  first="<!-- agent-verify $(id 9) $(printf '%064d' 9) -->"
  tail=$'**Verifier: old.**\r\n\n```bash\nprintf \'\\u001b[31m \\\\u0007 ^[ \\u009b\'\n```\n<details>\n<summary>Probes</summary>\n\nx\n\n</details>\n'
  older="$first"$'\n'"$tail"
  others=$(jq -nc --arg b "$older" '[{id: 11, body: $b, performed_via_github_app: {id: 6294574}},
    {id: 12, body: $b, performed_via_github_app: {id: 15368}}, {id: 13, body: $b, performed_via_github_app: null},
    {id: 14, body: ("<!-- agent-review -->\nx"), performed_via_github_app: {id: 6294574}},
    {id: 15, body: ("see " + $b), performed_via_github_app: {id: 6294574}}]')
  # Over a page of comments.
  jq -c '[range(1; 101) | {id: (. + 100), body: "chat", performed_via_github_app: null}] + .' <<<"$others" > "$c/comments.json"
  files 1; post 1
  ran "older reports"
  wrapped="$first"$'\n'"<details>"$'\n'"<summary>Earlier report, for commit \`$(id 9 | cut -c1-7)\`</summary>"$'\n\n'"$tail"$'\n\n'"</details>"
  is "an older report is folded, its text byte for byte" true "$(jq -c --arg want "$wrapped" '.[] | select(.id == 11) | .body == $want' "$c/comments.json")"
  is "no other comment is changed" true "$(jq -c --argjson before "$others" '[.[] | select(.id >= 12 and .id <= 15)] == $before[1:]' "$c/comments.json")"
  is "one comment is changed" 1 "$(grep -c '^PATCH repos/o/r/issues' "$c/log")"
  head_is 2; files 2; : > "$c/log"; post 2
  is "an older report is folded once" true "$(jq -c --arg want "$wrapped" '.[] | select(.id == 11) | .body == $want' "$c/comments.json")"
  is "only the report before is folded then" 1 "$(grep -c '^PATCH repos/o/r/issues' "$c/log")"
}

ptest_refold() {
  local own
  newcase refold
  report 1; head_is 2; files 2; post 2; head_is 3; files 3
  post 3 STUB_FAIL_CALL="PATCH repos/o/r/issues/comments/902"
  is "a fold that fails: the job fails after the comment" "2 3" "$rc $(comments)"
  is "a fold that fails: the check is done" '"done"' "$(of 3 .status)"
  own=$(body)
  : > "$c/log"; post 3
  ran "the same job after a fold that failed"
  is "the same job after a fold that failed: it folds what is left, and no comment or check" "3 3 1" "$(comments) $(checks) $(writes)"
  is "the same job after a fold that failed: both older ones are folded" 2 "$(jq '[.[] | select(.body | split("\n")[1] == "<details>")] | length' "$c/comments.json")"
  is "the same job after a fold that failed: its own comment stays open" "$own" "$(body)"

  # One that GitHub always refuses doesn't keep the others open.
  newcase refused-fold
  report 1; head_is 2; files 2; post 2 STUB_FAIL_CALL="PATCH repos/o/r/issues/comments/*"
  jq -c '. + [.[0] + {id: 950}]' "$c/comments.json" > "$c/edited"; mv "$c/edited" "$c/comments.json"
  head_is 3; files 3; : > "$c/log"; post 3 STUB_FAIL_CALL="PATCH repos/o/r/issues/comments/901"
  is "a fold that GitHub refuses: the job fails" 2 "$rc"
  is "a fold that GitHub refuses: the others are folded" '[false,true,true]' \
    "$(jq -c '[.[] | select(.id != 903 and .id != 951) | .body | split("\n")[1] == "<details>"]' "$c/comments.json")"
  has "a fold that GitHub refuses: what it says" "$(cat "$c/err")" "can't fold"

  # A run that failed on the same commit has a comment of its own, which a rerun folds like any older one.
  newcase failed-run; files 1; plan_job=failure; psha='' jshas=''; send 1; plan_job=success
  post 1 STUB_FAIL_CALL="PATCH repos/o/r/issues/comments/901"
  is "a failed run's comment that can't be folded: the job fails" "2 2" "$rc $(comments)"
  : > "$c/log"; post 1
  ran "the same job after that"
  is "the same job after that: the failed run's comment is folded, its own stays open" "true false" \
    "$(jq -r '[.[].body | split("\n")[1] == "<details>"] | map(tostring) | join(" ")' "$c/comments.json")"

  # The head is forced back after a later report, and the earlier job runs again: the later one stays open.
  newcase forced-back; report 1; report 2; head_is 1; files 1; : > "$c/log"; post 1
  ran "the same job after a later report"
  is "the same job after a later report: it folds nothing" "0 false" "$(writes) $(jq '.[-1].body | split("\n")[1] == "<details>"' "$c/comments.json")"

  # A new run after a comment that failed posts nothing: the report is finished.
  newcase new-run; files 1; post 1 STUB_FAIL_CALL="POST repos/o/r/issues/7/comments"
  replan '.claims[0].expect = "Other."'; : > "$c/log"; post 1
  is "a new run after a comment that failed: nothing" "0 0 0 1" "$rc $(writes) $(comments) $(checks)"

  # A late report is one whose commit isn't the head, also on a merged or closed PR.
  newcase closed-head; report 1; head_is 2 '.state = "closed"'; files 2; post 2
  lacks "a closed PR, its head: not folded" "$(body)" "Earlier report, for commit"
  is "a closed PR, its head: the older report is folded" "<details>" "$(body 0 | sed -n 2p)"
  newcase closed-old; report 1; head_is 2; head_is 3 '.state = "closed"'; files 2; : > "$c/log"; post 2
  is "a closed PR, an older commit: folded" "<details>" "$(body | sed -n 2p)"
  is "a closed PR, an older commit: no other report is folded" "0 <!-- agent-verify" \
    "$(grep -c '^PATCH repos/o/r/issues' "$c/log" || true) $(body 0 | sed -n 1p | cut -c1-17)"
  lacks "a closed PR, an older commit: the first report stays open" "$(body 0)" "Earlier report, for commit"
}

ptest_guards() {
  local status field
  # Only the app's comment is the report's own: anyone can comment on a public PR.
  newcase stranger; files 1; post 1 STUB_FAIL_CALL="POST repos/o/r/issues/7/comments"
  jq -nc --arg body "<!-- agent-verify $(id 1) $psha -->" \
    '[{id: 800, body: $body, performed_via_github_app: null}, {id: 801, body: $body, performed_via_github_app: {id: 15368}}]' > "$c/comments.json"
  post 1
  ran "another author's comment with the report's line"
  is "another author's comment with the report's line: the report is posted" 3 "$(comments)"

  # A plan that is not about this run, or that verify-rules refuses, is a bug of the plan job.
  for field in '.pr = 8' '.new = .old' '.repo = "o/x"' '.claims[0].kind = "other"'; do
    newcase "plan-wrong-${field//[^a-z0-9]/}"; files 1; replan "$field"; post 1
    is "a plan with $field: the job fails and posts nothing" "2 0 0" "$rc $(comments) $(checks)"
  done
  # verify-rules would refuse this one too, so the words tell which of the two did.
  newcase plan-status; files 1; replan '.status = "other"'; post 1
  has "a plan with an unknown status: the job says so" "$(cat "$c/err")" "the plan has no status that is known"

  newcase judge-failed-record; files 1; shas; jshas=$(sha "$c/in/record.json"):
  edit record.json '.runs[0].output = "OUTPUTMARK swapped"'; judge_job=failure; send 1; judge_job=success
  unverified "a swapped record after a judge job that failed" "$run_words" 1
  newcase judge-failed-shas; files 1; judge_job=failure; post 1; judge_job=success
  is "a judge job that failed: its answers don't count, though their sha is there" '[0,1]' "$(of 1 '.counts | [.confirmed, .unchecked]')"

  newcase both-places; files 1
  jq -c --arg key "$key" '.runs[5].output = $key | {v, plan_sha, runs, image: $key}' "$c/in/record.json" > "$c/edited"; mv "$c/edited" "$c/in/record.json"
  post 1
  unverified "a credential in an output and elsewhere" "$text_words" 1

  newcase capped; report 1
  jq -c 'map(.output.text |= (fromjson | .earlier = {contradicted: 999, look: 999} | tojson))' "$c/checks.json" > "$c/edited"; mv "$c/edited" "$c/checks.json"
  report 2
  ran "over 999 earlier failures"
  is "over 999 earlier failures: 999" '{"contradicted":999,"look":999}' "$(of 2 .earlier)"
  is "over 999 earlier failures: the title" "1 of 2 held, 1 contradicted; edge cases: 1 worth a look; earlier: 999 contradicted, 999 worth a look" "$(title 2)"

  newcase open-check; report 1
  jq -c 'map(.status = "in_progress")' "$c/checks.json" > "$c/edited"; mv "$c/edited" "$c/checks.json"
  echo '[]' > "$c/comments.json"; post 1
  is "a check that isn't completed doesn't count" "0 1 2" "$rc $(comments) $(checks)"

  newcase newest-done; report 1
  jq -c '. + [.[0] | .id = 20 | .output.text |= (fromjson | .plan = "0" | tojson)]' "$c/checks.json" > "$c/edited"; mv "$c/edited" "$c/checks.json"
  post 1
  has "of two finished reports the newest counts" "$(cat "$c/stdout")" "has the report on"
}

ptest_args() {
  newcase args; files 1; shas
  local word
  for word in 'x' 'o/r;x'; do
    rc=0; env PATH="$curl_stub:$stub:$PATH" STUB_DIR="$c" GH_TOKEN="$app_token" "$vdir/verify-post" "$word" 7 "$(id 1)" "$c/in" "$psha" "$jshas" success success success > /dev/null 2>&1 || rc=$?
    is "the repo $word is refused" 2 "$rc"
  done
  plan_job=done; send 1; plan_job=success
  is "a job result that is no word of GitHub's is refused" "2 0" "$rc $(writes)"
  psha=nope; send 1
  is "a plan sha that is none is refused" "2 0" "$rc $(writes)"
  post 1 GH_TOKEN=
  is "no token is refused" "2 0" "$rc $(writes)"
  for word in '' '86/x'; do
    post 1 GITHUB_RUN_ID="$word"
    is "the run id \"$word\" is refused" "2 0" "$rc $(writes)"
  done
}

# === verify-pick

# pick <--sha|--pr> <value> [NAME=value]...: leaves rc, out, the outputs in one line, and err.
pick() {
  local how=$1 what=$2; shift 2
  : > "$c/out"; rc=0
  env PATH="$curl_stub:$stub:$PATH" STUB_DIR="$c" GH_TOKEN="$app_token" GITHUB_OUTPUT="$c/out" CHECKS_READ_PAUSE=0 "$@" \
    "$vdir/verify-pick" o/r "$how" "$what" > "$c/stdout" 2> "$c/err" || rc=$?
  out=$(tr '\n' ' ' < "$c/out")
}
# waiting <number> [jq filter]...: writes the PRs of commit 1 and their files. PR 7 itself is newcase's.
waiting() {
  local n filter
  : > "$c/pulls"
  while (( $# )); do
    n=$1 filter=${2:-.}; shift; (( $# == 0 )) || shift
    pr_json "$n" "$(id 1)" "$filter" >> "$c/pulls"
    echo '[{"filename": "a.sh", "status": "modified"}]' > "$c/files.$n.json"
    if [[ $n != 7 ]]; then tail -n 1 "$c/pulls" > "$c/pr.$n.json"; id 1 > "$c/commits.$n"; fi
  done
  jq -sc . "$c/pulls" > "$c/pulls.$(id 1).json"
}
# reported <pr> <status> [jq filter on the check run]: a report on commit 1.
reported() {
  jq -nc --argjson pr "$1" --arg status "$2" --arg sha "$(id 1)" \
    '[{id: 41, name: "verifier report", head_sha: $sha, status: "completed", conclusion: "neutral", app: {id: 6294574},
       output: {text: ({v: 1, pr: $pr, status: $status} | tojson)}}]' | jq -c "${3:-.}" > "$c/checks.json"
}
gone() { is "pick: $1: no" "0 go=false pr= head= " "$rc $out"; }
goes() { is "pick: $1: yes" "0 go=true pr=$2 head=$(id 1) " "$rc $out"; }
# red <name> <why>: an error, with nothing written.
red() { is "pick: $1: an error and no output" "2 " "$rc $out"; has "pick: $1: it says why" "$(cat "$c/err")" "$2"; }

ptest_pick() {
  local row
  newcase pick; waiting 7; pick --sha "$(id 1)"; goes "a PR that waits" 7
  has "pick: it says why" "$(cat "$c/stdout")" "waits for the owner"
  while IFS='|' read -r name filter why; do
    waiting 7 "$filter"; pick --sha "$(id 1)"; gone "$name"
    has "pick: $name: the log says why" "$(cat "$c/stdout")" "$why"
  done <<EOF
a closed PR|.state = "closed"|not open
a release PR from dev to main|.base.ref = "main"|does not go into dev
a head that is another commit|.head.sha = "$(id 2)"|another commit
a fork|.head.repo.full_name = "x/r"|fork
a fork that is gone|.head.repo = null|fork
no label|.labels = [{name: "needs-review"}]|awaiting-owner
EOF
  waiting 7; echo '[{"filename": "a.md"}, {"filename": "docs/b.md", "previous_filename": "c.md"}]' > "$c/files.7.json"
  pick --sha "$(id 1)"; gone "Markdown only"
  echo '[{"filename": "a.md", "previous_filename": "a.sh"}]' > "$c/files.7.json"; pick --sha "$(id 1)"; goes "a script renamed to Markdown" 7
  echo '[{"filename": "a.md"}, {"filename": "a.sh"}]' > "$c/files.7.json"; pick --sha "$(id 1)"; goes "one file that is not Markdown" 7
  jq -nc '[range(100) | {filename: "d\(.).md"}] + [{filename: "a.sh"}]' > "$c/files.7.json"
  pick --sha "$(id 1)"; goes "a script on the second page of files" 7
  waiting 7
  for row in done failed; do reported 7 "$row"; pick --sha "$(id 1)"; gone "a $row report on the commit"; done
  reported 8 done; pick --sha "$(id 1)"; goes "a report of another PR on the commit" 7
  reported 7 done '.[0].app.id = 15368'; pick --sha "$(id 1)"; goes "a check of another app" 7
  reported 7 done '.[0].name = "verifier"'; pick --sha "$(id 1)"; goes "a check of another name" 7
  reported 7 done '.[0].status = "in_progress"'; pick --sha "$(id 1)"; goes "a check that isn't completed" 7
  rm "$c/checks.json"
  waiting 9 . 7 '.labels = []'; pick --sha "$(id 1)"; goes "of two PRs the one that waits" 9
  waiting 9 . 7 .; pick --sha "$(id 1)"; goes "of two that wait the lowest number" 7
  reported 7 done; pick --sha "$(id 1)"; goes "of two that wait the one without a report" 9
  rm "$c/checks.json"
  echo '[]' > "$c/pulls.$(id 1).json"; pick --sha "$(id 1)"; gone "a commit of no PR"

  # By hand.
  pr_json 7 "$(id 1)" '.state = "closed" | .merged = true | .labels = []' > "$c/pr.json"
  pick --pr 7; goes "by hand, a merged PR" 7
  pr_json 7 "$(id 1)" '.head.repo.full_name = "x/r"' > "$c/pr.json"; pick --pr 7; gone "by hand, a fork"
  pr_json 7 "$(id 1)" > "$c/pr.json"
  reported 7 done; pick --pr 7; gone "by hand, a finished report"
  reported 7 failed; pick --pr 7; goes "by hand, a run that failed" 7
  reported 8 done; pick --pr 7; goes "by hand, the report of another PR" 7
  pr_json 7 "$(id 1)" '.base.ref = "main"' > "$c/pr.json"; pick --pr 7; gone "by hand, a release PR from dev to main"
  has "pick: by hand, a release PR: the log says why" "$(cat "$c/stdout")" "does not go into dev"
  pr_json 7 "$(id 1)" > "$c/pr.json"

  # Earlier reports that can't be read: verify-post would post nothing, so nothing is spent on the PR. With no
  # other PR to take, the run is red, so that it can be repeated.
  waiting 7; pick --sha "$(id 1)" STUB_FAIL_CALL="GET graphql"; red "earlier reports that can't be read" "not PR #7: its earlier reports can't be read: can't read PR #7's force-pushes"
  pick --pr 7 STUB_FAIL_CALL="GET graphql"; red "by hand, earlier reports that can't be read" "not PR #7: its earlier reports can't be read: can't read PR #7's force-pushes"
  waiting 7 . 9 .; pick --sha "$(id 1)" STUB_FAIL_CALL="GET repos/o/r/pulls/7/commits*"
  goes "of two that wait the one whose earlier reports can be read" 9
  pick --sha "$(id 1)" STUB_FAIL_CALL="GET graphql"; red "of two that wait none can be read" "not PR #7: its earlier reports can't be read"
  has "pick: of two that wait none can be read: the log names the other too" "$(cat "$c/stdout")" "not PR #9: its earlier reports can't be read"
  waiting 7 . 9 '.labels = []'; pick --sha "$(id 1)" STUB_FAIL_CALL="GET graphql"
  red "one can't be read and the next doesn't wait" "not PR #7: its earlier reports can't be read"
  waiting 7 '.labels = []'; pick --sha "$(id 1)" STUB_FAIL_CALL="GET graphql"; gone "a PR that doesn't wait is not read"
  waiting 7; pr_json 7 "$(id 1)" '.commits = 251' > "$c/pr.json"
  for row in "--sha $(id 1)" "--pr 7"; do
    pick $row; red "more commits than GitHub lists, ${row%% *}" "PR #7 has 251 commits, over the 250 GitHub lists"
  done
  pr_json 7 "$(id 1)" > "$c/pr.json"
  # A report on a commit that a force-push replaced doesn't stop a new one.
  jq -nc --arg sha "$(id 2)" '[{id: 41, name: "verifier report", head_sha: $sha, status: "completed", app: {id: 6294574}, output: {text: "{\"pr\": 7, \"status\": \"done\"}"}}]' > "$c/checks.json"
  mkdir "$c/compare"; id 2 > "$c/compare/$(id 2)"; id 2 > "$c/pushed"
  pick --sha "$(id 1)"; goes "a report on a commit before" 7
  rm -r "$c/checks.json" "$c/compare" "$c/pushed"

  # Errors.
  waiting 7; pick --sha "$(id 1)" STUB_FAIL_CALL="GET repos/o/r/commits/*/check-runs*"
  is "pick: checks that can't be read: an error and no output" "2 " "$rc $out"
  pick --sha "$(id 1)" STUB_FAIL_CALL="GET repos/o/r/pulls/7/files*"
  is "pick: files that can't be read: an error" "2 " "$rc $out"
  pick --sha abc; is "pick: a short commit is refused" "2 " "$rc $out"
  pick --pr 0; is "pick: PR 0 is refused" "2 " "$rc $out"
  is "pick: it only reads" 0 "$(writes)"

  is "the app's id is the sign-off command's" "$(sed -n 's/^APP_ID=//p' "$here/../signoff-agent-pr")" "$(sed -n 's/^APP_ID=//p' "$vdir/reports.sh")"
}

# The reports stand on the second page of the comments. This group runs before the others, because the check in
# review/checks/failing-calls lets a call fail only in the first starts that make it, and with a single page
# a count that fails changes nothing.
newcase pages
jq -nc --arg b "<!-- agent-verify $(id 9) $(printf '%064d' 9) -->"$'\n**Verifier: old.**' '
  [range(1; 101) | {id: ., body: "chat", performed_via_github_app: null}] + [{id: 101, body: $b, performed_via_github_app: {id: 6294574}}]' > "$c/comments.json"
files 1; post 1
ran "a second page of comments"
is "a second page of comments: the older report on it is folded" "102 <details>" "$(comments) $(body 100 | sed -n 2p)"
post 1
ran "a second page of comments, the same job again"
is "a second page of comments, the same job again: it finds its report there" "102 1" "$(comments) $(checks)"

# The groups run beside each other, so that the runner stays short.
ptests="ptest_whole ptest_plan ptest_record ptest_judge ptest_text ptest_late ptest_chain ptest_title ptest_replaced ptest_failures ptest_fold ptest_refold ptest_guards ptest_args ptest_pick"
for ptest in $ptests; do
  ( trap - EXIT; n=0 fail=0; $ptest; echo "$n $fail" > "$tmp/$ptest.counts" ) > "$tmp/$ptest.out" 2>&1 &
done
wait
for ptest in $ptests; do
  cat "$tmp/$ptest.out"
  if read -r tn tfail 2>/dev/null < "$tmp/$ptest.counts"; then n=$((n + tn)); fail=$((fail + tfail)); else bad "$ptest stopped before its end"; fi
done

finished=1
if (( fail )); then printf '%s of %s verify-post checks failed\n' "$fail" "$n"; exit 1; fi
printf '%s of %s verify-post checks pass\n' "$n" "$n"

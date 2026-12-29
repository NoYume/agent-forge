#!/usr/bin/env bash
# Tests for the review's flow: review.yml read as text, and the three jobs run in the workflow's order
# (review-run start, the reading job's review-read steps, review-run finish) under its conditions.
# Nothing here talks to GitHub or to a model: gh is the stub in review-cases/bin over the gate tests'
# stub, and the model is review-cases/claude. The stubs answer for PR 7 of o/r at the head abc123.
# GATE picks the scripts under test and REVIEW_WORKFLOW the workflow file. The defaults are the templates.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
GATE=${GATE:-$here/../templates/agent-repo/.github/agent-gate}
wf=${REVIEW_WORKFLOW:-$here/../templates/agent-repo/.github/workflows/review.yml}
run=$GATE/review-run
read_script=$GATE/review-read
gather=$GATE/review-gather
fx=$here/apply-cases
stub=$here/review-cases/claude
bot=penguin-review-bot
app_token=ghs_appTokenForTheTests read_token=ghs_readTokenForTheTests thread_token=ghs_threadTokenForTheTests
model_token=sk-test-modelTokenForTheTests
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT
unset GATE_EVENT_ACTION GATE_EVENT_LABEL GATE_EVENT_SENDER GATE_EVENT_BASE GATE_EVENT_BEFORE GATE_REPO_OWNER GATE_RUN_ATTEMPT \
  PR_HEAD_SHA AGENT_AUTOMERGE GITHUB_ACTIONS AGENT_REVIEW_MODE AGENT_REVIEW_LEVEL STUB_FAIL STUB_NOT_FOUND STUB_CLAUDE GITHUB_OUTPUT \
  REVIEW_START_HEAD REVIEW_CHECK_ID REVIEW_READ_RESULT REVIEW_RESULT_DIR REVIEW_DIR REVIEW_CLAUDE REVIEW_THREAD_TOKEN REVIEW_TOKEN_CHECK \
  CLAUDE_CODE_OAUTH_TOKEN GATE_APP_SLUG REVIEW_START_ATTEMPT GITHUB_RUN_ATTEMPT

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
check_not() { local name=$1; shift; n=$((n + 1)); if "$@" >/dev/null 2>&1; then bad "$name"; fi; }
# want_rc <name> <case> <got> <wanted>: an exit status, with the start of what the half said when it differs.
want_rc() { n=$((n + 1)); (( $3 == $4 )) || bad "$1: exit $3, want $4  $(cat "$2/start.err" "$2/err" 2>/dev/null | head -n 3 | tr '\n' ' ' | head -c 300)"; }

# --- the workflow, read as text.
job_of() { # job_of <id>: the lines of that job, up to the next job
  awk -v want="  $1:" '/^jobs:/ {j = 1; next} j && /^  [^ #]/ {hit = ($0 == want)} j && hit' "$wf" 2>/dev/null
}
step_of() { # step_of <job file> <id>: the lines of the step with that id, up to the next step or comment
  awk -v want="        id: $2" -v first="      - id: $2" '
    /^      (- |# )/ { if (hit) exit; blk = "" }
    { blk = blk $0 "\n" }
    $0 == want || $0 == first { hit = 1 }
    END { if (hit) printf "%s", blk }' "$1"
}
# wf_text: every line that is not blank and does not start with # after its spaces. A comment at the
# end of a value line stays in the line.
wf_text() { grep -vE '^[[:space:]]*(#|$)' "$wf" 2>/dev/null; }
wf_text >"$tmp/wf-text" || true
for j in start read review; do job_of "$j" | grep -vE '^[[:space:]]*(#|$)' >"$tmp/job-$j" || true; done
step_of "$tmp/job-read" prepare >"$tmp/step-prepare"; step_of "$tmp/job-read" review >"$tmp/step-review"
step_of "$tmp/job-read" shape >"$tmp/step-shape"; step_of "$tmp/job-read" result >"$tmp/step-result"

# The whole text is pinned, so a line added, removed, changed or moved anywhere in the file fails: a
# key in any spelling, another step, another trigger, a changed value. The checks after the pin say why
# a line matters. An action's commit may change: Dependabot moves it, and the owner signs that PR off.
cat >"$tmp/pin" <<'PIN'
name: Review
on:
  pull_request_target:
    branches: [dev]
    types: [opened, synchronize, reopened, ready_for_review]
permissions: {}
concurrency:
  group: review-${{ github.event.pull_request.number }}
  cancel-in-progress: false
  queue: max
jobs:
  start:
    name: "review: start"
    runs-on: ubuntu-latest
    timeout-minutes: 5
    environment: agent-verdict
    permissions:
      actions: read
      contents: read
      pull-requests: write
    outputs:
      plan: ${{ steps.start.outputs.plan }}
      level: ${{ steps.start.outputs.level }}
      head: ${{ steps.start.outputs.head }}
      check_id: ${{ steps.start.outputs.check_id }}
      slug: ${{ steps.start.outputs.slug }}
      attempt: ${{ github.run_attempt }}
    steps:
      - uses: actions/checkout@COMMIT
        with:
          sparse-checkout: .github/agent-gate
          persist-credentials: false
      - id: app
        uses: actions/create-github-app-token@COMMIT
        with:
          client-id: ${{ vars.AGENT_APP_CLIENT_ID }}
          private-key: ${{ secrets.AGENT_APP_KEY }}
          permission-checks: write
          permission-pull-requests: write
          permission-issues: write
          permission-contents: read
      - name: Start the review
        id: start
        env:
          GH_TOKEN: ${{ steps.app.outputs.token }}
          REVIEW_THREAD_TOKEN: ${{ github.token }}
          GATE_APP_SLUG: ${{ steps.app.outputs.app-slug }}
          REPO: ${{ github.repository }}
          PR: ${{ github.event.pull_request.number }}
          AGENT_REVIEW_MODE: ${{ vars.AGENT_REVIEW_MODE }}
          AGENT_REVIEW_LEVEL: ${{ vars.AGENT_REVIEW_LEVEL }}
          AGENT_AUTOMERGE: ${{ vars.AGENT_AUTOMERGE }}
        run: .github/agent-gate/review-run start "$REPO" "$PR"
  read:
    name: "review: read"
    needs: start
    if: needs.start.outputs.attempt == github.run_attempt && (needs.start.outputs.plan == 'review' || needs.start.outputs.plan == 'settle')
    runs-on: ubuntu-latest
    timeout-minutes: 20
    environment: agent-model
    permissions:
      checks: read
      contents: read
      pull-requests: read
    steps:
      - uses: actions/checkout@COMMIT
        with:
          persist-credentials: false
      - name: Name the default branch
        env:
          DEFAULT_BRANCH: ${{ github.event.repository.default_branch }}
        run: git remote set-head origin "$DEFAULT_BRANCH"
      - name: Read the PR
        id: prepare
        env:
          GH_TOKEN: ${{ github.token }}
          REVIEW_DIR: ${{ runner.temp }}/review
          REPO: ${{ github.repository }}
          PR: ${{ github.event.pull_request.number }}
          HEAD: ${{ needs.start.outputs.head }}
          SLUG: ${{ needs.start.outputs.slug }}
          AGENT_REVIEW_MODE: ${{ vars.AGENT_REVIEW_MODE }}
          AGENT_REVIEW_LEVEL: ${{ vars.AGENT_REVIEW_LEVEL }}
          AGENT_AUTOMERGE: ${{ vars.AGENT_AUTOMERGE }}
        run: .github/agent-gate/review-read prepare "$REPO" "$PR" "$HEAD" "$SLUG"
      - name: Review the PR
        id: review
        if: needs.start.outputs.plan == 'review'
        continue-on-error: true
        timeout-minutes: 10
        env:
          CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          REVIEW_DIR: ${{ runner.temp }}/review
          LEVEL: ${{ needs.start.outputs.level }}
        run: .github/agent-gate/review-read review "$LEVEL"
      - name: Shape the findings
        id: shape
        if: needs.start.outputs.plan == 'settle' || steps.review.outcome == 'success'
        continue-on-error: true
        timeout-minutes: 3
        env:
          CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          REVIEW_DIR: ${{ runner.temp }}/review
          PLAN: ${{ needs.start.outputs.plan }}
        run: .github/agent-gate/review-read shape "$PLAN"
      - name: Write the result
        id: result
        if: ${{ !cancelled() }}
        env:
          REVIEW_DIR: ${{ runner.temp }}/review
          REVIEW_TOKEN_CHECK: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          REVIEW_OUTCOME: ${{ steps.review.outcome }}
          SHAPE_OUTCOME: ${{ steps.shape.outcome }}
        run: .github/agent-gate/review-read result "${REVIEW_OUTCOME:-skipped}" "${SHAPE_OUTCOME:-skipped}"
      - name: Keep the result
        if: ${{ !cancelled() && steps.result.outcome == 'success' }}
        uses: actions/upload-artifact@COMMIT
        with:
          name: review-result-${{ github.run_attempt }}
          path: ${{ runner.temp }}/review/result.json
          if-no-files-found: error
          retention-days: 1
  review:
    name: review
    needs: [start, read]
    if: ${{ always() }}
    runs-on: ubuntu-latest
    timeout-minutes: 10
    environment: agent-verdict
    permissions:
      actions: read
      contents: write
      pull-requests: write
    steps:
      - uses: actions/checkout@COMMIT
        with:
          sparse-checkout: .github/agent-gate
          persist-credentials: false
      - id: app
        uses: actions/create-github-app-token@COMMIT
        with:
          client-id: ${{ vars.AGENT_APP_CLIENT_ID }}
          private-key: ${{ secrets.AGENT_APP_KEY }}
          permission-checks: write
          permission-pull-requests: write
          permission-issues: write
          permission-contents: read
      - name: Fetch the result
        if: needs.read.result == 'success' || needs.read.result == 'failure'
        continue-on-error: true
        uses: actions/download-artifact@COMMIT
        with:
          name: review-result-${{ github.run_attempt }}
          path: ${{ runner.temp }}/review-result
      - name: Finish the review
        env:
          GH_TOKEN: ${{ steps.app.outputs.token }}
          REVIEW_THREAD_TOKEN: ${{ github.token }}
          REVIEW_TOKEN_CHECK: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          GATE_APP_SLUG: ${{ steps.app.outputs.app-slug }}
          REPO: ${{ github.repository }}
          PR: ${{ github.event.pull_request.number }}
          REVIEW_START_HEAD: ${{ needs.start.outputs.head }}
          REVIEW_CHECK_ID: ${{ needs.start.outputs.check_id }}
          REVIEW_START_ATTEMPT: ${{ needs.start.outputs.attempt }}
          REVIEW_READ_RESULT: ${{ needs.read.result }}
          REVIEW_RESULT_DIR: ${{ runner.temp }}/review-result
          AGENT_REVIEW_MODE: ${{ vars.AGENT_REVIEW_MODE }}
          AGENT_REVIEW_LEVEL: ${{ vars.AGENT_REVIEW_LEVEL }}
          AGENT_AUTOMERGE: ${{ vars.AGENT_AUTOMERGE }}
        run: .github/agent-gate/review-run finish "$REPO" "$PR"
PIN
sed -E 's/@[0-9a-f]{40} # v[0-9]+\.[0-9]+\.[0-9]+$/@COMMIT/' "$tmp/wf-text" >"$tmp/wf-any-commit"
check "workflow: it is the pinned text" diff "$tmp/pin" "$tmp/wf-any-commit"
# CI compares the two files as well. Here the comparison runs with every other check of the workflow.
check "workflow: the copy in .github is the template" cmp "$here/../templates/agent-repo/.github/workflows/review.yml" "$here/../../.github/workflows/review.yml"
check "workflow: there are three jobs, in order" test "$(awk '/^jobs:/ {j = 1; next} j && /^  [^ #]/' "$wf" 2>/dev/null | paste -sd, -)" = '  start:,  read:,  review:'
# GitHub counts a skipped required check as passed. The job named review is the one a ruleset requires,
# so it runs whatever happened to the two before it.
check "workflow: the last job always runs" grep -qxF '    if: ${{ always() }}' "$tmp/job-review"
check "workflow: the last job reports as review" grep -qxF '    name: review' "$tmp/job-review"
# always() also ignores a cancel, so only the time limit stops a hung job that holds the key.
check "workflow: the start job has a time limit" grep -qxF '    timeout-minutes: 5' "$tmp/job-start"
check "workflow: the last job has a time limit" grep -qxF '    timeout-minutes: 10' "$tmp/job-review"
# The reading job's files are data. They land in the runner's temp folder, so none of them can replace a
# script the next step runs from the checkout.
check "workflow: the artifact lands outside the checkout" grep -qxF '          path: ${{ runner.temp }}/review-result' "$tmp/job-review"
check "workflow: the last job reads the result from that folder" grep -qxF '          REVIEW_RESULT_DIR: ${{ runner.temp }}/review-result' "$tmp/job-review"
# An artifact's name holds the attempt, so a rerun never downloads what an earlier attempt uploaded.
check "workflow: the artifact is named for the attempt, on both sides" test "$(grep -cxF '          name: review-result-${{ github.run_attempt }}' "$tmp/wf-text")" = 2
# "Re-run failed jobs" reruns the last job alone, with the first job's outputs of an earlier attempt.
# The last job has to see that, and the reading job must not spend a model call on it.
check "workflow: start hands on the attempt it ran in" grep -qxF '      attempt: ${{ github.run_attempt }}' "$tmp/job-start"
check "workflow: the reading job runs only in the attempt start ran in" grep -qxF "    if: needs.start.outputs.attempt == github.run_attempt && (needs.start.outputs.plan == 'review' || needs.start.outputs.plan == 'settle')" "$tmp/job-read"
check "workflow: the last job learns which attempt start ran in" grep -qxF '          REVIEW_START_ATTEMPT: ${{ needs.start.outputs.attempt }}' "$tmp/job-review"
check "workflow: a started run is never cancelled by a newer one" grep -qxF '  cancel-in-progress: false' "$tmp/wf-text"
check "workflow: a waiting run is never dropped" grep -qxF '  queue: max' "$tmp/wf-text"
check "workflow: the model job runs in agent-model" grep -qxF '    environment: agent-model' "$tmp/job-read"
check_not "workflow: the model job has no key" grep -qE 'AGENT_APP_KEY|create-github-app-token|agent-verdict' "$tmp/job-read"
for j in start review; do
  check "workflow: the $j job runs in agent-verdict" grep -qxF '    environment: agent-verdict' "$tmp/job-$j"
  check_not "workflow: the $j job runs no model" grep -qE 'review-read|claude|agent-model' "$tmp/job-$j"
done
# The model token goes to the two model steps. The result step and the last job get it only to compare:
# a list that holds it is not uploaded, and not posted.
check "workflow: the model token is named in the two model steps and the two text checks only" \
  test "$(grep -c 'secrets.CLAUDE_CODE_OAUTH_TOKEN' "$tmp/wf-text")" = 4 -a "$(grep -c 'CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}' "$tmp/step-review")" = 1 \
    -a "$(grep -c 'CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}' "$tmp/step-shape")" = 1 \
    -a "$(grep -c 'REVIEW_TOKEN_CHECK: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}' "$tmp/step-result")" = 1 \
    -a "$(grep -c 'REVIEW_TOKEN_CHECK: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}' "$tmp/job-review")" = 1
for s in review shape; do
  check "workflow: the $s step is there" test -s "$tmp/step-$s"
  check_not "workflow: the $s step gets no GitHub token" grep -qE 'GH_TOKEN|GITHUB_TOKEN|github\.token|steps\.app' "$tmp/step-$s"
  check "workflow: the $s step can't fail the job" grep -qxF '        continue-on-error: true' "$tmp/step-$s"
done
check "workflow: the reading job's own token can't write" test "$(sed -n '/^    permissions:/,/^    steps:/p' "$tmp/job-read" | paste -sd, -)" = '    permissions:,      checks: read,      contents: read,      pull-requests: read,    steps:'
check_not "workflow: no checkout keeps its credentials" grep -q 'persist-credentials: true' "$tmp/wf-text"
check "workflow: every checkout drops its credentials" test "$(grep -c 'actions/checkout@' "$tmp/wf-text")" = 3 -a "$(grep -cxF '          persist-credentials: false' "$tmp/wf-text")" = 3
# No text the PR controls reaches a command line: a run line holds no expression at all, and the only
# event values the file reads are the PR's number and the default branch's name.
check_not "workflow: no run line holds an expression" grep -E '^ *run:.*\$\{\{' "$tmp/wf-text"
check_not "workflow: no run line is a block" grep -E '^ *run: *[>|]' "$tmp/wf-text"
check "workflow: the only event values are the PR's number and the default branch" \
  test "$(grep -oE 'github\.event\.[A-Za-z_.]+' "$tmp/wf-text" | sort -u | paste -sd, -)" = 'github.event.pull_request.number,github.event.repository.default_branch'
check_not "workflow: the branch's name is read nowhere" grep -qE 'github\.head_ref|github\.ref_name' "$tmp/wf-text"
check "workflow: every action is pinned by commit, with its version" \
  test "$(grep -cE '^ *(- )?uses: ' "$tmp/wf-text")" = "$(grep -cE '^ *(- )?uses: [a-z-]+/[a-z-]+@[0-9a-f]{40} # v[0-9]+\.[0-9]+\.[0-9]+$' "$tmp/wf-text")" -a -s "$tmp/wf-text"
check "workflow: the trigger is PRs into dev" test "$(sed -n '2,5p' "$tmp/wf-text" | paste -sd, -)" = 'on:,  pull_request_target:,    branches: [dev],    types: [opened, synchronize, reopened, ready_for_review]'
check "workflow: the token has no permission outside a job" grep -qxF 'permissions: {}' "$tmp/wf-text"

# --- the flow. Each case is a folder the stubs read: the gate tests' fixtures, the checkout the reading
# job runs from (a repo whose origin/HEAD holds a REVIEW.md) and the archives of the PR's head and base.
fcase() {
  local c tree sha; c=$(mktemp -d "$tmp/case.XXXXXX"); cp "$fx"/api/* "$c/"; mkdir "$c/checks"; : >"$c/log"
  jq '.user = {login: "author"} | .draft = false | .head.repo = {full_name: "o/r"} | .base.repo += {full_name: "o/r", owner: {login: "o"}}
      | .base.sha = "ba5e00" | .labels = []' "$fx/api/pr.json" >"$c/pr.json"
  mkdir -p "$c/src/o-r-abc123/src" "$c/src/o-r-ba5e00/src"
  echo 'export const a = 2' >"$c/src/o-r-abc123/src/app.ts"
  echo 'export const a = 1' >"$c/src/o-r-ba5e00/src/app.ts"
  tar -czf "$c/tarball.abc123" -C "$c/src" o-r-abc123
  tar -czf "$c/tarball.ba5e00" -C "$c/src" o-r-ba5e00
  git -c init.defaultBranch=main init -q "$c/checkout"
  echo 'Do not report findings in ignored/.' >"$c/checkout/REVIEW.md"
  git -C "$c/checkout" add REVIEW.md
  tree=$(git -C "$c/checkout" write-tree)
  sha=$(git -C "$c/checkout" -c user.name=t -c user.email=t@example.com commit-tree "$tree" -m rules)
  git -C "$c/checkout" update-ref refs/remotes/origin/main "$sha"
  git -C "$c/checkout" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  printf '%s' "$sha" >"$c/rules-sha"
  printf '%s' "$c"
}
# a_run <id> <status> <conclusion> <app slug> <name> <text>: one check run, as GitHub lists it. on_commit <case> <sha> takes them on stdin.
a_run() { jq -cn --argjson id "$1" --arg st "$2" --arg co "$3" --arg app "$4" --arg n "$5" --arg text "$6" \
  '{id: $id, name: $n, status: $st, conclusion: (if $co == "" then null else $co end), app: {slug: $app},
    output: {title: "t", summary: "s", text: (if $text == "" then null else $text end)}}'; }
on_commit() { jq -s '{total_count: length, check_runs: .}' >"$1/checks/$2.json"; }
gate_state() { # gate_state <signoff>: the gate's state for PR 7 at abc123, as its check holds it
  jq -cn --arg s "$1" '{v: 2, pr: 7, base: "dev", head: "abc123", tier: "owner", signoff: $s, reasons: [{code: "needs-review"}],
    record: {files: {}, reasons: ["needs-review"]}, needs_review: true}'; }
# files_of <case>: the PR's files as review-gather fingerprints them, for a record that has seen them.
files_of() { env PATH="$here/review-cases/bin:$PATH" STUB_DIR="$1" GH_TOKEN=$app_token GATE_APP_SLUG=$bot GITHUB_RUN_ID=70 "$gather" o/r 7 | jq -c .files; : >"$1/log"; rm -f "$1/tokens"; }
# with_record <case> <verdict> <cause> <findings as JSON>: the head holds the review's record of a run that saw the PR's files.
with_record() {
  jq -cn --argjson files "$(files_of "$1")" --arg v "$2" --arg c "$3" --argjson f "$4" \
    '{v: 1, pr: 7, base: "dev", head: "abc123", run: 70, verdict: $v, cause: $c, mode: "observe", level: "medium",
      reviewed: {head: "abc123", files: $files}, next_id: (($f | length) + 1), findings: $f,
      notes: {nits: [], pre_existing: [], not_checked: "", left_out: 0}, signoff: null}' >"$1/rec.json"
  a_run 20 completed "$([[ $2 == pass ]] && echo success || echo failure)" "$bot" 'review verdict' "$(cat "$1/rec.json")" | on_commit "$1" abc123
}
open_f1='[{"id": "f1", "severity": "important", "category": "other", "path": "src/app.ts", "line": 3, "text": "The loop skips the last item.", "state": "open",
  "rounds": 0, "comment": 4711, "seen": 4711, "held": false, "author_reason": "", "reviewer_reason": ""}]'
one_finding='{"findings": [{"ref": "new", "severity": "important", "category": "other", "path": "src/app.ts", "line": 3, "text": "A bug.", "state": "open", "reply": ""}], "rules_followed": true, "not_checked": ""}'

# The three jobs. Each takes the case and then VAR=value words for its environment.
# start_job: the start job's script step. Its exit status goes to start_rc, and what it wrote to
# GITHUB_OUTPUT to o_plan, o_level, o_head, o_check_id and o_slug, as the workflow hands them on.
out_of() { sed -n "s/^$2=//p" "$1/start.out" | tail -n 1; }
start_job() {
  local c=$1; shift; : >"$c/start.out"; start_rc=0
  env PATH="$here/review-cases/bin:$PATH" STUB_DIR="$c" GH_TOKEN=$app_token REVIEW_THREAD_TOKEN=$thread_token GATE_APP_SLUG=$bot GITHUB_RUN_ID=77 GITHUB_OUTPUT="$c/start.out" "$@" \
    "$run" start o/r 7 >"$c/start.stdout" 2>"$c/start.err" || start_rc=$?
  o_plan=$(out_of "$c" plan) o_level=$(out_of "$c" level) o_head=$(out_of "$c" head) o_check_id=$(out_of "$c" check_id) o_slug=$(out_of "$c" slug)
}
# read_job: the reading job. It runs when the workflow's condition on the plan holds, and then runs the
# steps in the workflow's order under their conditions. read_result is what GitHub calls the job's
# result: skipped, success or failure. The result file is the artifact, copied to where the last job
# downloads it.
read_job() {
  local c=$1 review_outcome=skipped shape_outcome=skipped prc=0; shift
  read_result=skipped
  [[ $o_plan == review || $o_plan == settle ]] || return 0
  : >"$c/read.ran"
  rd() { ( cd "$c/checkout" && env PATH="$here/review-cases/bin:$PATH" STUB_DIR="$c" REVIEW_DIR="$c/review" REVIEW_CLAUDE="$stub" GITHUB_RUN_ID=77 "$@" ) >>"$c/read.out" 2>>"$c/read.err"; }
  rd GH_TOKEN=$read_token "$@" "$read_script" prepare o/r 7 "$o_head" "$o_slug" || prc=$?
  if (( prc == 0 )); then
    if [[ $o_plan == review ]]; then
      if rd CLAUDE_CODE_OAUTH_TOKEN=$model_token "$@" "$read_script" review "$o_level"; then review_outcome=success; else review_outcome=failure; fi
    fi
    if [[ $o_plan == settle || $review_outcome == success ]]; then
      if rd CLAUDE_CODE_OAUTH_TOKEN=$model_token "$@" "$read_script" shape "$o_plan"; then shape_outcome=success; else shape_outcome=failure; fi
    fi
  fi
  if rd REVIEW_TOKEN_CHECK=$model_token "$read_script" result "$review_outcome" "$shape_outcome"; then mkdir -p "$c/review-result"; cp "$c/review/result.json" "$c/review-result/result.json"; fi
  if (( prc == 0 )); then read_result=success; else read_result=failure; fi
}
# finish_job: the last job's script step, with what the workflow hands it from the other two. Its exit status goes to rc.
finish_job() {
  local c=$1; shift; rc=0
  env PATH="$here/review-cases/bin:$PATH" STUB_DIR="$c" GH_TOKEN=$app_token REVIEW_THREAD_TOKEN=$thread_token REVIEW_TOKEN_CHECK=$model_token \
    GATE_APP_SLUG=$bot GITHUB_RUN_ID=77 REVIEW_START_HEAD="$o_head" REVIEW_CHECK_ID="$o_check_id" REVIEW_READ_RESULT="$read_result" \
    REVIEW_START_ATTEMPT=1 GITHUB_RUN_ATTEMPT=1 REVIEW_RESULT_DIR="$c/review-result" "$@" "$run" finish o/r 7 >"$c/out" 2>"$c/err" || rc=$?
}
flow() { start_job "$@"; read_job "$@"; finish_job "$@"; }

# check_json <case> [<id>]: the check run the stub kept under that id (41 is the one start makes).
check_json() { cat "$1/check.${2:-41}.json" 2>/dev/null; }
record_of() { check_json "$@" | jq -r '.output.text // ""'; }
calls() { if [[ -f $1/claude.calls ]]; then wc -l <"$1/claude.calls" | tr -d ' '; else echo 0; fi; }
posts() { grep -c "^$2" "$1/log" || true; }   # posts <case> <start of a log line>: how many such calls
no_green() { ! grep -l '"success"' "$1"/check.*.json >/dev/null 2>&1; }
nothing_posted() { ! grep -qE '^(POST|PATCH) repos/o/r/(pulls|issues)|^GRAPHQL' "$1/log"; }
sum_of() { printf '%s' "$1" | cksum | cut -d' ' -f1; }

# A new PR with one Important finding.
c=$(fcase); printf '%s\n' "$one_finding" >"$c/list.json"; flow "$c"
want_rc "a new PR: start" "$c" "$start_rc" 0
check "a new PR: start says review, at the default level" test "$o_plan" = review -a "$o_level" = medium
check "a new PR: start names the head, the check and the app" test "$o_head" = abc123 -a "$o_check_id" = 41 -a "$o_slug" = "$bot"
check "a new PR: start writes its five outputs and nothing else" test "$(cut -d= -f1 "$c/start.out" | sort | paste -sd, -)" = 'check_id,head,level,plan,slug'
check "a new PR: the reading job ran both calls" test -e "$c/read.ran" -a "$(calls "$c")" = 2 -a "$read_result" = success
check "a new PR: no GitHub token reaches the model" test -s "$c/claude.args" -a -z "$(grep -E '^(gh-token|github-token) set$' "$c/claude.args")"
check "a new PR: the PR is read with the reading job's own token" grep -qx "GET repos/o/r/tarball/abc123 $(sum_of "$read_token")" "$c/tokens"
want_rc "a new PR: finish says the review does not pass" "$c" "$rc" 1
check "a new PR: finish posts one thread" test "$(posts "$c" 'POST repos/o/r/pulls/7/comments')" = 1
check "a new PR: the verdict is red, on the check start made" jq -e '.status == "completed" and .conclusion == "failure" and .output.title == "1 Important finding is open"' <(check_json "$c")
check "a new PR: no second check is made" test "$(posts "$c" 'POST repos/o/r/check-runs')" = 1
check "a new PR: the record is on the head" jq -e '.pr == 7 and .head == "abc123" and .cause == "open-findings" and (.findings | map([.id, .state, .comment])) == [["f1", "open", 9001]]' <(record_of "$c")

c=$(fcase); flow "$c"
want_rc "a clean PR: finish passes" "$c" "$rc" 0
check "a clean PR: the verdict is green" jq -e '.conclusion == "success" and .output.title == "The review found nothing that blocks"' <(check_json "$c")
check "a clean PR: the record says clean, and what was reviewed" jq -e '.cause == "clean" and .reviewed.head == "abc123" and (.reviewed.files | length) == 3' <(record_of "$c")

# The gate's rules flag the PR (the needs-review label), so the review runs at the higher level.
c=$(fcase); jq '.labels = [{name: "needs-review"}]' "$c/pr.json" >"$c/pr2.json"; mv "$c/pr2.json" "$c/pr.json"; flow "$c"
check "a flagged PR: start asks for high, and the review step gets it" test "$o_level" = high -a -n "$(grep -x 'arg /code-review high .*' "$c/claude.args")"
c=$(fcase); flow "$c" AGENT_REVIEW_LEVEL=xhigh
check "the repo's level reaches start" test "$o_level" = xhigh

# The plans that need no model never start the reading job.
c=$(fcase); a_run 30 completed success "$bot" 'risk-gate verdict (dev)' "$(gate_state fresh)" | on_commit "$c" abc123; flow "$c"
check "a sign-off: start says signoff" test "$o_plan" = signoff
check "a sign-off: the reading job is skipped, and no model runs" test ! -e "$c/read.ran" -a "$read_result" = skipped -a "$(calls "$c")" = 0
want_rc "a sign-off: finish passes" "$c" "$rc" 0
check "a sign-off: the verdict is green on the owner's word" jq -e '.conclusion == "success"' <(check_json "$c")
check "a sign-off: the record names the cause" jq -e '.cause == "signed-off-no-review"' <(record_of "$c")
# A sign-off the gate kept through a push was not given on this head, so the new code is reviewed.
c=$(fcase); a_run 30 completed success "$bot" 'risk-gate verdict (dev)' "$(gate_state stands)" | on_commit "$c" abc123; flow "$c"
check "a sign-off kept through a push: start asks for a review" test "$o_plan" = review
check "a sign-off kept through a push: the reading job runs the model" test -e "$c/read.ran" -a "$(calls "$c")" -gt 0
want_rc "a sign-off kept through a push: finish passes on a clean review" "$c" "$rc" 0
check "a sign-off kept through a push: the record says a review ran" jq -e '.cause == "clean" and .reviewed.head == "abc123"' <(record_of "$c")

c=$(fcase); echo '[{"number": 7, "head": {"sha": "abc123"}}, {"number": 12, "head": {"sha": "abc123"}}]' >"$c/open-pulls.json"; flow "$c"
check "a shared head: start says shared" test "$o_plan" = shared
check "a shared head: the reading job is skipped, and no model runs" test ! -e "$c/read.ran" -a "$(calls "$c")" = 0
want_rc "a shared head: finish says the review does not pass" "$c" "$rc" 1
check "a shared head: the verdict is red and names the other PR" jq -e '.conclusion == "failure" and .output.title == "No review: PR #12 has the same head commit"' <(check_json "$c")
check "a shared head: nothing is posted" nothing_posted "$c"

c=$(fcase); jq '.draft = true' "$c/pr.json" >"$c/pr2.json"; mv "$c/pr2.json" "$c/pr.json"; flow "$c"
check "a draft: no model runs and the verdict is red" test "$o_plan" = draft -a "$(calls "$c")" = 0 -a "$rc" = 1 -a "$(check_json "$c" | jq -r .conclusion)" = failure

# Nothing changed since the last review: the verdict is carried, with no model.
c=$(fcase); with_record "$c" pass clean '[]'; flow "$c"
check "an unchanged PR: start says carry and no model runs" test "$o_plan" = carry -a "$(calls "$c")" = 0
want_rc "an unchanged PR: finish passes" "$c" "$rc" 0
check "an unchanged PR: the verdict is carried" jq -e '.cause == "carried" and .verdict == "pass"' <(record_of "$c")

# A reply with no new code: the second call alone. The finding it leaves out of its list stays open.
c=$(fcase); with_record "$c" fail open-findings "$open_f1"
jq -n --arg b "${bot}[bot]" '[{id: 4711, user: {login: $b}, body: "The loop skips the last item."},
  {id: 4800, in_reply_to_id: 4711, user: {login: "author"}, author_association: "CONTRIBUTOR", body: "It is intended."}]' >"$c/review-comments.json"
flow "$c"
check "a reply: start says settle" test "$o_plan" = settle
check "a reply: the second call runs alone" test "$(calls "$c")" = 1 -a -n "$(grep -x 'arg --json-schema' "$c/claude.args")" -a "$read_result" = success
want_rc "a reply: finish says the review does not pass" "$c" "$rc" 1
check "a reply: the finding stays open and gets no second thread" test "$(record_of "$c" | jq -r '.findings[0].state')" = open -a "$(posts "$c" 'POST repos/o/r/pulls/7/comments ')" = 0

# start starts a new check, so an old pass on the same commit stops counting while the review runs.
c=$(fcase); with_record "$c" pass clean '[]'; start_job "$c"
check "an old pass: after start the newest check is in progress" jq -e '.status == "in_progress" and .name == "review verdict" and .head_sha == "abc123" and (has("conclusion") | not)' <(check_json "$c")
check "an old pass: the new check is newer than the old one" test "$o_check_id" -gt 20
# The check is started before the gate's state is read. The gate waits for a review whose check is in
# progress, so it never judges a review that read the sign-off too early.
check "start starts the check before it reads the facts, the gate's state among them" \
  test "$(grep -n -m 1 '^POST repos/o/r/check-runs' "$c/log" | cut -d: -f1)" -lt "$(grep -n -m 1 '^GET repos/o/r/pulls/7/files' "$c/log" | cut -d: -f1)"

# The reading job died, or was cancelled: a failed model, whatever lies in the result folder.
ok_result='{"status": "ok", "read_head": "abc123", "report_ok": true, "list": {"findings": [], "not_checked": ""}}'
c=$(fcase); start_job "$c"; read_result=failure; finish_job "$c"
want_rc "a reading job that died: finish says the review does not pass" "$c" "$rc" 1
check "a reading job that died: the cause is a failed model" jq -e '.cause == "model-failed" and .verdict == "fail"' <(record_of "$c")
check "a reading job that died: the verdict is red" jq -e '.conclusion == "failure"' <(check_json "$c")
for how in cancelled skipped ''; do
  c=$(fcase); start_job "$c"; mkdir "$c/review-result"; printf '%s\n' "$ok_result" >"$c/review-result/result.json"; read_result=$how; finish_job "$c"
  want_rc "a reading job that ended '$how' with a result in the folder: finish says the review does not pass" "$c" "$rc" 1
  check "a reading job that ended '$how': no green verdict" no_green "$c"
  check "a reading job that ended '$how': the cause is a failed model" jq -e '.cause == "model-failed"' <(record_of "$c")
done
# A cancel is a failed model even for a PR nothing changed in: the run after it carries the verdict again.
c=$(fcase); with_record "$c" pass clean '[]'; start_job "$c"; read_result=cancelled; finish_job "$c"
check "a cancelled run of an unchanged PR writes no green" test "$rc" = 1 -a "$(record_of "$c" | jq -r .cause)" = model-failed -a "$(no_green "$c" && echo yes)" = yes
c=$(fcase); start_job "$c"; mkdir "$c/review-result"; printf '%s\n' "$ok_result" >"$c/real.json"; ln -s "$c/real.json" "$c/review-result/result.json"; read_result=success; finish_job "$c"
check "a result that is a link is not read" test "$rc" = 1 -a "$(record_of "$c" | jq -r .cause)" = model-failed
c=$(fcase); start_job "$c"; mkdir "$c/review-result"; echo 'not json' >"$c/review-result/result.json"; read_result=success; finish_job "$c"
check "a result that is not one JSON object is a failed model" test "$rc" = 1 -a "$(record_of "$c" | jq -r .cause)" = model-failed
c=$(fcase); flow "$c" STUB_CLAUDE=exit1
check "a model that fails twice: the result says so, and the verdict is red" test "$read_result" = success -a "$rc" = 1 -a "$(record_of "$c" | jq -r .cause)" = model-failed

# A rerun carries the first attempt's event. The scripts take the head from the API, and the workflow
# hands them no head from the event.
check_not "workflow: no head comes from the event" grep -q 'pull_request\.head' "$tmp/wf-text"
c=$(fcase); start_job "$c" PR_HEAD_SHA=01d000 GATE_EVENT_BEFORE=01d000
check "a rerun: start uses the API's head" test "$o_head" = abc123 -a "$(check_json "$c" | jq -r .head_sha)" = abc123
read_job "$c" PR_HEAD_SHA=01d000 GATE_EVENT_BEFORE=01d000; finish_job "$c" PR_HEAD_SHA=01d000 GATE_EVENT_BEFORE=01d000
check "a rerun: finish uses the API's head" test "$rc" = 0 -a "$(record_of "$c" | jq -r .head)" = abc123

# The head moves after start read it: start stops, and finish writes head-moved on the commit start named.
c=$(fcase); jq '.head.sha = "def456"' "$c/pr.json" >"$c/pr.second.json"; start_job "$c"
want_rc "a head that moved: start stops" "$c" "$start_rc" 2
check "a head that moved: start's check is on the first head, completed as a failure" test "$(jq -r .head_sha "$c/body.POST.repos_o_r_check-runs")" = abc123 -a "$(check_json "$c" | jq -r .conclusion)" = failure
read_job "$c"; finish_job "$c"
check "a head that moved: start still hands on the head and the check" test "$o_head" = abc123 -a "$o_check_id" = 41 -a -z "$o_plan"
check "a head that moved: no model runs" test "$(calls "$c")" = 0
want_rc "a head that moved: finish says the review does not pass" "$c" "$rc" 1
check "a head that moved: the verdict is red on the check start made" jq -e '.conclusion == "failure" and .output.title == "A newer push replaced this run"' <(check_json "$c")
check "a head that moved: no other check is made" test "$(posts "$c" 'POST repos/o/r/check-runs')" = 1
check "a head that moved: nothing is posted" nothing_posted "$c"
# The same move, on a runner whose jq can't rewrite the facts for the head start named: finish stops
# with a reason and a red check. It does not go on with the facts of the newer head.
c=$(fcase); jq '.head.sha = "def456"' "$c/pr.json" >"$c/pr.second.json"; start_job "$c"; read_job "$c"
mkdir "$c/jqbin"; real_jq=$(command -v jq)
printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ $a != %s ]] || exit 5; done\nexec %s "$@"\n' "'.head = \$h'" "$real_jq" >"$c/jqbin/jq"; chmod +x "$c/jqbin/jq"
finish_job "$c" PATH="$c/jqbin:$here/review-cases/bin:$PATH"
want_rc "the facts can't be rewritten when the head moved: finish fails" "$c" "$rc" 2
check "the facts can't be rewritten when the head moved: finish says why" grep -q "can't write the facts for the head this run started on" "$c/err"
check "the facts can't be rewritten when the head moved: the check is completed as a failure" jq -e '.status == "completed" and .conclusion == "failure" and .output.title == "The review could not finish"' <(check_json "$c")
check "the facts can't be rewritten when the head moved: nothing is posted" nothing_posted "$c"

# start can't read the PR's facts: it completes its check as failed, and finish does the same.
c=$(fcase); start_job "$c" STUB_FAIL='GET repos/o/r/pulls/7/files'
want_rc "start can't read the facts: it stops" "$c" "$start_rc" 2
check "start can't read the facts: the check is completed as a failure" jq -e '.status == "completed" and .conclusion == "failure" and .output.title == "The review could not finish"' <(check_json "$c")
check "start can't read the facts: it says no plan" test -z "$o_plan" -a "$o_check_id" = 41
cp "$c/check.41.json" "$c/after-start.json"; rm "$c/check.41.json"
read_job "$c"; finish_job "$c" STUB_FAIL='GET repos/o/r/pulls/7/files'
check "start can't read the facts: the reading job is skipped" test "$read_result" = skipped -a ! -e "$c/read.ran"
want_rc "finish can't read the facts either: it stops" "$c" "$rc" 2
check "finish can't read the facts either: the check is completed as a failure" jq -e '.status == "completed" and .conclusion == "failure" and .output.title == "The review could not finish"' <(check_json "$c")
check "finish can't read the facts either: nothing is posted and nothing is green" test "$(nothing_posted "$c" && no_green "$c" && echo yes)" = yes
# The second read works: the PR needed a review and got none.
c=$(fcase); start_job "$c" STUB_FAIL='GET repos/o/r/pulls/7/files'; read_job "$c"; finish_job "$c"
check "start failed and finish can read: a review that did not run" test "$rc" = 1 -a "$(record_of "$c" | jq -r .cause)" = model-failed -a "$(check_json "$c" | jq -r .conclusion)" = failure

# A start job that handed nothing on: finish takes over the check it left in progress.
c=$(fcase); a_run 41 in_progress '' "$bot" 'review verdict' '' | on_commit "$c" abc123
o_plan='' o_level='' o_head='' o_check_id='' o_slug='' read_result=skipped; finish_job "$c"
check "no outputs from start: finish completes the check that was left in progress" test "$(posts "$c" 'PATCH repos/o/r/check-runs/41')" -ge 1 -a "$(posts "$c" 'POST repos/o/r/check-runs')" = 0 -a "$rc" = 1
check "no outputs from start: the verdict is red" jq -e '.conclusion == "failure"' <(check_json "$c")
c=$(fcase); o_plan='' o_level='' o_head='' o_check_id='' o_slug='' read_result=skipped; finish_job "$c"
check "no outputs from start and no check: finish makes one, red" test "$(posts "$c" 'POST repos/o/r/check-runs')" = 1 -a "$rc" = 1 -a "$(check_json "$c" | jq -r .conclusion)" = failure

# "Re-run failed jobs" on a red review reruns the last job alone. start's outputs and the reading job's
# result are an earlier attempt's, so the attempt judges nothing and says how to rerun.
c=$(fcase); printf '%s\n' "$one_finding" >"$c/list.json"; flow "$c"
threads=$(posts "$c" 'POST repos/o/r/pulls/7/comments')
a_run 41 completed failure "$bot" 'review verdict' "$(record_of "$c")" | on_commit "$c" abc123   # the head now holds the first attempt's record
rm -rf "$c/review-result"; read_result=success; finish_job "$c" GITHUB_RUN_ATTEMPT=2
want_rc "the last job rerun alone: finish says the review does not pass" "$c" "$rc" 1
check "the last job rerun alone: the verdict says so" jq -e '.conclusion == "failure" and .output.title == "No review: only the last job was rerun"' <(check_json "$c")
check "the last job rerun alone: the summary says to rerun every job" jq -e '.output.summary | test("Rerun the review with all its jobs")' <(check_json "$c")
check "the last job rerun alone: the record keeps the finding" jq -e '.cause == "partial-rerun" and (.findings | map([.id, .state])) == [["f1", "open"]]' <(record_of "$c")
check "the last job rerun alone: no finding is posted again" test "$(posts "$c" 'POST repos/o/r/pulls/7/comments')" = "$threads"
check "the last job rerun alone: the log says what happened" grep -q 'only the last job was rerun' "$c/err"
# A result that lies in the folder is an earlier attempt's too, and is not used.
c=$(fcase); printf '%s\n' "$one_finding" >"$c/list.json"; flow "$c"
a_run 41 completed failure "$bot" 'review verdict' "$(record_of "$c")" | on_commit "$c" abc123
printf '%s\n' "$ok_result" >"$c/review-result/result.json"; read_result=success; finish_job "$c" GITHUB_RUN_ATTEMPT=2
check "the last job rerun alone: an earlier attempt's result is not used" test "$rc" = 1 -a "$(record_of "$c" | jq -r '.cause + " " + .findings[0].state')" = 'partial-rerun open'
# A rerun of every job is a run like any other.
c=$(fcase); start_job "$c"; mkdir "$c/review-result"; printf '%s\n' "$ok_result" >"$c/review-result/result.json"; read_result=success
finish_job "$c" REVIEW_START_ATTEMPT=3 GITHUB_RUN_ATTEMPT=3
check "a rerun of every job: the result counts" test "$rc" = 0 -a "$(record_of "$c" | jq -r .cause)" = clean

# The model token in the list: the reading job keeps the list out of the artifact, and the verdict says so.
c=$(fcase); jq -c --arg t "$model_token" '.findings[0].text += " " + $t' <<<"$one_finding" >"$c/list.json"; flow "$c"
want_rc "the model token in the list: finish says the review does not pass" "$c" "$rc" 1
check "the model token in the list: the artifact holds no list" jq -e '.status == "refused" and .list == null' "$c/review-result/result.json"
check_not "the model token in the list: the artifact does not hold the token" grep -qF "$model_token" "$c/review-result/result.json"
check "the model token in the list: the verdict is red and says why" jq -e '.conclusion == "failure" and .output.title == "No review: a finding held what looks like a credential"' <(check_json "$c")
check "the model token in the list: the summary is a whole sentence" jq -e '.output.summary | test("The reading job found the model token in the list") and (test(", in \\.") | not)' <(check_json "$c")
check "the model token in the list: nothing is posted" nothing_posted "$c"

# perl checks the model's text. Without it finish ends the check itself, so none is left in progress.
c=$(fcase); start_job "$c"; read_result=skipped; mkdir "$c/noperl"
IFS=: read -ra path_dirs <<<"$PATH"
for d in "${path_dirs[@]}"; do [[ ! -d $d ]] || ln -s "$d"/* "$c/noperl/" 2>/dev/null || true; done
rm -f "$c/noperl"/perl*
finish_job "$c" PATH="$here/review-cases/bin:$c/noperl"
want_rc "no perl on the runner: finish stops" "$c" "$rc" 2
check "no perl on the runner: finish says so" grep -q 'perl is not installed' "$c/err"
check "no perl on the runner: the check is completed as a failure" jq -e '.status == "completed" and .conclusion == "failure" and .output.title == "The review could not finish"' <(check_json "$c")
check "no perl on the runner: nothing is posted" nothing_posted "$c"

# A closed PR gets no check and no verdict.
c=$(fcase); jq '.state = "closed"' "$c/pr.json" >"$c/pr2.json"; mv "$c/pr2.json" "$c/pr.json"; start_job "$c"
want_rc "a closed PR: start stops" "$c" "$start_rc" 1
check "a closed PR: no check is started and nothing is handed on" test "$(posts "$c" 'POST repos/o/r/check-runs')" = 0 -a ! -s "$c/start.out"
check "a closed PR: start says why" grep -q 'PR #7 is closed' "$c/start.err"
# A PR answer with no state is not a closed PR: start says it can't read the state.
for st in 'del(.state)' '.state = 5' '.state = ""'; do
  c=$(fcase); jq "$st" "$c/pr.json" >"$c/pr2.json"; mv "$c/pr2.json" "$c/pr.json"; start_job "$c"
  want_rc "a PR answer with no state ($st): start fails" "$c" "$start_rc" 2
  check "a PR answer with no state ($st): start says what it can't read" grep -q "can't read the state of PR #7" "$c/start.err"
  check "a PR answer with no state ($st): no check is started" test "$(posts "$c" 'POST repos/o/r/check-runs')" = 0
done

# What start and finish refuse.
c=$(fcase); start_job "$c" GITHUB_OUTPUT=
want_rc "start with nowhere to write its outputs stops" "$c" "$start_rc" 2
check "start with nowhere to write its outputs starts no check" test "$(posts "$c" 'POST repos/o/r/check-runs')" = 0
c=$(fcase); start_job "$c" GATE_APP_SLUG='bad slug'
want_rc "start with an unusable slug stops" "$c" "$start_rc" 2
# --- the gate asks the owner for a sign-off once the review is over, so the last job calls apply --ask
# after the verdict is written. The stub doesn't list the check a run writes, so review.json says what
# GitHub lists by then.
waiting='{"v": 2, "pr": 7, "base": "dev", "head": "abc123", "tier": "owner", "signoff": "none", "reasons": [{"code": "path", "detail": "touches src/app.ts"}], "record": null, "needs_review": false}'
ends_as() { # ends_as <case> <conclusion> <the record's cause> [VAR=value ...]: the last job, with that verdict listed when it ends
  local c=$1 co=$2 cause=$3; shift 3
  a_run 30 completed failure "$bot" 'risk-gate verdict (dev)' "$waiting" | on_commit "$c" abc123
  start_job "$c"; read_job "$c"
  a_run 41 completed "$co" "$bot" 'review verdict' "{\"pr\": 7, \"cause\": \"$cause\", \"findings\": [{\"state\": \"open\", \"held\": false}]}" |
    jq -s '{total_count: length, check_runs: .}' >"$c/review.json"
  finish_job "$c" "$@"
}
gate_comment() { jq -r .body "$1/body.POST.repos_o_r_issues_7_comments"; }   # the last comment written, which is the gate's
c=$(fcase); ends_as "$c" success clean
want_rc "the review passes a PR the gate holds" "$c" "$rc" 0
check "the review passes a PR the gate holds: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
check "the review passes a PR the gate holds: the gate's comment asks for the sign-off" grep -q '^This PR waits for your sign-off\.' <(gate_comment "$c")
check "the review passes a PR the gate holds: it asks after the review's verdict" \
  awk '/^PATCH repos.o.r.check-runs.41$/ { verdict = NR } /^POST repos.o.r.issues.7.labels$/ { label = NR } END { exit !(verdict && label > verdict) }' "$c/log"
check "the review passes a PR the gate holds: the label goes out with the workflow's own token" \
  grep -qx "POST repos/o/r/issues/7/labels $(sum_of "$thread_token")" "$c/tokens"
c=$(fcase); ends_as "$c" failure open-findings
check_not "the review ends red with a finding open: awaiting-owner is not added" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"
check "the review ends red with a finding open: the comment says nothing is asked yet" grep -q "^Your sign-off isn't needed yet\." <(gate_comment "$c")
c=$(fcase); ends_as "$c" success clean STUB_FAIL='POST repos/o/r/issues/7/labels'
want_rc "the gate can't ask" "$c" "$rc" 0
check "the gate can't ask: the review's verdict stands" jq -e '.conclusion == "success"' "$c/check.41.json"
check "the gate can't ask: the log says what to do" grep -q '^review-run: the gate could not be told that the review is over\. Rerun the risk gate\.$' "$c/err"
# A review that can't finish is over too, and the owner decides a PR labelled needs-review.
for stop in 'GET repos/o/r/pulls/7/files' 'GET repos/o/r/git/ref/heads/main'; do
  c=$(fcase); a_run 30 completed failure "$bot" 'risk-gate verdict (dev)' "${waiting/\"needs_review\": false/\"needs_review\": true}" | on_commit "$c" abc123
  start_job "$c"; read_job "$c"
  a_run 41 completed failure "$bot" 'review verdict' '' | jq -s '{total_count: length, check_runs: .}' >"$c/review.json"
  finish_job "$c" STUB_FAIL="$stop"
  want_rc "the last job stops early ($stop)" "$c" "$rc" 2
  check "the last job stops early ($stop): the gate asks about a PR labelled needs-review" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
done
# A draft is not the owner's to decide yet. Once it is marked ready, it is reviewed, and the end of that review asks.
c=$(fcase); jq '.draft = true' "$c/pr.json" >"$c/pr2.json"; mv "$c/pr2.json" "$c/pr.json"
a_run 30 completed failure "$bot" 'risk-gate verdict (dev)' "${waiting/\"needs_review\": false/\"needs_review\": true}" | on_commit "$c" abc123
start_job "$c"; read_job "$c"
a_run 41 completed failure "$bot" 'review verdict' '' | jq -s '{total_count: length, check_runs: .}' >"$c/review.json"
finish_job "$c" STUB_FAIL='GET repos/o/r/pulls/7/files'
want_rc "the last job stops early on a draft" "$c" "$rc" 2
check_not "the last job stops early on a draft: awaiting-owner is not added" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"
jq '.draft = false' "$c/pr.json" >"$c/pr2.json"; mv "$c/pr2.json" "$c/pr.json"; ends_as "$c" success clean
check "a draft that was marked ready: the review asks when it passes" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
# The first job takes an earlier question back, because the review of this head runs again.
c=$(fcase); echo '[{"name": "awaiting-owner"}]' >"$c/labels.json"
a_run 30 completed failure "$bot" 'risk-gate verdict (dev)' "$waiting" | on_commit "$c" abc123
echo '{"total_count": 0, "check_runs": []}' >"$c/review.json"   # start finds no check to take over, then the gate sees the new one
a_run 41 in_progress null "$bot" 'review verdict' '' | jq -s '{total_count: length, check_runs: .}' >"$c/review.second.json"
start_job "$c"
want_rc "a new review of a PR the gate asked about" "$c" "$start_rc" 0
check "a new review of a PR the gate asked about: awaiting-owner comes off" grep -qx "DELETE repos/o/r/issues/7/labels/awaiting-owner $(sum_of "$thread_token")" "$c/tokens"
check "a new review of a PR the gate asked about: the comment says nothing is asked yet" grep -q "^Your sign-off isn't needed yet\." <(gate_comment "$c")
check "a new review of a PR the gate asked about: the review's check comes first" \
  awk '/^POST repos.o.r.check-runs$/ { started = NR } /^DELETE .*awaiting-owner$/ { label = NR } END { exit !(started && label > started) }' "$c/log"
c=$(fcase); echo '[{"name": "awaiting-owner"}]' >"$c/labels.json"
a_run 30 completed failure "$bot" 'risk-gate verdict (dev)' "$waiting" | on_commit "$c" abc123
a_run 41 in_progress null "$bot" 'review verdict' '' | jq -s '{total_count: length, check_runs: .}' >"$c/review.json"
start_job "$c" STUB_FAIL='DELETE repos/o/r/issues/7/labels/awaiting-owner'
want_rc "the first job can't take the question back" "$c" "$start_rc" 0
check "the first job can't take the question back: the plan is still handed on" test "$o_plan" = review
check "the first job can't take the question back: the log says so" grep -q '^review-run: the gate could not be told that a review has started\.' "$c/start.err"

c=$(fcase); start_job "$c"; read_job "$c"; finish_job "$c"
want_rc "the gate has no verdict yet" "$c" "$rc" 0
check_not "the gate has no verdict yet: the review writes no label" grep -qE '^(POST|DELETE) .*/labels' "$c/log"

# Each of these stops finish before it reads anything: the log is as long as start left it.
lines() { wc -l <"$1/log" | tr -d ' '; }
c=$(fcase); start_job "$c"; read_result=skipped; before=$(lines "$c"); finish_job "$c" REVIEW_CHECK_ID='41; rm -rf x'
want_rc "finish with a check id that is no number stops" "$c" "$rc" 2
check "finish with a check id that is no number reads nothing" test "$(lines "$c")" = "$before"
c=$(fcase); start_job "$c"; read_result=skipped; before=$(lines "$c"); finish_job "$c" REVIEW_START_ATTEMPT='1; rm -rf x'
want_rc "finish with an attempt that is no number stops" "$c" "$rc" 2
check "finish with an attempt that is no number reads nothing" test "$(lines "$c")" = "$before"
c=$(fcase); start_job "$c"; read_result=skipped; before=$(lines "$c"); finish_job "$c" REVIEW_START_HEAD=
want_rc "finish with a check id and no head stops" "$c" "$rc" 2
check "finish with a check id and no head reads nothing" test "$(lines "$c")" = "$before"
c=$(fcase); start_job "$c"; read_result=skipped; before=$(lines "$c"); rc=0
env PATH="$here/review-cases/bin:$PATH" STUB_DIR="$c" GH_TOKEN=$app_token REVIEW_THREAD_TOKEN=$thread_token GATE_APP_SLUG=$bot \
  REVIEW_START_HEAD="$o_head" REVIEW_CHECK_ID="$o_check_id" REVIEW_READ_RESULT=skipped "$run" finish o/r 7 extra >"$c/out" 2>"$c/err" || rc=$?
want_rc "finish with a word too many stops" "$c" "$rc" 2
check "finish with a word too many reads nothing" test "$(lines "$c")" = "$before"
rc=0; "$run" >/dev/null 2>&1 || rc=$?
n=$((n + 1)); (( rc == 2 )) || bad "no half named: exit $rc, want 2"
rc=0; "$run" start o/r >/dev/null 2>&1 || rc=$?
n=$((n + 1)); (( rc == 2 )) || bad "start with no PR: exit $rc, want 2"

# No half prints a token.
c=$(fcase); printf '%s\n' "$one_finding" >"$c/list.json"; flow "$c" STUB_FAIL='POST repos/o/r/issues/7/comments'
want_rc "a failed post: finish stops" "$c" "$rc" 2
check "a failed post: the check is completed as a failure" jq -e '.conclusion == "failure" and .output.title == "The review could not finish"' <(check_json "$c")
check_not "no token is in anything a half printed" grep -rqF -e "$app_token" -e "$thread_token" -e "$model_token" -e "$read_token" "$c/start.stdout" "$c/start.err" "$c/start.out" "$c/out" "$c/err"

echo "$((n - fail)) of $n review flow checks pass"
finished=1
(( fail == 0 ))

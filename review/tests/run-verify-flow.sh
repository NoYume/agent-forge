#!/usr/bin/env bash
# Tests for .github/workflows/verify.yml: which job holds which key and which right, what the jobs hand
# each other, and the shell text in the steps that do more than call one script.
# Nothing here starts the workflow: only GitHub can, once the file is on the default branch. The scripts that
# the jobs call have their own runners. Ruby reads the YAML.
# VERIFY_WORKFLOW picks the file under test.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
workflows=$here/../../.github/workflows
wf=${VERIFY_WORKFLOW:-$workflows/verify.yml}
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
# same <name> <file with the wanted lines> <file>: shows the lines that differ.
same() { n=$((n + 1)); diff "$2" "$3" >"$tmp/diff" 2>&1 || { bad "$1"; sed -n '1,12s/^/      /p' "$tmp/diff"; }; }
# is <name> <want> <got>: two whole strings.
is() { n=$((n + 1)); [[ $3 == "$2" ]] || bad "$1: want $2, got ${3:0:400}"; }

[[ -f $wf ]] || { echo "FAIL  there is no $wf"; finished=1; exit 1; }
# json <file.yml>: the file as JSON. YAML 1.1 takes the key on for true, so it is "true" there.
json() { ruby -ryaml -rjson -e 'puts JSON.generate(YAML.safe_load(File.read(ARGV[0], encoding: "utf-8")))' "$1"; }
json "$wf" >"$tmp/wf.json"
json "$workflows/review.yml" >"$tmp/review.json"
json "$workflows/risk-gate.yml" >"$tmp/gate.json"

# --- The whole text is pinned, so a line that is added, removed, changed or moved fails: another job, step,
# action, permission or variable. The rules after it say why a line matters. A fault that a rule names still
# fails when somebody changes this text along with the workflow. Anything else only the pin holds, such as a
# step's own time limit. An action's commit may change here: a rule below compares it with review.yml.
cat >"$tmp/pin" <<'PIN'
name: Verify
on:
  workflow_run:
    workflows: [Review, Risk gate]
    types: [completed]
  workflow_dispatch:
    inputs:
      pr:
        description: The number of the PR to verify, open or merged
        type: string
        required: true
permissions: {}
defaults:
  run:
    shell: bash
concurrency:
  group: verify-${{ inputs.pr || github.event.workflow_run.head_sha }}
  cancel-in-progress: false
jobs:
  pick:
    runs-on: ubuntu-latest
    timeout-minutes: 2
    permissions:
      checks: read
      contents: read
      pull-requests: read
    outputs:
      go: ${{ steps.pick.outputs.go }}
      pr: ${{ steps.pick.outputs.pr }}
      head: ${{ steps.pick.outputs.head }}
    steps:
      - uses: actions/checkout@COMMIT
        with:
          sparse-checkout: |
            .github/verifier
            .github/agent-gate
          persist-credentials: false
      - name: Pick the PR
        id: pick
        env:
          GH_TOKEN: ${{ github.token }}
          REPO: ${{ github.repository }}
          HOW: ${{ inputs.pr && '--pr' || '--sha' }}
          WHAT: ${{ inputs.pr || github.event.workflow_run.head_sha }}
        run: .github/verifier/verify-pick "$REPO" "$HOW" "$WHAT"
  plan:
    needs: pick
    if: needs.pick.outputs.go == 'true'
    runs-on: ubuntu-latest
    timeout-minutes: 11
    environment: agent-model
    permissions:
      contents: read
      pull-requests: read
    outputs:
      status: ${{ steps.facts.outputs.status }}
      sha: ${{ steps.facts.outputs.sha }}
      code_id: ${{ steps.code.outputs.artifact-id }}
      plan_id: ${{ steps.keep.outputs.artifact-id }}
    steps:
      - uses: actions/checkout@COMMIT
        with:
          sparse-checkout: |
            .github/verifier
            .github/agent-gate
          persist-credentials: false
      - name: Read the PR
        env:
          GH_TOKEN: ${{ github.token }}
          VERIFY_DIR: ${{ runner.temp }}/verify
          REPO: ${{ github.repository }}
          PR: ${{ needs.pick.outputs.pr }}
          HEAD: ${{ needs.pick.outputs.head }}
        run: .github/verifier/verify-read prepare "$REPO" "$PR" "$HEAD"
      - name: Write the claims
        id: claims
        continue-on-error: true
        timeout-minutes: 3
        env:
          CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          VERIFY_DIR: ${{ runner.temp }}/verify
        run: .github/verifier/verify-read claims
      - name: Write the probes
        id: probes
        if: steps.claims.outcome == 'success'
        continue-on-error: true
        timeout-minutes: 8
        env:
          CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          VERIFY_DIR: ${{ runner.temp }}/verify
        run: .github/verifier/verify-read probes
      - name: Write the plan
        env:
          VERIFY_TOKEN_CHECK: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          VERIFY_DIR: ${{ runner.temp }}/verify
          CLAIMS: ${{ steps.claims.outcome }}
          PROBES: ${{ steps.probes.outcome }}
        run: .github/verifier/verify-read plan "${CLAIMS:-skipped}" "${PROBES:-skipped}"
      - name: Hand on the plan's status and sha256
        id: facts
        env:
          PLAN: ${{ runner.temp }}/verify/out/plan.json
        run: |
          status=$(jq -r .status "$PLAN")
          sha=$(sha256sum <"$PLAN" | cut -d' ' -f1)
          printf 'status=%s\nsha=%s\n' "$status" "$sha" >>"$GITHUB_OUTPUT"
      - name: Keep the plan and the code for the run job
        id: code
        uses: actions/upload-artifact@COMMIT
        with:
          name: verify-code-${{ github.run_attempt }}
          path: ${{ runner.temp }}/verify/out
          if-no-files-found: error
          retention-days: 1
      - name: Keep the plan
        id: keep
        uses: actions/upload-artifact@COMMIT
        with:
          name: verify-plan-${{ github.run_attempt }}
          path: ${{ runner.temp }}/verify/out/plan.json
          if-no-files-found: error
          retention-days: 90
  run:
    needs: plan
    if: needs.plan.outputs.status == 'ok'
    runs-on: ubuntu-latest
    timeout-minutes: 10
    permissions: {}
    cache-mode: none
    outputs:
      record_id: ${{ steps.keep.outputs.artifact-id }}
    steps:
      - uses: actions/checkout@COMMIT
        with:
          sparse-checkout: |
            .github/verifier
            .github/agent-gate
          persist-credentials: false
      - name: Build the image
        id: image
        run: |
          id=$(.github/verifier/verify-run image)
          echo "id=$id" >>"$GITHUB_OUTPUT"
      - name: Fetch the plan and the code
        if: needs.plan.outputs.code_id != ''
        uses: actions/download-artifact@COMMIT
        with:
          artifact-ids: ${{ needs.plan.outputs.code_id }}
          path: ${{ runner.temp }}/in
          merge-multiple: true
      - name: Compare the plan
        env:
          PLAN: ${{ runner.temp }}/in/plan.json
          PLAN_SHA: ${{ needs.plan.outputs.sha }}
        run: |
          sha=$(sha256sum <"$PLAN" | cut -d' ' -f1)
          if [[ -L $PLAN || $sha != "$PLAN_SHA" ]]; then
            echo "::error::This plan is not the one that the plan job wrote."
            exit 1
          fi
      - name: Run the probes
        env:
          IN: ${{ runner.temp }}/in
          OUT: ${{ runner.temp }}/out
          IMAGE: ${{ steps.image.outputs.id }}
        run: .github/verifier/verify-run probes "$IN" "$OUT" "$IMAGE"
      - name: Keep the record
        id: keep
        uses: actions/upload-artifact@COMMIT
        with:
          name: verify-record-${{ github.run_attempt }}
          path: ${{ runner.temp }}/out/record.json
          if-no-files-found: error
          retention-days: 90
  judge:
    needs: [plan, run]
    runs-on: ubuntu-latest
    timeout-minutes: 4
    environment: agent-model
    permissions: {}
    outputs:
      shas: ${{ steps.facts.outputs.shas }}
      answers_id: ${{ steps.keep.outputs.artifact-id }}
    steps:
      - uses: actions/checkout@COMMIT
        with:
          sparse-checkout: |
            .github/verifier
            .github/agent-gate
          persist-credentials: false
      - name: Fetch the plan
        if: needs.plan.outputs.plan_id != ''
        uses: actions/download-artifact@COMMIT
        with:
          artifact-ids: ${{ needs.plan.outputs.plan_id }}
          path: ${{ runner.temp }}/plan
          merge-multiple: true
      - name: Fetch the record
        if: needs.run.outputs.record_id > 0
        uses: actions/download-artifact@COMMIT
        with:
          artifact-ids: ${{ needs.run.outputs.record_id }}
          path: ${{ runner.temp }}/record
          merge-multiple: true
      - name: Compare the plan
        env:
          PLAN: ${{ runner.temp }}/plan/plan.json
          PLAN_SHA: ${{ needs.plan.outputs.sha }}
        run: |
          sha=$(sha256sum <"$PLAN" | cut -d' ' -f1)
          if [[ -L $PLAN || $sha != "$PLAN_SHA" ]]; then
            echo "::error::This plan is not the one that the plan job wrote."
            exit 1
          fi
      - name: Judge the probes
        env:
          CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          VERIFY_TOKEN_CHECK: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          PLAN: ${{ runner.temp }}/plan/plan.json
          RECORD: ${{ runner.temp }}/record/record.json
          OUT: ${{ runner.temp }}/judge
        run: .github/verifier/verify-judge "$PLAN" "$RECORD" "$OUT"
      - name: Hand on the sha256 of the record and of the answers
        id: facts
        env:
          RECORD: ${{ runner.temp }}/record/record.json
          ANSWERS: ${{ runner.temp }}/judge/judge.json
        run: |
          record=$(sha256sum <"$RECORD" | cut -d' ' -f1)
          answers=$(sha256sum <"$ANSWERS" | cut -d' ' -f1)
          echo "shas=$record:$answers" >>"$GITHUB_OUTPUT"
      - name: Keep the answers
        id: keep
        uses: actions/upload-artifact@COMMIT
        with:
          name: verify-answers-${{ github.run_attempt }}
          path: ${{ runner.temp }}/judge/judge.json
          if-no-files-found: error
          retention-days: 90
  report:
    needs: [pick, plan, run, judge]
    if: ${{ always() && needs.pick.outputs.go == 'true' }}
    runs-on: ubuntu-latest
    timeout-minutes: 3
    environment: agent-verdict
    permissions:
      contents: read
    concurrency:
      group: verifier-report-${{ needs.pick.outputs.pr }}
      cancel-in-progress: false
      queue: max
    steps:
      - uses: actions/checkout@COMMIT
        with:
          sparse-checkout: |
            .github/verifier
            .github/agent-gate
          persist-credentials: false
      - id: app
        uses: actions/create-github-app-token@COMMIT
        with:
          client-id: ${{ vars.AGENT_APP_CLIENT_ID }}
          private-key: ${{ secrets.AGENT_APP_KEY }}
          permission-checks: write
          permission-issues: write
          permission-pull-requests: write
          permission-contents: read
      - name: Fetch the plan
        if: needs.plan.outputs.plan_id != ''
        continue-on-error: true
        timeout-minutes: 1
        uses: actions/download-artifact@COMMIT
        with:
          artifact-ids: ${{ needs.plan.outputs.plan_id }}
          path: ${{ runner.temp }}/plan
          merge-multiple: true
      - name: Fetch the record
        if: needs.run.outputs.record_id > 0
        continue-on-error: true
        timeout-minutes: 1
        uses: actions/download-artifact@COMMIT
        with:
          artifact-ids: ${{ needs.run.outputs.record_id }}
          path: ${{ runner.temp }}/record
          merge-multiple: true
      - name: Fetch the answers
        if: needs.judge.outputs.answers_id != ''
        continue-on-error: true
        timeout-minutes: 1
        uses: actions/download-artifact@COMMIT
        with:
          artifact-ids: ${{ needs.judge.outputs.answers_id }}
          path: ${{ runner.temp }}/judge
          merge-multiple: true
      - name: Put the three files into one folder
        env:
          FROM: ${{ runner.temp }}
          FILES: ${{ runner.temp }}/files
        run: |
          mkdir "$FILES"
          for name in plan record judge; do
            if [[ -e $FROM/$name/$name.json ]]; then mv "$FROM/$name/$name.json" "$FILES/$name.json"; fi
          done
      - name: Post the report
        env:
          GH_TOKEN: ${{ steps.app.outputs.token }}
          REVIEW_TOKEN_CHECK: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          REPO: ${{ github.repository }}
          PR: ${{ needs.pick.outputs.pr }}
          HEAD: ${{ needs.pick.outputs.head }}
          FILES: ${{ runner.temp }}/files
          PLAN_SHA: ${{ needs.plan.outputs.sha }}
          JUDGE_SHAS: ${{ needs.judge.outputs.shas }}
          PLAN_RESULT: ${{ needs.plan.result }}
          RUN_RESULT: ${{ needs.run.result }}
          JUDGE_RESULT: ${{ needs.judge.result }}
        run: .github/verifier/verify-post "$REPO" "$PR" "$HEAD" "$FILES" "$PLAN_SHA" "$JUDGE_SHAS" "$PLAN_RESULT" "$RUN_RESULT" "$JUDGE_RESULT"
PIN
grep -vE '^[[:space:]]*(#|$)' "$wf" | sed -E 's/@[0-9a-f]{40} # v[0-9]+\.[0-9]+\.[0-9]+$/@COMMIT/' >"$tmp/text"
same "the file is the text pinned in this test. A change to one goes into the other" "$tmp/pin" "$tmp/text"

# --- The rules.
# rule <name> <jq filter>: true for the workflow. $review and $gate are the two other workflows. In a filter,
# \u0027 is a single quote.
rule() {
  n=$((n + 1))
  jq -e --slurpfile review "$tmp/review.json" --slurpfile gate "$tmp/gate.json" "
    def uses(\$action): select(.uses // \"\" | startswith(\"actions/\" + \$action + \"@\"));
    $2" "$tmp/wf.json" >/dev/null 2>&1 || bad "$1"
}
# only <name> <regular expression>: the lines on stdin are all the places whose value fits it, in the file's
# order: the job, the step, the key and the value.
only() {
  cat >"$tmp/want"
  jq -r --arg re "$2" '. as $wf | paths(strings) as $p | getpath($p) as $value | select($value | test($re; "i"))
    | (if $p[0] == "jobs" and $p[2] == "steps" then [$p[1], ($wf.jobs[$p[1]].steps[$p[3]] | .name // .id // .uses)] + $p[4:] else $p end)
    | "\(map(tostring) | join(", ")): \($value)"' "$tmp/wf.json" >"$tmp/got"
  same "$1" "$tmp/want" "$tmp/got"
}

rule "it starts after the review and the gate, by the names those two have" '
  .["true"] | keys == ["workflow_dispatch", "workflow_run"]
    and .workflow_run == {workflows: [$review[0].name, $gate[0].name], types: ["completed"]}
    and (.workflow_dispatch.inputs | keys) == ["pr"]'
rule "there are five jobs" '.jobs | keys_unsorted == ["pick", "plan", "run", "judge", "report"]'
rule "the model token's environment is for plan and judge, and the app key's for report alone" '
  .jobs | map_values(.environment) == {pick: null, plan: "agent-model", run: null, judge: "agent-model", report: "agent-verdict"}'
rule "a job's own token can read what the job needs and write nothing" '
  .permissions == {} and (.jobs | map_values(.permissions)) == {
    pick: {checks: "read", contents: "read", "pull-requests": "read"}, plan: {contents: "read", "pull-requests": "read"},
    run: {}, judge: {}, report: {contents: "read"}}'
rule "the jobs' limits are 2, 11, 10, 4 and 3 minutes, 30 in all" '
  [.jobs[]["timeout-minutes"]] | . == [2, 11, 10, 4, 3] and add == 30'
rule "every job after pick waits for its go, and run for a plan with probes" '
  .jobs | (.pick | has("if") or has("needs") | not)
    and .plan.needs == "pick" and .plan.if == "needs.pick.outputs.go == \u0027true\u0027"
    and .run.needs == "plan" and .run.if == "needs.plan.outputs.status == \u0027ok\u0027"
    and .judge.needs == ["plan", "run"] and (.judge | has("if") | not)'
rule "report runs whatever happened to the jobs after pick" '
  .jobs.report | .needs == ["pick", "plan", "run", "judge"] and .if == "${{ always() && needs.pick.outputs.go == \u0027true\u0027 }}"'
# Two reports for one PR must never run at once, and none may be dropped. Were the two groups one, the run
# would wait for itself.
rule "no run is cancelled by a newer one, and no report is dropped" '
  .concurrency == {group: "verify-${{ inputs.pr || github.event.workflow_run.head_sha }}", "cancel-in-progress": false}
    and .jobs.report.concurrency == {group: "verifier-report-${{ needs.pick.outputs.pr }}", "cancel-in-progress": false, queue: "max"}
    and ([.jobs[] | select(has("concurrency"))] | length) == 1'
rule "each job runs on a new machine of GitHub's, with no container around it or beside it" '
  all(.jobs[]; .["runs-on"] == "ubuntu-latest" and (has("container") or has("services") | not))'

# If the PR's code broke out of its container, it could read whatever its job holds.
rule "run names no secret, no token and no variable of the repo" '.jobs.run | tojson | test("secret|token|vars\\."; "i") | not'
rule "run reads and writes no cache" '.jobs.run["cache-mode"] == "none"'
only "each key is in the steps that need it" 'secrets' <<'WANT'
plan, Write the claims, env, CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
plan, Write the probes, env, CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
plan, Write the plan, env, VERIFY_TOKEN_CHECK: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
judge, Judge the probes, env, CLAUDE_CODE_OAUTH_TOKEN: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
judge, Judge the probes, env, VERIFY_TOKEN_CHECK: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
report, app, with, private-key: ${{ secrets.AGENT_APP_KEY }}
report, Post the report, env, REVIEW_TOKEN_CHECK: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
WANT
only "a GitHub token is in the steps that call GitHub, and never beside a model" 'github\.token|GITHUB_TOKEN|outputs\.token|toJSON|github\[' <<'WANT'
pick, Pick the PR, env, GH_TOKEN: ${{ github.token }}
plan, Read the PR, env, GH_TOKEN: ${{ github.token }}
report, Post the report, env, GH_TOKEN: ${{ steps.app.outputs.token }}
WANT
rule "the app's token can write checks, issues and pull requests, read the code, and has no other right" '
  .jobs.report.steps | map(uses("create-github-app-token")) | length == 1
    and (.[0].with | with_entries(select(.key | startswith("permission-")))) == {"permission-checks": "write", "permission-issues": "write", "permission-pull-requests": "write", "permission-contents": "read"}
    and (.[0].with | keys | length) == 6'

# Nothing that a PR's author wrote reaches a step: of the event, only the commit and the number given by hand.
only "of the event, the file reads the commit and the number given by hand" 'github\.(event|head_ref|ref|actor|triggering)|inputs' <<'WANT'
concurrency, group: verify-${{ inputs.pr || github.event.workflow_run.head_sha }}
pick, Pick the PR, env, HOW: ${{ inputs.pr && '--pr' || '--sha' }}
pick, Pick the PR, env, WHAT: ${{ inputs.pr || github.event.workflow_run.head_sha }}
WANT
rule "no shell text holds an expression" '[.jobs[].steps[].run // empty] | length > 0 and all(contains("${{") | not)'
rule "each variable of a shell text is in the step's env, and each of the env is used" '
  ["GH_TOKEN", "CLAUDE_CODE_OAUTH_TOKEN", "VERIFY_TOKEN_CHECK", "REVIEW_TOKEN_CHECK", "VERIFY_DIR"] as $for_the_script
  | all(.jobs[].steps[] | select(has("run"));
      ([.run | match("\\$\\{?([A-Z_]+)"; "g").captures[0].string] - ["GITHUB_OUTPUT"] | unique) == ((.env // {} | keys) - $for_the_script))'
# Without the name, GitHub starts a step's bash without pipefail.
rule "every shell text runs in a bash with pipefail" '
  .defaults == {run: {shell: "bash"}} and all(.jobs[], .jobs[].steps[]; has("shell") or has("defaults") or has("working-directory") | not)'

# --- What a job or a step hands on, and where it is used. GitHub takes a name that doesn't exist for an empty
# text and says nothing. A step with continue-on-error has the conclusion success also when it failed, so its
# outcome is what counts.
rule "each id is on the step that these lists mean" '
  .jobs | map_values([.steps[] | select(has("id")) | {(.id): (.name // (.uses | split("@")[0]))}] | add) == {
    pick: {pick: "Pick the PR"},
    plan: {claims: "Write the claims", probes: "Write the probes", facts: "Hand on the plan\u0027s status and sha256",
      code: "Keep the plan and the code for the run job", keep: "Keep the plan"},
    run: {image: "Build the image", keep: "Keep the record"},
    judge: {facts: "Hand on the sha256 of the record and of the answers", keep: "Keep the answers"},
    report: {app: "actions/create-github-app-token"}}'
only "what a job or a step hands on is used in these places" '(needs|steps)\.|github\.repository' <<'WANT'
jobs, pick, outputs, go: ${{ steps.pick.outputs.go }}
jobs, pick, outputs, pr: ${{ steps.pick.outputs.pr }}
jobs, pick, outputs, head: ${{ steps.pick.outputs.head }}
pick, Pick the PR, env, REPO: ${{ github.repository }}
jobs, plan, if: needs.pick.outputs.go == 'true'
jobs, plan, outputs, status: ${{ steps.facts.outputs.status }}
jobs, plan, outputs, sha: ${{ steps.facts.outputs.sha }}
jobs, plan, outputs, code_id: ${{ steps.code.outputs.artifact-id }}
jobs, plan, outputs, plan_id: ${{ steps.keep.outputs.artifact-id }}
plan, Read the PR, env, REPO: ${{ github.repository }}
plan, Read the PR, env, PR: ${{ needs.pick.outputs.pr }}
plan, Read the PR, env, HEAD: ${{ needs.pick.outputs.head }}
plan, Write the probes, if: steps.claims.outcome == 'success'
plan, Write the plan, env, CLAIMS: ${{ steps.claims.outcome }}
plan, Write the plan, env, PROBES: ${{ steps.probes.outcome }}
jobs, run, if: needs.plan.outputs.status == 'ok'
jobs, run, outputs, record_id: ${{ steps.keep.outputs.artifact-id }}
run, Fetch the plan and the code, if: needs.plan.outputs.code_id != ''
run, Fetch the plan and the code, with, artifact-ids: ${{ needs.plan.outputs.code_id }}
run, Compare the plan, env, PLAN_SHA: ${{ needs.plan.outputs.sha }}
run, Run the probes, env, IMAGE: ${{ steps.image.outputs.id }}
jobs, judge, outputs, shas: ${{ steps.facts.outputs.shas }}
jobs, judge, outputs, answers_id: ${{ steps.keep.outputs.artifact-id }}
judge, Fetch the plan, if: needs.plan.outputs.plan_id != ''
judge, Fetch the plan, with, artifact-ids: ${{ needs.plan.outputs.plan_id }}
judge, Fetch the record, if: needs.run.outputs.record_id > 0
judge, Fetch the record, with, artifact-ids: ${{ needs.run.outputs.record_id }}
judge, Compare the plan, env, PLAN_SHA: ${{ needs.plan.outputs.sha }}
jobs, report, if: ${{ always() && needs.pick.outputs.go == 'true' }}
jobs, report, concurrency, group: verifier-report-${{ needs.pick.outputs.pr }}
report, Fetch the plan, if: needs.plan.outputs.plan_id != ''
report, Fetch the plan, with, artifact-ids: ${{ needs.plan.outputs.plan_id }}
report, Fetch the record, if: needs.run.outputs.record_id > 0
report, Fetch the record, with, artifact-ids: ${{ needs.run.outputs.record_id }}
report, Fetch the answers, if: needs.judge.outputs.answers_id != ''
report, Fetch the answers, with, artifact-ids: ${{ needs.judge.outputs.answers_id }}
report, Post the report, env, GH_TOKEN: ${{ steps.app.outputs.token }}
report, Post the report, env, REPO: ${{ github.repository }}
report, Post the report, env, PR: ${{ needs.pick.outputs.pr }}
report, Post the report, env, HEAD: ${{ needs.pick.outputs.head }}
report, Post the report, env, PLAN_SHA: ${{ needs.plan.outputs.sha }}
report, Post the report, env, JUDGE_SHAS: ${{ needs.judge.outputs.shas }}
report, Post the report, env, PLAN_RESULT: ${{ needs.plan.result }}
report, Post the report, env, RUN_RESULT: ${{ needs.run.result }}
report, Post the report, env, JUDGE_RESULT: ${{ needs.judge.result }}
WANT
only "each step reads and writes these files" 'runner\.temp' <<'WANT'
plan, Read the PR, env, VERIFY_DIR: ${{ runner.temp }}/verify
plan, Write the claims, env, VERIFY_DIR: ${{ runner.temp }}/verify
plan, Write the probes, env, VERIFY_DIR: ${{ runner.temp }}/verify
plan, Write the plan, env, VERIFY_DIR: ${{ runner.temp }}/verify
plan, Hand on the plan's status and sha256, env, PLAN: ${{ runner.temp }}/verify/out/plan.json
plan, Keep the plan and the code for the run job, with, path: ${{ runner.temp }}/verify/out
plan, Keep the plan, with, path: ${{ runner.temp }}/verify/out/plan.json
run, Fetch the plan and the code, with, path: ${{ runner.temp }}/in
run, Compare the plan, env, PLAN: ${{ runner.temp }}/in/plan.json
run, Run the probes, env, IN: ${{ runner.temp }}/in
run, Run the probes, env, OUT: ${{ runner.temp }}/out
run, Keep the record, with, path: ${{ runner.temp }}/out/record.json
judge, Fetch the plan, with, path: ${{ runner.temp }}/plan
judge, Fetch the record, with, path: ${{ runner.temp }}/record
judge, Compare the plan, env, PLAN: ${{ runner.temp }}/plan/plan.json
judge, Judge the probes, env, PLAN: ${{ runner.temp }}/plan/plan.json
judge, Judge the probes, env, RECORD: ${{ runner.temp }}/record/record.json
judge, Judge the probes, env, OUT: ${{ runner.temp }}/judge
judge, Hand on the sha256 of the record and of the answers, env, RECORD: ${{ runner.temp }}/record/record.json
judge, Hand on the sha256 of the record and of the answers, env, ANSWERS: ${{ runner.temp }}/judge/judge.json
judge, Keep the answers, with, path: ${{ runner.temp }}/judge/judge.json
report, Fetch the plan, with, path: ${{ runner.temp }}/plan
report, Fetch the record, with, path: ${{ runner.temp }}/record
report, Fetch the answers, with, path: ${{ runner.temp }}/judge
report, Put the three files into one folder, env, FROM: ${{ runner.temp }}
report, Put the three files into one folder, env, FILES: ${{ runner.temp }}/files
report, Post the report, env, FILES: ${{ runner.temp }}/files
WANT
only "each script is called with these arguments" 'verifier/verify-' <<'WANT'
pick, Pick the PR, run: .github/verifier/verify-pick "$REPO" "$HOW" "$WHAT"
plan, Read the PR, run: .github/verifier/verify-read prepare "$REPO" "$PR" "$HEAD"
plan, Write the claims, run: .github/verifier/verify-read claims
plan, Write the probes, run: .github/verifier/verify-read probes
plan, Write the plan, run: .github/verifier/verify-read plan "${CLAIMS:-skipped}" "${PROBES:-skipped}"
run, Build the image, run: id=$(.github/verifier/verify-run image)
echo "id=$id" >>"$GITHUB_OUTPUT"

run, Run the probes, run: .github/verifier/verify-run probes "$IN" "$OUT" "$IMAGE"
judge, Judge the probes, run: .github/verifier/verify-judge "$PLAN" "$RECORD" "$OUT"
report, Post the report, run: .github/verifier/verify-post "$REPO" "$PR" "$HEAD" "$FILES" "$PLAN_SHA" "$JUDGE_SHAS" "$PLAN_RESULT" "$RUN_RESULT" "$JUDGE_RESULT"
WANT

# The scripts come from the commit that GitHub runs the workflow from, never from the PR.
rule "each job starts with a checkout of the verifier's scripts, which names no commit and keeps no token" '
  all(.jobs[]; .steps[0] | (keys == ["uses", "with"]) and ([uses("checkout")] | length == 1)
      and .with == {"sparse-checkout": ".github/verifier\n.github/agent-gate\n", "persist-credentials": false})
    and ([.jobs[].steps[] | uses("checkout")] | length) == 5'
sed -nE 's/^[[:space:]]*(- )?uses:[[:space:]]*//p' "$workflows/review.yml" >"$tmp/known-actions"
sed -nE 's/^[[:space:]]*(- )?uses:[[:space:]]*//p' "$wf" | grep -vxFf "$tmp/known-actions" >"$tmp/other-actions" || true
is "each action is one that review.yml uses, at the same commit" "" "$(cat "$tmp/other-actions")"

rule "the plan, the record and the answers are kept for 90 days, and the code for one" '
  [.jobs[].steps[] | uses("upload-artifact") | .with | [.name, .path, .["retention-days"], .["if-no-files-found"]]] == [
    ["verify-code-${{ github.run_attempt }}", "${{ runner.temp }}/verify/out", 1, "error"],
    ["verify-plan-${{ github.run_attempt }}", "${{ runner.temp }}/verify/out/plan.json", 90, "error"],
    ["verify-record-${{ github.run_attempt }}", "${{ runner.temp }}/out/record.json", 90, "error"],
    ["verify-answers-${{ github.run_attempt }}", "${{ runner.temp }}/judge/judge.json", 90, "error"]]'
# Without an id, or with one of blanks, download-artifact fetches every artifact of the run. Of several it gives
# each a folder named after the artifact, which can lead out of the path, unless merge-multiple is on. run could
# hand on any text, so its id has to be a number above 0.
rule "each download names one id, and is skipped without it" '
  [.jobs[].steps[] | uses("download-artifact")] | length == 6 and all(
    (.with["artifact-ids"] | capture("^\\$\\{\\{ (?<id>needs\\.(?<job>[a-z]+)\\.outputs\\.[a-z]+_id) \\}\\}$")) as $from
    | .if == $from.id + (if $from.job == "run" then " > 0" else " != \u0027\u0027" end))'
rule "whatever a download fetches lands in the path it names" '
  [.jobs[].steps[] | uses("download-artifact")] | length == 6
    and all(.with | keys == ["artifact-ids", "merge-multiple", "path"] and .["merge-multiple"] == true)'
rule "each download has a folder of its own, outside the checkout" '
  all(.jobs[]; [.steps[] | uses("download-artifact") | .with.path] | length == (unique | length) and all(test("^\\$\\{\\{ runner\\.temp \\}\\}/[a-z]+$")))'
rule "report goes on without a file, and gives each download one minute" '
  [.jobs.report.steps[] | uses("download-artifact")] | length == 3 and all(.["continue-on-error"] == true and .["timeout-minutes"] == 1)'
rule "only the two model calls and the downloads in report may fail without failing the job" '
  [.jobs[].steps[] | select(has("continue-on-error")) | .name] == ["Write the claims", "Write the probes", "Fetch the plan", "Fetch the record", "Fetch the answers"]'

# The image is built before the PR's code is on the machine. The plan is compared before anything in it is used.
rule "run and judge do these steps, in this order, and no other" '
  .jobs | map_values([.steps[] | .name // (.uses | split("@")[0])]) | {run, judge} == {
    run: ["actions/checkout", "Build the image", "Fetch the plan and the code", "Compare the plan", "Run the probes", "Keep the record"],
    judge: ["actions/checkout", "Fetch the plan", "Fetch the record", "Compare the plan", "Judge the probes",
      "Hand on the sha256 of the record and of the answers", "Keep the answers"]}'
rule "a comparison is never skipped" '[.jobs[].steps[] | select(.name == "Compare the plan") | has("if") or has("continue-on-error")] == [false, false]'

# --- The shell text of the steps, run as GitHub runs it.
# newcase: a new folder, in $c, where the step runs.
newcase() { c=$(mktemp -d "$tmp/case.XXXXXX"); : >"$c/output"; }
# shell <job> <step> [NAME=value...]: runs the step's text with these variables and no others. $rc is its status.
shell() {
  local job=$1 step=$2
  shift 2
  jq -j --arg job "$job" --arg step "$step" '.jobs[$job].steps[] | select(.name == $step) | .run' "$tmp/wf.json" >"$tmp/step"
  # An empty text would end well.
  [[ -s $tmp/step ]] || echo 'exit 99' >"$tmp/step"
  rc=0
  (cd "$c" && env -i PATH="$PATH" GITHUB_OUTPUT="$c/output" "$@" bash --noprofile --norc -e -o pipefail "$tmp/step") >"$c/out" 2>&1 || rc=$?
}
passes() { n=$((n + 1)); (( rc == 0 )) || bad "$1: exit $rc: $(head -c 300 "$c/out")"; }
# fails <name>: the step failed and handed nothing on.
fails() { n=$((n + 1)); [[ $rc != 0 && $rc != 99 && ! -s $c/output ]] || bad "$1: exit $rc, output: $(cat "$c/output")"; }
sha() { sha256sum <"$1" | cut -d' ' -f1; }

for job in run judge; do
  newcase; echo '{"status": "ok"}' >"$c/plan.json"
  right=$(sha "$c/plan.json")
  shell "$job" "Compare the plan" PLAN="$c/plan.json" PLAN_SHA="$right"; passes "$job: the plan job's plan"
  shell "$job" "Compare the plan" PLAN="$c/plan.json" PLAN_SHA="$(printf '%064d' 0)"; fails "$job: another plan"
  shell "$job" "Compare the plan" PLAN="$c/plan.json" PLAN_SHA=; fails "$job: no sha256 to compare with"
  shell "$job" "Compare the plan" PLAN="$c/none.json" PLAN_SHA="$right"; fails "$job: no plan"
  shell "$job" "Compare the plan" PLAN="$c/none.json" PLAN_SHA=; fails "$job: no plan and no sha256"
  ln -s plan.json "$c/link.json"
  shell "$job" "Compare the plan" PLAN="$c/link.json" PLAN_SHA="$right"; fails "$job: a symlink to the plan"
done

step="Hand on the plan's status and sha256"
newcase; echo '{"status": "no-claims"}' >"$c/plan.json"
shell plan "$step" PLAN="$c/plan.json"; passes "plan: its facts"
is "plan: the status and the sha256 are handed on" "status=no-claims"$'\n'"sha=$(sha "$c/plan.json")" "$(cat "$c/output")"
newcase; shell plan "$step" PLAN="$c/plan.json"; fails "plan: no plan"
newcase; echo '{' >"$c/plan.json"; shell plan "$step" PLAN="$c/plan.json"; fails "plan: a plan that is no JSON"

step="Hand on the sha256 of the record and of the answers"
newcase; echo record >"$c/record.json"; echo answers >"$c/judge.json"
shell judge "$step" RECORD="$c/record.json" ANSWERS="$c/judge.json"; passes "judge: its facts"
is "judge: the two are handed on as verify-post takes them" "shas=$(sha "$c/record.json"):$(sha "$c/judge.json")" "$(cat "$c/output")"
newcase; echo record >"$c/record.json"; shell judge "$step" RECORD="$c/record.json" ANSWERS="$c/judge.json"; fails "judge: no answers"
newcase; echo answers >"$c/judge.json"; shell judge "$step" RECORD="$c/record.json" ANSWERS="$c/judge.json"; fails "judge: no record"

# verify_run <shell text>: a stand-in for the script, in the case's folder.
verify_run() { mkdir -p "$c/.github/verifier"; printf '#!/bin/sh\n%s\n' "$1" >"$c/.github/verifier/verify-run"; chmod 755 "$c/.github/verifier/verify-run"; }
newcase; verify_run 'echo "a line of the build" >&2; echo "sha256:$1"'
shell run "Build the image"; passes "run: the image"
is "run: the image's id is handed on" "id=sha256:image" "$(cat "$c/output")"
newcase; verify_run 'exit 2'; shell run "Build the image"; fails "run: an image that can't be built"

# files: runs the step on the case's folder.
files() { shell report "Put the three files into one folder" FROM="$c" FILES="$c/files"; }
# holds: the files in the new folder, each with its text.
holds() { (cd "$c/files" && for f in *; do [[ ! -e $f && ! -L $f ]] || printf '%s=%s ' "$f" "$(if [[ -L $f ]]; then echo "a link"; else cat "$f"; fi)"; done); }
newcase; mkdir "$c/plan" "$c/record" "$c/judge"
for name in plan record judge; do echo "$name" >"$c/$name/$name.json"; done
echo more >"$c/record/plan.json"; echo more >"$c/record/more.sh"
files; passes "report: three files"
is "report: one file comes from each artifact, and nothing beside it" "judge.json=judge plan.json=plan record.json=record " "$(holds)"
newcase; mkdir "$c/plan" "$c/record"; echo plan >"$c/plan/plan.json"
files; passes "report: files that are missing"
is "report: the file that is there is taken" "plan.json=plan " "$(holds)"
newcase; files; passes "report: no file at all"
is "report: then the folder is empty" "" "$(holds)"
# The text behind a link must not come along as if the artifact had held it. verify-post refuses the link.
newcase; mkdir "$c/record" "$c/judge"; echo secret >"$c/secret"; ln -s ../secret "$c/record/record.json"; ln -s nowhere "$c/judge/judge.json"
files; passes "report: symlinks"
is "report: a symlink stays one" "record.json=a link " "$(holds)"
is "report: what a symlink names stays where it is" secret "$(cat "$c/secret")"
newcase; mkdir "$c/files"; files; fails "report: a folder that is there already"

finished=1
if (( fail )); then printf '%s of %s verify-flow checks failed\n' "$fail" "$n"; exit 1; fi
printf '%s of %s verify-flow checks pass\n' "$n" "$n"

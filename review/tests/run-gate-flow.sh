#!/usr/bin/env bash
# Tests for the gate's flow: classify (the local model call and the flags it hands the action), run
# (the two halves the workflow calls around the classifier step) and gate-replay's use of classify.
# Nothing here talks to GitHub or to a model: gh is the stub in apply-cases/bin, and the model is
# flow-cases/claude. The classifier step of the workflow is a stand-in in run_action below.
# GATE picks the folder under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
GATE=${GATE:-$here/../templates/agent-repo/.github/agent-gate}
run=$GATE/run
classify=$GATE/classify
replay=$here/../gate-replay
fx=$here/apply-cases
stub=$here/flow-cases/claude
tok=sk-ant-oat01-flow-test-token
ghtok=ghp_flowTestToken
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT
unset AGENT_AUTOMERGE AGENT_GATE_MODEL GATE_EVENT_ACTION GATE_EVENT_LABEL GATE_EVENT_SENDER \
  GATE_REPO_OWNER PR_HEAD_SHA GATE_CLAUDE GATE_CLASSIFY_TIMEOUT CLAUDE_CODE_OAUTH_TOKEN STUB_CLAUDE \
  STUB_FAIL STUB_NOT_FOUND STUB_LABEL_GONE GATE_STATE GITHUB_OUTPUT RUNNER_TEMP GATE_CLASSIFIER_OUTCOME \
  GATE_CLASSIFIER_OUTPUT GATE_CLASSIFIER_LOG GATE_CLASSIFY_ASKED ACT_OUTCOME ACT_OUTPUT ACT_LOG ACT_ASKED \
  DIGEST_STATE DIGEST_SUMMARY_ASKED DIGEST_SUMMARY_OUTCOME DIGEST_SUMMARY_OUTPUT DIGEST_SUMMARY_LOG \
  DSUM_ASKED DSUM_OUTCOME DSUM_OUTPUT DSUM_LOG GATE_EVENT_BASE GITHUB_ACTIONS GATE_DEFAULT_BRANCH GATE_EVENT_STATE \
  GATE_RUN_ATTEMPT

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
check_not() { local name=$1; shift; n=$((n + 1)); if "$@" >/dev/null 2>&1; then bad "$name"; fi; }
want_rc() { n=$((n + 1)); (( rc == $3 )) || bad "$1: exit $rc, want $3  $(head -c 300 "$2/err" 2>/dev/null | tr '\n' ' ')"; }
want_nonzero() { n=$((n + 1)); (( rc != 0 )) || bad "$1: exit 0, want non-zero"; }

# The review of the head has passed in every case, so the gate asks for the sign-off a flagged PR needs.
new_case() {
  local c; c=$(mktemp -d "$tmp/case.XXXXXX"); cp "$fx"/api/* "$c/"
  printf '%s\n' '{"total_count": 1, "check_runs": [{"id": 9, "name": "review verdict", "status": "completed", "conclusion": "success",
    "app": {"slug": "penguin-review-bot"}, "output": {"title": "t", "summary": "s", "text": "{\"pr\": 7, \"cause\": \"clean\"}"}}]}' >"$c/review.json"
  printf '%s' "$c"
}
# An unflagged PR: no needs-review label, so the rules ask the classifier.
plain_pr() { jq '.labels = []' "$1/pr.json" >"$1/pr2.json" && mv "$1/pr2.json" "$1/pr.json"; }
# The gate's comment: the new one, or the update of the one a sign-off left.
comment_text() { jq -r .body "$1"/body.POST.repos_o_r_issues_7_comments "$1"/body.PATCH.repos_o_r_issues_comments_* 2>/dev/null; }
# has_reason <case> <lead sentence> <reason>: the comment has the lead, the label, then the reason as the whole of a quoted line.
has_reason() {
  local t lead; t=$(comment_text "$1"); lead="$2 The classifier's reason:"$'\n'"  > $3"
  [[ $t == *"$lead"$'\n'* || $t == *"$lead" ]]
}
vname='risk-gate verdict (dev)'
# check_file <case> [<name>]: the file of the newest completed check run of that name, or nothing. The stub
# keeps each check run in <case>/check.<id>.json, numbered from 41, and prepare starts the first one.
check_file() {
  local f best=''
  for f in "$1"/check.*.json; do
    [[ -f $f ]] && jq -e --arg n "${2:-$vname}" '.name == $n and .status == "completed"' "$f" >/dev/null 2>&1 && best=$f
  done
  printf '%s' "$best"
}
# state_of <case>: the state the gate stored, the text of its verdict check. verdict_is <case> <conclusion> [<name>].
state_of() { local f; f=$(check_file "$1"); [[ -n $f ]] && jq -r '.output.text // ""' "$f"; }
verdict_is() { local f; f=$(check_file "$1" "${3:-$vname}"); [[ -n $f ]] && jq -e --arg c "$2" '.conclusion == $c' "$f" >/dev/null; }
# writes <case>: how many labels and comments were written. wrote_pr <case>: at least one was. The check runs
# are not counted: a run that got as far as starting its check completes it, as a failure when it can't finish.
writes() { grep -E '^(POST|PATCH|DELETE) ' "$1/log" 2>/dev/null | grep -vc ' repos/o/r/check-runs' || true; }
wrote_pr() { [[ $(writes "$1") -gt 0 ]]; }
# check_failed <case>: the check prepare started is completed as a failure, and no check is a success.
check_failed() { jq -e '.status == "completed" and .conclusion == "failure"' "$1/check.41.json" >/dev/null && ! grep -lq '"success"' "$1"/check.*.json; }
claude_calls() { if [[ -f $1/claude.calls ]]; then wc -l <"$1/claude.calls" | tr -d ' '; else echo 0; fi; }
count_blocks() { grep -c '^### ' "$1" || true; }

# make_log <case> <kind>: writes a stand-in for the action's execution_file and prints its path.
make_log() {
  local f=$1/exec.json init='{"type":"system","subtype":"init","model":"m"' result='{"type":"result","is_error":false}'
  case $2 in
    missing) printf '%s' "$1/no-such-log.json"; return ;;
    empty)   return ;;
  esac
  case $2 in
    good)        printf '[%s,"tools":["StructuredOutput"],"mcp_servers":[]},%s]\n' "$init" "$result" ;;
    tools-empty) printf '[%s,"tools":[],"mcp_servers":[]},%s]\n' "$init" "$result" ;;
    no-mcp-key)  printf '[%s,"tools":["StructuredOutput"]},%s]\n' "$init" "$result" ;;
    notjson)     printf 'this is not json\n' ;;
    notarray)    printf '%s\n' "$result" ;;
    noinit)      printf '[%s]\n' "$result" ;;
    twoinit)     printf '[%s,"tools":["StructuredOutput"],"mcp_servers":[]},%s,"tools":["StructuredOutput"],"mcp_servers":[]},%s]\n' "$init" "$init" "$result" ;;
    tool)        printf '[%s,"tools":["StructuredOutput","Bash"],"mcp_servers":[]},%s]\n' "$init" "$result" ;;
    tools-gone)  printf '[%s,"mcp_servers":[]},%s]\n' "$init" "$result" ;;
    mcp-null)    printf '[%s,"tools":["StructuredOutput"],"mcp_servers":null},%s]\n' "$init" "$result" ;;
    mcp-false)   printf '[%s,"tools":["StructuredOutput"],"mcp_servers":false},%s]\n' "$init" "$result" ;;
    mcp-zero)    printf '[%s,"tools":["StructuredOutput"],"mcp_servers":0},%s]\n' "$init" "$result" ;;
    mcp)         printf '[%s,"tools":["StructuredOutput"],"mcp_servers":[{"name":"x","status":"connected"}]},%s]\n' "$init" "$result" ;;
    *)           echo "make_log: unknown kind $2" >&2; return 1 ;;
  esac >"$f"
  printf '%s' "$f"
}
# run_action <case>: stands in for the workflow's classifier step. It runs only when prepare wrote
# classify=true. Then it does what the action does: it reads claude_args as a shell would, runs the fake
# claude from the empty folder with the token and no GitHub token, and ends in success when a structured
# output comes back, else failure. It sets $act_outcome, $act_output and $act_log for finish.
# ACT_OUTCOME, ACT_OUTPUT and ACT_LOG, when set (even to empty), replace them, so a test decides what
# the step gave finish. ACT_LOG is a kind for make_log. ACT_ASKED, when set, replaces the classify output of
# prepare that the workflow hands finish as GATE_CLASSIFY_ASKED.
run_action() {
  local c=$1 args res arc=0
  act_outcome=skipped act_output='' act_log=''
  if grep -qx 'classify=true' "$c/gh_output"; then
    : >"$c/action.ran"
    args=$(sed -n 's/^claude_args=//p' "$c/gh_output")
    res=$(cd "$c/state-empty" && env -u GH_TOKEN -u GITHUB_TOKEN STUB_DIR="$c" STUB_TOKEN="$tok" CLAUDE_CODE_OAUTH_TOKEN="$tok" \
            CLAUDE_CODE_DISABLE_CLAUDE_MDS=1 bash -c 's=$2 in=$3; eval "set -- $1"; exec "$s" -p "$@" --output-format json <"$in"' \
            _ "$args" "$stub" "$c/state/prompt.txt" 2>>"$c/err") || arc=$?
    if (( arc == 0 )) && act_output=$(printf '%s' "$res" |
         jq -c -e -s 'select(length == 1) | .[0] | select(.is_error != true) | .structured_output | select(type == "object")' 2>/dev/null); then
      act_outcome=success
    else
      act_outcome=failure act_output=''
    fi
    act_log=$(make_log "$c" good)
  fi
  act_asked=$(sed -n 's/^classify=//p' "$c/gh_output" | tail -n 1)
  [[ -z ${ACT_ASKED+x} ]] || act_asked=$ACT_ASKED
  [[ -z ${ACT_OUTCOME+x} ]] || act_outcome=$ACT_OUTCOME
  [[ -z ${ACT_OUTPUT+x} ]] || act_output=$ACT_OUTPUT
  if [[ -n ${ACT_LOG+x} ]]; then act_log=$(make_log "$c" "$ACT_LOG"); fi
  return 0
}
# flow_env <case> [VAR=value ...]: the environment of the workflow's prepare and finish steps.
# The model token is not in it: only the classifier step has it. The event's base is the stub PR's.
flow_env() {
  local c=$1; shift
  env PATH="$fx/bin:$PATH" STUB_DIR="$c" GH_TOKEN="$ghtok" REPO=o/r PR=7 PR_HEAD_SHA=abc123 GATE_REPO_OWNER=owner GATE_EVENT_BASE=dev GATE_DEFAULT_BRANCH=main \
    GATE_APP_SLUG=penguin-review-bot GATE_LABEL_TOKEN=ghs_flowLabelToken AGENT_GATE_MODEL=test-model GATE_STATE="$c/state" GITHUB_OUTPUT="$c/gh_output" "$@"
}
# run_flow <case> [VAR=value ...]: what the workflow does, in order: run prepare, the classifier step, run finish.
# Finish is skipped when prepare fails, as the workflow does. Output goes to <case>/out and
# <case>/err, and $rc is finish's exit status (prepare's when finish was skipped).
run_flow() {
  local c=$1; shift; rc=0
  : >"$c/gh_output"
  flow_env "$c" "$@" "${flow_script:-$run}" prepare >"$c/out" 2>"$c/err" || rc=$?
  if (( rc != 0 )); then return 0; fi
  rc=0
  run_action "$c"
  flow_env "$c" GATE_CLASSIFY_ASKED="$act_asked" GATE_CLASSIFIER_OUTCOME="$act_outcome" GATE_CLASSIFIER_OUTPUT="$act_output" GATE_CLASSIFIER_LOG="$act_log" "$@" \
    "${flow_script:-$run}" finish >>"$c/out" 2>>"$c/err" || rc=$?
}
# run_half <case> <prepare|finish> [VAR=value ...]: one half alone, with the environment of the step.
run_half() {
  local c=$1 half=$2; shift 2; rc=0
  : >"$c/gh_output"
  flow_env "$c" "$@" "${flow_script:-$run}" "$half" >"$c/out" 2>"$c/err" || rc=$?
}
# run_classify <case> <input> <model> [VAR=value ...]
run_classify() {
  local c=$1 input=$2 model=$3; shift 3; rc=0
  env STUB_DIR="$c" STUB_TOKEN="$tok" GATE_CLAUDE="$stub" CLAUDE_CODE_OAUTH_TOKEN="$tok" "$@" \
    "$classify" "$input" "$model" >"$c/out" 2>"$c/err" || rc=$?
}
one_object() { jq -e -s 'length == 1 and (.[0] | type == "object" and (keys == ["answer", "lasting", "reason"]))' "$1/out"; }
answer_is() { jq -e -s --arg a "$2" '.[0].answer == $a' "$1/out"; }

# --- classify: one model call, one JSON object, exit 0 whatever happens.
c=$(new_case)
printf '%s\n' '### modified src/app.ts' '@@ -1 +1 @@' '-old' '+new' >"$c/input.md"
STUB_CLAUDE=no run_classify "$c" "$c/input.md" test-model
want_rc "classify: a normal call" "$c" 0
check "classify: prints exactly the answer and a reason" jq -e -s '. == [{answer: "no", lasting: "no", reason: "stub says no"}]' "$c/out"
check "classify: the model was called once" test "$(claude_calls "$c")" -eq 1
check "classify: the prompt file, then the input" bash -c '
  { cat "$1"; cat "$2"; } | cmp -s - "$3"' _ "$GATE/classify-prompt.md" "$c/input.md" "$c/claude.in"
want_args="-p --model test-model --tools StructuredOutput --disallowedTools mcp__\\* --strict-mcp-config --setting-sources project --disable-slash-commands --no-session-persistence --json-schema "
got_args=$(grep '^arg ' "$c/claude.args" | sed 's/^arg //' | tr '\n' ' ' || true)
n=$((n + 1)); [[ $got_args == "$want_args"*"--output-format json " ]] || bad "classify: the flags are not the documented set: $got_args"
check "classify: the schema is the schema file, compact" bash -c '[[ $(cat "$1") == "$(jq -c . "$2")" ]]' _ "$c/claude.schema" "$GATE/classify-schema.json"
check "classify: run from an empty folder" grep -qx 'cwd-empty yes' "$c/claude.args"
check "classify: CLAUDE.md files are off" grep -qx 'disable-mds 1' "$c/claude.args"

for a in yes unsure; do
  c=$(new_case); printf 'x\n' >"$c/input.md"
  STUB_CLAUDE=$a run_classify "$c" "$c/input.md" m
  want_rc "classify: $a" "$c" 0
  check "classify: $a is passed through" answer_is "$c" "$a"
done

# Every failure is an error answer and exit 0.
errcase() { # errcase <name> <VAR=value ...>
  local name=$1; shift
  c=$(new_case); printf 'x\n' >"$c/input.md"
  run_classify "$c" "$c/input.md" m "$@"
  want_rc "classify: $name" "$c" 0
  check "classify: $name gives one error answer" bash -c 'jq -e -s "length == 1 and .[0].answer == \"error\" and (.[0].reason | type == \"string\" and length > 0)" "$1/out"' _ "$c"
}
errcase "a failing call" STUB_CLAUDE=exit1
check_not "classify: a failing call's message is not copied" grep -q 'boom' "$c/out"
check "classify: a failing call gets a fixed short reason" jq -e -s '.[0].reason == "the model call failed (exit 1)"' "$c/out"
errcase "an authentication failure" STUB_CLAUDE=auth
check_not "classify: the CLI's authentication text is not copied" grep -qiE 'sk-ant|invalid api key|login' "$c/out"
check "classify: an authentication failure gets a fixed short reason" jq -e -s '.[0].reason == "the model call failed (exit 1)"' "$c/out"
errcase "no token and a CLI that can't log in" CLAUDE_CODE_OAUTH_TOKEN= STUB_TOKEN= STUB_CLAUDE=auth
errcase "bad JSON" STUB_CLAUDE=garbage
errcase "an answer outside yes, no, unsure" STUB_CLAUDE=maybe
errcase "no structured output" STUB_CLAUDE=nostruct
errcase "an error result" STUB_CLAUDE=iserror
errcase "two JSON documents" STUB_CLAUDE=twodocs
errcase "a valid answer followed by junk" STUB_CLAUDE=junk
errcase "a wrong token reaching the model" STUB_TOKEN=other
errcase "a command that isn't there" GATE_CLAUDE="$tmp/no-such-claude"
SECONDS=0
errcase "a timeout" STUB_CLAUDE=hang GATE_CLASSIFY_TIMEOUT=1
check "classify: a timeout says so" grep -q 'timed out' "$c/out"
n=$((n + 1)); (( SECONDS < 4 )) || bad "classify: the timeout took $SECONDS seconds, want about 1"
alive() { kill -0 "$(cat "$1")" 2>/dev/null; }
# A CLI that ignores TERM is killed after the grace period.
SECONDS=0
errcase "a CLI that ignores TERM" STUB_CLAUDE=deaf GATE_CLASSIFY_TIMEOUT=1 GATE_CLASSIFY_GRACE=1
check "classify: a CLI that ignores TERM says it timed out" grep -q 'timed out' "$c/out"
check_not "classify: a CLI that ignores TERM is gone" alive "$c/root.pid"
n=$((n + 1)); (( SECONDS < 6 )) || bad "classify: the deaf CLI took $SECONDS seconds, want about 2"
# A child of the CLI, which ignores TERM too, is killed with it.
SECONDS=0
errcase "a CLI with a child that ignores TERM" STUB_CLAUDE=spawn GATE_CLASSIFY_TIMEOUT=1 GATE_CLASSIFY_GRACE=1
check "classify: the child was started" test -s "$c/child.pid"
check_not "classify: the CLI is gone" alive "$c/root.pid"
check_not "classify: the child of the CLI is gone" alive "$c/child.pid"
n=$((n + 1)); (( SECONDS < 6 )) || bad "classify: the child's cleanup took $SECONDS seconds, want about 2"
errcase "a token in the error message" STUB_CLAUDE=leak

# The model name can't be read as a flag or hold anything but name characters.
for badmodel in -p --model -x 'a b' 'a;b' .hidden '$(x)' ''; do
  c=$(new_case); printf 'x\n' >"$c/input.md"
  run_classify "$c" "$c/input.md" "$badmodel"
  want_rc "classify: model '$badmodel'" "$c" 0
  check "classify: model '$badmodel' is an error answer" answer_is "$c" error
  check "classify: model '$badmodel' never reaches the CLI" test "$(claude_calls "$c")" -eq 0
done
for goodmodel in claude-haiku-5-5 claude-sonnet-5 a1.b_c-d; do
  c=$(new_case); printf 'x\n' >"$c/input.md"
  STUB_CLAUDE=no run_classify "$c" "$c/input.md" "$goodmodel"
  check "classify: model '$goodmodel' is accepted" answer_is "$c" no
done

# The model CLI gets neither GitHub token.
c=$(new_case); printf 'x\n' >"$c/input.md"
STUB_CLAUDE=no run_classify "$c" "$c/input.md" m GH_TOKEN=gh-secret GITHUB_TOKEN=github-secret
check "classify: GH_TOKEN does not reach the model CLI" grep -qx 'gh-token ' "$c/claude.args"
check "classify: GITHUB_TOKEN does not reach the model CLI" grep -qx 'github-token ' "$c/claude.args"
check "classify: the call still went ahead" answer_is "$c" no
check_not "classify: the token is not in the error answer" grep -qF "$tok" "$c/out"

# No token in the environment is not an error: the CLI uses the local login and the call goes ahead.
c=$(new_case); printf 'x\n' >"$c/input.md"
STUB_CLAUDE=no run_classify "$c" "$c/input.md" m CLAUDE_CODE_OAUTH_TOKEN= STUB_TOKEN=
want_rc "classify: no token in the environment" "$c" 0
check "classify: no token in the environment still asks the model" answer_is "$c" no
check "classify: no token in the environment calls the model" test "$(claude_calls "$c")" -eq 1

c=$(new_case)
rc=0; env STUB_DIR="$c" STUB_TOKEN="$tok" GATE_CLAUDE="$stub" CLAUDE_CODE_OAUTH_TOKEN="$tok" "$classify" >"$c/out" 2>/dev/null || rc=$?
want_rc "classify: no arguments" "$c" 0
check "classify: no arguments is an error answer" answer_is "$c" error
run_classify "$c" "$c/missing.md" m
want_rc "classify: a missing input file" "$c" 0
check "classify: a missing input file is an error answer" answer_is "$c" error
printf 'x\n' >"$c/input.md"
run_classify "$c" "$c/input.md" ''
want_rc "classify: no model" "$c" 0
check "classify: no model is an error answer" answer_is "$c" error
check "classify: the bad calls never reached the model" test "$(claude_calls "$c")" -eq 0
STUB_CLAUDE=no run_classify "$c" "$c/input.md" m GATE_CLASSIFY_TIMEOUT=abc
check "classify: a bad timeout value falls back and still answers" answer_is "$c" no

# Which command runs: GATE_CLAUDE, else claude on PATH, else an error answer. There is no npx fallback.
jqdir=$tmp/jqdir; mkdir "$jqdir"; ln -s "$(command -v jq)" "$jqdir/jq"
fakes() { # fakes <dir> <name>...: stand-ins that log who they are and answer "no"
  local d=$1; shift; mkdir -p "$d"
  for f in "$@"; do
    printf '%s\n' '#!/usr/bin/env bash' "printf '%s %s\\n' \"$f\" \"\$*\" >>\"\$STUB_DIR/who\"" 'cat >/dev/null' \
      "echo '{\"is_error\": false, \"structured_output\": {\"answer\": \"no\", \"lasting\": \"no\", \"reason\": \"fake\"}}'" >"$d/$f"
    chmod +x "$d/$f"
  done
}
c=$(new_case); printf 'x\n' >"$c/input.md"; fakes "$tmp/fb1" claude npx
rc=0; env -u GATE_CLAUDE PATH="$tmp/fb1:$jqdir:/usr/bin:/bin" STUB_DIR="$c" CLAUDE_CODE_OAUTH_TOKEN="$tok" "$classify" "$c/input.md" m >"$c/out" 2>"$c/err" || rc=$?
want_rc "classify: claude on PATH" "$c" 0
check "classify: claude on PATH is used, not npx" grep -q '^claude -p --model m ' "$c/who"
check_not "classify: npx is not called when claude is there" grep -q '^npx' "$c/who"
c=$(new_case); printf 'x\n' >"$c/input.md"; fakes "$tmp/fb2" npx
rc=0; env -u GATE_CLAUDE PATH="$tmp/fb2:$jqdir:/usr/bin:/bin" STUB_DIR="$c" CLAUDE_CODE_OAUTH_TOKEN="$tok" "$classify" "$c/input.md" m >"$c/out" 2>"$c/err" || rc=$?
want_rc "classify: no claude, even with npx on PATH" "$c" 0
check "classify: with no claude the answer is an error" answer_is "$c" error
check "classify: with no claude the reason is fixed" jq -e -s '.[0].reason == "claude is not installed"' "$c/out"
check_not "classify: npx is never called" test -e "$c/who"

# classify --args <model>: the flags the workflow gives the action, from the same list as the local call.
args_of() { # args_of <model>: the string on stdout, status in $rc
  rc=0; "$classify" --args "$1" >"$tmp/args.out" 2>"$tmp/args.err" || rc=$?
}
args_of claude-sonnet-5-5
n=$((n + 1)); (( rc == 0 )) || bad "classify --args: exit $rc, want 0"
check "classify --args: one line" test "$(wc -l <"$tmp/args.out" | tr -d ' ')" -eq 1
check "classify --args: starts with the model" grep -q '^--model claude-sonnet-5-5 ' "$tmp/args.out"
check "classify --args: leaves one tool" grep -q -- ' --tools StructuredOutput ' "$tmp/args.out"
check "classify --args: blocks MCP tools" grep -qF -- '--disallowedTools "mcp__*"' "$tmp/args.out"
check "classify --args: strict MCP config" grep -q -- ' --strict-mcp-config ' "$tmp/args.out"
check "classify --args: project settings only" grep -q -- ' --setting-sources project ' "$tmp/args.out"
check "classify --args: no slash commands, no session saved" grep -q -- ' --disable-slash-commands --no-session-persistence ' "$tmp/args.out"
check "classify --args: the schema, compact, between single quotes, at the end" bash -c '
  [[ $(cat "$1") == *" --json-schema '"'"'$(jq -c . "$2")'"'"'" ]]' _ "$tmp/args.out" "$GATE/classify-schema.json"
check_not "classify --args: no -p and no output format, the action adds its own" grep -qE -- ' (-p|--output-format) ' "$tmp/args.out"
c=$(new_case); printf 'x\n' >"$c/input.md"
STUB_CLAUDE=no run_classify "$c" "$c/input.md" test-model
check "classify --args: the local call asks with the same flags, read as a shell reads them" bash -c '
  seen=$2; eval "set -- $("$1" --args test-model)"
  printf "arg %q\n" -p "$@" --output-format json | diff -q - <(grep "^arg " "$seen")' _ "$classify" "$c/claude.args"
for badmodel in -p --model 'a b' 'a;b' .hidden '$(x)' "a'b" ''; do
  args_of "$badmodel"
  n=$((n + 1)); (( rc == 3 )) || bad "classify --args: model '$badmodel' exit $rc, want 3"
  check_not "classify --args: model '$badmodel' prints nothing" test -s "$tmp/args.out"
done
rc=0; "$classify" --args >"$tmp/args.out" 2>/dev/null || rc=$?
n=$((n + 1)); (( rc != 0 )) || bad "classify --args: no model exits 0"
# A schema with a single quote can't be given to the action in quotes: refused, not mangled.
c=$(new_case); cp -R "$GATE" "$c/gate-copy"
jq '.properties.reason.description = "it'"'"'s"' "$GATE/classify-schema.json" >"$c/gate-copy/classify-schema.json"
rc=0; "$c/gate-copy/classify" --args m >"$tmp/args.out" 2>/dev/null || rc=$?
n=$((n + 1)); (( rc != 0 && rc != 3 )) || bad "classify --args: a schema with a single quote exit $rc, want a failure other than 3"
check_not "classify --args: a schema with a single quote prints nothing" test -s "$tmp/args.out"

# --- run: the flow.
# The happy path: a comment is written, nothing else, and the model gets what it should.
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c"
want_rc "happy path" "$c" 0
check "happy path: a comment was written" grep -qx 'POST repos/o/r/issues/7/comments' "$c/log"
check "happy path: the files were read once" test "$(grep -cx 'GET repos/o/r/pulls/7/files' "$c/log")" -eq 1
check "happy path: the PR was read twice, by gather, and not by apply" test "$(grep -cx 'GET repos/o/r/pulls/7' "$c/log")" -eq 2
check "happy path: the model CLI got no GitHub token" grep -qx 'gh-token ' "$c/claude.args"
check "happy path: one write to the PR, the comment" test "$(writes "$c")" -eq 1
printf '%s\n' 'POST repos/o/r/check-runs' 'PATCH repos/o/r/check-runs/41' >"$c/want-checks"
check "happy path: prepare starts the verdict check, and finish completes it" \
  diff "$c/want-checks" <(grep -E '^(POST|PATCH) repos/o/r/check-runs' "$c/log" | sed -n '1p;$p')
check "happy path: the check was started before anything was written to the PR" bash -c '
  s=$(grep -n "^POST repos/o/r/check-runs$" "$1/log" | head -n 1 | cut -d: -f1); p=$(grep -n "^POST repos/o/r/issues/7/comments$" "$1/log" | cut -d: -f1)
  [[ -n $s && -n $p ]] && (( s < p ))' _ "$c"
check "happy path: the verdict is a success" verdict_is "$c" success
check "happy path: nothing is written under the other base's name" test -z "$(check_file "$c" 'risk-gate verdict (main)')"
check "happy path: the state is for this PR, base and head" jq -e '.v == 2 and .pr == 7 and .base == "dev" and .head == "abc123" and .tier == "auto" and .record == null' <(state_of "$c")
check "happy path: the comment is the last write before the checks" bash -c '
  p=$(grep -n "^POST repos/o/r/issues/7/comments$" "$1/log" | cut -d: -f1); v=$(grep -n "^PATCH repos/o/r/check-runs/41$" "$1/log" | cut -d: -f1)
  [[ $(tail -n 2 "$1/log" | sed "s/?.*//" | paste -sd, -) == "GET repos/o/r/check-runs/41,GET repos/o/r/commits/abc123/check-runs" ]] && (( p < v ))' _ "$c"
check "happy path: every call but a label's carries the run's token" bash -c '
  [[ $(grep -v " repos/o/r/issues/7/labels" "$1/tokens" | awk "{print \$NF}" | sort -u) == "$2" ]]' _ "$c" "$(printf '%s' "$ghtok" | cksum | cut -d' ' -f1)"
check "happy path: the model was asked once" test "$(claude_calls "$c")" -eq 1
check "happy path: the model saw all three files, in order" bash -c '
  grep "^### " "$1" | paste -sd"|" - | grep -qx "### modified src/app.ts|### added public/logo.png|### renamed src/new.ts"' _ "$c/claude.in"
check "happy path: the model's input starts with the prompt" bash -c 'head -n 1 "$1/claude.in" | grep -qx "You are classifying a code change. Answer two questions."' _ "$c"
check "happy path: the model call used the token" test -f "$c/claude.calls"

# The tree is read by prepare, once. A tree GitHub cut short hides symlinks and submodule pointers, so the
# PR waits for the owner. A symlink among the changed files flags it too.
check "happy path: the head's tree was read once" test "$(grep -cx 'GET repos/o/r/git/trees/abc123?recursive=1' "$c/log")" -eq 1
c=$(new_case); plain_pr "$c"; echo '{"sha": "abc123", "truncated": true, "tree": []}' >"$c/tree.json"
STUB_CLAUDE=no run_flow "$c"
want_rc "a truncated tree" "$c" 1
check "a truncated tree: the PR waits for the owner" grep -q '^This PR waits for your sign-off\.' <(comment_text "$c")
check "a truncated tree: the comment says why" grep -qxF -- '- The gate could not trust what it read: `the file modes could not be read`.' <(comment_text "$c")
check "a truncated tree: the verdict is a failure" verdict_is "$c" failure
check "a truncated tree: the model was not asked" test "$(claude_calls "$c")" -eq 0
check "a truncated tree: the run's log says the modes are unknown" grep -q '^gather: .*the file modes are unknown' "$c/err"
c=$(new_case); plain_pr "$c"
jq -n '{sha: "abc123", truncated: false, tree: [{path: "src/app.ts", mode: "100644"}, {path: "public/logo.png", mode: "120000"}, {path: "src/new.ts", mode: "100644"}]}' >"$c/tree.json"
STUB_CLAUDE=no run_flow "$c"
want_rc "a symlink among the files" "$c" 1
check "a symlink among the files: the comment names it" grep -qxF -- '- It adds or changes a symlink: `public/logo.png`.' <(comment_text "$c")
check "a symlink among the files: the state keeps the reason" jq -e '.tier == "owner" and ([.reasons[].detail] == ["adds or changes a symlink: public/logo.png"])' <(state_of "$c")

# needs-review holds a PR until the owner takes the label off. A label taken off by anything else starts
# no run, so the next run finds no label. It reads who took it off from GitHub's list of the PR's events.
held_events() { # held_events <case> <who took the label off>: the label was on, and is gone since
  plain_pr "$1"
  jq -n --arg a "$2" '[{id: 1, event: "labeled", label: {name: "needs-review"}, actor: {login: "someone"}},
                       {id: 2, event: "unlabeled", label: {name: "needs-review"}, actor: {login: $a}}]' >"$1/events.json"
}
c=$(new_case); held_events "$c" 'github-actions[bot]'
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=synchronize
want_rc "a label that vanished" "$c" 1
check "a label that vanished: the comment says so and how to release the PR" grep -qxF -- '- The `needs-review` label was taken off, but the gate did not see you do it. To release the PR, add the label and remove it again.' <(comment_text "$c")
check "a label that vanished: the PR waits for the owner" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"
check "a label that vanished: the verdict is a failure" verdict_is "$c" failure
check "a label that vanished: the new state says so" jq -e '.needs_review == true and .tier == "owner"' <(state_of "$c")
check "a label that vanished: the model was not asked" test "$(claude_calls "$c")" -eq 0
check "a label that vanished: the events were read" grep -qxF 'GET repos/o/r/issues/7/events?per_page=100' "$c/log"
c=$(new_case); held_events "$c" 'github-actions[bot]'
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=unlabeled GATE_EVENT_LABEL=needs-review GATE_EVENT_SENDER='github-actions[bot]'
want_rc "a label a workflow took off" "$c" 1
check "a label a workflow took off: still held" jq -e '.needs_review == true' <(state_of "$c")
# The owner's removal run, run again after the label went on again and a workflow took it off, releases nothing.
c=$(new_case); held_events "$c" 'github-actions[bot]'
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=unlabeled GATE_EVENT_LABEL=needs-review GATE_EVENT_SENDER=owner GATE_RUN_ATTEMPT=2
want_rc "the owner's removal, run again after a workflow's" "$c" 1
check "the owner's removal, run again after a workflow's: still held" jq -e '.needs_review == true' <(state_of "$c")
# The head moved back to a commit whose older state says nothing held.
c=$(new_case); held_events "$c" 'github-actions[bot]'
jq -n '{v: 2, pr: 7, base: "dev", head: "abc123", tier: "auto", signoff: "none", record: null, needs_review: false, reasons: []}' >"$c/state.json"
mkdir -p "$c/checks"
jq -n --arg n "$vname" --arg t "$(jq -c . "$c/state.json")" \
  '{total_count: 1, check_runs: [{id: 30, name: $n, status: "completed", conclusion: "success", app: {slug: "penguin-review-bot"}, output: {title: "t", summary: "s", text: $t}}]}' >"$c/checks/abc123.json"
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=synchronize
want_rc "a head moved back to an older state" "$c" 1
check "a head moved back to an older state: still held" jq -e '.needs_review == true and .tier == "owner"' <(state_of "$c")
# The label went on while a run was going, and a workflow took it off before the waiting run began.
c=$(new_case); held_events "$c" 'github-actions[bot]'
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=needs-review GATE_EVENT_SENDER=someone
want_rc "a label gone before its own run began" "$c" 1
check "a label gone before its own run began: held" jq -e '.needs_review == true' <(state_of "$c")
c=$(new_case); held_events "$c" owner
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=unlabeled GATE_EVENT_LABEL=needs-review GATE_EVENT_SENDER=owner
want_rc "a label the owner took off" "$c" 0
check "a label the owner took off: the PR can merge" verdict_is "$c" success
check "a label the owner took off: the state says so" jq -e '.needs_review == false and .tier == "auto"' <(state_of "$c")
check "a label the owner took off: the comment says it can merge" grep -q '^This PR can merge without your sign-off\.' <(comment_text "$c")
# Any later run sees the owner's removal too: it is in the list, not in one run's event.
c=$(new_case); held_events "$c" owner
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=synchronize
want_rc "a push after the owner took the label off" "$c" 0
c=$(new_case)
run_flow "$c"
want_rc "a PR with the label" "$c" 1
check "a PR with the label: the state says so" jq -e '.needs_review == true' <(state_of "$c")
# The events can't be read: the run stops, and the check it started is completed as a failure.
c=$(new_case); plain_pr "$c"
STUB_FAIL='GET repos/o/r/issues/7/events?per_page=100' STUB_CLAUDE=no run_flow "$c"
want_nonzero "the events can't be read" "$c"
check "the events can't be read: the verdict check is a failure" check_failed "$c"
check_not "the events can't be read: no label or comment written" wrote_pr "$c"

# The verdict check is started before the PR is read, so a run that can't read it still leaves a failure
# on the head and no older pass stands.
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c"
want_rc "a plain run" "$c" 0
check "the verdict check is started before the PR is read" bash -c '
  s=$(grep -n -m1 -x "POST repos/o/r/check-runs" "$1" | cut -d: -f1); r=$(grep -n -m1 -x "GET repos/o/r/pulls/7" "$1" | cut -d: -f1)
  [[ -n $s && -n $r ]] && (( s < r ))' _ "$c/log"
check "a plain run makes one check, under its base's name" test "$(ls "$c"/check.4[0-9].json | wc -l | tr -d ' ')" -eq 1
# The head carries a pass under the other base's name: the PR's base was changed, or an earlier PR left it.
c=$(new_case); plain_pr "$c"; mkdir -p "$c/checks"
jq -n '{total_count: 1, check_runs: [{id: 30, name: "risk-gate verdict (main)", status: "completed", conclusion: "success", app: {slug: "penguin-review-bot"}, output: {title: "t", summary: "s", text: null}}]}' >"$c/checks/abc123.json"
STUB_CLAUDE=no run_flow "$c"
want_rc "a run over a pass under the other name" "$c" 0
check "a pass under the other name: the run fails it" verdict_is "$c" failure 'risk-gate verdict (main)'
check "a pass under the other name: this base's verdict is still a success" verdict_is "$c" success
check "a pass under the other name: it is failed before the verdict is completed" bash -c '
  o=$(grep -n -x "POST repos/o/r/check-runs" "$1" | tail -n 1 | cut -d: -f1); v=$(grep -n -x "PATCH repos/o/r/check-runs/41" "$1" | tail -n 1 | cut -d: -f1)
  [[ -n $o && -n $v ]] && (( o < v ))' _ "$c/log"

# A comment that can't be written is an error, even after the labels were set.
c=$(new_case)
STUB_FAIL='POST repos/o/r/issues/7/comments' run_flow "$c"
want_rc "the comment can't be written" "$c" 2
check "the comment can't be written: the verdict check is completed as a failure" check_failed "$c"

# A missing REPO or PR is an error like any other.
c=$(new_case)
run_flow "$c" REPO= PR=
want_nonzero "REPO and PR missing" "$c"
check_not "REPO and PR missing: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"

# Copies of the folder with one step broken, to reach failures the stub gh can't cause.
broken() { # broken <case> <name> <script body>: copy the gate folder and replace one script
  local d=$1/gate-copy
  [[ -d $d ]] || cp -R "$GATE" "$d"
  if [[ $2 == gate-second || $2 == gate-different ]]; then
    mv "$d/gate" "$d/gate.real"
    if [[ $2 == gate-second ]]; then
      printf '%s\n' '#!/usr/bin/env bash' 'd=$(dirname "${BASH_SOURCE[0]}")' \
        '[[ ! -e $d/gate.called ]] || { echo "gate: broken on purpose, second call" >&2; exit 1; }' \
        ': >"$d/gate.called"' 'exec "$d/gate.real" "$@"' >"$d/gate"
    else
      printf '%s\n' '#!/usr/bin/env bash' 'd=$(dirname "${BASH_SOURCE[0]}")' \
        '[[ -e $d/gate.called ]] || { : >"$d/gate.called"; exec "$d/gate.real" "$@"; }' \
        '"$d/gate.real" "$@" | jq ".classify_paths = [\"other.ts\"]"' >"$d/gate"
    fi
  elif [[ $2 == gather-spy ]]; then
    # Keeps the answer that is added to the facts, so a test can read what finish decided.
    mv "$d/gather" "$d/gather.real"
    printf '%s\n' '#!/usr/bin/env bash' 'd=$(dirname "${BASH_SOURCE[0]}")' \
      '[[ ${1:-} != --with-classifier ]] || cp "$3" "$d/answer.seen"' 'exec "$d/gather.real" "$@"' >"$d/gather"
  elif [[ $2 == gather-classify ]]; then
    mv "$d/gather" "$d/gather.real"
    printf '%s\n' '#!/usr/bin/env bash' 'for a in "$@"; do [[ $a == --classify-input ]] && { echo "gather: broken on purpose" >&2; exit 1; }; done' \
      'exec "$(dirname "${BASH_SOURCE[0]}")/gather.real" "$@"' >"$d/gather"
  else
    printf '%s\n' '#!/usr/bin/env bash' "$3" >"$d/$2"
  fi
  chmod +x "$d"/*
}
c=$(new_case); broken "$c" gate 'echo "gate: broken on purpose" >&2; exit 1'
flow_script=$c/gate-copy/run run_flow "$c"
want_nonzero "enforce, gate fails" "$c"
check_not "enforce, gate fails: apply was not called, no label or comment written" wrote_pr "$c"
check "enforce, gate fails: the verdict check is completed as a failure" check_failed "$c"
check "enforce, gate fails: the check's title says the gate could not finish" jq -e '.output.title == "The gate could not finish" and (.output | has("text") | not)' "$c/check.41.json"
check "enforce, gate fails: the check's text says that a rerun is no sign-off" jq -e '.output.summary | contains("A rerun is no sign-off")' "$c/check.41.json"
c=$(new_case); plain_pr "$c"; broken "$c" gather-classify
flow_script=$c/gate-copy/run STUB_CLAUDE=no run_flow "$c"
want_nonzero "enforce, the classifier input fails" "$c"
check_not "enforce, the classifier input fails: no label or comment written" wrote_pr "$c"
check "enforce, the classifier input fails: the verdict check is completed as a failure" check_failed "$c"
check "enforce, the classifier input fails: the model was not called" test "$(claude_calls "$c")" -eq 0
c=$(new_case); plain_pr "$c"; broken "$c" classify 'exit 7'
flow_script=$c/gate-copy/run run_flow "$c"
want_rc "enforce, classify itself crashes" "$c" 1
check "enforce, classify itself crashes: the PR is flagged, with the error" grep -qF 'The classifier gave no usable answer, so the gate treats the change as sensitive' <(comment_text "$c")
check "enforce, classify itself crashes: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"

# The second gate pass fails, or asks about other files than the model saw: the run stops.
for mode in gate-second gate-different; do
  c=$(new_case); plain_pr "$c"; broken "$c" $mode
  flow_script=$c/gate-copy/run STUB_CLAUDE=no run_flow "$c"
  want_nonzero "enforce, $mode" "$c"
  check_not "enforce, $mode: apply was not called, no label or comment written" wrote_pr "$c"
  check "enforce, $mode: the verdict check is completed as a failure" check_failed "$c"
  check "enforce, $mode: the model was asked once" test "$(claude_calls "$c")" -eq 1
  [[ $mode != gate-different ]] || check "enforce, $mode: the error says why" grep -q 'different files' "$c/err"
done

# One snapshot: the PR is pushed to while the model runs. The outcome is for the head and files
# that were read first, and the state has that head.
c=$(new_case); plain_pr "$c"
mkdir "$c/swap"
jq '.head.sha = "newhead9" | .changed_files = 4' "$c/pr.json" >"$c/swap/pr.json"
jq '. + [{filename: ".github/workflows/x.yml", status: "added", additions: 5, deletions: 0, changes: 5, sha: "b9"}]' "$c/files.json" >"$c/swap/files.json"
STUB_CLAUDE=swap run_flow "$c"
want_rc "enforce, a push while the model runs" "$c" 0
check "snapshot: the files were read once" test "$(grep -cx 'GET repos/o/r/pulls/7/files' "$c/log")" -eq 1
check "snapshot: the PR was read twice" test "$(grep -cx 'GET repos/o/r/pulls/7' "$c/log")" -eq 2
check "snapshot: the swap did happen" jq -e '.head.sha == "newhead9"' "$c/pr.json"
check "snapshot: the state has the head that was judged" jq -e '.head == "abc123"' <(state_of "$c")
check "snapshot: the checks are on the head that was judged" bash -c 'for f in "$1"/check.*.json; do jq -e "(.head_sha // \"abc123\") == \"abc123\"" "$f" >/dev/null || exit 1; done' _ "$c"
check_not "snapshot: the comment knows nothing of the new file" grep -q 'x.yml' <(comment_text "$c")
check "snapshot: the model saw only the original three files" test "$(count_blocks "$c/claude.in")" -eq 3
check_not "snapshot: the model never saw the new file" grep -q 'x.yml' "$c/claude.in"
check_not "snapshot: nothing was flagged for the new file" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"

# The head moves between gather's two reads of the PR, or isn't the head the run started with.
c=$(new_case); plain_pr "$c"
jq '.head.sha = "def456"' "$c/pr.json" >"$c/pr.second.json"
STUB_CLAUDE=no run_flow "$c"
want_nonzero "enforce, the head moves between the two PR reads" "$c"
check "enforce, the head moves: the verdict check is a failure" check_failed "$c"
check_not "enforce, the head moves: no label or comment written" wrote_pr "$c"
check "enforce, the head moves: the model is not called" test "$(claude_calls "$c")" -eq 0
check "enforce, the head moves: the error says why" grep -q 'changed while it was being read' "$c/err"
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c" PR_HEAD_SHA=def456
want_nonzero "enforce, PR_HEAD_SHA differs from the API's head" "$c"
check "enforce, PR_HEAD_SHA differs: the check on the event's head is a failure" check_failed "$c"
check "enforce, PR_HEAD_SHA differs: the check was started on the event's head" jq -e '.head_sha == "def456"' "$c/body.POST.repos_o_r_check-runs"
check_not "enforce, PR_HEAD_SHA differs: no label or comment written" wrote_pr "$c"
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c" PR_HEAD_SHA=zzz9
want_nonzero "enforce, a PR_HEAD_SHA that is no sha" "$c"
check_not "enforce, a PR_HEAD_SHA that is no sha: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
check "enforce, PR_HEAD_SHA differs: the model is not called" test "$(claude_calls "$c")" -eq 0
# A closed or merged PR stops the run at once: red, nothing read after the PR, no model, nothing written.
for st in closed merged; do
  c=$(new_case); plain_pr "$c"
  if [[ $st == merged ]]; then f='.state = "closed" | .merged = true'; else f='.state = "closed"'; fi
  jq "$f" "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
  STUB_CLAUDE=no run_flow "$c" GATE_EVENT_STATE=closed
  want_nonzero "a $st PR" "$c"
  check "a $st PR: the log has the plain line" grep -qF 'PR #7 is closed. The gate judges open PRs only.' "$c/err"
  check_not "a $st PR: the file list is not read" grep -q 'pulls/7/files' "$c/log"
  check_not "a $st PR: the classifier is not asked" grep -qx 'classify=true' "$c/gh_output"
  check "a $st PR: prepare told the workflow classify=false" grep -qx 'classify=false' "$c/gh_output"
  check_not "a $st PR: no POST, PATCH or DELETE" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
  check "a $st PR: the model is not called" test "$(claude_calls "$c")" -eq 0
done
# A PR closed after the event that started the run: the check the run started is completed as a failure.
c=$(new_case); plain_pr "$c"
jq '.state = "closed"' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_STATE=open
want_nonzero "a PR closed since its event" "$c"
check "a PR closed since its event: the check is a failure" check_failed "$c"
check_not "a PR closed since its event: no label or comment written" wrote_pr "$c"
# The PR's base is not the one the event named: it was retargeted, and the retarget's run judges it.
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_BASE=main
want_nonzero "enforce, the PR's base is not the event's" "$c"
check_not "enforce, the PR's base is not the event's: no comment, no label change" wrote_pr "$c"
check "enforce, the PR's base is not the event's: the check under the event's base is a failure" check_failed "$c"
check "enforce, the PR's base is not the event's: that check has the event's base in its name" jq -e '.name == "risk-gate verdict (main)"' "$c/body.POST.repos_o_r_check-runs"
check "enforce, the PR's base is not the event's: the model is not called" test "$(claude_calls "$c")" -eq 0
check "enforce, the PR's base is not the event's: the error names both" grep -q "the PR's base is dev, not the main this run started for" "$c/err"
# In a workflow run (GITHUB_ACTIONS=true) the event's base must be given. Outside one, a caller may leave it out.
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c" GITHUB_ACTIONS=true GATE_EVENT_BASE=
want_nonzero "enforce, a workflow run with no GATE_EVENT_BASE" "$c"
check_not "enforce, a workflow run with no GATE_EVENT_BASE: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
check "enforce, a workflow run with no GATE_EVENT_BASE: the error says so" grep -q 'GATE_EVENT_BASE is not set' "$c/err"
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_BASE=
want_rc "outside a workflow run, no GATE_EVENT_BASE" "$c" 0
# Enforce: auto passes, a flagged PR waits, and the classifier decides the rest.
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c"
want_rc "enforce auto" "$c" 0
check "enforce auto: says it can merge without your sign-off" grep -q '^This PR can merge without your sign-off\.' <(comment_text "$c")
check_not "enforce auto: no label is added" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"

c=$(new_case)
run_flow "$c"
want_rc "enforce flagged without sign-off" "$c" 1
check "enforce flagged: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
check "enforce flagged: the model is not called" test "$(claude_calls "$c")" -eq 0
check "enforce flagged: the comment tells the owner how to sign off" grep -qF 'To sign off, type `/signoff-agent-pr 7` in Claude Code, or add the `approved` label on GitHub.' <(comment_text "$c")
check "enforce flagged: the comment says the PR waits for the sign-off" grep -q '^This PR waits for your sign-off\.' <(comment_text "$c")

# The stand-in for the action runs the fake claude. A call that gives no structured output ends the
# step in failure, and an answer the gate can't use ends in an error answer, so both are flagged.
# (A call that runs too long is the step's timeout-minutes now; the local call's own watchdog is tested above.)
for a in no yes unsure maybe garbage nostruct iserror exit1; do
  c=$(new_case); plain_pr "$c"
  STUB_CLAUDE=$a run_flow "$c"
  if [[ $a == no ]]; then
    want_rc "enforce, classifier $a" "$c" 0
    check_not "enforce, classifier $a: nothing flagged" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"
  else
    want_rc "enforce, classifier $a" "$c" 1
    check "enforce, classifier $a: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
    want_code=classifier-failed; [[ $a == yes ]] && want_code=sensitive
    want_text='The classifier gave no usable answer, so the gate treats the change as sensitive'; [[ $a == yes ]] && want_text='The classifier judged the change sensitive.'
    check "enforce, classifier $a: the comment says $want_code" grep -qF "$want_text" <(comment_text "$c")
    [[ $a != yes ]] || check "enforce, classifier $a: the comment quotes the reason" has_reason "$c" "$want_text" "stub says yes."
    check "enforce, classifier $a: the state has $want_code" jq -e --arg w "$want_code" '[.reasons[].code] == [$w]' <(state_of "$c")
    check "enforce, classifier $a: the verdict is a failure" verdict_is "$c" failure
  fi
  check "enforce, classifier $a: the model was called once" test "$(claude_calls "$c")" -eq 1
done
# The second question. A lasting decision holds the PR by itself, with its own sentence and its own code.
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=lasting run_flow "$c"
want_rc "enforce, classifier lasting" "$c" 1
check "enforce, classifier lasting: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
check "enforce, classifier lasting: the comment says so and quotes the reason" has_reason "$c" "The classifier found a lasting decision in the change." "stub says lasting."
check_not "enforce, classifier lasting: the comment does not call the change sensitive" grep -qF 'sensitive' <(comment_text "$c")
check "enforce, classifier lasting: the state has lasting-decision" jq -e '[.reasons[].code] == ["lasting-decision"]' <(state_of "$c")
check "enforce, classifier lasting: the verdict is a failure" verdict_is "$c" failure
check "enforce, classifier lasting: the model was called once" test "$(claude_calls "$c")" -eq 1

# A diff over 200,000 characters is never sent: flagged, model not called.
c=$(new_case); plain_pr "$c"
jq '.changed_files = 1' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{filename: "src/app.ts", contents_url: "https://api.github.com/repos/o/r/contents/src/app.ts?ref=abc123", status: "modified", additions: 1, deletions: 0, sha: "b1", patch: ("x" * 200100)}]' >"$c/files.json"
STUB_CLAUDE=no run_flow "$c"
want_rc "enforce, the input is too large" "$c" 1
check "enforce, too large: the model is not called" test "$(claude_calls "$c")" -eq 0
check "enforce, too large: flagged as a classifier failure" has_reason "$c" "The classifier gave no usable answer, so the gate treats the change as sensitive." "diff too large to classify."
check_not "has_reason matches the whole quoted line, not its start" has_reason "$c" "The classifier gave no usable answer, so the gate treats the change as sensitive." "diff too large"
check "enforce, too large: the state has the code" jq -e '[.reasons[].code] == ["classifier-failed"]' <(state_of "$c")
check "enforce, too large: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
# Enforce, gather fails: non-zero, and apply never runs.
for call in 'GET repos/o/r/pulls/7' 'GET repos/o/r/pulls/7/files' 'GET repos/o/r/pulls/7/commits?per_page=100' 'GET repos/o/r/pulls?state=open'; do
  c=$(new_case); plain_pr "$c"
  STUB_FAIL=$call run_flow "$c"
  want_nonzero "enforce, gather fails on $call" "$c"
  check "enforce, gather fails on $call: the verdict check is a failure" check_failed "$c"
  check_not "enforce, gather fails on $call: no label or comment written" wrote_pr "$c"
  check "enforce, gather fails on $call: the model is not called" test "$(claude_calls "$c")" -eq 0
  check "enforce, gather fails on $call: the error is on stderr" grep -q 'gather failed' "$c/err"
done

# With a sign-off on record, only the files that changed since go to the model.
# seed_state <case>: the head carries the app's verdict check, with <case>/state.json as its text.
seed_state() {
  mkdir -p "$1/checks"
  jq -n --arg n "$vname" --arg t "$(jq -c . "$1/state.json")" \
    '{total_count: 1, check_runs: [{id: 30, name: $n, status: "completed", conclusion: "success", app: {slug: "penguin-review-bot"}, output: {title: "t", summary: "s", text: $t}}]}' >"$1/checks/abc123.json"
}
sign_record() { # sign_record <case>: a record that matches two of the three files
  jq -n '{v: 2, pr: 7, base: "dev", head: "abc123", tier: "owner", reasons: [], signoff: "fresh", needs_review: false,
          record: {files: {"src/app.ts": "b1 modified -", "public/logo.png": "b2 added -", "src/new.ts": "zz renamed src/old.ts"}, reasons: []}}' >"$1/state.json"
  seed_state "$1"
  jq '.labels = [{name: "approved"}]' "$1/pr.json" >"$1/pr2.json" && mv "$1/pr2.json" "$1/pr.json"
  jq -n '[{name: "approved"}]' >"$1/labels.json"
}
c=$(new_case); sign_record "$c"
STUB_CLAUDE=no run_flow "$c"
want_rc "enforce, sign-off stands, the changed file is fine" "$c" 0
check "sign-off: the model was asked about one file" test "$(count_blocks "$c/claude.in")" -eq 1
check "sign-off: and it is the changed one" grep -qx '### renamed src/new.ts' "$c/claude.in"
check_not "sign-off: not the unchanged ones" grep -q 'src/app.ts' "$c/claude.in"
check "sign-off: the earlier sign-off stands" grep -qxF 'Your earlier sign-off still stands, but nothing here needs it.' <(comment_text "$c")
check "sign-off: the record is carried into the new state" jq -e '.signoff == "stands" and (.record.files | has("src/app.ts"))' <(state_of "$c")
# The approved label counts only when the owner put it on. A record that matches is not enough: the owner
# may have taken the sign-off back, and a workflow's token can put the label on again.
approved_events() { # approved_events <case> <who put the label on last>
  jq -n --arg a "$2" '[{id: 1, event: "labeled", label: {name: "approved"}, actor: {login: "owner"}},
                       {id: 2, event: "unlabeled", label: {name: "approved"}, actor: {login: "owner"}},
                       {id: 3, event: "labeled", label: {name: "approved"}, actor: {login: $a}}]' >"$1/events.json"
}
c=$(new_case); sign_record "$c"; approved_events "$c" 'github-actions[bot]'
STUB_CLAUDE=no run_flow "$c"
want_rc "an approved label a workflow put back" "$c" 0
check "an approved label a workflow put back: the label is removed" grep -qx 'DELETE repos/o/r/issues/7/labels/approved' "$c/log"
check "an approved label a workflow put back: the comment says it did not count" grep -qxF 'The `approved` label did not count as a sign-off, and the gate removed it.' <(comment_text "$c")
check "an approved label a workflow put back: the state keeps no record" jq -e '.signoff == "dropped" and .record == null' <(state_of "$c")
c=$(new_case); sign_record "$c"; approved_events "$c" owner
STUB_CLAUDE=no run_flow "$c"
want_rc "an approved label the owner put back" "$c" 0
check "an approved label the owner put back: the sign-off stands" jq -e '.signoff == "stands"' <(state_of "$c")
# A re-run of the owner's sign-off run is not a new sign-off.
c=$(new_case)
jq '.labels = [{name: "approved"}]' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{name: "approved"}]' >"$c/labels.json"
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=approved GATE_EVENT_SENDER=owner GATE_RUN_ATTEMPT=1
check "the owner's sign-off, first attempt: a fresh sign-off" jq -e '.signoff == "fresh" and .record != null' <(state_of "$c")
c=$(new_case)
jq '.labels = [{name: "approved"}]' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{name: "approved"}]' >"$c/labels.json"
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=approved GATE_EVENT_SENDER=owner GATE_RUN_ATTEMPT=2
check "the owner's sign-off run, run again: no sign-off" jq -e '.signoff == "dropped" and .record == null' <(state_of "$c")
check "the owner's sign-off run, run again: the label is removed" grep -qx 'DELETE repos/o/r/issues/7/labels/approved' "$c/log"

# The head has no verdict yet (a push): the record is on the event's before commit, and the run says so.
c=$(new_case); sign_record "$c"; mv "$c/checks/abc123.json" "$c/checks/bbb222.json"
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_BEFORE=bbb222
want_rc "enforce, the sign-off is on the earlier head" "$c" 0
check "earlier head: the model was asked about the one changed file" test "$(count_blocks "$c/claude.in")" -eq 1
check "earlier head: the earlier sign-off stands" grep -qxF 'Your earlier sign-off still stands, but nothing here needs it.' <(comment_text "$c")
check "earlier head: the run's log says where the state was found" grep -q 'earlier state found on bbb222' "$c/err"
check "earlier head: the new state is on the head" jq -e '.head == "abc123" and .signoff == "stands"' <(state_of "$c")
c=$(new_case); sign_record "$c"; mv "$c/checks/abc123.json" "$c/checks/bbb222.json"
STUB_CLAUDE=no run_flow "$c"
want_rc "enforce, the sign-off is on a commit the run was not told of" "$c" 0
check "earlier head, not named: the label did not count" grep -qxF 'The `approved` label did not count as a sign-off, and the gate removed it.' <(comment_text "$c")
# The head's check runs can't be listed: the check can't be started, and nothing is written.
c=$(new_case); plain_pr "$c"
STUB_FAIL='GET repos/o/r/commits/abc123/check-runs?check_name=risk-gate%20verdict%20%28dev%29&filter=all&per_page=100' STUB_CLAUDE=no run_flow "$c"
want_rc "enforce, the head's check runs can't be listed" "$c" 2
check_not "the head's check runs can't be listed: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
check "the head's check runs can't be listed: the error says so" grep -q "can't start the verdict check" "$c/err"
# The verdict check can't be started: the run stops before the model, with nothing written.
c=$(new_case); plain_pr "$c"
STUB_FAIL='POST repos/o/r/check-runs' STUB_CLAUDE=no run_flow "$c"
want_rc "enforce, the verdict check can't be started" "$c" 2
check "the check can't be started: the model is not called" test "$(claude_calls "$c")" -eq 0
check_not "the check can't be started: no label or comment written" wrote_pr "$c"
check "the check can't be started: prepare told the workflow classify=false" grep -qx 'classify=false' "$c/gh_output"
c=$(new_case); sign_record "$c"
STUB_CLAUDE=yes run_flow "$c"
want_rc "enforce, sign-off dropped by the classifier" "$c" 1
check "sign-off dropped: approved is removed" grep -qx 'DELETE repos/o/r/issues/7/labels/approved' "$c/log"
check "sign-off dropped: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
# A signed file that left the PR drops the sign-off: the whole PR goes to the model, as with no sign-off.
sign_record_gone() { sign_record "$1"; jq '.record.files["src/gone.ts"] = "g1 modified -"' "$1/state.json" >"$1/s2.json" && mv "$1/s2.json" "$1/state.json"
  seed_state "$1"; }
c=$(new_case); sign_record_gone "$c"
STUB_CLAUDE=no run_flow "$c"
want_rc "enforce, a signed file left the PR, the rest is fine" "$c" 0
check "file left: the model was asked about the whole PR" test "$(count_blocks "$c/claude.in")" -eq 3
check "file left: approved is removed" grep -qx 'DELETE repos/o/r/issues/7/labels/approved' "$c/log"
check "file left: the label did not count" grep -qxF 'The `approved` label did not count as a sign-off, and the gate removed it.' <(comment_text "$c")
check "file left: the state has no record" jq -e '.signoff == "dropped" and .record == null' <(state_of "$c")
c=$(new_case); sign_record_gone "$c"
STUB_CLAUDE=yes run_flow "$c"
want_rc "enforce, a signed file left the PR, the classifier flags the rest" "$c" 1
check "file left, flagged: approved is removed" grep -qx 'DELETE repos/o/r/issues/7/labels/approved' "$c/log"
check "file left, flagged: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
check "file left, flagged: the comment names the file" grep -qF 'Your sign-off was dropped because these files left the PR after you signed off: `src/gone.ts`.' <(comment_text "$c")

# Another base, or another open PR with the same head: blocked, no model call, and no sign-off clears it.
c=$(new_case); plain_pr "$c"
jq '.base.ref = "agent/chore/base"' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_BASE=agent/chore/base
want_rc "enforce, another base" "$c" 1
check "another base: the state says other-base, blocked" jq -e '.tier == "blocked" and [.reasons[].code] == ["other-base"] and .base == "agent/chore/base"' <(state_of "$c")
check "another base: the verdict under the dev name is a failure" verdict_is "$c" failure
check "another base: nothing is written under the default branch's name" test -z "$(check_file "$c" 'risk-gate verdict (main)')"
check "another base: the comment names the base" grep -qxF -- '- It targets `agent/chore/base`. The gate passes only PRs into `dev` or the default branch.' <(comment_text "$c")
check "another base: the model is not called" test "$(claude_calls "$c")" -eq 0
check_not "another base: awaiting-owner is not added" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"
check "another base: risk-paths are read from that base" grep -qx 'GET repos/o/r/contents/.github/risk-paths?ref=agent%2Fchore%2Fbase' "$c/log"
c=$(new_case); sign_record "$c"
jq '.base.ref = "agent/chore/base"' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=approved GATE_EVENT_SENDER=owner GATE_EVENT_BASE=agent/chore/base
want_rc "enforce, another base, signed off with a record and the owner's label" "$c" 1
check "another base, signed off: the sign-off is dropped" grep -qx 'DELETE repos/o/r/issues/7/labels/approved' "$c/log"
c=$(new_case); plain_pr "$c"
jq '. + [{number: 12, head: {sha: "abc123"}, base: {ref: "agent/chore/base"}}]' "$c/open-pulls.json" >"$c/op2.json" && mv "$c/op2.json" "$c/open-pulls.json"
STUB_CLAUDE=no run_flow "$c"
want_rc "enforce, a shared head" "$c" 1
check "shared head: the state says shared-head, blocked" jq -e '.tier == "blocked" and [.reasons[].code] == ["shared-head"]' <(state_of "$c")
check "shared head: the comment names the other PR" grep -qF 'PR `#12` has the same head commit.' <(comment_text "$c")
check "shared head: the model is not called" test "$(claude_calls "$c")" -eq 0
check_not "shared head: awaiting-owner is not added" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"
c=$(new_case); plain_pr "$c"
jq '.labels = [{name: "approved"}]' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{name: "approved"}]' >"$c/labels.json"
jq '. + [{number: 12, head: {sha: "abc123"}, base: {ref: "agent/chore/base"}}]' "$c/open-pulls.json" >"$c/op2.json" && mv "$c/op2.json" "$c/open-pulls.json"
STUB_CLAUDE=no run_flow "$c" GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=approved GATE_EVENT_SENDER=owner
want_rc "enforce, a shared head, the owner signs off" "$c" 1
check "shared head, signed off: the state is blocked with no record" jq -e '.tier == "blocked" and .record == null' <(state_of "$c")

# Both passes see the same event: a fresh sign-off by the owner survives the second pass.
c=$(new_case); plain_pr "$c"
jq '.labels = [{name: "approved"}]' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{name: "approved"}]' >"$c/labels.json"
STUB_CLAUDE=yes run_flow "$c" GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=approved GATE_EVENT_SENDER=owner
want_rc "enforce, the owner signs off a sensitive change" "$c" 0
check "fresh sign-off: the record is kept in the state" jq -e '.v == 2 and .signoff == "fresh" and .record.reasons == ["sensitive"]' <(state_of "$c")
check "fresh sign-off: the verdict is a success" verdict_is "$c" success
check_not "fresh sign-off: the comment holds no record" grep -q 'b1 modified' <(comment_text "$c")
check "fresh sign-off: the model was asked once" test "$(claude_calls "$c")" -eq 1
c=$(new_case); plain_pr "$c"
jq '.labels = [{name: "approved"}]' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{name: "approved"}]' >"$c/labels.json"
STUB_CLAUDE=yes run_flow "$c" GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=approved GATE_EVENT_SENDER=someone-else
want_rc "enforce, someone else adds the approved label" "$c" 1
check "not the owner: the sign-off is dropped" grep -qF 'Your sign-off was dropped because the gate could not record the `approved` label as your sign-off.' <(comment_text "$c")
check "not the owner: the PR waits for a new sign-off" grep -q '^This PR waits for a new sign-off, because your earlier one no longer covers it\.' <(comment_text "$c")

# --- the split: run prepare, the classifier step, run finish.
noanswer="the classifier gave no usable answer"
nolog="the classifier's log did not show a run with no tools"
nostep="the classifier step did not succeed"
# seen_flow <name> <fixed reason> [VAR=value ...]: an unflagged PR, with a copy of the
# gate folder that keeps the answer finish added to the facts. Every call must end flagged as a classifier
# failure, with that answer: an error and the fixed reason, and nothing the model said anywhere.
# ACT_* variables in front of the call set what the classifier step gave finish.
seen_flow() {
  local name=$1 reason=$2; shift 2
  c=$(new_case); plain_pr "$c"; broken "$c" gather-spy
  flow_script=$c/gate-copy/run run_flow "$c" "$@"
  want_rc "enforce, $name" "$c" 1
  check "enforce, $name: the answer is an error with the fixed reason" jq -e --arg r "$reason" '. == {answer: "error", reason: $r}' "$c/gate-copy/answer.seen"
  check "enforce, $name: flagged as a classifier failure" has_reason "$c" "The classifier gave no usable answer, so the gate treats the change as sensitive." "$reason."
  check "enforce, $name: the state has the code" jq -e '[.reasons[].code] == ["classifier-failed"]' <(state_of "$c")
  check "enforce, $name: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
  check_not "enforce, $name: nothing the model said is in an output" grep -rqF LEAKME "$c/out" "$c/err" "$c/gate-copy/answer.seen"
}
good_out='{"answer":"no","lasting":"no","reason":"LEAKME"}'
# The step ended any way but success: whatever it printed is ignored.
ACT_OUTCOME=failure ACT_OUTPUT=$good_out seen_flow "step outcome failure" "$nostep"
ACT_OUTCOME=cancelled ACT_OUTPUT=$good_out seen_flow "step outcome cancelled" "$nostep"
ACT_OUTCOME=skipped ACT_OUTPUT=$good_out seen_flow "step outcome skipped while the classifier was needed" "$nostep"
ACT_OUTCOME= ACT_OUTPUT=$good_out seen_flow "step outcome empty" "$nostep"
ACT_OUTCOME=Success ACT_OUTPUT=$good_out seen_flow "step outcome Success is not success" "$nostep"
ACT_OUTCOME='success ' ACT_OUTPUT=$good_out seen_flow "step outcome 'success ' is not success" "$nostep"
# The step succeeded, but what it gave is not one usable answer.
ACT_OUTCOME=success ACT_OUTPUT= seen_flow "success, empty output" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='{"answer":"no","lasting":"no","reason":"LEAKME"} {"answer":"no","lasting":"no","reason":"LEAKME"}' seen_flow "success, two JSON documents" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='{"answer":"no","lasting":"no","reason":"LEAKME"} junk' seen_flow "success, an answer then junk" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='{"answer":"maybe","lasting":"no","reason":"LEAKME"}' seen_flow "success, an answer outside the three" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='{"answer":"No","lasting":"no","reason":"LEAKME"}' seen_flow "success, an answer in the wrong case" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='{"answer":"no","lasting":"no","reason":["LEAKME"]}' seen_flow "success, a reason that is not a string" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='{"answer":"no","lasting":"no"}' seen_flow "success, no reason" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='{"answer":"no","reason":"LEAKME"}' seen_flow "success, no lasting answer" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='{"answer":"no","lasting":"maybe","reason":"LEAKME"}' seen_flow "success, a lasting answer outside the three" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='{"answer":"no","lasting":["LEAKME"],"reason":"r"}' seen_flow "success, a lasting answer that is not a string" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='["LEAKME"]' seen_flow "success, a list" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='"LEAKME"' seen_flow "success, a string" "$noanswer"
ACT_OUTCOME=success ACT_OUTPUT='LEAKME is not json' seen_flow "success, text that is not JSON" "$noanswer"
# The output is fine, but the log doesn't show a run with no tools.
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=missing seen_flow "success, the log is missing" "$nolog"
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=empty seen_flow "success, no log path" "$nolog"
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=notjson seen_flow "success, the log is not JSON" "$nolog"
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=notarray seen_flow "success, the log is not a list" "$nolog"
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=noinit seen_flow "success, the log has no init message" "$nolog"
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=twoinit seen_flow "success, the log has two init messages" "$nolog"
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=tool seen_flow "success, a tool besides StructuredOutput" "$nolog"
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=tools-gone seen_flow "success, the init message has no tools list" "$nolog"
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=mcp seen_flow "success, an MCP server is listed" "$nolog"
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=mcp-false seen_flow "success, mcp_servers is false" "$nolog"
ACT_OUTCOME=success ACT_OUTPUT=$good_out ACT_LOG=mcp-zero seen_flow "success, mcp_servers is 0" "$nolog"
# The stand-in's own failures, with the fake claude: no structured output, an error result, bad JSON, a failed call.
for a in garbage nostruct iserror exit1 twodocs junk; do
  STUB_CLAUDE=$a seen_flow "the fake model's mode $a" "$nostep"
done
STUB_CLAUDE=maybe seen_flow "the fake model's mode maybe" "$noanswer"
# The log test above is common.jq's ran_without_tools, which the digest uses too.
check "run judges the log with common.jq's ran_without_tools" grep -qF "include \"common\"; ran_without_tools" "$run"
check "common.jq defines ran_without_tools" grep -qx 'def ran_without_tools:' "$GATE/common.jq"

# A usable answer, from a log that shows no tools or only StructuredOutput, is used as it is.
good_run() { # good_run <name> <answer> <log kind> <enforce rc>
  c=$(new_case); plain_pr "$c"; broken "$c" gather-spy
  flow_script=$c/gate-copy/run ACT_OUTCOME=success ACT_OUTPUT="{\"answer\":\"$2\",\"lasting\":\"no\",\"reason\":\"because\",\"extra\":1}" ACT_LOG=$3 \
    run_flow "$c"
  want_rc "enforce, answer $2, log $3" "$c" "$4"
  check "enforce, answer $2, log $3: the answer is the model's, without the extra key" jq -e --arg a "$2" '. == {answer: $a, lasting: "no", reason: "because"}' "$c/gate-copy/answer.seen"
  if [[ $2 == no ]]; then
    check "enforce, answer $2, log $3: auto, nothing flagged" grep -q '^This PR can merge without your sign-off\.' <(comment_text "$c")
    check_not "enforce, answer $2, log $3: no label is added" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"
  else
    # The rules flag a "yes" as sensitive and an "unsure" as a classifier failure. Either way the PR waits.
    want_code=sensitive; [[ $2 == unsure ]] && want_code=classifier-failed
    check "enforce, answer $2, log $3: flagged as $want_code" jq -e --arg w "$want_code" '[.reasons[].code] == [$w]' <(state_of "$c")
    if [[ $2 == yes ]]; then
      check "enforce, answer $2, log $3: the comment shows the model's reason as plain text" has_reason "$c" "The classifier judged the change sensitive." "because."
    else
      check "enforce, answer $2, log $3: the comment says the classifier gave no usable answer" has_reason "$c" "The classifier gave no usable answer, so the gate treats the change as sensitive." "because."
    fi
    check "enforce, answer $2, log $3: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
  fi
}
for kind in good tools-empty no-mcp-key mcp-null; do
  good_run x no "$kind" 0
  good_run x yes "$kind" 1
  good_run x unsure "$kind" 1
done

# The step is skipped, or its output is ignored, whenever prepare did not ask for it. A "no" in the
# environment anyway changes nothing.
ignored_no='{"answer":"no","lasting":"no","reason":"LEAKME"}'
# A PR a fixed rule already flagged: the classifier is not needed.
c=$(new_case)
ACT_OUTCOME=success ACT_OUTPUT=$ignored_no ACT_LOG=good run_flow "$c"
want_rc "enforce, no classifier needed, a stray answer in the environment" "$c" 1
check "no classifier needed: prepare said classify=false" grep -qx 'classify=false' "$c/gh_output"
check_not "no classifier needed: no flags were handed out" grep -q '^claude_args=' "$c/gh_output"
check_not "no classifier needed: the action stand-in did not run" test -e "$c/action.ran"
check "no classifier needed: the PR is flagged as before" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
check_not "no classifier needed: the comment has no classifier reason" grep -q 'classifier' <(comment_text "$c")
# The same, with no fixed rule flagging, but a diff too large to send.
big_pr() {
  plain_pr "$1"
  jq '.changed_files = 1' "$1/pr.json" >"$1/pr2.json" && mv "$1/pr2.json" "$1/pr.json"
  jq -n '[{filename: "src/app.ts", contents_url: "https://api.github.com/repos/o/r/contents/src/app.ts?ref=abc123", status: "modified", additions: 1, deletions: 0, sha: "b1", patch: ("x" * 200100)}]' >"$1/files.json"
}
c=$(new_case); big_pr "$c"; broken "$c" gather-spy
flow_script=$c/gate-copy/run ACT_OUTCOME=success ACT_OUTPUT=$ignored_no ACT_LOG=good run_flow "$c"
want_rc "enforce, too large, a stray answer in the environment" "$c" 1
check "enforce, too large: prepare said classify=false" grep -qx 'classify=false' "$c/gh_output"
check_not "enforce, too large: the action stand-in did not run" test -e "$c/action.ran"
check "enforce, too large: the stored answer is the fixed error" jq -e '. == {answer: "error", reason: "diff too large to classify"}' "$c/gate-copy/answer.seen"
check "enforce, too large: flagged as a classifier failure" has_reason "$c" "The classifier gave no usable answer, so the gate treats the change as sensitive." "diff too large to classify."
check_not "enforce, too large: the model's text is nowhere" grep -rqF LEAKME "$c/out" "$c/err" "$c/gate-copy/answer.seen"
# An unusable model name: the same.
for model in 'a b' '-p' 'a;b' ''; do
  c=$(new_case); plain_pr "$c"; broken "$c" gather-spy
  flow_script=$c/gate-copy/run ACT_OUTCOME=success ACT_OUTPUT=$ignored_no ACT_LOG=good run_flow "$c" AGENT_GATE_MODEL="$model"
  want_rc "enforce, model '$model'" "$c" 1
  check "enforce, model '$model': prepare said classify=false" grep -qx 'classify=false' "$c/gh_output"
  check_not "enforce, model '$model': the action stand-in did not run" test -e "$c/action.ran"
  check_not "enforce, model '$model': the model was never called" test -e "$c/claude.calls"
  check "enforce, model '$model': the stored answer is the fixed error" jq -e '. == {answer: "error", reason: "the model name is not usable"}' "$c/gate-copy/answer.seen"
  check "enforce, model '$model': flagged as a classifier failure" has_reason "$c" "The classifier gave no usable answer, so the gate treats the change as sensitive." "the model name is not usable."
done

# What prepare leaves for the classifier step and for finish.
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c" AGENT_GATE_MODEL=claude-sonnet-5-5
want_rc "enforce, a normal run through both halves" "$c" 0
check "prepare: exactly two outputs" test "$(wc -l <"$c/gh_output" | tr -d ' ')" -eq 2
check "prepare: classify=true is the first" test "$(sed -n 1p "$c/gh_output")" = 'classify=true'
check "prepare: claude_args is one line and starts with the model" grep -q '^claude_args=--model claude-sonnet-5-5 ' "$c/gh_output"
check "prepare: claude_args leaves one tool" grep -q '^claude_args=.* --tools StructuredOutput ' "$c/gh_output"
check "prepare: claude_args has a strict MCP config" grep -q '^claude_args=.* --strict-mcp-config ' "$c/gh_output"
check "prepare: claude_args reads project settings only" grep -q '^claude_args=.* --setting-sources project ' "$c/gh_output"
check "prepare: claude_args holds the compact schema between single quotes" bash -c '
  [[ $(sed -n "s/^claude_args=//p" "$1") == *" --json-schema '"'"'$(jq -c . "$2")'"'"'" ]]' _ "$c/gh_output" "$GATE/classify-schema.json"
check "prepare: claude_args is what classify --args prints" bash -c '[[ $(sed -n "s/^claude_args=//p" "$1") == "$("$2" --args claude-sonnet-5-5)" ]]' _ "$c/gh_output" "$classify"
check "prepare: the prompt file is the prompt, then the input" bash -c '{ cat "$1/classify-prompt.md"; cat "$2/state/input.md"; } | cmp -s - "$2/state/prompt.txt"' _ "$GATE" "$c"
check "prepare: the prompt holds the three files" test "$(count_blocks "$c/state/prompt.txt")" -eq 3
check "prepare: the state folder is private" bash -c '[[ $(ls -ld "$1" | cut -c1-10) == drwx------ ]]' _ "$c/state"
check "prepare: the empty folder is empty" bash -c '[[ -d $1-empty && -z $(ls -A "$1-empty") ]]' _ "$c/state"
check "prepare: the empty folder is private" bash -c '[[ $(ls -ld "$1-empty" | cut -c1-10) == drwx------ ]]' _ "$c/state"
check "prepare: the empty folder is outside the state folder" test ! -e "$c/state/empty"
check "the action stand-in ran, with the empty folder as its working folder" grep -qx 'cwd-empty yes' "$c/claude.args"
check "the action stand-in had CLAUDE.md files off" grep -qx 'disable-mds 1' "$c/claude.args"
check "the action stand-in had no GitHub token" grep -qx 'gh-token ' "$c/claude.args"
check "the action stand-in got the prompt file" bash -c 'cmp -s "$1/state/prompt.txt" "$1/claude.in"' _ "$c"
check "the model was asked once" test "$(claude_calls "$c")" -eq 1
check "the PR was read twice and the files once, by prepare" bash -c '[[ $(grep -cx "GET repos/o/r/pulls/7" "$1/log") -eq 2 && $(grep -cx "GET repos/o/r/pulls/7/files" "$1/log") -eq 1 ]]' _ "$c"
# prepare alone applies nothing and prints no outcome.
c=$(new_case); plain_pr "$c"
run_half "$c" prepare
want_rc "prepare alone" "$c" 0
check_not "prepare alone: no label or comment written" wrote_pr "$c"
check "prepare alone: the verdict check is started on the head, in progress" jq -e --arg n "$vname" '. == {name: $n, head_sha: "abc123", status: "in_progress"}' "$c/check.41.json"
check "prepare alone: the check's id is kept for finish" test "$(cat "$c/state/check-id")" = 41
check "prepare alone: one write, the start of the check" test "$(grep -cE '^(POST|PATCH|DELETE) ' "$c/log")" -eq 1
check "prepare alone: nothing printed" test ! -s "$c/out"
check "prepare alone: no outcome in the state" test ! -e "$c/state/final.json"
# The default state folder is $RUNNER_TEMP/agent-gate. With neither variable, prepare and finish fail.
c=$(new_case); plain_pr "$c"; mkdir "$c/rt"
run_half "$c" prepare GATE_STATE= RUNNER_TEMP="$c/rt"
want_rc "prepare, the default state folder" "$c" 0
check "prepare, the default state folder is RUNNER_TEMP/agent-gate" test -s "$c/rt/agent-gate/prompt.txt"
check "prepare, the default state folder is private" bash -c '[[ $(ls -ld "$1" | cut -c1-10) == drwx------ ]]' _ "$c/rt/agent-gate"
c=$(new_case); plain_pr "$c"
run_half "$c" prepare GATE_STATE=
want_rc "prepare, no state folder, enforce" "$c" 2
check "prepare, no state folder: says why" grep -q 'GATE_STATE' "$c/err"
check_not "prepare, no state folder: nothing written to GitHub" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
check "prepare, no state folder: classify=false" grep -qx 'classify=false' "$c/gh_output"
c=$(new_case); plain_pr "$c"
run_half "$c" finish GATE_STATE=
want_rc "finish, no state folder, enforce" "$c" 2
check_not "finish, no state folder: apply was not called" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
# The folder the model works in is <state>-empty, made by prepare. One that is there and not empty is refused.
c=$(new_case); plain_pr "$c"; mkdir "$c/state-empty"; : >"$c/state-empty/leftover"
run_flow "$c"
want_rc "enforce, the model's folder is not empty" "$c" 2
check "enforce, the model's folder is not empty: says why" grep -q 'state-empty' "$c/err"
check_not "enforce, the model's folder is not empty: the action stand-in did not run" test -e "$c/action.ran"
c=$(new_case); plain_pr "$c"; mkdir "$c/state-empty"; chmod 755 "$c/state-empty"
STUB_CLAUDE=no run_flow "$c"
want_rc "enforce, the model's folder is there but empty" "$c" 0
check "the model's folder that was there already, with mode 755, ends up private" bash -c '[[ $(ls -ld "$1-empty" | cut -c1-10) == drwx------ ]]' _ "$c/state"
c=$(new_case); plain_pr "$c"; mkdir "$c/elsewhere"; ln -s "$c/elsewhere" "$c/state-empty"
run_flow "$c"
want_rc "enforce, the model's folder is a symlink" "$c" 2

# finish and the workflow's own record of what prepare asked (GATE_CLASSIFY_ASKED, a step output the classifier
# step can't rewrite) must agree with the state: "action" exactly when it is "true".
# Either way, the state is unreadable: finish exits 2 and applies nothing.
for asked in '' false TRUE yes 1 ' true'; do
  c=$(new_case); plain_pr "$c"
  ACT_ASKED=$asked ACT_OUTCOME=success ACT_OUTPUT='{"answer":"no","lasting":"no","reason":"r"}' ACT_LOG=good run_flow "$c"
  want_rc "enforce, state action but asked '$asked'" "$c" 2
  check_not "enforce, state action but asked '$asked': no label or comment written" wrote_pr "$c"
  check "enforce, state action but asked '$asked': the verdict check is completed as a failure" check_failed "$c"
done
# The state says no classifier was needed (rules flagged it, or the answer is stored), but the workflow says it asked.
for kind in none stored; do
  c=$(new_case); m=()
  if [[ $kind == stored ]]; then plain_pr "$c"; m+=(AGENT_GATE_MODEL='bad model'); fi
  ACT_ASKED=true ACT_OUTCOME=success ACT_OUTPUT='{"answer":"no","lasting":"no","reason":"r"}' ACT_LOG=good run_flow "$c" ${m[@]+"${m[@]}"}
  want_rc "enforce, state $kind but asked true" "$c" 2
  check_not "enforce, state $kind but asked true: no label or comment written" wrote_pr "$c"
  check "enforce, state $kind but asked true: the verdict check is completed as a failure" check_failed "$c"
  check "enforce, state $kind but asked true: the run says the state is unreadable" grep -q 'unreadable' "$c/err"
done
# Agreement is not an error: asked empty or false with state none or stored is the normal run (covered above).

# A state folder that is already there is not trusted: prepare refuses it and finish reports that.
c=$(new_case); plain_pr "$c"; mkdir "$c/state"; printf none >"$c/state/ready"; cp "$c/pr.json" "$c/state/outcome.json"
run_flow "$c"
want_rc "enforce, a state folder is already there" "$c" 2
# finish with no usable state exits 2 and applies nothing.
# Each state is made by hand: a name, whether "ready" holds text or is empty or absent, and the failure text.
state_case() { # state_case <ready: text, @empty or @absent> <failure text or @absent>
  c=$(new_case); plain_pr "$c"; mkdir "$c/state"
  case $1 in @absent) ;; @empty) : >"$c/state/ready" ;; *) printf '%s\n' "$1" >"$c/state/ready" ;; esac
  [[ $2 == @absent ]] || printf '%s\n' "$2" >"$c/state/failure"
}
for sc in "no state files|@absent|@absent" "a recorded failure|failed|gather failed: boom on purpose" "a recorded failure with no text|failed|@absent" \
          "an unreadable ready file|garbage|@absent" "an empty ready file|@empty|@absent" "action, nothing else in the state|action|@absent" \
          "stored, nothing else in the state|stored|@absent" "none, nothing else in the state|none|@absent"; do
  IFS='|' read -r nm rd fl <<<"$sc"
  state_case "$rd" "$fl"
  run_half "$c" finish GATE_CLASSIFIER_OUTCOME=success GATE_CLASSIFIER_OUTPUT="$ignored_no" GATE_CLASSIFIER_LOG="$(make_log "$c" good)"
  want_rc "finish, $nm, enforce" "$c" 2
  check_not "finish, $nm, enforce: apply was not called" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
  check_not "finish, $nm, enforce: the PR was not read" test -s "$c/log"
  check "finish, $nm, enforce: the error is on stderr" grep -q '^run: ' "$c/err"
done
state_case failed "gather failed: boom on purpose"
run_half "$c" finish
check "finish, a recorded failure: stderr has the recorded text" grep -q '^run: gather failed: boom on purpose' "$c/err"

# --- the workflow, read as text.
wf=$GATE/../workflows/risk-gate.yml
job_of() { # job_of <id>: the lines of that job, up to the next job
  awk -v want="  $1:" '/^jobs:/ {j = 1; next} j && /^  [^ #]/ {hit = ($0 == want)} j && hit' "$wf"
}
gate_steps() { awk '/^      - / {k++} k >= 1 && !/^ *(#|$)/' "$1"; }   # gate_steps <job file>: every step, without comments or blank lines
step_of() { # step_of <job file> <id>: the lines of the step with that id, up to the next step or comment
  awk -v want="        id: $2" -v first="      - id: $2" '
    /^      (- |# )/ { if (hit) exit; blk = "" }
    { blk = blk $0 "\n" }
    $0 == want || $0 == first { hit = 1 }
    END { if (hit) printf "%s", blk }' "$1"
}
wf_text() { grep -vE '^[[:space:]]*(#|$)' "$wf"; }   # wf_text: the workflow's text, see the text pin below
job_of gate >"$tmp/job-gate"
printf '%s\n' "        if: steps.prepare.outputs.classify == 'true'" \
  "        if: \${{ !cancelled() && steps.prepare.outcome == 'success' }}" \
  "        if: \${{ !cancelled() && steps.prepare.outcome == 'success' && (github.event.pull_request.base.ref != github.event.repository.default_branch || github.event.pull_request.base.ref == 'dev') }}" >"$tmp/ifs-want"
gate_steps "$tmp/job-gate" >"$tmp/gate-steps"
step_of "$tmp/job-gate" classify >"$tmp/step-classify"; step_of "$tmp/job-gate" prepare >"$tmp/step-prepare"; step_of "$tmp/job-gate" gate >"$tmp/step-gate"
step_of "$tmp/job-gate" app >"$tmp/step-app"; step_of "$tmp/job-gate" rerun >"$tmp/step-rerun"
for f in app classify prepare gate rerun; do check "workflow: the $f step is there" test -s "$tmp/step-$f"; done
check "workflow: there is one job, gate" test "$(awk '/^jobs:/ {j = 1; next} j && /^  [^ #]/' "$wf" | paste -sd, -)" = '  gate:'
# One job reports one check, named from the PR's base: the default branch's name for a PR into it, dev's
# for any other. A pass for one base then never counts for the other, and no PR carries a check that is
# red only because it is named for the other base.
check "workflow: the job is named after the PR's base" test "$(grep -m 1 '^    name: ' "$tmp/job-gate")" = "    name: risk-gate (\${{ github.event.pull_request.base.ref == github.event.repository.default_branch && github.event.repository.default_branch || 'dev' }})"
check "workflow: one name line" test "$(grep -c '^    name: ' "$wf")" -eq 1
check_not "workflow: no job-level if, so the job is never skipped" grep -qE '^    if:' "$wf"
# The workflow's text is every line that is not blank and does not start with # after its spaces. A
# comment at the end of a value line stays in the line. The text is compared with the literals below, in
# three groups, so a line added, removed, changed or moved anywhere in the file fails one of them: a key
# in any spelling, a continuation line, an anchor or merge key, another step, a changed value. The checks
# after this block say why a line matters. This pin catches whatever they do not name. An action's
# commit may change: Dependabot moves it, and the owner signs that PR off.
wf_text | sed -E 's/@[0-9a-f]{40} # v[0-9]+\.[0-9]+\.[0-9]+$/@COMMIT/' >"$tmp/wf-text"
# Group 1, the top: the trigger and its event types (the gate reruns when a label or the PR body changes),
# no permission for the workflow as a whole, and one concurrency group per PR that never cancels a started run.
cat >"$tmp/pin-top" <<'PIN_TOP'
name: Risk gate
on:
  pull_request_target:
    types: [opened, synchronize, reopened, ready_for_review, labeled, unlabeled, edited]
permissions: {}
concurrency:
  group: risk-gate-${{ github.event.pull_request.number }}
  cancel-in-progress: false
jobs:
PIN_TOP
# Group 2, the job's own lines: its id, name, runner, time limit, environment and the workflow token's permissions.
cat >"$tmp/pin-head" <<'PIN_HEAD'
  gate:
    name: risk-gate (${{ github.event.pull_request.base.ref == github.event.repository.default_branch && github.event.repository.default_branch || 'dev' }})
    runs-on: ubuntu-latest
    timeout-minutes: 10
    environment: agent-verdict
    permissions:
      actions: write
      contents: read
      issues: write
      pull-requests: write
    steps:
PIN_HEAD
# Group 3, the gate steps: the checkout, the step that gets the app's token, the values the event hands
# to prepare and finish, the conditions, the classifier and the run lines.
cat >"$tmp/pin-gate" <<'PIN_GATE'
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
      - name: Prepare the gate
        id: prepare
        env:
          GH_TOKEN: ${{ steps.app.outputs.token }}
          GATE_APP_SLUG: ${{ steps.app.outputs.app-slug }}
          REPO: ${{ github.repository }}
          PR: ${{ github.event.pull_request.number }}
          PR_HEAD_SHA: ${{ github.event.pull_request.head.sha }}
          AGENT_AUTOMERGE: ${{ vars.AGENT_AUTOMERGE }}
          AGENT_GATE_MODEL: ${{ vars.AGENT_GATE_MODEL || 'claude-sonnet-5-5' }}
          GATE_EVENT_ACTION: ${{ github.event.action }}
          GATE_EVENT_LABEL: ${{ github.event.label.name }}
          GATE_EVENT_SENDER: ${{ github.event.sender.login }}
          GATE_EVENT_BASE: ${{ github.event.pull_request.base.ref }}
          GATE_EVENT_BEFORE: ${{ github.event.before }}
          GATE_EVENT_STATE: ${{ github.event.pull_request.state }}
          GATE_DEFAULT_BRANCH: ${{ github.event.repository.default_branch }}
          GATE_RUN_ATTEMPT: ${{ github.run_attempt }}
          GATE_REPO_OWNER: ${{ github.repository_owner }}
          GATE_STATE: ${{ runner.temp }}/agent-gate
        run: .github/agent-gate/run prepare
      - name: Ask the classifier
        id: classify
        if: steps.prepare.outputs.classify == 'true'
        continue-on-error: true
        timeout-minutes: 5
        uses: anthropics/claude-code-action/base-action@COMMIT
        with:
          claude_code_oauth_token: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
          prompt_file: ${{ runner.temp }}/agent-gate/prompt.txt
          claude_args: ${{ steps.prepare.outputs.claude_args }}
        env:
          CLAUDE_WORKING_DIR: ${{ runner.temp }}/agent-gate-empty
          CLAUDE_CODE_DISABLE_CLAUDE_MDS: "1"
      - name: Finish the gate
        id: gate
        if: ${{ !cancelled() && steps.prepare.outcome == 'success' }}
        env:
          GH_TOKEN: ${{ steps.app.outputs.token }}
          GATE_LABEL_TOKEN: ${{ github.token }}
          GATE_APP_SLUG: ${{ steps.app.outputs.app-slug }}
          REPO: ${{ github.repository }}
          PR: ${{ github.event.pull_request.number }}
          PR_HEAD_SHA: ${{ github.event.pull_request.head.sha }}
          AGENT_AUTOMERGE: ${{ vars.AGENT_AUTOMERGE }}
          AGENT_GATE_MODEL: ${{ vars.AGENT_GATE_MODEL || 'claude-sonnet-5-5' }}
          GATE_EVENT_ACTION: ${{ github.event.action }}
          GATE_EVENT_LABEL: ${{ github.event.label.name }}
          GATE_EVENT_SENDER: ${{ github.event.sender.login }}
          GATE_EVENT_BASE: ${{ github.event.pull_request.base.ref }}
          GATE_REPO_OWNER: ${{ github.repository_owner }}
          GATE_STATE: ${{ runner.temp }}/agent-gate
          GATE_CLASSIFY_ASKED: ${{ steps.prepare.outputs.classify }}
          GATE_CLASSIFIER_OUTCOME: ${{ steps.classify.outcome }}
          GATE_CLASSIFIER_OUTPUT: ${{ steps.classify.outputs.structured_output }}
          GATE_CLASSIFIER_LOG: ${{ steps.classify.outputs.execution_file }}
        run: .github/agent-gate/run finish
      - name: Rerun the review
        id: rerun
        if: ${{ !cancelled() && steps.prepare.outcome == 'success' && (github.event.pull_request.base.ref != github.event.repository.default_branch || github.event.pull_request.base.ref == 'dev') }}
        continue-on-error: true
        timeout-minutes: 4
        env:
          GH_TOKEN: ${{ steps.app.outputs.token }}
          REVIEW_RERUN_TOKEN: ${{ github.token }}
          GATE_APP_SLUG: ${{ steps.app.outputs.app-slug }}
          REPO: ${{ github.repository }}
          PR: ${{ github.event.pull_request.number }}
          PR_HEAD_SHA: ${{ github.event.pull_request.head.sha }}
          GATE_EVENT_BASE: ${{ github.event.pull_request.base.ref }}
          GATE_DEFAULT_BRANCH: ${{ github.event.repository.default_branch }}
        run: .github/agent-gate/review-rerun "$REPO" "$PR" "$PR_HEAD_SHA"
PIN_GATE
awk '{print} /^jobs:/ {exit}' "$tmp/wf-text" >"$tmp/text-top"
check "workflow text: the top, through jobs:, is exactly the expected one" cmp -s "$tmp/text-top" "$tmp/pin-top"
awk '/^jobs:/ {j = 1; next} j' "$tmp/wf-text" >"$tmp/text-job"
awk '/^      - / {k++} k == 0' "$tmp/text-job" >"$tmp/text-head"
awk '/^      - / {k++} k >= 1' "$tmp/text-job" >"$tmp/text-gate"
check "workflow text: the job's own lines are exactly the expected ones" cmp -s "$tmp/text-head" "$tmp/pin-head"
check "workflow text: the gate steps are exactly the expected ones" cmp -s "$tmp/text-gate" "$tmp/pin-gate"
# The groups, put back together, are the whole text. This catches a line outside every group, such as a
# second job or a line after the last step.
cat "$tmp/pin-top" "$tmp/pin-head" "$tmp/pin-gate" >"$tmp/pin-all"
check "workflow text: the three groups together are the workflow's whole text" cmp -s "$tmp/wf-text" "$tmp/pin-all"
# No step reads the base to decide whether the gate runs: the base picks the job's name, and whether the
# step after the gate reruns the review. A condition on a gate step could skip the gate and leave the job
# green, so the steps' conditions are pinned exactly, in order. An if key counts in any spelling: after "- ", in quotes, with a
# space before the colon. A folded or literal block fails on its own.
check "workflow: the first step is the checkout" bash -c '[[ $(grep -m 1 "^      - " "$1") == "      - uses: actions/checkout@"* ]]' _ "$tmp/gate-steps"
check_not "workflow: no gate step runs after a failed step except finish" grep -qE 'always\(\)|failure\(\)' "$tmp/gate-steps"
grep -E "^ *(- +)?[\"']?if[\"']? *:" "$tmp/gate-steps" >"$tmp/ifs" || true
check "workflow: the gate steps' conditions are exactly the expected ones" cmp -s "$tmp/ifs" "$tmp/ifs-want"
check_not "workflow: no gate step condition is a folded or literal block" grep -qE "^ *(- +)?[\"']?if[\"']? *: *[>|]" "$tmp/gate-steps"
check "workflow: only finish and the rerun step check for a cancel, and both need prepare's success" test \
  "$(grep -c 'cancelled()' "$tmp/gate-steps")-$(grep -c "!cancelled() && steps.prepare.outcome == 'success'" "$tmp/gate-steps")" = 2-2
check "workflow: the rerun step is the job's last step" test "$(grep -v '^ *$' "$tmp/job-gate" | tail -n 1)" = '        run: .github/agent-gate/review-rerun "$REPO" "$PR" "$PR_HEAD_SHA"'
check "workflow: finish is the last step before the rerun step" test "$(grep '^        run: ' "$tmp/job-gate" | tail -n 2 | head -n 1)" = '        run: .github/agent-gate/run finish'
check "workflow: the step ids are app, prepare, classify, gate, rerun in that order" test "$(grep -E '^      (- |  )id: ' "$tmp/job-gate" | sed 's/.*id: //' | paste -sd, -)" = app,prepare,classify,gate,rerun
# The rerun step comes after the verdict is written, so it can't fail the job, and it has its own time
# limit. It runs for a PR that gets a review: one into dev, or into any branch but the default one. It reads with the
# app's token and reruns with the workflow's own, which is why the job has actions: write.
check "workflow: the rerun step can't fail the job" grep -qx '        continue-on-error: true' "$tmp/step-rerun"
check "workflow: the rerun step stops after 4 minutes" grep -qx '        timeout-minutes: 4' "$tmp/step-rerun"
check "workflow: the rerun step runs for a PR into dev or into any branch but the default one" grep -qxF \
  "        if: \${{ !cancelled() && steps.prepare.outcome == 'success' && (github.event.pull_request.base.ref != github.event.repository.default_branch || github.event.pull_request.base.ref == 'dev') }}" "$tmp/step-rerun"
check "workflow: the rerun step reads with the app's token" grep -qxF '          GH_TOKEN: ${{ steps.app.outputs.token }}' "$tmp/step-rerun"
check "workflow: the rerun step reruns with the workflow's token" grep -qxF '          REVIEW_RERUN_TOKEN: ${{ github.token }}' "$tmp/step-rerun"
check "workflow: the rerun step gets the app's slug, the base and the default branch" bash -c '
  grep -qxF "          GATE_APP_SLUG: \${{ steps.app.outputs.app-slug }}" "$1" && grep -qxF "          GATE_EVENT_BASE: \${{ github.event.pull_request.base.ref }}" "$1" &&
  grep -qxF "          GATE_DEFAULT_BRANCH: \${{ github.event.repository.default_branch }}" "$1"' _ "$tmp/step-rerun"
check_not "workflow: the rerun step has neither the model token nor the key" grep -Eq 'CLAUDE_CODE_OAUTH_TOKEN|AGENT_APP_KEY|private-key' "$tmp/step-rerun"
check_not "workflow: no expression is written into the rerun step's command" bash -c 'grep "^        run: " "$1" | grep -q "\${{"' _ "$tmp/step-rerun"
# The app's token and its key. The workflow's own token only changes labels, so it is named once, in
# finish. The key reaches the step that trades it for a token and no other.
check "workflow: github.token appears twice in the gate steps, as GATE_LABEL_TOKEN and as REVIEW_RERUN_TOKEN" bash -c '
  [[ $(grep -c "github\.token" "$1") == 2 ]] && grep -qxF "          GATE_LABEL_TOKEN: \${{ github.token }}" <<<"$2" &&
  grep -qxF "          REVIEW_RERUN_TOKEN: \${{ github.token }}" "$3"' _ "$tmp/gate-steps" "$(step_of "$tmp/job-gate" gate)" "$tmp/step-rerun"
check_not "workflow: no step names the workflow's token another way" grep -Eq 'GITHUB_TOKEN|secrets\.GITHUB' "$tmp/job-gate"
check "workflow: the key is named once, in the app step" bash -c '
  [[ $(grep -c "AGENT_APP_KEY" "$1") == 1 ]] && grep -qxF "          private-key: \${{ secrets.AGENT_APP_KEY }}" <<<"$2"' _ "$tmp/job-gate" "$(step_of "$tmp/job-gate" app)"
check_not "workflow: the classifier step has neither the app's token nor the key" bash -c 'grep -Eq "steps\.app|AGENT_APP|private-key" <<<"$1"' _ "$(step_of "$tmp/job-gate" classify)"
check "workflow: the job names the agent-verdict environment" bash -c '
  [[ $(grep -c "environment" "$1") == 1 ]] && grep -qxF "    environment: agent-verdict" "$1"' _ "$tmp/job-gate"
check "workflow: the job's own token can read the code, write issues and PRs and rerun a workflow, nothing else" test \
  "$(awk '/^    permissions:$/ {p = 1; next} p && /^      [^ ]/ {print; next} {p = 0}' "$tmp/job-gate" | paste -sd, -)" = '      actions: write,      contents: read,      issues: write,      pull-requests: write'
check "workflow: the app step asks for exactly four permissions" test \
  "$(step_of "$tmp/job-gate" app | grep '^          permission-' | sort | paste -sd, -)" = '          permission-checks: write,          permission-contents: read,          permission-issues: write,          permission-pull-requests: write'
check "workflow: the app step names the app by the repo variable" bash -c 'grep -qxF "          client-id: \${{ vars.AGENT_APP_CLIENT_ID }}" <<<"$1"' _ "$(step_of "$tmp/job-gate" app)"
check_not "workflow: the app step can't fail without failing the job" bash -c 'grep -Eq "continue-on-error|^ *if:" <<<"$1"' _ "$(step_of "$tmp/job-gate" app)"
for id in prepare gate; do
  check "workflow: the $id step writes with the app's token" bash -c 'grep -qxF "          GH_TOKEN: \${{ steps.app.outputs.token }}" <<<"$1"' _ "$(step_of "$tmp/job-gate" "$id")"
  check "workflow: the $id step gets the app's slug" bash -c 'grep -qxF "          GATE_APP_SLUG: \${{ steps.app.outputs.app-slug }}" <<<"$1"' _ "$(step_of "$tmp/job-gate" "$id")"
done
check "workflow: prepare gets the head before the push" bash -c 'grep -qxF "          GATE_EVENT_BEFORE: \${{ github.event.before }}" <<<"$1"' _ "$(step_of "$tmp/job-gate" prepare)"
check "workflow: the workflow has no workflow-level permission" bash -c '
  [[ $(grep -c "^permissions:" "$1") == 1 ]] && grep -qxF "permissions: {}" "$1"' _ "$wf"
check "workflow: the only other permissions are the job's own" test "$(grep -c '^ *permissions:' "$wf")" -eq 2
check "workflow: the key is named in the app step and nowhere else" test "$(grep -c 'AGENT_APP_KEY' "$wf")" -eq 1
check "workflow: the job runs on ubuntu-latest" grep -qxF '    runs-on: ubuntu-latest' "$tmp/job-gate"
check "workflow: one runs-on line" test "$(grep -c '^ *runs-on:' "$wf")" -eq 1
check "workflow: the gate steps are there" test -s "$tmp/gate-steps"
# A tag can be moved to other code. Every template names the checkout action by commit, with the version beside it.
check "workflows: every template uses the checkout action" bash -c 'for f in "$1"/*.yml; do grep -q "uses: actions/checkout@" "$f" || exit 1; done' _ "$GATE/../workflows"
check_not "workflows: no template names the checkout action by tag" bash -c 'cat "$1"/*.yml | grep "uses: actions/checkout@" | grep -qvE "^      - uses: actions/checkout@[0-9a-f]{40} # v[0-9]+\.[0-9]+\.[0-9]+$"' _ "$GATE/../workflows"
# The same holds for every other action a template uses, the review action included.
check_not "workflows: no template names any action by tag" bash -c 'cat "$1"/*.yml | grep -E "^[[:space:]]*(- )?uses:" | grep -qvE "uses: [^@ ]+@[0-9a-f]{40} # v[0-9]+\.[0-9]+\.[0-9]+$"' _ "$GATE/../workflows"
# An update that reaches only some of the workflows leaves an old version running in the others.
check "workflows: an action has the same commit in every workflow, ci.yml included" bash -c '
  [[ -z $(cat "$1"/*.yml "$2"/*.yml | grep -oE "uses: [^@ ]+@[0-9a-f]{40}" | sort -u | cut -d@ -f1 | uniq -d) ]]' _ \
  "$GATE/../workflows" "$here/../../.github/workflows"
# An action may move to a newer version and never back to an older one, which can have a known hole. The versions to
# compare with are those of the base branch. In CI the commit is GitHub's merge of the PR into its base, so its first
# parent is the base. zizmor, which CI runs, checks that a commit belongs to the version beside it.
# To take an update back, write the action and the version it returns to here in the same PR, as in
# "actions/checkout@7.0.1". The owner signs that PR off. The entry has to go once the action moves on, so an old one
# allows nothing, and Dependabot's next PR fails until someone has decided that the withdrawn version may return.
going_back=""
actions_in() { sed -nE 's/^[[:space:]]*(- )?uses:[[:space:]]*//p' | sort -u; }
older_actions() { # <the base's actions> <actions> <going back>: those older than the base's, or not named by commit and version
  awk -v back=" $3 " '
    {split($1, at, "@"); split(substr($3, 2), v, "."); version = v[1] * 1e12 + v[2] * 1e6 + v[3]}
    NR == FNR {if (version > base[at[1]]) base[at[1]] = version; next}
    !/^[^@ ]+@[0-9a-f]+ # v[0-9]+\.[0-9]+\.[0-9]+$/ || length(at[2]) != 40 {print; next}
    version < base[at[1]] && !index(back, " " at[1] "@" substr($3, 2) " ")' "$1" "$2"
}
unused_entries() { # <actions> <going back>: the entries that name a version no workflow uses
  local entry
  for entry in $2; do sed -E 's/@[0-9a-f]+ # v/@/' "$1" | grep -xF "$entry" >/dev/null || echo "$entry"; done
}
root=$here/../..
if [[ -n ${GITHUB_BASE_REF:-} ]]; then base='HEAD^1'; else base=$(git -C "$root" merge-base origin/dev HEAD || true); fi
{ git -C "$root" grep -h --no-line-number --no-column --color=never uses: "$base" -- .github/workflows || true; } | actions_in >"$tmp/base-actions"
cat "$GATE"/../workflows/*.yml "$root"/.github/workflows/*.yml | actions_in >"$tmp/actions"
check "workflows: the base branch's actions can be read (without them: git fetch origin dev)" grep -q '^actions/checkout@' "$tmp/base-actions"
check "workflows: no action is older than on the base branch" test -z "$(older_actions "$tmp/base-actions" "$tmp/actions" "$going_back")"
check "workflows: each entry for going back is a version in use" test -z "$(unused_entries "$tmp/actions" "$going_back")"
printf 'actions/checkout@%040d # v7.0.10\n' 0 >"$tmp/newer-action"; printf 'actions/checkout@%040d # v7.0.9\n' 0 >"$tmp/older-action"
check "workflows: an action older than on the base branch is refused" test -n "$(older_actions "$tmp/newer-action" "$tmp/older-action" "actions/checkout@7.0.8")"
check "workflows: an update can be taken back to the version named" test -z "$(older_actions "$tmp/newer-action" "$tmp/older-action" "actions/checkout@7.0.9")"
check "workflows: an entry for going back is refused once the action moved on" test "$(unused_entries "$tmp/newer-action" "actions/checkout@7.0.10 actions/checkout@7.0.9")" = actions/checkout@7.0.9
check "workflow: the classifier is the base action, pinned to a 40 character commit" grep -Eq '^        uses: anthropics/claude-code-action/base-action@[0-9a-f]{40}( #.*)?$' "$tmp/step-classify"
check "workflow: the classifier step can't fail the job" grep -qx '        continue-on-error: true' "$tmp/step-classify"
check "workflow: the classifier step has a timeout" grep -Eq '^        timeout-minutes: [1-9][0-9]*$' "$tmp/step-classify"
check "workflow: the classifier step runs only when prepare asked for it" grep -qxF "        if: steps.prepare.outputs.classify == 'true'" "$tmp/step-classify"
check "workflow: the classifier step has the token as an input" grep -qxF '          claude_code_oauth_token: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}' "$tmp/step-classify"
check "workflow: the classifier step reads the prompt file from the state folder" grep -qxF '          prompt_file: ${{ runner.temp }}/agent-gate/prompt.txt' "$tmp/step-classify"
check "workflow: the classifier step takes prepare's flags" grep -qxF '          claude_args: ${{ steps.prepare.outputs.claude_args }}' "$tmp/step-classify"
check "workflow: the classifier step works in an empty folder outside the state folder" grep -qxF '          CLAUDE_WORKING_DIR: ${{ runner.temp }}/agent-gate-empty' "$tmp/step-classify"
check "workflow: the classifier step has CLAUDE.md files off" grep -qxF '          CLAUDE_CODE_DISABLE_CLAUDE_MDS: "1"' "$tmp/step-classify"
check_not "workflow: the classifier step has no GitHub token" grep -Eqi 'GH_TOKEN|GITHUB_TOKEN|github\.token' "$tmp/step-classify"
check "workflow: the model token is named only in the classifier step" bash -c '
  [[ $(grep -c "secrets.CLAUDE_CODE_OAUTH_TOKEN" "$1") == 1 && $(grep -c "secrets.CLAUDE_CODE_OAUTH_TOKEN" "$2") == 1 ]]' _ \
  "$wf" "$tmp/step-classify"
check_not "workflow: prepare and finish have no model token in their environment" grep -q 'CLAUDE_CODE_OAUTH_TOKEN' "$tmp/step-prepare" "$tmp/step-gate"
check "workflow: prepare calls run prepare" grep -qxF '        run: .github/agent-gate/run prepare' "$tmp/step-prepare"
check "workflow: finish calls run finish" grep -qxF '        run: .github/agent-gate/run finish' "$tmp/step-gate"
check "workflow: prepare and finish share the state folder" bash -c 'grep -qxF "          GATE_STATE: \${{ runner.temp }}/agent-gate" "$1" && grep -qxF "          GATE_STATE: \${{ runner.temp }}/agent-gate" "$2"' _ "$tmp/step-prepare" "$tmp/step-gate"
for id in prepare gate; do
  check "workflow: the $id step gets the event's base" bash -c 'grep -qxF "          GATE_EVENT_BASE: \${{ github.event.pull_request.base.ref }}" <<<"$1"' _ "$(step_of "$tmp/job-gate" "$id")"
done
for j in gate; do
  for line in 'GATE_EVENT_STATE: ${{ github.event.pull_request.state }}' 'GATE_DEFAULT_BRANCH: ${{ github.event.repository.default_branch }}' \
              'GATE_RUN_ATTEMPT: ${{ github.run_attempt }}' 'PR_HEAD_SHA: ${{ github.event.pull_request.head.sha }}'; do
    check "workflow: prepare gets $line" bash -c 'grep -qxF "          $2" <<<"$1"' _ "$(step_of "$tmp/job-$j" prepare)" "$line"
  done
done
check "workflow: finish gets what prepare asked, as a step output" grep -qxF "          GATE_CLASSIFY_ASKED: \${{ steps.prepare.outputs.classify }}" "$tmp/step-gate"
for v in OUTCOME:outcome OUTPUT:outputs.structured_output LOG:outputs.execution_file; do
  check "workflow: finish gets GATE_CLASSIFIER_${v%%:*}" grep -qxF "          GATE_CLASSIFIER_${v%%:*}: \${{ steps.classify.${v#*:} }}" "$tmp/step-gate"
done
check_not "workflow: prepare and finish can't fail without failing the job" grep -q 'continue-on-error' "$tmp/step-prepare" "$tmp/step-gate"
check "workflow: finish runs after the classifier step however it ended, but not after a failed prepare or a cancel" grep -qxF "        if: \${{ !cancelled() && steps.prepare.outcome == 'success' }}" "$tmp/step-gate"
check_not "workflow: there is one gate, with no mode and no old step" grep -qE 'steps\.mode|AGENT_GATE_MODE([^L]|$)|legacy|LEGACY' "$wf"
check_not "workflow: no id-token permission" grep -q 'id-token' "$wf"
check_not "workflow: no npx" grep -q 'npx' "$wf"
check_not "workflow: no npx in the gate folder" grep -rq 'npx' "$GATE"
# The token never reaches a log, an output, a comment or a body.
check_not "the GitHub token appears nowhere" grep -rqF "$ghtok" "$tmp"
check_not "the model token appears nowhere" grep -rqF "$tok" "$tmp"

# --- gate-replay calls classify: the same flags, the same stand-in model.
rp=$tmp/replay; mkdir -p "$rp/bin"
cp "$fx/api/files.json" "$rp/files.json"
jq -n --rawfile b <(printf '## Verification\nRan the tests.\nLevel: unit\n\n## How to undo\nRevert the commit.\n') \
  '[{number: 7, title: "a change", labels: [], body: $b, changedFiles: 3}]' >"$rp/prs.json"
cat >"$rp/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  "api repos/o/r --jq .default_branch") echo main ;;
  "api repos/o/r/contents/.github/risk-paths?ref=main -H Accept: application/vnd.github.raw"*)
    [[ -f $REPLAY_DIR/risk-paths.txt ]] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    "$ANSWERS" "$@" <"$REPLAY_DIR/risk-paths.txt" ;;
  "pr list "*) cat "$REPLAY_DIR/prs.json" ;;
  "api repos/o/r/pulls/7/files --paginate") cat "$REPLAY_DIR/files.json" ;;
  *) echo "stub gh: unexpected call: $*" >&2; exit 98 ;;
esac
EOF
chmod +x "$rp/bin/gh"
rp_run() { rc=0; env PATH="$rp/bin:$PATH" REPLAY_DIR="$rp" ANSWERS="$fx/bin/gh-answers" STUB_DIR="$rp" STUB_TOKEN="$tok" GATE_CLAUDE="$stub" "$@" "$replay" o/r --classify test-model >"$rp/out" 2>"$rp/err" || rc=$?; }
# An input over the limit comes first, because the check in review/checks/failing-calls lets a call fail only
# in the first starts that make it, and with a short input a length that fails changes nothing.
jq '.[0].patch = ("x" * 200001)' "$fx/api/files.json" >"$rp/files.json"
rp_run CLAUDE_CODE_OAUTH_TOKEN="$tok" STUB_CLAUDE=no
want_rc "replay with an input over the limit" "$rp" 0
check "replay with an input over the limit: the row says so" grep -qF '| error: diff too large to classify |' "$rp/out"
check "replay with an input over the limit: the model is not called" test "$(claude_calls "$rp")" -eq 0
cp "$fx/api/files.json" "$rp/files.json"
rp_run CLAUDE_CODE_OAUTH_TOKEN="$tok" STUB_CLAUDE=no
want_rc "replay with the classifier" "$rp" 0
check "replay: the usage text says it does not see file modes" bash -c '"$1" --help | grep -q "does not see file modes"' _ "$replay"
check "replay: the row shows the model's answer" grep -q '^| #7 | a change | passed | auto | ' "$rp/out"
check "replay: the row shows the classifier answer" grep -qF 'no, lasting no: stub says no' "$rp/out"
check "replay: the model was called once through classify" test "$(claude_calls "$rp")" -eq 1
check "replay: with the same flags" bash -c '
  seen=$2/claude.args; eval "set -- $("$1" --args test-model)"
  printf "arg %q\n" -p "$@" --output-format json | diff -q - <(grep "^arg " "$seen")' _ "$classify" "$rp"
check "replay: with the same input blocks" test "$(count_blocks "$rp/claude.in")" -eq 3
rm -f "$rp/claude.calls"
rp_run CLAUDE_CODE_OAUTH_TOKEN= STUB_TOKEN= STUB_CLAUDE=no
want_rc "replay with the classifier and no token" "$rp" 0
check "replay with no token: the row shows the model's answer" grep -qF 'no, lasting no: stub says no' "$rp/out"
check "replay with no token: the model was called" test "$(claude_calls "$rp")" -eq 1
# gh refuses a raw file that holds a terminal escape unless it is told not to.
printf '# colour \033[31m\n^src/\n' >"$rp/risk-paths.txt"
rp_run CLAUDE_CODE_OAUTH_TOKEN="$tok" STUB_CLAUDE=no
want_rc "replay with risk paths that hold a terminal escape" "$rp" 0
check "replay: those risk paths flag their files" grep -q '^| #7 | a change | passed | owner | ' "$rp/out"
rm "$rp/risk-paths.txt"
# replay_fails <text of a jq program> <what gate-replay can't tell>: the jq call that holds the text fails.
replay_fails() {
  printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ $a != *%q* ]] || exit 5; done\nexec %q "$@"\n' "$1" "$(command -v jq)" >"$rp/bin/jq"; chmod +x "$rp/bin/jq"
  rp_run CLAUDE_CODE_OAUTH_TOKEN="$tok" STUB_CLAUDE=no
  want_rc "replay can't tell $2" "$rp" 1
  check "replay can't tell $2: it says so" grep -qx "gate-replay: can't tell $2" "$rp/err"
  rm "$rp/bin/jq"
}
replay_fails '== "no-proof"' "whether PR #7 lacks proof"
replay_fails '.classify_paths == null' "whether the gate asks the classifier about PR #7"
replay_fails '.name == "needs-review" or' "whether PR #7 was held"

echo "$((n - fail)) of $n flow checks pass"

# --- digest: the comment on a PR into the default branch, against the stub gh. PR 9 goes from dev into
# main; commit n has the sha dsha n, and PR numbers are the ones the stub's files say.
digest=$GATE/digest
dn=0; dfail=0
dbad() { dfail=$((dfail + 1)); printf 'FAIL  digest: %s\n' "$1"; }
dcheck() { local name=$1; shift; dn=$((dn + 1)); "$@" >/dev/null 2>&1 || dbad "$name"; }
dcheck_not() { local name=$1; shift; dn=$((dn + 1)); if "$@" >/dev/null 2>&1; then dbad "$name"; fi; }
dwant_rc() { dn=$((dn + 1)); (( rc == $3 )) || dbad "$1: exit $rc, want $3  $(head -c 300 "$2/err" 2>/dev/null | tr '\n' ' ')"; }
dwant_nonzero() { dn=$((dn + 1)); (( rc != 0 )) || dbad "$1: exit 0, want non-zero"; }
dsha() { printf 'ab%05x%033d' "$1" 0; }
dhead=$(dsha 1048575)
zwsp=$(printf '\342\200\213')
dnew() { # dnew: a case with the PR, and an empty compare
  local c; c=$(new_case)
  jq -n --arg h "$dhead" '{number: 9, base: {ref: "main"}, head: {ref: "dev", sha: $h}}' >"$c/dpr.json"
  echo '[]' >"$c/commits.json"
  printf '%s' "$c"
}
dcommit() { # dcommit <case> <n> <message>
  jq --arg s "$(dsha "$2")" --arg m "$3" '. + [{sha: $s, commit: {message: $m}}]' "$1/commits.json" >"$1/commits.new" && mv "$1/commits.new" "$1/commits.json"
}
dcommit_raw() { # dcommit_raw <case> <n> <the commit object, as JSON>: a commit with a message key that is null or missing
  jq --arg s "$(dsha "$2")" --argjson c "$3" '. + [{sha: $s, commit: $c}]' "$1/commits.json" >"$1/commits.new" && mv "$1/commits.new" "$1/commits.json"
}
dlink_json() { # dlink_json <case> <commit n> <the PR object, as JSON>: a PR the way the API sent it
  local f=$1/pulls.$(dsha "$2").json
  [[ -f $f ]] || echo '[]' >"$f"
  jq --argjson p "$3" '. + [$p]' "$f" >"$f.new" && mv "$f.new" "$f"
}
dseal() { jq '{total_commits: length, commits: .}' "$1/commits.json" >"$1/compare.1.json"; } # dseal <case>
dlink() { # dlink <case> <commit n> <pr number> <title> [open]
  local f=$1/pulls.$(dsha "$2").json
  [[ -f $f ]] || echo '[]' >"$f"
  jq --argjson n "$3" --arg t "$4" --arg open "${5:-}" '. + [{number: $n, title: $t, html_url: "https://github.com/o/r/pull/\($n)",
    merged_at: (if $open == "open" then null else "2026-12-16T00:00:00Z" end)}]' "$f" >"$f.new" && mv "$f.new" "$f"
}
phead() { printf 'cd%05x%033d' "$1" 0; }   # phead <pr number>: the head the stub gives a merged PR
dbot=penguin-review-bot
denc=$(jq -rn --arg n "$vname" '$n | @uri')
dchecks_of() { printf 'GET repos/o/r/commits/%s/check-runs?check_name=%s&filter=all&per_page=100' "$(phead "$1")" "${2:-$denc}"; }   # dchecks_of <pr number> [<encoded name>]: the call that reads its checks
# dcheck_run <case> <pr number> <app slug> <text> [<id> [<name>]]: add a completed check run to the PR's head.
dcheck_run() {
  local f; f=$1/checks/$(phead "$2").json
  mkdir -p "$1/checks"; [[ -f $f ]] || echo '{"total_count": 0, "check_runs": []}' >"$f"
  jq --arg slug "$3" --arg t "$4" --argjson id "${5:-30}" --arg n "${6:-$vname}" \
    '.check_runs += [{id: $id, name: $n, status: "completed", conclusion: "success", app: {slug: $slug}, output: {title: "t", summary: "s", text: $t}}]
     | .total_count = (.check_runs | length)' "$f" >"$f.new" && mv "$f.new" "$f"
}
# dstate <outcome file> <pr number> [<head>]: the state the gate keeps for that outcome, on one line.
dstate() {
  jq -c --argjson pr "$2" --arg head "${3:-$(phead "$2")}" \
    '{v: 2, pr: $pr, base: "dev", head: $head, tier, signoff, reasons, record, needs_review: (.needs_review // false)}' "$1"
}
dgate() { # dgate <case> <pr number> <outcome file> [--head <sha>]: the app's verdict check on the PR's head, with the gate's state
  local c=$1 pr=$2 o=$3 head=''
  [[ ${4:-} != --head ]] || head=$5
  dcheck_run "$c" "$pr" "$dbot" "$(dstate "$o" "$pr" ${head:+"$head"})"
}
# dgate_old <case> <pr number> <tier> <head>: the comment an older gate wrote as github-actions[bot], with its
# record on the first line. The digest reads no comment for a record, so this is no gate record.
dgate_old() {
  local c=$1 pr=$2
  printf '%s\n\n%s\n' '<!-- agent-gate {"v":1,"mode":"report-only","tier":"'"$3"'","reasons":[],"signoff":"none","record":null,"head":"'"$4"'"} -->' \
    'Report only. Under the new rules, this PR would merge without your sign-off.' >"$c/gate-body.md"
  bot_comment "$((pr + 1000))" 'github-actions[bot]' "$c/gate-body.md" | jq -s '.' >"$c/comments.$pr.json"
}
bot_comment() { jq -n --argjson id "$1" --arg login "$2" --rawfile body "$3" '{id: $id, user: {login: $login}, body: $body}'; }
# denv <case> [VAR=value ...]: the environment of the digest workflow's prepare and post steps.
denv() {
  local c=$1; shift
  env PATH="$fx/bin:$PATH" STUB_DIR="$c" GH_TOKEN="$ghtok" GATE_APP_SLUG="$dbot" AGENT_GATE_MODEL=test-model DIGEST_STATE="$c/dstate" \
    GITHUB_OUTPUT="$c/dgh_output" "$@"
}
# run_digest <case> [VAR=value ...]: what the workflow does: digest prepare, the summary step, digest finish.
# finish is skipped when prepare fails, and $rc is the status of the last half that ran. The summary step
# is not run. What it gave finish is DSUM_OUTCOME, DSUM_OUTPUT and DSUM_LOG (a kind for make_log), each
# empty unless set. finish's DIGEST_SUMMARY_ASKED is prepare's summarise output, or DSUM_ASKED when set.
# digest_script, when set, is the digest to run.
run_digest() {
  local c=$1 asked log=''; shift; rc=0
  : >"$c/dgh_output"
  denv "$c" "$@" "${digest_script:-$digest}" prepare o/r 9 >"$c/out" 2>"$c/err" || rc=$?
  (( rc == 0 )) || return 0
  asked=$(sed -n 's/^summarise=//p' "$c/dgh_output" | tail -n 1)
  [[ -z ${DSUM_ASKED+x} ]] || asked=$DSUM_ASKED
  [[ -z ${DSUM_LOG:-} ]] || log=$(make_log "$c" "$DSUM_LOG")
  denv "$c" DIGEST_SUMMARY_ASKED="$asked" DIGEST_SUMMARY_OUTCOME="${DSUM_OUTCOME:-}" DIGEST_SUMMARY_OUTPUT="${DSUM_OUTPUT:-}" \
    DIGEST_SUMMARY_LOG="$log" "$@" "${digest_script:-$digest}" finish o/r 9 >>"$c/out" 2>>"$c/err" || rc=$?
}
# run_dhalf <case> <prepare|finish> [VAR=value ...]: one half alone, with the environment of its step.
run_dhalf() {
  local c=$1 half=$2; shift 2; rc=0
  [[ $half != prepare ]] || : >"$c/dgh_output"
  denv "$c" "$@" "$digest" "$half" o/r 9 >"$c/out" 2>"$c/err" || rc=$?
}
dbody() { # the comment the digest wrote, by POST or by PATCH
  local f
  for f in "$1"/body.POST.repos_o_r_issues_9_comments "$1"/body.PATCH.repos_o_r_issues_comments_*; do
    if [[ -f $f ]]; then jq -r .body "$f"; fi
  done
}
dline() { dbody "$1" | grep -qxF -- "$2"; }
dwrites() { grep -cE '^(POST|PATCH|DELETE) ' "$1/log" 2>/dev/null || true; }

# One PR the gate let through, one the owner signed off, one with no gate comment, a PR with two commits,
# a direct push and a commit whose only PR is still open.
c=$(dnew)
dcommit "$c" 1 'fix the retry timer'; dlink "$c" 1 12 'fix the retry timer'
dcommit "$c" 2 'fix the retry timer again'; dlink "$c" 2 12 'fix the retry timer'
dcommit "$c" 3 'move the guard'; dlink "$c" 3 13 'move the guard'
dcommit "$c" 4 'tidy the readme'; dlink "$c" 4 14 'tidy the readme'
dcommit "$c" 5 $'hotfix the config\n\nwith a body'
dcommit "$c" 6 'not merged yet'; dlink "$c" 6 30 'not merged yet' open
dseal "$c"
dgate "$c" 12 "$fx/outcome-auto.json" --head aaaa1111aaaa
dgate "$c" 13 "$fx/outcome-fresh.json" --head bbbb2222bbbb
run_digest "$c"
dwant_rc "a digest on a new PR" "$c" 0
dcheck "creates the comment when there is none: one POST" test "$(grep -cx 'POST repos/o/r/issues/9/comments' "$c/log")" -eq 1
dcheck "creates the comment when there is none: nothing else is written" test "$(dwrites "$c")" -eq 1
dcheck "the first line is the digest marker" test "$(dbody "$c" | head -n 1)" = '<!-- agent-gate-digest -->'
dcheck "merged without you" dline "$c" '- [#12](https://github.com/o/r/pull/12) `fix the retry timer`: nothing flagged it, and its proof is in the `## Verification` section of the PR.'
dcheck "signed off, with the reason and the short sha" dline "$c" '- [#13](https://github.com/o/r/pull/13) `move the guard`: you signed off at `bbbb222`. It was flagged because it changes protected files (`review/x`).'
dcheck "a PR with no check is 'No gate record'" dline "$c" '- [#14](https://github.com/o/r/pull/14) `tidy the readme`: the gate left no record.'
dcheck "a PR merged by two commits is listed once" test "$(dbody "$c" | grep -c '^- \[#12\]')" -eq 1
dcheck "the digest reads each PR's state from the app's check" grep -qxF "$(dchecks_of 13)" "$c/log"
dcheck_not "the digest reads no merged PR's comments" grep -qE '^GET repos/o/r/issues/1[234]/comments' "$c/log"
dcheck "a PR merged by two commits is read once" test "$(grep -cx 'GET repos/o/r/pulls/12' "$c/log")" -eq 1
dcheck "a PR merged by two commits has its checks read once" test "$(grep -cxF "$(dchecks_of 12)" "$c/log")" -eq 1
dcheck "a direct push is listed with its short sha and first line" dline "$c" '- `ab00005` `hotfix the config`'
dcheck "a commit whose PR isn't merged is listed too" dline "$c" '- `ab00006` `not merged yet`'
dcheck_not "an open PR is not listed as merged" dline "$c" '- [#30](https://github.com/o/r/pull/30) `not merged yet`: the gate left no record.'
dcheck "the headings, in order, the summary first" bash -c '[[ $(grep "^### " <<<"$1" | tr "\n" "|") == "### What this release brings|### Merged without you|### Signed off by you|### No gate record|### Commits with no PR|" ]]' _ "$(dbody "$c")"
dcheck "no summary step ran, so the summary could not be written" dline "$c" 'The summary could not be written.'
dcheck "the PR is read once and the compare is asked for the right range" grep -qx "GET repos/o/r/compare/main...$dhead?per_page=100&page=1" "$c/log"
dcheck "the token is not in the comment" bash -c '! grep -qF "$1" "$2"' _ "$ghtok" "$c/body.POST.repos_o_r_issues_9_comments"

# The check's name follows the merged PR's base: dev's name, or the default branch's for a PR merged into it.
c=$(dnew); dcommit "$c" 1 'a'; dlink "$c" 1 12 'a'; dcommit "$c" 2 'b'; dlink "$c" 2 16 'b'; dseal "$c"
jq -n --arg h "$(phead 16)" '{number: 16, head: {sha: $h}, base: {ref: "main"}}' >"$c/dpull.16.json"
dgate "$c" 12 "$fx/outcome-auto.json"
dcheck_run "$c" 16 "$dbot" "$(dstate "$fx/outcome-auto.json" 16)" 30 'risk-gate verdict (main)'
dcheck_run "$c" 16 "$dbot" "$(dstate "$fx/outcome-flagged.json" 16)" 31
run_digest "$c"
dwant_rc "the name follows the merged PR's base" "$c" 0
dcheck "the name follows the merged PR's base: a PR merged into dev is read under dev's name" grep -qxF "$(dchecks_of 12)" "$c/log"
dcheck "the name follows the merged PR's base: one merged into the default branch under that branch's" \
  grep -qxF "$(dchecks_of 16 "$(jq -rn '"risk-gate verdict (main)" | @uri')")" "$c/log"
dcheck "the name follows the merged PR's base: the state under that name is the one shown" dline "$c" '- [#16](https://github.com/o/r/pull/16) `b`: nothing flagged it, and its proof is in the `## Verification` section of the PR.'
# A merged PR whose answer has no head or base stops the digest.
c=$(dnew); dcommit "$c" 1 'a'; dlink "$c" 1 12 'a'; dseal "$c"
echo '{"number": 12}' >"$c/dpull.12.json"
run_digest "$c"
dwant_nonzero "a merged PR in a shape I don't know"
dcheck "a merged PR in a shape I don't know: writes nothing" test "$(dwrites "$c")" -eq 0
# Without the app's slug the digest can't tell whose checks and comments to trust.
c=$(dnew); dcommit "$c" 1 'a'; dlink "$c" 1 12 'a'; dseal "$c"
run_digest "$c" GATE_APP_SLUG=
dwant_nonzero "no app slug"
dcheck "no app slug: says so" grep -qF 'GATE_APP_SLUG is not set' "$c/err"
dcheck "no app slug: reads and writes nothing" test ! -s "$c/log"

# An existing digest comment by the app is updated, the newest one if there are several.
c=$(dnew); dcommit "$c" 1 'a change'; dlink "$c" 1 12 'a change'; dseal "$c"
printf '%s\n' '<!-- agent-gate-digest -->' 'old' >"$c/old.md"
{ bot_comment 40 "${dbot}[bot]" "$c/old.md"; bot_comment 55 "${dbot}[bot]" "$c/old.md"; } | jq -s '.' >"$c/comments.9.json"
run_digest "$c"
dwant_rc "a digest with one already there" "$c" 0
dcheck "updates the newest digest comment" grep -qx 'PATCH repos/o/r/issues/comments/55' "$c/log"
dcheck_not "updates only one comment" grep -qx 'PATCH repos/o/r/issues/comments/40' "$c/log"
dcheck_not "makes no new comment when one is there" grep -qx 'POST repos/o/r/issues/9/comments' "$c/log"
dcheck "the update holds the new digest" dline "$c" '- [#12](https://github.com/o/r/pull/12) `a change`: the gate left no record.'

# Only the app's comment whose first line is exactly the marker counts. A digest an older workflow
# posted as github-actions[bot] is left alone.
c=$(dnew); dcommit "$c" 1 'a change'; dlink "$c" 1 12 'a change'; dseal "$c"
printf '%s\n' '<!-- agent-gate-digest -->' 'forged' >"$c/forged.md"
printf '%s\n' 'hello' '<!-- agent-gate-digest -->' >"$c/second-line.md"
printf '%s\n' '<!-- agent-gate-digest extra -->' 'close' >"$c/close.md"
printf '%s\n' '<!-- agent-gate -->' '' 'a gate comment' >"$c/gate.md"
{ bot_comment 50 'someone' "$c/forged.md"; bot_comment 51 "$dbot" "$c/forged.md"; bot_comment 52 "${dbot}[bot]x" "$c/forged.md"
  bot_comment 53 "${dbot}[bot]" "$c/second-line.md"; bot_comment 54 "${dbot}[bot]" "$c/close.md"
  bot_comment 56 "${dbot}[bot]" "$c/gate.md"; bot_comment 57 'github-actions[bot]' "$c/forged.md"; } | jq -s '.' >"$c/comments.9.json"
run_digest "$c"
dwant_rc "a digest with only other comments around" "$c" 0
dcheck "a digest comment by another author is not updated" test "$(grep -c '^PATCH ' "$c/log" || true)" -eq 0
dcheck "the digest finds its own comment by the app's login" test "$(grep -cx 'POST repos/o/r/issues/9/comments' "$c/log")" -eq 1

# A failed call exits non-zero and writes nothing.
dfailcase() { # dfailcase <name> <failing call>
  c=$(dnew)
  dcommit "$c" 1 'a'; dlink "$c" 1 12 'a'; dcommit "$c" 2 'b'; dlink "$c" 2 13 'b'; dseal "$c"
  dgate "$c" 12 "$fx/outcome-auto.json"
  run_digest "$c" "STUB_FAIL=$2"
  dwant_nonzero "$1" 
  dcheck "$1: no partial digest" test "$(grep -cE '^(POST|PATCH|DELETE) ' "$c/log")" -eq 0
  dcheck "$1: the call was made" grep -qxF -- "$2" "$c/log"
}
dfailcase "the PR can't be read" 'GET repos/o/r/pulls/9'
dfailcase "the compare fails" "GET repos/o/r/compare/main...$dhead?per_page=100&page=1"
dfailcase "a commit's PRs can't be read" "GET repos/o/r/commits/$(dsha 2)/pulls"
dfailcase "a merged PR can't be read" 'GET repos/o/r/pulls/13'
dfailcase "a merged PR's checks can't be read" "$(dchecks_of 13)"
dfailcase "the digest PR's comments can't be read" 'GET repos/o/r/issues/9/comments'
c=$(dnew); dcommit "$c" 1 'a'; dlink "$c" 1 12 'a'; dseal "$c"
run_digest "$c" 'STUB_FAIL=POST repos/o/r/issues/9/comments'
dwant_nonzero "the write itself fails"
c=$(dnew); dcommit "$c" 1 'a'; dlink "$c" 1 12 'a'; dseal "$c"
printf '%s\n' '<!-- agent-gate-digest -->' 'old' >"$c/old.md"; bot_comment 55 "${dbot}[bot]" "$c/old.md" | jq -s '.' >"$c/comments.9.json"
run_digest "$c" 'STUB_FAIL=PATCH repos/o/r/issues/comments/55'
dwant_nonzero "the update itself fails"
c=$(dnew); dcommit "$c" 1 'a'; dseal "$c"; echo 'not json' >"$c/compare.1.json"
run_digest "$c"
dwant_nonzero "an answer that isn't JSON"
dcheck "an answer that isn't JSON: writes nothing" test "$(dwrites "$c")" -eq 0
c=$(dnew); dcommit "$c" 1 'a'; dseal "$c"; echo '[]' >"$c/pulls.$(dsha 1).json"; echo '{"x": 1}' >"$c/pulls.$(dsha 1).json"
run_digest "$c"
dwant_nonzero "the PRs of a commit in a shape I don't know"
dcheck "the PRs of a commit in a shape I don't know: writes nothing" test "$(dwrites "$c")" -eq 0
for half in prepare finish; do
  for bad in '' 'o/r' 'o/r 9 extra' 'not-a-repo 9' 'o/r nine' 'o/r 0'; do
    rc=0; env PATH="$fx/bin:$PATH" STUB_DIR="$tmp" GH_TOKEN="$ghtok" "$digest" "$half" $bad >/dev/null 2>&1 || rc=$?
    dwant_nonzero "the arguments '$half $bad'"
  done
done
# digest with no half prints the usage line and fails.
c=$(dnew); dcommit "$c" 1 'a'; dlink "$c" 1 12 'a'; dseal "$c"
rc=0; env PATH="$fx/bin:$PATH" STUB_DIR="$c" GH_TOKEN="$ghtok" "$digest" o/r 9 >"$c/out" 2>"$c/err" || rc=$?
dwant_nonzero "digest with no half, 'digest o/r 9', fails"
dcheck "digest with no half: the usage line names the two halves" grep -qxF 'digest: usage: digest prepare|finish <owner/repo> <pr>' "$c/err"
dcheck "digest with no half: reads and writes nothing" test ! -s "$c/log"

# Commits and PRs with no text: each is still listed, with words where the text would be.
c=$(dnew)
dcommit "$c" 1 ''
dcommit "$c" 2 $'\n\nbody under a blank subject'
dcommit "$c" 3 '   '
dcommit_raw "$c" 4 '{}'
dcommit_raw "$c" 5 '{"message": null}'
dcommit "$c" 6 'a change'; dlink "$c" 6 51 ''
dcommit_raw "$c" 7 '{"message": ""}'; dlink_json "$c" 7 '{"number": 52, "title": null, "html_url": "https://github.com/o/r/pull/52", "merged_at": "2026-12-16T00:00:00Z"}'
dcommit "$c" 8 ''; dlink_json "$c" 8 '{"number": 53, "html_url": "https://github.com/o/r/pull/53", "merged_at": "2026-12-16T00:00:00Z"}'
dcommit "$c" 9 'b'; dlink "$c" 9 54 '   '
dseal "$c"
run_digest "$c"
dwant_rc "commits and PRs with no text" "$c" 0
dcheck "an empty message is listed" dline "$c" '- `ab00001` `(no message)`'
dcheck "a blank first line is listed" dline "$c" '- `ab00002` `(no message)`'
dcheck "a message of spaces is listed" dline "$c" '- `ab00003` `(no message)`'
dcheck "a commit with no message key is listed" dline "$c" '- `ab00004` `(no message)`'
dcheck "a commit with a null message is listed" dline "$c" '- `ab00005` `(no message)`'
dcheck "an empty PR title is listed" dline "$c" '- [#51](https://github.com/o/r/pull/51) `(no title)`: the gate left no record.'
dcheck "a null PR title is listed" dline "$c" '- [#52](https://github.com/o/r/pull/52) `(no title)`: the gate left no record.'
dcheck "a PR with no title key is listed" dline "$c" '- [#53](https://github.com/o/r/pull/53) `(no title)`: the gate left no record.'
dcheck "a PR titled with spaces is listed" dline "$c" '- [#54](https://github.com/o/r/pull/54) `(no title)`: the gate left no record.'
dcheck "an empty message with a PR is not a commit with no PR" bash -c '! grep -q "ab00007\|ab00008" <<<"$1"' _ "$(dbody "$c")"

# One commit with an empty message, as git allows with --allow-empty-message.
c=$(dnew); dcommit "$c" 1 ''; dseal "$c"
run_digest "$c"
dwant_rc "a commit with an empty message and nothing else" "$c" 0
dcheck "a commit with an empty message and nothing else is listed" dline "$c" '- `ab00001` `(no message)`'

# gh api --paginate prints one JSON array per page, one after the other. The digest joins them.
c=$(dnew)
dcommit "$c" 1 'a'; dcommit "$c" 2 'b'; dseal "$c"
pr_json() { jq -c -n --argjson n "$1" '{number: $n, title: "pr \($n)", html_url: "https://github.com/o/r/pull/\($n)", merged_at: "2026-12-16T00:00:00Z"}'; }
{ printf '[%s]\n' "$(pr_json 12)"; printf '[%s]\n' "$(pr_json 13)"; } >"$c/pulls.$(dsha 1).json"
printf '[%s][%s]' "$(pr_json 14)" "$(pr_json 15)" >"$c/pulls.$(dsha 2).json"
# PR 15's check runs come a page at a time: another app's on the first page, the app's on the second.
mkdir -p "$c/checks"
{ jq -c -n --arg n "$vname" '{total_count: 2, check_runs: [{id: 30, name: $n, status: "completed", app: {slug: "github-actions"}, output: {text: "{\"v\":2}"}}]}'
  jq -c -n --arg n "$vname" --arg s "$dbot" --arg t "$(dstate "$fx/outcome-auto.json" 15)" '{total_count: 2, check_runs: [{id: 31, name: $n, status: "completed", app: {slug: $s}, output: {text: $t}}]}'
} >"$c/checks/$(phead 15).json"
printf '%s\n' '<!-- agent-gate-digest -->' 'old' >"$c/old.md"
bot_comment 3 'someone' "$c/old.md" | jq -s -c '.' >"$c/comments.9.json"
bot_comment 55 "${dbot}[bot]" "$c/old.md" | jq -s -c '.' >>"$c/comments.9.json"
run_digest "$c"
dwant_rc "lists that arrive a page at a time" "$c" 0
dcheck "pages of a commit's PRs are joined" test "$(dbody "$c" | grep -c '^- \[#1[2345]\]')" -eq 4
dcheck "pages of a PR's check runs are joined" dline "$c" '- [#15](https://github.com/o/r/pull/15) `pr 15`: nothing flagged it, and its proof is in the `## Verification` section of the PR.'
dcheck "pages of the digest PR's comments are joined" grep -qx 'PATCH repos/o/r/issues/comments/55' "$c/log"
c=$(dnew)
hostile_title=$'`x` @someone ](http://x) line1\nline2 --> <!-- agent-gate-digest -->'
dcommit "$c" 1 'a'; dlink "$c" 1 21 "$hostile_title"
dcommit "$c" 2 'b'; dlink "$c" 2 22 'plain title'
dcommit "$c" 3 $'`c` @bob ](http://z) --> x\n## injected heading'
jq -n '{tier: "owner", pass: true, reasons: [{code: "path", detail: "touches a`b\n@x ](http://y) <!-- x -->"}], signoff: "fresh",
        record: {files: {}, reasons: ["path"]}, classify_paths: null, needs_review: false, labels: {add: [], remove: []}}' >"$c/hostile-outcome.json"
dgate "$c" 22 "$c/hostile-outcome.json" --head bbbb2222bbbb
dseal "$c"
run_digest "$c"
dwant_rc "hostile text" "$c" 0
dcheck "a hostile title: one line, nothing active" dline "$c" "- [#21](https://github.com/o/r/pull/21) \`'x' @${zwsp}someone ](http://x) line1 line2 --> <!-- agent-gate-digest -->\`: the gate left no record."
dcheck "a hostile reason: one line, nothing active" dline "$c" "- [#22](https://github.com/o/r/pull/22) \`plain title\`: you signed off at \`bbbb222\`. It was flagged because it changes protected files (\`a'b @${zwsp}x ](http://y) <!-- x -->\`)."
dcheck "a hostile commit message: its first line only, nothing active" dline "$c" "- \`ab00003\` \`'c' @${zwsp}bob ](http://z) --> x\`"
dcheck_not "the second line of a message is not a heading" dline "$c" '## injected heading'
dcheck "only the first line is a comment marker" test "$(dbody "$c" | grep -c '^<!--')" -eq 1
dcheck "there is one h2 and five h3" test "$(dbody "$c" | grep -c '^## ')-$(dbody "$c" | grep -c '^### ')" = '1-5'
dcheck "every line is a marker, heading, list item, count, None or the summary's failure line" bash -c '! grep -vE "^(<!-- agent-gate-digest -->|## |### |- |None\.|The summary could not be written\.|[0-9]+ PRs? reached |No PR reached |$)" <<<"$1"' _ "$(dbody "$c")"

# Whose check counts, which is the newest, and what an older gate's comment is.
c=$(dnew)
for i in 1 2 3 4 5 6 7; do dcommit "$c" "$i" "change $i"; dlink "$c" "$i" "$((40 + i))" "change $i"; done
dseal "$c"
dgate_old "$c" 41 auto 1111111
dgate "$c" 42 "$fx/outcome-auto.json" --head 2222222
dcheck_run "$c" 43 github-actions "$(dstate "$fx/outcome-auto.json" 43)"
dcheck_run "$c" 44 "$dbot" '{not json'
# 45: an owner-tier state, then a newer auto one on the same head.
dcheck_run "$c" 45 "$dbot" "$(dstate "$fx/outcome-flagged.json" 45)" 30
dcheck_run "$c" 45 "$dbot" "$(dstate "$fx/outcome-auto.json" 45)" 31
dcheck_run "$c" 46 "$dbot" '{"tier":"auto","reasons":[],"signoff":"none","record":null,"head":"6666666","pr":46}'
dcheck_run "$c" 47 "$dbot" "$(dstate "$fx/outcome-auto.json" 99)"
run_digest "$c"
dwant_rc "the kinds of gate record" "$c" 0
dcheck "a PR with only an old comment marker is 'No gate record'" dline "$c" '- [#41](https://github.com/o/r/pull/41) `change 1`: the gate left no record.'
dcheck_not "a PR with only an old comment marker: its comments are not read" grep -qx 'GET repos/o/r/issues/41/comments' "$c/log"
dcheck "a check by another app is 'No gate record'" dline "$c" '- [#43](https://github.com/o/r/pull/43) `change 3`: the gate left no record.'
dcheck "an unreadable state is 'No gate record', and the digest still posts" dline "$c" "- [#44](https://github.com/o/r/pull/44) \`change 4\`: the gate's record can't be read."
dcheck "an unreadable state: it is listed under No gate record" bash -c '[[ $(sed -n "/^### No gate record\$/,/^### /p" <<<"$1") == *"[#44]"* ]]' _ "$(dbody "$c")"
dcheck "the newest check wins" dline "$c" '- [#45](https://github.com/o/r/pull/45) `change 5`: nothing flagged it, and its proof is in the `## Verification` section of the PR.'
dcheck "the app's v2 auto state is merged without you" dline "$c" '- [#42](https://github.com/o/r/pull/42) `change 2`: nothing flagged it, and its proof is in the `## Verification` section of the PR.'
dcheck "a state with no version is no gate record" dline "$c" '- [#46](https://github.com/o/r/pull/46) `change 6`: the gate left no record.'
dcheck "a state that names another PR is no gate record" dline "$c" '- [#47](https://github.com/o/r/pull/47) `change 7`: the gate left no record.'
c=$(dnew)
for i in 1 2; do dcommit "$c" "$i" "change $i"; dlink "$c" "$i" "$((40 + i))" "change $i"; done
dseal "$c"
dgate_old "$c" 41 auto 1111111
dgate_old "$c" 42 owner 2222222
run_digest "$c"
dwant_rc "all report-only" "$c" 0
dcheck "all report-only: an auto comment is under no gate record" dline "$c" '- [#41](https://github.com/o/r/pull/41) `change 1`: the gate left no record.'
dcheck "all report-only: an owner comment is under no gate record" dline "$c" '- [#42](https://github.com/o/r/pull/42) `change 2`: the gate left no record.'
dcheck "all report-only: nothing is merged without you or signed off" bash -c '[[ $1 == *$'"'"'### Merged without you\n\nNone.\n\n### Signed off by you\n\nNone.\n'"'"'* ]]' _ "$(dbody "$c")"

# A comment over the size limit: as many as fit, then a line with how many were left out.
c=$(dnew)
long=$(jq -n -r '"t" * 700')
for i in $(seq 1 100); do dcommit "$c" "$i" "change $i"; dlink "$c" "$i" "$((100 + i))" "$long"; done
dcommit "$c" 101 'a push with no PR'
dseal "$c"
run_digest "$c"
dwant_rc "a very long digest" "$c" 0
dcheck "a very long digest: under GitHub's limit" test "$(jq '.body | length' "$c/body.POST.repos_o_r_issues_9_comments")" -le 65536
shown=$(dbody "$c" | grep -c '^- \[#' || true)
left=$(dbody "$c" | sed -nE 's/^([0-9]+) more items? (is|are) left out.*/\1/p' || true)
dn=$((dn + 1)); [[ -n $left ]] && (( shown + left == 100 && shown >= 1 && left >= 1 )) || dbad "a very long digest: $shown PRs shown, ${left:-no} left out, want 100 in all"
dcheck "a very long digest: the commit with no PR is kept" dline "$c" '- `ab00065` `a push with no PR`'
# A digest that jq can't measure may be over the limit, so it isn't posted.
c=$(dnew); dcommit "$c" 1 'a push with no PR'; dseal "$c"; mkdir "$c/bin"
printf '#!/usr/bin/env bash\n[[ "$*" != "-R -s length "* ]] || exit 5\nexec %q "$@"\n' "$(command -v jq)" >"$c/bin/jq"; chmod +x "$c/bin/jq"
run_digest "$c" PATH="$c/bin:$fx/bin:$PATH"
dwant_rc "a digest that can't be measured" "$c" 1
dcheck "a digest that can't be measured: the log says so" grep -qxF "digest: can't measure the digest" "$c/err"
dcheck "a digest that can't be measured: nothing is written" test "$(dwrites "$c")" -eq 0

# --- the summary: digest prepare writes the model's prompt, and digest finish judges what the summary step gave.
# dsum_case: PR 12 merged without you, PR 13 signed off, each with a description, and a direct push.
dsum_case() {
  c=$(dnew)
  dcommit "$c" 1 'fix the retry timer'
  dlink_json "$c" 1 '{"number": 12, "title": "fix the retry timer", "html_url": "https://github.com/o/r/pull/12",
    "merged_at": "2026-12-16T00:00:00Z", "body": "The retry timer waits 5 s now.\n\nRun the migration first."}'
  dcommit "$c" 2 'move the guard'
  dlink_json "$c" 2 '{"number": 13, "title": "move the guard", "html_url": "https://github.com/o/r/pull/13",
    "merged_at": "2026-12-16T00:00:00Z", "body": "Moves the guard."}'
  dcommit "$c" 3 'hotfix the config'
  dseal "$c"
  dgate "$c" 12 "$fx/outcome-auto.json" --head aaaa1111aaaa
  dgate "$c" 13 "$fx/outcome-fresh.json" --head bbbb2222bbbb
}
line12='- [#12](https://github.com/o/r/pull/12) `fix the retry timer`: nothing flagged it, and its proof is in the `## Verification` section of the PR.'
good_sum='{"changes":[{"text":"The retry timer waits `5 s` now & logs LEAKME each retry.","prs":[12,13]}],"before_merge":[{"text":"Run the migration first.","prs":[12]}]}'

# prepare on a release with PRs: the prompt, the flags and the state, and no write.
dsum_case
run_dhalf "$c" prepare
dwant_rc "prepare, a release with PRs" "$c" 0
dcheck "prepare: exactly two outputs" test "$(wc -l <"$c/dgh_output" | tr -d ' ')" -eq 2
dcheck "prepare: summarise=true is the first" test "$(sed -n 1p "$c/dgh_output")" = 'summarise=true'
dcheck "prepare: claude_args is one line and starts with the model" grep -q '^claude_args=--model test-model ' "$c/dgh_output"
dcheck "prepare: claude_args is what classify --args prints for the summary schema" bash -c '
  [[ $(sed -n "s/^claude_args=//p" "$1") == "$("$2" --args test-model "$3")" ]]' _ "$c/dgh_output" "$classify" "$GATE/summary-schema.json"
dcheck "prepare: claude_args, read as a shell reads them, ends with the summary schema, compact" bash -c '
  schema=$(jq -c . "$2"); eval "set -- $(sed -n "s/^claude_args=//p" "$1")"; [[ ${@: -2:1} == --json-schema && ${@: -1} == "$schema" ]]' _ "$c/dgh_output" "$GATE/summary-schema.json"
dcheck "prepare: the prompt starts with the prompt file's first line" bash -c '[[ $(head -n 1 "$1") == "$(head -n 1 "$2")" ]]' _ "$c/dstate/prompt.txt" "$GATE/summary-prompt.md"
dcheck "prepare: the prompt holds PR 12's heading" grep -qxF '### PR #12: fix the retry timer' "$c/dstate/prompt.txt"
dcheck "prepare: the prompt holds PR 12's description" grep -qxF '> The retry timer waits 5 s now.' "$c/dstate/prompt.txt"
dcheck "prepare: the prompt holds PR 13's description" grep -qxF '> Moves the guard.' "$c/dstate/prompt.txt"
dcheck "prepare: the prompt is the prompt file, one blank line, then the PRs" bash -c '
  { cat "$1/summary-prompt.md"; echo; jq -r -L "$1" -f "$1/summary-input.jq" "$2/dstate/records.json"; } | cmp -s - "$2/dstate/prompt.txt"' _ "$GATE" "$c"
dcheck_not "prepare: the direct push is not in the prompt" grep -q 'hotfix' "$c/dstate/prompt.txt"
dcheck "prepare: the records keep each PR's description" jq -e '[.[] | {number, body}] == [{number: 12, body: "The retry timer waits 5 s now.\n\nRun the migration first."}, {number: 13, body: "Moves the guard."}]' "$c/dstate/records.json"
dcheck "prepare: the direct push is in the state" jq -e 'length == 1 and .[0].subject == "hotfix the config"' "$c/dstate/nopr.json"
dcheck "prepare: no write to GitHub" test "$(dwrites "$c")" -eq 0
dcheck_not "prepare: the digest PR's comments are not read yet" grep -qx 'GET repos/o/r/issues/9/comments' "$c/log"
dcheck "prepare: nothing printed" test ! -s "$c/out"
dcheck "prepare: the state folder is private" bash -c '[[ $(ls -ld "$1" | cut -c1-10) == drwx------ ]]' _ "$c/dstate"
dcheck "prepare: the empty folder is there, empty and private" bash -c '[[ -d $1-empty && -z $(ls -A "$1-empty") && $(ls -ld "$1-empty" | cut -c1-10) == drwx------ ]]' _ "$c/dstate"
# The default state folder is $RUNNER_TEMP/agent-digest. With neither variable, both halves fail.
dsum_case; mkdir "$c/rt"
run_dhalf "$c" prepare DIGEST_STATE= RUNNER_TEMP="$c/rt"
dwant_rc "prepare, the default state folder" "$c" 0
dcheck "prepare, the default state folder is RUNNER_TEMP/agent-digest" test -s "$c/rt/agent-digest/prompt.txt"
dcheck "prepare, the default empty folder is beside it" test -d "$c/rt/agent-digest-empty"
for half in prepare finish; do
  dsum_case
  run_dhalf "$c" "$half" DIGEST_STATE=
  dwant_nonzero "$half, no state folder"
  dcheck "$half, no state folder: says why" grep -q 'DIGEST_STATE' "$c/err"
  dcheck_not "$half, no state folder: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
done

# prepare on a release with no merged PR: no prompt and no summary section.
c=$(dnew); dcommit "$c" 1 'a push'; dcommit "$c" 2 'not merged yet'; dlink "$c" 2 30 'not merged yet' open; dseal "$c"
run_dhalf "$c" prepare
dwant_rc "prepare, no merged PR" "$c" 0
dcheck "prepare, no merged PR: summarise=false and nothing else" test "$(cat "$c/dgh_output")" = 'summarise=false'
dcheck "prepare, no merged PR: no prompt" test ! -e "$c/dstate/prompt.txt"
c=$(dnew); dcommit "$c" 1 'a push'; dseal "$c"
DSUM_ASKED=true DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=good run_digest "$c"
dwant_rc "no merged PR, with an answer in the environment anyway" "$c" 0
dcheck_not "no merged PR: no summary heading" dline "$c" '### What this release brings'
dcheck_not "no merged PR: no failure line" dline "$c" 'The summary could not be written.'
dcheck "no merged PR: the lists are there" dline "$c" '- `ab00001` `a push`'

# An unusable model name: no prompt, and finish posts with the failure line.
dsum_case
DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=good run_digest "$c" AGENT_GATE_MODEL='bad name'
dwant_rc "the model name 'bad name'" "$c" 0
dcheck "the model name 'bad name': summarise=false and nothing else" test "$(cat "$c/dgh_output")" = 'summarise=false'
dcheck "the model name 'bad name': no prompt" test ! -e "$c/dstate/prompt.txt"
dcheck "the model name 'bad name': the failure line" dline "$c" 'The summary could not be written.'
dcheck "the model name 'bad name': the lists are there" dline "$c" "$line12"
dcheck_not "the model name 'bad name': the answer in the environment is not used" grep -qF LEAKME <(dbody "$c")
dsum_case
run_digest "$c" AGENT_GATE_MODEL=
dwant_rc "no model name" "$c" 0
dcheck "no model name: summarise=false" test "$(cat "$c/dgh_output")" = 'summarise=false'
dcheck "no model name: the failure line" dline "$c" 'The summary could not be written.'

# A state folder or model folder that is there already: prepare refuses it and reads and writes nothing.
dsum_case; mkdir "$c/dstate"
run_dhalf "$c" prepare
dwant_nonzero "prepare, the state folder is there already"
dcheck "prepare, the state folder is there already: says why" grep -q 'already exists' "$c/err"
dcheck "prepare, the state folder is there already: no call to GitHub" test ! -s "$c/log"
dcheck "prepare, the state folder is there already: no output" test ! -s "$c/dgh_output"
dcheck "prepare, the state folder is there already: left empty" test -z "$(ls -A "$c/dstate")"
dsum_case; mkdir "$c/dstate-empty"; : >"$c/dstate-empty/leftover"
run_dhalf "$c" prepare
dwant_nonzero "prepare, the model's folder is not empty"
dcheck "prepare, the model's folder is not empty: no call to GitHub" test ! -s "$c/log"
dsum_case; mkdir "$c/elsewhere"; ln -s "$c/elsewhere" "$c/dstate-empty"
run_dhalf "$c" prepare
dwant_nonzero "prepare, the model's folder is a link"
dsum_case; mkdir "$c/dstate-empty"; chmod 755 "$c/dstate-empty"
run_dhalf "$c" prepare
dwant_rc "prepare, the model's folder is there but empty" "$c" 0
dcheck "prepare, the model's folder that was there already ends up private" bash -c '[[ $(ls -ld "$1" | cut -c1-10) == drwx------ ]]' _ "$c/dstate-empty"
# finish with no state, or one it can't read, exits non-zero and writes nothing.
for st in missing records-garbage nopr-missing; do
  dsum_case
  case $st in
    missing) ;;
    records-garbage) mkdir "$c/dstate"; echo 'not json' >"$c/dstate/records.json"; echo '[]' >"$c/dstate/nopr.json" ;;
    nopr-missing) mkdir "$c/dstate"; echo '[]' >"$c/dstate/records.json" ;;
  esac
  run_dhalf "$c" finish DIGEST_SUMMARY_ASKED=true DIGEST_SUMMARY_OUTCOME=success DIGEST_SUMMARY_OUTPUT="$good_sum" DIGEST_SUMMARY_LOG="$(make_log "$c" good)"
  dwant_nonzero "finish, state $st"
  dcheck_not "finish, state $st: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
done

# A good answer from a run with no tools: the summary, above the lists.
dsum_case
DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=good run_digest "$c"
dwant_rc "a good answer" "$c" 0
dcheck "a good answer: the heading" dline "$c" '### What this release brings'
dcheck "a good answer: the line under it" dline "$c" 'Written from the PR descriptions.'
dcheck "a good answer: the change, with its PR links and tags, signed off first" dline "$c" \
  '- The retry timer waits `5 s` now &amp; logs LEAKME each retry. ([#13](https://github.com/o/r/pull/13), signed off; [#12](https://github.com/o/r/pull/12), merged without you)'
dcheck "a good answer: the before-merge lead-in" dline "$c" 'Before you merge:'
dcheck "a good answer: the before-merge item" dline "$c" '- Run the migration first. ([#12](https://github.com/o/r/pull/12))'
dcheck_not "a good answer: no failure line" dline "$c" 'The summary could not be written.'
dcheck_not "a good answer: the text is cleaned once, not twice" grep -qF '&amp;amp;' <(dbody "$c")
dcheck "a good answer: the summary comes before the lists" bash -c '[[ $(grep "^### " <<<"$1" | head -n 2 | tr "\n" "|") == "### What this release brings|### Merged without you|" ]]' _ "$(dbody "$c")"
dcheck "a good answer: the lists are there" dline "$c" "$line12"
dcheck "a good answer: one write" test "$(dwrites "$c")" -eq 1
dcheck "a good answer: the first line is the digest marker" test "$(dbody "$c" | head -n 1)" = '<!-- agent-gate-digest -->'

# A length that can't be measured says nothing about the summary, so the digest isn't posted without it.
dsum_case; mkdir "$c/bin"
printf '#!/usr/bin/env bash\n[[ "$*" != "-R -s length "* ]] || ! mkdir "%s/failed" 2>/dev/null || exit 5\nexec %q "$@"\n' "$c" "$(command -v jq)" >"$c/bin/jq"; chmod +x "$c/bin/jq"
DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=good run_digest "$c" PATH="$c/bin:$fx/bin:$PATH"
dwant_rc "a length that fails once, with a summary" "$c" 1
dcheck "a length that fails once: the log says so" grep -qxF "digest: can't measure the digest" "$c/err"
dcheck "a length that fails once: nothing is written" test "$(dwrites "$c")" -eq 0

# Every way the summary fails posts the digest with the failure line, and exits 0.
# dsum_fail <name> <why> [VAR=value ...]: DSUM_* in front of the call set what the summary step gave. why is
# "step" when finish must refuse the step's result, "output" when it must refuse the output, and "render"
# when finish passes the answer on and digest.jq finds nothing usable in it.
dsum_fail() {
  local name=$1 why=$2; shift 2
  dsum_case
  run_digest "$c" "$@"
  dwant_rc "summary fails, $name" "$c" 0
  case $why in
    step)   dcheck "summary fails, $name: finish refused the step's result" grep -q 'did not give an answer from a run with no tools' "$c/err" ;;
    output) dcheck "summary fails, $name: finish refused the output" grep -q 'output is not one JSON object' "$c/err" ;;
    render) dcheck_not "summary fails, $name: finish passed the answer on" grep -qE 'did not give an answer|not one JSON object' "$c/err" ;;
  esac
  dcheck_not "summary fails, $name: the render did not fail" grep -q 'did not render' "$c/err"
  dcheck "summary fails, $name: the heading" dline "$c" '### What this release brings'
  dcheck "summary fails, $name: the failure line" dline "$c" 'The summary could not be written.'
  dcheck_not "summary fails, $name: nothing the model said" grep -qF LEAKME <(dbody "$c")
  dcheck_not "summary fails, $name: no before-merge list" dline "$c" 'Before you merge:'
  dcheck "summary fails, $name: the lists are there" dline "$c" "$line12"
  dcheck "summary fails, $name: one write" test "$(dwrites "$c")" -eq 1
}
DSUM_OUTCOME=failure DSUM_OUTPUT=$good_sum DSUM_LOG=good dsum_fail "outcome failure" step
DSUM_OUTCOME=cancelled DSUM_OUTPUT=$good_sum DSUM_LOG=good dsum_fail "outcome cancelled" step
DSUM_OUTCOME=skipped DSUM_OUTPUT=$good_sum DSUM_LOG=good dsum_fail "outcome skipped" step
DSUM_OUTCOME=Success DSUM_OUTPUT=$good_sum DSUM_LOG=good dsum_fail "outcome Success is not success" step
dsum_fail "no summary step at all" step
DSUM_OUTCOME=success DSUM_OUTPUT='not json LEAKME' DSUM_LOG=good dsum_fail "output that is not JSON" output
DSUM_OUTCOME=success DSUM_OUTPUT= DSUM_LOG=good dsum_fail "empty output" output
DSUM_OUTCOME=success DSUM_OUTPUT="$good_sum $good_sum" DSUM_LOG=good dsum_fail "two JSON documents" output
DSUM_OUTCOME=success DSUM_OUTPUT="$good_sum junk" DSUM_LOG=good dsum_fail "an answer then junk" output
DSUM_OUTCOME=success DSUM_OUTPUT="[$good_sum]" DSUM_LOG=good dsum_fail "a list" output
DSUM_OUTCOME=success DSUM_OUTPUT='"LEAKME"' DSUM_LOG=good dsum_fail "a string" output
DSUM_OUTCOME=success DSUM_OUTPUT='{"changes":[{"text":"LEAKME \ud800 x","prs":[12]}],"before_merge":[]}' DSUM_LOG=good dsum_fail "a lone surrogate in a text" output
DSUM_OUTCOME=success DSUM_OUTPUT='{"changes":[{"text":"LEAKME","prs":[99]}],"before_merge":[{"text":"LEAKME","prs":[12]}]}' DSUM_LOG=good dsum_fail "an answer citing only PR 99" render
DSUM_OUTCOME=success DSUM_OUTPUT='{"answer":"no","lasting":"no","reason":"LEAKME"}' DSUM_LOG=good dsum_fail "an answer in another shape" render
DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=tool dsum_fail "a log whose tools hold Bash" step
DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=mcp dsum_fail "a log with an MCP server" step
DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=notjson dsum_fail "a log that is not JSON" step
DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=missing dsum_fail "no log file" step
DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum dsum_fail "no log path" step
DSUM_ASKED=false DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=good dsum_fail "asked false, with a good answer supplied" step
DSUM_ASKED= DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=good dsum_fail "asked empty, with a good answer supplied" step
# A render that fails with the answer: the digest is rendered again without it.
dsum_case; cp -R "$GATE" "$c/gate-copy"
sed 's/^\["Merged without you"/(if (($ARGS.named.summary \/\/ [null])[0] | type) == "object" then error("broken on purpose") else . end) | &/' \
  "$GATE/digest.jq" >"$c/gate-copy/digest.jq"
dcheck "the broken copy of digest.jq is broken" bash -c '! cmp -s "$1/digest.jq" "$2/gate-copy/digest.jq"' _ "$GATE" "$c"
digest_script=$c/gate-copy/digest DSUM_OUTCOME=success DSUM_OUTPUT=$good_sum DSUM_LOG=good run_digest "$c"
dwant_rc "a render that fails with the answer" "$c" 0
dcheck "a render that fails with the answer: the failure line" dline "$c" 'The summary could not be written.'
dcheck "a render that fails with the answer: the lists are there" dline "$c" "$line12"

# A description of over 1 MB, more than one command-line argument may hold, still gives a digest.
c=$(dnew); dcommit "$c" 1 'a huge description'
head -c 1200000 /dev/zero | tr '\0' 'a' >"$c/huge-body.txt"
jq -n --rawfile b "$c/huge-body.txt" '[{number: 12, title: "a huge description", html_url: "https://github.com/o/r/pull/12",
  merged_at: "2026-12-16T00:00:00Z", body: $b}]' >"$c/pulls.$(dsha 1).json"
dseal "$c"
DSUM_OUTCOME=success DSUM_OUTPUT='{"changes":[{"text":"A huge description.","prs":[12]}],"before_merge":[]}' DSUM_LOG=good run_digest "$c"
dwant_rc "a description of 1,200,000 characters" "$c" 0
dcheck "a description of 1,200,000 characters: the record keeps it whole" jq -e '.[0].body | length == 1200000' "$c/dstate/records.json"
dcheck "a description of 1,200,000 characters: the prompt is written" grep -qxF '### PR #12: a huge description' "$c/dstate/prompt.txt"
dcheck "a description of 1,200,000 characters: the PR is listed" dline "$c" '- [#12](https://github.com/o/r/pull/12) `a huge description`: the gate left no record.'
dcheck "a description of 1,200,000 characters: the summary is there" dline "$c" '- A huge description. ([#12](https://github.com/o/r/pull/12), no gate record)'

# The model's text can't change the comment's structure.
for hostile in '<!-- agent-gate-digest -->' '[x](http://e) @bob'; do
  dsum_case
  ans=$(jq -c -n --arg t "$hostile" '{changes: [{text: $t, prs: [12]}], before_merge: []}')
  DSUM_OUTCOME=success DSUM_OUTPUT=$ans DSUM_LOG=good run_digest "$c"
  dwant_rc "a model text of '$hostile'" "$c" 0
  dcheck "a model text of '$hostile': the first line is still the digest marker" test "$(dbody "$c" | head -n 1)" = '<!-- agent-gate-digest -->'
  dcheck "a model text of '$hostile': one line starts a comment" test "$(dbody "$c" | grep -c '^<!--')" -eq 1
  dcheck "a model text of '$hostile': the summary is there" dline "$c" 'Written from the PR descriptions.'
  dcheck "a model text of '$hostile': the PR link after it" bash -c 'grep -qF " ([#12](https://github.com/o/r/pull/12), merged without you)" <<<"$1"' _ "$(dbody "$c")"
  if [[ $hostile == '<!--'* ]]; then
    dcheck "a model text of an HTML comment shows as text" dline "$c" '- &lt;!-- agent-gate-digest --> ([#12](https://github.com/o/r/pull/12), merged without you)'
  else
    dcheck "a model text of a link: no live link" grep -qF 'x] (http:' <(dbody "$c")
    dcheck_not "a model text of a mention: no live mention" grep -qF '@bob' <(dbody "$c")
    dcheck "a model text of a mention: the name is still there" grep -qF "@${zwsp}bob" <(dbody "$c")
  fi
done

# --- the digest workflow, read as text.
wf=$GATE/../workflows/digest.yml
step_of "$wf" app >"$tmp/dstep-app"
step_of "$wf" prepare >"$tmp/dstep-prepare"; step_of "$wf" summary >"$tmp/dstep-summary"; step_of "$wf" post >"$tmp/dstep-post"
for f in app prepare summary post; do dcheck "workflow: the $f step is there" test -s "$tmp/dstep-$f"; done
dcheck "workflow: the steps are app, prepare, summary, post, in order" bash -c '
  [[ $(grep -E "^      (- |  )id: " "$1" | sed "s/.*id: //" | paste -sd, -) == app,prepare,summary,post ]]' _ "$wf"
dwf_text() { grep -vE '^[[:space:]]*(#|$)' "$wf"; }   # the workflow's text: no blank line, no comment line
dcheck "workflow: the trigger is pull_request_target on main and master" test "$(dwf_text | sed -n '/^on:/,/^permissions:/p' | paste -sd'|' -)" = \
  'on:|  pull_request_target:|    types: [opened, synchronize, reopened]|    branches: [main, master]|permissions: {}'
dcheck "workflow: the workflow has no workflow-level permission" test "$(grep -c '^permissions:' "$wf")-$(grep -cxF 'permissions: {}' "$wf")" = 1-1
dcheck "workflow: the job's own token may read the contents and nothing else" test \
  "$(dwf_text | awk '/^    permissions:$/ {p = 1; next} p && /^      [^ ]/ {print; next} {p = 0}' | paste -sd'|' -)" = '      contents: read'
dcheck_not "workflow: the checkout has no ref" grep -qE '^[[:space:]]*ref:' "$wf"
dcheck "workflow: the checkout takes the gate's folder and keeps no credentials" bash -c '
  grep -qxF "          sparse-checkout: .github/agent-gate" "$1" && grep -qxF "          persist-credentials: false" "$1"' _ "$wf"
dcheck "workflow: the job names the agent-verdict environment" test "$(grep -cxF '    environment: agent-verdict' "$wf")" -eq 1
dcheck "workflow: a PR from a fork gets no digest" grep -qxF '    if: github.event.pull_request.head.repo.full_name == github.repository' "$wf"
dcheck "workflow: the app step is the token action" grep -qE '^        uses: actions/create-github-app-token@' "$tmp/dstep-app"
dcheck "workflow: the app step asks for checks read, pull-requests write, issues write and contents read" test \
  "$(grep -E '^          permission-' "$tmp/dstep-app" | sed 's/^ *//' | paste -sd, -)" = 'permission-checks: read,permission-pull-requests: write,permission-issues: write,permission-contents: read'
dcheck "workflow: the app step takes the client id and the key" bash -c '
  grep -qxF "          client-id: \${{ vars.AGENT_APP_CLIENT_ID }}" "$1" && grep -qxF "          private-key: \${{ secrets.AGENT_APP_KEY }}" "$1"' _ "$tmp/dstep-app"
dcheck "workflow: the key is named once in the file" test "$(grep -c 'AGENT_APP_KEY' "$wf")" -eq 1
dcheck_not "workflow: github.token is not used" bash -c 'grep -vE "^[[:space:]]*(#|\$)" "$1" | grep -qE "github\.token|GITHUB_TOKEN"' _ "$wf"
dcheck_not "workflow: the model step has neither the app's token nor the key" grep -Eq 'steps\.app|AGENT_APP_KEY|GH_TOKEN' "$tmp/dstep-summary"
dcheck "workflow: prepare is named" grep -qxF '      - name: Prepare the digest' "$tmp/dstep-prepare"
dcheck "workflow: the summary step is named" grep -qxF '      - name: Write the summary' "$tmp/dstep-summary"
dcheck "workflow: post is named" grep -qxF '      - name: Post the digest' "$tmp/dstep-post"
dcheck "workflow: prepare calls digest prepare" grep -qxF '        run: .github/agent-gate/digest prepare "$REPO" "$PR"' "$tmp/dstep-prepare"
dcheck "workflow: post calls digest finish" grep -qxF '        run: .github/agent-gate/digest finish "$REPO" "$PR"' "$tmp/dstep-post"
for s in prepare post; do
  for v in 'GH_TOKEN: ${{ steps.app.outputs.token }}' 'GATE_APP_SLUG: ${{ steps.app.outputs.app-slug }}' 'REPO: ${{ github.repository }}' 'PR: ${{ github.event.pull_request.number }}' \
           "AGENT_GATE_MODEL: \${{ vars.AGENT_GATE_MODEL || 'claude-sonnet-5-5' }}" 'DIGEST_STATE: ${{ runner.temp }}/agent-digest'; do
    dcheck "workflow: $s has $v" grep -qxF "          $v" "$tmp/dstep-$s"
  done
done
dcheck "workflow: the summary step is the base action" grep -qE '^        uses: anthropics/claude-code-action/base-action@' "$tmp/dstep-summary"
dcheck "workflow: the summary step can't fail the job" grep -qxF '        continue-on-error: true' "$tmp/dstep-summary"
dcheck "workflow: the summary step stops after 5 minutes" grep -qxF '        timeout-minutes: 5' "$tmp/dstep-summary"
dcheck "workflow: the job's timeout leaves at least 10 minutes beside the summary step's" bash -c '
  job=$(sed -n "s/^    timeout-minutes: \([0-9][0-9]*\)$/\1/p" "$1"); step=$(sed -n "s/^        timeout-minutes: \([0-9][0-9]*\)$/\1/p" "$2")
  [[ -n $job && -n $step ]] && (( job >= step + 10 ))' _ "$wf" "$tmp/dstep-summary"
dcheck "workflow: the summary step runs only when prepare asked for it" grep -qxF "        if: steps.prepare.outputs.summarise == 'true'" "$tmp/dstep-summary"
dcheck "workflow: the summary step has the model token" grep -qxF '          claude_code_oauth_token: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}' "$tmp/dstep-summary"
dcheck "workflow: the summary step reads the prompt from the state folder" grep -qxF '          prompt_file: ${{ runner.temp }}/agent-digest/prompt.txt' "$tmp/dstep-summary"
dcheck "workflow: the summary step takes prepare's flags" grep -qxF '          claude_args: ${{ steps.prepare.outputs.claude_args }}' "$tmp/dstep-summary"
dcheck "workflow: the summary step works in the empty folder beside the state folder" grep -qxF '          CLAUDE_WORKING_DIR: ${{ runner.temp }}/agent-digest-empty' "$tmp/dstep-summary"
dcheck "workflow: the summary step has CLAUDE.md files off" grep -qxF '          CLAUDE_CODE_DISABLE_CLAUDE_MDS: "1"' "$tmp/dstep-summary"
dcheck_not "workflow: the summary step has no GitHub token" grep -Eqi 'GH_TOKEN|GITHUB_TOKEN|github\.token' "$tmp/dstep-summary"
dcheck "workflow: the model token is named once in the file" test "$(grep -c 'CLAUDE_CODE_OAUTH_TOKEN' "$wf")" -eq 1
dcheck "workflow: GH_TOKEN is in prepare and post and nowhere else" bash -c '
  [[ $(grep -c "GH_TOKEN" "$1") -eq 2 && $(grep -c "GH_TOKEN" "$2") -eq 1 && $(grep -c "GH_TOKEN" "$3") -eq 1 ]]' _ "$wf" "$tmp/dstep-prepare" "$tmp/dstep-post"
dcheck "workflow: post runs after the summary step however it ended, but not after a failed prepare or a cancel" \
  grep -qxF "        if: \${{ !cancelled() && steps.prepare.outcome == 'success' }}" "$tmp/dstep-post"
for v in 'ASKED: ${{ steps.prepare.outputs.summarise }}' 'OUTCOME: ${{ steps.summary.outcome }}' \
         'OUTPUT: ${{ steps.summary.outputs.structured_output }}' 'LOG: ${{ steps.summary.outputs.execution_file }}'; do
  dcheck "workflow: post gets DIGEST_SUMMARY_${v%%:*}" grep -qxF "          DIGEST_SUMMARY_$v" "$tmp/dstep-post"
done
dcheck_not "workflow: prepare and post can't fail without failing the job" grep -q 'continue-on-error' "$tmp/dstep-prepare" "$tmp/dstep-post"
dcheck "workflow: post is the last step" bash -c '[[ $(tail -n 1 "$1") == "        run: .github/agent-gate/digest finish \"\$REPO\" \"\$PR\"" ]]' _ "$wf"
dcheck_not "workflow: the file does not say it uses no secrets, as the summary step holds one" grep -q 'uses no secrets' "$wf"
dcheck_not "workflow: every call to digest names a half" grep -qF 'digest "$REPO" "$PR"' "$wf"
dcheck_not "the GitHub token appears nowhere after the digest runs" grep -rqF "$ghtok" "$tmp"

echo "$((dn - dfail)) of $dn digest flow checks pass"
finished=1
(( fail == 0 && dfail == 0 ))

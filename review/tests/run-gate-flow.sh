#!/usr/bin/env bash
# Tests for the gate's flow: classify (the one model call), run (the whole flow the workflow calls)
# and gate-replay's use of classify. Nothing here talks to GitHub or to a model: gh is the stub in
# apply-cases/bin, and the model is flow-cases/claude, reached through GATE_CLAUDE.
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
trap 'rm -rf "$tmp"' EXIT
unset AGENT_GATE_MODE AGENT_AUTOMERGE AGENT_GATE_MODEL GATE_EVENT_ACTION GATE_EVENT_LABEL GATE_EVENT_SENDER \
  GATE_REPO_OWNER PR_HEAD_SHA LEGACY_RESULT GATE_CLAUDE GATE_CLASSIFY_TIMEOUT CLAUDE_CODE_OAUTH_TOKEN STUB_CLAUDE \
  STUB_FAIL STUB_NOT_FOUND STUB_LABEL_GONE

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
check_not() { local name=$1; shift; n=$((n + 1)); if "$@" >/dev/null 2>&1; then bad "$name"; fi; }
want_rc() { n=$((n + 1)); (( rc == $3 )) || bad "$1: exit $rc, want $3  $(head -c 300 "$2/err" 2>/dev/null | tr '\n' ' ')"; }
want_nonzero() { n=$((n + 1)); (( rc != 0 )) || bad "$1: exit 0, want non-zero"; }

new_case() { local c; c=$(mktemp -d "$tmp/case.XXXXXX"); cp "$fx"/api/* "$c/"; printf '%s' "$c"; }
# An unflagged PR: no needs-review label, so the rules ask the classifier.
plain_pr() { jq '.labels = []' "$1/pr.json" >"$1/pr2.json" && mv "$1/pr2.json" "$1/pr.json"; }
# The gate's comment: the new one, or the update of the one a sign-off left.
comment_text() { jq -r .body "$1"/body.POST.repos_o_r_issues_7_comments "$1"/body.PATCH.repos_o_r_issues_comments_* 2>/dev/null; }
marker_of() { head -n 1 | sed -e 's/^<!-- agent-gate //' -e 's/ -->$//'; }
writes() { grep -cE '^(POST|PATCH|DELETE) ' "$1/log" 2>/dev/null || true; }
claude_calls() { if [[ -f $1/claude.calls ]]; then wc -l <"$1/claude.calls" | tr -d ' '; else echo 0; fi; }
count_blocks() { grep -c '^### ' "$1" || true; }

# run_flow <case> [VAR=value ...]: the workflow's step. Output goes to <case>/out and <case>/err.
run_flow() {
  local c=$1; shift; rc=0
  env PATH="$fx/bin:$PATH" STUB_DIR="$c" STUB_TOKEN="$tok" GATE_CLAUDE="$stub" CLAUDE_CODE_OAUTH_TOKEN="$tok" \
    GH_TOKEN="$ghtok" REPO=o/r PR=7 PR_HEAD_SHA=abc123 GATE_REPO_OWNER=owner LEGACY_RESULT=success \
    AGENT_GATE_MODEL=test-model "$@" "${flow_script:-$run}" >"$c/out" 2>"$c/err" || rc=$?
}
# run_classify <case> <input> <model> [VAR=value ...]
run_classify() {
  local c=$1 input=$2 model=$3; shift 3; rc=0
  env STUB_DIR="$c" STUB_TOKEN="$tok" GATE_CLAUDE="$stub" CLAUDE_CODE_OAUTH_TOKEN="$tok" "$@" \
    "$classify" "$input" "$model" >"$c/out" 2>"$c/err" || rc=$?
}
one_object() { jq -e -s 'length == 1 and (.[0] | type == "object" and (keys == ["answer", "reason"]))' "$1/out"; }
answer_is() { jq -e -s --arg a "$2" '.[0].answer == $a' "$1/out"; }

# --- classify: one model call, one JSON object, exit 0 whatever happens.
c=$(new_case)
printf '%s\n' '### modified src/app.ts' '@@ -1 +1 @@' '-old' '+new' >"$c/input.md"
STUB_CLAUDE=no run_classify "$c" "$c/input.md" test-model
want_rc "classify: a normal call" "$c" 0
check "classify: prints exactly the answer and a reason" jq -e -s '. == [{answer: "no", reason: "stub says no"}]' "$c/out"
check "classify: the model was called once" test "$(claude_calls "$c")" -eq 1
check "classify: the prompt file, then the input" bash -c '
  { cat "$1"; cat "$2"; } | cmp -s - "$3"' _ "$GATE/classify-prompt.md" "$c/input.md" "$c/claude.in"
want_args="-p --model test-model --tools '' --disallowedTools mcp__\\* --setting-sources project --strict-mcp-config --disable-slash-commands --no-session-persistence --output-format json --json-schema "
got_args=$(grep '^arg ' "$c/claude.args" | sed 's/^arg //' | tr '\n' ' ' || true)
n=$((n + 1)); [[ $got_args == "$want_args"* ]] || bad "classify: the flags are not the documented set: $got_args"
check "classify: the schema is the schema file" bash -c '[[ $(cat "$1") == "$(cat "$2")" ]]' _ "$c/claude.schema" "$GATE/classify-schema.json"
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
  [[ $goodmodel == *_* ]] && continue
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

# Which command runs: GATE_CLAUDE, else claude on PATH, else the pinned npx call.
jqdir=$tmp/jqdir; mkdir "$jqdir"; ln -s "$(command -v jq)" "$jqdir/jq"
fakes() { # fakes <dir> <name>...: stand-ins that log who they are and answer "no"
  local d=$1; shift; mkdir -p "$d"
  for f in "$@"; do
    printf '%s\n' '#!/usr/bin/env bash' "printf '%s %s\\n' \"$f\" \"\$*\" >>\"\$STUB_DIR/who\"" 'cat >/dev/null' \
      "echo '{\"is_error\": false, \"structured_output\": {\"answer\": \"no\", \"reason\": \"fake\"}}'" >"$d/$f"
    chmod +x "$d/$f"
  done
}
c=$(new_case); printf 'x\n' >"$c/input.md"; fakes "$tmp/fb1" claude npx
rc=0; env -u GATE_CLAUDE PATH="$tmp/fb1:$jqdir:/usr/bin:/bin" STUB_DIR="$c" CLAUDE_CODE_OAUTH_TOKEN="$tok" "$classify" "$c/input.md" m >"$c/out" 2>"$c/err" || rc=$?
want_rc "classify: claude on PATH" "$c" 0
check "classify: claude on PATH is used, not npx" grep -q '^claude -p --model m ' "$c/who"
c=$(new_case); printf 'x\n' >"$c/input.md"; fakes "$tmp/fb2" npx
rc=0; env -u GATE_CLAUDE PATH="$tmp/fb2:$jqdir:/usr/bin:/bin" STUB_DIR="$c" CLAUDE_CODE_OAUTH_TOKEN="$tok" "$classify" "$c/input.md" m >"$c/out" 2>"$c/err" || rc=$?
want_rc "classify: no claude, npx" "$c" 0
check "classify: with no claude the pinned npx call runs" grep -q '^npx -y @anthropic-ai/claude-code@2.1.348 -p --model m ' "$c/who"
check "classify: the npx call answers" answer_is "$c" no

# --- run: the flow, in report-only and enforce mode.
# Report only, the happy path: the comment says so, no label is touched, exit 0, the old result is shown.
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c"
want_rc "report-only happy path" "$c" 0
check "report-only: a comment was written" grep -qx 'POST repos/o/r/issues/7/comments' "$c/log"
check "report-only: the comment says Report only" grep -q 'Report only' <(comment_text "$c")
check "report-only: the comment shows the old gate's result" grep -qF 'The current gate: `success`' <(comment_text "$c")
check "report-only: the comment says the new rules would have passed it" grep -qF 'The new rules would have: `auto`' <(comment_text "$c")
check_not "report-only: no label call" grep -q 'issues/7/labels' "$c/log"
check "report-only: the files were read once" test "$(grep -cx 'GET repos/o/r/pulls/7/files' "$c/log")" -eq 1
check "report-only: the PR was read twice, by gather, and not by apply" test "$(grep -cx 'GET repos/o/r/pulls/7' "$c/log")" -eq 2
check "report-only: the model CLI got no GitHub token" grep -qx 'gh-token ' "$c/claude.args"
check "report-only: one write, the comment" test "$(writes "$c")" -eq 1
check "report-only: the model was asked once" test "$(claude_calls "$c")" -eq 1
check "report-only: the model saw all three files, in order" bash -c '
  grep "^### " "$1" | paste -sd"|" - | grep -qx "### modified src/app.ts|### added public/logo.png|### renamed src/new.ts"' _ "$c/claude.in"
check "report-only: the model's input starts with the prompt" bash -c 'head -n 1 "$1/claude.in" | grep -qx "You are classifying a code change. Answer one question: is this change sensitive?"' _ "$c"
check "report-only: the model call used the token" test -f "$c/claude.calls"
check "report-only: the old gate's step is not an exit code" test "$rc" -eq 0

# The same flagged PR in each mode value: only exactly "enforce" enforces.
for mode in Enforce ENFORCE ' enforce' 'enforce ' enforced ''; do
  c=$(new_case)
  run_flow "$c" AGENT_GATE_MODE="$mode"
  want_rc "mode '$mode' is report-only" "$c" 0
  check "mode '$mode': the comment says Report only" grep -q 'Report only' <(comment_text "$c")
  check "mode '$mode': no label call" test "$(grep -c 'issues/7/labels' "$c/log" || true)" -eq 0
done
c=$(new_case)
run_flow "$c"
want_rc "mode unset is report-only" "$c" 0
check "mode unset: the comment says Report only" grep -q 'Report only' <(comment_text "$c")
check_not "mode unset: no label call" grep -q 'issues/7/labels' "$c/log"
c=$(new_case)
run_flow "$c" AGENT_GATE_MODE=enforce
want_rc "mode enforce enforces" "$c" 1

# Report only when a step before apply fails: still exit 0, and a comment says the new gate errored.
c=$(new_case)
STUB_FAIL='GET repos/o/r/pulls/7/files' run_flow "$c"
want_rc "report-only, gather fails" "$c" 0
check "report-only, gather fails: a comment says the new gate errored" grep -q 'hit an error' <(comment_text "$c")
check "report-only, gather fails: the comment says what failed" grep -q 'gather' <(comment_text "$c")
check "report-only, gather fails: the comment has the old result" grep -qF '`success`' <(comment_text "$c")
check_not "report-only, gather fails: no label call" grep -q 'issues/7/labels' "$c/log"
check "report-only, gather fails: the marker has no record, and its mode" jq -e '.record == null and .mode == "report-only"' <(comment_text "$c" | marker_of)
check "report-only, gather fails: the error is also on stderr" grep -q 'gather' "$c/err"

c=$(new_case)
STUB_FAIL='POST repos/o/r/issues/7/comments' run_flow "$c"
want_rc "report-only, the comment can't be written" "$c" 0
check "report-only, the comment can't be written: a warning is printed" grep -q '^::warning::agent-gate (report only)' "$c/out"

# A missing REPO or PR is an error like any other: report-only still exits 0, enforce doesn't.
c=$(new_case)
run_flow "$c" REPO= PR=
want_rc "report-only, REPO and PR missing" "$c" 0
check "report-only, REPO and PR missing: a warning is printed" grep -q '^::warning::agent-gate (report only)' "$c/out"
c=$(new_case)
run_flow "$c" AGENT_GATE_MODE=enforce REPO= PR=
want_nonzero "enforce, REPO and PR missing" "$c"
check_not "enforce, REPO and PR missing: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"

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
flow_script=$c/gate-copy/run run_flow "$c" AGENT_GATE_MODE=enforce
want_nonzero "enforce, gate fails" "$c"
check_not "enforce, gate fails: apply was not called, nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
c=$(new_case); broken "$c" gate 'echo "gate: broken on purpose" >&2; exit 1'
flow_script=$c/gate-copy/run run_flow "$c"
want_rc "report-only, gate fails" "$c" 0
check "report-only, gate fails: a comment says the new gate errored" grep -q 'hit an error' <(comment_text "$c")
check "report-only, gate fails: the comment says gate failed" grep -q 'gate' <(comment_text "$c")

c=$(new_case); plain_pr "$c"; broken "$c" gather-classify
flow_script=$c/gate-copy/run STUB_CLAUDE=no run_flow "$c" AGENT_GATE_MODE=enforce
want_nonzero "enforce, the classifier input fails" "$c"
check_not "enforce, the classifier input fails: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
check "enforce, the classifier input fails: the model was not called" test "$(claude_calls "$c")" -eq 0
c=$(new_case); plain_pr "$c"; broken "$c" gather-classify
flow_script=$c/gate-copy/run STUB_CLAUDE=no run_flow "$c"
want_rc "report-only, the classifier input fails" "$c" 0
check "report-only, the classifier input fails: a comment says the new gate errored" grep -q 'hit an error' <(comment_text "$c")

c=$(new_case); plain_pr "$c"; broken "$c" classify 'exit 7'
flow_script=$c/gate-copy/run run_flow "$c" AGENT_GATE_MODE=enforce
want_rc "enforce, classify itself crashes" "$c" 1
check "enforce, classify itself crashes: the PR is flagged, with the error" grep -q 'classifier-failed' <(comment_text "$c")
check "enforce, classify itself crashes: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"

# The second gate pass fails, or asks about other files than the model saw: enforce stops, report-only says so.
for mode in gate-second gate-different; do
  c=$(new_case); plain_pr "$c"; broken "$c" $mode
  flow_script=$c/gate-copy/run STUB_CLAUDE=no run_flow "$c" AGENT_GATE_MODE=enforce
  want_nonzero "enforce, $mode" "$c"
  check_not "enforce, $mode: apply was not called, nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
  check "enforce, $mode: the model was asked once" test "$(claude_calls "$c")" -eq 1
  c=$(new_case); plain_pr "$c"; broken "$c" $mode
  flow_script=$c/gate-copy/run STUB_CLAUDE=no run_flow "$c"
  want_rc "report-only, $mode" "$c" 0
  check "report-only, $mode: a comment says the new gate errored" grep -q 'hit an error' <(comment_text "$c")
done
c=$(new_case); plain_pr "$c"; broken "$c" gate-different
flow_script=$c/gate-copy/run STUB_CLAUDE=no run_flow "$c"
check "report-only, different files: the comment says so" grep -q 'different files' <(comment_text "$c")

# One snapshot: the PR is pushed to while the model runs. The outcome is for the head and files
# that were read first, and the marker has that head.
c=$(new_case); plain_pr "$c"
mkdir "$c/swap"
jq '.head.sha = "newhead9" | .changed_files = 4' "$c/pr.json" >"$c/swap/pr.json"
jq '. + [{filename: ".github/workflows/x.yml", status: "added", additions: 5, deletions: 0, changes: 5, sha: "b9"}]' "$c/files.json" >"$c/swap/files.json"
STUB_CLAUDE=swap run_flow "$c" AGENT_GATE_MODE=enforce
want_rc "enforce, a push while the model runs" "$c" 0
check "snapshot: the files were read once" test "$(grep -cx 'GET repos/o/r/pulls/7/files' "$c/log")" -eq 1
check "snapshot: the PR was read twice" test "$(grep -cx 'GET repos/o/r/pulls/7' "$c/log")" -eq 2
check "snapshot: the swap did happen" jq -e '.head.sha == "newhead9"' "$c/pr.json"
check "snapshot: the marker has the head that was judged" jq -e '.head == "abc123"' <(comment_text "$c" | marker_of)
check_not "snapshot: the comment knows nothing of the new file" grep -q 'x.yml' <(comment_text "$c")
check "snapshot: the model saw only the original three files" test "$(count_blocks "$c/claude.in")" -eq 3
check_not "snapshot: the model never saw the new file" grep -q 'x.yml' "$c/claude.in"
check_not "snapshot: nothing was flagged for the new file" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"

# The head moves between gather's two reads of the PR, or isn't the head the run started with.
c=$(new_case); plain_pr "$c"
jq '.head.sha = "def456"' "$c/pr.json" >"$c/pr.second.json"
STUB_CLAUDE=no run_flow "$c" AGENT_GATE_MODE=enforce
want_nonzero "enforce, the head moves between the two PR reads" "$c"
check_not "enforce, the head moves: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
check "enforce, the head moves: the model is not called" test "$(claude_calls "$c")" -eq 0
check "enforce, the head moves: the error says why" grep -q 'changed while it was being read' "$c/err"
c=$(new_case); plain_pr "$c"
jq '.head.sha = "def456"' "$c/pr.json" >"$c/pr.second.json"
STUB_CLAUDE=no run_flow "$c"
want_rc "report-only, the head moves between the two PR reads" "$c" 0
check "report-only, the head moves: a comment says the new gate errored" grep -q 'hit an error' <(comment_text "$c")
check "report-only, the head moves: the comment says why" grep -q 'changed while it was being read' <(comment_text "$c")
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c" AGENT_GATE_MODE=enforce PR_HEAD_SHA=zzz9
want_nonzero "enforce, PR_HEAD_SHA differs from the API's head" "$c"
check_not "enforce, PR_HEAD_SHA differs: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
check "enforce, PR_HEAD_SHA differs: the model is not called" test "$(claude_calls "$c")" -eq 0
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c" PR_HEAD_SHA=zzz9
want_rc "report-only, PR_HEAD_SHA differs from the API's head" "$c" 0
check "report-only, PR_HEAD_SHA differs: a comment says the new gate errored" grep -q 'hit an error' <(comment_text "$c")

# Enforce: auto passes, a flagged PR waits, and the classifier decides the rest.
c=$(new_case); plain_pr "$c"
STUB_CLAUDE=no run_flow "$c" AGENT_GATE_MODE=enforce
want_rc "enforce auto" "$c" 0
check_not "enforce auto: the comment doesn't say Report only" grep -q 'Report only' <(comment_text "$c")
check "enforce auto: says nothing needs the owner" grep -q 'Auto: nothing here needs' <(comment_text "$c")
check_not "enforce auto: no label is added" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"

c=$(new_case)
run_flow "$c" AGENT_GATE_MODE=enforce
want_rc "enforce flagged without sign-off" "$c" 1
check "enforce flagged: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
check "enforce flagged: the model is not called" test "$(claude_calls "$c")" -eq 0
check "enforce flagged: the comment tells the owner how to sign off" grep -q 'signoff-agent-pr 7' <(comment_text "$c")

for a in no yes unsure maybe garbage nostruct iserror exit1 hang; do
  c=$(new_case); plain_pr "$c"
  extra=(); [[ $a == hang ]] && extra=(GATE_CLASSIFY_TIMEOUT=1)
  STUB_CLAUDE=$a run_flow "$c" AGENT_GATE_MODE=enforce "${extra[@]+"${extra[@]}"}"
  if [[ $a == no ]]; then
    want_rc "enforce, classifier $a" "$c" 0
    check_not "enforce, classifier $a: nothing flagged" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"
  else
    want_rc "enforce, classifier $a" "$c" 1
    check "enforce, classifier $a: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
    want_code=classifier-failed; [[ $a == yes ]] && want_code=sensitive
    check "enforce, classifier $a: the comment says $want_code" grep -q "$want_code" <(comment_text "$c")
  fi
  check "enforce, classifier $a: the model was called once" test "$(claude_calls "$c")" -eq 1
done

# A diff over 200,000 characters is never sent: flagged, model not called.
c=$(new_case); plain_pr "$c"
jq '.changed_files = 1' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{filename: "src/app.ts", contents_url: "https://api.github.com/repos/o/r/contents/src/app.ts?ref=abc123", status: "modified", additions: 1, deletions: 0, sha: "b1", patch: ("x" * 200100)}]' >"$c/files.json"
STUB_CLAUDE=no run_flow "$c" AGENT_GATE_MODE=enforce
want_rc "enforce, the input is too large" "$c" 1
check "enforce, too large: the model is not called" test "$(claude_calls "$c")" -eq 0
check "enforce, too large: flagged as a classifier failure" grep -q 'classifier-failed' <(comment_text "$c")
check "enforce, too large: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
c=$(new_case); plain_pr "$c"
jq '.changed_files = 1' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{filename: "src/app.ts", contents_url: "https://api.github.com/repos/o/r/contents/src/app.ts?ref=abc123", status: "modified", additions: 1, deletions: 0, sha: "b1", patch: ("x" * 200100)}]' >"$c/files.json"
STUB_CLAUDE=no run_flow "$c"
want_rc "report-only, the input is too large" "$c" 0
check "report-only, too large: the model is not called" test "$(claude_calls "$c")" -eq 0
check "report-only, too large: the comment says what the new rules would have" grep -qF 'owner (classifier-failed)' <(comment_text "$c")

# Enforce, gather fails: non-zero, and apply never runs.
for call in 'GET repos/o/r/pulls/7' 'GET repos/o/r/pulls/7/files' 'GET repos/o/r/issues/7/comments'; do
  c=$(new_case); plain_pr "$c"
  STUB_FAIL=$call run_flow "$c" AGENT_GATE_MODE=enforce
  want_nonzero "enforce, gather fails on $call" "$c"
  check_not "enforce, gather fails on $call: nothing written" grep -qE '^(POST|PATCH|DELETE) ' "$c/log"
  check "enforce, gather fails on $call: the model is not called" test "$(claude_calls "$c")" -eq 0
done

# With a sign-off on record, only the files that changed since go to the model.
sign_record() { # sign_record <case>: a record that matches two of the three files
  jq -n '{v: 1, tier: "owner", reasons: [], signoff: "fresh", head: "old",
          record: {files: {"src/app.ts": "b1 modified -", "public/logo.png": "b2 added -", "src/new.ts": "zz renamed src/old.ts"}, reasons: []}}' >"$1/marker.json"
  printf '<!-- agent-gate %s -->\n\nOwner signed off.\n' "$(jq -c . "$1/marker.json")" >"$1/cm.md"
  jq -n --rawfile b "$1/cm.md" '[{id: 5, user: {login: "github-actions[bot]"}, body: $b}]' >"$1/comments.json"
  jq '.labels = [{name: "approved"}]' "$1/pr.json" >"$1/pr2.json" && mv "$1/pr2.json" "$1/pr.json"
  jq -n '[{name: "approved"}]' >"$1/labels.json"
}
c=$(new_case); sign_record "$c"
STUB_CLAUDE=no run_flow "$c" AGENT_GATE_MODE=enforce
want_rc "enforce, sign-off stands, the changed file is fine" "$c" 0
check "sign-off: the model was asked about one file" test "$(count_blocks "$c/claude.in")" -eq 1
check "sign-off: and it is the changed one" grep -qx '### renamed src/new.ts' "$c/claude.in"
check_not "sign-off: not the unchanged ones" grep -q 'src/app.ts' "$c/claude.in"
check "sign-off: the earlier sign-off stands" grep -q 'earlier sign-off still stands' <(comment_text "$c")
c=$(new_case); sign_record "$c"
STUB_CLAUDE=yes run_flow "$c" AGENT_GATE_MODE=enforce
want_rc "enforce, sign-off dropped by the classifier" "$c" 1
check "sign-off dropped: approved is removed" grep -qx 'DELETE repos/o/r/issues/7/labels/approved' "$c/log"
check "sign-off dropped: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"

# Both passes see the same event: a fresh sign-off by the owner survives the second pass.
c=$(new_case); plain_pr "$c"
jq '.labels = [{name: "approved"}]' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{name: "approved"}]' >"$c/labels.json"
STUB_CLAUDE=yes run_flow "$c" AGENT_GATE_MODE=enforce GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=approved GATE_EVENT_SENDER=owner
want_rc "enforce, the owner signs off a sensitive change" "$c" 0
check "fresh sign-off: the record is kept in the marker" jq -e '.mode == "enforce" and .signoff == "fresh" and .record.reasons == ["sensitive"]' <(comment_text "$c" | marker_of)
check "fresh sign-off: the model was asked once" test "$(claude_calls "$c")" -eq 1
c=$(new_case); plain_pr "$c"
jq '.labels = [{name: "approved"}]' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{name: "approved"}]' >"$c/labels.json"
STUB_CLAUDE=yes run_flow "$c" AGENT_GATE_MODE=enforce GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=approved GATE_EVENT_SENDER=someone-else
want_rc "enforce, someone else adds the approved label" "$c" 1
check "not the owner: the sign-off is dropped" grep -q 'sign-off dropped' <(comment_text "$c")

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
  "api repos/o/r/contents/.github/risk-paths?ref=main -H Accept: application/vnd.github.raw") echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
  "pr list "*) cat "$REPLAY_DIR/prs.json" ;;
  "api repos/o/r/pulls/7/files --paginate") cat "$REPLAY_DIR/files.json" ;;
  *) echo "stub gh: unexpected call: $*" >&2; exit 98 ;;
esac
EOF
chmod +x "$rp/bin/gh"
rp_run() { rc=0; env PATH="$rp/bin:$PATH" REPLAY_DIR="$rp" STUB_DIR="$rp" STUB_TOKEN="$tok" GATE_CLAUDE="$stub" "$@" "$replay" o/r --classify test-model >"$rp/out" 2>"$rp/err" || rc=$?; }
rp_run CLAUDE_CODE_OAUTH_TOKEN="$tok" STUB_CLAUDE=no
want_rc "replay with the classifier" "$rp" 0
check "replay: the row shows the model's answer" grep -q '^| #7 | a change | passed | auto | ' "$rp/out"
check "replay: the row shows the classifier answer" grep -qF 'no: stub says no' "$rp/out"
check "replay: the model was called once through classify" test "$(claude_calls "$rp")" -eq 1
check "replay: with the same flags" bash -c 'grep "^arg " "$1/claude.args" | sed "s/^arg //" | tr "\n" " " | grep -q "^-p --model test-model --tools .. --disallowedTools mcp__.\* --setting-sources project --strict-mcp-config --disable-slash-commands --no-session-persistence --output-format json --json-schema "' _ "$rp"
check "replay: with the same input blocks" test "$(count_blocks "$rp/claude.in")" -eq 3
rm -f "$rp/claude.calls"
rp_run CLAUDE_CODE_OAUTH_TOKEN= STUB_TOKEN= STUB_CLAUDE=no
want_rc "replay with the classifier and no token" "$rp" 0
check "replay with no token: the row shows the model's answer" grep -qF 'no: stub says no' "$rp/out"
check "replay with no token: the model was called" test "$(claude_calls "$rp")" -eq 1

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
dgate() { # dgate <case> <pr number> <outcome file> [apply --render args]: the gate's own comment, written by apply
  local c=$1 pr=$2 o=$3; shift 3
  "$GATE/apply" --render "$o" "$pr" "$@" >"$c/gate-body.md"
  bot_comment "$((pr + 1000))" 'github-actions[bot]' "$c/gate-body.md" | jq -s '.' >"$c/comments.$pr.json"
}
bot_comment() { jq -n --argjson id "$1" --arg login "$2" --rawfile body "$3" '{id: $id, user: {login: $login}, body: $body}'; }
run_digest() { local c=$1; shift; rc=0; env PATH="$fx/bin:$PATH" STUB_DIR="$c" GH_TOKEN="$ghtok" "$@" "$digest" o/r 9 >"$c/out" 2>"$c/err" || rc=$?; }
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
dcheck "merged without you" dline "$c" '- [#12](https://github.com/o/r/pull/12) `fix the retry timer`: no flags; proof: Verification section of the PR'
dcheck "signed off, with the reason and the short sha" dline "$c" '- [#13](https://github.com/o/r/pull/13) `move the guard`: flagged for `path` (`touches review/x`); signed off at `bbbb222`'
dcheck "no gate comment" dline "$c" '- [#14](https://github.com/o/r/pull/14) `tidy the readme`: no gate comment'
dcheck "a PR merged by two commits is listed once" test "$(dbody "$c" | grep -c '^- \[#12\]')" -eq 1
dcheck "a PR merged by two commits has its comments read once" test "$(grep -cx 'GET repos/o/r/issues/12/comments' "$c/log")" -eq 1
dcheck "a direct push is listed with its short sha and first line" dline "$c" '- `ab00005` `hotfix the config`'
dcheck "a commit whose PR isn't merged is listed too" dline "$c" '- `ab00006` `not merged yet`'
dcheck_not "an open PR is not listed as merged" dline "$c" '- [#30](https://github.com/o/r/pull/30) `not merged yet`: no gate comment'
dcheck "the headings, in order" bash -c '[[ $(grep "^### " <<<"$1" | tr "\n" "|") == "### Merged without you|### Signed off by you|### No gate record|### Commits with no PR|" ]]' _ "$(dbody "$c")"
dcheck "the PR is read once and the compare is asked for the right range" grep -qx "GET repos/o/r/compare/main...$dhead?per_page=100&page=1" "$c/log"
dcheck "the token is not in the comment" bash -c '! grep -qF "$1" "$2"' _ "$ghtok" "$c/body.POST.repos_o_r_issues_9_comments"

# An existing digest comment by the bot is updated, the newest one if there are several.
c=$(dnew); dcommit "$c" 1 'a change'; dlink "$c" 1 12 'a change'; dseal "$c"
printf '%s\n' '<!-- agent-gate-digest -->' 'old' >"$c/old.md"
{ bot_comment 40 'github-actions[bot]' "$c/old.md"; bot_comment 55 'github-actions[bot]' "$c/old.md"; } | jq -s '.' >"$c/comments.9.json"
run_digest "$c"
dwant_rc "a digest with one already there" "$c" 0
dcheck "updates the newest digest comment" grep -qx 'PATCH repos/o/r/issues/comments/55' "$c/log"
dcheck_not "updates only one comment" grep -qx 'PATCH repos/o/r/issues/comments/40' "$c/log"
dcheck_not "makes no new comment when one is there" grep -qx 'POST repos/o/r/issues/9/comments' "$c/log"
dcheck "the update holds the new digest" dline "$c" '- [#12](https://github.com/o/r/pull/12) `a change`: no gate comment'

# Only the bot's comment whose first line is exactly the marker counts.
c=$(dnew); dcommit "$c" 1 'a change'; dlink "$c" 1 12 'a change'; dseal "$c"
printf '%s\n' '<!-- agent-gate-digest -->' 'forged' >"$c/forged.md"
printf '%s\n' 'hello' '<!-- agent-gate-digest -->' >"$c/second-line.md"
printf '%s\n' '<!-- agent-gate-digest extra -->' 'close' >"$c/close.md"
printf '%s\n' '<!-- agent-gate {"v":1} -->' '' 'a gate comment' >"$c/gate.md"
{ bot_comment 50 'someone' "$c/forged.md"; bot_comment 51 'github-actions' "$c/forged.md"; bot_comment 52 'github-actions[bot]x' "$c/forged.md"
  bot_comment 53 'github-actions[bot]' "$c/second-line.md"; bot_comment 54 'github-actions[bot]' "$c/close.md"
  bot_comment 56 'github-actions[bot]' "$c/gate.md"; } | jq -s '.' >"$c/comments.9.json"
run_digest "$c"
dwant_rc "a digest with only other comments around" "$c" 0
dcheck "a digest comment by another author is not updated" test "$(grep -c '^PATCH ' "$c/log" || true)" -eq 0
dcheck "so a new comment is made" test "$(grep -cx 'POST repos/o/r/issues/9/comments' "$c/log")" -eq 1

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
dfailcase "a PR's comments can't be read" 'GET repos/o/r/issues/13/comments'
dfailcase "the digest PR's comments can't be read" 'GET repos/o/r/issues/9/comments'
c=$(dnew); dcommit "$c" 1 'a'; dlink "$c" 1 12 'a'; dseal "$c"
run_digest "$c" 'STUB_FAIL=POST repos/o/r/issues/9/comments'
dwant_nonzero "the write itself fails"
c=$(dnew); dcommit "$c" 1 'a'; dlink "$c" 1 12 'a'; dseal "$c"
printf '%s\n' '<!-- agent-gate-digest -->' 'old' >"$c/old.md"; bot_comment 55 'github-actions[bot]' "$c/old.md" | jq -s '.' >"$c/comments.9.json"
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
for bad in '' 'o/r' 'o/r 9 extra' 'not-a-repo 9' 'o/r nine' 'o/r 0'; do
  rc=0; env PATH="$fx/bin:$PATH" STUB_DIR="$tmp" GH_TOKEN="$ghtok" "$digest" $bad >/dev/null 2>&1 || rc=$?
  dwant_nonzero "the arguments '$bad'"
done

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
dcheck "an empty PR title is listed" dline "$c" '- [#51](https://github.com/o/r/pull/51) `(no title)`: no gate comment'
dcheck "a null PR title is listed" dline "$c" '- [#52](https://github.com/o/r/pull/52) `(no title)`: no gate comment'
dcheck "a PR with no title key is listed" dline "$c" '- [#53](https://github.com/o/r/pull/53) `(no title)`: no gate comment'
dcheck "a PR titled with spaces is listed" dline "$c" '- [#54](https://github.com/o/r/pull/54) `(no title)`: no gate comment'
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
"$GATE/apply" --render "$fx/outcome-auto.json" 15 >"$c/gate-body.md"
bot_comment 7 'someone' "$c/gate-body.md" | jq -s -c '.' >"$c/comments.15.json"
bot_comment 8 'github-actions[bot]' "$c/gate-body.md" | jq -s -c '.' >>"$c/comments.15.json"
printf '%s\n' '<!-- agent-gate-digest -->' 'old' >"$c/old.md"
bot_comment 3 'someone' "$c/old.md" | jq -s -c '.' >"$c/comments.9.json"
bot_comment 55 'github-actions[bot]' "$c/old.md" | jq -s -c '.' >>"$c/comments.9.json"
run_digest "$c"
dwant_rc "lists that arrive a page at a time" "$c" 0
dcheck "pages of a commit's PRs are joined" test "$(dbody "$c" | grep -c '^- \[#1[2345]\]')" -eq 4
dcheck "pages of a PR's comments are joined" dline "$c" '- [#15](https://github.com/o/r/pull/15) `pr 15`: no flags; proof: Verification section of the PR'
dcheck "pages of the digest PR's comments are joined: the digest on page two is updated" grep -qx 'PATCH repos/o/r/issues/comments/55' "$c/log"

# Several pages of commits.
c=$(dnew)
dcommit "$c" 1 'one'; dlink "$c" 1 12 'one'; dcommit "$c" 2 'two'; dlink "$c" 2 13 'two'
jq '{total_commits: 3, commits: .}' "$c/commits.json" >"$c/compare.1.json"
jq -n --arg s "$(dsha 3)" '{total_commits: 3, commits: [{sha: $s, commit: {message: "three"}}]}' >"$c/compare.2.json"
dlink "$c" 3 14 'three'
run_digest "$c"
dwant_rc "three commits on two pages" "$c" 0
dcheck "the second page is read" grep -qx "GET repos/o/r/compare/main...$dhead?per_page=100&page=2" "$c/log"
dcheck "all three PRs are listed" test "$(dbody "$c" | grep -c '^- \[#1[234]\]')" -eq 3
c=$(dnew); dcommit "$c" 1 'one'; dlink "$c" 1 12 'one'
jq '{total_commits: 3, commits: .}' "$c/commits.json" >"$c/compare.1.json"
jq -n '{total_commits: 3, commits: []}' >"$c/compare.2.json"
run_digest "$c"
dwant_nonzero "the compare says 3 commits and gives 1"
dcheck "the compare says 3 commits and gives 1: writes nothing" test "$(dwrites "$c")" -eq 0
c=$(dnew); dseal "$c"
run_digest "$c"
dwant_rc "no commits since the last release" "$c" 0
dcheck "no commits: the digest says so" dline "$c" '0 PRs and 0 commits with no PR.'

# PR-controlled text can't change the digest's structure.
c=$(dnew)
hostile_title=$'`x` @someone ](http://x) line1\nline2 --> <!-- agent-gate-digest -->'
dcommit "$c" 1 'a'; dlink "$c" 1 21 "$hostile_title"
dcommit "$c" 2 'b'; dlink "$c" 2 22 'plain title'
dcommit "$c" 3 $'`c` @bob ](http://z) --> x\n## injected heading'
jq -n '{tier: "owner", pass: true, reasons: [{code: "path", detail: "touches a`b\n@x ](http://y) <!-- x -->"}], signoff: "fresh",
        record: {files: {}, reasons: ["path"]}, classify_paths: null, labels: {add: [], remove: []}}' >"$c/hostile-outcome.json"
dgate "$c" 22 "$c/hostile-outcome.json" --head bbbb2222bbbb
dseal "$c"
run_digest "$c"
dwant_rc "hostile text" "$c" 0
dcheck "a hostile title: one line, nothing active" dline "$c" "- [#21](https://github.com/o/r/pull/21) \`'x' @${zwsp}someone ](http://x) line1 line2 --> <!-- agent-gate-digest -->\`: no gate comment"
dcheck "a hostile reason: one line, nothing active" dline "$c" "- [#22](https://github.com/o/r/pull/22) \`plain title\`: flagged for \`path\` (\`touches a'b @${zwsp}x ](http://y) <!-- x -->\`); signed off at \`bbbb222\`"
dcheck "a hostile commit message: its first line only, nothing active" dline "$c" "- \`ab00003\` \`'c' @${zwsp}bob ](http://z) --> x\`"
dcheck_not "the second line of a message is not a heading" dline "$c" '## injected heading'
dcheck "only the first line is a comment marker" test "$(dbody "$c" | grep -c '^<!--')" -eq 1
dcheck "there is one h2 and four h3" test "$(dbody "$c" | grep -c '^## ')-$(dbody "$c" | grep -c '^### ')" = '1-4'
dcheck "every line is a marker, heading, list item, count or None" bash -c '! grep -vE "^(<!-- agent-gate-digest -->|## |### |- |None\.|[0-9]+ PRs? and |$)" <<<"$1"' _ "$(dbody "$c")"

# Who wrote a gate comment, which is the newest, and what a report-only comment is.
c=$(dnew)
for i in 1 2 3 4 5 6; do dcommit "$c" "$i" "change $i"; dlink "$c" "$i" "$((40 + i))" "change $i"; done
dseal "$c"
printf '%s\n' '<!-- agent-gate {"v":1,"tier":"auto","reasons":[],"signoff":"none","record":null,"head":"6666666"} -->' '' 'Auto: nothing here needs the owner'"'"'s sign-off.' >"$c/no-mode.md"
bot_comment 9000 'github-actions[bot]' "$c/no-mode.md" | jq -s '.' >"$c/comments.46.json"
dgate "$c" 41 "$fx/outcome-auto.json" --report-only success --head 1111111
dgate "$c" 42 "$fx/outcome-auto.json" --head 2222222
printf '%s\n' '<!-- agent-gate {"v":1,"tier":"auto","reasons":[],"signoff":"none","record":null,"head":"3333333"} -->' '' 'Auto' >"$c/forged-gate.md"
bot_comment 7000 'someone' "$c/forged-gate.md" | jq -s '.' >"$c/comments.43.json"
printf '%s\n' '<!-- agent-gate {not json -->' '' 'Auto' >"$c/broken-gate.md"
bot_comment 7001 'github-actions[bot]' "$c/broken-gate.md" | jq -s '.' >"$c/comments.44.json"
# 45: an old owner-tier comment, then a newer auto one, then a digest comment from an earlier digest.
"$GATE/apply" --render "$fx/outcome-flagged.json" 45 --head 4444444 >"$c/old-gate.md"
"$GATE/apply" --render "$fx/outcome-auto.json" 45 --head 5555555 >"$c/new-gate.md"
printf '%s\n' '<!-- agent-gate-digest -->' 'an earlier digest' >"$c/earlier.md"
{ bot_comment 8001 'github-actions[bot]' "$c/old-gate.md"; bot_comment 8002 'github-actions[bot]' "$c/new-gate.md"
  bot_comment 8003 'github-actions[bot]' "$c/earlier.md"; } | jq -s '.' >"$c/comments.45.json"
run_digest "$c"
dwant_rc "the kinds of gate comment" "$c" 0
dcheck "a report-only comment is under no gate record" dline "$c" '- [#41](https://github.com/o/r/pull/41) `change 1`: the gate was report-only (its rules would have said auto)'
dcheck "a comment by someone else is no gate record" dline "$c" '- [#43](https://github.com/o/r/pull/43) `change 3`: no gate comment'
dcheck "a marker that can't be read" dline "$c" "- [#44](https://github.com/o/r/pull/44) \`change 4\`: the gate comment can't be read"
dcheck "the newest gate comment wins, and a digest comment is not one" dline "$c" '- [#45](https://github.com/o/r/pull/45) `change 5`: no flags; proof: Verification section of the PR'
dcheck "an enforce-mode auto comment is merged without you" dline "$c" '- [#42](https://github.com/o/r/pull/42) `change 2`: no flags; proof: Verification section of the PR'
dcheck "a comment from before the mode was recorded" dline "$c" '- [#46](https://github.com/o/r/pull/46) `change 6`: the gate comment has no mode'
dcheck_not "not every PR is report-only, so no note" dline "$c" 'The gate was report-only for every PR here, so none has a sign-off record.'
c=$(dnew)
for i in 1 2; do dcommit "$c" "$i" "change $i"; dlink "$c" "$i" "$((40 + i))" "change $i"; done
dseal "$c"
dgate "$c" 41 "$fx/outcome-auto.json" --report-only success --head 1111111
dgate "$c" 42 "$fx/outcome-flagged.json" --report-only success --head 2222222
run_digest "$c"
dwant_rc "all report-only" "$c" 0
dcheck "all report-only: one line at the top says so" dline "$c" 'The gate was report-only for every PR here, so none has a sign-off record.'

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
left=$(dbody "$c" | sed -n 's/^\([0-9][0-9]*\) more left out.*/\1/p' || true)
dn=$((dn + 1)); [[ -n $left ]] && (( shown + left == 100 && shown >= 1 && left >= 1 )) || dbad "a very long digest: $shown PRs shown, ${left:-no} left out, want 100 in all"
dcheck "a very long digest: the commit with no PR is kept" dline "$c" '- `ab00065` `a push with no PR`'

echo "$((dn - dfail)) of $dn digest flow checks pass"
(( fail == 0 && dfail == 0 ))

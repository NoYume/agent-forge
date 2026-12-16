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
check "report-only, gather fails: the marker has no record" jq -e '.record == null' <(comment_text "$c" | marker_of)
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
jq -n '[{filename: "src/app.ts", status: "modified", additions: 1, deletions: 0, sha: "b1", patch: ("x" * 200100)}]' >"$c/files.json"
STUB_CLAUDE=no run_flow "$c" AGENT_GATE_MODE=enforce
want_rc "enforce, the input is too large" "$c" 1
check "enforce, too large: the model is not called" test "$(claude_calls "$c")" -eq 0
check "enforce, too large: flagged as a classifier failure" grep -q 'classifier-failed' <(comment_text "$c")
check "enforce, too large: awaiting-owner is added" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"
c=$(new_case); plain_pr "$c"
jq '.changed_files = 1' "$c/pr.json" >"$c/pr2.json" && mv "$c/pr2.json" "$c/pr.json"
jq -n '[{filename: "src/app.ts", status: "modified", additions: 1, deletions: 0, sha: "b1", patch: ("x" * 200100)}]' >"$c/files.json"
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
check "fresh sign-off: the record is kept in the marker" jq -e '.signoff == "fresh" and .record.reasons == ["sensitive"]' <(comment_text "$c" | marker_of)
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
(( fail == 0 ))

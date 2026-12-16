#!/usr/bin/env bash
# Run every case in gate-cases.json against the gate and report the ones that disagree.
# Each case is {"name", "facts", "want"}: facts are merged over the defaults below, and
# only the keys in want are compared. want.reasons is a list of codes, compared after sorting, so a repeated code counts twice.
# A fact set to the string "__absent__" is deleted after the merge, to test a missing key.
# GATE picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
gate=${GATE:-$here/../templates/agent-repo/.github/agent-gate/gate}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

defaults='{"base": "dev", "default_branch": "main", "automerge": "on", "labels": [],
  "body": "## Verification\nRan the tests.\nLevel: unit\n\n## How to undo\nRevert the commit.\n",
  "files": [{"path": "src/a.ts", "previous_path": null, "status": "modified", "additions": 10, "deletions": 2, "sha": "a1"}],
  "files_complete": true, "risk_paths": [],
  "classifier": {"answer": "no", "reason": "ordinary change"}, "signoff": null, "fresh_allowed": false}'

fail=0; n=0
while IFS= read -r line; do
  n=$((n + 1))
  name=$(jq -r '.name' <<<"$line")
  jq --argjson d "$defaults" '$d + .facts | with_entries(select(.value != "__absent__"))' <<<"$line" > "$tmp/facts.json"
  if ! out=$("$gate" "$tmp/facts.json" 2>"$tmp/err"); then
    fail=$((fail + 1))
    printf 'FAIL  %s: gate exited non-zero  %s\n' "$name" "$(head -n 1 "$tmp/err")"
    continue
  fi
  diffs=$(jq -r --argjson want "$(jq -c '.want' <<<"$line")" '
    . as $got | $want | to_entries[]
    | . as $e
    | (if .key == "reasons" then [$got.reasons[].code] | sort else $got[.key] end) as $g
    | (if .key == "reasons" then .value | sort else .value end) as $w
    | select($g != $w or ($got | has($e.key) | not))
    | "\(.key): want \($w | tojson), got \($g | tojson)\(if $got | has($e.key) | not then " (the gate has no such key)" else "" end)"' <<<"$out")
  if [[ -n $diffs ]]; then
    fail=$((fail + 1))
    while IFS= read -r d; do
      printf 'FAIL  %s: %s\n' "$name" "$d"
    done <<<"$diffs"
  fi
done < <(jq -c '.[]' "$here/gate-cases.json")

echo "$((n - fail)) of $n gate cases pass"

# The wrapper must exit non-zero whenever it can't print exactly one outcome.
wfail=0; wn=0
printf '' > "$tmp/empty.json"
printf ' \n\t\n' > "$tmp/blank.json"
printf '{' > "$tmp/invalid.json"
printf '{}\n{}\n' > "$tmp/two.json"
for w in empty blank invalid two missing; do
  wn=$((wn + 1))
  if "$gate" "$tmp/$w.json" >"$tmp/out" 2>/dev/null; then
    wfail=$((wfail + 1))
    printf 'FAIL  wrapper: %s facts file exited 0\n' "$w"
  elif [[ -s $tmp/out ]]; then
    wfail=$((wfail + 1))
    printf 'FAIL  wrapper: %s facts file exited non-zero but printed output\n' "$w"
  fi
done
# A pipe can be read once, so the wrapper must work from /dev/stdin.
wn=$((wn + 1))
if ! jq -c -n --argjson d "$defaults" '$d' | "$gate" /dev/stdin >"$tmp/out" 2>/dev/null ||
   ! jq -e -s 'length == 1 and .[0].tier == "auto"' "$tmp/out" >/dev/null 2>&1; then
  wfail=$((wfail + 1))
  printf 'FAIL  wrapper: valid facts piped through /dev/stdin gave no single outcome\n'
fi
echo "$((wn - wfail)) of $wn wrapper checks pass"

# The classifier's input: one block per listed path, in the order given. A file with no
# patch key (an image, a large file) still appears, with its status, so the model can judge it.
cfail=0; cn=0
input_jq=$(dirname "$gate")/classify-input.jq
cat > "$tmp/pr-files.json" <<'JSON'
[{"filename": "src/app.ts", "status": "modified", "patch": "@@ -1 +1 @@\n-old\n+new"},
 {"filename": "public/logo.png", "status": "added"},
 {"filename": "README.md", "status": "modified", "patch": "@@ -1 +1 @@\n-a\n+b"}]
JSON
printf '%s\n' '### added public/logo.png' '(no text diff)' '' '### modified src/app.ts' '@@ -1 +1 @@' '-old' '+new' > "$tmp/want-input.txt"
cn=$((cn + 1))
if ! jq -r -f "$input_jq" --argjson paths '["public/logo.png", "src/app.ts"]' "$tmp/pr-files.json" > "$tmp/got-input.txt" 2>"$tmp/err" ||
   ! diff "$tmp/want-input.txt" "$tmp/got-input.txt" >"$tmp/diff" 2>&1; then
  cfail=$((cfail + 1))
  printf 'FAIL  classifier input: the two listed files in order  %s\n' "$(head -n 1 "$tmp/err" "$tmp/diff" 2>/dev/null | tr '\n' ' ')"
fi
cn=$((cn + 1))
after_heading=$(grep -xF -A1 '### added public/logo.png' "$tmp/got-input.txt" 2>/dev/null | tail -n 1 || true)
if [[ $after_heading != '(no text diff)' ]]; then
  cfail=$((cfail + 1))
  printf 'FAIL  classifier input: the image is not shown as "### added public/logo.png" then "(no text diff)"\n'
fi
echo "$((cn - cfail)) of $cn classifier input checks pass"

# gather and apply, against a stub gh (apply-cases/bin/gh) that answers from apply-cases/api and
# logs its calls. Nothing here talks to GitHub.
unset GATE_EVENT_ACTION GATE_EVENT_LABEL GATE_EVENT_SENDER GATE_REPO_OWNER PR_HEAD_SHA AGENT_AUTOMERGE
gather=$(dirname "$gate")/gather
apply=$(dirname "$gate")/apply
fx=$here/apply-cases
afail=0; an=0
rc=0

bad() { afail=$((afail + 1)); printf 'FAIL  gather and apply: %s\n' "$1"; }
new_case() { local c; c=$(mktemp -d "$tmp/case.XXXXXX"); cp "$fx"/api/* "$c/"; printf '%s' "$c"; }
sg() { local c=$1; shift; PATH="$fx/bin:$PATH" STUB_DIR=$c "$gather" "$@"; }
sa() { local c=$1; shift; PATH="$fx/bin:$PATH" STUB_DIR=$c "$apply" "$@"; }
# run_gather and run_apply <case> <args>: stdout and stderr go to <case>/out and <case>/err, the status to rc.
run_gather() { local c=$1; shift; rc=0; sg "$c" "$@" >"$c/out" 2>"$c/err" || rc=$?; }
run_apply() { local c=$1; shift; rc=0; sa "$c" "$@" >"$c/out" 2>"$c/err" || rc=$?; }
check() { local name=$1; shift; an=$((an + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
check_not() { local name=$1; shift; an=$((an + 1)); if "$@" >/dev/null 2>&1; then bad "$name"; fi; }
want_rc() { an=$((an + 1)); (( rc == $3 )) || bad "$1: exit $rc, want $3"; }
# The last run must have exited non-zero and printed nothing.
want_fail_clean() { an=$((an + 1)); if (( rc == 0 )) || [[ -s $2/out ]]; then bad "$1: exit $rc, stdout $(wc -c <"$2/out" | tr -d ' ') bytes"; fi; }
marker_of() { head -n 1 "$1" | sed -e 's/^<!-- agent-gate //' -e 's/ -->$//'; }
has_marker_line() { grep -q '^<!-- agent-gate {.*} -->$' <<<"$(head -n 1 "$1")"; }
# Every line of the file after the first has an even number of backticks.
even_ticks() { sed -n '2,$p' "$1" | awk '{ if (gsub(/`/, "&") % 2) bad = 1 } END { exit bad }'; }
bot_comment() { # bot_comment <id> <login> <body file>
  jq -n --argjson id "$1" --arg login "$2" --rawfile body "$3" '{id: $id, user: {login: $login}, body: $body}'
}
comments_file() { jq -s '.' >"$1/comments.json"; } # comments_file <case>, objects on stdin

# --- apply --render: the comment body, with no API calls.
for k in auto flagged dropped fresh; do
  body=$tmp/render-$k.md
  an=$((an + 1))
  if ! "$apply" --render "$fx/outcome-$k.json" 7 >"$body" 2>"$tmp/err"; then
    bad "render $k exited non-zero: $(head -n 1 "$tmp/err")"; continue
  fi
  check "render $k: the first line is the marker" has_marker_line "$body"
  marker_of "$body" >"$tmp/marker.json"
  check "render $k: the marker keeps the tier, reasons, sign-off and record" \
    jq -e --slurpfile o "$fx/outcome-$k.json" \
      '.v == 1 and .tier == $o[0].tier and .reasons == $o[0].reasons and .signoff == $o[0].signoff and .record == $o[0].record and .head == ""' "$tmp/marker.json"
  check "render $k: the body is more than the marker" test "$(wc -l <"$body")" -gt 1
done
check "render flagged: tells the owner how to sign off" grep -q 'Sign off with `/signoff-agent-pr 7` in Claude Code, or add the `approved` label.' "$tmp/render-flagged.md"
check "render flagged: lists the reason detail" grep -qF 'touches .github/workflows/ci.yml' "$tmp/render-flagged.md"
check_not "render auto: has no sign-off instruction" grep -q 'signoff-agent-pr' "$tmp/render-auto.md"
check "render dropped: says the sign-off was dropped" grep -qi 'dropped' "$tmp/render-dropped.md"
check_not "render fresh: has no sign-off instruction" grep -q 'signoff-agent-pr' "$tmp/render-fresh.md"

# The head sha comes from PR_HEAD_SHA.
PR_HEAD_SHA=deadbeef "$apply" --render "$fx/outcome-flagged.json" 7 >"$tmp/render-head.md" || true
check "render: the marker carries PR_HEAD_SHA" jq -e '.head == "deadbeef"' <(marker_of "$tmp/render-head.md")

# Report only: the old gate decides; no record in the marker even when the outcome has one.
"$apply" --render "$fx/outcome-fresh.json" 7 --report-only 'passed (old rules)' >"$tmp/render-ro.md" || true
check "render report-only: first line is the marker" has_marker_line "$tmp/render-ro.md"
check "render report-only: the marker keeps the tier and has no record" \
  jq -e '.tier == "owner" and .signoff == "fresh" and (has("record") and .record == null)' <(marker_of "$tmp/render-ro.md")
check "render report-only: says what the old gate said" grep -qF 'Report only. The current gate: `passed (old rules)`. The new rules would have: `owner (path)`.' "$tmp/render-ro.md"
check "render report-only: says the old gate still decides" grep -q 'old gate still decides' "$tmp/render-ro.md"
check_not "render report-only: has no sign-off instruction" grep -q 'signoff-agent-pr' "$tmp/render-ro.md"
"$apply" --render "$fx/outcome-auto.json" 7 --report-only 'passed' >"$tmp/render-ro-auto.md" || true
check "render report-only auto: says the new rules would have been auto" grep -qF 'The new rules would have: `auto`.' "$tmp/render-ro-auto.md"

# PR-controlled text: a path with "-->", a newline, a heading, a mention, a lone backtick, a tag, a quote, a backslash and a non-ASCII letter.
evil=$'src/a-->b\n# Injected heading @octocat `x <script> "q" \\ caf\xc3\xa9'
jq -n --arg p "$evil" '{tier: "owner", pass: false, signoff: "fresh",
  reasons: [{code: "path", detail: ("touches " + $p)}],
  record: {files: {($p): "s1 modified -"}, reasons: ["path"]},
  classify_paths: null, labels: {add: ["awaiting-owner"], remove: []}}' >"$tmp/evil.json"
"$apply" --render "$tmp/evil.json" 7 >"$tmp/render-evil.md" || true
check "marker safety: the first line is a marker" has_marker_line "$tmp/render-evil.md"
check "marker safety: the marker parses to the same path and detail" \
  jq -e --arg p "$evil" '.record.files[$p] == "s1 modified -" and .reasons[0].detail == ("touches " + $p)' <(marker_of "$tmp/render-evil.md")
check "marker safety: the first line has one \"-->\", at its end" test "$(head -n 1 "$tmp/render-evil.md" | grep -o -e '-->' | wc -l | tr -d ' ')" -eq 1
check_not "marker safety: no raw mention anywhere" grep -q '@octocat' "$tmp/render-evil.md"
check_not "marker safety: the newline did not start a heading" grep -q '^# Injected' "$tmp/render-evil.md"
check "marker safety: every body line has balanced backticks" even_ticks "$tmp/render-evil.md"
check "marker safety: the path is in a code span" grep -qF '`touches src/a-->b # Injected heading' "$tmp/render-evil.md"

# --- gather --classify-input: a saved file list goes through classify-input.jq, with no API call.
c=$(new_case)
printf '%s\n' '["public/logo.png", "src/app.ts"]' >"$c/paths.json"
run_gather "$c" --classify-input "$c/files.json" "$c/paths.json"
want_rc "classify input" "$c" 0
check_not "classify input: no API call" test -e "$c/log"
printf '%s\n' '### added public/logo.png' '(no text diff)' '' '### modified src/app.ts' '@@ -1 +1 @@' '-old' '+new' >"$c/want.txt"
check "classify input: the image shows as added with no text diff, the text file with its patch" diff "$c/want.txt" "$c/out"
printf '%s\n' '["src/app.ts", "gone.txt"]' >"$c/paths.json"
run_gather "$c" --classify-input "$c/files.json" "$c/paths.json"
check "classify input: a listed path the API doesn't return still gets a block" grep -qx '### unknown gone.txt' "$c/out"
printf '%s\n' '{"not": "a list"}' >"$c/paths.json"
run_gather "$c" --classify-input "$c/files.json" "$c/paths.json"
want_fail_clean "classify input: paths that aren't a list" "$c"
# 200,000 characters pass; one more writes nothing and exits 3.
for extra in 0 1; do
  jq -n --argjson n $((199979 + extra)) '[{filename: "big.txt", status: "modified", patch: ("x" * $n)}]' >"$c/files.json"
  printf '%s\n' '["big.txt"]' >"$c/paths.json"
  run_gather "$c" --classify-input "$c/files.json" "$c/paths.json"
  if (( extra == 0 )); then want_rc "classify input: exactly 200,000 characters" "$c" 0
  else want_rc "classify input: 200,001 characters" "$c" 3; [[ ! -s $c/out ]] || bad "classify input: 200,001 characters wrote output"; fi
done
c=$(new_case); printf '%s\n' '["src/app.ts"]' >"$c/paths.json"
run_gather "$c" --classify-input "$c/missing.json" "$c/paths.json"
want_fail_clean "classify input: the saved file list is missing" "$c"
echo '{"not": "a list"}' >"$c/notlist.json"
run_gather "$c" --classify-input "$c/notlist.json" "$c/paths.json"
want_fail_clean "classify input: the saved file list is not a list" "$c"
run_gather "$c" --classify-input "$c/files.json"
want_fail_clean "classify input: a missing argument" "$c"

# --- gather: the facts.
c=$(new_case)
run_gather "$c" o/r 7
want_rc "facts" "$c" 0
check "facts: every key, from the API" jq -e --slurpfile w "$fx/want-facts.json" '. == $w[0]' "$c/out"
check "facts: the gate can read them" "$gate" "$c/out"

# Files from several pages are joined.
c=$(new_case)
{ jq -c '.[0:2]' "$fx/api/files.json"; jq -c '.[2:]' "$fx/api/files.json"; } >"$c/files.json"
run_gather "$c" o/r 7
check "facts: two pages of files give all three files, complete" jq -e '(.files | length) == 3 and .files_complete == true' "$c/out"

# Fewer files than changed_files: not complete.
c=$(new_case)
jq -c '.[0:2]' "$fx/api/files.json" >"$c/files.json"
run_gather "$c" o/r 7
want_rc "facts: fewer files than changed_files" "$c" 0
check "facts: fewer files than changed_files is not complete" jq -e '(.files | length) == 2 and .files_complete == false' "$c/out"

# A missing risk-paths file is an empty list.
c=$(new_case); rm "$c/risk-paths.txt"
run_gather "$c" o/r 7
check "facts: no risk-paths file gives an empty list" jq -e '.risk_paths == []' "$c/out"

# A 404 on risk-paths means "no file" only while the base branch is readable with the same token.
c=$(new_case); rm "$c/risk-paths.txt"
run_gather "$c" o/r 7
check "facts: a 404 and a readable base gives an empty list" jq -e '.risk_paths == []' "$c/out"
check "facts: a 404 and a readable base checked the base" grep -qx 'GET repos/o/r/contents?ref=dev' "$c/log"
c=$(new_case); rm "$c/risk-paths.txt"
STUB_NOT_FOUND='GET repos/o/r/contents?ref=dev' run_gather "$c" o/r 7
want_fail_clean "facts: a 404 and an unreadable base (404)" "$c"
check "facts: an unreadable base says so" grep -q '^gather: .*risk-paths' "$c/err"
c=$(new_case); rm "$c/risk-paths.txt"
STUB_FAIL='GET repos/o/r/contents?ref=dev' run_gather "$c" o/r 7
want_fail_clean "facts: a 404 and a failing base check (500)" "$c"
c=$(new_case)
STUB_FAIL='GET repos/o/r/contents/.github/risk-paths?ref=dev' run_gather "$c" o/r 7
check_not "facts: a 500 on risk-paths does not look for the base" grep -q 'contents?ref' "$c/log"

# Any failed call, or an answer of the wrong shape, exits non-zero with nothing on stdout.
for call in 'GET repos/o/r/pulls/7' 'GET repos/o/r/pulls/7/files' 'GET repos/o/r/contents/.github/risk-paths?ref=dev' 'GET repos/o/r/issues/7/comments'; do
  c=$(new_case)
  STUB_FAIL=$call run_gather "$c" o/r 7
  want_fail_clean "facts: $call fails" "$c"
done
c=$(new_case); echo '{"message": "nope"}' >"$c/files.json"
run_gather "$c" o/r 7
want_fail_clean "facts: the file list is not a list" "$c"
c=$(new_case); echo '["not a comment"]' >"$c/comments.json"
run_gather "$c" o/r 7
want_fail_clean "facts: a comment that is not an object" "$c"
check "facts: a comment that is not an object gets a readable message" grep -q '^gather: ' "$c/err"
check_not "facts: a comment that is not an object has no raw jq error" grep -q '^jq: error' "$c/err"
c=$(new_case); jq 'del(.head)' "$fx/api/pr.json" >"$c/pr.json"
run_gather "$c" o/r 7
want_fail_clean "facts: the PR has no head" "$c"
c=$(new_case); : >"$c/files.json"
run_gather "$c" o/r 7
want_fail_clean "facts: the file list call prints nothing" "$c"
c=$(new_case)
run_gather "$c" o/r seven
want_fail_clean "facts: the PR number is not a number" "$c"

# AGENT_AUTOMERGE: exactly "off" pauses; anything else is "on".
c=$(new_case)
for v in off on paused OFF ''; do
  AGENT_AUTOMERGE=$v run_gather "$c" o/r 7
  want=on; [[ $v == off ]] && want=off
  check "facts: AGENT_AUTOMERGE='$v' gives $want" jq -e --arg w "$want" '.automerge == $w' "$c/out"
done

# The classifier answer: copied as-is when it is a JSON object, otherwise an error answer. No API call.
c=$(new_case)
run_gather "$c" o/r 7
cp "$c/out" "$c/facts.json"; rm "$c/log"
printf '%s\n' '{"answer": "no", "reason": "ordinary change", "extra": [1]}' >"$c/answer.json"
run_gather "$c" --with-classifier "$c/facts.json" "$c/answer.json"
want_rc "classifier: an object" "$c" 0
check "classifier: an object is copied as-is" jq -e '.classifier == {answer: "no", reason: "ordinary change", extra: [1]}' "$c/out"
check "classifier: everything else in the facts is kept" jq -e --slurpfile f "$c/facts.json" 'del(.classifier) == ($f[0] | del(.classifier))' "$c/out"
check_not "classifier: no API call" test -e "$c/log"
echo '["no"]' >"$c/arr.json"; echo '{nope' >"$c/bad.json"; : >"$c/empty.json"; echo '{} {}' >"$c/two.json"
printf '%s\n' '{"answer": "no", "reason": "x"} junk' >"$c/junk.json"
for f in arr bad empty two junk missing; do
  run_gather "$c" --with-classifier "$c/facts.json" "$c/$f.json"
  check "classifier: $f gives the error answer" jq -e '.classifier == {answer: "error", reason: "unreadable classifier answer"}' "$c/out"
done
run_gather "$c" --with-classifier "$c/missing-facts.json" "$c/answer.json"
want_fail_clean "classifier: the facts file is missing" "$c"
run_gather "$c" o/r 7
check "classifier: none given is null" jq -e 'has("classifier") and .classifier == null' "$c/out"
run_gather "$c" o/r 7 --classifier "$c/answer.json"
want_fail_clean "classifier: the old --classifier option is gone" "$c"

# One snapshot: the PR is read twice, the files once, and the head is in the facts.
c=$(new_case)
run_gather "$c" o/r 7 --save-files "$c/saved.json"
want_rc "snapshot" "$c" 0
check "snapshot: the PR was read twice" test "$(grep -cx 'GET repos/o/r/pulls/7' "$c/log")" -eq 2
check "snapshot: the files were read once" test "$(grep -cx 'GET repos/o/r/pulls/7/files' "$c/log")" -eq 1
check "snapshot: the second read of the PR is the last call" test "$(tail -n 1 "$c/log")" = 'GET repos/o/r/pulls/7'
check "snapshot: the saved file list is the one the facts came from" diff <(jq -S . "$c/saved.json") <(jq -S . "$fx/api/files.json")
c=$(new_case)
jq '.head.sha = "def456"' "$fx/api/pr.json" >"$c/pr.second.json"
run_gather "$c" o/r 7 --save-files "$c/saved.json"
want_fail_clean "snapshot: the head moves between the two reads of the PR" "$c"
check "snapshot: the head change is named" grep -q 'the PR changed while it was being read' "$c/err"
check_not "snapshot: nothing is saved when the head moved" test -e "$c/saved.json"
c=$(new_case)
PR_HEAD_SHA=zzz9 run_gather "$c" o/r 7
want_fail_clean "snapshot: PR_HEAD_SHA differs from the API's head" "$c"
check "snapshot: the mismatch is named" grep -q 'zzz9' "$c/err"
c=$(new_case)
PR_HEAD_SHA=abc123 run_gather "$c" o/r 7
check "snapshot: PR_HEAD_SHA equal to the head is fine" jq -e '.head == "abc123"' "$c/out"
c=$(new_case)
STUB_FAIL='GET repos/o/r/pulls/7' run_gather "$c" o/r 7 --save-files "$c/saved.json"
want_fail_clean "snapshot: the PR can't be read" "$c"
c=$(new_case)
run_gather "$c" o/r 7 --save-files "$c/no/such/dir/saved.json"
want_fail_clean "snapshot: the file list can't be saved" "$c"

# fresh_allowed: only the owner adding the "approved" label, on the head the run started with.
c=$(new_case)
fresh() { # fresh <want> <action> <label> <sha> [sender [repo owner]]
  GATE_EVENT_ACTION=$2 GATE_EVENT_LABEL=$3 PR_HEAD_SHA=$4 GATE_EVENT_SENDER=${5-owner} GATE_REPO_OWNER=${6-owner} run_gather "$c" o/r 7
  check "fresh_allowed is $1 for '$2' '$3' '$4' sender '${5-owner}' owner '${6-owner}'" jq -e --argjson w "$1" '.fresh_allowed == $w' "$c/out"
}
fresh true labeled approved abc123
fresh false synchronize approved abc123
fresh false labeled needs-review abc123
fresh false labeled approved ''
fresh false '' '' ''
fresh false labeled approved abc123 claude-bot owner
fresh false labeled approved abc123 '' owner
fresh false labeled approved abc123 '' ''
fresh false labeled approved abc123 owner ''
fresh false labeled approved abc123 Owner owner
GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=approved GATE_EVENT_SENDER=owner GATE_REPO_OWNER=owner run_gather "$c" o/r 7
check "fresh_allowed is false with PR_HEAD_SHA unset" jq -e '.fresh_allowed == false' "$c/out"
GATE_EVENT_ACTION=labeled GATE_EVENT_LABEL=approved PR_HEAD_SHA=abc123 run_gather "$c" o/r 7
check "fresh_allowed is false with the sender and owner unset" jq -e '.fresh_allowed == false' "$c/out"

# The sign-off record: only from a gate comment by github-actions[bot] whose first line is the marker.
rec_old='{"files":{"src/a.ts":"a1 modified -"},"reasons":["path"]}'
rec_new='{"files":{"src/a.ts":"a2 modified -"},"reasons":["path","size"]}'
marker() { printf '<!-- agent-gate {"v":1,"tier":"owner","reasons":[],"signoff":"fresh","record":%s,"head":"abc123"} -->\n\nThe gate says so.\n' "$1"; }
cm() { marker "$3" >"$tmp/cm.md"; bot_comment "$1" "$2" "$tmp/cm.md"; } # cm <id> <login> <record json>
c=$(new_case)
cm 5 'github-actions[bot]' "$rec_old" | comments_file "$c"
run_gather "$c" o/r 7
check "signoff: the record from the bot's marker comment" jq -e --argjson r "$rec_old" '.signoff == $r' "$c/out"

c=$(new_case)
cm 5 mallory "$rec_old" | comments_file "$c"
run_gather "$c" o/r 7
check "signoff: a marker comment by someone else is ignored" jq -e 'has("signoff") and .signoff == null' "$c/out"

c=$(new_case)
{ cm 5 'github-actions[bot]' "$rec_old"; cm 9 mallory "$rec_new"; } | comments_file "$c"
run_gather "$c" o/r 7
check "signoff: the bot's record wins over a newer comment by someone else" jq -e --argjson r "$rec_old" '.signoff == $r' "$c/out"

c=$(new_case)
{ cm 9 'github-actions[bot]' "$rec_new"; cm 5 'github-actions[bot]' "$rec_old"; } | comments_file "$c"
run_gather "$c" o/r 7
want_rc "signoff: two gate comments" "$c" 0
check "signoff: with two gate comments, the newest record" jq -e --argjson r "$rec_new" '.signoff == $r' "$c/out"
check "signoff: with two gate comments, stderr says so" grep -q '2 gate comments' "$c/err"

c=$(new_case)
printf 'Review is running.\n\n<!-- agent-gate {"record": %s} -->\n' "$rec_old" >"$tmp/cm.md"
{ bot_comment 5 'github-actions[bot]' "$tmp/cm.md"; printf 'Some other note.\n' >"$tmp/cm2.md"; bot_comment 6 'github-actions[bot]' "$tmp/cm2.md"; } | comments_file "$c"
run_gather "$c" o/r 7
check "signoff: a bot comment whose first line isn't the marker is ignored" jq -e 'has("signoff") and .signoff == null' "$c/out"

c=$(new_case)
printf '%s\n' '<!-- agent-gate {"v":1,"tier":"auto","reasons":[],"signoff":"none","record":null,"head":"abc123"} -->' >"$tmp/cm.md"
bot_comment 5 'github-actions[bot]' "$tmp/cm.md" | comments_file "$c"
run_gather "$c" o/r 7
check "signoff: a record of null is null, and the key is there" jq -e 'has("signoff") and .signoff == null' "$c/out"

for broken in '<!-- agent-gate {nope -->' '<!-- agent-gate {"v":1,"tier":"owner"} -->' '<!-- agent-gate [] -->' '<!-- agent-gate -->' '<!-- agent-gate {"record":null}'; do
  c=$(new_case)
  printf '%s\n\nbody\n' "$broken" >"$tmp/cm.md"
  bot_comment 5 'github-actions[bot]' "$tmp/cm.md" | comments_file "$c"
  run_gather "$c" o/r 7
  want_fail_clean "signoff: the marker '$broken' can't be read" "$c"
done

# A record written by apply --render, with the awkward path, reads back as the same values.
c=$(new_case)
bot_comment 5 'github-actions[bot]' "$tmp/render-evil.md" | comments_file "$c"
run_gather "$c" o/r 7
check "signoff: the record with a \"-->\" path reads back" jq -e --arg p "$evil" '.signoff.files[$p] == "s1 modified -"' "$c/out"

# --- apply: the labels first, then the comment, then the exit status.
export PR_HEAD_SHA=abc123
lbl() { jq -n '[{name: "approved"}, {name: "awaiting-owner"}]'; }

c=$(new_case); lbl >"$c/labels.json"
STUB_FAIL='DELETE repos/o/r/issues/7/labels/approved' run_apply "$c" o/r 7 "$fx/outcome-dropped.json"
check "apply: a failed label removal exits non-zero" test "$rc" -ne 0
check "apply: a failed label removal was tried" grep -qx 'DELETE repos/o/r/issues/7/labels/approved' "$c/log"
check_not "apply: a failed label removal leaves the comment alone" grep -q 'comments' "$c/log"

c=$(new_case); lbl >"$c/labels.json"
STUB_FAIL='POST repos/o/r/issues/7/labels' run_apply "$c" o/r 7 "$fx/outcome-dropped.json"
check "apply: a failed label add exits non-zero" test "$rc" -ne 0
check_not "apply: a failed label add leaves the comment alone" grep -q 'comments' "$c/log"

c=$(new_case); lbl >"$c/labels.json"
run_apply "$c" o/r 7 "$fx/outcome-dropped.json"
want_rc "apply: a flagged outcome" "$c" 1
printf '%s\n' 'GET repos/o/r/issues/7/labels' 'DELETE repos/o/r/issues/7/labels/approved' 'POST repos/o/r/issues/7/labels' \
  'GET repos/o/r/issues/7/comments' 'POST repos/o/r/issues/7/comments' >"$c/want-log"
check "apply: labels, then the comment, in that order" diff "$c/want-log" "$c/log"
jq -r .body "$c/body.POST.repos_o_r_issues_7_comments" >"$c/comment.md" 2>/dev/null || true
check "apply: the comment's marker has the outcome and the head" jq -e '.tier == "owner" and .signoff == "dropped" and .head == "abc123"' <(marker_of "$c/comment.md")
check "apply: the label add sent awaiting-owner" jq -e '.labels == ["awaiting-owner"]' "$c/body.POST.repos_o_r_issues_7_labels"

c=$(new_case)
run_apply "$c" o/r 7 "$fx/outcome-auto.json"
want_rc "apply: an auto outcome" "$c" 0
check_not "apply: a label that isn't on the PR is not removed" grep -q '^DELETE' "$c/log"
check "apply: an auto outcome still writes the comment" grep -qx 'POST repos/o/r/issues/7/comments' "$c/log"

c=$(new_case); lbl >"$c/labels.json"
STUB_LABEL_GONE=approved run_apply "$c" o/r 7 "$fx/outcome-dropped.json"
want_rc "apply: a label that vanished is ignored" "$c" 1
check "apply: after a vanished label the comment is still written" grep -qx 'POST repos/o/r/issues/7/comments' "$c/log"

# An earlier gate comment by the bot is updated, the newest one; a lookalike by someone else is not.
c=$(new_case)
{ cm 41 'github-actions[bot]' null; cm 30 'github-actions[bot]' null; cm 99 mallory null; } | comments_file "$c"
run_apply "$c" o/r 7 "$fx/outcome-flagged.json"
want_rc "apply: update the comment" "$c" 1
check "apply: the newest bot gate comment is updated" grep -qx 'PATCH repos/o/r/issues/comments/41' "$c/log"
check_not "apply: no second comment is created" grep -qx 'POST repos/o/r/issues/7/comments' "$c/log"

c=$(new_case)
STUB_FAIL='POST repos/o/r/issues/7/comments' run_apply "$c" o/r 7 "$fx/outcome-auto.json"
check "apply: a failed comment write exits non-zero even when the PR passes" test "$rc" -ne 0
c=$(new_case)
STUB_FAIL='GET repos/o/r/issues/7/comments' run_apply "$c" o/r 7 "$fx/outcome-auto.json"
check "apply: a failed comment lookup exits non-zero" test "$rc" -ne 0

# Report only: no label calls, the comment is written, exit 0, and the record is null.
for k in fresh flagged; do
  c=$(new_case); lbl >"$c/labels.json"
  run_apply "$c" o/r 7 "$fx/outcome-$k.json" --report-only 'passed'
  want_rc "apply report-only $k" "$c" 0
  check_not "apply report-only $k: touches no labels" grep -q 'labels' "$c/log"
  check "apply report-only $k: writes the comment" grep -qx 'POST repos/o/r/issues/7/comments' "$c/log"
  jq -r .body "$c/body.POST.repos_o_r_issues_7_comments" >"$c/comment.md" 2>/dev/null || true
  check "apply report-only $k: the record is null and the body says so" jq -e '.record == null' <(marker_of "$c/comment.md")
  check "apply report-only $k: the body says the old gate decides" grep -q 'old gate still decides' "$c/comment.md"
done

# The same errors, both ways: without --report-only apply exits 2; with it, apply exits 0, says what
# went wrong on stderr and prints a "::warning::" line on stdout for the workflow log.
errs() { # errs <name> <case> <apply args...>: run both ways with the same stub settings
  local name=$1 c=$2; shift 2
  run_apply "$c" "$@"
  want_rc "apply $name" "$c" 2
  check_not "apply $name: no warning line without --report-only" grep -q '::warning::' "$c/out"
  run_apply "$c" "$@" --report-only passed
  want_rc "apply report-only $name" "$c" 0
  check "apply report-only $name: warning line on stdout" grep -q '^::warning::agent-gate (report only): ' "$c/out"
  check "apply report-only $name: the message on stderr" grep -q '^apply: ' "$c/err"
  check "apply report-only $name: stdout is just the warning" test "$(grep -vc '^::warning::' "$c/out")" -eq 0
}
c=$(new_case); echo '{"tier":"auto"}' >"$c/bad.json"
errs "malformed outcome" "$c" o/r 7 "$c/bad.json"
c=$(new_case)
STUB_FAIL='POST repos/o/r/issues/7/comments' errs "failed comment write" "$c" o/r 7 "$fx/outcome-auto.json"
c=$(new_case)
STUB_FAIL='GET repos/o/r/issues/7/comments' errs "failed comment read" "$c" o/r 7 "$fx/outcome-auto.json"
c=$(new_case)
unset PR_HEAD_SHA; STUB_FAIL='GET repos/o/r/pulls/7' errs "failed head lookup" "$c" o/r 7 "$fx/outcome-auto.json"; export PR_HEAD_SHA=abc123
c=$(new_case); echo '[{"id": 1, "user": "nobody"}, "x"]' >"$c/comments.json"
errs "comment that is not an object" "$c" o/r 7 "$fx/outcome-auto.json"
check_not "apply: a comment that is not an object has no raw jq error" grep -q '^jq: error' "$c/err"
c=$(new_case)
errs "bad repo" "$c" notarepo 7 "$fx/outcome-auto.json"

# A record too big for one comment (a signed-off PR with hundreds of files): say so, and change nothing.
c=$(new_case)
jq -n '{tier: "owner", pass: true, signoff: "fresh", reasons: [], classify_paths: null,
        record: {files: ([range(0; 800) | {key: ("src/dir/file-\(.)-" + ("x" * 60)), value: "sha1 modified -"}] | from_entries),
                 reasons: ["path"]},
        labels: {add: [], remove: ["awaiting-owner"]}}' >"$c/big.json"
run_apply "$c" o/r 7 "$c/big.json"
want_rc "apply: a comment over 65,536 characters" "$c" 2
check "apply: an oversize comment says it is too long to store" grep -q '^apply: the gate comment is too long to store' "$c/err"
check_not "apply: an oversize comment makes no API call" test -e "$c/log"
# Report only stores no record, so the same outcome fits; it still exits 0 either way.
run_apply "$c" o/r 7 "$c/big.json" --report-only passed
want_rc "apply report-only: the same outcome" "$c" 0
check "apply report-only: the same outcome is written, without its record" grep -qx 'POST repos/o/r/issues/7/comments' "$c/log"

# Many long reasons fill the report-only body too.
c=$(new_case)
jq -n '{tier: "owner", pass: false, signoff: "none", record: null, classify_paths: null,
        reasons: [range(0; 80) | {code: "path", detail: ("x" * 1000)}],
        labels: {add: ["awaiting-owner"], remove: []}}' >"$c/long.json"
errs "reasons over 65,536 characters" "$c" o/r 7 "$c/long.json"
check "apply report-only: long reasons say the comment is too long" grep -q 'too long to store' "$c/out"
check_not "apply: long reasons make no API call" test -e "$c/log"

# The head sha: PR_HEAD_SHA, or the PR's own when it is unset.
c=$(new_case)
unset PR_HEAD_SHA; run_apply "$c" o/r 7 "$fx/outcome-auto.json"; export PR_HEAD_SHA=abc123
jq -r .body "$c/body.POST.repos_o_r_issues_7_comments" >"$c/comment.md" 2>/dev/null || true
check "apply: with PR_HEAD_SHA unset the head comes from the API" jq -e '.head == "abc123"' <(marker_of "$c/comment.md")
check "apply: with PR_HEAD_SHA unset the PR is read" grep -qx 'GET repos/o/r/pulls/7' "$c/log"
c=$(new_case)
PR_HEAD_SHA=zzz9 run_apply "$c" o/r 7 "$fx/outcome-auto.json"
jq -r .body "$c/body.POST.repos_o_r_issues_7_comments" >"$c/comment.md" 2>/dev/null || true
check "apply: PR_HEAD_SHA goes into the marker" jq -e '.head == "zzz9"' <(marker_of "$c/comment.md")
check_not "apply: with PR_HEAD_SHA set the PR is not read" grep -qx 'GET repos/o/r/pulls/7' "$c/log"
c=$(new_case)
unset PR_HEAD_SHA; STUB_FAIL='GET repos/o/r/pulls/7' run_apply "$c" o/r 7 "$fx/outcome-auto.json"; export PR_HEAD_SHA=abc123
check "apply: a failed head lookup exits non-zero" test "$rc" -ne 0
check_not "apply: a failed head lookup changes nothing" grep -qE '^(POST|PATCH|DELETE)' "$c/log"

# A failing jq while counting the labels is an error, not a skipped label step.
real_jq=$(command -v jq)
shim=$tmp/jqshim; mkdir "$shim"
printf '%s\n' '#!/usr/bin/env bash' \
  'for a in "$@"; do [[ $a == "$JQ_FAIL_ON" ]] && { echo "jq: injected failure" >&2; exit 5; }; done' \
  "exec \"$real_jq\" \"\$@\"" >"$shim/jq"
chmod +x "$shim/jq"
jq -n '{tier: "auto", pass: true, reasons: [], signoff: "none", record: null, classify_paths: null,
        labels: {add: ["awaiting-owner"], remove: ["approved"]}}' >"$tmp/outcome-both.json"
c=$(new_case); lbl >"$c/labels.json"
JQ_FAIL_ON='.labels.remove | length' PATH="$shim:$PATH" run_apply "$c" o/r 7 "$tmp/outcome-both.json"
want_rc "apply: the remove count fails" "$c" 2
check_not "apply: the remove count fails, so no label or comment is written" grep -qE '^(POST|PATCH|DELETE)' "$c/log"
c=$(new_case); lbl >"$c/labels.json"
JQ_FAIL_ON='.labels.add | length' PATH="$shim:$PATH" run_apply "$c" o/r 7 "$tmp/outcome-both.json"
want_rc "apply: the add count fails" "$c" 2
check_not "apply: the add count fails, so the comment is not written" grep -q 'comments' "$c/log"
check_not "apply: the add count fails, so no labels are added" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"
c=$(new_case); lbl >"$c/labels.json"
run_apply "$c" o/r 7 "$tmp/outcome-both.json"
want_rc "apply: both counts work, a passing outcome" "$c" 0
check "apply: both counts work, the labels are changed" grep -qx 'POST repos/o/r/issues/7/labels' "$c/log"

# --gate-error: the report-only comment for a run where the new gate had no outcome.
c=$(new_case)
run_apply "$c" o/r 7 --report-only 'success' --gate-error 'gather: can'"'"'t read PR #7: HTTP 500 @octocat `x`'
want_rc "apply gate-error" "$c" 0
jq -r .body "$c/body.POST.repos_o_r_issues_7_comments" >"$c/comment.md" 2>/dev/null || true
check "apply gate-error: the first line is a marker with no record" jq -e '(has("record") and .record == null)' <(marker_of "$c/comment.md")
check "apply gate-error: says report only, the old gate's result and the error" grep -qF 'Report only. The current gate: `success`. The new gate hit an error and made no decision.' "$c/comment.md"
check "apply gate-error: shows the message in a code span, mention defused" grep -qF '`gate-error`: `gather' "$c/comment.md"
check_not "apply gate-error: no raw mention" grep -q '@octocat' "$c/comment.md"
check_not "apply gate-error: changes no labels" grep -q 'labels' "$c/log"
# The read-back goes through gather: a case whose only comment is the one apply just wrote.
c2=$(new_case)
bot_comment 5 'github-actions[bot]' "$c/comment.md" | comments_file "$c2"
run_gather "$c2" o/r 7
want_rc "apply gate-error: gather reads the comment back" "$c2" 0
check "apply gate-error: gather reads its marker as no sign-off" jq -e 'has("signoff") and .signoff == null' "$c2/out"
c=$(new_case)
run_apply "$c" o/r 7 --gate-error 'x'
want_rc "apply gate-error without report-only" "$c" 2
check_not "apply gate-error without report-only: writes nothing" test -e "$c/log"

# --head: the snapshot's head goes into the marker, ahead of PR_HEAD_SHA, and the PR is not read.
c=$(new_case)
PR_HEAD_SHA=zzz9 run_apply "$c" o/r 7 "$fx/outcome-auto.json" --head 5ca1ab1e
want_rc "apply --head" "$c" 0
jq -r .body "$c/body.POST.repos_o_r_issues_7_comments" >"$c/comment.md" 2>/dev/null || true
check "apply --head: the marker has it" jq -e '.head == "5ca1ab1e"' <(marker_of "$c/comment.md")
check_not "apply --head: the PR is not read" grep -qx 'GET repos/o/r/pulls/7' "$c/log"
c=$(new_case)
unset PR_HEAD_SHA; run_apply "$c" o/r 7 "$fx/outcome-auto.json" --head 5ca1ab1e; export PR_HEAD_SHA=abc123
jq -r .body "$c/body.POST.repos_o_r_issues_7_comments" >"$c/comment.md" 2>/dev/null || true
check "apply --head without PR_HEAD_SHA: the marker has it" jq -e '.head == "5ca1ab1e"' <(marker_of "$c/comment.md")
check_not "apply --head without PR_HEAD_SHA: the PR is not read" grep -qx 'GET repos/o/r/pulls/7' "$c/log"
c=$(new_case)
run_apply "$c" o/r 7 "$fx/outcome-auto.json" --head 'not a sha'
want_rc "apply --head with a bad value" "$c" 2
"$apply" --render "$fx/outcome-flagged.json" 7 --head cafe01 >"$tmp/render-head2.md" || true
check "apply --render --head: the marker has it" jq -e '.head == "cafe01"' <(marker_of "$tmp/render-head2.md")

# An outcome that isn't what the gate prints: exit non-zero before any API call.
bad_outcomes='{"tier":"auto"}|{"tier":"maybe","pass":true,"reasons":[],"signoff":"none","record":null,"labels":{"add":[],"remove":[]}}|{"tier":"auto","pass":"yes","reasons":[],"signoff":"none","record":null,"labels":{"add":[],"remove":[]}}|{"tier":"auto","pass":true,"reasons":[],"signoff":"none","record":null,"labels":{"add":[1],"remove":[]}}|{"tier":"auto","pass":true,"reasons":[{"code":"x"}],"signoff":"none","record":null,"labels":{"add":[],"remove":[]}}|{"tier":"auto","pass":true,"reasons":[],"signoff":"none","labels":{"add":[],"remove":[]}}|[]|{|'
c=$(new_case); n=0
while IFS= read -r -d '|' o; do
  n=$((n + 1)); printf '%s\n' "$o" >"$c/o$n.json"
  run_apply "$c" o/r 7 "$c/o$n.json"
  check "apply: malformed outcome $n exits non-zero" test "$rc" -ne 0
  check_not "apply: malformed outcome $n makes no API call" test -e "$c/log"
done <<<"$bad_outcomes"
: >"$c/o0.json"
run_apply "$c" o/r 7 "$c/o0.json"
check "apply: an empty outcome file exits non-zero" test "$rc" -ne 0
run_apply "$c" o/r 7 "$c/missing.json"
check "apply: a missing outcome file exits non-zero" test "$rc" -ne 0
unset PR_HEAD_SHA

echo "$((an - afail)) of $an gather and apply checks pass"
(( fail == 0 && wfail == 0 && cfail == 0 && afail == 0 ))

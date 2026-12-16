#!/usr/bin/env bash
# Run every case in gate-cases.json against the gate and report the ones that disagree.
# Each case is {"name", "facts", "want"}: facts are merged over the defaults below, and
# only the keys in want are compared. want.reasons is a list of codes, compared as a set.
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
(( fail == 0 && wfail == 0 ))

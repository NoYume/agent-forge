#!/usr/bin/env bash
# The tests for ready, in the template's folder and in the copy, and one for labels.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export PATH=$root/review/tests/bin:$PATH STUB_DIR=$tmp/case
mkdir "$STUB_DIR"

n=0 fail=0
# is <name> <status> <output> <command>...
is() {
  local name=$1 want="$2 $3" rc=0 got; shift 3
  got=$("$@") || rc=$?
  n=$((n + 1)); [[ "$rc $got" == "$want" ]] || { fail=$((fail + 1)); echo "FAIL  $name: want $want, got $rc $got"; }
}
pr() { echo "{\"title\": \"One\", \"draft\": $1, \"label\": $2, \"labels\": [1, 2]}" >"$STUB_DIR/pr.json"; }
for gate in "$root/review/templates/agent-repo/.github/agent-gate" "$root/.github/agent-gate"; do
  pr true true; is "a draft" 3 "One is a draft" "$gate/ready" "$STUB_DIR"
  pr false true; is "a label" 0 "One is ready" "$gate/ready" "$STUB_DIR"
done
is "labels" 0 "2 labels" "$root/review/labels" "$STUB_DIR"
echo "$((n - fail)) of $n ready checks pass"
(( fail == 0 ))

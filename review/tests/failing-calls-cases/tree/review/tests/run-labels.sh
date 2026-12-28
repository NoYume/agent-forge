#!/usr/bin/env bash
# The test for labels. It reads stdin first, which holds nothing.
set -euo pipefail
cat
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export PATH=$root/review/tests/bin:$PATH STUB_DIR=$tmp/case
mkdir "$STUB_DIR"
echo '{"labels": []}' >"$STUB_DIR/pr.json"
got=$("$root/review/labels" "$STUB_DIR")
if [[ $got != "0 labels" ]]; then echo "1 of 1 labels checks failed"; exit 1; fi
echo "1 of 1 labels checks pass"

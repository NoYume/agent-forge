#!/usr/bin/env bash
# Run every case in cases.tsv against the guard and report the ones that disagree.
# GUARD picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
guard=${GUARD:-$here/../git-guard.sh}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

g() { git -c user.name=test -c user.email=test@example.com -c init.defaultBranch=main "$@"; }
repo() { # repo <name> <branch> [commit]
  g init -q "$tmp/$1"
  g -C "$tmp/$1" checkout -q -b "$2" 2>/dev/null || true
  [[ ${3:-} == commit ]] && g -C "$tmp/$1" commit -q --allow-empty -m init
  return 0
}
mkdir "$tmp/none"
repo empty main
repo main main commit
repo dev dev commit
repo feature feature/x commit
repo override main commit
printf '%s  push-main\n' "$tmp/override" > "$tmp/overrides"

fail=0; n=0
while IFS=$'\t' read -r want state cmd; do
  [[ -z $want || $want == \#* ]] && continue
  n=$((n + 1))
  cmd=${cmd//\{main\}/$tmp/main}
  out=$(jq -n --arg c "$cmd" --arg d "$tmp/$state" '{tool_input: {command: $c}, cwd: $d}' |
    GIT_GUARD_OVERRIDES="$tmp/overrides" "$guard")
  got=allow
  [[ $(jq -r '.hookSpecificOutput.permissionDecision // empty' <<<"$out" 2>/dev/null) == deny ]] && got=deny
  if [[ $got != "$want" ]]; then
    fail=$((fail + 1))
    printf 'FAIL  want %s, got %s  [%s]  %s\n' "$want" "$got" "$state" "$cmd"
  fi
done < "$here/cases.tsv"

echo "$((n - fail)) of $n guard cases pass"
(( fail == 0 ))

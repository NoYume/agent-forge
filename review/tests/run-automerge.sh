#!/usr/bin/env bash
# Tests for review/agent-automerge. Nothing here talks to GitHub: gh is the stub in
# automerge-cases/bin, and HOME is a temp folder, so the state file is a test file.
# AUTOMERGE picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
script=${AUTOMERGE:-$here/../agent-automerge}
setup=$here/../agent-repo-setup
stub=$here/automerge-cases/bin
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT
unset STUB_FAIL STUB_REPO_LIST_FAIL STUB_GATE_ERROR

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
check_not() { local name=$1; shift; n=$((n + 1)); if "$@" >/dev/null 2>&1; then bad "$name"; fi; }
want_rc() { n=$((n + 1)); (( rc == $3 )) || bad "$1: exit $rc, want $3  $(head -c 300 "$2/err" 2>/dev/null | tr '\n' ' ')"; }
want_nonzero() { n=$((n + 1)); (( rc != 0 )) || bad "$1: exit 0, want non-zero"; }

# A world: o/a and o/b have the gate, o/c does not. o/a: PR 1 has auto-merge on, PR 2 does not.
# o/b: PR 3 has it on. o/c: PR 9 has it on and must never be touched. PR 1 has two gate runs,
# the newest listed first; the others have one.
on='{"enabledAt": "t"}'
new_world() {
  local c; c=$(mktemp -d "$tmp/case.XXXXXX")
  mkdir "$c/home"
  printf '%s\n' o/a o/b o/c >"$c/repos.txt"
  printf '%s\n' o/a o/b >"$c/gated.txt"
  printf 'on' >"$c/var.o_b"
  jq -n --argjson on "$on" '[{number: 1, headRefOid: "aaa1", autoMergeRequest: $on},
                             {number: 2, headRefOid: "aaa2", autoMergeRequest: null}]' >"$c/prs.o_a.json"
  jq -n --argjson on "$on" '[{number: 3, headRefOid: "bbb3", autoMergeRequest: $on}]' >"$c/prs.o_b.json"
  jq -n --argjson on "$on" '[{number: 9, headRefOid: "ccc9", autoMergeRequest: $on}]' >"$c/prs.o_c.json"
  echo '[{"databaseId": 101, "createdAt": "2026-12-16T10:00:00Z"}, {"databaseId": 102, "createdAt": "2026-12-16T11:00:00Z"}]' >"$c/runs.aaa1.json"
  echo '[{"databaseId": 103, "createdAt": "2026-12-16T10:00:00Z"}]' >"$c/runs.aaa2.json"
  echo '[{"databaseId": 104, "createdAt": "2026-12-16T10:00:00Z"}]' >"$c/runs.bbb3.json"
  : >"$c/log"
  printf '%s' "$c"
}
# am <case> [VAR=value ...] -- <args>: run the script. Output goes to <case>/out and <case>/err.
am() {
  local c=$1; shift; local envs=()
  while [[ $1 != -- ]]; do envs+=("$1"); shift; done
  shift; rc=0
  env HOME="$c/home" PATH="$stub:$PATH" STUB_DIR="$c" ${envs[@]+"${envs[@]}"} "$script" "$@" >"$c/out" 2>"$c/err" || rc=$?
}
state() { printf '%s/home/.claude/agent-automerge-paused.tsv' "$1"; }
logged() { grep -Fxq -- "$2" "$1/log"; }
writes() { grep -cE '^(variable set|pr merge|run rerun) ' "$1/log" || true; }

# --- no subcommand, unknown subcommand or option: usage, exit 64, nothing called.
c=$(new_world)
am "$c" -- ; want_rc "no subcommand" "$c" 64
check "no subcommand: usage on stderr" grep -qi usage "$c/err"
am "$c" -- stop; want_rc "unknown subcommand" "$c" 64
check "unknown subcommand: usage on stderr" grep -qi usage "$c/err"
am "$c" -- pause resume; want_rc "two subcommands" "$c" 64
am "$c" -- status --force; want_rc "unknown option" "$c" 64
check "bad usage: gh was never called" test ! -s "$c/log"

# --- status: one line per gated repo; an unset variable reads "on (unset)".
c=$(new_world)
am "$c" -- status; want_rc "status" "$c" 0
check "status: o/a is unset" grep -Fxq 'o/a  on (unset)' "$c/out"
check "status: o/b is on" grep -Fxq 'o/b  on' "$c/out"
check_not "status: o/c has no gate and is not listed" grep -q 'o/c' "$c/out"
check "status: the owner's repos were listed" logged "$c" 'repo list NoYume --no-archived --limit 1000 --json nameWithOwner --jq .[].nameWithOwner'
check "status: no writes" test "$(writes "$c")" -eq 0
printf 'off' >"$c/var.o_a"
am "$c" -- status
check "status: off shows as off" grep -Fxq 'o/a  off' "$c/out"
am "$c" STUB_FAIL=actions/variables -- status; want_nonzero "status: a failed read"
check "status: a failed read says which repo" grep -q 'o/a' "$c/err"
check "status: a failed read prints the repo as unknown" grep -Fxq 'o/a  unknown' "$c/out"

# --- pause: the variable first on every gated repo, then auto-merge off where it was on.
c=$(new_world)
am "$c" -- pause; want_rc "pause" "$c" 0
check "pause: o/a set to off" logged "$c" 'variable set AGENT_AUTOMERGE --body off -R o/a'
check "pause: o/b set to off" logged "$c" 'variable set AGENT_AUTOMERGE --body off -R o/b'
check "pause: auto-merge off on o/a#1" logged "$c" 'pr merge 1 --disable-auto -R o/a'
check "pause: auto-merge off on o/b#3" logged "$c" 'pr merge 3 --disable-auto -R o/b'
check_not "pause: o/a#2 had no auto-merge, left alone" grep -q 'pr merge 2 ' "$c/log"
check_not "pause: o/c has no gate, never written to" grep -qE '(variable set|pr merge).* -R o/c' "$c/log"
check "pause: every variable is set before the first auto-merge change" bash -c '
  last=$(grep -n "^variable set" "$1" | tail -n 1 | cut -d: -f1)
  first=$(grep -n "^pr merge" "$1" | head -n 1 | cut -d: -f1)
  [[ -n $last && -n $first ]] && (( last < first ))' _ "$c/log"
check "pause: the state file lists both PRs" test "$(cat "$(state "$c")")" = "$(printf 'o/a\t1\no/b\t3')"
check "pause: o/a#2, auto-merge off, has its newest gate run re-run" logged "$c" 'run rerun 103 -R o/a'
check "pause: o/a#1's newest gate run re-run" logged "$c" 'run rerun 102 -R o/a'
check "pause: o/b#3's gate run re-run" logged "$c" 'run rerun 104 -R o/b'
check_not "pause: an older run is not re-run" logged "$c" 'run rerun 101 -R o/a'
check_not "pause: o/c has no gate, no re-run" grep -q '^run .* -R o/c' "$c/log"
check "pause: every re-run comes after the variable is off" bash -c '
  last=$(grep -n "^variable set" "$1" | tail -n 1 | cut -d: -f1)
  first=$(grep -n "^run rerun" "$1" | head -n 1 | cut -d: -f1)
  [[ -n $last && -n $first ]] && (( last < first ))' _ "$c/log"
am "$c" -- status
check "pause: status now reads off" grep -Fxq 'o/b  off' "$c/out"

# --- pause twice: nothing lost, nothing duplicated.
am "$c" -- pause; want_rc "pause twice" "$c" 0
check "pause twice: the state file is unchanged" test "$(cat "$(state "$c")")" = "$(printf 'o/a\t1\no/b\t3')"
# A PR that is on the list but has auto-merge on again is not listed twice.
c=$(new_world)
mkdir -p "$c/home/.claude"; printf 'o/a\t1\n' >"$(state "$c")"
am "$c" -- pause; want_rc "pause with a record already there" "$c" 0
check "pause: no duplicate line, the other PR added" test "$(cat "$(state "$c")")" = "$(printf 'o/a\t1\no/b\t3')"

# --- pause --dry-run: prints the writes, makes none, keeps no state.
for form in "pause --dry-run" "--dry-run pause"; do
  c=$(new_world)
  # shellcheck disable=SC2086
  am "$c" -- $form; want_rc "$form" "$c" 0
  check "$form: no write reached gh" test "$(writes "$c")" -eq 0
  check "$form: no state file" test ! -e "$(state "$c")"
  check "$form: the variable writes are printed" grep -Fxq 'would run: gh variable set AGENT_AUTOMERGE --body off -R o/a' "$c/out"
  check "$form: the auto-merge writes are printed" grep -Fxq 'would run: gh pr merge 3 --disable-auto -R o/b' "$c/out"
  check "$form: the re-runs are printed" grep -Fxq 'would run: gh run rerun 103 -R o/a' "$c/out"
  check "$form: the PRs still have auto-merge on" jq -e '.[0].autoMergeRequest != null' "$c/prs.o_a.json"
done

# --- pause when a call fails: the rest still runs, the exit is non-zero, stderr says which.
c=$(new_world)
am "$c" STUB_FAIL='variable set AGENT_AUTOMERGE --body off -R o/a' -- pause; want_nonzero "pause: a failed variable set"
check "pause: a failed set says which repo" grep -q 'o/a' "$c/err"
check "pause: o/b was still set" logged "$c" 'variable set AGENT_AUTOMERGE --body off -R o/b'
check "pause: o/a's PR was still taken off auto-merge" logged "$c" 'pr merge 1 --disable-auto -R o/a'
c=$(new_world)
am "$c" STUB_FAIL='pr merge 1 --disable-auto -R o/a' -- pause; want_nonzero "pause: a failed disable"
check "pause: a failed disable says which PR" grep -q 'o/a#1' "$c/err"
check "pause: a PR that could not be turned off is not recorded" test "$(cat "$(state "$c")")" = "$(printf 'o/b\t3')"
c=$(new_world)
am "$c" STUB_FAIL='run rerun 103 -R o/a' -- pause; want_nonzero "pause: a failed re-run"
check "pause: a failed re-run says which run and PR" grep -q 'run 103 of o/a#2' "$c/err"
check "pause: the other re-runs still happened" logged "$c" 'run rerun 104 -R o/b'
check "pause: the state file is written although a re-run failed" test "$(cat "$(state "$c")")" = "$(printf 'o/a\t1\no/b\t3')"
c=$(new_world)
am "$c" STUB_FAIL='run list -R o/a --workflow risk-gate.yml --commit aaa2' -- pause; want_nonzero "pause: a failed run lookup"
check "pause: a failed run lookup says which PR" grep -q 'o/a#2' "$c/err"
c=$(new_world)
rm "$c/runs.aaa2.json"
am "$c" -- pause; want_rc "pause: a PR with no gate run" "$c" 0
check "pause: a PR with no gate run is mentioned" grep -q 'o/a#2' "$c/err"

# --- resume: variable on, recorded open PRs back on auto-merge, newest gate runs re-run, state gone.
c=$(new_world)
am "$c" -- pause
mkdir -p "$c/home/.claude"; printf 'o/a\t5\n' >>"$(state "$c")"; printf 'MERGED' >"$c/state.o_a.5"   # recorded, since merged
am "$c" -- resume; want_rc "resume" "$c" 0
check "resume: o/a set to on" logged "$c" 'variable set AGENT_AUTOMERGE --body on -R o/a'
check "resume: o/b set to on" logged "$c" 'variable set AGENT_AUTOMERGE --body on -R o/b'
check "resume: o/a#1 back on auto-merge" logged "$c" 'pr merge 1 --auto --rebase -R o/a'
check "resume: o/b#3 back on auto-merge" logged "$c" 'pr merge 3 --auto --rebase -R o/b'
check_not "resume: the merged PR is left alone" grep -q 'pr merge 5 ' "$c/log"
check_not "resume: o/a#2 was never recorded, left alone" grep -q 'pr merge 2 ' "$c/log"
check "resume: the newest gate run of o/a#1 re-run" logged "$c" 'run rerun 102 -R o/a'
check "resume: o/a#2 re-run too" logged "$c" 'run rerun 103 -R o/a'
check "resume: o/b#3 re-run" logged "$c" 'run rerun 104 -R o/b'
check_not "resume: an older run is not re-run" logged "$c" 'run rerun 101 -R o/a'
check_not "resume: o/c has no gate, never written to" grep -qE '(variable set|pr merge|run rerun).* -R o/c' "$c/log"
check "resume: the state file is gone" test ! -e "$(state "$c")"
check "resume: every restore comes after the variable is on" bash -c '
  last=$(grep -n "^variable set" "$1" | tail -n 1 | cut -d: -f1)
  first=$(grep -n "^pr merge 1 --auto" "$1" | head -n 1 | cut -d: -f1)
  [[ -n $last && -n $first ]] && (( last < first ))' _ "$c/log"

# --- resume with no state file still sets the variable and re-runs the gates.
c=$(new_world)
am "$c" -- resume; want_rc "resume without a state file" "$c" 0
check "resume without a state file: variable set" logged "$c" 'variable set AGENT_AUTOMERGE --body on -R o/a'
check "resume without a state file: gate re-run" logged "$c" 'run rerun 104 -R o/b'
check_not "resume without a state file: no auto-merge turned on" grep -q '^pr merge' "$c/log"

# --- resume with one failing re-enable: non-zero, that line kept, the rest done.
c=$(new_world)
am "$c" -- pause
am "$c" STUB_FAIL='pr merge 3 --auto --rebase -R o/b' -- resume; want_nonzero "resume: a failed re-enable"
check "resume: a failed re-enable says which PR" grep -q 'o/b#3' "$c/err"
check "resume: the failed line stays in the state file" test "$(cat "$(state "$c")")" = "$(printf 'o/b\t3')"
check "resume: the other PR was restored" logged "$c" 'pr merge 1 --auto --rebase -R o/a'
check "resume: the gates were still re-run" logged "$c" 'run rerun 104 -R o/b'

# --- resume where the state of a recorded PR can't be read: kept, non-zero.
c=$(new_world)
am "$c" -- pause
am "$c" STUB_FAIL='pr view 1 ' -- resume; want_nonzero "resume: an unreadable PR"
check "resume: an unreadable PR stays recorded" test "$(cat "$(state "$c")")" = "$(printf 'o/a\t1')"

# --- resume with a failed re-run: non-zero, but the state file is still removed (the PRs were restored).
c=$(new_world)
am "$c" -- pause
am "$c" STUB_FAIL='run rerun 102 -R o/a' -- resume; want_nonzero "resume: a failed re-run"
check "resume: a failed re-run says which run" grep -q '102' "$c/err"
check "resume: the other re-runs still happened" logged "$c" 'run rerun 104 -R o/b'
check "resume: the state file is removed although a re-run failed" test ! -e "$(state "$c")"

# --- resume where a PR has no gate run: nothing to re-run, said on stderr, not an error.
c=$(new_world)
rm "$c/runs.aaa2.json"
am "$c" -- resume; want_rc "resume: a PR with no gate run" "$c" 0
check "resume: a PR with no gate run is mentioned" grep -q 'o/a#2' "$c/err"

# --- resume --dry-run: prints the writes, makes none, keeps the state file as it was.
c=$(new_world)
am "$c" -- pause
before=$(cat "$(state "$c")"); : >"$c/log"
am "$c" -- resume --dry-run; want_rc "resume --dry-run" "$c" 0
check "resume --dry-run: no write reached gh" test "$(writes "$c")" -eq 0
check "resume --dry-run: the state file is as it was" test "$(cat "$(state "$c")")" = "$before"
check "resume --dry-run: the restore is printed" grep -Fxq 'would run: gh pr merge 1 --auto --rebase -R o/a' "$c/out"
check "resume --dry-run: the re-run is printed" grep -Fxq 'would run: gh run rerun 102 -R o/a' "$c/out"

# --- finding the gate: a 404 on the gate file means no gate; any other failure is an error.
c=$(new_world)
am "$c" STUB_GATE_ERROR=o/b -- pause; want_nonzero "a failed gate-file check"
check "a failed gate-file check says which repo" grep -q 'o/b' "$c/err"
check "a failed gate-file check: o/a is still paused" logged "$c" 'variable set AGENT_AUTOMERGE --body off -R o/a'
c=$(new_world)
am "$c" STUB_REPO_LIST_FAIL=1 -- status; want_nonzero "a failed repo list"
check "a failed repo list: nothing else was called" test "$(wc -l <"$c/log" | tr -d ' ')" -eq 1

# --- the two scripts agree on whose repos these are.
n=$((n + 1)); [[ $(grep -m1 '^OWNER=' "$script") == "$(grep -m1 '^OWNER=' "$setup")" ]] || bad "OWNER differs between agent-automerge and agent-repo-setup"

echo "$((n - fail)) of $n automerge checks pass"
finished=1
(( fail == 0 ))

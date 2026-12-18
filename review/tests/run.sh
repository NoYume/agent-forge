#!/usr/bin/env bash
# Run every case in cases.tsv against the guard and report the ones that disagree.
# GUARD picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
guard=${GUARD:-$here/../git-guard.sh}
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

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

# The sign-off rule's cost and its failure mode. verdict <command> [PATH]: allow or deny.
verdict() {
  local out
  out=$(printf '%s' "$1" | jq -Rs --arg d "$tmp/feature" '{tool_input: {command: .}, cwd: $d}' |
    PATH=${2:-$PATH} GIT_GUARD_OVERRIDES="$tmp/overrides" "$guard")
  if [[ $(jq -r '.hookSpecificOutput.permissionDecision // empty' <<<"$out" 2>/dev/null) == deny ]]; then echo deny; else echo allow; fi
}
expect() { # expect <name> <want> <got>
  n=$((n + 1))
  if [[ $3 != "$2" ]]; then fail=$((fail + 1)); printf 'FAIL  %s: want %s, got %s\n' "$1" "$2" "$3"; fi
}
# A long command that names neither file is not looked at by the sign-off rule: well under a second.
long=$(head -c 200000 /dev/zero | tr '\0' 'a')
start=$(date +%s)
got=$(verdict "echo $long")
elapsed=$(( $(date +%s) - start ))
expect "a 200KB command is allowed" allow "$got"
n=$((n + 1)); (( elapsed <= 1 )) || { fail=$((fail + 1)); printf 'FAIL  a 200KB command took %ss\n' "$elapsed"; }
# One that names the script and is too long to check is denied, not left to the hook's timeout.
start=$(date +%s)
got=$(verdict "echo $long; review/signoff-agent-pr 12")
elapsed=$(( $(date +%s) - start ))
expect "a 200KB command naming the script is denied" deny "$got"
n=$((n + 1)); (( elapsed <= 2 )) || { fail=$((fail + 1)); printf 'FAIL  a 200KB command naming the script took %ss\n' "$elapsed"; }
# Without awk the rule can't read the command: one that names the files is denied, others pass.
mkdir "$tmp/noawk"
for tool in bash jq grep git tr sed cat dirname; do ln -s "$(command -v "$tool")" "$tmp/noawk/$tool"; done
expect "no awk: running the script is denied" deny "$(verdict 'review/signoff-agent-pr 12' "$tmp/noawk")"
expect "no awk: naming the script is denied too" deny "$(verdict 'git add review/signoff-agent-pr' "$tmp/noawk")"
expect "no awk: a command that names neither is allowed" allow "$(verdict 'git status' "$tmp/noawk")"

# The reason text. A command the rule could not check is told so, and a sign-off run keeps its own message.
reason_of() { # reason_of <command> [PATH]: the guard's denial reason
  printf '%s' "$1" | jq -Rs --arg d "$tmp/feature" '{tool_input: {command: .}, cwd: $d}' |
    PATH=${2:-$PATH} GIT_GUARD_OVERRIDES="$tmp/overrides" "$guard" | jq -r '.hookSpecificOutput.permissionDecisionReason // empty'
}
has_text() { # has_text <name> <reason> <text> <yes|no>
  local got=no; [[ $2 == *"$3"* ]] && got=yes
  expect "$1" "$4" "$got"
}
r=$(reason_of "echo $long; review/signoff-agent-pr 12")
has_text "too long: the reason says it could not check" "$r" "could not check" yes
has_text "too long: the reason suggests a file" "$r" "Write tool" yes
has_text "too long: the reason is not the sign-off message" "$r" "Signing off a PR is the user" no
r=$(reason_of 'review/signoff-agent-pr 12' "$tmp/noawk")
has_text "no awk: the reason says it could not check" "$r" "could not check" yes
has_text "no awk: the reason is not the sign-off message" "$r" "Signing off a PR is the user" no
r=$(reason_of 'review/signoff-agent-pr 12')
has_text "a sign-off run: the sign-off message" "$r" "Signing off a PR is the user" yes
has_text "a sign-off run: not the could-not-check message" "$r" "could not check" no
# A non-ASCII character must not turn a sign-off run into one the guard could not check.
r=$(reason_of 'review/signoff-agent-pr é')
has_text "non-ASCII sign-off run: the sign-off message" "$r" "Signing off a PR is the user" yes
has_text "non-ASCII sign-off run: not the could-not-check message" "$r" "could not check" no

# The limit is 4000 bytes: a command that names the script is checked up to it and denied just over it. A
# backslash-heavy command at the limit (the slowest to check, bash 3.2 is quadratic on it in a multibyte
# locale) stays well inside the hook's timeout.
pad() { head -c "$1" /dev/zero | tr '\0' 'a'; }
under="echo $(pad 3965); echo review/signoff-agent-pr"   # 4000 characters, names the script, runs nothing
over="echo $(pad 3966); echo review/signoff-agent-pr"     # 4001
expect "the test commands are 4000 and 4001 characters long" "4000 4001" "${#under} ${#over}"
expect "a command of exactly 4000 characters naming the script is checked, and allowed" allow "$(verdict "$under")"
expect "a command of 4001 characters naming the script is denied" deny "$(verdict "$over")"
has_text "just over the limit: the reason says it could not check" "$(reason_of "$over")" "could not check" yes
slow="echo $(head -c 3940 /dev/zero | tr '\0' '\\'); claude -p x; review/signoff-agent-pr"
expect "the slow test command is at most 4000 characters" yes "$([[ ${#slow} -le 4000 ]] && echo yes || echo no)"
# Bytes, not characters: 2100 two-byte characters are over the limit.
bytes="echo $(printf 'é%.0s' $(seq 2100)); echo review/signoff-agent-pr"
expect "a command of under 4000 characters but over 4000 bytes naming the script is denied" deny "$(verdict "$bytes")"
has_text "over the limit in bytes: the reason says it could not check" "$(reason_of "$bytes")" "could not check" yes
# The timer counts whole seconds and CI is slower than this Mac (about 0.5 s here), so the limit is loose: the hook's timeout is 10 s.
start=$(date +%s)
got=$(verdict "$slow")
elapsed=$(( $(date +%s) - start ))
expect "a backslash-heavy command at the limit is denied" deny "$got"
n=$((n + 1)); (( elapsed <= 8 )) || { fail=$((fail + 1)); printf 'FAIL  a backslash-heavy command at the limit took %ss\n' "$elapsed"; }

echo "$((n - fail)) of $n guard cases pass"
finished=1
(( fail == 0 ))

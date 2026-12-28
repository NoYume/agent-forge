# shellcheck shell=bash
# The world of the tests for review/agent-repo-setup: the stubs, a fake template repository and the
# helpers that make a case. run-setup.sh and run-setup-cases.sh load it, and it is not a program of
# its own. here is review/tests.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
script=${SETUP:-$here/../agent-repo-setup}
stub=$here/setup-cases/bin
source "$here/groups.sh"
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap '(( finished )) || { groups_so_far; echo "${0##*/}: stopped before its end" >&2; }; rm -rf "$tmp"; (( finished )) || exit 1' EXIT
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset STUB_FAIL AGENT_REPO_TEMPLATES

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
check_not() { local name=$1; shift; n=$((n + 1)); if "$@" >/dev/null 2>&1; then bad "$name"; fi; }
want_rc() { n=$((n + 1)); (( rc == $2 )) || bad "$1: exit $rc, want $2  $(head -c 300 "$c/err" 2>/dev/null | tr '\n' ' ')"; }

# --- The fake template repository: v1 is the old version, v2 the current one.
tpl_repo=$tmp/tpl
tpl=$tpl_repo/review/templates/agent-repo
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" >"$1"; }
git init -q -b main "$tpl_repo"
put "$tpl/.github/workflows/review.yml" 'review workflow'
put "$tpl/.github/workflows/risk-gate.yml" 'gate workflow v1'
put "$tpl/.github/risk-paths" '# paths'
put "$tpl/.github/agent-gate/gate.jq" 'rules v1'
put "$tpl/.github/agent-gate/run" 'echo run v1'
chmod 755 "$tpl/.github/agent-gate/run"
git -C "$tpl_repo" add -A
git -C "$tpl_repo" commit -q -m v1
v1=$(git -C "$tpl_repo" rev-parse HEAD)
put "$tpl/.github/workflows/risk-gate.yml" 'gate workflow v2'
put "$tpl/.github/workflows/digest.yml" 'digest workflow'
put "$tpl/.github/agent-gate/gate.jq" 'rules v2'
put "$tpl/.github/agent-gate/run" 'echo run v2'
put "$tpl/.github/agent-gate/digest" 'echo digest'
cp "$here/../templates/agent-repo/REVIEW.md" "$tpl/REVIEW.md"   # the starter, as setup installs it
chmod 755 "$tpl/.github/agent-gate/digest"
git -C "$tpl_repo" add -A
git -C "$tpl_repo" commit -q -m v2
ln -s "$tpl" "$tmp/link"            # the live setup reaches the templates through a link too
cp -R "$tpl" "$tmp/plain"           # a copy with no git history

branch=agent/chore/agent-gate-update
title='chore(ci): update the agent gate files'
update_cmd='~/agent-forge/review/agent-repo-setup --update'

# new_repo <old|current|none>: a clone ($w) with main and dev on the same commit, an origin
# ($bare), and the stub's files in a case folder ($c). "none" has no gate at all.
new_repo() {
  c=$(mktemp -d "$tmp/case.XXXXXX")
  mkdir -p "$c/home" "$c/tmp" "$c/remote/github.com/NoYume"
  bare=$c/remote/github.com/NoYume/stub.git
  w=$c/work
  git init -q --bare -b main "$bare"
  git init -q -b main "$w"
  git -C "$w" remote add origin "$bare"
  put "$w/README.md" hi
  case $1 in
    old) git -C "$tpl_repo" archive "$v1" review/templates/agent-repo | tar -x -C "$w" --strip-components=3 ;;
    current) cp -R "$tpl/." "$w/" ;;
  esac
  git -C "$w" add -A
  git -C "$w" commit -q -m init
  git -C "$w" branch dev
  git -C "$w" push -q origin main dev
  git -C "$w" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
  : >"$c/log"
  printf 'needs-review\napproved\nawaiting-owner\n' >"$c/labels.txt"
  if [[ $1 == none ]]; then : >"$c/gate_branches.txt"; else printf 'main\ndev\n' >"$c/gate_branches.txt"; fi
  # The Keychain items, and what a finished setup leaves for the app: both environments limited to
  # main, their secrets and the client id.
  mkdir -p "$c/keychain" "$c/environments/agent-model" "$c/environments/agent-verdict"
  echo FAKE-TOKEN >"$c/keychain/claude-review-oauth"
  printf '%s' "$pem" | base64 >"$c/keychain/agent-forge-app-key"
  env_branches agent-model main; env_branches agent-verdict main
  echo CLAUDE_CODE_OAUTH_TOKEN >"$c/environments/agent-model/secrets"
  printf 'CLAUDE_CODE_OAUTH_TOKEN\nAGENT_APP_KEY\n' >"$c/environments/agent-verdict/secrets"
  echo 'AGENT_APP_CLIENT_ID=Iv23liV6BOjqJkKPtmda' >"$c/variables"
}
pem=$'-----BEGIN RSA PRIVATE KEY-----\nMI-FAKE-PEM'   # stands in for the app's key, which the Keychain holds base64-encoded
env_branches() { local e=$1; shift; printf '%s\n' "$@" >"$c/environments/$e/branches"; }   # env_branches <environment> <branch>...
# dev_commit <message> <command...>: run the command on dev, commit and push it.
dev_commit() {
  local msg=$1; shift
  git -C "$w" checkout -q dev
  (cd "$w" && "$@")
  git -C "$w" add -A
  git -C "$w" commit -q -m "$msg"
  git -C "$w" push -q origin dev
  git -C "$w" checkout -q main
}
# su <args...>: run the script in the clone. TPL picks the template folder, STUB_FAIL a failing call. What it prints goes
# through a pipe, so a test can keep the files from growing and still see it.
su() {
  rc=0
  (cd "$w" && env HOME="$c/home" USER=tester TMPDIR="$c/tmp" PATH="$stub:$PATH" STUB_DIR="$c" STUB_FAIL="${STUB_FAIL:-}" \
    AGENT_REPO_TEMPLATES="${TPL:-$tmp/link}" "$script" "$@") 2>"$c/err" | cat >"$c/out" || rc=$?
}
logged() { grep -Fq -- "$1" "$c/log"; }
writes() { grep -cE '^(pr create|pr edit|label create|api -X|secret set|variable set|repo edit)' "$c/log" || true; }
show() { git -C "$bare" show "$branch:$1" 2>/dev/null; }
mode_of() { git -C "$bare" ls-tree -r "$branch" | awk -v p="$1" '$4 == p {print $1}'; }
branch_exists() { git -C "$bare" rev-parse -q --verify "refs/heads/$branch"; }
worktrees() { git -C "$w" worktree list | wc -l | tr -d ' '; }
body_has() { grep -Fxq -- "$1" "$2"; }
section() { awk -v h="## $2" '/^## /{s = ($0 == h)} s' "$1"; }   # section <body> <heading>
section_has() { section "$1" "$2" | grep -Fxq -- "$3"; }
same_as_template() { cmp -s <(show "$1") "$tpl/$1"; }
# Where an update saves a file it removes or replaces: agent-gate-removed/<today in UTC>/<path without .github/>,
# in the main checkout, ignored by git.
kept=agent-gate-removed/$(date -u +%F)
kept_line() { printf -- '- `%s`, saved as `%s`' "$1" "$kept/${1#.github/}"; }   # kept_line <path>: its line in the PR body
saved() { cat "$w/$kept/${1#.github/}"; }   # saved <path>: the saved copy of a gate file
nothing_kept_in_branch() { test -z "$(git -C "$bare" ls-tree -r --name-only "$branch" | grep agent-gate-removed)"; }
excluded_once() { test "$(grep -cxF '/agent-gate-removed/' "$w/.git/info/exclude")" -eq 1; }
not_in_status() { ! git -C "$w" status --porcelain --ignored=no | grep -q agent-gate-removed; }
in_section() { awk -v h="## $2" '/^## /{s = ($0 == h)} s' "$1" | grep -qF -- "$3"; }   # in_section <body> <heading> <text>

# --- What the default branch has and what GitHub holds for the repo.
ruleset_body() { awk -F'\t' -v n="\"name\":\"$1\"" '$1 ~ /rulesets/ && index($2, n)' "$c/input.log"; }
contexts() { ruleset_body "$1" | tail -n 1 | cut -f2- | jq -r '.rules[] | select(.type == "required_status_checks") | .parameters.required_status_checks[].context' | paste -sd, -; }
ci_wf() { mkdir -p "$c/workflows"; printf 'name: CI\non:\n  pull_request:\njobs:\n  check:\n    runs-on: ubuntu-latest\n    steps:\n      - run: true\n' >"$c/workflows/ci.yml"; }
# put_ruleset <id> <name> <checks>: ruleset 1 is agent-pr: dev and 2 agent-pr: default branch. ruleset.jq says how to write
# the checks.
put_ruleset() { mkdir -p "$c/rulesets"; jq -cn --argjson id "$1" --arg checks "$3" --argjson sent null -f "$here/setup-cases/ruleset.jq" >"$c/rulesets/$1.json"; }
two_job_lines=('  dev:' '    name: risk-gate (dev)' '  default:' '    name: risk-gate (${{ github.event.repository.default_branch }})')
two_job_wf() { mkdir -p "$c/workflows"; printf '%s\n' 'name: Risk gate' 'jobs:' "${two_job_lines[@]}" >"$c/workflows/risk-gate.yml"; }
no_app_setup() { rm -rf "$c/environments" "$c/variables"; }   # a repo where this part of setup never ran
verdict_wf() { two_job_wf; printf '%s\n' '    environment: agent-verdict' >>"$c/workflows/risk-gate.yml"; }
dev_ok='review,risk-gate (dev),risk-gate verdict (dev)@6294574' def_ok='risk-gate (main),risk-gate verdict (main)@6294574'
policy_name='agent-pr: allow risk-gate pull_request_target'
gate_file='[".github/workflows/risk-gate.yml"]'
both_files='[".github/workflows/risk-gate.yml",".github/workflows/digest.yml"]'
policy_sent() { awk -F'\t' '$1 ~ /actions\/policies/' "$c/input.log" | tail -n 1; }
policy_files() { policy_sent | cut -f2- | jq -c '.conditions.workflow_path.include'; }
digest_on() { mkdir -p "$c/workflows"; printf '%s\n' 'on:' "  $1:" >"$c/workflows/digest.yml"; }   # digest_on <event>: the default branch's digest.yml
# put_policy <the files the repo's policy covers, as a JSON array>. As on GitHub, the list holds the
# policy's id and name, and its files and rules are only in the policy's own record.
put_policy() {
  jq -cn --arg n "$policy_name" '{total_count: 1, policies: [{id: 7, name: $n, target: "actions", enforcement: "active"}]}' >"$c/policies.json"
  jq -cn --arg n "$policy_name" --argjson files "$1" '{id: 7, name: $n, target: "actions", enforcement: "active", conditions: {workflow_path: {include: $files, exclude: []}},
    rules: [{type: "restrict_action_events", parameters: {allowed_events: ["pull_request_target"]}}]}' >"$c/policy.7.json"; }
no_dev() { new_repo current; touch "$c/dev_missing" "$c/no_rulesets"; echo main >"$c/gate_branches.txt"; }
review_wf() { mkdir -p "$c/workflows"; printf '%s\n' 'on:' '  pull_request_target:' 'jobs:' '  start:' '    environment: agent-verdict' >"$c/workflows/review.yml"; }

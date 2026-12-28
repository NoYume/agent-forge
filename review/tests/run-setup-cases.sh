#!/usr/bin/env bash
# Starts review/agent-repo-setup in ten cases that reach most of its calls, and checks each exit
# status and what setup reports in the case. run-setup.sh tests setup in full and takes too long for
# a check that runs a runner over and over. The stubs, the temp HOME and SETUP are as there.
source "$(dirname "${BASH_SOURCE[0]}")/setup-cases/lib.sh"

set_up='NoYume/stub is set up for the Agent PR workflow.'
pr=https://github.com/NoYume/stub/pull/1

# The gate's update is on dev and not on main. review/checks/failing-calls lets each different call fail only in the first two
# starts that end with the same status, so the one start of --session that makes the most calls stands before all others.
new_repo old; dev_commit "the update PR" cp -R "$tpl/." .
su --session; want_rc "session: run" 0
check "session: says that main has the older gate files" grep -qF 'main still has the older gate files' "$c/out"

# A public repo that has all that setup makes.
new_repo current; echo public >"$c/visibility.txt"; digest_on pull_request_target; put_policy "$both_files"
su; want_rc "plain: run" 0
check "plain: says the repo is set up" grep -qxF "$set_up" "$c/out"
check_not "plain: the policy is left alone" grep -qE '^api -X (PUT|POST) repos/NoYume/stub/actions/policies' "$c/log"

new_repo current; echo public >"$c/visibility.txt"; digest_on pull_request_target; put_policy "$both_files"
su --check; want_rc "check: run" 0
check "check: says nothing is missing" grep -qxF 'NoYume/stub is fully set up.' "$c/out"
check "check: writes nothing" test "$(writes)" -eq 0

# The default branch has CI and both workflows of the app, and GitHub holds an older policy and dev ruleset.
new_repo current; ci_wf; verdict_wf; review_wf; echo public >"$c/visibility.txt"; digest_on pull_request_target; put_policy "$gate_file"
put_ruleset 1 'agent-pr: dev' 'review,risk-gate,e2e@77'; put_ruleset 2 'agent-pr: default branch' "$def_ok"
su; want_rc "full: run" 0
check "full: says what the policy lacks" grep -qF "the Actions policy '$policy_name' changes conditions.workflow_path.include" "$c/out"
check "full: the policy covers all three workflows" test "$(policy_files)" = '[".github/workflows/risk-gate.yml",".github/workflows/digest.yml",".github/workflows/review.yml"]'
check "full: says what the dev ruleset stops and starts requiring" grep -qxF "  ruleset 'agent-pr: dev' stops requiring: e2e, risk-gate. It starts requiring: check, review verdict, risk-gate (dev), risk-gate verdict (dev)." "$c/out"
check "full: names the CI check" grep -qxF 'CI checks that setup requires on PRs into dev: check' "$c/out"
check "full: the repo-level token is deleted" logged 'secret delete CLAUDE_CODE_OAUTH_TOKEN'
check "full: says the repo is set up" grep -qxF "$set_up" "$c/out"

# Nothing is set up for the app, and there are no rulesets and no policy.
new_repo current; ci_wf; verdict_wf; echo public >"$c/visibility.txt"; digest_on pull_request_target; touch "$c/no_rulesets"; no_app_setup
su; want_rc "fresh: run" 0
check "fresh: the token is stored in agent-model" logged 'secret set CLAUDE_CODE_OAUTH_TOKEN --env agent-model'
check "fresh: the token is stored in agent-verdict" logged 'secret set CLAUDE_CODE_OAUTH_TOKEN --env agent-verdict'
check "fresh: the app's key is stored" logged 'secret set AGENT_APP_KEY --env agent-verdict'
check "fresh: the client id is stored" logged 'variable set AGENT_APP_CLIENT_ID'
check "fresh: the merge settings are written" logged 'repo edit'
check "fresh: the policy covers the gate and the digest" test "$(policy_files)" = "$both_files"
check "fresh: the dev ruleset requires the checks" test "$(contexts 'agent-pr: dev')" = 'review,risk-gate (dev),risk-gate verdict (dev),check'
check "fresh: the default ruleset requires the checks" test "$(contexts 'agent-pr: default branch')" = 'risk-gate (main),risk-gate verdict (main),check'
check "fresh: says the repo is set up" grep -qxF "$set_up" "$c/out"

new_repo old
su --session; want_rc "update: session" 0
check "update: session says the gate files are out of date" grep -qF 'gate files out of date' "$c/out"
su --update; want_rc "update: update" 0
check "update: the PR link is printed last" test "$(tail -n 1 "$c/out")" = "$pr"
check "update: the branch has a changed file from the template" same_as_template .github/agent-gate/run
check "update: the branch has an added file from the template" same_as_template .github/agent-gate/digest

new_repo none
su; want_rc "setup: run" 1
check "setup: says which PR to merge" grep -qxF "  - Merge the setup PR into main: $pr, then run agent-repo-setup again." "$c/out"
for f in .github/agent-gate/run .github/workflows/review.yml .github/workflows/risk-gate.yml; do
  check "setup: the PR's branch has $f" git -C "$bare" cat-file -e "agent/chore/agent-pr-setup:$f"
done

new_repo current; touch "$c/fork"
su; want_rc "fork: run" 0
check "fork: gh's default repo is set" logged 'repo set-default NoYume/stub'
check "fork: says the repo is set up" grep -qxF "$set_up" "$c/out"

no_dev
su; want_rc "nodev: run" 0
check "nodev: dev is made" logged 'api repos/NoYume/stub/git/refs -f ref=refs/heads/dev'
check "nodev: the merge settings are written" logged 'repo edit'
check "nodev: says the repo is set up" grep -qxF "$set_up" "$c/out"

# The stand-in for gh has no answer for `repo create`, so this case ends where GitHub refuses the new repo.
new_repo none; git -C "$w" remote remove origin
su --create private; want_rc "create: run" 1
check "create: main has the workflows" git -C "$w" cat-file -e HEAD:.github/workflows/risk-gate.yml
check "create: asks for a private repo" logged 'repo create NoYume/work --private'
check "create: says the repo is still missing" grep -qxF '  - GitHub repo NoYume/work (see the error above)' "$c/out"

echo "$((n - fail)) of $n setup case checks pass"
finished=1
(( fail == 0 ))

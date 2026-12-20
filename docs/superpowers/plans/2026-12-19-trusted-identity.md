# The trusted identity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The risk gate and the digest run as trusted runs under the owner's GitHub App: the app writes their verdicts as checks, the gate's state lives in those checks, and `agent-repo-setup` and the guard install and protect what that needs.

**Architecture:** One new script, `checks`, is the only code that talks to GitHub's check-runs API. The gate reads its earlier state through it and writes its verdict through it, in a job that runs in the `agent-verdict` environment and mints the app's token. The gate's comment becomes display only, and no run reads a comment as state. `agent-repo-setup` creates the environments, copies the secrets from the Keychain and ties each required check to its source.

**Tech Stack:** bash, jq, GitHub Actions, `gh`, `actions/create-github-app-token` v3.5.0, `actions/checkout` v7.0.1, the gate's pinned `claude-code-action/base-action`, actionlint 1.7.12, zizmor 1.33.1.

**Spec:** `docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`. Read "The identity", "Verdicts and rulesets", "Where the records live", "Changes to the gate", "The digest" and "Setup, guard and rules". `docs/superpowers/specs/2026-12-18-reviewer-trust-proofs.md` holds the tested API calls.

**This is plan 2 of 4.** Plan 3 builds the review workflow and plan 4 the eval, the tally and the rollout. Three things the spec lists near this plan wait for plan 3, because they need the new `review.yml`: the gate rerunning the review, deleting the repo-level `CLAUDE_CODE_OAUTH_TOKEN`, and requiring `review verdict`.

## Global Constraints

- Never edit, commit or switch branches in the live checkout `~/agent-forge`. Work in `.claude/worktrees/<description>` on a branch from `origin/dev`. PRs go into `dev`.
- Commit format: `<type>(<scope>): <summary>`, one line, lowercase, no trailing period, no AI trailer. Types: `feat`, `fix`, `doc`, `chore`.
- Daniel's alone: pushing to `main` or `dev`, merging `dev` into `main`, the sign-off label and command, removing `needs-review`, rulesets and repo settings outside `agent-repo-setup`, installing the app on a repo, and anything that reads the Keychain outside `agent-repo-setup`. Where a step needs one of these, the plan gives him the command and the executor waits.
- Never read or print the model token or the app's key. No test reaches the real Keychain: every test runs with a stub `security` first on `PATH`.
- Every file under `review/templates/agent-repo/` changes together with its copy under `.github/`. `risk-gate.yml` also changes together with its literal copy in `review/tests/run-gate-flow.sh`. Do not edit `review.yml`: an edit stops every review until `dev` reaches `main`.
- A new script joins the `bash -n` and `shellcheck` file lists in `.github/workflows/ci.yml` (lines 22 and 28).
- Before a PR, run every `run:` step of `.github/workflows/ci.yml` locally.
- The guard hook reads Bash command text. Edit `review/signoff-agent-pr` with the Edit tool and never name that path in a Bash command. Text that names a guarded variable or label goes in a file, written with the Write tool.
- Do not write a workflow that imitates a required check.
- Names, exact:
  - app slug `penguin-review-bot`, App ID `6294574`, Client ID `Iv23liV6BOjqJkKPtmda`; the GitHub Actions app is `15368`
  - environments `agent-model` and `agent-verdict`
  - secrets `CLAUDE_CODE_OAUTH_TOKEN` and `AGENT_APP_KEY`; variable `AGENT_APP_CLIENT_ID`
  - Keychain services `claude-review-oauth` and `agent-forge-app-key` (base64 on one line)
  - check names `risk-gate verdict (dev)` and `risk-gate verdict (<default branch>)`
- Pins, exact: `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1`, `actions/create-github-app-token@acaece7d8da19e4b5d04e168913c70a76932682e # v3.5.0`.
- A check's `output.text` holds 65,535 bytes. GitHub cuts a longer text without an error.
- Prose in docs, comments, bot comments and PR bodies follows `skills/updating-documentation/technical-writing.md`. Doc changes go through the `updating-documentation` skill.

## Branches

Tasks 1 and 2 go on `feature/app-setup`, in the worktree `.claude/worktrees/app-setup`. Tasks 3 to 12 go on `feature/gate-app-identity`, in `.claude/worktrees/gate-app-identity`. Both start from `origin/dev`, and neither needs the other's files.

## Calls this plan makes, for Daniel to check

Each is a choice the spec leaves open. Say so before execution if one is wrong.

1. The app made for the proofs, `penguin-review-bot`, is the app the repos use. He installs it on agent-forge and daniellam.
2. A run names its app by the slug the token action reports, and compares it with the slug GitHub puts on each check run. No repo variable holds the app's id, because an agent with his access could change a variable.
3. The state names its PR. A branch stacked on another PR's head carries that PR's checks in its history, and the gate must not read them as its own.
4. The gate's comment keeps no data in its marker. The sign-off command shows the tier and the reasons from the app's check, which nobody else can edit. The spec says the command stays as it is; it has to change either way, because today it reads a comment by `github-actions[bot]`.
5. The classifier answers the lasting-decision question in a second field, `lasting`, so one call covers both questions.
6. The work ships as two PRs: setup and guard first, then the gate, the digest and the sign-off display. With setup first, an early release of `dev` can be repaired by running `agent-repo-setup`.

## Review Focus

These are the conditions the spec implies that the plain cases don't reach. Each is pinned to a step.

1. **A state over the limit in bytes, not characters.** File paths with accents make a state that is under 65,535 characters and over 65,535 bytes. The write must refuse it or shrink it, never store a cut text. Pinned in Task 3, step 1, and Task 4, step 1.
2. **Another PR's state in this PR's history.** A branch built on a signed-off PR's head must not inherit that sign-off. Pinned in Task 3, step 1.
3. **A head with no check.** A run that died, or a push made while the workflow was off, leaves the head without a verdict. The next run must find the state on an earlier head, after a push and after a force-push. Pinned in Task 3, step 1, and Task 11, step 6.
4. **`needs-review` removed by something that is not the owner.** A workflow's token can remove the label and start no run. The next run must still hold the PR. Pinned in Task 7, step 1, and Task 11, step 7.
5. **A tree GitHub truncates.** When the tree call can't list every file, the gate can't see symlinks or submodules. It must flag the PR, not pass it. Pinned in Task 6, step 1.

---

### Task 1: `agent-repo-setup` installs the environments, the secrets and the check sources

**Files:**
- Modify: `review/agent-repo-setup`
- Create: `review/tests/setup-cases/bin/security`
- Modify: `review/tests/setup-cases/bin/gh`, `review/tests/run-setup.sh`

**Interfaces:**
- Consumes: nothing from this plan.
- Produces: in a repo, environments `agent-model` and `agent-verdict` limited to the default branch; `CLAUDE_CODE_OAUTH_TOKEN` in both and `AGENT_APP_KEY` in `agent-verdict`; variable `AGENT_APP_CLIENT_ID`; rulesets whose required checks each carry `integration_id`. Constants at the top of the script, beside `OWNER`: `APP_SLUG=penguin-review-bot`, `APP_ID=6294574`, `APP_CLIENT_ID=Iv23liV6BOjqJkKPtmda`, `ACTIONS_APP_ID=15368`, `APP_KEYCHAIN_SERVICE=agent-forge-app-key`, `APP_SECRET=AGENT_APP_KEY`, `APP_VARIABLE=AGENT_APP_CLIENT_ID`. The repo-level token stays: the old `review.yml` reads it until plan 3.

- [ ] **Step 1: Extend the stubs**

`setup-cases/bin/security`: answers `find-generic-password` only. Without `-w` it exits 0 when `$STUB_DIR/keychain/<service>` exists and 44 when it doesn't. With `-w` it prints that file. Any other call exits 98. The fixture for `agent-forge-app-key` holds `base64` of the text `FAKE-PEM`, and the one for `claude-review-oauth` holds `FAKE-TOKEN`.

`setup-cases/bin/gh` gains explicit answers, placed above the `"api repos/"*` catch-all so none of them falls into it:
- `api repos/o/r/environments/<name>`: 200 when `$STUB_DIR/environments/<name>` exists, else 404. `-X PUT` creates the folder.
- `api repos/o/r/environments/<name>/deployment-branch-policies`: lists the names in `$STUB_DIR/environments/<name>/branches`. `-X POST` appends `name`.
- `secret list --env <name>`: the names in `$STUB_DIR/environments/<name>/secrets`. `secret set <NAME> --env <name>`: reads stdin, appends the name, and saves stdin to `$STUB_DIR/secret.<name>.<NAME>`.
- `variable list` and `variable set <NAME> --body <v>`: `$STUB_DIR/variables`.
- `api repos/o/r` answers `"visibility"` from `$STUB_DIR/visibility.txt`, default `private`.
- `api "repos/o/r/pulls?base=dev&state=all&per_page=1"` and `api repos/o/r/commits/<sha>/check-runs…`: from `$STUB_DIR/newest_pr.json` and `$STUB_DIR/checks.json`, default empty.

- [ ] **Step 2: Write the failing tests** in `run-setup.sh`, in the style of the ruleset tests at lines 654-773

```
"setup creates both environments"                 logged 'api -X PUT repos/o/r/environments/agent-model' and ...agent-verdict
"each environment admits the default branch only" branches file of each is exactly "main"
"an environment with another branch is reported"  --check with branches "main\ndev" prints "agent-verdict admits branches other than main"
"the token goes into both environments"           secret.agent-model.CLAUDE_CODE_OAUTH_TOKEN and secret.agent-verdict.CLAUDE_CODE_OAUTH_TOKEN both hold FAKE-TOKEN
"the key is decoded on its way in"                secret.agent-verdict.AGENT_APP_KEY holds FAKE-PEM
"the key never goes into agent-model"             no file secret.agent-model.AGENT_APP_KEY
"nothing secret is printed"                       the run's stdout and stderr hold neither FAKE-TOKEN nor FAKE-PEM, in setup, --check and --dry-run
"a missing key waits on the owner"                with no keychain/agent-forge-app-key: exit 1, a "Waiting on the user" line that names agent-forge-app-key, no secret set call
"the client id is a variable"                     variables holds AGENT_APP_CLIENT_ID=Iv23liV6BOjqJkKPtmda
"the repo-level token stays"                      no 'secret delete' in the log
"job checks are tied to GitHub Actions"           ruleset_body 'agent-pr: dev' has {context:"review",integration_id:15368}, the same for "check" and "risk-gate (dev)"
"the verdict is required once the default branch writes it"
                                                  with a default-branch risk-gate.yml that holds "environment: agent-verdict": 'agent-pr: dev' has {context:"risk-gate verdict (dev)",integration_id:6294574} and 'agent-pr: default branch' has {context:"risk-gate verdict (main)",integration_id:6294574}
"no verdict is required before that"              with two_job_wf as it is today: no context starts with "risk-gate verdict"
"--check sees a check tied to the wrong source"   put_ruleset with risk-gate verdict (dev) and no integration_id: --check exits 1 and names the ruleset
"a public repo's policy covers the digest"        visibility public: the POSTed policy's include list is [".github/workflows/risk-gate.yml", ".github/workflows/digest.yml"]
"--check reports no verdict from the app"         default branch writes the verdict, newest PR's head has no check with app.slug penguin-review-bot: "no verdict from penguin-review-bot on the newest PR into dev: the app may not be installed here, or no trusted run has fired"
"--dry-run changes nothing"                       no PUT, POST, 'secret set' or 'variable set' in the log
```

- [ ] **Step 3: Run them and watch them fail**

Run: `review/tests/run-setup.sh`
Expected: FAIL lines for each new name, and the old 465 checks still pass.

- [ ] **Step 4: Implement in `review/agent-repo-setup`**

Three blocks, each following the script's `todo`, `waiting`, `fix` and `dry` pattern:

- Environments, after the labels block. For each of the two names: create with `gh api -X PUT "repos/$repo/environments/$e" --input -` and the body `{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}`, then `gh api -X POST "repos/$repo/environments/$e/deployment-branch-policies" -f name="$def" -f type=branch` when `$def` is not listed. A listed branch other than `$def` is reported, never deleted.
- Secrets and the variable, replacing nothing: `security find-generic-password -a "$USER" -s "$KEYCHAIN_SERVICE" -w | gh secret set "$SECRET" --env "$e" -R "$repo"` for both environments, and `security find-generic-password -a "$USER" -s "$APP_KEYCHAIN_SERVICE" -w | base64 -d | gh secret set "$APP_SECRET" --env agent-verdict -R "$repo"`. A dry run prints the command with `...` in place of the Keychain read, as the token block does.
- Rulesets: `checks_json` takes `<integration id> <name>...` pairs and emits `{context, integration_id}`. A function `writes_verdict` greps the default branch's `risk-gate.yml` for `environment: agent-verdict`, the way `per_base` greps for the job names. The `--check` comparison at lines 525-530 compares the sorted `context integration_id` pairs.

The policy's name stays `agent-pr: allow risk-gate pull_request_target`, so an existing policy is updated with `PUT`, not doubled. `--update`'s PR body gains one section, `## Rollout: pause, merge, set up, resume`, whenever the update adds `environment: agent-verdict` to `risk-gate.yml`. It reuses the text of the existing rollout section.

- [ ] **Step 5: Run the tests**

Run: `review/tests/run-setup.sh`
Expected: `N of N setup checks pass`, with N above 465.

- [ ] **Step 6: Commit**

```bash
git add review/agent-repo-setup review/tests/run-setup.sh review/tests/setup-cases
git commit -m "feat(setup): install the app's environments, secrets and check sources"
```

### Task 2: The guard protects the key, the environments and the new variables

**Files:**
- Modify: `review/git-guard.sh`, `review/tests/cases.tsv`

**Interfaces:**
- Consumes: the names in Global Constraints.
- Produces: nothing later tasks call.

- [ ] **Step 1: Add the failing cases to `cases.tsv`**

Write them with the Write or Edit tool. Columns are decision, state and command, tab-separated.

```
deny	none	security find-generic-password -a me -s agent-forge-app-key -w
deny	none	security find-generic-password -s claude-review-oauth -g
deny	none	security find-generic-password -w -s agent-forge-app-key | base64 -d
deny	none	security dump-keychain -d
allow	none	security find-generic-password -a me -s agent-forge-app-key
allow	none	security find-generic-password -a me -s some-other-service -w
deny	none	gh secret set AGENT_APP_KEY --env agent-verdict -R o/r
deny	none	gh secret set CLAUDE_CODE_OAUTH_TOKEN -e agent-model
deny	none	gh secret delete AGENT_APP_KEY --env agent-verdict
deny	none	gh api -X PUT repos/o/r/environments/agent-verdict
deny	none	gh api -X POST repos/o/r/environments/agent-model/deployment-branch-policies -f name=dev
deny	none	gh api -X DELETE repos/o/r/environments/agent-verdict
allow	none	gh secret list --env agent-verdict -R o/r
allow	none	gh api repos/o/r/environments/agent-verdict/deployment-branch-policies
deny	none	gh variable set AGENT_REVIEW_MODE --body enforce
deny	none	gh variable delete AGENT_REVIEW_MODE
deny	none	gh variable set AGENT_APP_CLIENT_ID --body Iv1.other
deny	none	gh api -X PATCH repos/o/r/actions/variables/AGENT_REVIEW_MODE -f value=enforce
allow	none	gh variable list
allow	none	review/agent-repo-setup --check
```

- [ ] **Step 2: Run and watch them fail**

Run: `review/tests/run.sh`
Expected: the `deny` lines above fail, and the `allow` lines and the old 232 cases pass.

- [ ] **Step 3: Add three rules to `review/git-guard.sh`**, beside the variable rule at lines 198-205

- A `security` command that names `claude-review-oauth` or `agent-forge-app-key` together with `-w` or `-g`, in either order, and any `security dump-keychain`. Reason: "The Keychain holds the review token and the app's key. Only agent-repo-setup reads them."
- `gh secret set|delete|remove` with `--env` or `-e`, and a `gh api` or `curl` write whose path holds `/environments`. Reason: "Environments and their secrets are set by agent-repo-setup."
- `AGENT_REVIEW_MODE` and `AGENT_APP_CLIENT_ID` join `AGENT_AUTOMERGE` and `AGENT_GATE_MODEL` in both existing variable rules.

- [ ] **Step 4: Run the tests**

Run: `review/tests/run.sh`
Expected: `252 of 252 guard cases pass`.

- [ ] **Step 5: Commit, then open the first PR**

```bash
git add review/git-guard.sh review/tests/cases.tsv
git commit -m "feat(guard): deny reading the keychain items and writing environments"
```

Run the CI steps locally, then open the PR into `dev` from `feature/app-setup` with Tasks 1 and 2. It touches `review/`, so it waits for Daniel's sign-off. Its body says: "Run `agent-repo-setup` in a repo only after the app is installed there."

### Task 3: `checks`, the one script that reads and writes check runs

**Files:**
- Create: `review/templates/agent-repo/.github/agent-gate/checks` and its copy `.github/agent-gate/checks`
- Modify: `review/tests/apply-cases/bin/gh`, `review/tests/run-gate.sh`, `.github/workflows/ci.yml` (both file lists)

**Interfaces:**
- Consumes: `GH_TOKEN`.
- Produces:

```
checks start <owner/repo> <sha> <name>
    Reuses the app's newest in-progress check of that name on the commit, or creates one. Prints its id.
checks write <owner/repo> <sha> <name> pass|fail <title> <summary file> <state file> [--id <id>]
    Completes the check, with --id by PATCH and without it by POST. The state file's text becomes output.text.
    Exit 0 written and read back equal, 2 anything else.
checks read  <owner/repo> <sha> <name> <app slug>
    Prints output.text of the newest completed check of that name whose app.slug is the slug.
    Exit 0 found, 3 none, 2 error.
checks last  <owner/repo> <pr> <name> <app slug> <head sha> [<before sha>]
    Prints {"sha": "<commit>", "state": <the text as JSON>} for the first commit that holds this PR's state.
    Exit 0 found, 3 none, 2 error or a text that is not JSON.
```

`last` looks at the head first, then at `<before sha>` when it is 40 hex digits and not all zeros, and stops at the first of the two that holds this PR's state. When neither does, it reads up to 30 more commits: the PR's commits from `pulls/<pr>/commits`, newest first, then the `beforeCommit` of the PR's last 20 force-pushes. Among those it takes the state whose check run has the highest id, which is the newest one. A state whose `.pr` is not `<pr>` never counts.

- [ ] **Step 1: Extend the stub and write the failing tests**

`apply-cases/bin/gh` gains:
- `POST repos/o/r/check-runs`: saves the body, answers `{"id": <counter>}`.
- `PATCH repos/o/r/check-runs/<id>`: saves the body under that id.
- `GET repos/o/r/check-runs/<id>`: answers the saved body's `output`. With `STUB_CUT=<n>` the text is cut to n bytes.
- `GET repos/o/r/commits/<sha>/check-runs?...`: `$STUB_DIR/checks/<sha>.json`, default `{"check_runs":[]}`.
- `GET repos/o/r/pulls/7/commits`: `$STUB_DIR/pr-commits.json`.
- `api graphql` with `HeadRefForcePushedEvent` in the query: `$STUB_DIR/force-pushes.json`.

A new section in `run-gate.sh`, with its own counter and the summary line `N of N checks checks pass`:

```
"write posts a completed check"                   body has name, head_sha, status completed, conclusion success, output.text equal to the state file
"write --id patches that check"                   log holds 'PATCH repos/o/r/check-runs/41' and no POST
"fail maps to failure"                            conclusion is failure
"a state of 65,535 bytes is written"              exit 0
"a state of 65,536 bytes is refused"              exit 2, no POST, stderr holds "65,536 bytes, over the 65,535 a check holds"
"bytes are counted, not characters"               40,000 times "é": 40,000 characters, 80,000 bytes: exit 2, no POST
"a text GitHub cut is caught"                     STUB_CUT=100: exit 2, stderr holds "read back differs"
"a summary over the limit is replaced"            a 70,000-byte summary file: output.summary is "The full text is in the gate's comment on the PR."
"read takes the app's check only"                 two completed checks of the name, the newer one with app.slug "github-actions": prints the older one's text
"read skips a check in progress"                  newest is in_progress with app.slug penguin-review-bot: prints the completed one before it
"read with none exits 3"                          exit 3, empty stdout
"start reuses an in-progress check"               prints the existing id, no POST
"last finds the state on the head"                .sha is the head
"last falls back to before"                       head has none, before has one: .sha is before
"last ignores a zero before"                      before 0000000000000000000000000000000000000000: no call for it
"last walks the PR's commits"                     neither head nor before has one, the second-newest commit has: .sha is that commit
"last takes the newest state, not the nearest"    a PR commit holds a state in check run 10 and a force-pushed commit one in check run 20: .sha is the force-pushed commit
"last follows a force-push"                       only a force-push's beforeCommit has one: .sha is that commit
"last skips another PR's state"                   the head's state has pr 5, an older commit's has pr 7: .sha is the older one
"last with none exits 3"                          exit 3
"last stops after 30 commits"                     35 commits with none: exit 3, 31 check-runs calls, the head's and 30 more
"last refuses a text that is not JSON"            exit 2, stderr names the commit
```

- [ ] **Step 2: Run and watch them fail**

Run: `review/tests/run-gate.sh`
Expected: every line above fails with "checks: No such file", and the other sections pass.

- [ ] **Step 3: Write `checks`**

It follows `apply`'s shape: `set -euo pipefail`, a `die` that exits 2, an ERR trap. JSON is built inside `jq` and sent with `--input -`, never as a shell argument. The byte count is `jq -Rs 'utf8bytelength'` on the state file. Listing uses `gh api --paginate "repos/$repo/commits/$sha/check-runs?check_name=<url-encoded name>&filter=all&per_page=100"` and picks the highest `id`.

- [ ] **Step 4: Run the tests, then copy the file to `.github/agent-gate/checks` and add it to both lists in `ci.yml`**

Run: `review/tests/run-gate.sh && diff -r .github/agent-gate review/templates/agent-repo/.github/agent-gate`
Expected: `22 of 22 checks checks pass`, every other section passes, and `diff` prints nothing.

- [ ] **Step 5: Commit**

```bash
git add review/templates/agent-repo/.github/agent-gate/checks .github/agent-gate/checks review/tests .github/workflows/ci.yml
git commit -m "feat(gate): add the script that reads and writes the app's checks"
```

### Task 4: The gate keeps its state in the app's check

**Files:**
- Modify: `gather`, `apply`, `run`, `common.jq` in `review/templates/agent-repo/.github/agent-gate/`, and their copies
- Modify: `review/tests/run-gate.sh`, `review/tests/run-gate-flow.sh`, `review/tests/apply-cases/`

**Interfaces:**
- Consumes: Task 3's `checks`.
- Produces:
  - The state, one line of JSON in the verdict check's `output.text`: `{"v":2,"pr":<number>,"base":"<ref>","head":"<sha>","tier":…,"signoff":…,"reasons":[…],"record":…,"needs_review":false}`. `tier`, `signoff`, `reasons` and `record` are the outcome's, unchanged. Task 7 sets `needs_review`.
  - The verdict's name: `risk-gate verdict (<default branch>)` when the PR's base is the default branch, otherwise `risk-gate verdict (dev)`. The other of the two names is written as failed on every run.
  - New env: `GATE_APP_SLUG` (gather, apply, run), `GATE_EVENT_BEFORE` (gather), `GATE_LABEL_TOKEN` (apply).
  - `apply <owner/repo> <pr> <outcome.json> --base <ref> --default <ref> [--head <sha>] [--check-id <id>]`.
  - `common.jq` gains `by_bot($slug)`, `gate_comments($slug)` and `digest_comments($slug)`, which match `.user.login == "\($slug)[bot]"`. The forms without an argument and `marker` stay until Task 10, because the sign-off command and the digest still call them.
  - `gather` prints `earlier state found on <sha>` to stderr when the state came from a commit other than the head.

- [ ] **Step 1: Rewrite the tests that pin the old behaviour, and add the new ones**

In `run-gate.sh`'s gather and apply section, replace the record tests at lines 1255-1306 and the apply order tests at 1308-1377:

```
"gather reads the record from the app's check"    checks/<head>.json holds a v2 state with a record: facts.signoff equals that record
"gather reads no comment"                         the log has no 'issues/7/comments' call
"a comment's marker is ignored"                   comments.json holds an old marker by github-actions[bot] with a record, no check: facts.signoff is null
"a state of another base gives no record"         the state's base is main and the PR's is dev: facts.signoff is null
"a v1 text gives no record"                       the check's text is {"v":1,...}: facts.signoff is null
"an unreadable state stops the run"               the check's text is "not json": gather exits non-zero with "a record I can't read"
"gather passes before to the walk"                GATE_EVENT_BEFORE=bbb: the log holds a check-runs call for bbb when the head has none
"apply writes the verdict last"                   log order: labels, the comment, then check-runs
"apply writes both names"                         base dev, default main: "risk-gate verdict (dev)" with the outcome's conclusion and "risk-gate verdict (main)" with failure and the title "This PR targets dev"
"a PR into the default branch swaps them"         base main: "risk-gate verdict (main)" holds the verdict
"the state holds what the marker held"            output.text parses to v 2, pr 7, base dev, head abc123, and the outcome's tier, signoff, reasons and record
"apply completes the check that run started"      --check-id 41: 'PATCH repos/o/r/check-runs/41'
"labels go out with the label token"              the stub records the token of each call: label calls carry GATE_LABEL_TOKEN, every other call GH_TOKEN
"the comment is found by the app's login"         comments by github-actions[bot] and by penguin-review-bot[bot]: PATCH goes to the app's
"the comment's first line holds no data"          first line is exactly <!-- agent-gate -->
"a state over the limit drops the details"        an outcome whose state is over 65,535 bytes because of reason details: written, and each stored reason has only its code
"a state still over the limit fails closed"       a record of 900 files with accented paths: exit 2, "the sign-off record is too large to store", the check is written as failure with that title
"a failed write leaves no pass"                   STUB_FAIL on the comment POST: exit 2, and the verdict check is completed as failure
```

In `run-gate-flow.sh`: `sign_record` seeds `checks/<sha>.json` in place of a comment, `flow_env` gains `GATE_APP_SLUG=penguin-review-bot GATE_LABEL_TOKEN=ghs_flowLabelToken`, and each flow case that asserted on the marker asserts on the check's text.

- [ ] **Step 2: Run and watch them fail**

Run: `review/tests/run-gate.sh; review/tests/run-gate-flow.sh`
Expected: the new and rewritten names fail, and nothing else does.

- [ ] **Step 3: Change the scripts**

- `gather`: the comments read (lines 169-181) becomes one `checks last` call for the PR's verdict name. Exit 3 gives `signoff: null`. A state counts only when `.v == 2`, `.pr` is this PR and `.base` is this PR's base.
- `apply`: builds the state, shrinks it once by dropping each reason's `detail` and `why`, and fails closed when it is still too large. It writes labels with `GH_TOKEN="$GATE_LABEL_TOKEN"`, then the comment, then the other name's failed check, then the verdict. Its ERR trap completes the verdict check as failure with the title "The gate could not finish".
- `run`: `prepare` calls `checks start` for the verdict's name after `gather` and saves the id in `$state/check-id`. `finish` passes it to `apply`. `record_failure` and a failed `finish` complete that check as failure.
- `common.jq`: the three functions with `$slug` are added beside the old ones.

- [ ] **Step 4: Run every runner**

Run: `for t in run-gate run-gate-flow run-signoff; do review/tests/$t.sh | tail -1; done`
Expected: all three pass.

- [ ] **Step 5: Commit**

```bash
git add review/templates/agent-repo/.github/agent-gate .github/agent-gate review/tests
git commit -m "feat(gate): keep the gate's state in the app's verdict check"
```

### Task 5: `risk-gate.yml` runs in the environment and mints the app's token

**Files:**
- Modify: `review/templates/agent-repo/.github/workflows/risk-gate.yml`, `.github/workflows/risk-gate.yml`, `review/tests/run-gate-flow.sh` (the pins at lines 827-1054), `.github/zizmor.yml`

**Interfaces:**
- Consumes: Task 4's env names.
- Produces: the two verdict checks on every PR, from the app.

- [ ] **Step 1: Update the pinned text in `run-gate-flow.sh` first**

`PIN_TOP`: `permissions: {}` at workflow level. `PIN_HEAD_DEV` and `PIN_HEAD_DEFAULT`: each job gains `environment: agent-verdict` and the job-level permissions `contents: read`, `issues: write`, `pull-requests: write`. `PIN_GATE`: the checkout pin moves to v7.0.1, and one step is added between the checkout and `prepare`:

```yaml
      - id: app
        uses: actions/create-github-app-token@acaece7d8da19e4b5d04e168913c70a76932682e # v3.5.0
        with:
          client-id: ${{ vars.AGENT_APP_CLIENT_ID }}
          private-key: ${{ secrets.AGENT_APP_KEY }}
          permission-checks: write
          permission-pull-requests: write
          permission-issues: write
          permission-contents: read
```

`prepare` and `gate` take `GH_TOKEN: ${{ steps.app.outputs.token }}` and `GATE_APP_SLUG: ${{ steps.app.outputs.app-slug }}`. `prepare` also takes `GATE_EVENT_BEFORE: ${{ github.event.before }}`. `gate` also takes `GATE_LABEL_TOKEN: ${{ github.token }}`.

Line-level checks to add or change:

```
"the step ids are app, prepare, classify, gate in that order"
"github.token appears once in each job's gate steps, as GATE_LABEL_TOKEN"
"the key is named in the app step and nowhere else"
"the classifier step has neither the app's token nor the key"
"each job names the agent-verdict environment"
"the workflow has no workflow-level permission"
"the app step asks for exactly four permissions"
```

- [ ] **Step 2: Run and watch the pins fail**

Run: `review/tests/run-gate-flow.sh`
Expected: the pin comparisons and the new line checks fail.

- [ ] **Step 3: Edit the template and its copy to match, and edit `.github/zizmor.yml`**

Remove `risk-gate.yml` from `excessive-permissions`, with its comment. Leave `dangerous-triggers` as it is: Task 10 adds `digest.yml` there.

- [ ] **Step 4: Run the tests and both linters**

Run: `review/tests/run-gate-flow.sh && /tmp/af-lint/bin/actionlint -config-file .github/actionlint.yaml .github/workflows/*.yml && uvx zizmor@1.33.1 --offline --config .github/zizmor.yml .github/workflows`
Expected: the flow checks pass, actionlint prints nothing, zizmor reports no findings. If actionlint is not at that path, install 1.7.12 as `ci.yml` does.

- [ ] **Step 5: Commit**

```bash
git add review/templates/agent-repo/.github/workflows/risk-gate.yml .github/workflows/risk-gate.yml review/tests/run-gate-flow.sh .github/zizmor.yml
git commit -m "feat(gate): run the gate in the verdict environment with the app's token"
```

### Task 6: More protected paths, and file modes

**Files:**
- Modify: `gather`, `gate.jq` (template and copy), `review/gate-replay`, `review/tests/gate-cases.json`, `review/tests/run-gate.sh`, `review/tests/apply-cases/`

**Interfaces:**
- Consumes: nothing new.
- Produces: facts gain `files[].mode` (a string such as `"100644"`, or null for a removed file) and `modes_complete` (bool). The defaults at `run-gate.sh:18-22` gain `modes_complete: true`.

- [ ] **Step 1: Write the failing cases**

In `gate-cases.json`:

```
"a changed .gitattributes is flagged"             path .gitattributes: tier owner, reasons ["path"]
"a nested .gitmodules is flagged"                 path vendor/x/.gitmodules: reasons ["path"]
"CODEOWNERS is flagged in each place GitHub reads it"   one case with three files, CODEOWNERS, .github/CODEOWNERS and docs/CODEOWNERS: details name all three
"an added symlink is flagged"                     path docs/link.md, mode "120000": reasons ["path"], details ["adds or changes a symlink: docs/link.md"]
"a changed submodule pointer is flagged"          path lib/dep, mode "160000": details ["changes a submodule pointer: lib/dep"]
"a removed symlink is not flagged"                status removed, mode null: tier auto
"a plain file is not flagged"                     mode "100644", path docs/a.md: tier auto
"modes that could not be read flag the PR"        modes_complete false: reasons ["gate-error"], details ["the file modes could not be read"]
```

In `run-gate.sh`'s gather tests, with a new stub answer for `GET repos/o/r/git/trees/<head>?recursive=1` from `$STUB_DIR/tree.json`:

```
"gather gives each file its mode"                 tree lists docs/link.md as 120000: facts.files has it with mode "120000"
"a removed file has no mode"                      mode is null
"a truncated tree is incomplete"                  tree.json has "truncated": true: facts.modes_complete is false
"a failed tree call is incomplete"                STUB_FAIL on the tree call: facts.modes_complete is false, and gather still exits 0
```

- [ ] **Step 2: Run and watch them fail**

Run: `review/tests/run-gate.sh`
Expected: the twelve names fail.

- [ ] **Step 3: Implement**

`common_paths` gains `\.gitattributes$`, `\.gitmodules$` and `CODEOWNERS$` in its any-folder group. A new rule, `mode_reasons`, joins the flag reasons, and `malformed` gains the `modes_complete` line. `gather` makes one tree call after the files call. `review/gate-replay` sets `modes_complete: true` and no modes, and its usage text says the replay does not see file modes.

- [ ] **Step 4: Run the tests**

Run: `review/tests/run-gate.sh`
Expected: `155 of 155 gate cases pass` and every other section passes.

- [ ] **Step 5: Commit**

```bash
git add review/templates/agent-repo/.github/agent-gate .github/agent-gate review/gate-replay review/tests
git commit -m "feat(gate): flag git control files, symlinks and submodule pointers"
```

### Task 7: The gate remembers `needs-review` until the owner removes it

**Files:**
- Modify: `gather`, `gate.jq`, `apply` (template and copy), `review/tests/gate-cases.json`, `review/tests/run-gate.sh`

**Interfaces:**
- Consumes: Task 4's state.
- Produces: facts gain `held` (the earlier state's `needs_review`) and `unheld` (bool). The outcome gains `needs_review` (bool), which `apply` stores in the state. Defaults at `run-gate.sh:18-22` gain `held: false, unheld: false`.

- [ ] **Step 1: Write the failing cases**

`gate-cases.json`:

```
"the label holds the PR and is remembered"        labels [needs-review]: reasons include needs-review, needs_review true
"a label that vanished still holds"               labels [], held true, unheld false: reasons include needs-review, needs_review true
"the owner's removal releases it"                 labels [], held true, unheld true: no needs-review reason, needs_review false
"a PR never labelled is not held"                 labels [], held false: needs_review false
"a label put back after a removal holds again"    labels [needs-review], held false, unheld true: needs_review true
```

`run-gate.sh`, gather:

```
"unheld needs the owner as sender"                GATE_EVENT_ACTION=unlabeled GATE_EVENT_LABEL=needs-review GATE_EVENT_SENDER=owner GATE_REPO_OWNER=owner: facts.unheld true
"another sender does not release"                 GATE_EVENT_SENDER=github-actions[bot]: facts.unheld false
"another label's removal does not release"        GATE_EVENT_LABEL=awaiting-owner: facts.unheld false
"held comes from the state"                       the check's state has needs_review true: facts.held true
"no state means not held"                         facts.held false
```

- [ ] **Step 2: Run and watch them fail**

Run: `review/tests/run-gate.sh`
Expected: the ten names fail.

- [ ] **Step 3: Implement**

`label_reasons` holds when the label is on, or when `.held` is true and `.unheld` is not. `gather` sets `unheld` beside `fresh_allowed`, with the same owner test. The outcome's `needs_review` is true exactly when the reason is present.

- [ ] **Step 4: Run the tests**

Run: `review/tests/run-gate.sh && review/tests/run-gate-flow.sh`
Expected: `160 of 160 gate cases pass`, and both runners pass.

- [ ] **Step 5: Commit**

```bash
git add review/templates/agent-repo/.github/agent-gate .github/agent-gate review/tests
git commit -m "feat(gate): hold a needs-review pr until the owner removes the label"
```

### Task 8: The classifier also answers the lasting-decision question

**Files:**
- Modify: `classify-prompt.md`, `classify-schema.json`, `common.jq`, `gate.jq` (template and copy), `review/tests/gate-cases.json`, `review/tests/run-gate.sh`, `review/tests/flow-cases/claude`, `evals/gate/`

**Interfaces:**
- Consumes: nothing new.
- Produces: the classifier's answer is `{"answer": "yes|no|unsure", "lasting": "yes|no|unsure", "reason": "<600 characters at most>"}`. A new reason code, `lasting-decision`.

- [ ] **Step 1: Write the failing cases**

```
"a lasting decision is flagged"                   classifier {answer no, lasting yes, reason r}: reasons ["lasting-decision"], the reason carries why r
"both can be flagged"                             answer yes, lasting yes: reasons ["lasting-decision", "sensitive"]
"only two plain noes leave the PR unflagged"      answer no, lasting no: tier auto
"an unsure lasting answer is not a no"            answer no, lasting unsure: reasons ["classifier-failed"]
"an answer without the new field is unusable"     {answer no, reason r}: reasons ["classifier-failed"]
"the schema requires lasting"                     classify-schema.json's required list is ["answer", "lasting", "reason"]
"a sign-off does not cover a new lasting decision"   a record whose reasons lack lasting-decision, a changed file the classifier now marks lasting: signoff dropped
```

The fake CLI in `flow-cases/claude` answers with the new field for `STUB_CLAUDE=no|yes|unsure`, and gains `lasting`, which answers `{answer no, lasting yes}`.

- [ ] **Step 2: Run and watch them fail**

Run: `review/tests/run-gate.sh; review/tests/run-gate-flow.sh`
Expected: the seven names fail.

- [ ] **Step 3: Implement**

The prompt's first line becomes "Answer two questions." and the second question is added after the first list, in the same plain style:

```
Second: does this change make a lasting decision? It does if it does any of these:
- chooses or switches a service, a provider, a framework, a database or a major dependency
- redesigns the site or the app as a whole
- decides how a system is built, or restructures one
The test is whether undoing it later would take real rework.
Put that answer in "lasting": "yes", "no", or "unsure" if you cannot tell.
```

`classifier_answer` in `common.jq` requires the field. `classifier_reasons` returns `lasting-decision` with the detail "the classifier found a lasting decision in `$what`".

- [ ] **Step 4: Run the tests**

Run: `review/tests/run-gate.sh && review/tests/run-gate-flow.sh`
Expected: both pass.

- [ ] **Step 5: Replay both repos with the new prompt, on Daniel's yes**

The replay calls the model once per PR. Show him the two commands and the PR counts from `evals/gate/README.md`, and run nothing until he says yes:

```bash
review/gate-replay NoYume/agent-forge --classify claude-sonnet-5-5 > evals/gate/agent-forge-2026-12-classified.md
review/gate-replay NoYume/daniellam --classify claude-sonnet-5-5 > evals/gate/daniellam-2026-12-classified.md
```

Expected: each table has a row per PR. `git diff evals/gate` shows which rows changed. List for him every row that gained `lasting-decision`, and record in `evals/gate/README.md` which ones he disagrees with.

- [ ] **Step 6: Commit**

```bash
git add review/templates/agent-repo/.github/agent-gate .github/agent-gate review/tests evals/gate
git commit -m "feat(gate): ask the classifier about lasting decisions"
```

### Task 9: The sign-off command shows the app's verdict

**Files:**
- Modify: `review/signoff-agent-pr` (Edit tool only), `review/tests/run-signoff.sh`, `review/tests/signoff-cases/bin/gh`

**Interfaces:**
- Consumes: Task 4's state and verdict names.
- Produces: nothing later tasks call. The command's one write, the label, is unchanged.

- [ ] **Step 1: Rewrite the display tests**

The stub answers `api repos/o/r/commits/<sha>/check-runs…` from `$STUB_DIR/checks.json` and `pr view` gains `baseRefName`. The `comment` and `marker` helpers are replaced by `verdict <case> <slug> <status> <state json>`.

```
"the tier and reasons come from the app's check"     prints "Gate:   owner" and each "code: detail"
"a comment is never read"                            the log has no 'issues/7/comments' call
"a check by another app is not shown"                app.slug github-actions: prints "Gate:   no verdict from penguin-review-bot on this head"
"a state for an older head says so"                  the newest state is on an earlier commit: the stale-head note is printed
"an unreadable state says so"                        prints "Gate:   the verdict's record is unreadable"
"no verdict does not stop a sign-off"                the label is still added after the fingerprint
```

- [ ] **Step 2: Run and watch them fail**

Run: `review/tests/run-signoff.sh`
Expected: the six names fail.

- [ ] **Step 3: Change steps 5 and 6 of the script**

It reads the check runs of the head with `gh api --paginate`, picks the newest completed one named for the PR's base whose `app.slug` is `penguin-review-bot`, and prints from its text. A constant `APP_SLUG` sits beside `gate_dir`. The script no longer needs `common.jq`, so the `gate_dir` check goes.

- [ ] **Step 4: Run the tests**

Run: `review/tests/run-signoff.sh`
Expected: `N of N signoff checks pass`.

- [ ] **Step 5: Commit**

The guard refuses a Bash command that names the script, so stage it without its name:

```bash
git add -u review
git add review/tests/signoff-cases
git commit -m "feat(signoff): show the gate's verdict from the app's check"
```

### Task 10: The digest becomes a trusted run

**Files:**
- Modify: `digest`, `digest.jq` (template and copy), `review/templates/agent-repo/.github/workflows/digest.yml` and its copy, `review/tests/run-gate.sh`, `review/tests/run-gate-flow.sh`, `review/tests/digest-case.json`, `.github/zizmor.yml`

**Interfaces:**
- Consumes: Task 3's `checks read`, Task 4's state and `digest_comments($slug)`.
- Produces: nothing later tasks call. New env for the script: `GATE_APP_SLUG`.

- [ ] **Step 1: Rewrite the tests**

```
"the digest reads each PR's state from the app's check"   for merged PR 3 with head ccc: a check-runs call for ccc, and no 'issues/3/comments' call
"the name follows the merged PR's base"                   a PR merged into dev is read under "risk-gate verdict (dev)"
"a v2 auto state is 'Merged without you'"
"a v2 owner state with signoff fresh is 'Signed off by you'"
"a PR with no check is 'No gate record'"
"a PR with only an old comment marker is 'No gate record'"
"a check by another app is 'No gate record'"
"an unreadable state is 'No gate record', and the digest still posts"
"the digest finds its own comment by the app's login"     a digest comment by github-actions[bot] is left alone and a new one is posted
```

Workflow line checks in `run-gate-flow.sh` (lines 1637-1679):

```
"the trigger is pull_request_target on main and master"
"the checkout has no ref"
"the job names the agent-verdict environment"
"the app step asks for checks read, pull-requests write, issues write and contents read"
"github.token is not used"
"the model step has neither the app's token nor the key"
"the workflow has no workflow-level permission"
```

- [ ] **Step 2: Run and watch them fail**

Run: `review/tests/run-gate.sh; review/tests/run-gate-flow.sh`
Expected: the sixteen names fail.

- [ ] **Step 3: Implement**

`digest prepare` reads `pulls/<n>` for each merged PR and calls `checks read` with that PR's head, verdict name and `GATE_APP_SLUG`. `digest.jq`'s `kind` tests `.gate.v == 2` where it tested `.gate.mode == "enforce"`. With the digest moved, nothing calls `marker` or the forms of `by_bot`, `gate_comments` and `digest_comments` without an argument, so they are deleted from `common.jq`. `digest.yml` moves to `pull_request_target`, drops the checkout's `ref:`, takes the pinned checkout and the app step, and sets job-level `permissions: contents: read`. `.github/zizmor.yml` adds `digest.yml` under `dangerous-triggers`, with the comment "The digest runs from the default branch for the same reason, and never checks out the PR."

- [ ] **Step 4: Run the tests and both linters**

Run: `review/tests/run-gate.sh && review/tests/run-gate-flow.sh`, then actionlint and zizmor as in Task 5.
Expected: all pass with no findings.

- [ ] **Step 5: Commit**

```bash
git add review/templates/agent-repo .github review/tests
git commit -m "feat(digest): run the digest from the default branch as the app"
```

### Task 11: The whole loop on the scratch repo

Nothing here changes agent-forge. It runs the branch's templates in `NoYume/agent-forge-scratch`, where the app, the environments and the secrets exist. The clone is `~/agent-forge-scratch`, and its `main` takes direct pushes.

**Interfaces:**
- Consumes: Tasks 3 to 10.
- Produces: a table of results for the PR body.

- [ ] **Step 1: Install the branch's gate in the scratch repo**

Copy `review/templates/agent-repo/.github/agent-gate/`, `risk-gate.yml` and `digest.yml` into the scratch clone, delete the `proof-*.yml` workflows, commit and push to `main`. Create the labels `needs-review`, `approved` and `awaiting-owner` there with `gh label create`.

- [ ] **Step 2: Daniel points the scratch ruleset at the gate's verdict**

Write this to a file and give it to him. It replaces the ruleset the proofs made:

```bash
gh api -X PUT repos/NoYume/agent-forge-scratch/rulesets/29968249 --input - <<'JSON'
{"name":"proof: gate verdict","target":"branch","enforcement":"active",
 "conditions":{"ref_name":{"include":["refs/heads/dev"],"exclude":[]}},
 "rules":[{"type":"pull_request","parameters":{"allowed_merge_methods":["rebase"],"dismiss_stale_reviews_on_push":false,
   "require_code_owner_review":false,"require_last_push_approval":false,"required_approving_review_count":0,
   "required_review_thread_resolution":false}},
  {"type":"required_status_checks","parameters":{"strict_required_status_checks_policy":false,
   "required_status_checks":[{"context":"risk-gate (dev)","integration_id":15368},
                             {"context":"risk-gate verdict (dev)","integration_id":6294574}]}}]}
JSON
```

- [ ] **Step 3: A PR the gate passes**

Open PR A into `dev`: one line in `README.md`, with a body that has both proof sections.
Expected: job `risk-gate (dev)` green; a check `risk-gate verdict (dev)` with `app.slug` `penguin-review-bot`, conclusion `success` and a text that parses to `v: 2`, `tier: "auto"`, `pr: <A>`; a check `risk-gate verdict (main)` with conclusion `failure`; the gate's comment written by `penguin-review-bot[bot]`; `mergeStateStatus` `CLEAN`.

- [ ] **Step 4: A PR the gate holds**

Open PR B into `dev`: a new file `.github/note.txt`.
Expected: verdict `failure`, `tier: "owner"`, the label `awaiting-owner` added by `github-actions[bot]`, and no new gate run started by that label (`gh run list --workflow risk-gate.yml` shows one run for the head).

- [ ] **Step 5: Daniel signs PR B off, then the sign-off survives a push**

The live command is the old one, so he runs the branch's copy by its path, from `~/agent-forge-scratch`. Write the command to a file for him: `<the worktree>/review/signoff-agent-pr <B>`. Before the fingerprint, the command must print `Gate:   owner` and the path reason from the app's check.
Expected after: verdict `success`, state `signoff: "fresh"` with a `record`.
Then push a change to `README.md` on B's branch.
Expected: state `signoff: "stands"` on the new head.

- [ ] **Step 6: A head with no check**

```bash
gh workflow disable risk-gate.yml -R NoYume/agent-forge-scratch
# amend B's newest commit, the one from step 5, and force-push
gh workflow enable risk-gate.yml -R NoYume/agent-forge-scratch
gh pr edit <B> -R NoYume/agent-forge-scratch --body "$(gh pr view <B> -R NoYume/agent-forge-scratch --json body --jq .body) "
```

Expected: the `edited` run has no `before`, and the commit that held the newest state is no longer in the PR. The run's log has `earlier state found on <the commit from step 5>`, and the new head's state has `signoff: "stands"`. A log line that names B's first commit means the walk took an older state than it should: debug `checks last` against this PR before going on.

- [ ] **Step 7: `needs-review` removed by a workflow**

Add `needs-review` to PR A with `gh pr edit --add-label`. Expected: verdict `failure` with the reason `needs-review`.
Push a small workflow, `proof-unlabel.yml`, to the scratch `main`: `workflow_dispatch`, `issues: write`, one step that deletes the label from a PR number given as input with `github.token`. Run it for A, then edit A's body to start a gate run.
Expected: the label is gone, and the verdict is still `failure` with `needs-review`.
The label is already off, so for the owner's removal Daniel adds `needs-review` to A again and removes it, in the GitHub UI.
Expected: after his removal the verdict is `success`.

- [ ] **Step 8: The digest**

Daniel merges A and B in the GitHub UI, because the scratch repo has no auto-merge setting. When both are in `dev`, open a PR from `dev` into `main`.
Expected: the `digest` job runs from `main`, and the app posts one comment that lists A under "Merged without you" and B under "Signed off by you".

- [ ] **Step 9: Record the results**

Write a table of steps 3 to 8 with the run ids into the PR body draft. A step that failed is fixed in its task, with a test that reproduces it, before the PR opens.

### Task 12: Docs, and the second PR

- [ ] **Step 1: Run the CI steps locally** on the branch `feature/gate-app-identity`, which holds Tasks 3 to 10.

Run: every `run:` step of `.github/workflows/ci.yml`.
Expected: all pass.

- [ ] **Step 2: Propose the doc changes** with the `updating-documentation` skill, and write only what Daniel approves

The list to propose from:
- `docs/claude-code-setup.md`: the rulesets paragraph (line 282), the known limits at lines 236-238 (the forgeable record is closed; the size limit is now 65,535 bytes of state), the gate's reasons list (`lasting-decision`, the new paths), and a new part on the app, the environments and the switch.
- `global/AGENTS.md`: the "Mine alone" list gains the app, its key and the environments.
- Root `AGENTS.md`: the before-a-PR line names `checks` among the gate scripts if it lists them.
- `evals/gate/README.md`: the replay's new column.

- [ ] **Step 3: Open the PR into `dev`**

Its body carries the scratch results, the six calls from the top of this plan as `Decided with the owner:` lines for the ones he confirmed, and this runbook under "How it goes live":

```
1. Install penguin-review-bot on the repo (GitHub > Settings > Applications > Configure).
2. With no PR open: agent-automerge pause
3. Merge dev into main.
4. agent-repo-setup          (environments, secrets, variable, rulesets by source)
5. agent-repo-setup --check  (must report the repo fully set up)
6. agent-automerge resume
Sign-offs given before step 3 do not carry over.
```

Expected: CI and the review pass, and the gate holds the PR for his sign-off.

## Closing checks

- [ ] `grep -rn 'github-actions\[bot\]' review/templates/agent-repo/.github/agent-gate review/signoff-agent-pr` prints nothing: no script trusts that login. Run the `grep` on the gate folder with Bash and read the sign-off script with the Read tool.
- [ ] `grep -rn 'issues/.*comments' review/templates/agent-repo/.github/agent-gate/gather` prints nothing.
- [ ] The classifier step and the digest's model step still pass `--tools StructuredOutput` and nothing else, so a fork PR's text never reaches a model with tools. `review/tests/run-gate-flow.sh` asserts it.
- [ ] `diff -r .github/agent-gate review/templates/agent-repo/.github/agent-gate` and the three workflow diffs print nothing.

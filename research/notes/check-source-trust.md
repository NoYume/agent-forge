# Trusting the source of a required check

Research agent report, 2026-12-18, saved as returned. It checked six choices of the project 2 design (`docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`) against GitHub's docs and how real merge-policy tools prove a status is genuine.

All quotes are exact, read from raw sources on 2026-12-18, except Mergify and Kodiak (relayed by the fetch tool). GitHub docs are undated; I read them from the `github/docs` main branch.

## 1. The six choices

**1. App as identity: Supported.**
- [P] GitHub docs, troubleshooting required status checks: "We recommend that you don't use the `GITHUB_TOKEN` to create check runs manually with the API", because such a run "can be added to any existing GitHub Actions check suite on the commit". One listed fix: "Create the check run with a GitHub App token instead of the `GITHUB_TOKEN`."
- [P] `actions/create-github-app-token` README: "By default, the token inherits all of the installation's permissions. We recommend to explicitly list the permissions that are required". With no `owner` or `repositories`, "access will be scoped to only the current repository". The token is revoked in the post step.
- [P] `agent-approval-check` README does it differently: `github.token` and a commit status, no app. It concedes "an actor who can push workflow changes to the default branch can spoof any required status check, including this one".

**2. Source-pinned required checks: Supported.**
- [P] Rulesets docs: "Any person or integration with write permissions to a repository can set the state of any status check in the repository... If the status is set by any other person or integration, merging won't be allowed."
- [P] The same page adds a setup requirement: the app "must be installed in the repository with the `statuses:write` permission, must have recently submitted a check run".
- [P] Changelog, 2021-12-01: "If status is then provided by a different app or by a user via a commit status, merging will be prevented."
- [P] policy-bot README: "To prevent forged statuses, GitHub allows setting an expected source... Policy Bot always should be set as the expect source for its checks."
- [P] Claude Approvals setup: "If you allow **any source**, GitHub accepts a check named **Claude Approvals** from elsewhere", fixed with "`integration_id` in a ruleset".

**3. Key in a default-branch-only environment: Supported, with four caveats.**
- [P] Changelog, 2025-11-07: "For `pull_request_target`, environment rules evaluate against the default branch... ensures policy checks occur against a trusted ref."
- [P] Secure-use docs: "Any user with write access to your repository has read access to all secrets configured in your repository."
- Caveat, public repos [P, changelog 2026-12-02]: "GitHub Actions will block `pull_request_target` workflows by default in affected public repositories unless an applicable GitHub Actions event policy explicitly allows them."
- Caveat, other events [P, workload-federation policy docs]: "A branch alone doesn't exclude events such as `pull_request_target`, `issue_comment`, or `workflow_run`." The rule matches `GITHUB_REF`, so any default-branch run naming the environment can read the key.
- Caveat, plan [P]: "If you are using GitHub Free, environment secrets are only available in public repositories."
- Caveat, key strength [P, app best practices]: an environment variable "is not as strong as storing the key in a key vault".

**4. Record in an app-authored comment: Mixed.**
- For: [P] `agent-approval-check` keeps "a sticky PR comment" and reads `/approve <head-sha>` comments.
- Against: [P] GitHub docs: "anyone with write access to a repository can edit comments on discussions, pull requests, and commits."
- [P] policy-bot: "GitHub users with sufficient permissions can edit the comments of other users, possibly changing an unrelated comment into one that enables approval."
- [P] Claude Approvals: "Approvals doesn't count an edited comment as an approval".
- Authorship alone doesn't prove the body is the app's.

**5. Requiring both checks: Mixed.**
- [P] Each check covers a hole in the other: "A job is skipped by a conditional | The job reports "Success"", while an unreported required check blocks with "Waiting for status to be reported."
- Hole: [P] job checks count only for `push`, `pull_request`, `pull_request_review`, `pull_request_target`, `deployment` and `deployment_status`. If the gate re-runs on `issue_comment` and crashes, neither check changes, and an earlier app success on that SHA stands.

**6. Human approval bound to a commit: Supported.**
- [P] Anthropic, 2026-10-15: "An agent's approval never counts as a person's, either. An approval covers one specific commit. If new commits land that the system can't vouch for... the approval has to be given again."
- [P] Rootly, 2026-11-17: "In almost half, the last approval was attached to an earlier commit than the PR's final head."
- [P] Greptile: "When new commits are pushed to an approved PR, Greptile dismisses its earlier approval."
- [P] GitHub docs: "If you are concerned about pull requests being "hijacked"... it is safer to dismiss stale reviews."
- [P] SLSA v1.2 source track: "[Final revision approved] This requirement applies to the final revision submitted."
- [P] Security Lab, 2021-08-03, on label approval: "the attacker may push new changes after the workflow was approved (labeled), but has not started yet."
- Limit: [P] Claude Approvals: "an agent that works under a user account other than `claude` holds the seat as a person does". GitHub can't tell an agent on the owner's token from the owner.

## 2. Practices these sources use that the design lacks

- **Sibling-PR guard.** [P] Anthropic action: "Commit statuses attach to a SHA, not a PR", so it "withholds `success` while another open PR to a protected base shares the same head commit". Claude Approvals does the same ("Withheld").
- **Reject edited comments.** policy-bot's `ignore_edited_comments` and Claude Approvals, both above.
- **Fail closed on incomplete data.** [P] Anthropic action: "PRs with >100 commits are treated as agent-authored because the full commit list can't be verified."
- **Expire results.** [P] Claude Approvals `max_age`: "How long an evaluation's results count."
- **Event policy** allowing `pull_request_target` for the one workflow file, on public repos (changelog above).
- **Lock action dependencies.** [P] Changelog, 2026-10-28: lockfiles run "the exact commits you locked". [P] Scorecard: "pin dependencies by hash", with read-only top-level token permissions.
- **Keyless app auth.** [P] Changelog, 2026-12-18: an OIDC token is exchanged "without the overhead of secret management around GitHub App private keys". The limit for a personal account: "**The app must be owned by an organization**".
- **One app per permission set.** [P] "create separate apps for workflows that need different permissions or repositories."

Also organisation-only, so not available as alternatives: merge queue ([P] "any public repository owned by an organization") and required workflows ([P] "configured at the organization or enterprise level").

## 3. Could not confirm

- Any Security Lab or third-party write-up on forged required checks. I found only vendor docs and policy-bot's README.
- GitHub Actions' app ID (15368) for pinning the job check. [S], community issues only.
- Any documented limit on `integration_id` for personal repos or personal-owned apps. I found none and didn't test.
- How Mergify or Kodiak prove a status is genuine. Their pages (relayed) list permissions only, and bulldozer defers to branch protection.
- Whether admin bypass ("By default, administrators can bypass the protection rules") covers deployment branch rules.
- Any project that keeps approval state in a bot comment as its only record.
- The 2021 changelog entry is at `github.blog/changelog/2021-12-01-ensure-required-status-checks-provided-by-the-intended-app/`.

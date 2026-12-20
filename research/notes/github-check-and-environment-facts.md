# GitHub facts behind trusted checks

Research agent report, 2026-12-18, saved as returned. Before the project 2 design (`docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`) was written, it checked seven GitHub behaviours the design depends on: environments on a Pro plan, which ref an environment rule tests, check sources in rulesets, the `GITHUB_TOKEN` identity, apps on a personal account, `pull_request_target`, and artifacts. "Your assumptions" in the first line are the ones in the question the agent was given.

Two of your assumptions need correcting: a `pull_request_target` run is evaluated as the default branch, not the PR's base branch (item 2), and `pull_request_target` is now blocked by default in public repositories (item 6). Quotes were checked against the page text.

**1. Environments on Pro, private repos**
- **Available:** environments, environment secrets, and deployment branch/tag restrictions.
  - "Organizations with GitHub Team and users with GitHub Pro can configure environments for private repositories." https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments
  - "For users on GitHub Pro or GitHub Team plans, deployment branches and tags are also available for private repositories."
  - "For access to environment secrets in private or internal repositories, you must use GitHub Pro, GitHub Team, or GitHub Enterprise."
- **Not available:** required reviewers, wait timers, custom rules, and the admin-bypass setting.
  - "If you are on a GitHub Free, GitHub Pro, or GitHub Team plan, required reviewers are only available for public repositories." Wait timers have the same sentence.
  - "Custom deployment protection rules are only available for public repositories for users on GitHub Free, GitHub Pro, and GitHub Team plans."
  - "Allowing administrators to bypass protection rules is only available for public repositories…"
- All but the first quote: https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments

**2. Ref tested against the restriction**
- "The deployment branch or tag rule is matched against the `GITHUB_REF` of the workflow run." (same page)
- **(a) `pull_request`:** `refs/pull/N/merge`, so a branch-name pattern doesn't admit it: "Adding another branch rule for `refs/pull/*/merge` would also allow workflows triggered by `pull_request` events to deploy to the environment."
- **(b) `pull_request_target`:** the default branch. "For pull_request_target, environment rules evaluate against the default branch." A PR into `dev` counts as `refs/heads/dev` only if `dev` is the default branch. https://github.blog/changelog/2025-11-07-actions-pull_request_target-and-environment-branch-protections-changes/
- **(c) `push`:** "Updated ref".
- **(d) `workflow_dispatch`:** "Branch or tag that received dispatch". https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows
- **Failure:** "if it does not match the job will fail and the run will stop." Only the 2021 changelog says this. https://github.blog/changelog/2021-02-17-github-actions-limit-which-branches-can-deploy-to-an-environment/
- **Secrets:** "A job that references an environment must follow any protection rules for the environment before running or accessing the environment's secrets." (manage-environments)
- **"Protected branches only" with `refs/pull/N/merge`:** not documented.

**3. Rulesets and check source**
- Yes. `integration_id`: "The optional integration ID that this status check must originate from." https://docs.github.com/en/rest/repos/rules
- "When you add a required status check rule, you can select an app as the expected source of status updates. … If the status is set by any other person or integration, merging won't be allowed."
- The docs don't list the Actions token or personal tokens separately.
- Any source: "Any person or integration with write permissions to a repository can set the state of any status check in the repository", and "If you select "any source," you can still manually verify the author of each status, listed in the merge box." https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets

**4. `GITHUB_TOKEN` identity**
- "When you enable GitHub Actions, GitHub installs a GitHub App on your repository. The `GITHUB_TOKEN` secret is a GitHub App installation access token." https://docs.github.com/en/actions/concepts/security/github_token
- The app's name and ID are not documented.
- Attribution to a different app: not documented.
- "We recommend that you don't use the `GITHUB_TOKEN` to create check runs manually with the API." Such runs can stay "Expected".
- Job checks satisfy requirements only for `push`, `pull_request`, `pull_request_review`, `pull_request_target`, `deployment` and `deployment_status` runs. https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks

**5. Personal-account GitHub App**
- Yes. "You can register a GitHub App under your personal account or under any organization you own." Install choice: "**Only on this account** or **Any account**". https://docs.github.com/en/apps/creating-github-apps/registering-a-github-app/registering-a-github-app
- "The following example workflow uses the `actions/create-github-app-token` action to generate an installation access token."
- Keyless workload federation is ruled out: "The app must be owned by an organization". Use a private key stored as a secret. https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/making-authenticated-api-requests-with-a-github-app-in-a-github-actions-workflow
- Permissions: "Checks" write, "Commit statuses" write, and "Issues" or "Pull requests" write for labels and comments. https://docs.github.com/en/rest/authentication/permissions-required-for-github-apps
- Cost or plan requirement: not documented.

**6. `pull_request_target`**
- Confirmed, effective 12/8/2025: "The workflow file and checkout commit will always be taken from the repository's default branch, regardless of the pull request's base branch." and "GITHUB_REF for pull_request_target will resolve to the default branch, and GITHUB_SHA will point to the latest commit on that branch." (2025 changelog above)
- Default policy: "Starting December 2, 2026, GitHub Actions will block pull_request_target events by default in all public repositories, unless an applicable Actions event policy explicitly allows them." https://github.blog/changelog/2026-11-02-pull_request_target-blocked-by-default-december-2/
- "The default policy does not apply to private or internal repositories". https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target
- Policies exist "at the enterprise, organization, and repository levels"; personal accounts aren't mentioned. https://docs.github.com/en/actions/concepts/about-actions-policies

**7. Artifacts**
- Yes: "Lists artifacts for a workflow run." and "Gets a redirect URL to download an archive for a repository. This URL expires after 1 minute." The artifact's `workflow_run` object carries only `id`, `head_branch` and `head_sha`, plus repository IDs. https://docs.github.com/en/rest/actions/artifacts
- "Get a workflow run" returns `event`, `path` and `head_sha`, all required strings with no descriptions. https://docs.github.com/en/rest/actions/workflow-runs
- Retention: default "90 days"; "For private repositories: you can change this retention period to anywhere between 1 day or 400 days"; public 1–90. No Pro-specific limit is documented. https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository

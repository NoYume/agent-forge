# GitHub facts behind the review workflow

Research agent report, 2026-12-20, saved as returned. It checked the GitHub behaviours plan 3 of the reviewer project (`docs/superpowers/plans/2026-12-20-review-workflow.md`) depends on.

Source tags:

- **[P]** primary text read raw. GitHub docs were read from `github/docs` at commit `92b5c4d` (2026-12-18), REST text from `src/rest/data/fpt-2026-03-10/` in the same commit, changelog pages with `curl`, action files and release notes with `gh api`. Docs pages are undated. Liquid variables are written as they render ("Dependabot", "GitHub Actions").
- **[P-r]** primary page, wording relayed by a fetch tool. None in this note.
- **[S]** second-hand: a community answer, an issue, a search snippet, or another project's workflow file. Where I read the second-hand text raw, the item says so.

Doc URLs are `https://docs.github.com/en/` plus the path given.

## 1. Dependabot and `pull_request_target`

The plan's claim is not what the specific docs say. A `pull_request_target` run on a Dependabot PR into an ordinary branch is outside the documented restriction.

- [P] The restricted events, `code-security/reference/supply-chain-security/dependabot-on-actions`: "For workflows initiated by Dependabot (`github.actor == 'dependabot[bot]'`) using the `pull_request`, `pull_request_review`, `pull_request_review_comment`, `push`, `create`, `deployment`, and `deployment_status` events, these restrictions apply: `GITHUB_TOKEN` has read-only permissions by default. Secrets are populated from Dependabot secrets. GitHub Actions secrets are not available."
- [P] Same page, on `pull_request_target`: "For workflows initiated by Dependabot (`github.actor == 'dependabot[bot]'`) using the `pull_request_target` event, if the base ref of the pull request was created by Dependabot, the `GITHUB_TOKEN` will be read-only and secrets are not available."
- [P] Same page, on reruns: "These restrictions apply even if the workflow is re-run by a different actor."
- [P] Troubleshooting page (`code-security/reference/supply-chain-security/troubleshoot-dependabot/dependabot-on-actions`) lists a shorter set, "`push`, `pull_request`, `pull_request_review`, or `pull_request_review_comment`", and offers this fix: "You can modify your workflows to use a two-step process that includes `pull_request_target` which does not have these limitations."
- [P] Changelog, 2021-02-19: "If your workflow needs to have a write token or access to secrets, you can use the `pull_request_target` event". https://github.blog/changelog/2021-02-19-github-actions-workflows-triggered-by-dependabot-prs-will-run-with-read-only-permissions/
- [P] The docs also carry blanket sentences that read the other way. `code-security/reference/secret-security/secret-types`: "Actions secrets are not available to workflows initiated by Dependabot." `actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets`: "Secrets are not available to workflows triggered by Dependabot events." The secret-types page then repeats the base-ref rule for `pull_request_target` as an "extra restriction". The two sets of pages disagree, and only a test settles it.
- Environment secrets: the docs don't treat them separately. [P] secret-types lists Actions secrets at "Repository level", "Environment level" and "Organization level", and Dependabot secrets at "Repository level" and "Organization level" only. There is no Dependabot secret at environment level.
- Dependabot secrets instead: yes, for the restricted events. [P] "the only secrets available to the workflow are Dependabot secrets. GitHub Actions secrets are **not available**." They use "exactly the same syntax", and the suggested pattern is "store the token ... in an action and in a Dependabot secret with identical names".
- Close and reopen as a human: the docs don't say. The rule is keyed on `github.actor == 'dependabot[bot]'`, and [P] `github.actor` is "The username of the user that triggered the initial workflow run." A `reopened` event from a human starts a new run with that human as actor, so the rule as written no longer matches. That is my reading of two primary texts, not a quoted statement.
- Rerun by a human: privileges stay Dependabot's. [P] "When you manually re-run a Dependabot workflow, it will run with the same privileges as before even if the user who initiated the rerun has different privileges." [S] A 2021 maintainer FAQ said the opposite ("If a human reviews the PR ... they can manually re-run the job", dependabot-core issue 3253, 2021-06-01, read raw). The current docs supersede it.

## 2. Re-running another workflow's run with a workflow token

- [P] `POST /repos/{owner}/{repo}/actions/runs/{run_id}/rerun`, "Re-run a workflow": "Re-runs your workflow run using its `id`." Permission for fine-grained tokens and GitHub App installation tokens: "Actions" repository permissions, write. Works with user-to-server, server-to-server and fine-grained tokens. Only documented response is `201`. One body field, `enable_debug_logging`. `rest/actions/workflow-runs`
- The docs say nothing about a token being limited to its own workflow's runs.
- [P] `GITHUB_TOKEN` "is a GitHub App installation access token", so the documented permission is the one `actions: write` grants.
- Does a rerun started by `GITHUB_TOKEN` start? The docs don't cover it. [P] The rule is about events: "events triggered by the `GITHUB_TOKEN` will not create a new workflow run, with the following exceptions: `workflow_dispatch` and `repository_dispatch` events always create workflow runs" plus approval-held `pull_request` runs. A rerun is a new attempt of an existing run, and no page says which side of that rule it falls on.
- [S] Projects that depend on it. I read each file raw. All set `actions: write` and pass `secrets.GITHUB_TOKEN` or `github.token` to `gh run rerun` for a run of a different workflow:
  - kubernetes-sigs/security-profiles-operator, `workflow_run`: https://github.com/kubernetes-sigs/security-profiles-operator/blob/2538c5759ea7afab5faf3fdc6b1e5024da0e8454/.github/workflows/rerun-infra-failures.yml (2026-12-03)
  - sanity-io/sanity, `workflow_run`: https://github.com/sanity-io/sanity/blob/035f398273358802509016afc9defed5851e8b81/.github/workflows/auto-retry-failed-jobs.yml (2026-08-21)
  - mlflow/mlflow, `workflow_run`: https://github.com/mlflow/mlflow/blob/9cfb869edf0d4b6d064646016d5ad7f800f06353/.github/workflows/rerun.yml (2026-12-13)
  - rancher/dashboard, `workflow_run`: https://github.com/rancher/dashboard/blob/d7ae6d35e59b074be7508681cb7e592dbc1d3e04/.github/workflows/auto-retry.yaml (2026-12-19)
  - ClickHouse/ClickHouse, `schedule`: https://github.com/ClickHouse/ClickHouse/blob/3cad70048f5e6768b38ab53f2d2190345b6a2618/.github/workflows/retry_infra_failures.yml (2026-12-08)
  - None of them reruns a `pull_request_target` run that reads environment secrets. kserve's rerun workflow says it leaves `pull_request_target` runs out.
- [S] Two cautions from those files. security-profiles-operator: "GitHub may not start this workflow for the completion of a rerun which it started itself with the GITHUB_TOKEN." The same file and ClickHouse's: a rerun joins the run's concurrency group again ("The rerun of a pull request run would cancel the run of a newer commit of the pull request, which shares its concurrency group").
- What a rerun reuses:
  - [P] "Re-runs use the privileges of the actor who initially triggered the workflow, not the privileges of the actor who initiated the re-run. The workflow will also use the same `GITHUB_SHA` (commit SHA) and `GITHUB_REF` (git ref) of the original event that triggered the workflow run." `actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs`
  - [P] `github.triggering_actor`: "If the workflow run is a re-run, this value may differ from `github.actor`. Any workflow re-runs will use the privileges of `github.actor`".
  - Event payload: the docs don't say. [S] ClickHouse's file: "a rerun keeps the original head commit, so a run whose commit is no longer the head of the pull request cannot unblock it however it is rerun."
  - Workflow file version: the docs don't say for the top-level file. [P] For called workflows only: "Re-running all jobs in a workflow will use the reusable workflow from the specified reference" and "Re-running failed jobs or a specific job in a workflow will use the reusable workflow from the same commit SHA of the first attempt." [S] Community discussion 27083, answer of 2021-06-15 by a user writing as the Actions team (read raw): "It will use the original workflow file. For re-runs we try to keep the resources used same." https://github.com/orgs/community/discussions/27083
  - For `pull_request_target`, `GITHUB_SHA` is "Last commit on default branch" at the time of the event [P], so a rerun keeps the default-branch commit of the first attempt.
- Environment secrets on a rerun: the docs don't say. [P] The branch rule "is matched against the `GITHUB_REF` of the workflow run" (earlier note), and a rerun keeps `GITHUB_REF`, so nothing documented would withhold them. Task 1, step 5 has to prove it.
- Limits:
  - [P] Age: "up to 30 days after its initial run".
  - [P] Count: "A workflow run can be re-run a maximum of 50 times. This limit includes both full re-runs and re-runs of a subset of jobs." [P] Changelog 2026-04-10: past the limit "you will get a failed check suite with an annotation indicating you have hit the limit." https://github.blog/changelog/2026-04-10-actions-workflows-are-limited-to-50-reruns/
  - [P] "You can't re-run a workflow run, or any of its jobs, while the workflow is disabled."
  - [P] Runs are deleted at the retention period (section 6), after which there is nothing to rerun.

## 3. What a required check shows during a rerun, a cancel and a pending run

- Rerun of a completed run: the docs don't say whether the old `success` is replaced at once. Related primary text:
  - [P] "required status checks only evaluate the latest check suite for each workflow." `pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks`
  - [P] List jobs for a run, `filter`: "`latest` returns jobs from the most recent execution of the workflow run. `all` returns all jobs for a workflow run, including from old executions". Old attempts' jobs are kept.
  - [P] `job.check_run_id` is "The check run ID of the current job." [S] ClickHouse's file: "a rerun stales every other job id of this attempt."
  - No credible second source says what the merge box shows in the seconds after a rerun starts. Task 1, step 4 is the only evidence there will be.
- Several check runs with one name from one app on one commit: the docs don't say which one a ruleset counts. Related primary text:
  - [P] Duplicates are allowed: "In a check suite, GitHub limits the number of check runs with the same name to 1000."
  - [P] List check runs for a ref, `filter`, default `latest`: "Filters check runs by their `completed_at` timestamp. `latest` returns the most recent check runs." An in-progress check has no `completed_at`, so this wording does not tell you whether a new in-progress check outranks an older completed pass.
  - [P] GitHub expects apps to reuse a check: on rerequest "GitHub apps ... should then decide if the check run should be reset or updated and call the update `check_run` endpoint".
  - [P] "If a check and a commit status have the same name, both must pass when that name is required."
- Skipped jobs:
  - [P] "Successful check statuses are `success`, `skipped`, and `neutral`." A `cancelled` conclusion is not in that list.
  - [P] Table "Handling skipped but required checks": "A job is skipped by a conditional | The job reports "Success"". "A job depends on a failed job | The dependent job is skipped and may not block merging | Use `always()` with `needs` for required checks that depend on other jobs."
  - [P] "A job that is skipped will report its status as "Success". It will not prevent a pull request from merging, even if it is a required check." `pull-requests/reference/status-checks`
  - [P] "If a job fails or is skipped, all jobs that need it are skipped unless the jobs use a conditional expression that causes the job to continue."
- `always()` against `!cancelled()`:
  - [P] `always`: "Causes the step to always execute, and returns `true`, even when canceled."
  - [P] Cancellation: "the server re-evaluates `if` conditions for all currently running jobs. If the condition evaluates to `true`, the job will not get canceled. For example, the condition `if: always()` would evaluate to true and the job continues to run." `actions/reference/workflows-and-actions/workflow-cancellation`
  - [P] `cancelled`: "Returns `true` if the workflow was canceled." So `!cancelled()` runs after a failure but not after a cancel.
  - [P] The warning: "Avoid using `always` for any task that could suffer from a critical failure, for example: getting sources, otherwise the workflow may hang until it times out. If you want to run a job or step regardless of its success or failure, use the recommended alternative: `if: ${{ !cancelled() }}`"
  - [P] Force cancel "bypasses conditions that would otherwise cause a workflow execution to continue, such as an `always()` condition on a job." [P] "After the 5 minute cancellation timeout period, the server will forcibly terminate all jobs and steps marked for cancellation that are still running."
  - The cancellation page speaks of running jobs. It does not say what happens to an `always()` job that has not started when the run is cancelled.
- [P] A check left unfinished: "If a check run is in an incomplete state for more than 14 days, then the check run's `conclusion` becomes `stale`". `rest/guides/using-the-rest-api-to-interact-with-checks`

## 4. Concurrency

- [P] Third run: "When a concurrent job or workflow is queued, if another job or workflow using the same concurrency group in the repository is in progress, the queued job or workflow will be `pending`. By default, any existing `pending` job or workflow in the same concurrency group will be canceled and the new queued job or workflow will take its place." `actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency`
- [P] There is a `queue` option, on github.com and Enterprise Cloud only: "`single` (default): At most one job or workflow run can be `pending` in the concurrency group." "`max`: Up to 100 jobs or workflow runs can be `pending` in the concurrency group. When the queue is full, any additional jobs or workflow runs are canceled." "The combination of `queue: max` and `cancel-in-progress: true` is not allowed and will result in a workflow validation error."
- [P] The changelog was 2026-05-07, not later: "Increased queuing can be enabled by adding `queue: max` to the concurrency block in YAML when `cancel-in-progress` is `false` or not set." https://github.blog/changelog/2026-05-07-github-actions-concurrency-groups-now-allow-larger-queues/
- [P] Order: "processed in first-in-first-out (FIFO) order according to the time each one started waiting on the concurrency group ... ordering is not guaranteed." Group names are case insensitive.
- [P] There is a REST API to read concurrency groups (`rest/actions/concurrency-groups`).
- Check state of a run cancelled while pending: the docs don't say whether its jobs get check runs at all, or with what conclusion. [P] The `pending` check status exists: "The check run is at the front of the queue but the group-based concurrency limit has been reached."
- Stuck or wrongly green: by the documented rules a required check with no report blocks ("Waiting for status to be reported"), and `cancelled` is not a passing conclusion, so the documented outcomes are blocking ones. The documented green risk is a job that reports `skipped`. Whether a job of a run cancelled while pending reports `skipped` is not documented, and I found no credible second source.
- [S] Community threads 5435, 41518 and 63136 (read raw) confirm the pending run is cancelled with `cancel-in-progress: false`. They hold no staff answer on check states.

## 5. Check run API limits

- [P] Create a check run: `output.summary` "**Maximum length**: 65535 characters." `output.text` "**Maximum length**: 65535 characters." `output.title` has no documented limit. Annotation `message` and `raw_details` "The maximum size is 64 KB", annotation `title` "255 characters", 50 annotations a request. The update endpoint repeats no limits. `rest/checks/runs`
- Truncate or error: the docs don't say.
- [S] github/docs issue 35252, 2024-11-11 (read raw), quotes the API's reply to an oversized summary: `{"message":"Validation Failed","errors":[{"resource":"CheckRun","code":"custom","field":"summary","message":"summary exceeds a maximum bytesize of 65535"}],...,"status":"422"}`. A docs maintainer answered on 2024-11-21 that the subject experts "are in agreement" that the check is in bytes. The issue was closed without a docs change. https://github.com/github/docs/issues/35252
- [S] github/rest-api-description issue 5399, 2025-09-24, still open, repeats that the unit is bytes in practice.
- I found that reply for `summary` only. Nothing shows what an oversized `text` gets, and nothing shows silent truncation of either field.
- Can an app update only its own check runs: the docs don't say it outright. [P] "Write permission for the REST API to interact with checks is only available to GitHub Apps." [P] "A check suite is a collection of the check runs created by a single GitHub App for a specific commit." [P] Update endpoint: "OAuth apps and personal access tokens (classic) cannot use this endpoint." Fine-grained personal tokens can't either.
- [P] The record's lifetime is bounded: "GitHub retains checks data based on the retention setting configured for checks, workflow runs, statuses, artifacts, and logs. After the configured retention period has elapsed, the data is permanently deleted." Default 90 days (section 6).

## 6. Changelog, 2026-11-01 to 2026-12-20

I read the titles of all 153 entries in that window, and the text of each one that could bear on these topics, including all five labelled Actions.

- 2026-11-02 [P]: "Starting December 2, 2026, GitHub Actions will block `pull_request_target` events by default in all public repositories, unless an applicable Actions event policy explicitly allows them." Brownouts ran on 2026-11-09 and 2026-11-16. (In the earlier notes.)
- 2026-12-02 [P]: "Private and internal repositories aren't affected, and an applicable event policy you've already configured still applies." (In the earlier notes.)
- 2026-12-18 [P]: "A trusted workflow can use its OpenID Connect (OIDC) token as a federated credential to authenticate as an app". Organisation-owned apps only. (In the earlier notes.)
- 2026-12-17 [P], pull request Overview preview: "You can now retry a failed GitHub Actions check without opening its details page." A human rerun of a review job is one click closer.
- 2026-11-19 [P], same preview: "Failed optional checks no longer make mergeable pull requests appear blocked."
- 2026-12-15 [P]: "You can now trigger Dependabot version updates using the REST API". It says nothing about the actor of the resulting runs.
- 2026-12-08 [P]: "Secret scanning alerts for GitHub Actions workflow logs are now generally available." Enterprise Cloud with Secret Protection only. It also restates what Actions masks in logs.
- 2026-11-18 [P], GitHub CLI: "You can wait for submitted reviews, pull request state and head changes, merge conflicts and completed check suites."
- The other two Actions entries, 2026-11-12 and 2026-11-19, are about runners. Nothing in the window changes environments, rerun rules, check runs or rulesets' required checks.

Earlier in 2026, not in the earlier notes, and bearing on the plan:

- 2026-10-01 [P]: "checks, workflow runs, and statuses are now governed by the same GitHub Actions retention setting that controls how long artifacts and logs are kept." "This applies to checks and statuses created by GitHub Actions and third-party applications." The 2026-08-27 notice gives the default as 90 days. https://github.blog/changelog/2026-10-01-actions-retention-now-covers-checks-runs-and-statuses/
- 2026-10-02 [P]: installation tokens "still start with the `ghs_` prefix, but they're now about 520 characters long instead of 40." The opt-out header was "deprecated on November 30, 2026". https://github.blog/changelog/2026-10-02-stateless-github-app-installation-tokens-rolled-out/
- 2026-06-18 [P]: "`actions/checkout` v7 refuses to fetch fork pull request code in `pull_request_target` and `workflow_run` workflows". "Same-repository pull requests aren't affected". The opt-out input is `allow-unsafe-pr-checkout`. https://github.blog/changelog/2026-06-18-safer-pull_request_target-defaults-for-github-actions-checkout/
- 2026-06-26 [P, docs text]: "workflows triggered by `pull_request_target` have read-only access to the cache in the default branch's scope." `actions/reference/security/securely-using-pull_request_target`
- 2026-06-11 [P]: "Pull requests created by the `github-actions[bot]` are now able to run your CI/CD workflows with user approval." The docs' exception names `pull_request` events only, so a PR opened with `GITHUB_TOKEN` still gets no `pull_request_target` run.

## 7. Artifacts between jobs of one run

- The docs have no caution about an artifact passed between jobs of the same run. Their cautions are about other workflows:
  - [P] "Workflows triggered on `workflow_run` should treat artifacts uploaded from other workflows with caution." `actions/reference/security/secure-use`
  - [P] "A `workflow_run` workflow should treat artifacts uploaded by other workflows as untrusted data, since their contents can come from a fork." `actions/reference/security/securely-using-pull_request_target`
  - [P] Same page, on what the checkout protection leaves open: "fetching code with `git fetch` or `gh pr checkout`, or running a downloaded artifact, is not covered by the `actions/checkout` checks."
- `actions/download-artifact` v8.0.2 (2026-10-07), read at the pinned commit `9000827`:
  - [P] v8.0.0 notes, 2026-02-26: "Hash mismatches will now error by default." Input `digest-mismatch`: "Options: ignore, info, warn, error. Default is error which will fail the action." The digest is the one the server recorded at upload. It shows the download matches the upload, not that the uploader was honest.
  - [P] "the action checks the `Content-Type` header ahead of unzipping and skips non-zipped files." New input `skip-decompress`, default `false`.
  - [P] `path`: "Destination path. ... Defaults to $GITHUB_WORKSPACE". A download with no `path` lands in the same folder as a checkout.
  - [P] Without `github-token`, "the action will attempt to download artifacts from the current repository and the current workflow run."
  - [P] Path traversal: advisory GHSA-cxww-7g56-2vh6 (CVE-2024-42471, 2024-09-02), "Versions of `actions/download-artifact` before 4.1.3 are vulnerable to arbitrary file write when downloading and extracting a specifically crafted artifact that contains path traversal filenames." Fixed in 4.1.3. The v8 notes add nothing on traversal.
  - [P] "Zipping files will remove file permissions during artifact upload. All directories will have `755` and all files will have `644`."
- `actions/upload-artifact` v7.0.2: [P] "By default, hidden files are ignored by this action to avoid unintentionally uploading sensitive information." That filter runs in the uploading job, which here is the job the model runs in.
- [P] The plan's four pins match their tags: `actions/checkout` v7.0.1 `3d3c42e`, `actions/create-github-app-token` v3.5.0 `acaece7`, `actions/upload-artifact` v7.0.2 `cf430e0`, `actions/download-artifact` v8.0.2 `9000827`.

## What this changes for the plan

- Call 12, "GitHub gives a run that Dependabot starts no secrets, so neither the gate nor the review can write a verdict": contradicted for the review. `pull_request_target` is outside the documented restriction unless the PR's base ref was created by Dependabot, and the 2021 changelog points people at that event to get secrets. Two blanket sentences elsewhere in the docs say otherwise, so open a Dependabot PR into `dev` in the scratch repo before writing the docs for it. If the run gets secrets, Dependabot PRs are reviewed like any other and "they stay red" is wrong.
- Call 12, "Closing and reopening such a PR as the owner starts runs that can": left open. It follows from the `github.actor` wording but no page says it.
- Global constraint, "GitHub cuts a longer text without an error": contradicted by the only evidence there is. The API rejected an oversized `summary` with a 422 naming a "maximum bytesize of 65535". Counting bytes is right. Refusing the record before sending it (Review Focus 5) is still right, and a rejected write would otherwise leave the verdict as `review: start` set it.
- "What backs these", the rerun quotes: supported, word for word.
- Call 4, "A rerun carries the first attempt's event": left open. The docs name `GITHUB_SHA` and `GITHUB_REF` only. Task 1, step 6 covers it.
- Call 3 and Task 7, the gate reruns with `github.token`: the endpoint's documented permission is Actions write, and five well-known projects do this across workflows. Left open: a `pull_request_target` run with environment secrets, which none of them reruns. Task 1, step 5 covers it.
- Task 7, limits the script will meet: a run older than 30 days, a run rerun 50 times, a disabled workflow, and a run deleted at retention all refuse a rerun. The 50th-rerun case produces a failed check suite, not only a failed call.
- Task 7, a side effect the plan doesn't mention: a rerun joins `review-<pr>` again. With one run in progress and one pending, the rerun cancels the pending run, which may be the one for a newer push. Call 4 limits the damage, since the rerun judges the current head. `queue: max` removes the cancel and is allowed with `cancel-in-progress: false`.
- Task 9, a rerun after `main` moved: a rerun keeps the first attempt's `GITHUB_SHA`, and by the community answer the original workflow file. A rerun therefore runs the old `review.yml`, and a checkout with no `ref` gets the old `.github/agent-gate/`. The plan doesn't say which version of the rules a rerun should apply.
- Review Focus 1, "GitHub counts a skipped required check as passed": supported.
- Task 9, `if: ${{ always() }}` on the last job: supported by the troubleshooting page. The docs' warning applies: give that job `timeout-minutes`, because only a force cancel or the five-minute server limit stops it. A force cancel skips it, and the verdict then stays `in_progress` until the next run or goes `stale` after 14 days. That fails closed.
- Call 1, `review: start` puts the verdict in progress "so an old pass on the same commit can't stand": left open. No page says which of two same-named check runs from one app a ruleset counts. Updating the existing check run back to `in_progress` avoids the question; creating a second one depends on it. Add the case to Task 1, step 4.
- Task 1, step 4: add a fourth moment, a run cancelled while pending in its concurrency group. The docs don't say what checks it leaves.
- Task 9, "download review-result" after a sparse checkout of `.github/agent-gate`: the download defaults to `$GITHUB_WORKSPACE`. Give it a `path` outside the checkout, or the reading job's artifact can overwrite the scripts the key-holding job runs next. Traversal out of that path was fixed in 4.1.3, and the digest check says nothing about content.
- Review Focus 2, a string shaped like a token: installation tokens are now about 520 characters after `ghs_`. A pattern for the 40-character form misses them.
- "Where the records live": a record in a check run is deleted at the repository's retention period, 90 days by default.
- The four action pins: supported.
- Forks: `actions/checkout` v7 refuses fork PR heads under `pull_request_target`. The plan keeps forks out of the reading job, so nothing changes, but a later change that fetches a fork head with `git` or `gh` is outside that protection.

## Could not confirm

- Whether a Dependabot-started `pull_request_target` run on a PR into an ordinary branch gets environment secrets. The docs disagree with each other and I ran no test.
- What the gate workflow triggers on. A permission rule blocked my read of `risk-gate.yml`, so the gate half of call 12 is unassessed.
- What the commit's check list shows right after a rerun starts, and which same-named check run a ruleset counts.
- What checks a run cancelled while pending leaves, and whether an `always()` job that has not started runs after a cancel.
- Whether an oversized `output.text` is rejected like `summary`.
- Whether one app can update another app's check run. I searched for the error text I expected and found nothing.
- What the rerun endpoint returns for a run still in progress. The docs list `201` only.
- Whether a rerun started with `GITHUB_TOKEN` fires `workflow_run` on completion. One project's comment says it may not.
- Nothing was rate-limited, so there is no "Could not read" list.

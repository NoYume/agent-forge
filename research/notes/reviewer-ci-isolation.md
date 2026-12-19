# Isolating a review agent that reads untrusted PRs in CI

Research agent report, 2026-12-18, saved as returned. It checked six choices of the project 2 design (`docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`) against GitHub's guidance, vendor docs and published incidents.

Marks: **[P]** I read the primary text raw; **[P-r]** primary page fetched, but the fetch tool relayed the wording; **[S]** second-hand.

## 1. The six design choices

**1. `pull_request_target`, PR read as text, config from base: Mixed**
- For, GitHub docs [P, undated]: "Only allow `pull_request_target` when it is necessary. Workflows triggered by this event should not check out, build, or run code from an untrusted pull request". On the checkout opt-out: "Only do this after confirming the checked-out code is never executed." https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target
- For, GitHub changelog 2025-11-07 [P-r]: from 8 Dec 2025, "The workflow file and checkout commit will always be taken from the repository's default branch".
- For, claude-code-action `docs/security.md` [P, main, undated]: "Do not check out an untrusted ref into the workspace root before this action." It restores `.claude/`, `.mcp.json`, `CLAUDE.md`, `AGENTS.md` and `.husky/` "from the PR base branch".
- For, Anthropic Code Review docs [P]: "`REVIEW.md` from the base or default branch and never from the pull request's own changes".
- For, gh-aw `checkout.md` [P]: "To inspect an untrusted ref, fetch it only as data... Git hooks and branch-controlled agent configuration can execute."
- Against, zizmor `dangerous-triggers` [P]: "Many online resources suggest that `pull_request_target`... can be used securely by ensuring that the PR's code is not executed, but this is **not true**". It names argument injection, environment injection and file relinking as vectors.
- Against, Datadog 2026-03-09 [P-r]: "Strictly avoid `pull_request_target` and `workflow_run`". gh-aw `triggers.md` [P]: "Prefer `pull_request`".
- Two platform changes affect the design:
  - Public repos now block the trigger by default [P]: "Explicitly allow pull_request_target in an applicable Actions event policy... Use workflow file targeting to allow specific workflows", with permanent enforcement from 2 Dec 2026. https://github.blog/changelog/2026-11-02-pull_request_target-blocked-by-default-december-2/
  - `actions/checkout` v7 (2026-06-18) [P-r] refuses fork PR refs under this trigger. Same-repo PRs are unaffected, but SHA-pinned older versions don't receive the backport.

**2. Read-only tools, no shell, no network, no write token: Supported**
- gh-aw architecture [P]: "The agent job runs with minimal read-only permissions... even a fully compromised agent cannot directly modify repository state."
- Aikido PromptPwnd, 2025-12-04 [P-r]: untrusted issue and PR text reached agents holding privileged tools. "Restrict the toolset available to AI agents. Avoid giving them the ability to write to issues or pull requests."
- "Comment and Control", 2026-04-15 [P-r]: the agent ran with unrestricted tools in a process holding secrets. "The only defensible posture is allowlist-only — for tools, for secrets, for network access." https://oddguan.com/blog/comment-and-control-prompt-injection-credential-theft-claude-code-gemini-cli-github-copilot/
- Caveat, codex-action [P]: "the combination of read-only access to the filesystem and `sudo` can be used to expose your `OPENAI_API_KEY`". With no shell this matters less, but the key still sits in the runner process.

**3. Separate non-model job validates and writes: Supported**
- gh-aw [P]: "the agent requests actions through structured output, and separate permission-controlled jobs execute permitted requests"; buffered outputs pass "a deterministic sequence of filters and analyses".
- codex-action README [P]: its example has a `codex` job with `contents: read` and a `post_feedback` job with `pull-requests: write`.
- claude-code-action [P]: "Use `--json-schema` to pass results on"; "validate all outputs".
- Security Lab, 2021-08-03 [P-r]: "Artifacts resulting from untrusted PR data are themselves untrusted and should be treated as such".
- CSA, 2026-05-03 [P-r]: "the agent process never holds write tokens or API keys".

**4. No model run on fork PRs: Supported**
- claude-code-action [P]: "By default, the action skips pull requests from forks".
- gh-aw `fork-support.md` [P]: "the default behavior is to **block the workflow from running**".
- Anthropic Code Review [P]: automatic reviews run "except on drafts and forks".
- claude-code-security-review README [P]: "not hardened against prompt injection attacks and should only be used to review trusted PRs."
- Pitfall, claude-code-action [P]: on a skipped fork "a required check that only runs the action passes without a review".

**5. SHA-pin third-party actions: Supported, with one update**
- GitHub secure-use [P-r]: "Pin references to actions to a commit SHA"; "verify it is from the action's repository and not a repository fork." It also says workflow dependency lockfiles are "the strongest protection available, and supersedes SHA pinning".
- gh-aw [P]: "Retain full commit SHA/digest pinning... An immutable historical pin does not acquire later fixes."
- tj-actions (CISA, 2025-03-18) [P-r]: a popular action was compromised and leaked CI secrets. CISA says to rotate secrets and points to GitHub's hardening guide. It doesn't itself say "pin".
- Scorecard `Pinned-Dependencies` [P] also accepts tags backed by immutable releases.

**6. Model token in a default-branch-only environment: Supported**
- GitHub changelog 2025-11-07 [P-r]: environment branch rules now "evaluate against the execution reference", stated "To prevent unintended access to environment secrets during pull request workflows". For `pull_request_target` that reference is the default branch.
- GitHub secure-use [P-r]: "Any user with write access to your repository has read access to all secrets configured in your repository."
- zizmor `secrets-outside-env` [P]: environment secrets are "only exposed to jobs that meet the environment's protection rules".

## 2. Practices these sources use that the design lacks

- **Event policy allow rule** for the reviewer workflow file, which public repos now need (GitHub changelog 2026-11-02).
- **Trust check on actor and PR author**, on top of the fork check. claude-code-action and codex-action require write access; gh-aw defaults to roles `[admin, maintainer, write]`. claude-code-action warns: "Bots often open pull requests from branches in your own repository."
- **Runner-level egress allowlist.** gh-aw's firewall uses a Squid "domain allowlist"; Harden-Runner has `egress-policy`. CSA: "treat every environment variable available to an AI coding agent running in CI/CD as effectively exposed".
- **`persist-credentials: false`** on checkout. GitInject (arXiv 2606.09935, v2 2026-11-02) [P-r] calls it "the highest-priority recommendation"; the same paper recommends "stripping .md files".
- **Short-lived model credentials** via OIDC: codex-action `github-oidc`, claude-code-action Workload Identity Federation.
- **Process isolation for the key:** codex `drop-sudo` or `unprivileged-user`; claude-code-action's subprocess environment scrub.
- **Detection pass and output sanitising before writes** in gh-aw: threat detection for "secret leakage, malicious code patterns", neutralised @mentions, a URL allowlist, per-operation `max` limits.
- **Input filtering.** GitHub Copilot "filters hidden characters", including HTML comments [P-r].
- **Workflow linting in CI:** zizmor, Scorecard `Dangerous-Workflow` and `Token-Permissions`, and actionlint's "Script injection by potentially untrusted inputs". zizmor will flag the reviewer's trigger itself.
- **Red-teaming and shadow mode.** Anthropic, 2026-07-21 [P-r]: "New agents post comments for human approval until trust is earned."

## 3. Could not confirm

- gh-aw's "Security Best Practices" guide returned 404 at both URLs I tried; I used its architecture, triggers, checkout and fork-support sources instead.
- I found no engineering post from Cursor, Cloudflare, Stripe, Vercel, Rootly, Sentry, Linear or Grafana on CI isolation of a review agent, after one broad search and no per-company checks. Datadog's and Anthropic's posts don't state sandbox, token scope or permissions for theirs. CodeRabbit (2025-09-14) [P-r] describes per-review containers and a "short-lived token for that particular repository".
- No zizmor audit targets AI agents, and actionlint has no `pull_request_target` check.
- GitHub's environments page doesn't mention `pull_request_target`; only the 2025 changelog covers it.
- I confirmed the 2 Dec 2026 enforcement date from the changelog, not that enforcement is live.
- Severity scores for "Comment and Control" conflict across secondary sources.
- StepSecurity's hackerbot-claw account of a swapped `CLAUDE.md` (2026-03-01) is [P-r] only.

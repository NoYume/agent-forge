# Job structure around a model that reads untrusted PRs

Research agent report, 2026-12-20, saved as returned. It checked how open-source agent workflows structure the jobs around a model that reads untrusted PRs, for plan 3 of the reviewer project (`docs/superpowers/plans/2026-12-20-review-workflow.md`).

Marks: **[P]** I read the primary text raw (`gh api` with the raw media type, or `curl`); **[P-r]** primary page, but a fetch tool relayed the wording; **[S]** second-hand or a search snippet.

Commits and dates read:

| Source | Commit | Commit date |
|---|---|---|
| `github/gh-aw` | `efdf771a0edf583626c4676435536d26a3e5a40c` | 2026-12-20 |
| `openai/codex-action` | `72a8252ca7bc8723ad872daa57b92783c378dc11` | 2026-12-18 |
| `anthropics/claude-code-action` | `900b4e4012c91a2eec5090052a40db5ade04e996` | 2026-12-18 |
| `anthropics/claude-code-security-review` | `0c6a49f1fa56a1d472575da86a94dbc1edb78eda` | 2026-02-11 |
| `The-PR-Agent/pr-agent` (the API answers `qodo-ai/pr-agent` with this name) | `b35091629675088037e0f8ee1b89d9761ef47162` | 2026-12-19 |
| `reviewdog/reviewdog` | `2dc0d990ffac4b5d1116b92ec50a5ffa0d920115` | 2026-12-19 |
| `palantir/policy-bot` | `580a2e0f7b094b56565e49a57e0f647c18062e59` | 2026-12-18 |
| `google-github-actions/run-gemini-cli` | `9cf9fde495d46c76c738de06b5dcbc322260e65b` | 2026-12-18 |
| `vercel-labs/openreview` | `672deb21e70e471e0536d5ad7a67c14b8359e97e` | 2026-03-06 |
| `gitleaks/gitleaks` | `5f6ec56cfa6f8c67648d863582c7ae2f206d5c1c` | 2026-10-23 |
| `github/docs` | `92b5c4d58ad626ce9babb7aef4e37f687f76f1ca` | 2026-12-18 |
| `code.claude.com/docs/en/*.md`, `downloads.claude.ai` | fetched with `curl` | 2026-12-20 |

## 1. GitHub Agentic Workflows (gh-aw)

Files read: `docs/src/content/docs/reference/compilation-process.md`, `threat-detection.md`, `safe-outputs.md`, `safe-outputs-pull-requests.md`, `concurrency.md`, `triggers.md`, `checkout.md`, `engines.md`, `engines/claude.md`, `introduction/architecture.mdx`, `specs/safe-outputs-specification.md` (searched, not read end to end); compiled `.github/workflows/pr-code-quality-reviewer.lock.yml` (in full by job), and the job outline of `grumpy-reviewer`, `security-review`, `pr-nitpick-reviewer`, `claude-code-user-docs-review`, `pr-specification-reviewer`, `ponytail-reviewer`, `impeccable-skills-reviewer`, `mattpocock-skills-reviewer`, `pr-description-caveman`; `actions/setup/js/redact_secrets.cjs`, `sanitize_content_core.cjs`, `threat_harness.cjs`, `threat_assessment_prompt.json`, `create_check_run.cjs`, `notify_comment_error.cjs`, `actions/setup/sh/install_copilot_cli.sh`, `conclude_threat_detection.sh`.

### 1.1 Jobs

- The names are confirmed [P, `compilation-process.md`, "Job Types"]:

  | Job | Trigger | Purpose | Key dependencies |
  |---|---|---|---|
  | `pre_activation` | "Role checks, stop-after deadlines, skip-if-match, or command triggers" | "Validates permissions, deadlines, and conditions before AI execution" | "None (runs first)" |
  | `activation` | "Always" | "Prepares workflow context, sanitizes event text, validates lock file freshness" | "`pre_activation` (if exists)" |
  | `agent` | "Always" | "Core job that executes AI agent with configured engine, tools, and Model Context Protocol (MCP) servers" | "`activation`" |
  | `detection` | "`safe-outputs.threat-detection:` configured" | "Scans agent output for security threats before processing" | "`agent`" |
  | Safe output jobs | "Corresponding `safe-outputs.*:` configured" | "Process agent output to perform GitHub API operations" | "`agent`, `detection` (if exists)" |
  | `conclusion` | "Always (if safe outputs exist)" | "Aggregates results and generates workflow summary" | "All safe output jobs" |

- A compiled reviewer has six core jobs, so gh-aw runs two jobs before the model and three after it. `pr-code-quality-reviewer.lock.yml` [P] also has `evals`, `push_evals_state` and `push_ledger_changes`, which that workflow's own options add.
- `needs`, `if` and permissions in `pr-code-quality-reviewer.lock.yml` [P]:

  | Job | `needs` | `if` | Permissions | Tokens it names |
  |---|---|---|---|---|
  | `pre_activation` | none | same-repo PR test on `github.event.pull_request.head.repo.id == github.repository_id` | `contents: read`, `pull-requests: read` | `secrets.GITHUB_TOKEN` for the role check |
  | `activation` | `pre_activation` | `needs.pre_activation.outputs.activated == 'true' && …` | `actions: read`, `contents: read`, `id-token: write`, `issues: write`, `pull-requests: write` | `secrets.GITHUB_TOKEN` for the reaction; the start comment step names no token, so it runs on the job's default one |
  | `agent` | `activation` | `needs.activation.outputs.daily_ai_credits_exceeded != 'true' && …` | `contents: read`, `copilot-requests: write`, `issues: read`, `pull-requests: read` | `secrets.GH_AW_GITHUB_MCP_SERVER_TOKEN \|\| secrets.GH_AW_GITHUB_TOKEN \|\| secrets.GITHUB_TOKEN` for reads; the model credential |
  | `detection` | `activation`, `agent` | `always() && needs.agent.result != 'skipped'` | `contents: read`, `copilot-requests: write` | the model credential |
  | `safe_outputs` | `activation`, `agent`, `detection` | `(!cancelled()) && needs.agent.result != 'skipped' && needs.detection.result == 'success'` | `checks: write`, `issues: write`, `pull-requests: write` | `secrets.GH_AW_GITHUB_TOKEN \|\| secrets.GITHUB_TOKEN` |
  | `conclusion` | `activation`, `agent`, `detection`, `safe_outputs` (and the extra jobs) | `always() && (needs.agent.result != 'skipped' \|\| needs.activation.result == 'failure' \|\| …)` | `actions: read`, `checks: write`, `id-token: write`, `issues: write`, `pull-requests: write` | `secrets.GH_AW_GITHUB_TOKEN \|\| secrets.GITHUB_TOKEN` |

- Why the jobs after the agent are separate [P, `compilation-process.md`]: "These three jobs form a **sequential security pipeline** rooted in Plan-Level Trust: read-only AI reasoning is separated from writes. They cannot be merged because GitHub Actions permissions are fixed per job".
- Same section [P]: "**Hard gating.** The `safe_outputs` condition `needs.detection.outputs.success == 'true'` stops the job from starting if detection fails; step-level `if` checks are weaker." and "**Artifact handoff.** The agent writes `agent_output.json`, detection emits `success`, and safe_outputs downloads the artifact only if approved. A shared filesystem would allow tampering between phases."
- The model credential stays out of the agent's process [P, `engines/claude.md`]: "The default agent sandbox is required: AWF holds the GitHub credential, and Claude receives only a placeholder key and the reflected Copilot proxy endpoint." The same page: "Subscription OAuth tokens are unsupported."

### 1.2 A job before the agent decides whether it runs

- [P, `compilation-process.md`, "Pre-Activation Job"]: "Pre-activation runs gating checks sequentially before any AI execution. Any failure sets `activated=false`, skipping downstream jobs and saving costs". Its checks are role checks (default `[admin, maintainer, write]`), `stop-after`, `skip-if-match` and the command position.
- The compiled output [P]: `activated: ${{ steps.check_membership.outputs.is_team_member == 'true' && steps.check_command_position.outputs.command_position_ok == 'true' }}`.
- The `activation` job posts that the run started. It has the steps "Add eyes reaction for immediate feedback" (`add_reaction.cjs`) and "Add comment with workflow run link" (`add_workflow_run_comment.cjs`) [P, lock file]. Both steps run on a `pull_request` event only when `github.event.pull_request.head.repo.id == github.repository_id`. Docs [P, `triggers.md`]: "When `status-comment: true`, the activation job posts a comment on workflow start and updates it on completion." For triggers other than commands, "`status-comment` must be explicitly set to `true`."
- It does not start a check run. `create_check_run.cjs` [P] only writes `status: "completed"`, and the string `in_progress` does not appear in `safe-outputs.md` or the safe outputs specification.
- Trusted input made before the agent is passed around it [P, `threat-detection.md`]: "Detection takes workflow intent from the activation job's prompt, not the agent artifact. Context added later in the agent job is not part of that reference. If the activation prompt is unavailable, the detection job fails and safe outputs are blocked even in warn mode."

### 1.3 Threat detection

- It is a model call [P, `architecture.mdx`]: "a separate detection job downloads these artifacts and invokes a prompted AI agent to analyze them for suspicious content." and "detection is defense in depth, not proof that arbitrary code or artifacts are safe."
- It has tools, narrowed to three. For the Claude engine [P, `threat_harness.cjs`]:
  ```js
  const allow = ["Bash(threat_detection_result:*)", `Write(/${env.THREAT_DETECTION_REASONS_FILE})`];
  …allow.push(`Read(/${artifactsDir}/**)`);
  args.push("--add-dir", path.dirname(sink), "--permission-mode", "dontAsk", "--tools", "Bash,Read,Write", "--setting-sources", "", "--strict-mcp-config", "--settings", JSON.stringify({ permissions: { allow } }));
  ```
- Its network is closed. The compiled detection step writes `"network":{"allowDomains":[]}` [P, lock file, line 2544; the file escapes each quote with a backslash]. Docs [P]: "Bundled detector sandboxes do not inherit the main workflow’s `network.allowed` grants, vendor sets, tool domains, or runtime ecosystems."
- What it looks for [P, `threat-detection.md`]: "prompt injection (malicious instructions manipulating AI behavior), secret leaks (exposed API keys, tokens, passwords, credentials), and malicious patches". The verdict is `{"prompt_injection": false, "secret_leak": false, "malicious_patch": false, "reasons": []}`.
- The prompt asks for encoded secrets too [P, `threat_assessment_prompt.json`]: "**Encoded Representations**: Base64, hex, ROT13", "**Homoglyph Substitution**" and "**Invisible Operator Fragmentation**".
- The verdict has its own caps [P, same file]: "Each reason must be non-empty and at most 2000 characters, and you may supply at most 20 of them".
- When it flags something [P, `threat-detection.md`, "Error Handling"]: "**Warn mode** (`continue-on-error: true`, the default): the run continues and detection concludes `warning`." Reviewable outputs "carry a `[!CAUTION]` block", and "Non-reviewable outputs (such as `merge-pull-request`, `close-issue`, `assign-to-agent`) are not applied". "**Strict mode** (`continue-on-error: false`): the detection job fails and safe outputs are not applied."
- A missing verdict is never a pass [P]: "Missing or malformed verdicts are detection failures, never clean results."
- The model does not write its own verdict [P]: "The sandbox submits a candidate report. Only the host writes the final verdict, after a successful sandbox run and a separate eligibility check against the original staged evidence."

### 1.4 Safe outputs: caps and sanitising

- Defaults [P, `safe-outputs.md`]: `create-pull-request-review-comment` "(max: 10)"; `add-comment` "(max: 1)"; `add-labels` "(max: 5 calls)"; `submit-pull-request-review` `max: 1` with the comment "# max reviews to submit (default: 1)"; `create-check-run` "(default max: 1, same-repo only)".
- I found no upper bound on `max` for review comments. The specification [P] has "**Requirement MR5**: Unlimited semantics (`max: -1`) MUST be supported but SHOULD trigger compilation warnings."
- Over the cap [P, specification, `create_pull_request_review_comment`]: "Items beyond `max` MUST fail with a max-count error and MUST NOT be buffered." The general rule [P]: "**Requirement MR2**: When operation count for a type exceeds configured max, implementations MUST reject ALL operations of that type, not just excess operations."
- The reviewers in the repo set their own: `grumpy-reviewer.md` has `create-pull-request-review-comment: max: 5`; the compiled `pr-code-quality-reviewer` has `"create_pull_request_review_comment":{"max":10,"side":"RIGHT"}` and `"submit_pull_request_review":{"allowed_events":["COMMENT","REQUEST_CHANGES"],"max":1,"require_fresh_snapshot":true}` [P, line 833, backslash escapes removed].
- Sizes [P, specification]: "a 65,536-unit cap for GitHub issue and comment bodies; review summaries retain its conservative 65,000-unit limit." A comment allows 10 mentions (the limits table row is "| Mentions | 10 per comment | E007 |") and "`safe-outputs.add-comment.max-links` (default: 50)" links. A check run takes "`title` (max 256 characters) and `summary` (max 65535 characters)" [P, `safe-outputs.md`].
- The sanitiser in one sentence [P, `safe-outputs.md`]: "The auto-sanitization applied is: XML escaped, HTTPS only, domain allowlist (GitHub by default), 0.5MB/65k line limits, control char stripping."
- The table [P, `architecture.mdx`]:

  | Mechanism | Input | Output |
  |---|---|---|
  | "@mention Neutralization" | `@user` | `` `@user` `` |
  | "Bot Trigger Protection" | `fixes #123` | `` `fixes #123` `` |
  | "XML/HTML Tag Conversion" | `<script>` | `(script)` |
  | "URI Filtering" | `http://evil.com` | `(redacted)` |
  | "Special Characters" | "Unicode homoglyphs" | "Normalized" |
  | "Content Limits" | "Large payloads" | "Truncated", "Enforces 0.5MB max size, 65k lines max" |
  | "Control Characters" | "ANSI escapes" | "Stripped" |

- Mentions [P, `safe-outputs.md`]: "By default, `@mentions` in AI-generated content are escaped with backticks unless the mentioned user is a verified collaborator or inferred from the event context". Bot names [P]: "By default, the first 10 occurrences are left unchanged and any excess are escaped with backticks."
- URLs [P]: "URLs from other domains are replaced with `(redacted)`." Email autolinks [P]: "neutralized by replacing `@` with `(at)`".
- HTML [P]: "HTML/XML comments (`<!-- ... -->`) are removed from sanitized body fields." Other tags turn into parentheses, except an allowlist. `convertXmlTags` in `sanitize_content_core.cjs` [P] keeps `b`, `blockquote`, `br`, `code`, `details`, `em`, `h1` to `h6`, `hr`, `i`, `img`, `li`, `ol`, `p`, `pre`, `strong`, `sub`, `summary`, `sup`, the table tags, `ul`, and `abbr`, `del`, `ins`, `kbd`, `mark`, `s`, `span`. So gh-aw keeps images and filters their `src` by domain.
- The order in `sanitizeContentCore` [P]: truncate, Unicode hardening, ANSI and control characters, leading slash commands, HTML comments, markdown link titles, tags, URLs, truncate again, mentions, GitHub references, bot triggers, template delimiters, code fence balancing. Its comment on link titles: "a steganographic injection channel analogous to HTML comments."
- Secret redaction runs in the agent job before the artifact is uploaded [P, `architecture.mdx`]: "all files in the `/tmp/gh-aw` directory are scanned for secret values and redacted", with "**Exact String Matching**: Uses safe string matching (not regex)" on every secret the workflow names, and "Secret redaction executes unconditionally (with `if: always()`)".
- The same script also has shape patterns. `BUILT_IN_PATTERNS` in `redact_secrets.cjs` [P]:
  ```js
  { name: "GitHub Personal Access Token (classic)", pattern: /ghp_[0-9a-zA-Z]{36}/g },
  { name: "GitHub Server-to-Server Token", pattern: /ghs_[0-9A-Za-z._-]{36,}/g },
  { name: "GitHub OAuth Access Token", pattern: /gho_[0-9a-zA-Z]{36}/g },
  { name: "GitHub User Access Token", pattern: /ghu_[0-9a-zA-Z]{36}/g },
  { name: "GitHub Fine-grained PAT", pattern: /github_pat_[0-9a-zA-Z_]{82}/g },
  { name: "GitHub Refresh Token", pattern: /ghr_[0-9a-zA-Z]{36}/g },
  { name: "Azure Storage Account Key", pattern: /AccountKey=[a-zA-Z0-9+/]{86}==/g },
  { name: "Azure SAS Token", pattern: /\?sv=[0-9-]{1,20}&s[rts]=[\w\-]{1,20}&sig=[A-Za-z0-9%+/=]{1,200}/g },
  { name: "Google API Key", pattern: /AIzaSy[0-9A-Za-z_-]{33}/g },
  { name: "Google OAuth Access Token", pattern: /ya29\.[0-9A-Za-z_-]{1,800}/g },
  { name: "AWS Access Key ID", pattern: /AKIA[0-9A-Z]{16}/g },
  { name: "OpenAI API Key", pattern: /sk-[a-zA-Z0-9]{48}/g },
  { name: "OpenAI Project API Key", pattern: /sk-proj-[a-zA-Z0-9]{48,64}/g },
  { name: "Anthropic API Key", pattern: /sk-ant-api03-[a-zA-Z0-9_-]{95}/g },
  { name: "Linear API Key", pattern: /lin_api_[0-9A-Za-z]{40}/g },
  { name: "Grafana Cloud API Token", pattern: /glc_[0-9A-Za-z+/=_-]{20,}/g },
  ```
  A match is replaced with `***REDACTED***`. A separate test in the file flags `/-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY-----/` and `/\bASIA[0-9A-Z]{16}\b/`.

### 1.5 The head must not have moved

- [P, `safe-outputs-pull-requests.md`, "Require a fresh review snapshot"]: "The expected head and base SHAs come from the `pull_request` or `pull_request_target` event. … Missing snapshot data fails closed, and every `commit-id` supplied by either review handler must match the event's head SHA. This setting skips publication with `stale_review_snapshot` if either SHA changed or the PR closed after an open-PR trigger." The default is `false`.
- It also stops a second review of the same state [P]: "For the same workflow, repository, PR, head and base, an already submitted complete review from the same authenticated account causes `duplicate_review_snapshot`."
- It states its limit [P]: "GitHub does not accept a conditional review write for both SHAs. A branch can change between the final read and publication … This setting is a freshness check, not an atomic or exactly-once guarantee."
- A failed agent blocks it [P]: "A failed agent job, an explicit `report-incomplete`, or a request to continue later prevents publication. The compiler rejects `jobs.agent.continue-on-error: true` with this option because it can mask an agent failure."

### 1.6 `conclusion`, failure, timeout and cancel

- [P, `compilation-process.md`]: "**`always()` for `conclusion`.** It reads `needs.agent.result` to log errors and report missing tools even when writes fail."
- Three jobs use `always()`: `detection`, `conclusion` and, in that workflow, `evals`. `safe_outputs` uses `(!cancelled())` [P, lock file].
- `conclusion` runs "Handle agent failure" (`handle_agent_failure.cjs`, with `GH_AW_FAILURE_REPORT_AS_ISSUE: "true"` and `GH_AW_ACTION_FAILURE_ISSUE_EXPIRES_HOURS: "12"`), "Report failed jobs", and "Update reaction comment with completion status" (`notify_comment_error.cjs`), each with `if: always()` [P, lock file].
- The status text comes from the agent job's result [P, `notify_comment_error.cjs`]: `"was cancelled"`, `"was skipped"`, `"timed out"`, `"failed"`, and `"failed to deliver outputs"` when `safe_outputs` failed.
- It warns when detection gave no verdict [P, lock file]: `echo "::warning::Threat detection produced no security verdict. Review the detection job logs before trusting the agent outputs."`
- `conclusion` does not run when `pre_activation` turned the run down, because its `if` needs `needs.agent.result != 'skipped'` or an activation failure. gh-aw does not present its reviewers as a merge gate. Its docs say: "**Recommendation:** prefer `allowed-events: [COMMENT]` as the default for automated review workflows. This keeps AI feedback visible without creating a persistent merge-blocking state." [P, `safe-outputs.md`]

### 1.7 Concurrency

- Documented default [P, `concurrency.md`]: for pull requests the group is `gh-aw-${{ github.workflow }}-${{ pr.number || ref }}` with "Yes (new commits cancel outdated runs)".
- The compiled files vary [P]:
  - `impeccable-skills-reviewer`, `pr-description-caveman`: `cancel-in-progress: true`.
  - `ponytail-reviewer`, `mattpocock-skills-reviewer`: `cancel-in-progress: ${{ github.event_name == 'pull_request' }}`.
  - `pr-code-quality-reviewer`, `pr-specification-reviewer`: no `cancel-in-progress`, and `queue: max`.
- `queue` [P, `concurrency.md`]: "`single` (Actions default) | Only the latest pending run is kept; earlier pending runs are discarded." and "`max` | All pending runs queue and run in arrival order." Also: "GitHub Actions rejects the combination of `queue: max` and `cancel-in-progress: true`."
- Jobs that write never cancel each other. `safe_outputs`, `conclusion` and `push_ledger_changes` each have `cancel-in-progress: false` and `queue: max` [P, lock file].

### 1.8 How the PR reaches the agent, and how the CLI is pinned

- [P, `checkout.md`]: "On `pull_request_target` events, automatic PR checkout is **disabled by default**". "By default, the \"Checkout PR branch\" step fetches a specific commit SHA from the repository's `origin`. It then verifies the checked-out `HEAD` … It never resolves a moving `refs/pull/N/head` during fetch." "A queued review rejects a detected head change rather than checking out a later revision."
- Agent config comes from the base. `activation` runs "Save agent config folders for base branch restoration" with `GH_AW_AGENT_FOLDERS: ".agents .github"` and `GH_AW_AGENT_FILES: "AGENTS.md"`; `agent` runs "Restore agent config folders from base branch" after "Checkout PR branch" [P, lock file].
- Every checkout has `persist-credentials: false`, and "Clean credentials" runs before the agent [P, lock file].
- Copilot CLI: version, checksum and a trusted list [P, lock file]: `bash "${RUNNER_TEMP}/gh-aw/actions/install_copilot_cli.sh" 1.0.113 --checksums-sha256 854036b59b745d4f4b44a169327ffc0eab007f39e74b3dc3670f4d609a6c1072 --cooldown-days 0`. The script [P]: "Downloads binary directly from GitHub releases (no installer script execution)" and "Authenticates SHA256SUMS.txt against digests bundled in the trusted action".
- Claude Code CLI: version only [P, `claude-code-user-docs-review.lock.yml`]: `run: npm install -g @anthropic-ai/claude-code@2.1.345`. No checksum step is in that file.
- Release age [P, `engines.md`]: "Compiler-managed engine installs use a **3-day** minimum release age by default." For npm engines: "pass the age to npm via `NPM_CONFIG_MIN_RELEASE_AGE`".
- Actions and images are pinned by SHA and digest, and the lock file lists them in its header [P], for example `ghcr.io/github/gh-aw-firewall/agent:0.30.0@sha256:98c7209068632c0dcca36a6838f268b31ccb4af5fcbc533f3ea3338f83c9e351`.

## 2. `openai/codex-action`

Files read: `README.md`, `docs/security.md`, `action.yml` (install steps), `src/checkOutput.ts`, the file list.

- Two jobs [P, `README.md`]: `codex`, with `contents: read` as its only permission and the job output `final_message: ${{ steps.run_codex.outputs.final-message }}`, then
  ```yaml
  post_feedback:
    runs-on: ubuntu-latest
    needs: codex
    if: needs.codex.outputs.final_message != ''
    permissions:
      issues: write
      pull-requests: write
  ```
- One job output moves between them, a string. No artifact.
- The example does not sanitise it. The second job posts `body: process.env.CODEX_FINAL_MESSAGE` with `github.rest.issues.createComment` [P]. `src/checkOutput.ts` is a helper that runs a process, not a check on the model's text [P].
- The example has no `concurrency`, no start status and no `always()`. If `codex` fails, `post_feedback` is skipped and nothing is posted [P, by reading the YAML].
- Why a second job [P, `docs/security.md`]: "there are no guarantees what the state of the host is when the `openai/codex-action` completes", for example "Codex could have overwritten the source code of other actions on the host, such as `actions/github-script`." and "it is possible to take the output of the `openai/codex-action` and then pass it along to a new job within the workflow."
- `safety-strategy` [P, `README.md`]: "**`drop-sudo` (default)**", "**`unprivileged-user`**", "**`read-only`** — Executes Codex in a read-only sandbox. … The OpenAI API key still flows through the proxy, so Codex could read it if it can reach process memory.", "**`unsafe`** — No privilege reduction."
- CLI pin [P, `action.yml`]: `npm install -g "@openai/codex@${CODEX_VERSION}"` and the same for `@openai/codex-responses-api-proxy`. The `codex-version` input defaults to `""`. No checksum. The README: "`codex-version` pins the CLI and proxy to the same release, independently of the action SHA."
- Structured output exists (`output-schema`, `output-schema-file`), and the docs I read give no guidance on checking it in the next job.

## 3. `anthropics/claude-code-action` and `claude-code-security-review`

Files read: `docs/security.md`, `docs/usage.md`, `docs/solutions.md` and `docs/faq.md` (searched), `action.yml`, `base-action/action.yml`, `package.json`, `bun.lock`, `src/github/utils/sanitizer.ts`, all eleven files in `examples/`, `.github/workflows/claude-review.yml`, `agent-approval-check/README.md` and `agent_approval_check.py` (status calls). For the security review: `action.yml`, `claudecode/findings_filter.py`, `claudecode/constants.py`, `scripts/comment-pr-findings.js`.

- No multi-job example. Each of the eleven example workflows has one job [P].
- Passing results on [P, `docs/security.md`]: "A session therefore can't pass environment variables to later steps through `GITHUB_ENV` … Use `--json-schema` to pass results on. What a session writes to `GITHUB_OUTPUT` is dropped, because the action passes on only its own outputs."
- Handling the result in a later step [P, `docs/usage.md`]: "It is empty when the action skips the run, which is why these expressions fall back to `'{}'`. Test fields against `true`, because a missing field also equals `false`". And: "Always pass these values to a script through `env:`".
- The only validation guidance is general [P, `docs/security.md`]: "keep workflow permissions minimal and validate all outputs."
- A skipped run passes a required check [P, `docs/security.md`]: "It logs a warning, checks nothing out and doesn't start Claude, and the step succeeds without Claude's outputs, so a required check that only runs the action passes without a review. A later step that needs the action's outputs has to handle empty ones."
- A cancelled run [P, same file]: "When a run is cancelled or times out during the session, the action stops Claude and what it started, restores these files and has the app token revoked. Later `always()` and post steps still run, the tracking comment isn't updated, and buffered inline comments aren't posted."
- Status while running: a tracking comment, with `track_progress`. [P, `docs/solutions.md`]: "Claude creates a tracking comment: \"Claude Code is reviewing this pull request...\"" and "Updates tracking comment to \"Completed\" when done". I found no check run or commit status set by the action itself.
- Inline comments are held back [P, `docs/usage.md`, `classify_inline_comments`]: "Buffer inline comments without `confirmed: true` and classify them (real review vs test/probe) via Haiku before posting after the session ends."
- It redacts credential shapes in what it posts. `redactSecrets` in `src/github/utils/sanitizer.ts` [P] is used by `src/mcp/github-comment-server.ts`, `src/mcp/github-inline-comment-server.ts`, `src/entrypoints/post-buffered-inline-comments.ts` and `src/github/operations/comment-logic.ts` (file list from code search, [S] for the call sites). Section 5 has the patterns.
- CLI pin. The main action depends on `"@anthropic-ai/claude-agent-sdk": "^0.3.353"`, and `bun.lock` fixes `@anthropic-ai/claude-agent-sdk-linux-x64@0.3.353` with a `sha512-` integrity value [P]. The base action runs [P, `base-action/action.yml`]: `CLAUDE_CODE_VERSION="2.1.353"` and `curl -fsSL https://claude.ai/install.sh | bash -s -- "$CLAUDE_CODE_VERSION"`. The base action has no checksum step of its own.
- `agent-approval-check` is a merge gate, so its rules matter here [P, `agent-approval-check/README.md`]:
  - "Posts an `agent-approval-check` commit status (`success` once the count reaches `required_approvals`, otherwise `pending`)".
  - "**Fail-closed.** Any unhandled error exits non-zero; the required status stays non-success and the PR stays blocked."
  - "**Sibling-PR guard.** Commit statuses attach to a SHA, not a PR. The action refuses to post a status on a PR whose base isn't in `protected_bases`, and withholds `success` while another open PR to a protected base shares the same head commit — otherwise a green status on one PR would also unblock the other."
  - "an actor who can push workflow changes to the default branch can spoof any required status check, including this one".
- `claude-code-security-review`:
  - `findings_filter.py` has two stages [P]: `HardExclusionRules` (regex lists, such as "Generic rate limiting recommendation") and a model call per finding that returns `confidence_score` and `keep_finding`.
  - When the filter's model call fails, the finding is kept [P]: "# Claude API call failed for this finding - keep it with warning".
  - No cap on findings or comment size. `comment-pr-findings.js` [P] loops over every finding and posts one review with all of them. The only limits in `constants.py` are `PROMPT_TOKEN_LIMIT = 16384` and `SUBPROCESS_TIMEOUT = 1200`.
  - It does not post twice [P]: "Found ${existingSecurityComments.length} existing security comments, skipping to avoid duplicates".
  - A failed scan reads as a clean one [P, `action.yml`]: `python -u claudecode/github_action_audit.py > … || CLAUDECODE_EXIT_CODE=$?`, then `echo "::warning::ClaudeCode exited with code $CLAUDECODE_EXIT_CODE"`, and for an empty result `echo "findings_count=0" >> $GITHUB_OUTPUT`.
  - The CLI is not pinned [P]: `npm install -g @anthropic-ai/claude-code`.
- Anthropic's hosted Code Review, for comparison [P, `code.claude.com/docs/en/code-review-pull-requests.md`]:
  - "look for a **Claude Code Review** check run on the pull request with the title **Code review queued...**. The title changes to **Code review in progress...** when the review starts."
  - "The check run concludes as neutral, or as skipped after some pushes that [keep the earlier result](#when-a-push-keeps-the-earlier-result). GitHub counts both as passing for a required check."
  - It skips the model on an unchanged PR: "**Code review skipped — no new changes**" and "**Code review not repeated — earlier findings still open**", when "The pull request still adds and removes the same lines, as after an empty commit, a clean merge of the base branch, or a clean rebase".
  - "a review whose session was interrupted is retried once automatically."
  - Failure titles are "**Code review failed** or **Code review timed out**" [P, `code-review-troubleshooting.md`].

## 4. Other review bots

| Project | Cap on comments per review | Status at the start | When the model step fails |
|---|---|---|---|
| pr-agent | `num_max_findings = 6 # maximum number of key issues /review reports (integer; default 6)` [P, `pr_agent/settings/configuration.toml`] | a temporary `Preparing review...` comment (`publish_output_progress=true`); with `publish_as_check_run` (default `false`), a check run opened `in_progress` [P] | `fallback_models`, `num_retries = 4`, `ai_timeout=120`; a "Failed to review PR" comment; `fail_on_command_errors = true` fails the Action [P] |
| reviewdog | `const maxCommentsPerRequest = 30`, `const maxFileComments = 10`, `const maxAnnotationsPerRequest = 50` [P, `service/github/github.go`, `check.go`] | the check reporter creates the run with status `new("in_progress")` and completes it with `new("completed")` [P, `check.go` lines 153 and 176] | not a model; `-fail-level` sets the exit code [P, `README.md`] |
| policy-bot | none (it posts statuses) | a `pending` commit status [P, `README.md`] | "`pending` and `error` are equivalent to `false`" [P] |
| run-gemini-cli | none in the workflow or the prompt I read | a comment from the `dispatch` job [P] | a `fallthrough` job posts a failure comment [P] |
| openreview | none found in `lib/bot.ts` or `workflow/index.ts` | an eyes reaction [P, `lib/bot.ts`] | a `## Error` comment, then the run throws [P, `workflow/index.ts`] |

- pr-agent starts and finishes its check run in code [P, `pr_agent/git_providers/github_provider.py`]:
  - `start_check_run`: "Open the command's check run as in_progress before it has any output to publish. Automatic commands publish no progress comment, so this is the first sign that the pull request was picked up."
  - `finish_check_run`: "Complete a check run opened by `start_check_run` that no command completed. … Otherwise the run would stay in_progress on the commit forever."
  - The verdict is off by default: `publish_merge_recommendation_status=false # Publish the computed verdict as a SHA-scoped check/commit status.` It maps `no_concerns_found` to `success`, `needs_review` to `neutral` and `changes_required` to `failure`.
  - A partly failed review can't clear findings [P, `docs/docs/commands/review.md`]: "Incomplete reviews cannot resolve absent persistent findings. If no chunk succeeds, the review fails."
- reviewdog on why it caps [P, `github.go`]: "Only posts maxCommentsPerRequest comments per 1 request to avoid spammy review comments." It quotes GitHub's error: "403 You have triggered an abuse detection mechanism".
- reviewdog on an unfinished check [P, `check.go`]: "GitHub can answer an update with 404 for a moment after the check run was created. Without a retry the check run is left in_progress, since nothing else will complete it. Six attempts wait 31 seconds in total."
- policy-bot on who may write its status [P, `README.md`]: "While statuses cannot be deleted, they can be set or overwritten by any user with write access to a repository. To prevent forged statuses, GitHub allows setting an expected source for a status check when making it a [requirement on a protected branch][]. Policy Bot always should be set as the expect source for its checks."
- run-gemini-cli has a three-stage shape in `examples/workflows/gemini-dispatch/gemini-dispatch.yml` [P]:
  - `dispatch` decides the command from the event, guards forks (`github.event.pull_request.head.repo.fork == false`) and author association, and runs "Acknowledge request": "🤖 Hi @${{ github.actor }}, I've received your request, and I'm working on it now!"
  - `review` has `needs: 'dispatch'` and the condition `${{ needs.dispatch.outputs.command == 'review' }}`.
  - `fallthrough` needs all of them and has `if: ${{ always() && !cancelled() && (failure() || needs.dispatch.outputs.command == 'fallthrough') }}`. It posts "🤖 I'm sorry @${{ github.actor }}, but I was unable to process your request."
  - The review itself is one job, and the model writes to GitHub through MCP tools (`"includeTools": ["add_comment_to_pending_review", "pull_request_read", "pull_request_review_write"]`) with `pull-requests: 'write'`. It has `cancel-in-progress: true` and `timeout-minutes: 7`. The CLI version input defaults to `'latest'` [P, `action.yml`].
- openreview answers mentions from a hosted sandbox and is not a merge gate.

## 5. Credential checks on model output

- GitHub's documented prefixes [P, `github/docs`, `content/authentication/keeping-your-account-and-data-secure/about-authentication-to-github.md`, "GitHub's token formats"]: `ghp_` classic PAT, `github_pat_` fine-grained PAT, `gho_` OAuth access token, `ghu_` user access token for a GitHub App, `ghs_` installation access token for a GitHub App, `ghr_` refresh token for a GitHub App.
- `ghs_` matters most for this design. The workflow's own `github.token` and the app's token are installation tokens, and the plan's five shapes don't include it.
- Installation tokens are changing shape [P-r, GitHub changelog 2026-05-15, https://github.blog/changelog/2026-05-15-github-app-installation-tokens-per-request-override-header/]: "A stateless token is a ghs_-prefixed JWT." "It is longer (~520 characters) and contains two dots." "Our recommended regex to match both new and current format tokens is ghs_[A-Za-z0-9\.\-_]{36,}." "No hardcoded token length assumptions".
- claude-code-action's set, applied to comments before posting [P, `src/github/utils/sanitizer.ts`]:
  ```
  /ghp_[A-Za-z0-9]{36}\b/g          /gho_[A-Za-z0-9]{36}\b/g
  /ghu_[A-Za-z0-9]{36}\b/g          /ghs_[A-Za-z0-9]{36}\b/g
  /ghs_[A-Za-z0-9]{1,40}_eyJ[A-Za-z0-9_-]{10,2000}(?:\.[A-Za-z0-9_-]{1,4000}){0,2}/g
  /ghr_[A-Za-z0-9]{36}\b/g          /github_pat_[A-Za-z0-9_]{11,221}\b/g
  /sk-ant-[A-Za-z0-9_-]{20,}/g
  (?:AKIA|ASIA)[A-Z0-9]{16}\b       (with a leading boundary)
  /-----BEGIN (?:[A-Z0-9]+ ){0,3}PRIVATE KEY(?: BLOCK)?-----…-----END …-----/g   (plus one for a key cut short)
  /xox[abpsr]-[A-Za-z0-9-]{10,}/g
  /eyJ[A-Za-z0-9_-]{10,2000}\.eyJ[A-Za-z0-9_-]{10,4000}\.[A-Za-z0-9_-]{10,2000}\b/g
  ```
  Its comment on PEM blocks: "What is between the header and the footer has to be mostly base64, because text that only mentions them is no secret."
- gh-aw's set is in section 1.4. It adds Azure, Google, OpenAI, Linear and Grafana shapes, and it matches the exact value of every secret the workflow names.
- gitleaks rule ids for the same families [P, `config/gitleaks.toml`, 222 rules]: `github-pat`, `github-fine-grained-pat` (`github_pat_\w{82}`), `github-oauth`, `github-app-token` (`(?:ghu|ghs)_[0-9a-zA-Z]{36}`), `github-refresh-token`, `anthropic-api-key` (`\b(sk-ant-api03-[a-zA-Z0-9_\-]{93}AA)…`), `anthropic-admin-api-key` (`sk-ant-admin01-`), `aws-access-token` (`\b((?:A3T[A-Z0-9]|AKIA|ASIA|ABIA|ACCA)[A-Z2-7]{16})\b`), `private-key` (`(?i)-----BEGIN[ A-Z0-9_-]{0,100}PRIVATE KEY(?: BLOCK)?-----[\s\S-]{64,}?KEY(?: BLOCK)?-----`), `openai-api-key`, `jwt`, `slack-bot-token` and the other Slack rules, `npm-access-token`, `gcp-api-key`, `generic-api-key`.
- gitleaks' `github-app-token` rule still expects 36 characters, so it misses the stateless `ghs_` format.
- Both projects that scan model output redact and carry on. Neither refuses the whole list the way the plan does. The closest to refusing is gh-aw's detection in strict mode, where a `secret_leak` verdict means "safe outputs are not applied."
- Is five shapes in line with practice? It is thin. Both projects that do this carry all six GitHub prefixes, `ASIA` beside `AKIA`, and a general PEM header.
- A practical list, drawn only from the sources above:
  - `gh[pousr]_` followed by 36 or more of `[A-Za-z0-9._-]`, which covers `ghp_`, `gho_`, `ghu_`, `ghs_` (both formats) and `ghr_`;
  - `github_pat_` followed by `[A-Za-z0-9_]{11,}`;
  - `sk-ant-` followed by `[A-Za-z0-9_-]{20,}`, which covers `api03`, `admin01` and the OAuth token the plan uses;
  - `(AKIA|ASIA)[A-Z0-9]{16}`;
  - `-----BEGIN ` any words ` PRIVATE KEY`, with the OpenSSH and `BLOCK` forms;
  - a JWT (`eyJ….eyJ….…`), which also catches an Actions OIDC token;
  - `xox[abpsr]-`;
  - `sk-proj-` and `sk-` followed by 48 characters, if an OpenAI key could ever be in the repo under review;
  - the exact value of every secret and token the writing job holds. The plan compares the model token only.

## 6. Installing an agent CLI with a checksum

- Anthropic documents a signed manifest [P, `code.claude.com/docs/en/setup.md`, "Binary integrity and code signing"]: "Each release publishes a `manifest.json` containing SHA256 checksums for every platform binary. The manifest is signed with an Anthropic GPG key, so verifying the signature on the manifest transitively verifies every binary it lists."
- The steps [P]: `curl -fsSL https://downloads.claude.ai/keys/claude-code.asc | gpg --import`; the fingerprint `31DD DE24 DDFA B679 F42D  7BD2 BAA9 29FF 1A7E CACE`; `curl -fsSLO "$REPO/$VERSION/manifest.json"` and `manifest.json.sig` with `REPO=https://downloads.claude.ai/claude-code-releases`; `gpg --with-fingerprint --verify manifest.json.sig manifest.json`; then "Compare the SHA256 checksum of the binary with the value listed under `platforms.<platform>.checksum` in `manifest.json`."
- Linux has nothing else [P]: "**Linux**: binaries are not individually code-signed. If you download directly from the `claude-code-releases` bucket or use the native installer, verify integrity with the manifest signature above."
- "Manifest signatures are available for releases from `2.1.89` onward." [P]
- The plan's pin matches the manifest. `https://downloads.claude.ai/claude-code-releases/2.1.353/manifest.json` [P, fetched 2026-12-20] has version `2.1.353`, buildDate `2026-12-18T06:45:32Z` and, under `platforms.linux-x64`, checksum `6c8bbf41f69362e84ab62bfc261cd6d191de8c8c004fe4c4a93774e4c08df399` and size `324371120`. `manifest.json.sig` answers 200. I did not run `gpg --verify`.
- Release channels [P, `setup.md`]: "`stable` serves a version that is typically about one week old, skipping releases with major regressions, and `latest` serves every release as soon as it ships."
- Others:
  - gh-aw Copilot CLI: version, a pinned digest of `SHA256SUMS.txt`, a 3-day release age (section 1.8).
  - gh-aw Claude CLI: `npm install -g @anthropic-ai/claude-code@2.1.345`, with the npm release-age setting.
  - claude-code-action: a lockfile integrity hash for the SDK package; the base action pipes `install.sh` with a version.
  - codex-action: an npm version, empty by default.
  - run-gemini-cli: `'latest'` by default.
  - claude-code-security-review: unpinned.

## What this supports, contradicts or adds

- **Three jobs, with a key-holding job before the model.** Supported by gh-aw, whose `pre_activation` and `activation` jobs run before `agent`, and `activation` holds `issues: write` and `pull-requests: write`. Also by run-gemini-cli's `dispatch` → `review` → `fallthrough`. The plan's sentence "No source covers a third job" is out of date. No source puts a GitHub App key in the first job; gh-aw uses the workflow token there.
- **The first job decides whether a model is needed.** Supported by gh-aw ("Any failure sets `activated=false`, skipping downstream jobs and saving costs") and by run-gemini-cli's `dispatch`. Skipping an unchanged PR is supported by Anthropic's hosted Code Review ("Code review skipped — no new changes"). No source covers skipping for an owner sign-off.
- **The start job marks the check in progress.** Supported by pr-agent (`start_check_run`), reviewdog (`Status: new("in_progress")`), Anthropic's hosted Code Review ("Code review queued..." then "Code review in progress...") and, as a `pending` status, policy-bot and agent-approval-check. Not by gh-aw, which starts with a reaction and a comment and only ever writes a completed check. No source gives the plan's reason in words (an old pass on the same commit must not stand).
- **The last job always runs and writes the verdict.** Supported in part. gh-aw's `conclusion` has `always()` and reports failed, cancelled and timed-out runs, but it writes comments and issues, not a merge verdict, and it does not run when the agent was skipped. run-gemini-cli's `fallthrough` has `always() && !cancelled()`. The reason behind the plan's rule is supported by claude-code-action ("a required check that only runs the action passes without a review") and by Anthropic's docs ("GitHub counts both as passing for a required check"). pr-agent's `finish_check_run` and reviewdog's retry both exist so a started check is never left open. Contradicted by nobody.
- **The last job checks that the head hasn't moved.** Supported by gh-aw's `require-fresh-snapshot`, which compares the base SHA and the PR's open state as well, and by gh-aw `create-check-run` with `target: triggering` ("so the check run always references the most recent head even if the PR was force-pushed").
- **The text checks.** Schema, size limits and neutralised mentions: supported by gh-aw. Removing raw HTML: supported by gh-aw, which converts tags outside an allowlist and removes comments. Removing images: stricter than gh-aw, which keeps `img` and filters its `src`. The credential check: supported by gh-aw and claude-code-action, and the plan's five shapes are thinner than either (section 5). Refusing the whole list on a match: no source does that outside gh-aw's strict detection mode; both redact.
- **The caps.** A cap as such is supported: gh-aw 10 inline comments by default, pr-agent 6 findings, reviewdog 30 inline and 10 file comments. The numbers 20, 5 and 1,000 have no source. gh-aw's detector happens to cap its own reasons at 20 of 2,000 characters each. The plan's 20 is above gh-aw's and pr-agent's defaults and below reviewdog's.
- **The pinned CLI.** Supported, and stricter than every source for the Claude CLI. The pinned sha256 equals the signed manifest's value for `linux-x64`. Only gh-aw's Copilot install checks a digest at run time. The plan does not use the manifest signature, and its release is two days old against gh-aw's 3-day default.
- **The second, tool-less call that shapes findings.** No source has this. The nearest are gh-aw's detection call, which has three narrow tools, and claude-code-action's `classify_inline_comments` Haiku pass.
- **`cancel-in-progress: false`.** Mixed. gh-aw documents `true` for pull requests and compiles some reviewers with `queue: max` and no cancelling. run-gemini-cli uses `true`. gh-aw never cancels its writing jobs.

## Practices these projects use that the plan lacks

From the plan sections I read: Architecture, the calls, Review Focus, the text cases in Task 3, and Tasks 5, 6 and 9.

- **More credential shapes, and every held secret by value.** `ghs_` in both formats, `gho_`, `ghu_`, `ghr_`, `ASIA`, any PEM private key header, JWTs (gh-aw, claude-code-action, GitHub's changelog). gh-aw matches the exact value of every secret the workflow names; the plan compares `REVIEW_TOKEN_CHECK` only.
- **A domain allowlist for links.** gh-aw replaces a URL outside the allowlist with `(redacted)` and removes markdown link titles. The plan removes images and HTML and leaves links.
- **Unicode and control-character hardening before the other checks.** gh-aw normalises homoglyphs and strips ANSI and control characters first, so a shape can't be split by an invisible character. Its detector prompt names base64, hex and "Invisible Operator Fragmentation".
- **Bot triggers and references.** gh-aw wraps `fixes #123` and bot names in backticks, and neutralises a leading slash command.
- **The base SHA in the freshness check.** gh-aw compares head and base and stops if the PR closed. The plan re-reads the head.
- **A guard for two PRs on one commit.** agent-approval-check "withholds `success` while another open PR to a protected base shares the same head commit". A check run also attaches to a SHA.
- **The manifest signature and a release-age floor.** Anthropic documents `gpg --verify manifest.json.sig`; gh-aw refuses an engine release younger than 3 days.
- **A second model pass over the output for injection and leaks,** with a missing verdict counted as failure (gh-aw). The plan's second call shapes findings and isn't asked to judge them.
- **One automatic retry of an interrupted model run.** Anthropic's hosted review retries once; pr-agent has `num_retries` and `fallback_models`; gh-aw wraps the engine in `run_awf_with_startup_retries.sh`.
- **`queue: max` beside `cancel-in-progress: false`.** Without it, Actions keeps "Only the latest pending run" in a group (gh-aw `concurrency.md`). A gate rerun waiting behind a running review can be dropped by a later push event.
- **A timeout on the writing job.** gh-aw's `safe_outputs` has `timeout-minutes: 15`. The plan's outline sets one on `review: read` only.
- **The model credential behind a proxy.** gh-aw's agent gets "only a placeholder key"; codex-action runs a Responses API proxy and drops sudo. The earlier note has this under process isolation.

## Could not confirm

- `coderabbitai/ai-pr-reviewer`: `gh api repos/coderabbitai/ai-pr-reviewer` answered `{"message":"Not Found",…,"status":"404"}`. The repo is no longer under that name, and I did not read a fork.
- Sourcery's reviewer and Continue: not read. `sourcery-ai/sourcery` and `continuedev/continue` exist; I did not look for review workflow code in them.
- trufflehog's detectors and GitHub's push protection pattern list: not read. Section 5 rests on GitHub's prefix table, gitleaks, gh-aw and claude-code-action.
- gh-aw: I found no upper bound on `max` and did not read the whole 575 KB specification. I read compiled files and did not run a workflow, so run-time behaviour on cancel is from the YAML and the docs.
- gh-aw's concurrency doc says pull requests cancel outdated runs, and two of the compiled reviewers don't. I did not find which frontmatter setting makes the difference.
- claude-code-action: the call sites of `redactSecrets` come from a code search listing. I read the function, not each caller.
- The `gpg` check of `manifest.json.sig` for 2.1.353 was not run. I confirmed the signature file exists and the checksum matches the manifest.
- The GitHub changelog on stateless `ghs_` tokens is [P-r]. The first fetch redirected from `github.blog` to `blog.github.com`, and I followed it.
- codex-action and claude-code-action: neither documents what a required check shows when the model step fails in the two-job example. For codex-action I inferred "nothing is posted" from the YAML.

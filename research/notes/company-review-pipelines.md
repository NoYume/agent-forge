# How companies build review agents for agent-written PRs

Research agent report, 2026-12-15, saved as returned.

# How review agents for agent-written PRs are built (researched 2026-12-15)

**Provenance.** [P] = I read the primary source (pages come through a fetch tool that summarises, so quotes are as it returned them; GitHub files I read raw). [S] = search snippet or second-hand only.

## Corrections to the earlier pass
- The `/code-review` plugin no longer scores findings 0–100 with an 80 cut-off. It now runs one validation subagent per finding. [P]
- "Claude Approvals" is a real product the earlier pass missed. [P]
- OpenAI's "Auto-review" (Apr 30, 2026) reviews sandbox actions, not PRs. [P]

## Anthropic
- **Internal pipeline** (Oct 15, 2026, claude.dev/blog/solving-code-review-at-anthropic) [P]:
  - Order: pre-PR run of tests, build and lint plus a fresh-context subagent; then required CI, Claude review, security review and risk-based approval; then merge queue, flag and gradual release.
  - Verification: "a separate group votes on each finding, and it only gets posted if enough of them agree it's real". Agent counts and threshold are unpublished.
  - Labels: Important, Nit, Pre-existing.
  - Context: whole repo, "the PR's stated intent", CLAUDE.md, REVIEW.md.
  - Human rule: "A classifier reads the change and picks its risk tier. A second classifier asks whether this particular change needs another person even when its tier says it doesn't. Some paths always need a person, anything owners have listed as sensitive and any CI workflow file." Tiers need 0, 1 or 2 people. "Only trusted authors get the lighter paths."
  - Merge block: "A PR can't merge while any finding from the bug review or the security review is still open."
  - "An approval covers one specific commit."
- **Managed Code Review** (code.claude.com/docs/en/code-review, undated) [P]:
  - Stages are Find, Verify, Rank, Post. It works "without building or running your code".
  - Its check run ends neutral and never blocks. To gate on it, parse `<!-- bughunter-severity: {...} -->` from the check output.
  - REVIEW.md is read from the base branch and given to both finders and verifiers.
  - Re-reviews cover only what changed.
- **Claude Approvals** (code.claude.com/docs/en/approvals-policy, approvals-classifiers; public beta, Team/Enterprise only) [P]:
  - `.claude/approvals.yml` rules combine paths, facts (`pr/diff_lines`, `pr/files_changed`, `pr/authors`) and classifiers. Verdict is `{claude: approves|comments|blocks, seats: N}`; strictest wins.
  - Starter policy: `seats: 2`, overridden to `{ claude: approves, seats: 1 }` when `claude/code_review = pass`, meaning "no Important finding open".
  - Custom classifiers live in `.claude/classifiers/<name>/def.yml` (prompt plus ordinal `low|medium|high`). On error or no answer, the strict verdict stays.
  - `reuse: "claude/diff <= same_intent AND claude/code_review = pass"` keeps approvals after a push.
  - Policy, classifiers, REVIEW.md and CODEOWNERS are built-in protected files.
  - Warning: PR text "can try to steer the classifier's answer. On paths that matter, ask for a person in a rule that reads no classifier."
- **Ultrareview** (`/code-review ultra`) [P]: cloud sandbox, "every reported finding is independently reproduced and verified", $5–25, three free runs on Pro/Max.
- **`anthropics/claude-code-action/agent-approval-check`** [P, raw README]: requires N human approvals (default 2) on PRs with agent commits, via `/approve <head-sha>`. "This is the same gate Anthropic runs internally on every agent-authored PR."

## OpenAI
- **Reviewer** (Dec 1, 2025, openai.com/safety-alignment/scaling-code-verification) [P]: "repository access and code execution abilities"; it does not say tests are run. "Precision is more important for usability than recall."
- **Prompt** (`openai/codex`, `codex-rs/prompts/templates/review/rubric.md`) [P, raw]:
  - Eight flagging tests, including "one must identify the other parts of the code that are provably affected".
  - Priorities P0–P3, a `confidence_score` per finding, and `overall_correctness: "patch is correct" | "patch is incorrect"`.
  - GitHub shows "only P0 and P1". Rules go under `## Code Review Rules` in AGENTS.md.
- **Enforcement**: "tests, branch protections, and required approvals continue to provide hard enforcement" (developers.openai.com/blog/custom-code-review-rules-for-codex, reported as July 2026 [S]).
- **Internal practice** (Feb 11, 2026, openai.com/index/harness-engineering) [P]:
  - "Humans may review pull requests, but aren't required to."
  - "minimal blocking merge gates".
  - Execution sits with the author agent: app "bootable per git worktree", Chrome DevTools, LogQL.
  - The post says this "would be irresponsible in a low-throughput environment."

## Cursor
- **Bugbot** (Jan 15, 2026, cursor.com/blog/building-bugbot) [P]: v1 ran eight passes, majority voting and a validator model; it has been fully agentic since fall 2025. Running code to verify reports was still a plan on Feb 26, 2026 (cursor.com/blog/bugbot-autofix) [P].
- **Config** (docs now at docs.grok.com/build/agents-window/bugbot) [P]: `.cursor/config/bugbot.yaml` sets effort, `incremental` and `riskScore`. "Bugbot does not read the PR head version". Autofix allows "max 3 attempts per PR". There is no auto-approve.
- **Risk template** (cursor.com/workflows/autonomous-agents/assign-pr-reviewers) [P]:
  - Five levels. Very Low and Low are approved; Medium and above get up to two reviewers picked by `git blame`.
  - Risk comes from the diff, not the description.
  - It never approves when CODEOWNERS applies, and it removes approval if risk rises after a push.
  - Internal use is not stated.

## Others
- **Vercel** (Apr 6, 2026; page returned 404 to me) [S]: a Gemini classifier reads diff, title and description and outputs LOW or HIGH. "Two hard rules bypass the LLM: PRs with 100+ changed files are always HIGH, and CODEOWNERS-protected paths always require human review." 58% merge with no human; 0.2% of LOW PRs reverted.
- **Rootly** (May 20 and Nov 17, 2026, rootly.com/blog) [P]:
  - Risk question: "If this change has a bug, what user-facing behavior breaks?" A rollback plan is a required PR field.
  - Proposed auto-approve rule (not yet enabled): `risk:low`, "a review score of 5 on the current head commit", and no sensitive paths (migrations, auth, billing, CI/deploy config, dependencies).
  - "Everything outside the rule, including a truncated diff, failed review or incomplete result, would wait for a human."
- **Vanta** (Dec 10, 2026, vanta.com/resources/using-ai-to-approve-code-changes-at-vanta) [P]: a deterministic harness where LLM classifiers map every diff line. "if every single line is mapped to a low-risk change, the harness moves to approve the PR". 20–30% approved; reverts under 0.2%.
- **Cloudflare** (Apr 20, 2026, blog.cloudflare.com/ai-code-review) [P]:
  - A coordinator plus up to seven specialists on OpenCode.
  - Lines, files and sensitive paths choose review depth, not human need.
  - The verdict `significant_concerns` blocks; a "break glass" comment overrides (0.6% of MRs).
  - $1.19 per review.
- **Linear** (2026, linear.app/data/code-review) [P]: agent review first, then the author "can self-approve and merge if they're confident". A second human is "mandatory" for auth, infrastructure and deploy config. 53% of October PRs had only the author as reviewer.
- **Meta RADAR** (arXiv 2605.30208, Jun 12, 2026) [P]: eligibility gates, then a Diff Risk Score percentile, then LLM review needing "at least 8 out of 10", then deterministic validation. 331,720 diffs landed.
- **Intercom** (Apr 21, 2026) [P]: sub-agents check description quality, diff against intent, safety and correctness. It "won't approve large PRs". 19.2% auto-approved.
- **Stripe** (Feb 19, 2026) [P]: always human-reviewed; at most two CI rounds.
- **Greptile** (docs) [P]: approves only on "a clean 5/5", with a risk cap and `excludePaths`; a push dismisses the approval. TREX runs a sandboxed agent per suspected issue.
- **Sentry** (Dec 18, 2025) [P]: at most three hypotheses, one verifier each, and it drops findings similar to past downvotes.

## Open-source files to copy
- `anthropics/claude-plugins-official`: `plugins/code-review/commands/code-review.md` [P, raw]; `plugins/pr-review-toolkit/agents/*.md` (listed only).
- `openai/codex`: `codex-rs/prompts/templates/review/rubric.md` and `codex-rs/skills/src/assets/samples/review-agent/SKILL.md` [P, raw].
- `anthropics/claude-code-action`: `agent-approval-check/agent_approval_check.py` (README read, script not).
- `anthropics/claude-code-security-review`: `claudecode/findings_filter.py` (outline read: hard exclusions, then an LLM keep-or-drop with confidence) and `prompts.py` (listed only).
- `qodo-ai/pr-agent`: `pr_agent/settings/pr_reviewer_prompts.toml` (listed only).
- `vercel-labs/openreview` (exists, not read).

## Cross-cutting answers
**What they do that a single-pass diff reader doesn't**
- Check each finding in a separate step before posting (Anthropic, the plugin, Sentry, Bugbot v1, Cloudflare).
- Let the reviewer explore the repo with tools.
- Feed it the PR's intent.
- Re-review incrementally without repeating findings.
- Keep the risk classifier separate from the bug finder.

Running code in the reviewer is rare: only Ultrareview, Greptile TREX and, loosely, OpenAI. Most put execution on the author side before the PR.

**Rules used instead of size**
- Sensitive-path lists enforced outside the LLM (CODEOWNERS, CI, auth, billing, migrations, deploy config, dependencies).
- A blast-radius classifier.
- A clean review on the current head commit.
- Failing closed when the classifier errors.
- Author trust.

**Author already reviewed in chat**
- Nobody reads the chat; they count identity.
- Anthropic's blog and Approvals docs let the directing human fill one seat ("the author alone can meet `seats: 1`").
- Linear lets authors self-approve.
- OpenAI requires no human.
- No agent approval ever fills a human seat.

**Where they disagree**
- Size: Rootly and Anthropic drop it. Vercel keeps a 100-file rule and Intercom refuses large PRs.
- Agent authorship: Anthropic's blog says "The change sets the tier, not the author", but its own action demands extra human approvals on agent PRs.
- Bias: Cloudflare leans "explicitly toward approval"; Vercel prefers false HIGHs.
- Structure: Cursor is fully agentic; Vanta is deterministic.
- Findings: Anthropic blocks merge on open findings; OpenAI keeps gates minimal.

## Could not confirm
- Anthropic's finder and verifier counts, vote threshold and classifier prompts.
- How the blog's "director counts as a reviewer" squares with the action's default of two human approvals.
- The Claude Ship launch date (Nov 23, 2026 is from a snippet).
- Whether OpenAI's reviewer runs tests, and whether "every PR is automatically reviewed" internally [S].
- Whether Bugbot now executes code, and who operates it.
- Vercel's details beyond snippets.
- Anything concrete from Amp, Factory, Graphite, Ramp or Shopify.
- Sentry docs reportedly retire Seer Code Review on Dec 8, 2026 [S].

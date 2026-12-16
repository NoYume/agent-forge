# Paid review tools against a custom reviewer

Research agent report, 2026-12-15, saved as returned.

I have the research done. All sources were fetched on 2026-12-15, and each item carries the date its source gives. Vendor numbers are vendor-reported unless I say otherwise.

## (A) What each tool does beyond reading the diff

| Tool | Beyond diff-reading | Price for a solo dev | Source |
|---|---|---|---|
| **CodeRabbit** | Each review runs in a sandbox on a full repo clone, with "50+ static analyzers, linters and SAST tools". Separate agents for review and verification run in parallel. "Learnings" memory built from feedback, PRs and guidelines. `@coderabbitai review` "Triggers an incremental review of new changes only". One-click fixes, and auto-fix PRs billed per use. A per-review code graph appears only in a changelog and search snippet (unverified on primary docs). | Free reviews on public repos; the limits live on a plans page I didn't read. Otherwise 1 Carrot ($1) per review up to 25 files, or 3 Carrots for Advanced. Seats are $24/$72 a month billed annually. Free CLI with "limited reviews". | coderabbit.ai/pricing, docs.coderabbit.ai/overview/architecture, docs.coderabbit.ai/faq |
| **Greptile** | Builds "a complete graph of your codebase". Learns from 👍/👎 reactions and replies. "Fix with your Agent" button. Since June 2026, TREX "writes and runs targeted tests in a sandbox"; at GA (Oct 16, 2026) it also starts the app and clicks through the affected flows. | Starter is free: 1 developer, 50 credits a month. Pro is $1 per credit; a review costs 1, 3 or 10 credits and a TREX run 3. Free for non-commercial OSI-licensed projects if you apply. | greptile.com/pricing, /docs, /docs/changelog |
| **Cursor Bugbot** | `.cursor/BUGBOT.md` rules, nested per directory, 100k character cap. Learned rules come from reactions, replies and human comments, and the `@cursor remember` command adds rules directly. Reviews only changes since the last review by default. Autofix starts a cloud agent. In Jan 2026 it ran "eight parallel passes with randomized diff order", "majority voting" and a "validator model", then moved to a fully agentic design. | Usage-based, "average review costs $1.00–$1.50". No free tier listed. | cursor.com/bugbot, cursor.com/blog/building-bugbot (Jan 15, 2026), cursor.com/blog/bugbot-learning (Apr 8, 2026) |
| **Graphite Agent** (Diamond was renamed Oct 2025) | The pricing page lists "AI review customization (automation, filters, rules)" and "Suggested fixes + CI summaries". It says nothing about repo indexing or learning (unverified). | Hobby is free with "Limited AI Reviews". Starter $20, Team $40/user/month annual (unlimited reviews). | graphite.com/pricing |
| **Qodo** (hosted) / **PR-Agent** (OSS) | Qodo: "Context Engine" (codebase and PR history), rules that it says learn from PR history, "Extended multi-agent review" for risky PRs. PR-Agent: MIT-licensed, one LLM call per `/review`, compresses large PRs; now "community-maintained legacy", donated by Qodo. | Qodo: no permanent free tier, $30/mo for "~19 PR reviews", and an OSS program you apply for. PR-Agent: free, you pay for model tokens. | qodo.ai/pricing, github.com/qodo-ai/pr-agent |
| **Anthropic Code Review** (managed) | Several agents search "the diff and the surrounding code" in parallel. A verify step "filters out false positives", then findings are deduplicated and ranked by severity. Rules come from `REVIEW.md` and `CLAUDE.md` on the base branch. Quick, Standard and Deep levels. It does not build or run your code. | Team or Enterprise plan only, billed by tokens. "Generally average $15–25" per review (blog, Mar 9, 2026). | code.claude.com/docs/en/code-review, /code-review-costs, claude.com/blog/code-review |
| **`/code-review` plugin** (OSS) | 4 parallel agents: 2 check CLAUDE.md compliance, 1 looks for bugs, 1 reads git blame and history. Then one scorer per finding rates it 0–100, and anything below 80 is dropped. | Free on any plan; you pay for tokens. | github.com/anthropics/claude-plugins-official/tree/main/plugins/code-review (it moved out of anthropics/claude-code, where the old path now returns 404) |
| **Codex cloud review** | Rules from `AGENTS.md` under "## Code Review Rules". Flags "only P0 and P1 issues". Can run automatically or on `@codex review`. The docs don't say whether it runs tests or reviews incrementally. | Included from Plus ($20/mo); the API-key option excludes it. Cost per review isn't published (unverified). | learn.chatgpt.com/docs/third-party/github.md, learn.chatgpt.com/docs/pricing |

A side note: `cursor.com/docs/bugbot` now redirects to `docs.grok.com`, which mixes "Grok Build" and Cursor branding. I couldn't verify who owns Bugbot now.

## (B) Benchmarks and their caveats

- **Greptile's benchmark (run July 2025):** 50 real bugs re-introduced into 5 OSS repos, all tools on default settings. Catch rates: Greptile 82%, Bugbot 58%, Copilot 52%, CodeRabbit 44%, Graphite 6%. Caveats: the vendor ran it, the scorer isn't named, false positives "did not affect the catch rate", and its "MEDIUM + LOW" table doesn't match its own per-severity numbers. (greptile.com/benchmarks)
- **Cursor's resolution rates (Apr 8, 2026):** Bugbot 78.13% (50,310 PRs), Greptile 63.49%, CodeRabbit 48.96%, Copilot 46.69%, Codex 45.07%, Gemini 30.93%. An LLM judge decided whether each comment was addressed by merge time, on public repos only. Caveats: the vendor ran it, the judge isn't validated and there are no confidence intervals. The metric also rewards bots that post fewer, safer comments. Internally, Bugbot went from 52% to over 70% while bugs flagged per run went from 0.4 to 0.7. (cursor blog)
- **Martian Code Review Bench (2026):** the most independent one. Martian doesn't sell a reviewer. Offline: 50 PRs and 173 "golden comments", judged by three LLMs. Online: bot comments matched to the fixes developers later made. Its own README lists leakage risk ("tools may have seen these PRs during training") and judge variance. Several vendors claim "#1", and which one is #1 depends on the date and on F1 vs F2 (vendor blogs, unverified). It reuses the same 5 repos as Greptile's benchmark. (github.com/withmartian/code-review-benchmark)
- **GitHub ReviewBench (Oct 5, 2026):** 219 PRs from 187 repos in 19 languages. Ground truth combines human reviews, follow-up commits, static tools and several LLMs, with Claude Sonnet 5 as the grader and 96.6% agreement on re-labeling. Caveat: GitHub runs it and Copilot leads (40.1% grounded F1, per The New Stack, unverified). (blog.github.com)
- **Academic:**
  - SWR-Bench (arXiv 2509.01494, v2 June 2026): 1,000 verified PRs. Tools "underperform", and aggregating several reviews raises F1 "by up to 43.67%".
  - c-CRAB (arXiv 2603.23448): turns review comments into executable tests. The agents tested solve about 40% (search snippet only, unverified).
  - AACR-Bench (arXiv 2601.19494): repo-level context with expert annotation.
  - Common weaknesses across all of these: small sets, LLM judges, ground truth that misses real bugs nobody commented on, and training leakage.

## (C) A recipe for a personal reviewer eval set

1. **Seeded bugs (recall).** Take 20–30 merged PRs from your repos and inject one bug into each, in mutation-testing style: off-by-one, a dropped null or NaN check, a swapped argument, a missing `await`, an auth check removed. Greptile's method is the model here: go back to a real bug-introducing commit and re-open it as a PR.
2. **Replays (realistic recall).** Collect commits that a later commit reverted or hotfixed. Re-open the original change as a PR; the bug is the answer key.
3. **Known-clean PRs (false positives).** Add 15–20 PRs that shipped and stayed clean. Every Blocking finding on one counts as a false positive. Anthropic: "One-sided evals create one-sided optimization."
4. **Size.** "20-50 simple tasks drawn from real failures is a great start" (Anthropic, Jan 9, 2026).
5. **Metrics.**
   - Recall: seeded bugs caught on the right line with the impact stated (Greptile's rule).
   - Precision: true findings divided by all findings.
   - False-positive rate on clean PRs.
   - Run each case 3 times and report pass^k, since a reviewer should be consistent.
   - In production, track addressed rate. Greptile defines it as comments "addressed — by follow-up code changes or positive feedback"; Cursor's equivalent is resolution rate. Also track rounds-to-merge.
6. **Grading.** Use deterministic checks (file and line match) where you can and an LLM judge for "same issue?". Give the judge an "Unknown" option and calibrate it on about 20 cases you label yourself. Read the transcripts.

Sources: anthropic.com/engineering/demystifying-evals-for-ai-agents, greptile.com/docs/analytics, cursor.com/blog/building-bugbot.

## (D) Cross-model review and Actions for other models

- **Evidence:** the only data is one preprint from a single organization (Stone, Zenodo 20519585, June 3, 2026). 154 confirmed defects, 8 models from 5 providers. No model exceeded about 64% recall; 56.5% of defects were found by exactly one model; adding a second provider raised coverage from 33.6% to 57.1%. Its caveat: the panel also got bigger, so this doesn't separate a different model family from simply having more reviewers. SWR-Bench's +43.67% from aggregating reviews points the same way. Everything else I found was anecdote. No controlled study holds the number of reviews constant.
- **Actions:**
  - `openai/codex-action` runs the Codex CLI in a workflow. It has `prompt`, `model`, `permission-profile`/`sandbox` and `safety-strategy` inputs (default `drop-sudo`, which removes sudo before Codex runs). Its PR-review example posts `final_message` as a PR comment. (github.com/openai/codex-action)
  - `google-github-actions/run-gemini-cli` reviews PRs when they open or on `@gemini-cli /review`. One Medium post says it was shut down in July 2026, but the repo shows no notice (unverified).

## Bottom line

1. What you pay for is mostly harness work, not the model: repo context (a code graph or exploration), a verify step that throws out false positives (voting or confidence scores), learning from feedback, incremental re-review, bundled linters, and now running tests in a sandbox (Greptile TREX).
2. Most of that you can build cheaply. claude-code-action already has the repo checked out, so add the plugin's pattern (parallel finders, score each finding, drop anything under 80), a REVIEW.md, and incremental runs.
3. Add `openai/codex-action` as a second reviewer from a different model family. It's the cheapest coverage gain the evidence supports, though that evidence is thin.
4. For free extras, use CodeRabbit on public repos and Greptile Starter (50 credits a month). Anthropic's managed Code Review needs a Team plan at $15–25 a review, which is too much for a solo developer.
5. Before you change anything, build the 30–50 case eval set from (C), then judge every reviewer on recall and false-positive rate on your own code. Vendor benchmarks are all self-scored or small.

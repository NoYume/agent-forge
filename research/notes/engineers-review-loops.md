# Review loops of named engineers, and pstack as implemented

Research agent report, 2026-12-15, saved as returned.

# Agent-first review loops: pstack as implemented, and what the same people say in public

**How to read the source tags.** "read" means I opened the page or post this session. Blog quotes came through a fetch tool that summarises, so treat their wording as relayed. Only the X posts and the Cherny and Huntley quotes were pulled as raw text. Lauren Tan's talk card lists her as "SpaceXSI" on the "Grok Bot team", not Cursor.

## Part 1: pstack loop (v0.15.51)

Base path: `/Users/daniel/.claude/plugins/cache/cursor-plugins/pstack/0.15.51/` (called `P` below).

1. **Finish condition first.** The prompt states runnable checks; "A confident reply without evidence is a warning sign." (`P/docs/guide/06-verify-and-ship.md`)
2. **Build.** For bugs, reproduce first and "Stage the commits so the failing repro lands before the fix in git history." Verify on the same surface: "'Inconclusive' or wrong-surface is not a pass." (`P/skills/poteto-mode/playbooks/bug-fix.md`, `feature.md`)
3. **Clean.** Run `/deslop`, then `/no-comments` by a reviewer that didn't write the code. (`P/docs/guide/05-build-and-clean.md`)
4. **Open the PR ready, not draft.** The body is under 40 lines: `Why`, `What changed`, `Scope`, `Tradeoffs`, `Blast Radius`, `Verification`. Long evidence goes in a linked file or comment. (`playbooks/opening-a-pr.md`, `P/skills/poteto-mode/worker.md`)
5. **Babysit.** Order is conflicts, threads, CI. Bot comments are classed `fix`, `dismiss` (with a concrete disproof) or `ask`. "Babysitting never authorizes merging." (`playbooks/babysit.md`, `P/skills/poteto-mode/references/bugbot-triage.md`)
6. **Ship.** One verifier per PR "runs the change the way a user would... parent against head, and posts `PASS`, `PASS+NOTES`, or `FAIL`". (`playbooks/shipping.md`)
   - "Only a verdict from an agent that did not write the code counts... Green CI and an approving bot review are not verdicts, because neither runs the change as a user would."
   - A verdict covers a patch, checked with `git patch-id` after rebases. `--auto` is armed only when the verdict covers the current head.
7. **Autopilot.** A verifier swarm runs once at the code-ready head, and a single verifier after a rebase or minor fix. (`playbooks/autopilot-full.md`)
   - "Only a bug a user would hit, a failed gate, or a wrong shipped doc blocks, and everything else goes in a follow-up."
   - Loosening a gate needs a verifier's proof plus a fresh countersign. "A disabled or soft-failed check always comes out".
8. **After merge.**
   - `/correct` fixes a mistake class once it "has happened twice", trying architecture, then types, then a lint "whose error names the file, type, or function to use instead", then a test, with docs last. "Prove each new check fails on a real past mistake." (`P/skills/correct/SKILL.md`)
   - `/maintain-verification-skill` runs daily.

**Evidence a change must carry.** A failing-then-passing repro pasted verbatim, a video or screenshots, a trace, or a read-back value. Unattended runs add a TSV decision log, audited against the transcript and reviewed by "another vendor's model". (`P/skills/show-me-your-work/SKILL.md`)

**Review kept and dropped.** `/interrogate` keeps only findings where "a run proves it". Its brief says: "Leave out anything you did not run. That covers style, naming, structure, and risks that need a future change to matter." (`P/skills/interrogate/SKILL.md`)

**Ranked above review.**
- A generated verify skill that drives the real app.
- TLA+ or another verifier for one property, shown "failing on a broken variant".
- `/blast-radius`, which proves "the one fact it's safe because of" by running code.
- Behaviour tests that fail when the behaviour breaks.

**When a human is asked.**
- "Always pause for irreversible writes: force-push to shared branches, deploys, data deletion, customer messages." (`P/skills/poteto-mode/SKILL.md`)
- Product or preference calls "no experiment can settle", or "a real dead end". (`playbooks/autonomous-run.md`)
- Bot findings on "Security, privacy, auth, billing, data retention... High-severity... Migration, schema, idempotency, concurrency". (`bugbot-triage.md`)
- Lint exceptions, which need "a human's approval". (`correct/SKILL.md`)
- Approvals the forge enforces are never bypassed.

**Eval of its own rules.** `/no-prose` pre-registers a prune rule, then runs 3 replicates across 3 conditions with blinded grading and "a separate judge model from another vendor". (`P/skills/no-prose/SKILL.md`, `playbooks/eval.md`)

## Part 2: public statements

**Lauren Tan** (X posts read)
- Nov 3, 2026: "i now consider adversarial reviews mostly a waste of tokens. far better to use those tokens on empirical combined with formal verification... agents tend to just get lost in the nitpicks and yagnis" (https://x.com/poteto/status/2117437607940681849)
- Dec 7, 2026: seven layers, ending "Rules, skills, prompts, and code review, only for things no tool above can decide"; rules and skills "need to be eval-ed". Testing is "Integration, and end-to-end tests (less unit tests)". (https://x.com/poteto/status/2130046873268334977)
- Aug 27, 2026: "i have agents constantly look through all the commits... then i add those as lint rules and fix existing cases... you can basically auto merge all your PRs" (https://x.com/poteto/status/2093108757299638301)
- Dec 12, 2026: "turn every scuffed bug into a permanent property test"; "save every crash as a replay seed" (https://x.com/poteto/status/2131783153215766591)
- Dec 14, 2026, an unsigned guide she reposted (read): on finding a pattern, "write a lint rule for it and run the rule across the codebase", have agents clear the violations, then "enforce the rule in CI". It also says to ablate rules and to bring evidence such as a video or trace instead of a long diff. (https://grok.com/news/reinvent-the-sdlc-around-superintelligence)

**Anthropic Claude Code team**
- Oct 15, 2026 post, verified (read): "An agent's approval never counts as a person's"; low tier needs "None required once automated review and security checks are green"; "any CI workflow file" always needs a person. (https://claude.dev/blog/solving-code-review-at-anthropic/)
- The same post describes how they evaluate the reviewer: it "runs against that set daily" (past incident PRs), they count false reports on known-clean PRs, and "We A/B tested those filters". It doesn't say whether the reviewer runs code.
- Cat Wu, Jul 21, 2026 (read): "there is always a code owner and they do manually review all the changes"; "for the changes at the outer layers, we actually have Claude code review fully review those"; missed PRs go "to an eval set". (https://simonwillison.net/2026/Jul/21/cat-and-thariq/)
- Thariq Shihipar, same source: "any time anything fails we have a test"; "Claude can control Claude Code and test it."
- Boris Cherny, Sep 11, 2026 (exact text from Simon Willison's blog; the X original was not read): "lots of lint rules, lots of tests, Claude-driven end to end tests, Claude-powered fuzzers running daily, automated code reviews and security reviews, automated code refactoring". (https://simonwillison.net/2026/Sep/11/boris-cherny/)

**OpenAI, Ryan Lopopolo**, Feb 11, 2026 (read; I found nothing newer from the Codex team)
- "iterate in a loop until all agent reviewers are satisfied"; "Humans may review pull requests, but aren't required to."
- Lint "error messages... inject remediation instructions into agent context".
- "background Codex tasks that scan for deviations, update quality grades" and open refactor PRs "reviewed in under a minute and automerged".
- Agents "Record a video demonstrating the failure" and a second for the fix.
- https://openai.com/index/harness-engineering/

**Jesse Vincent, Superpowers release notes** (read, first 100k characters)
- v6.0.0, Jun 16, 2026: "Reviewers are read-only and skeptical of rationales."; "The controller can't tell a reviewer what to ignore."; "Reviewers back each answer with a file and line"; the run ends with a whole-branch review "on the most capable model".
- v6.4.1, Sep 18, 2026: "You review the saved plan before anything runs."
- v6.3.0: "only destructive or irreversible actions still stop for a human."
- v6.4.2: plans "executed 9/9 against planted-defect probes".
- https://raw.githubusercontent.com/obra/superpowers/main/RELEASE-NOTES.md
- Oct 5, 2026 post (read): a PR merged without review because "main has no branch protection". (https://blog.fsck.com/2026/10/05/today-at-work/)

**Peter Steinberger, OpenClaw docs** (read, undated)
- "A positive ClawSweeper result is supporting evidence, not maintainer approval."
- "Repair and automerge commands are retired."
- "The initial automatic review runs once."
- Evidence: "focused test output, CI results, screenshots".
- https://docs.openclaw.ai/reference/pull-request-review-flow.md

**Simon Willison** (read)
- Aug 22, 2026: "Eyeballing every line of code has never been the most effective way to validate a change". (https://simonwillison.net/2026/Aug/22/more-than-just-code-review/)
- Nov 9, 2026: he writes a short human opener and collapses the agent's PR description under `<details>`. (https://simonwillison.net/2026/Nov/9/details-summary/)
- Oct 16, 2026: "it's not remotely feasible to review the code that was produced here... I'm not entirely sure what to do with this." (https://simonwillison.net/2026/Oct/16/sqlite-sparql-rust/)
- I found no LLM reviewer in his documented setup.

**Geoffrey Huntley**
- Oct 13, 2026 (exact text from Simon Willison's blog; the original is paywalled): "I write a pre-commit hook that checks the git diff... fail the commit, inject a prompt telling the agent to use the diagnostics library." (https://simonwillison.net/2026/Oct/13/geoffrey-huntley/)
- Jun 18, 2026 podcast page (read): "Code review is not a binary thing." Billing and schema changes get review; marketing copy doesn't. (https://aviator.co/podcast/geoffrey-huntley-drak-factory)

**Dex Horthy** (second-hand)
- Sep 10, 2026 write-up: an unsupervised factory ran three to four months and the 30,000–40,000-line codebase was archived. "Each slop pattern in your codebase increases the chance that more code is also going to be sloppy." (https://aaif.io/md/blog/dex-still-thinks-long-running-coding-agents-stink)
- His AI Engineer talk page summary says humans review product, architecture, program design and the plan, and still read the code. (https://ai.engineer/talks/harness-engineering-is-not-enough-why-software-factories-fail)

**Cloudflare, Ryan Skidmore**, Apr 20, 2026 (read)
- "up to seven specialised reviewers" plus a coordinator that drops "Speculative issues, nitpicks, false positives".
- Only "significant_concerns" blocks a merge.
- A human "break glass" comment forces approval: 288 uses, 0.6% of merge requests.
- Median cost is $0.98 per review. Reviewers read and grep; the post doesn't say they execute code.
- https://blog.cloudflare.com/ai-code-review

## Patterns at least three of them share

1. **Proof before the PR.** The agent runs the change and attaches the output (pstack, Anthropic, OpenAI, OpenClaw).
2. **Repeat findings become lints, hooks or tests** whose error text tells the agent the fix (Tan, OpenAI, Huntley, Cherny).
3. **Path or risk decides when a human looks**, not size or author (Anthropic tiers, Cat Wu's code owners, Huntley, pstack's ask list).
4. **A bot's approval is never the human's** (Anthropic, OpenClaw, pstack).
5. **The reviewer is not the author**: fresh context or another vendor (pstack, Anthropic, Superpowers).
6. **Nits are dropped and precision is favoured** (Anthropic, Cloudflare, pstack).
7. **The review setup is tested against known cases** (Anthropic's incident set, Superpowers' planted defects, pstack's ablation).
8. **Background agents scan and clean merged code** (Tan, OpenAI, Cherny).

## Where they disagree

- **LLM diff review.** Tan calls it "mostly a waste of tokens". Anthropic, OpenAI, Cloudflare and Superpowers build on it.
- **Does the reviewer run code?** pstack requires a run. Superpowers reviewers are read-only and cite file and line.
- **Reading code.** Horthy says humans still must. OpenAI says they "aren't required to".
- **Auto-merge.** OpenClaw retired it. OpenAI keeps "minimal blocking merge gates". Anthropic allows zero-human low-tier merges but says "We don't yet have circuit breakers".
- **Unit tests.** Tan wants fewer. Superpowers enforces test-first.

## Could not confirm

- **X.** After one timeline, seven threads and two searches, X search returned "HTTP 429: SearchTimeline fetch failed — rate-limited by Twitter (session quota)" and the channel paused for about an hour. Generic link reads had already failed with "HTTP 401: Unauthorized"; the thread reader worked. So I read no X posts from Cherny, Cat Wu, Thariq, Steinberger, Hashimoto, Ronacher or the Codex team.
- **Tan's Aug 29 Bugbot quote.** Not re-read; it rests on the earlier pass.
- **"11,000 pull requests in one month, with a revert rate around 0.5%".** Seen only on the talk's link card; YouTube subtitles returned HTTP 429. A third-party transcript has "there were about 20 PRs landed, and I just reviewed them on main".
- **Hashimoto and Ronacher.** Neither blog had a second-half-2026 post on review.
- **Kent Beck.** Nothing newer than Dec 26, 2025 (trying CodeRabbit); his posts are paywalled.
- **Matt Pocock.** Search snippets only; his pages returned 404.
- **swyx.** Nothing concrete found.

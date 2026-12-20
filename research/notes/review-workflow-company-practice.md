# Review workflow: what company write-ups say on nine points of plan 3

Research agent report, 2026-12-20, saved as returned. It re-read the published engineering write-ups for what they say on nine points of plan 3 of the reviewer project (`docs/superpowers/plans/2026-12-20-review-workflow.md`).

## Source tags and sources

- **[P]** I read the primary text raw (fetched with `curl`, converted to text locally, quotes copied from that text).
- **[P-r]** primary page, wording relayed by a fetch tool. No item in this note needed it.
- **[S]** second-hand: another site's summary, or a search snippet.

"Silent" means the post says nothing on the question. Every page was read on 2026-12-20. Each source has a short ID used in the bullets.

Anthropic
- **A1** "How the Claude Code team does code review", 2026-10-15, https://claude.dev/blog/solving-code-review-at-anthropic/ [P]
- **A2** "Our PRs doubled every 45 days", 2026-12-08, https://claude.dev/blog/our-prs-doubled-every-45-days/ [P]
- **A3** "How Anthropic secures its AI-native software development lifecycle", 2026-07-21, https://claude.com/blog/how-anthropic-secures-its-ai-native-software-development-lifecycle [P]
- **A4** "How the Claude Code team thinks about verification", 2026-11-16, https://claude.dev/blog/how-the-claude-code-team-thinks-about-verification/ [P]
- **A5** "A practical guide to shipping with Claude Code", 2026-11-24, https://claude.dev/blog/the-work-after-you-open-a-pr/ [P]
- **A6** "Introducing Claude Ship", 2026-11-23, https://claude.com/blog/introducing-claude-ship [P]
- **A7** "Rethinking Claude Code best practices", 2026-12-16, https://claude.dev/blog/rethinking-claude-code-best-practices/ [P]
- **A8** "The path to an AI-native SDLC", 2026-12-17, https://claude.com/resources/articles/the-path-to-an-ai-native-sdlc-where-and-how-to-start [P]
- **AD** Claude Code docs, undated, raw markdown at `https://code.claude.com/docs/en/<page>.md` for the pages `code-review`, `code-review-pull-requests`, `code-review-troubleshooting`, `code-review-customize`, `approvals-pull-requests`, `approvals-setup`, `approvals-troubleshooting` [P]

Other first-tier teams
- **CF** Cloudflare, "Orchestrating AI Code Review at scale", 2026-04-20, https://blog.cloudflare.com/ai-code-review [P]
- **C1** Cursor, "Building a better Bugbot", 2026-01-15, https://cursor.com/blog/building-bugbot [P]
- **C2** Cursor, "Closing the code review loop with Bugbot Autofix", 2026-02-26, https://cursor.com/blog/bugbot-autofix [P]
- **C3** Cursor, "Bugbot now self-improves with learned rules", 2026-04-08, https://cursor.com/blog/bugbot-learning [P]
- **C4** Cursor, "Bugbot is now over 3x faster, 22% cheaper, and finds 10% more bugs", 2026-06-10, https://cursor.com/blog/bugbot-updates-june-2026 [P]
- **C5** Cursor, "Bots for the last mile: Rollouts, Security Review", 2026-09-23, https://cursor.com/blog/rollouts-and-security-reviewer [P]
- **S1, S2** Stripe, "Minions" part 1, 2026-02-09, https://stripe.dev/blog/minions-stripes-one-shot-end-to-end-coding-agents, and part 2, 2026-02-19, same URL with `-part-2` [P]
- **V1** Vercel, "58% of PRs in our largest monorepo merge without human review", 2026-04-06, https://web.archive.org/web/20260407105633/https://vercel.com/blog/58-percent-of-prs-in-our-largest-monorepo-merge-without-human-review [P, archive.org copy; the live URL returns HTTP 404]
- **V2** Vercel Agent Code Review docs, last updated 2026-12-15, https://vercel.com/docs/agent/pr-review.md [P]
- **O1** OpenAI, "A Practical Approach to Verifying Code at Scale", 2025-12-01, https://openai.com/safety-alignment/scaling-code-verification/ [P]
- **O2** OpenAI, "Harness engineering", 2026-02-11 (date from the earlier notes, not re-read from the page), https://openai.com/index/harness-engineering/ [P]
- **O3** OpenAI, "Custom Code Review rules for Codex", 2026-07-20, https://developers.openai.com/blog/custom-code-review-rules-for-codex [P]
- **O4** OpenAI, "Building security review into your SDLC with Codex Security", 2026-11-23, https://developers.openai.com/blog/building-security-review-into-your-sdlc-with-codex-security [P]
- **U1** Uber, "uReview", 2025-08-12, https://www.uber.com/blog/ureview/ [P]
- **M1** Meta, RADAR paper, arXiv 2605.30208v2, 2026-06-12, https://arxiv.org/html/2605.30208 [P]
- **AT1** Atlassian, Rovo Dev code reviewer paper, arXiv 2601.01129v2, 2026-01-20, https://arxiv.org/html/2601.01129 [P]
- **AT2** Atlassian, "How Atlassian cut PR cycle time by 45% with AI code reviews", 2026-01-29, https://www.atlassian.com/blog/rovo/how-we-cut-pr-cycle-time-with-ai-code-reviews [P]
- **G1** Google, AutoCommenter paper, arXiv 2405.13565, May 2024, https://arxiv.org/html/2405.13565 [P]
- **G2** Google, "Resolving code review comments with ML", 2023-05-23, https://research.google/blog/resolving-code-review-comments-with-ml/ [P]
- **GH1** GitHub, "60 million Copilot code reviews and counting", 2026-03-05, https://github.blog/ai-and-ml/github-copilot/60-million-copilot-code-reviews-and-counting/ [P]
- **GH2** GitHub, "More agents, fewer blind spots: Inside GitHub Copilot code review", 2026-11-30, https://github.blog/ai-and-ml/github-copilot/more-agents-fewer-blind-spots-inside-github-copilot-code-review/ [P]
- **GH3** GitHub changelog, 2026-08-27, https://github.blog/changelog/2026-08-27-copilot-code-review-resolution-reasons-and-expanded-capabilities [P]
- **GH4** GitHub changelog, 2026-09-11, https://github.blog/changelog/2026-09-11-auto-resolution-and-analysis-updates-in-copilot-code-review [P]
- **D1** DoorDash, "How DoorDash built an AI code reviewer engineers actually listen to", 2026-05-11, https://web.archive.org/web/20261118033324/https://careersatdoordash.com/blog/doordash-built-an-ai-code-reviewer-engineers-actually-listen-to/ [P, archive.org copy; the live site returns HTTP 403]
- **D2** DoorDash, "How we learned to trust our AI code reviewer", 2026-07-06, https://web.archive.org/web/20261210075636/https://careersatdoordash.com/blog/how-we-learned-to-trust-our-ai-code-reviewer-at-doordash/ [P, archive.org copy]
- **DD** Datadog, "Detecting malicious pull requests at scale with LLMs", 2025-10-21, https://www.datadoghq.com/blog/engineering/malicious-pull-requests/ [P]
- **SE** Sentry, "Building a code review system that uses prod data to predict bugs", 2025-12-18, https://blog.sentry.io/building-a-code-review-system-that-uses-prod-data-to-predict-bugs/ [P]
- **L1** Linear, "Code review at Linear", 2026 (edition 02, no day given), https://linear.app/data/code-review [P]
- **F1** Intercom, "AI is approving our pull requests: Here's how we made it safe", 2026-04-21, https://www.intercom.com/blog/ai-is-approving-our-pull-requests-heres-how-we-made-it-safe/ [P]
- **F2** Fin (Intercom), "From AI code review to PR approval at Fin", 2026-12-03, https://ideas.fin.ai/p/from-ai-code-review-to-pr-approval [P]
- **VA** Vanta, "Using AI to approve code changes at Vanta", 2026-12-10, https://www.vanta.com/resources/using-ai-to-approve-code-changes-at-vanta [P]
- **R1** Rootly, "When should AI be allowed to approve a pull request?", 2026-11-17, https://rootly.com/blog/when-should-ai-be-allowed-to-approve-a-pull-request [P]
- **R2** Rootly, "Why we got rid of our small-PR rule", 2026-05-20, https://rootly.com/blog/why-we-got-rid-of-our-small-pr-rule [P]
- **RW** Runway, "Building a Software Factory", 2026-11-20, https://runway.com/news/engineering/building-a-software-factory [P]
- **MI** Miro, "PR Radar: three lessons from building AI-assisted code review", 2026-11-08, https://miro.com/articles/engineering/pr-radar-three-lessons-from-building-ai-assisted-code-review/ [P]

Smaller teams and vendor docs (weigh them lower)
- **RE** Rewind, "Review is the bottleneck now", 2026-06-01, https://rewind.com/blog/ai-approve-pull-requests-safely/ [P]
- **ON1** Ona, "How auto-approving low-risk PRs with AI cut our lead time by 74%", 2026-04-09, https://ona.com/stories/auto-approving-low-risk-prs [P]
- **ON2** Ona, "Automating code review with Ona Automations", 2026-02-20, https://ona.com/stories/automating-code-review [P]
- **CU** Customer.io, "How we taught AI to approve pull requests", 2025-11-10, https://customer.io/learn/how-we-work/how-we-taught-ai-to-approve-pull-requests [P]
- **ZB** ZenBusiness, "Toss the Keys & Don't Watch the Catch: How We Let AI Merge Dependabot PRs Overnight", 2026-08-14, https://tech.zenbusiness.com/toss-the-keys-dont-watch-the-catch-how-we-let-ai-merge-dependabot-prs-overnight/ [P]
- **CX** Cortex (one engineer's post on dev.to), "Human-on-the-Loop: AI Reviewing AI PRs at cortex", 2026-05-26, https://dev.to/ryantsuji/human-on-the-loop-ai-reviewing-ai-prs-at-cortex-769-prsmonth-while-raising-the-quality-bar-4lh5 [P]
- **AW** AWS builder post (one author's test), "Gate agent-written pull requests with AI code reviewers", 2026-12-01, https://builder.aws.com/content/3MsydLQ6id4f3EC0VQEDL304IJk/gate-agent-written-pull-requests-with-ai-code-reviewers [P]
- **CR** CodeRabbit docs, "CodeRabbit status check", undated, https://docs.coderabbit.ai/pr-reviews/status-check.md [P, vendor docs]
- **TB** thoughtbot, "Reviewing Dependabot PRs is boring. Let Claude do it for you.", 2026-04-30, https://thoughtbot.com/blog/reviewing-dependabot-prs-is-boring-let-claude-do-it-for-you.md [P]
- **PE** Pragmatic Engineer, "How Ramp builds with AI", 2026-12-02, https://newsletter.pragmaticengineer.com/p/how-ramp-builds-with-ai [S for Ramp: a newsletter summary of an interview, partly paywalled]

## 1. Pipeline stages around the model

Anthropic
- Before the model. Automatic reviews run "except on drafts and forks" [P, AD code-review]. "Code Review skips drafts by default." [P, A2]. "comments from bots don't start reviews" [P, AD code-review-pull-requests].
- An unchanged PR keeps its earlier result and no model runs. The check titles are "Code review skipped — no new changes" and "Code review not repeated — earlier findings still open" [P, AD code-review-pull-requests].
- Depth is set per repo, by people: "Admins set each repo to Quick, Standard, or Deep" [P, A1].
- Skip rules live in the rule file. The example REVIEW.md says "Skip generated files and lockfiles." [P, A5] and "Skip lockfiles, generated code, and anything CI already checks." [P, A7].
- Diff-triggered checks: a "reliability checklist with 39 items, each with a trigger that can be read from a diff", and the reviewer "checks only the items whose trigger matches–usually 3 to 10" [P, A4].
- After the model. The docs name four stages, Find, Verify, Rank and Post; findings are "deduplicated and ranked by severity" [P, AD code-review].
- "a separate group votes on each finding, and it only gets posted if enough of them agree it's real. Findings that are only about style, diagnostics, or cleanup get dropped. We A/B tested those filters on our own PRs before keeping them" [P, A1].
- Identity and reach. The reviewer reaches the repo "through the Claude GitHub App"; "access to your repository is read-only"; it works "without building or running your code" [P, AD code-review].
- The merge decision is separate code: Claude Approvals "is a deterministic system that runs a certain set of checks on every change and defines who should approve it" [P, A2]. A7 gives the same split as a rule: "Your rules decide if the PR can merge, since you wrote those before that PR existed." [P]

Cloudflare [P, CF]
- Risk tier chosen in code before any model call: `if (fileCount > 50 || hasSecurityFiles) return "full"`, `if (totalLines <= 10 && fileCount <= 20) return "trivial"`, `if (totalLines <= 100 && fileCount <= 20) return "lite"`.
- The diff is filtered before the model: lock files, `.min.js`, `.map` and files with a generated marker are dropped, but "we explicitly exempt database migrations".
- Prompt-boundary tags are stripped from PR text. The break-glass override is read first: "the system detects this override before the review even starts".
- After the sub-reviewers, a coordinator runs a judge pass with "Deduplication", "Re-categorisation" and a "Reasonableness filter: Speculative issues, nitpicks, false positives, and convention-contradicted findings get dropped".
- It "posts a single structured review comment". It runs as a GitLab CI component with secrets from Vault. The post names no bot identity.

Cursor
- First version of Bugbot: "Run eight parallel passes with randomized diff order", "Majority voting to filter out bugs found during only one pass", "Filter out unwanted categories (like compiler warnings or documentation errors)", "Run results through a validator model to catch false positives", "Dedupe against bugs posted from previous runs" [P, C1].
- A diff already reviewed locally is not reviewed again: "Bugbot recognizes it, skips the review, and leaves a comment noting it has already reviewed that diff" [P, C4].
- Identity and CI layout: silent in all five posts.

Vercel [P, V1 unless marked]
- "Two hard rules bypass the LLM: PRs with 100+ changed files are always HIGH, and CODEOWNERS-protected paths always require human review".
- "Zero tools. The LLM outputs structured JSON". "Constrained output, pre-determined actions".
- Input cleaning: "Invisible Unicode stripping". Output cleaning: "Output sanitization. Model-generated text is sanitized before posting to GitHub. Non-HTTPS links and image embeds are stripped".
- "Author gating. PRs from untrusted authors (first-time contributors, placeholder accounts) get classification and a posted assessment, but never auto-approval".
- Approvals are posted by the product's own identity: "LOW-risk PRs were auto-approved by Vercel Agent".
- Product default: "Skip draft PRs (default)" [P, V2].

Fin [P, F2]
- "The first step is deterministic preparation: we fetch everything the agent needs and store it on the container's filesystem."
- "All the steps run in parallel, and once they finish, deterministic code sets the final verdict (approve/reject) and a single LLM call summarizes the findings."
- "Deterministic code then produces the human-readable artifacts on GitHub: the approval (if granted) and review comments."
- "Every agentic call is limited to simple read-only tools (e.g. Grep, Read) and has no network access."
- Size and path rules sit outside the model: "The current LoC limit for main product repos is 150 lines (additions + deletions)", and "certain file paths are never auto-approved, regardless of what the agent thinks (e.g. framework config)".
- "The agent writes a JSON file with all the output and the verdict. We keep that file on S3 for audit, observability, etc."

Meta [P, M1]
- An eligibility tree runs first. A human-written diff "must not be work-in-progress, a request for comments, or previously rejected. It must be the latest published version, and CI signals must be in an allowed state".
- The model's review "requires a confidence score of at least 8 out of 10, with all changes classified into safe categories. If any risk signal is detected, the diff is automatically disqualified".

Uber [P, U1]
- "uReview first determines which files are eligible for automated review. It filters out low-signal targets such as configuration files, generated code, and experimental directories".
- After generation: "A secondary prompt evaluates each comment's quality and assigns a confidence score", a "semantic similarity filter merges overlapping suggestions", and a "category classifier tags each comment" and suppresses categories with a poor record.

DoorDash [P, D1]
- A lead scout lists suspect spots, two deep reviewers verify them, then "Before any comment is posted, it has to survive a disprove-it pass".
- Rules are routed by path: a PR touching the payment gateway loads those rule profiles "and nothing else".
- The posting step has its own checks: "We added checks that prevent the reporter from posting a false-clean review if the analysis found issues, reconcile stale findings when a PR changes during review, and collapse old comments during re-review".
- Low-risk PRs can "skip expensive passes".

GitHub
- "Voting deduplicates the findings from all reviewers and counts how many reviewers flagged each one. Findings with fewer votes than a set threshold are suppressed" [P, GH2]. Severity is labelled "by a separate agent using a rubric" [P, GH2].
- The reviewer "runs on GitHub Actions" (changelog of 2026-03-05, quoted from the earlier read) [P].

Others
- Google: "AutoCommenter filters generated comments on unchanged lines", because "80% of comments would have been posted on lines of code not modified by the author" [P, G1].
- Sentry: "if more than five files will be changed, we narrow it down to most error-prone files"; "Suggestions with low confidence or low severity are discarded"; it also drops suggestions "too similar to downvoted suggestions sent in the past" [P, SE].
- Atlassian: generation, then an "LLM-as-a-Judge" factual check, then a fine-tuned actionability gate [P, AT1].
- Vanta: a deterministic harness; "If any lines are mapped to high-risk changes, the harness moves to require human review. Otherwise, if every single line is mapped to a low-risk change, the harness moves to approve the PR" [P, VA].
- Rewind: a size cap "past which we don't ask the AI to review at all", and a "deterministic verdict engine (ordinary, unit-tested code, not a model)" [P, RE].
- Runway: "A separate agent rates each pull request low, medium or high risk, rounding up when unsure" [P, RW].
- ZenBusiness: "every deterministic decision is made before the agent session exists", and "The batch executor independently refuses to pass any PR marked as a major to the merge tool" [P, ZB; the first quote drops a footnote mark after "every"].
- Datadog: large diffs are chunked and "We give preference to the most severe classification" [P, DD].
- Stripe: silent; S1 and S2 describe coding agents and say their PRs are "human-reviewed". No Stripe post on a review agent exists that I could find.
- Linear, OpenAI O1 to O3: silent on stages. O4: automatic security review "defaulted to High, so only High and Critical findings are posted" [P].

## 2. Failure behaviour

Anthropic
- A review that errors or runs out of time ends with the check title "Code review failed" or "Code review timed out" [P, AD code-review-troubleshooting].
- It does not block: "The check run concludes as neutral, or as skipped", and "GitHub counts both as passing for a required check" [P, AD code-review-pull-requests].
- An interrupted run is retried by the product: "a review whose session was interrupted is retried once automatically" [P, AD code-review-pull-requests].
- A script that reads the result is told "Treat that as no verdict rather than as zero findings" when the findings line is missing [P, AD code-review-pull-requests].
- A push during a review voids it: "If someone's pushing while the review is happening, then the review result is no longer useful. A passing review on an out-of-date commit means nothing" [P, A4].
- When Approvals gates on Code Review, a failure does hold the merge: "A failed Code Review from an earlier commit can still hold the check after you push a fix." [P, AD approvals-pull-requests]
- On GitHub's own rules: "Anyone with write access can set a status, so make sure you require the job by name and pin it to GitHub Actions. A skipped job also counts as passed, so you don't want it behind a condition." [P, A7]
- Over budget, the review is declined with the title "Code review declined" and a comment that the review was skipped [P, AD code-review-troubleshooting].
- Size limit: silent for the diff. Rule files have limits, and "A file that would reach the byte limit is skipped whole, not cut short" [P, AD code-review-customize].

Cloudflare [P, CF]
- Timeouts: "Per-task: 5 minutes (10 for code quality, which reads more files)", "Overall: 25 minutes". "If a session has been running for 60 seconds with no output at all, it is killed early and marked as an error".
- A circuit breaker moves to a fallback model, and "Only retryable API errors trigger failback. Auth errors, context overflow, aborts, and structured output errors do not".
- People cancelled quiet jobs ("users would frequently cancel jobs"), so the job now prints a heartbeat line.
- What the merge request shows when the whole review fails: silent. The stated way out is the override, which covers "latent bugs or LLM provider outages".

Teams that send a failed review to a person
- Vercel: "Fail-open. If the LLM fails or returns invalid output, the PR falls back to standard human review" [P, V1].
- Meta: "Failure at any stage routes the diff to human review" [P, M1].
- Rootly (a proposal, not yet running): "Everything outside the rule, including a truncated diff, failed review or incomplete result, would wait for a human" [P, R1].
- ZenBusiness: "when a PR's blast radius can't be fully mapped, the gate fails closed" [P, ZB].
- Cortex: "a missing verdict marker defaults to REQUEST_CHANGES (safe side)" [P, CX].

Timeouts and stale results
- DoorDash: "We moved to tighter per-agent soft and hard timeouts. The soft timeout interrupts the agent and asks it to stop investigating, drop anything speculative, and return only findings it has already verified. The hard timeout is the final kill switch." Before that, "one stuck agent" could "burn 20 minutes of tokens" [P, D1].
- Miro: "Before it posts, the backend checks the current head and rejects the review if the code has moved on." and "If GitHub's response goes missing, PR Radar shows the result as pending. It doesn't retry quietly and risk posting a duplicate." [P, MI]
- Runway lists "Gates re-checked at the exact commit being merged" as a safety rail, added after "A pull request was merged by override after its checks had refused it, and agents kept pushing commits after a reviewer had signed off." [P, RW]
- Rootly measured the problem: "43.3% of PRs approved on an earlier commit than the final head" [P, R1].

Size limits
- Rewind: a cap "around ten thousand lines" [P, RE]. Fin approves nothing over 150 changed lines [P, F2]. Vercel: 100 or more files is always HIGH [P, V1].
- GitHub removed its limit: Copilot review "previously had a 300 file or 20,000 lines of code limit", and "This limitation no longer applies" [P, GH3].

Vendor docs with every state written down [P, CR]
- Pending: "A required check blocks merging until the review ends."
- Skipped ("Review skipped", "Too many files to review"): "The check counts as passing for a required check, but no review happened."
- Rate limited: "The check counts as passing for a required check, but no review happened."
- Failed: "The check fails only when" `reviews.fail_commit_status` "is `true`. Otherwise it passes." The setting "is `false` by default."
- Cancelled: "The review stopped before it finished, for example because the pull request changed while CodeRabbit was reviewing it. A required check does not pass."
- Missing: "A required check waits and blocks merging."

A second reviewer that fails often
- Rewind made a second vendor's review advisory: "We tried making it a required cross-check and found it was soft-blocking good auto-approvals on "I couldn't review this PR" boilerplate" [P, RE].

Silent on failure: Stripe, Cursor (all five posts), Linear, Uber, Atlassian, Google, OpenAI, Sentry, Vanta, Fin, Intercom, Ona, Customer.io.

## 3. Replies and re-review

Anthropic
- A reply alone starts nothing. "Explain or disagree: reply to the comment. The thread stays open after you reply. The next review of the pull request reads the replies on its earlier findings, and can resolve the thread or post one follow-up reply" [P, AD code-review-pull-requests].
- The author can also close it: "Dismiss it: resolve the thread yourself" [P, AD code-review-pull-requests].
- Internal rule: "Every finding has to be answered. You either fix it or resolve the thread with a reason" [P, A1]. "A PR can't merge while any finding from the bug review or the security review is still open. You either fix it or close the thread with a short reason, which is how you clear a false positive. If a later commit fixes the issue, the finding clears on its own" [P, A1].
- Who may close can be limited: if the Approvals policy's `findings` list does not name you, "push a fix, or ask someone on the list to resolve the thread" [P, AD approvals-troubleshooting].
- Round limit: "A round cap. After three rounds, the reviewer asks the author to step back and reconsider the approach." [P, A1] "If a check is still failing after three rounds, Claude stops and brings in a human" [P, A4]. The author-side tool "pushes at most 3 times for a given issue" [P, A5].
- Later rounds read less: "Diff-only re-review after the first few passes." and "No repeats of findings already posted" [P, A1]; "later rounds focus on the new changes, without reopening findings that were already closed" [P, A2]; "We point each pass at context from earlier rounds and past failures rather than re-checking everything from scratch" [P, A4].
- A later review says what it held back, with the sentences "outside the scope of this re-review and not posted" and "found and not posted" [P, AD code-review-pull-requests].
- A full re-read is on request only: `@claude review` "covers the whole pull request again" [P, AD code-review-pull-requests].
- Why it matters for agent authors: "One CLI PR went through more than fifty rounds", and "about 59% of it was code that had been there since the reviewer's first pass" [P, A1].
- A warning that fits the plan's reason rule: "Claude can also resolve conversations as you, so it's worth reading the ones that got closed without a fix." [P, A7]

Cloudflare [P, CF]
- Re-review starts on a push ("When a developer pushes new commits") and knows its earlier findings.
- "User replies: If a developer replies "won't fix" or "acknowledged", the AI treats the finding as resolved. If they reply "I disagree", the coordinator will read their justification and either resolve the thread or argue back".
- "Unfixed findings: Must be re-emitted even if unchanged". "User-resolved findings: Respected unless the issue has materially worsened".
- Round limit: silent. Each merge request was "reviewed 2.7 times" on average.

Cursor
- "Bugbot by default re-reviews the entire PR every time a change is pushed. This can result in new flags on code it had already reviewed and approved. You can now configure Bugbot to only review what's new since the last review" [P, C4]. The earlier note quoted the product docs as saying the opposite default; the two disagree.
- Replies are a training signal, not a dispute path: "Replies to Bugbot comments, in which developers explain what was wrong" feed candidate rules [P, C3].

Fin [P, F2]
- "Our agent reviews a PR after every commit."
- The deep multi-pass search runs "only for the first review".
- Target: "Ideally, every PR needs up to 2 reviews that are blazingly fast."
- It tracks loops as defects: "Issue drip rate: The rate of PRs where Shrek surfaced several issues over multiple reviews, even though all the issues were present in the original diff", and "Rate of PRs where Shrek changed its verdict on the same diff".
- A dispute can end with a person merging anyway: "a PR merging despite Shrek rejecting it often points to a false positive. It can also be an accepted risk or a real issue the human missed, so we audit samples of these PRs."
- Reply without a push: silent.

Others
- Rewind: "reply on the thread to explain why it's a non-issue (the bot reads the conversation and won't re-raise a point you've resolved)". Later runs default to a narrow mode: "By default it runs in verifier mode, where it checks whether the prior findings are now resolved, and that's it"; it is "roughly ten times cheaper" and "it stops the bot from spinning up a "review loop"" [P, RE].
- GitHub: "When you push a commit that addresses a Copilot code review comment, Copilot now resolves that comment during its rereview." [P, GH4] A person who resolves a comment picks a reason: "Addressed", "Won't fix", or "Incorrect" [P, GH3].
- DoorDash: a reply that tags the agent starts a fixer, not a re-review; re-review will "collapse old comments" [P, D1].
- Rootly: "The bot also reviews again after every push" [P, R1].
- Ona: "Engineers can respond to comments and the agent will engage in the conversation." [P, ON2]
- Runway: "a change goes back and forth between the coding agent and the AI reviewer until it's clean" [P, RW]. No round limit given.
- Cortex: "an average of 10.8 review-fix loop iterations per PR (max 56)" [P, CX].
- OpenAI: agents "iterate in a loop until all agent reviewers are satisfied" [P, O2].
- Stripe: the limit is on CI, not review: "we only have at most two rounds of CI" [P, S1].
- Users of two products ask for a verify-only re-review: a GitLab work item says Duo "performs a completely fresh review", and a GitHub community thread asks for an option to "verify previous comments only" [S, search summaries of https://gitlab.com/groups/gitlab-org/-/work_items/21620 and https://github.com/orgs/community/discussions/189767].
- Silent: Stripe, Vercel, Linear, Uber, Meta, Atlassian, Google, Vanta, Sentry.

No source describes a review that a reply starts on its own, and none describes a tool-less second call that settles replies.

## 4. Volume limits

Stated caps
- Anthropic: "Report at most five Nits per review." [P, AD code-review-customize]. The team's REVIEW.md files "cap the nits" [P, A1]. Reason: "Noise costs more when the author is an agent. A person can wave off a nit in seconds. An agent fixes it, which means another commit and another round of review" [P, A1]. "Make sure you keep that last line." [P, A7]
- Anthropic honours a nit cap or an exclusion only from a protected default branch [P, AD code-review-customize; A5: "It will also only respect some instructions, like excluding paths and limiting nits, when the default branch is protected"].
- Sentry: "at most 3 bug hypotheses" a review [P, SE].
- OpenAI: only High and Critical security findings are posted automatically [P, O4].
- Customer.io: "Only what's critical appears uncollapsed" [P, CU]. Fin: "The human-visible summary is short, while the "wall of text" version is collapsed by default" [P, F2; the original uses curly quotes].

Measured volume
- Cloudflare: "about 1.2 findings per review on average, which is deliberately low"; 159,103 findings over 131,246 runs, 2026-03-10 to 2026-04-09 [P, CF].
- GitHub: "averaging about 5.1 comments per review", and "In 71% of the reviews, Copilot code review surfaces actionable feedback. In the remaining 29%, the agent says nothing at all" [P, GH1]. By tier, of Max: "It leaves about two findings per review, compared with about 1.1 to 1.2 for Lite and Balanced" [P, GH2].
- Cursor: bugs flagged per run rose "from 0.4 to 0.7" [P, C1].
- Atlassian: "an average of 2.1 RovoDev-generated comments per pull request" [P, AT1].
- Google: comments posted on 1.3%, later 3.9%, of changed files [P, G1].
- Anthropic: "the share of internal PRs getting substantive review comments went from 16% to 54%. Most PRs over 1,000 lines get findings, and most small ones come back clean" [P, A1].

How they got there
- Uber: "Readability nits, minor logging tweaks, low-impact performance optimizations, and stylistic issues consistently received poor ratings", so those categories are suppressed; "We aim to maintain a usefulness rate above 75%" [P, U1].
- Google began "with a high confidence threshold of t=0.98", then set a threshold per rule URL; removing "17 non-actionable URLs" moved "the historical useful ratio from 54% to 66%"; the target for wide release was 80% [P, G1].
- OpenAI: "Precision is more important for usability than recall" [P, O1].
- DoorDash: "We'd rather miss some issues than become noise. A reviewer that's muted catches nothing." [P, D1]
- Fin: "A noisy reviewer is annoying, but a noisy approver blocks every PR." [P, F2]
- Anthropic: "It also gives feedback on the pattern, instead of on every instance of it." [P, A2] GitHub clusters same-pattern comments "into a single, cohesive unit" [P, GH1].

No source caps blocking findings at a number, and none sets a character limit per finding. Both are silent everywhere.

## 5. Override

- Cloudflare: a "break glass" comment. "the system detects this override before the review even starts". Used 288 times in 48,095 merge requests (0.6%) from 2026-03-10 to 2026-04-09. It covers "latent bugs or LLM provider outages". What voids it: silent [P, CF].
- Anthropic, per finding: close the thread "with a short reason" [P, A1]. How often: silent.
- Anthropic, approvals: "An approval covers one specific commit" [P, A1]; "Claude Approvals can detect whether the intent or the shape of the PR has changed enough to require a reapproval, rather than blindly asking for one after every push" [P, A2].
- Anthropic, incidents: a custom classifier, "Break glass. Is this PR part of an ongoing incident response? If so, we can relax some of the rules" [P, A2].
- Anthropic, the local commit gate: "Any commit can carry an explanation in its message as to why it didn't get verified. If commits have been blocked twice in the session, the next one will be allowed through so Claude doesn't get stuck" [P, A4].
- Anthropic names the missing piece: "We don't yet have circuit breakers that tighten approval when those numbers move" [P, A1].
- Fin: a person can merge over a rejection. The rate of such merges is a tracked signal and samples are audited. No number given [P, F2].
- Meta: the author "can ship with RADAR Approval, wait for a human reviewer, or return the diff to "Needs Review"". "Approved bot diffs land after a configurable delay, during which a human reviewer can still reject the diff" [P, M1].
- Rootly (proposal): "A new push invalidates the bot's approval and requires a fresh, complete review"; "Keep a human-review label and a single off-switch. A serious incident linked to an auto-approved PR suspends the policy" [P, R1].
- The override in the other direction, forcing a person: Intercom, "Any engineer can request a human review on any change, at any time" [P, F1]; Rewind, a command that "forces a human reviewer" [P, RE].
- CodeRabbit docs: "a person on the ruleset's bypass list, or an administrator when branch protection allows it, can merge the pull request without the check" [P, CR].
- Vercel: a wrong risk label has an "Incorrect?" link; no override of the gate is described [P, V1].
- Silent: Stripe, Cursor, Linear, Uber, Atlassian, Google, OpenAI, DoorDash, Sentry, Vanta, Runway, Ona.

No source describes an owner sign-off that the gate can later drop, so nothing covers the plan's two-way rerun.

## 6. Reviewer instructions

Anthropic
- Ownership and a use check: "REVIEW.md, written by code owners, tells the reviewer what matters in their part of the code. We check separately whether the reviewer actually follows it." [P, A1]
- Protection: "Changes can't modify their own checks", and "Code Review reads the REVIEW.md file from the base or default branch, never from the pull request's changes" [P, A4].
- The check run says whether the rules were used. One message reads "This review applied the repository's review instructions (REVIEW.md) from its default branch, which is not protected against direct pushes."; another says they "were not applied to this review: branch protection could not be confirmed" [P, AD code-review-troubleshooting].
- Which reviewers read the file: "Of these reviewers, Code Review and /code-review read REVIEW.md by themselves (the merged version, so a PR can't change its own rules). The Action doesn't." [P, A7] An earlier post says the opposite for the local command: "Local /code-review reads your CLAUDE.md files, but not REVIEW.md" [P, A5]. The two posts are three weeks apart and disagree.
- Limits: eight included files, 150,000 bytes, 64 links [P, AD code-review-customize].
- Where the file is used: it goes to the finders and verifiers, and "The step that writes the final review consults it before settling severity" [P, AD code-review-customize].
- Rule lifecycle: patterns "must occur in at least two PRs and be identifiable from a diff"; "Three agents will try to disprove them, and they will be reviewed and approved by a human in a PR" [P, A4]. "You should also be deleting rules" [P, A5].
- Testing: the eval "runs against that set daily" [P, A1]; recall is measured "for raw findings, post-verification, and final review separately" [P, A4]; "Run the eval set again when you change a rule, a skill or the model." [P, A8]
- The author-side agent may not touch them: `/ship` "will not commit changes that touch" files "that set rules, like CLAUDE.md, REVIEW.md, or anything in the .claude/ or .github/ directories" [P, A5; two fragments of one sentence].
- Setup advice: "Then merge your REVIEW.md and add it to CODEOWNERS." [P, A7]

OpenAI [P, O3]
- Rules go under a `## Code Review Rules` heading in AGENTS.md, nested by directory.
- Tested for use: "rule-guided variants recovered 98% of the required custom findings, compared with 58.3% in the baseline control".
- Test advice: "Try one change that should trigger the rule, one safe counterexample, and one unrelated change".
- Not a gate: "Codex Code Review is still an additional reviewer; tests, branch protections, and required approvals continue to provide hard enforcement".

Cloudflare [P, CF]
- AGENTS.md at the repo root, an optional template URL, and a shared file of mandatory rules. A separate reviewer checks AGENTS.md itself for staleness and for "files over 200 lines".
- Proof that the reviewer read them: silent.

Cursor [P, C3]
- Rules are learned from reactions and replies: "Bugbot can promote a candidate rule to active status", and "if an active rule starts generating consistent negative signal, Bugbot can disable it. You can also edit or delete rules directly in the UI". "more than 110,000 repos have enabled learning, generating more than 44,000 learned rules".
- Who owns or protects them: silent.

DoorDash [P, D1]
- Review profiles are separate from AGENTS.md, because those files "are written for engineers authoring code, not engineers reviewing it".
- Each rule passes a filter: "if CI would already catch it, drop it. If the LLM knows it from general training, drop it. If we can't point to a concrete file-and-line in the codebase as evidence, drop it."

Fin [P, F2]
- Rules are skills written by domain experts, and "Our domain experts use the same engine to backtest their skills before we enable them in Shrek".
- "no prompt or model change gets rolled out without an A/B test splitting our PR traffic equally between control and treatment arms."

The reviewer cannot approve changes to its own rules
- Vanta: "Separate the harness from the code it evaluates, block it from approving changes to its own code, prompts, or governing rules" [P, VA].
- Rootly: "Changes to that rule and the review instructions require human review. The coding agent that wrote a PR cannot approve it" [P, R1].
- Rewind: the policy file is "CODEOWNERS-protected", and "The bot never edits its own prompts or policy" [P, RE].
- Ona: "Any changes to the evaluation logic, the criteria, or the agent's review prompt require explicit approval from the Head of Product Design and Engineering. Swapping the AI model counts as a material change to the policy." [P, ON1]

Others
- Vercel: "Guidelines are treated as context, not instructions" [P, V2].
- Stripe (coding agents, not a reviewer): "almost all agent rules at Stripe are conditionally applied based on subdirectories" [P, S2].
- Cortex: "when the AI gets it wrong, don't override the individual PR -- rewrite the guideline so the fix propagates forward." [P, CX]
- Silent: Uber, Meta, Google, Atlassian, Linear, Sentry, Runway.

## 7. Bot and dependency PRs

- Vercel skips them: "Code Review skips pull requests authored by Dependabot and Renovate." [P, V2]
- Meta gives bot diffs their own path. Deterministic codemods get "Blanket AutoAccept" with no per-diff model review. AI codemods get "Conditional AutoAccept" and need a "60-day lookback window: zero PIs, a low revert rate, a low human rejection rate" plus "daily RADAR-landing caps" [P, M1].
- GitHub now reviews them: Copilot code review covers "pull requests authored by bots, including Copilot cloud agent" [P, GH3].
- Anthropic: a policy rule can match the author, as in `"pr/opened_by = bot:dependabot"` [P, AD approvals-troubleshooting]. A PR that `claude[bot]` opened can show "Passed; no approval from Claude" until a second GitHub App is linked [P, AD approvals-pull-requests]. "Our security team uses a variation" of the policy to land vulnerability fixes quickly [P, A2].
- ZenBusiness runs a separate nightly job for Dependabot PRs, outside PR-triggered CI: "every night it looks at open Dependabot Pull Requests across our GitHub organization, merges the boring ones, and hands the interesting ones back to humans with receipts". A PR it cannot merge gets a comment and a label, and "The nightly filter drops labelled PRs before any agent session is created". Majors are never merged by it [P, ZB].
- Rootly (proposal) puts "dependency changes" on the list that always needs a person [P, R1].
- Rewind holds the opposite view: dependency bumps are where AI-only review is "most defensible"; and "a PR authored by a non-human (an agent, a bot) can be reviewed by Diff Vader but can never be merged without a human clicking the button" [P, RE].
- Ona names "a dependency bump" among changes that need no human reviewer [P, ON1].
- CodeRabbit will not review "a bot author without a seat", even on a forced full review [P, CR].
- thoughtbot reviews Dependabot PRs with a skill a person runs by hand [P, TB].
- Vanta blocks self-approval: "preventing the system from approving PRs associated with itself" [P, VA].
- Silent: Stripe, Cursor, Cloudflare, Linear, Uber, Atlassian, Google, OpenAI (O4 has a skill for Dependabot alerts, not PRs), DoorDash, Fin, Runway.

No source leaves bot PRs failing a required check as the steady state.

## 8. Rollout

- Vercel, three phases. Phase 1 was a silent "informational GitHub check" with "about three weeks of prompt iteration to meet our accuracy thresholds". Phase 2 showed labels with an "Incorrect?" link. Phase 3 enforced. Kill switches were set in advance: "The revert rate exceeded 3x our baseline of 1.7% (a 5.1% threshold)", "The rollback rate exceeded 3x baseline (7.2/week threshold)", "Team sentiment turned negative" [P, V1].
- Anthropic, reviewers: "Shadow mode for all new AI reviewers. New agents post comments for human approval until trust is earned." [P, A3; "red teams" them too]. "At Anthropic, new AI reviewers start in shadow mode, and people approve their comments until they trust the reviewer." [P, A8]
- Anthropic, gates: "Start a new gate in observe mode"; "Observe mode will log what would have been blocked" [P, A4]. "After a week or two of having it in place, revisit the merged PRs" [P, A5]. The move to enforce: "Enforce the policy once the **Claude Approvals** check titles that you see in observe mode match what your reviewers decide." [P, AD approvals-setup] In observe mode the check "ends neutral, which GitHub counts as passing" [P, AD approvals-pull-requests].
- Anthropic, advice to others: "Add an AI reviewer" and run it "on one repo, tune REVIEW.md for a few weeks, then widen" [P, A1; two fragments].
- Rewind: "first week in shadow mode", and "Our gate to flip from shadow to live was 90% agreement"; it saw about 99% [P, RE].
- Runway: "We started by having the reviewer approve alongside people and tracking how often a person disagreed. In mid-October, we let pull requests merge on AI approval alone. Across September and October, a person objected to only 15 of the 977 pull requests it approved, about 1.5%, at about the same rate before and after that date." [P, RW]
- Vanta: "we started by running the workflow on PRs in "shadow mode" to capture data alongside human reviews", then an "invite-only closed beta", then the whole org [P, VA]. Duration and exit metric: silent.
- Fin: backtests run the agent in "silent" mode on past PRs; a pilot of "over 100 PRs" came before approval went live [P, F2, F1]. After a bad model swap, "no prompt or model change gets rolled out without an A/B test" [P, F2].
- Ona: "We spent two weeks tracking which PRs the agent reviewed where the human reviewer added nothing beyond approval." [P, ON1]
- Google: team use until July 2022, about 3,000 volunteers from July 2022, an A/B test on about half of developers from July 2023, general release in October 2023. The gate for wide release was a useful ratio of 80% [P, G1].
- Uber: "in phases, one team or assistant at a time, instrumenting each stage with precision‑recall dashboards", with "objective go/hold decisions for each release" [P, U1].
- Atlassian: "Internal Dogfooding (1 month)" then "Internal General Availability (12 months)" [P, AT1].
- Datadog: "we ran the tool in shadow mode for several months" [P, DD].
- Meta widened thresholds in steps, for example the risk-score cut from p25 to p50, and keeps "operational controls that allow us to pause automation for use cases that trigger safety incidents" [P, M1].
- Rootly: "We haven't started shadow mode" [P, R1].
- Miro, which has not automated approval: "Automate a decision before you measure it, and a review tool quietly becomes a rubber stamp." [P, MI]
- Silent: Stripe, Cursor, Cloudflare, Linear, OpenAI, DoorDash, Sentry.

## 9. Results for or against a merge-gating LLM reviewer

For
- Anthropic: "From June to September, merged pull requests to Claude Code's codebase more than doubled while the share that had to be reverted fell by more than 40 percent." [P, A1] "Reverts per 1,000 changes fell from 4.9 in June to 1.6 in October" [P, A2]. "By the end of September, Code Review was catching close to 80% of the real incidents in our eval" [P, A2]. "By early November, 96% of our changes" merged "with one human or fewer, and about a third went in with no human review at all, where policy allows" [P, A2; two fragments].
- Fin: "From November 2025 to April 2026, 0.82% of merged PRs turned out to be "bad" changes. From June to October 2026, it went down to 0.23%, while the number of merged PRs doubled (5.1k → 10.5k per month)." Revert rate for PRs under the size cap: "1.3–2.1% for over a year. Since June 2026 it has been ~0.6%." The agent approves "over 78% of PRs merged in Fin's core product repos". The post says "These are observational before/after numbers, not a controlled experiment." [P, F2; the original uses curly quotes]
- Vercel: "671 low-risk PRs skipped review. Zero were reverted. (Wilson 95% CI upper bound: 0.6%, well below our 1% safety threshold.)" Control: "2 out of 513 (0.39%)". Cost "~$0.054 per assessment, or about $51/week" [P, V1].
- Meta: "revert rate is 1/3 that of non-RADAR diffs, and the PI rate is 1/50", with the warning that "diffs are not randomly assigned" [P, M1; the fractions are typeset in the paper and written out here].
- Runway: "Of all pull requests merged on AI approval alone from October to November, only one in a thousand was reverted, compared with about one in two hundred for those people approved." [P, RW]
- Vanta: "more than 3,500 AI-approved PRs in the two and a half weeks since rollout, our revert rate has stayed under 0.2%" [P, VA].
- Intercom: reverts 0.53% against 5.39% on backend and 0.22% against 2.00% on frontend, split by who wrote the code [P, F1].
- Cloudflare: average cost $1.19, median $0.98, P99 $4.45 a review; median time 3m 39s [P, CF].
- DoorDash: "60.2% of settled high and critical findings result in the engineer changing code before merge (n=2,256), up from a 46% acceptance rate with our previous third-party review agent." "A review costs roughly $3 on average today." [P, D1]
- Acceptance elsewhere: Uber "over 65% of its posted comments addressed", against "only 51% of human-written comments" [P, U1]; Cursor resolution rate 78.13% over 50,310 PRs, judged by an LLM on public repos [P, C3]; OpenAI "authors address it with a code change in 52.7% of cases" [P, O1]; Runway "93% of the AI reviewer's comment threads were resolved or led to a code change" [P, RW]; Ona "88% acceptance rate" [P, ON1].
- Rewind: about 40% auto-approved, "$0.73 per PR", no incident linked to an AI approval [P, RE].

Against, or limits
- Fin: a cheaper model "found real issues at the same rate but was 26% noisier. For a whole week, our engineers suffered until we reverted the model. That's when we realized that evals are not enough." [P, F2]
- Fin, cost: "For a long time, the cost of session tokens spent iterating with Shrek dominated the cost of LLM calls in Shrek." [P, F2]
- Fin, side effect: "PRs often increase in size as the author addresses Shrek's findings" [P, F2].
- Anthropic: "One CLI PR went through more than fifty rounds" [P, A1]. Cortex: 10.8 review-fix rounds a PR on average, 56 at most [P, CX].
- DoorDash measured recall: the production reviewer found "504 real findings with 53.6% weighted recall", with weighted precision of 87.0%, at "$3.91" a PR. "human acceptance is a useful signal, but not ground truth" [P, D2].
- Rootly replayed 19 PRs and the AI reviewer "missed three substantive issues" [P, R1].
- Atlassian: the reviewer's comments were resolved by a code change 38.70% of the time, against 44.45% for human comments [P, AT1].
- OpenAI: "Over reliance is a serious risk", and "the reviewer is a support tool, not a replacement" [P, O1; two fragments].
- Linear: review agents "review code without the context of the decisions that led to it"; "79% of PRs from people in their first three months" still "received a second human review, compared with 46%" [P, L1].
- Vercel: "43% of low-risk PRs still received voluntary reviews" [P, V1]. Anthropic: "we still saw people requesting code reviews" after zero-approval merges were allowed [P, A2].
- AWS builder test, one author, 33 agent-written changes of which 18 were bad: "A block on every HIGH finding would have stopped every good change in the second round"; one tool "stopped 6 of the 15 good changes"; the conclusion is "let agents recommend, let a policy release or block, and keep the difficult decisions with a person" [P, AW].
- GitHub, cost of depth: "target costs rising roughly 6× from one tier to the next", and "Max takes about 12 minutes at the median and can take 20 minutes at the 90th percentile" [P, GH2].
- Ramp: a thorough review can cost a great deal when agents debate each other, and AI-only merges are "not live" yet [S, PE].

## New sources since 2026-12-18

None of these appears in the four earlier notes (checked by search of their text).

- A4, 2026-11-16: observe and enforce modes for gates, the three-round stop, REVIEW.md read from the base branch, how rules are added and pruned.
- A5, 2026-11-24: the author-side loop, its three-push limit, which files it will not touch, the protected-branch condition for nit caps.
- A7, 2026-12-16: a skipped required job counts as passed; which reviewers read REVIEW.md; five Nits at most.
- A8, 2026-12-17: shadow mode for new reviewers, rerun the eval on any rule, skill or model change.
- F2, 2026-12-03: Fin's approver in detail: deterministic verdict, read-only tools with no network, 150-line cap, A/B tests, loop metrics, 78% approval rate.
- RW, 2026-11-20: Runway's staged handover; 15 objections in 977 approvals before AI approval counted.
- GH2, 2026-11-30: Copilot's voting and aggregation tiers, with findings per review, cost and latency.
- O4, 2026-11-23: Codex Security posts only High and Critical findings automatically.
- AW, 2026-12-01: a one-author test of reviewers as merge gates on 33 agent-written changes.
- PE, 2026-12-02: Ramp's Review Buddy and Stamp Buddy, second-hand.
- MI, 2026-11-08: Miro's PR Radar; the AI rating can raise risk and never lower it; reviews name the commit.
- Older posts the earlier notes missed: C4 (2026-06-10), C5 (2026-09-23), GH1 (2026-03-05), GH3 (2026-08-27), GH4 (2026-09-11), V2 (docs, 2026-12-15), D1 read in full from an archive copy (2026-05-11), AT1 (2026-01-20), AT2 (2026-01-29), G1 (May 2024), G2 (2023-05-23), RE (2026-06-01), CU (2025-11-10), ZB (2026-08-14), CX (2026-05-26), TB (2026-04-30), CR (vendor docs), R2 (2026-05-20).

## Practices these teams use that the plan lacks

Each item names what I checked in the plan. I searched the plan's text for the terms; a practice may still be in the spec or in plan 4.

- A path for bot and dependency PRs. Call 12 leaves Dependabot PRs red until the owner closes and reopens them. Vercel skips them, Meta and ZenBusiness run them through a separate pipeline with deterministic rules, GitHub reviews them, and Anthropic's policy can match the bot by name. ZenBusiness runs on a schedule, which is one way round the no-secrets rule for Dependabot-started runs (my inference, not a claim in the post).
- A retry inside the run. The plan reruns a failed review on the next event ("a failed review is tried again") but has no retry in the same run. Anthropic retries an interrupted review once; Cloudflare retries and falls back to a second model.
- A soft timeout that keeps verified findings. The plan has one `model-timeout` cause. DoorDash interrupts first and asks for verified findings only, then kills.
- Diff filtering before the model. The plan has no rule for lockfiles or generated files. Cloudflare, Uber and Sentry drop them in code, and Cloudflare keeps migrations in. Anthropic does it in REVIEW.md, which the plan's starter file could carry.
- Depth chosen per change by size. The plan raises the level on gate reasons; Cloudflare also lowers it for trivial diffs (10 lines or fewer costs $0.20 against $1.68 for a full review).
- A count of how often the override is used. Cloudflare reports 0.6%. Fin tracks merges over a rejection and audits a sample. The plan records sign-offs but has no tally of them here (plan 4 has "the tally"; I did not read plan 4).
- A kill switch tied to a number. Vercel pre-set revert and rollback thresholds at three times baseline; Rootly and Meta suspend the policy on an incident. Anthropic says it lacks this.
- A sampled human audit of what the reviewer let through. Anthropic ("a risk-weighted sample is reviewed by humans"), Rootly (monthly), Fin (merges despite rejection).
- Loop metrics. Fin measures reviews per PR, verdict flips on the same diff, issue drip and fix/revert loops, and counts the author agent's tokens as review cost. The plan counts rounds per finding only.
- A stated round cap with an escalation. Anthropic stops at three rounds and brings in a person. The plan closes an ordinary finding after two rounds with a reply, but a finding with no reply stays open with no label and no escalation.
- Later rounds say what they held back. Anthropic's re-review prints how many findings it found and did not post. The plan does this only for more than 20 Important findings.
- Stripping invisible characters from PR text before the model. Vercel does it. The plan cleans the model's output (HTML, images, mentions) but I found no input cleaning.
- An injection test on every change to the reviewer. Vercel runs "Three prompt injection scenarios" on every deploy "with a 100% accuracy gate". Anthropic red-teams new reviewers.
- A clean-PR control set and recall measured at each stage. Anthropic, DoorDash and Fin. This belongs to plan 4.
- A/B tests for prompt and model changes. Fin after its June regression; Anthropic for its filters; GitHub and Cursor. The plan's level variable is unguarded and changes take effect with no comparison.
- A rule lifecycle. Anthropic needs a pattern in two PRs, a human-approved rule PR and regular pruning; Rewind expires suppressions after 90 days; Cursor disables rules with bad signal.
- Old review output marked outdated. Fin and DoorDash collapse the previous review when a new one posts.
- A review of the same diff done locally is not repeated. Cursor.
- Cost limits. Anthropic has spend limits and a "declined" state; the plan has no budget rule.

## Could not confirm

Could not read
- Vercel live post: HTTP 404 on https://vercel.com/blog/58-percent-of-prs-in-our-largest-monorepo-merge-without-human-review and its `.md` form, twice. Read from the archive.org copy instead.
- DoorDash live site: HTTP 403 on both posts. Both read from archive.org copies. archive.ph has no copy ("No results").
- The New Stack, "merge gate for coding agents" (2026-07-11): live URL HTTP 403; the archive.org copy (20261118224929) returned HTTP 200 with no article text. Not used.
- Ramp: `engineering.ramp.com` returns a page with no readable text without JavaScript. No primary Ramp post on Stamp Buddy found; PE is the only source.
- No search or fetch was rate-limited, so no waits were needed. One archive.org index query returned HTTP 503 "Internet Archive: Temporarily Offline"; a second query form worked.

Looked for and not found
- Any Stripe post on a review agent. A job posting mentions a "Code Review team"; a search snippet says Stripe wants "an AI review agent that outperforms human review" [S, not found in the page text].
- Any Cursor, Stripe or Linear statement on what happens when the review errors or times out.
- What a Cloudflare merge request shows when the whole review fails, as opposed to one sub-task.
- Any team that starts a review from a reply alone, or that uses a tool-less call to settle replies (call 2).
- Any team with three CI jobs split the plan's way (call 1). Fin, Vercel, Cloudflare and ZenBusiness put deterministic code before and after the model, but none describes job or credential boundaries at that level.
- Any cap on blocking findings or any per-finding character limit (call 8).
- Any sign-off that is re-checked and can be dropped (call 3).
- Any reviewer that reads the PR's base as a separate folder (call 6).
- How often Anthropic authors close a finding with a reason, and whether anyone audits those closures.
- Which Bugbot re-review default is current: C4 says whole-PR by default, the docs quote in the earlier note said incremental.
- Whether local `/code-review` reads REVIEW.md: A5 says no, A7 says yes. The plan's call 10 and its first proof depend on this, so the proof in the scratch repo is the evidence that counts.
- The date of O2 and of L1 from the pages themselves.

# Review practices: first pass

Research agent report, 2026-12-15, saved as returned.

I verified most of the prior claims against primary sources. The Anthropic post exists and says almost exactly what was claimed. Lauren Tan's claims hold, but some of the evidence is in the pstack repo rather than in X posts. Documented practice for robotics is thin. I modified no files.

## (A) Verified claims

**Claim 1: Anthropic post.** Source: "How the Claude Code team does code review", Addy Osmani, Morgan Westlee Lunt and Qing Wang, Oct 15, 2026, https://claude.dev/blog/solving-code-review-at-anthropic/

| Claim | Verdict | Exact text or number |
|---|---|---|
| Pre-PR self-review subagent | Confirmed | "We give Claude something it can run—like tests, a build or a screenshot to compare against the design—and ask it to show the output instead of saying it's done. Then a subagent reviews the diff with fresh context." |
| Parallel bug hunters, verifier votes, ranked findings | Confirmed | "Agents hunt for bugs in parallel, verifiers vote on each finding, survivors ranked by severity". Each finding is "tagged Important, Nit, or Pre-existing". Style, diagnostic and cleanup-only findings are dropped (the filters were A/B tested). |
| Risk tiers: low=0, medium=1, high=2; CI workflow files always need a person | Confirmed | Low ("Docs, copy, internal-only features, additive changes behind a flag"): "None required once automated review and security checks are green". Medium: one person. High: two people. "Some paths always need a person, anything owners have listed as sensitive and any CI workflow file." "The change sets the tier, not the author." |
| Agent approval never counts as human | Confirmed, with an addition the prior answer missed | "An agent's approval never counts as a person's." Also: "On an agent-written PR, the person directing the agent counts as one of the required reviewers, the same as if they'd typed the code themselves." |
| Approval tied to a commit | Confirmed | "An approval covers one specific commit." An agent's push or a hand-resolved merge needs a fresh approval. |
| Cap of 3 review rounds | Partly right | It is a reset, not a hard stop: "After three rounds, the reviewer asks the author to step back and reconsider the approach." Rounds after the first few re-review only the new diff, the reviewer flags the whole class of a bug, and it doesn't repeat findings. |
| 5+ rounds "8.9% to 1.5%" | Confirmed | Also: one-round pass 65% → 78%; mean reviews to pass 2.08 → 1.32. |
| PRs doubled, reverts down over 40% | Confirmed | "merged pull requests ... more than doubled while the share that had to be reverted fell by more than 40 percent" (June to September). |
| "Noise costs more with agent authors" | Confirmed | "Noise costs more when the author is an agent. A person can wave off a nit in seconds. An agent fixes it, which means another commit and another round of review." One PR went through "more than fifty rounds", and about 59% of repeat flags were code already there on the first pass. |
| Not in the prior answer | Also in the post | The reviewer reads "the PR's stated intent". REVIEW.md "caps nits" and requires evidence. The PR template asks "how the change was tested and how to undo it". "We don't yet have circuit breakers." |

**Claim 2: Lauren Tan (@poteto).** The X posts were read with agent-reach before it hit a rate limit.

| Claim | Verdict | Exact text and source |
|---|---|---|
| Risk-gated auto-merge with Bugbot | Confirmed in substance | "most PRs get auto reviewed and approved, we also have bugbot of course. some areas of the codebase that are more critical require human review" (Aug 29, 2026), https://x.com/i/status/2093624029504745541 |
| Reviews after merge; code smells become lints | Confirmed | "i have agents constantly look through all the commits ... for code smells and shortcuts taken by agents. then i add those as lint rules and fix existing cases ... you can basically auto merge all your PRs" (Aug 27, 2026), https://x.com/i/status/2093108757299638301 |
| Adversarial LLM review mostly wastes tokens; prefers empirical plus formal checks | Confirmed | "i now consider adversarial reviews mostly a waste of tokens. far better to use those tokens on empirical combined with formal verification ... agents tend to just get lost in the nitpicks and yagnis" (Nov 3, 2026), https://x.com/i/status/2117437607940681849 |
| TLA+ specifically | Confirmed, in a different post | Her Dec 7 list of seven layers includes "Model checking with TLA+", "golden tests", "Property-based testing", "Mutation testing", "Deterministic simulation testing ... record and replay", and puts "code review" last, "only for things no tool above can decide". https://x.com/i/status/2130046873268334977 |
| Agents produce verification artifacts | Confirmed in pstack, not in a post | `shipping.md`: a verifier that did not write the code posts PASS, PASS+NOTES or FAIL. "Green CI and an approving bot review are not verdicts, because neither runs the change as a user would." `create-verification-skill` makes a repo-local skill that drives the app and "capture[s] evidence". |
| Prompt converting AGENTS.md rules to lints/tests with blinded ablation | Confirmed as the `/no-prose` skill | It converts enforceable claims into lints, types or tests, then runs a pre-registered ablation (3 replicates × 3 conditions, blinded grading, a judge from another vendor). I found no separate X post of the prompt; the search was rate-limited. |

Local pstack paths: `~/.claude/plugins/cache/cursor-plugins/pstack/0.15.51/skills/no-prose/SKILL.md`, `skills/poteto-mode/playbooks/shipping.md` and `skills/interrogate/SKILL.md`. Interrogate now keeps only findings "proven by a run". Public repo: https://github.com/cursor/plugins/tree/main/harness/pstack

The talk details (about 1,000 PRs a month, reviewing about 20 already-landed PRs on main) come only from a third-party transcript of the AIE talk: https://sozai.app/transcript/spacex-ai-engineer-lauren-tan-part-1/. Treat them as unverified.

## (B) Practices by person

- **Boris Cherny** (quoted in the Anthropic post): giving Claude a way to verify its work makes the result "two to three times better" (his own estimate). Verification "might be as simple as running a bash command, or running a test suite, or testing the app in a browser or phone simulator."
- **Simon Willison**, "Your job is to deliver code you have proven to work" (Dec 18, 2025), https://simonwillison.net/2025/Dec/18/code-proven-to-work/
  - Bundle each change with a test that "should fail if you revert the implementation."
  - Put evidence in the PR ("Record a screen capture video and add that to the PR").
  - Make agents prove their work too: "automated tests and manual tests are effectively the same thing."
- **Mitchell Hashimoto**, "My AI Adoption Journey" (Feb 5, 2026), https://mitchellh.com/writing/my-ai-adoption-journey
  - "Harness engineering": "anytime you find an agent makes a mistake, you take the time to engineer a solution."
  - Builds scripts that "take screenshots, run filtered tests".
  - Ghostty's AI_POLICY requires disclosure and "The human-in-the-loop must fully understand all code." https://github.com/ghostty-org/ghostty/blob/main/AI_POLICY.md
- **Armin Ronacher**, "The Final Bottleneck" (Feb 13, 2026), https://lucumr.pocoo.org/2026/2/13/the-final-bottleneck/
  - "If the machine writes the code, the machine better review the code at the same time."
  - Humans stay accountable.
  - Throttle inflow, as in Pi, where "PRs are auto closed unless people are trusted".
- **Kent Beck**, "Augmented Coding: Beyond the Vibes" (Jun 25, 2025), https://newsletter.kentbeck.com/p/augmented-coding-beyond-the-vibes
  - Warning signs include "Loops", unrequested functionality, and "cheating, for example by disabling or deleting tests".
  - His prompt says to write one test at a time and "Never mix structural and behavioral changes in the same commit."
- **Geoffrey Huntley**, "don't waste your back pressure" (Jan 17, 2026), https://ghuntley.com/pressure/
  - Automated feedback "helps the agent identify mistakes as it progresses."
  - "If you aren't capturing your back-pressure then you are failing as a software engineer."
  - The full post is paywalled; it credits an original by Moss.
- **Cursor Bugbot**, "bugbot learning" (Apr 8, 2026), https://cursor.com/blog/bugbot-learning
  - Learns rules from reactions, replies and human reviewer comments; promotes good rules and disables bad ones.
  - Resolution rate went from 52% to 78.13% across 50,310 PRs (Cursor's own figure, judged by an LLM).
- **OpenAI Codex team**, "A Practical Approach to Verifying Code at Scale" (Dec 1, 2025), https://openai.com/safety-alignment/scaling-code-verification/
  - "Precision is more important for usability than recall."
  - Giving the reviewer repo access and code execution meant "fewer false alarms".
  - Authors change code in response to 52.7% of its comments; on PRs fully written by Codex, 46% of comments lead to a change.
- **Rootly**, via InfoQ (Aug 7, 2026), https://infoq.com/news/2026/08/rootly-small-pr-agentic-ai/
  - Dropped its small-PR rule: "The size of the diff stopped being the useful signal."
  - Replaced it with a risk reviewer, feature flags, and an undo plan on every PR.
  - Stacked PRs written by agents gave "technically correct but contextually worse outcomes."
- **Graphite/Diamond and Steve Yegge:** I didn't find primary documentation of their review practices.

## (C) Practices that address the observed problems

1. **Count the owner's chat direction as the approval.** On medium-risk agent PRs, the person directing the agent is a required reviewer, so the owner shouldn't have to approve the same PR a second time. (Anthropic)
2. **Drop the 400-line rule as a hold trigger.** Tier by what the change touches. Size held 5 of the 7 PRs. Anthropic says "The change sets the tier, not the author" and its tiers list no size criterion. Rootly: "size of the diff stopped being the useful signal." Keep human holds for CI workflow files and sensitive paths only. (Anthropic, Rootly)
3. **Let low-risk PRs merge with no human once checks are green.** That covers docs, copy, and additive changes behind a flag. Add a revert-rate tripwire, since Anthropic admits it has no circuit breaker yet. (Anthropic)
4. **Require a proof artifact before the PR opens.** That means test output, a screenshot or recording for the Astro site, and a test that fails when the implementation is reverted. (Willison; Anthropic layer 1; Cherny)
5. **Have a separate agent run the change, not just read the diff.** A diff-only reviewer is the weakest layer. (pstack `shipping.md`; OpenAI's reviewer with execution access)
6. **Give the reviewer the spec.** Pass the PR's stated intent, `Decided with the owner:` lines and a short REVIEW.md that caps nits. This fixes the "by design" miss. (Anthropic)
7. **Rank findings Important, Nit or Pre-existing and drop style findings.** Precision matters more than recall; noise costs more when the author is an agent. (Anthropic; OpenAI)
8. **Cap rounds, then reconsider the approach.** After 3 rounds, re-review only the new diff. (Anthropic)
9. **Turn repeat findings into lints, tests or types, not more prose.** Prune CLAUDE.md with `/no-prose`. (poteto, Aug 27; Anthropic; Hashimoto; Bugbot learned rules)
10. **Review after merge.** Have agents scan merged commits for smells, and treat each finding as a new lint rule. (poteto)

## Robotics

I found no practitioner write-up on reviewing agent-written robotics research code. The nearest material:

- Poteto's list names golden tests, property tests, deterministic simulation and record/replay.
- Preprints use hidden simulator-state verifiers and offline replay of rollout logs (RoboUniverse-10K, https://arxiv.org/pdf/2611.31002; https://github.com/google-research/x-as-policies). These are unreviewed preprints and code, not established practice.
- Goldberg (Berkeley) says to test in simulation before hardware, but sim fidelity limits it: https://www.therobotreport.com/can-ai-agents-program-industrial-robots-without-training-data-berkeley-says-yes/

For the vision stack, golden-output tests on recorded frames plus log replay is a reasonable extension of these sources, but nobody I found documents it as practice.

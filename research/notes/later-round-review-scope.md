# What a review reads on a later push

Research agent report, 2026-12-21, saved as returned. It is the research check that opens plan 4 of the reviewer project. Its four questions: what each review product hands the model on a later push, which Bugbot default is current, what a diff-only re-review misses and how much reviewers churn on unchanged code, and what Anthropic, Cursor, Stripe and Lauren Tan published since 2026-12-20 on evals and tallies. It reports only what the earlier notes in this folder lack.

The rest is saved as returned, but for one entry under "X posts to fetch", rewritten after the owner read that post by hand: the post says nothing about incremental review. It announces that the review agent is "over 3x faster, 22% cheaper, and finds 10% more bugs" and that `/review` runs Bugbot locally. The date of the default's switch rests on the archived docs in section 2.

I answered all four questions. The main open point from the notes is now settled: Bugbot's default changed from whole-PR to incremental between 2026-08-12 and 2026-09-06. Tags: [P] means I fetched the primary text raw with curl and copied the quote from it. [S] means a search snippet or second-hand. Vendor docs were read on 2026-12-21.

## 1. What the model gets on a later push

**Anthropic, managed Code Review** [P, code.claude.com/docs/en/code-review-pull-requests.md]
- A later automatic review "focuses on what changed since the last review". The notes have the "outside the scope of this re-review and not posted" sentence but miss what it implies: the agents still find problems on unchanged code, and the narrowing happens when findings are posted.
- The agents "read each change alongside the surrounding code" [P, code-review.md].
- A push keeps the earlier result only when the PR "still adds and removes the same lines, as after an empty commit, a clean merge of the base branch, or a clean rebase" and, a condition the notes lack, "Nobody has resolved an Important finding's thread since that review".
- The docs don't say what base the next review uses after a rebase that isn't clean.

**Local `/code-review`, which this project runs** [P, code-review-local.md]
- "A target can be a pull request number, a branch name, a file path, or a Git revision range", for example `/code-review abc1234^..abc1234`.
- With no target, "on Claude Opus 5 at `medium` or `high` effort: the review compares against your branch's upstream, so it skips commits you already pushed there."
- Subdirectory REVIEW.md files apply only "when you pass a commit range or omit the target".
- This also settles an open item in the notes. Changelog, 2026-11-30: "Local code reviews in Claude Code now follow the review instructions your team keeps in the root REVIEW.md on your repository's default branch" (v2.1.333) [P, claude.com/changelog/code-review-follows-review-md].

**Bugbot** [P, docs.grok.com/build/agents-window/bugbot.md]
- "By default, Bugbot reviews only the changes since the previous Bugbot review. Turn off Incremental Review in Bugbot Automations to review the full pull request diff on every push."
- The docs say nothing on force-pushes, or on whether an incremental run reads the rest of the PR. They only say it "reads connected PR comments".

**CodeRabbit** [P, docs.coderabbit.ai/llms-full.txt]
- "An incremental review takes all comments that CodeRabbit has made since its most recent full review into consideration, and generates a review of only the new changes."
- Default cap: "CodeRabbit reviews every push as an incremental review and pauses after five reviewed pushes."
- A force-push or rebase counts as one review event, but the PR docs don't say what it covers.
- The IDE docs state the fallback rule: "The next review is a full review of the whole branch when the last reviewed commit is no longer in the branch's history, for example after you amend that commit, rebase, or reset to an earlier commit. It's also a full review when the base branch has commits that your branch doesn't contain yet."
- They also warn that an incremental review "doesn't re-check earlier findings, so a finding that no longer appears isn't confirmed as fixed."
- The CLI: "Saved context for incremental reviews is reset when the comparison base changes."

**Qodo** [P, docs.qodo.ai/llms-full.txt]
- `enable_incremental_review` defaults to true: "a push-triggered re-review focuses only on changes since the last review instead of the whole pull request."
- "Fix loop optimization" narrows later rounds and admits the cost: "narrowing the review may affect recall". Also: "Findings that aren't included in a narrowed review's pull request comment are still recorded on the Qodo platform. They're omitted from that round's comment, not discarded."
- Its local-review API lists both `diff` and `incremental_diff`. I saw only the size table, not what that field means.

**Greptile** [P, greptile.com/docs/llms-full.txt]
- `autoReview` defaults to `["open"]`. It separates `push` ("a push that adds commits") from `rebase` ("a push that rewrites history").
- The PR footer shows "Last reviewed commit".
- The docs don't say whether a re-review covers the whole PR or only what changed.

**Sourcery** [P]: "An automatic re-review counts only the lines changed since the last review." A full review via `@sourcery-ai review` "counts the whole pull request."

**Graphite and Codex** [P]: their docs say nothing on later pushes. Codex "reviews the pull request diff".

## 2. Bugbot's default, with dates

It's incremental now, and the change happened between 2026-08-12 and 2026-09-06.

- archive.org copy of cursor.com/docs/bugbot, 2026-08-12 [P]: "By default, Bugbot reviews the full pull request diff on every push. Turn on Incremental Review in Bugbot Automations to review only the changes since the previous Bugbot review."
- Copies from 2026-09-06, 09-21, 10-14 and 11-26, and the live docs on 2026-12-21, all say the incremental wording [P].
- C4 (2026-06-10) describes the earlier default.
- On 2026-07-07 a Cursor staff member on the forum still called it opt-in: "You can now turn on 'Incremental Review'" [P].
- I found no changelog entry for the switch itself.

## 3. What diff-only misses, and churn

**Churn and non-determinism**
- Cursor support engineer (forum role "Community Support Engineer", admin), 2026-07-08 [P, forum.cursor.com/t/165035]: "It's mostly the nondeterminism! If you ask an LLM to find 10 things wrong with your code, it will find 10 things. And if you ask it to find another 10, it will scrounge up 10 more! We aim to ensure the first pass surfaces the most significant issues, then let users decide whether they want the code fully scanned again, or only the changes since the last pass."
  - The customer in that thread reported "some MRs needed 19–30 runs" and "a clean pass isn't a stable signal, so we can't build review policy on it."
- One engineer's count on one PR, 2026-03-27 [P, forum.cursor.com/t/156075]: "16 comments across 9 review rounds". Of those, 12 (75%) "Could have been caught in Round 1 (code unchanged)", 4 were new, and 3 were "Exact re-reports".
- Cursor staff, 2026-02-10 [P, forum.cursor.com/t/151367]: "This is a known issue."
- Anthropic, A1 (2026-10-15), words the notes don't have [P]:
  - "The reviewer was rarely finding new bugs, it was finding a few more old ones each round. We made it worse ourselves. We'd gotten used to running several rounds by default, since each pass catches something new."
  - "Flag the class of bug, so the author fixes every instance, not one line."
- VeilPRBench, arXiv 2612.05271 (2026-12-03) [P]:
  - Setup: Opus 4.7 held fixed, three runs over the same 70 attack PRs.
  - "Aggregate stability does not imply per-PR consistency."
  - PR-Agent blocked 20, 20 and 19, yet 17 of 70 (24.3%) changed outcome at least once. Code Butler: 32 of 70 (45.7%).
- arXiv 2502.20747 (2025-02-28) [P]: at temperature zero with five repeats on 70 Java commits, "even with temperature minimized, LLM responses varied to different degrees."
- OpenCodeReview, arXiv 2608.09290 (2026-08-10) [P]: "unbounded tool use makes review outcomes unstable". It fixes file selection with rules.

**What diff-only misses**
- I found no measurement of bugs where the new change interacts with earlier PR code. The only evidence is the vendors' own hedges:
  - Qodo's "may affect recall".
  - CodeRabbit's "isn't confirmed as fixed".
  - Anthropic keeps "the first few passes" full and still finds, but doesn't post, problems on unchanged code.
- A Towards Data Science article titled "Copilot caught 8 of 8 diff bugs with rules, 0 of 2 outside the diff" [S, title only; the page returned HTTP 403].

## 4. Since 2026-12-20

Nothing new turned up.

- Anthropic: claude.dev blog index tops out at Dec 16, anthropic.com/engineering at Dec 17, and the claude.com changelog has no review entry after Nov 30.
- Cursor: blog latest is Nov 13.
- Stripe: stripe.dev latest is Dec 15.
- Lauren Tan: her Dec 20–21 posts aren't on these topics.
- Two older items the notes lack:
  - Stripe, "Stripe evals: Measuring real-world coding agent performance", 2026-11-19 [P]: "We grade each criterion separately rather than asking a single judge to assess them all". On judge bias: "we ran a probe with Opus as the judge, but the results showed no bias. Rather, the scores moved in lockstep with Opus being a more lenient judge uniformly." That is a cross-check between models, not calibration against human labels.
  - Graphite's dashboard (undated docs) tracks "Issues accepted: Number of issues that led to code changes", plus "Acceptance rate" and "Downvote rate" [P].

## Candidate design points

1. Pass `/code-review` an explicit revision range in CI: base...HEAD on the first round, last-reviewed-SHA..HEAD later.
   - Supported by the local docs, which accept range targets and keep subdirectory REVIEW.md files only for ranges.
   - Assumed: that with no target in an Actions checkout, the "compares against your branch's upstream" rule would review the wrong commits. Untested.
2. Narrow by focus plus a filter on what gets posted. The model may still read the whole PR and repo, but posts only findings on lines changed since the last reviewed commit, and counts the rest as held back.
   - Supported by Anthropic's managed review (findings outside "this re-review" are counted and not posted) and Qodo (findings left out of the comment are recorded).
   - Assumed: how to keep a real interaction bug whose line sits in unchanged code. A plain line filter would drop it, the same way it would drop the live run's two findings.
3. Keep the first round, or the first few, full.
   - Supported by Anthropic ("after the first few passes"), Qodo ("The first review of a PR is never affected") and CodeRabbit (full review when the PR opens).
   - Assumed: the number of full rounds. Anthropic gives none.
4. Fall back to a full review when the last reviewed commit isn't an ancestor of HEAD, or when the base has moved.
   - Supported by CodeRabbit's IDE rule word for word, and its CLI reset. Greptile treats a history rewrite as a separate event.
   - Assumed: that the IDE rule is right for PRs. No vendor documents its PR-side rule.
5. Keep the earlier result when the PR's added and removed lines are unchanged and no Important thread was resolved.
   - Supported by Anthropic. The pstack `git patch-id` check in the X-posts note is the same idea.
6. Offer a full re-review on request, and cap automatic re-reviews.
   - Supported by `@claude review`, CodeRabbit `full review`, Sourcery's five-review cap and CodeRabbit's pause after five pushes.
7. Record the last reviewed SHA in the review output.
   - Supported by Greptile's "Last reviewed commit", Qodo's "Review updated until commit" and CodeRabbit's `reviewed_head_sha`.
8. In the eval, measure noise by running the same commit several times and counting per-PR flips, and track drip and rounds-to-pass.
   - Supported by VeilPRBench, Anthropic and Fin (Fin is in the notes).
   - Assumed: any threshold.

## X posts to fetch

Read by the owner on 2026-12-21, after the agent could not:
- https://x.com/cursor_ai/status/2064774675021119825, 2026-06-10. A third-party write-up described it as announcing incremental review. It does not mention incremental review: it announces the speed, cost and bug-rate gains quoted at the top and local `/review`. It is no evidence for when the default changed. Section 2 dates that from the archived docs.

Read through the teapawt.org mirror (relayed):
- https://x.com/poteto/status/2134680206749352047, Dec 20: "whenever you find yourself correcting your agent, tell it to "shift left"". Only loosely relevant; its replies may say more.
- https://x.com/poteto/status/2121673563489140863, Nov 14: the talk post. The 0.5% revert-rate figure is already in the notes.

No other relevant X posts turned up in search.

## What I could not check

- The changelog entry for Bugbot's default switch. Cursor's changelog links no longer resolve; the archive only brackets the date.
- Whether the incremental runs of Bugbot, Qodo or CodeRabbit can read the rest of the PR. The docs are silent. For Anthropic it's my inference from the "not posted" counts.
- Force-push handling on PRs for every product except Anthropic (clean rebases only) and Greptile (trigger only).
- Re-review scope for Greptile, Graphite and Codex.
- What Qodo's `incremental_diff` field means.
- The TDS article (HTTP 403).
- Any measurement of interaction bugs that diff-only review misses.
- For question 4, I checked only blog and changelog indexes and Lauren's timeline, not the X timelines of Anthropic, Cursor or Stripe staff.

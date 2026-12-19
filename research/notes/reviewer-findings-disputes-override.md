# How review agents block, settle disputes and take an override

Research agent report, 2026-12-18, saved as returned. It checked nine rules of the project 2 design (`docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`) against vendor docs and published accounts of review agents in use.

**Source tags.** [P] = full page text read. [P-rel] = primary page, wording relayed by the fetch tool. [S] = snippet. `CC/` = `code.claude.com/docs/en/` (undated, read 2026-12-18).

## 1. The nine rules

**1. Only Important blocks; nits in the summary. Supported on blocking, mixed on placement.**
- Anthropic Approvals: `pass` means "A review finished with no Important finding open" [P, CC/approvals-classifiers].
- Cloudflare: only `significant_concerns` maps to "requested_changes (block merge)", and nitpicks "get dropped" [P-rel, blog.cloudflare.com/ai-code-review, Apr 20 2026].
- CodeRabbit does the opposite by default: any actionable finding blocks approval unless `min_blocking_severity` is set [P-rel, paraphrase, docs.coderabbit.ai/pr-reviews/request-changes-workflow].
- Placement: CodeRabbit's Quiet profile matches the design. It "posts only the most important comments inline" and "groups everything else into collapsed sections in the review summary" [P-rel, docs.coderabbit.ai/reference/glossary].
- Anthropic posts Nits inline, though `/code-review` "hides pre-existing bugs and minor issues called nits by default" [P, CC/code-review-local].
- Codex "flags only P0 and P1" [P-rel, learn.chatgpt.com/docs/third-party/github]. More teams drop nits than list them.

**2. Fail closed. Mixed: gates fail closed, advisory products fail open.**
- Closed, Approvals: "The run ended with no answer: reading stops at that override, and the rule's own `verdict` applies. Put the strict verdict on the rule for this reason." Also: "A pull request's author can force a classifier's result to `error` or `incomplete`, even after an answer such as `fail`." [P, CC/approvals-policy]
- Closed, Rootly: "Everything outside the rule, including a truncated diff, failed review or incomplete result, would wait for a human." [P-rel, rootly.com/blog/when-should-ai-be-allowed-to-approve-a-pull-request, Nov 17 2026]
- Closed, `agent-approval-check`: an unhandled error exits non-zero [P-rel, paraphrase, README in anthropics/claude-code-action].
- Open, Anthropic Code Review: the check "concludes as neutral", which "GitHub counts... as passing" [P, CC/code-review-pull-requests].
- Open, Bugbot: "`neutral`: Bugbot found issues, the run was cancelled by a newer commit, or Bugbot hit an internal error." [P-rel, docs.grok.com/build/agents-window/bugbot]
- Open, CodeRabbit: `fail_commit_status` "is `false` by default" [P-rel, docs.coderabbit.ai/pr-reviews/status-check].

**3. Reviewer settles disputes; two rounds; manual resolve clears nothing. Mixed.**
- Supports, Anthropic Code Review: "Explain or disagree: reply to the comment. The thread stays open after you reply. The next review of the pull request reads the replies on its earlier findings, and can resolve the thread or post one follow-up reply." [P, CC/code-review-pull-requests]
- Supports, Approvals: "Until a rule's `findings` lists who may close findings, a person's resolve alone doesn't lower `.severity`." And: "Closing a finding changes no code, so people can lower `.severity` and pass a failed review with nothing fixed. Keep the lists short." [P, CC/approvals-policy]
- Supports, Cloudflare: "If they reply "I disagree", the coordinator will read their justification and either resolve the thread or argue back." [P-rel]
- Contradicts, Anthropic's internal practice: "You either fix it or close the thread with a short reason, which is how you clear a false positive." [P-rel, claude.dev/blog/solving-code-review-at-anthropic, Oct 15 2026]
- Contradicts, Cloudflare: "If a developer replies "won't fix" or "acknowledged", the AI treats the finding as resolved." [P-rel]
- Contradicts, CodeRabbit: authors can use `@coderabbitai resolve` unless `allow_author_approval` is `false` [P-rel, paraphrase].
- Contradicts, pstack `bugbot-triage.md`: the author agent dismisses with a reason and resolves the thread, and asks the user only for security, data or high-severity findings [P, local file].
- Rounds, Anthropic: "After three rounds, the reviewer asks the author to step back and reconsider the approach." One PR "went through more than fifty rounds" [P-rel].
- Rounds, Stripe: "After the second push and CI run, we send the branch back to its human operator" [P-rel, stripe.dev/blog/minions-stripes-one-shot-end-to-end-coding-agents-part-2, Feb 19 2026].
- I found no source that escalates a disputed finding to a human after N rounds. The nearest is Approvals' named closer list.

**4. Owner override tied to the commit. Supported.**
- Approvals: `@claude approve` "Can count as your approval of the latest commit". `@claude approvals resolve <ids>` closes named finding IDs, so later findings stay open [P, CC/approvals-pull-requests].
- `agent-approval-check`: `/approve <sha>` must match head, and a push makes it stale [P-rel].
- Cloudflare: "If a human reviewer comments `break glass`, the system forces an approval regardless of what the AI found." It was used 288 times, 0.6% of merge requests [P-rel].
- Stand-in for a review that could not run: Approvals falls back to the strict verdict, which asks for more people [P].
- One difference: Approvals can bar authors from closing findings (`"!pr/authors"`). Your agents commit as you, so the overrider and the author of record are the same account.

**5. Incremental re-review; a rebase costs nothing. Supported, with a caveat.**
- Anthropic keeps the earlier result when "The pull request still adds and removes the same lines, as after an empty commit, a clean merge of the base branch, or a clean rebase" [P, CC/code-review-pull-requests].
- Bugbot: "By default, Bugbot reviews only the changes since the previous Bugbot review." [P-rel]
- Caveat: Anthropic internally runs "Diff-only re-review after the first few passes" [P-rel], so the early passes are full.
- Copilot does the opposite. It "may repeat the same comments again", "even if they have been dismissed" [P-rel, docs.github.com/en/copilot/how-tos/use-copilot-agents/request-a-code-review/use-code-review].

**6. Depth follows risk. Supported.**
- Cloudflare tiers reviews trivial, lite or full by lines and files, and "anything touching `auth/`, `crypto/`... always trigger a full review" [P-rel].
- Approvals: `claude/code_review(level=deep)` per path rule [P, CC/approvals-classifiers].

**7. Separate risk classifier. Supported.**
- `company-review-pipelines.md` already covers Anthropic and Vercel.
- New: Cursor's approval agent takes "Use Risk Score" and Bugbot findings as separate inputs [P-rel, docs.grok.com/build/agents-window/approval-agents].
- Rootly and Greptile do the opposite: the reviewer's own score drives approval (same note).

**8. Intent, spec and `REVIEW.md` from the default branch. Supported, except the spec file.**
- Anthropic reads "`REVIEW.md` from the base or default branch and never from the pull request's own changes". Only a protected default branch gets severity lowering, exclusions and nit caps honoured [P, CC/code-review-customize].
- Copilot does the opposite: it "reads repository custom instructions, agent instructions, and agent skills from the head branch... not the base branch" [P-rel, docs.github.com/en/copilot/concepts/agents/code-review].
- No source feeds the reviewer a spec file named in the PR.
- Anthropic warns that PR text "can try to steer the classifier's answer" [P, CC/approvals-classifiers].

**9. Outcome tally feeding eval-checked rule changes. Supported.**
- `reviewer-evals-and-escalation.md` covers Anthropic's tally. New from the same post: "every change to the reviewer is scored against all of it" [P-rel].
- `/eval-builder` exists "to test a `REVIEW.md` change before you merge it" [P, CC/code-review-local].
- Uber "automatically evaluates if a given posted comment has been addressed by re-running uReview five times on the final commit" [P-rel, uber.com/blog/ureview, Aug 12 2025].
- Contrast: Bugbot promotes learned rules "As signal accumulates", with no stated eval [P-rel, cursor.com/blog/bugbot-learning, Apr 8 2026].

## 2. Practices these sources use that the design lacks

- **Scoped closing rights:** a closer list by severity, e.g. `{ if: "finding/severity >= high", from: acme/leads }` (Approvals).
- **Convergence limits:** the reviewer posts at most "one follow-up reply" per thread (Code Review docs), and at round three asks the author to rethink the approach (Anthropic blog).
- **Full early passes:** full review first, diff-only later, and each re-review counts what it left out ("outside the scope of this re-review and not posted") (Anthropic).
- **Result expiry:** `max_age` fails the check with "Results are older than the policy allows" (Approvals).
- **Distinct run states:** budget-skipped, cancelled-by-push and failed are reported separately (CodeRabbit, Code Review troubleshooting).
- **Intent-aware reuse:** `claude/diff` answers `trivial`, `same_intent` or `different`, so approvals survive small pushes (Approvals).
- **More protected files:** `.gitattributes`, `.gitmodules`, symlinks, submodule pointers and `CODEOWNERS` always need a person (Approvals).
- **Head re-check:** CodeRabbit confirms HEAD hasn't moved right before approving.
- **Observe mode** before enforcing (Approvals; Rootly's shadow mode).
- **Audit and breaker:** "a risk-weighted sample is reviewed by humans" (Anthropic, claude.com/blog/how-anthropic-secures-its-ai-native-software-development-lifecycle, Jul 21 2026); "A serious incident linked to an auto-approved PR suspends the policy" (Rootly).
- **Nit cap in the rules file:** "Report at most five Nits per review" (CC/code-review-customize).

## 3. Could not confirm

- **X posts.** `agent-reach` was available. After one search and one thread read it returned "HTTP 429... rate-limited by Twitter" and paused for 3,381 seconds. I read nothing from Cherny, Cat Wu, Thariq or Steinberger. The one Tan reply read (Aug 29 2026) says "most PRs get auto reviewed and approved... some areas of the codebase that are more critical require human review" [P, x.com/poteto/status/2093624029504745541].
- **Anthropic's internal merge block.** The post says "any finding" and doesn't say whether Nits count.
- **Cloudflare.** Whether a break-glass approval survives findings posted later, and whether a reviewer failure blocks.
- **Vercel and DoorDash primaries.** Vercel returned 404 twice; DoorDash was read only through a ZenML summary [S].
- **Greptile and Codex.** Their docs say nothing on replies to findings or on failed reviews.
- **Not found on these points:** Graphite, Sentry, Linear, Shopify, Ramp, Meta and Datadog.
- **CodeRabbit.** The wording above is the fetch tool's paraphrase.

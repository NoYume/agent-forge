# Research

Notes behind the design of this setup, gathered by research agents and saved as they returned them. Where a note was corrected or shortened afterwards, its first lines say so. The first nine date from 2026-12-15. The next seven date from 2026-12-18 and check the design of the reviewer, its eval and trusted checks (`docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`). One dates from 2026-12-19. Five date from 2026-12-20 and check the review workflow's plan (`docs/superpowers/plans/2026-12-20-review-workflow.md`). Two date from 2026-12-21, for the design of the review's later rounds. One of them was measured in this repo and not returned by an agent. Two date from 2026-12-25, for the design of the verifier. Two more date from the same day, for the design of the lint loop. One of them was measured in this repo, and its last section was added on 2026-12-27. The other six `lint-loop-*` notes date from 2026-12-27 and check that design and its plan. `sources/links.md` lists every link they cite.

| Note | Covers |
| --- | --- |
| `notes/harness-config-locations.md` | Where Claude Code, Codex, Antigravity and OpenCode read instructions, skills and config, and what breaks with symlinks |
| `notes/claude-code-hooks-and-config.md` | Hook failure behaviour, memory loading, plugin pinning, Claude Approvals, `/eval-builder` |
| `notes/claude-code-permission-and-pin-syntax.md` | Permission rule paths, marketplace `ref` pins, `onFailure` |
| `notes/review-practices-first-pass.md` | Anthropic's review post and Lauren Tan's posts, checked against the sources |
| `notes/company-review-pipelines.md` | How Anthropic, OpenAI, Cursor, Vercel, Rootly, Cloudflare and others build review agents and decide when a person reviews |
| `notes/engineers-review-loops.md` | pstack's loop as its files define it, and what named engineers say they do |
| `notes/reviewer-evals-and-escalation.md` | Benchmarks, building an eval set from a repo's history, risk tiers, repos CI can't prove |
| `notes/buy-vs-build-reviewers.md` | What CodeRabbit, Greptile and similar tools do beyond reading a diff, and their prices |
| `notes/retry-2026-12-15.md` | A second attempt at every source the notes above could not read, with corrections to them |
| `notes/github-check-and-environment-facts.md` | What GitHub documents about environments on a Pro plan, check sources in rulesets, apps on a personal account and `pull_request_target` |
| `notes/code-review-and-eval-builder-facts.md` | What Claude Code's docs say about running `/code-review` headless and in CI, and about `/eval-builder` |
| `notes/reviewer-ci-isolation.md` | How teams isolate a review agent that reads untrusted PRs in CI, and where they disagree about `pull_request_target` |
| `notes/check-source-trust.md` | How merge-policy tools prove a required check came from the right source, and why a comment can't hold a record |
| `notes/reviewer-findings-disputes-override.md` | What blocks a merge, who settles a disputed finding, how an owner overrides, and how re-reviews are scoped |
| `notes/reviewer-eval-practice.md` | How teams build and run an eval for a review agent, and what `/eval-builder` will and won't conclude |
| `notes/x-posts-review-practice-retry.md` | The X posts the four notes above could not read: what Cherny, Cat Wu, Thariq, Steinberger and Tan say about review, and two Claude Code team posts they link |
| `notes/review-thread-resolution.md` | Which review agents resolve their own threads, and which token GitHub lets do it |
| `notes/review-workflow-github-facts.md` | What GitHub documents about Dependabot runs, reruns, skipped and cancelled checks, concurrency, check-run limits and artifacts |
| `notes/review-workflow-job-structure.md` | The jobs gh-aw, codex-action, claude-code-action and other open-source review tools put around the model, their caps, their text checks and how they pin a CLI |
| `notes/review-workflow-replies-and-reruns.md` | What shipped reviewers do with a reply, a sign-off, an unanswered finding, bot PRs and a run in progress |
| `notes/review-workflow-company-practice.md` | 39 company write-ups read for nine points: stages around the model, failure, re-review, volume, override, rule files, bot PRs, rollout and results |
| `notes/x-posts-review-workflow-2026-12-20.md` | X posts since June 2026 from Tan, Cherny, Thariq, Steinberger and Lopopolo, ClawSweeper's files and pstack as installed |
| `notes/later-round-review-scope.md` | What review products read on a later push, what a review of only the new changes misses, and how often reviewers raise new problems in unchanged code |
| `notes/finding-line-readings.md` | The 19 findings whose line number could mean two lines, and which one was right. The cases are in `notes/finding-line-readings.jsonl` |
| `notes/verifier-practice.md` | Who runs a verifier that is separate from the author, whether it blocks a merge, what has been measured, and what fits a repo of scripts, config and prompts |
| `notes/verifier-isolation.md` | How to run a PR's code in CI without giving it a credential, what GitHub's and Claude Code's docs allow, published attacks, and how to trust the recorded result |
| `notes/repeated-mistakes.md` | The 26 kinds of mistake that happened at least twice in this repo's first 97 PRs, which of them a check could find, and what each check found when it was tried on old and new code |
| `notes/lint-loop-practice.md` | When other teams turn a review finding into a check, how they prove and remove one, what has been measured, and which tools work for bash, jq, workflows and Markdown |
| `notes/lint-loop-fact-check.md` | Every outside claim in the lint loop's design, and the main numbers of the practice note, checked against the raw sources, with the corrections |
| `notes/lint-loop-tan.md` | What Lauren Tan's lint rules are, how pstack and React's compiler lints apply them, and which of them carry over to bash |
| `notes/lint-loop-failing-calls.md` | Tools and studies that make one call fail at a time to find bad error handling, and what they say about the lint loop's first check |
| `notes/lint-loop-guard-comparison.md` | Who compares an old filter with a new one, how to judge a command, which forms the guard's generated commands miss, and why the judge has to be zsh too |
| `notes/lint-loop-ci-scope.md` | What teams run on a PR and what after the merge, how long it may take, how many runs prove that a check isn't flaky, and how a check passes by looking at nothing |
| `notes/lint-loop-agents-and-checks.md` | How agents react to a check's message, how they get round checks, what happens to exceptions, and what loops from reviews to checks have reported |

## How far to trust them

- Blog quotes came through a fetch tool that summarises, so the wording is relayed. X posts and the local pstack files were read as raw text.
- The first seven notes were written while X search was rate-limited and several pages returned 403 or 404. `notes/retry-2026-12-15.md` went back for every one of those sources, over five rounds on 2026-12-15 and 16, and read them all. Where it disagrees with an earlier note, it is right; the earlier notes are kept as the agents returned them.
- A few questions stay open because nothing published answers them. The retry note lists them under "Read, but the source doesn't answer".
- Talk quotes are from YouTube's auto-generated captions, so spellings are the captions' own.
- Vercel's and DoorDash's posts were read from archive copies, because the live pages still refuse.
- No source documents review practice for agent-written robotics control code. LeRobot, Isaac Lab and PX4 are the nearest.
- The four 2026-12-18 research notes mark each quote as read raw or relayed. The two fact notes quote docs pages only.
- X keyword search was broken on 2026-12-18, so `notes/x-posts-review-practice-retry.md` rests on each person's latest 40 posts. Most of the earlier six months stay unread for Thariq, Steinberger and Tan.
- The four `review-workflow-*` notes of 2026-12-20 read their sources raw, with `curl` or `gh api`, and say so per item. GitHub's docs disagree with themselves on Dependabot runs, and document nothing about what a rerun or a cancelled run shows in the merge box. The plan's first task tests those.
- On 2026-12-20 the X reading tool failed with a sign-in error on every call. `notes/x-posts-review-workflow-2026-12-20.md` read timelines through a mirror and confirmed each post through X's embed endpoint, which cuts a long post at about 280 characters. Keyword search ran for no one, and Steinberger's replies and Tan's replies from June to September stay unread.
- The two `verifier-*` notes of 2026-12-25 are the background for project 3, the verifier. None of the setups they describe was run. `notes/verifier-practice.md` corrects `notes/company-review-pipelines.md` on two points: CodeRabbit and Factory now run a PR's code too, and Factory and Ramp have published how they check changes.
- `notes/lint-loop-practice.md` read its sources through a fetch tool that returns extracts, so check a quote against the page before relying on its wording. `notes/lint-loop-fact-check.md` has read the most important ones raw, and its corrections are in the note. The other `lint-loop-*` notes of 2026-12-27 mark each source as read raw, extracted or seen in a search result. Most of the studies they cite are preprints of 2026. The findings in `notes/repeated-mistakes.md` were sorted by hand, and the counts marked "about" could be off by a few.
- Each note ends with its own list of what it could not confirm.

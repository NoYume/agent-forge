# Research

Notes behind the design of this setup, gathered by research agents and saved as they returned them. The first nine date from 2026-12-15. The last seven date from 2026-12-18 and check the design of the reviewer, its eval and trusted checks (`docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`). `sources/links.md` lists every link they cite.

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

## How far to trust them

- Blog quotes came through a fetch tool that summarises, so the wording is relayed. X posts and the local pstack files were read as raw text.
- The first seven notes were written while X search was rate-limited and several pages returned 403 or 404. `notes/retry-2026-12-15.md` went back for every one of those sources, over five rounds on 2026-12-15 and 16, and read them all. Where it disagrees with an earlier note, it is right; the earlier notes are kept as the agents returned them.
- A few questions stay open because nothing published answers them. The retry note lists them under "Read, but the source doesn't answer".
- Talk quotes are from YouTube's auto-generated captions, so spellings are the captions' own.
- Vercel's and DoorDash's posts were read from archive copies, because the live pages still refuse.
- No source documents review practice for agent-written robotics control code. LeRobot, Isaac Lab and PX4 are the nearest.
- The four 2026-12-18 research notes mark each quote as read raw or relayed. The two fact notes quote docs pages only.
- X keyword search was broken on 2026-12-18, so `notes/x-posts-review-practice-retry.md` rests on each person's latest 40 posts. Most of the earlier six months stay unread for Thariq, Steinberger and Tan.
- Each note ends with its own list of what it could not confirm.

# Research

Notes behind the design of this setup, gathered on 2026-12-15 by research agents and saved as they returned them. `sources/links.md` lists every link they cite.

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

## How far to trust them

- Blog quotes came through a fetch tool that summarises, so the wording is relayed. X posts and the local pstack files were read as raw text.
- The first seven notes were written while X search was rate-limited and several pages returned 403 or 404. `notes/retry-2026-12-15.md` read most of those sources directly later the same day. Where it disagrees with an earlier note, it is right; the earlier notes are kept as the agents returned them.
- After two retries, these are still unread: the X timelines of Armin Ronacher, Thibault Sottiaux and Alexander Embiricos, and YouTube's own subtitles for Lauren Tan's talk (her quotes come from the organiser's auto-captions).
- Vercel's and DoorDash's posts were read from archive copies, because the live pages still refuse.
- No source documents review practice for agent-written robotics control code. LeRobot, Isaac Lab and PX4 are the nearest.
- Each note ends with its own list of what it could not confirm.

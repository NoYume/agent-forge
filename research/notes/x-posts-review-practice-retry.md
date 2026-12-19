# X posts on review practice, retried

Research agent report, 2026-12-18, saved as returned. The four research notes of the same day could not read X because of a rate limit. This is the retry after the wait: the latest posts of Boris Cherny, Cat Wu, Thariq Shihipar, Peter Steinberger and Lauren Tan, read for what they say about disputed findings, blocking, sign-off, testing a reviewer and isolating one in CI. "Your already-read" posts are the ones the earlier notes cite.

None of the five says on X who settles a disputed AI review finding; the only direct answers come from two Claude Code team blog posts linked from a post Boris reposted. X keyword search was broken, so I read each person's latest 40 posts instead, which leaves most of the six-month window unread for Thariq, Peter and Lauren.

I used all 12 X requests: 2 searches (both failed), 1 profile, 5 timelines, 4 thread reads. No X request returned a 429.

**Handles.** @bcherny is confirmed from the profile (Boris Cherny, bio "Claude @anthropicai"). The other four are confirmed only by the display name on their timelines ("cat", "Thariq", "Peter Steinberger", "lauren"); I did not spend requests on their profile pages. Cat Wu's posts say she left Anthropic on Oct 30 and joined OpenAI, and Thariq's indicate he now works on Codex.

## Relevant posts

**Boris Cherny**

- Oct 16, 2026, https://x.com/bcherny/status/2111158313463525518 (raw). Bears on Q3.
  "I could not imagine being productive without Claude Code Review. It runs on all of my PRs, and catches almost every bug before it goes it. This is a piece of the secret sauce that lets the team and I move so quickly while raising the quality bar"
- Nov 23, 2026, https://x.com/bcherny/status/2124961485801836573 (raw, three-post thread). Bears on Q2 and Q3.
  - "A year ago we launched Opus 4.5, the first model to write 100% of my code. Shipping PRs hasn’t caught up, so today we’re launching Claude Ship in beta for Team and Enterprise. I use it all day every day and can’t imagine shipping without it."
  - https://x.com/bcherny/status/2124961487454384442: "It multiplies my velocity. I don’t need to wait around for code review or babysit PRs, and the results are better. Code Review looks for bugs, PR Steward works on fixes and failing checks, and Claude Approvals approves what your team’s policy allows (the last two are in beta)."
  - https://x.com/bcherny/status/2124961488691740941: "Anyone can use /ship. If you’re on a Team or Enterprise plan, your admin can turn on Claude Ship per GitHub repo. I’d start with one repo and run Approvals in observe mode until you trust it."
- Dec 9, 2026, https://x.com/bcherny/status/2130810200756281351 (raw, a repost cut off by X). Bears on Q3.
  "RT @ClaudeDevs: From June to October we merged 7x as many changes across Claude Code and our apps, while our revert rate fell by two thirds…"
  Its link card points to the claude.dev post "Our PRs doubled every 45 days. Here's how code review kept up."
- Oct 15, 2026, https://x.com/bcherny/status/2110791698611855624 (raw). Bears on Q5 only in general; it is about a red-teaming contest, not a review agent in CI.
  "Over the last few years, we have made significant progress on prompt injection for Claude models. As agents do more, it is increasingly urgent that we solve it across the industry."

**Cat Wu.** Nothing relevant in 40 posts (Jun 26 to Nov 5).

**Thariq Shihipar.** Nothing on review in 40 posts (Nov 27 to Dec 19). Two relayed items from third-party mirrors, neither with a post URL:
- lurkbird.com/trq212, quoting Lauren's adversarial-review post (AI Coding Weekly dates the exchange to the week of Nov 9, 2026). Bears on Q4.
  "this is basically the bitter lesson at work the smartest models will need fewer and fewer tokens, they won't need to verify their work or check it for bugs, they will just be right"
- threadreaderapp.com/user/trq212, a search snippet cut mid-word, date unknown. Bears on Q3.
  "Asking Claude to quiz me about the change after giving me a bunch of context helps me understand what happens. I only merge after I pass the quiz perfectl"

**Peter Steinberger.** His latest 40 posts (Dec 15 to 18) are nearly all reposts, nothing relevant. Two older items, both outside the six-month window:
- May 14, 2026, https://x.com/steipete/status/2054850632067019173 (raw). Bears on Q1 (rounds).
  "Wrote a skill that runs codex /review in a loop until there's no booboos anymore. Caveat: It won't fix system architecture for ya, so you still need BRAIN as master model. https://t.co/0Z6iJnCqCX"
- Apr 29, 2026, no post URL (relayed, as quoted by techmeltd.com). Bears on Q1.
  "codex now runs on each commit we land, reviews it—and if a booboo is found, a new codex spins up and (if still relevant) makes a PR for the fix. Then a review agent spins up. If an issue is found, another agent will fix the issues. (up to 5 loops)."

**Lauren Tan.** Nothing new in 40 posts (mostly Dec 9 to 18). The lurkbird mirror relays an adversarial-review post that is probably your already-read 2117437607940681849; I could not confirm they are the same post:
"maybe a hot take but i now consider adversarial reviews mostly a waste of tokens. far better to use those tokens on empirical combined with formal verification. i have updated pstack to use the interrogate skill less, and eventually i think i may remove it altogether i have found very little value with code review in the abstract, agents tend to just get lost in the nitpicks and yagnis"

**Linked blog posts.** These are not X posts and not by the five. The quotes are relayed through a fetch tool, so check them against the page before citing.

"How the Claude Code team does code review", Addy Osmani, Morgan Westlee Lunt and Qing Wang, Oct 15, 2026, https://claude.dev/blog/solving-code-review-at-anthropic/
- "Every finding has to be answered. You either fix it or resolve the thread with a reason."
- "After three rounds, the reviewer asks the author to step back and reconsider the approach."
- "A PR can't merge while any finding from the bug review or the security review is still open."
- "An agent's approval never counts as a person's, either."
- "An approval covers one specific commit. If new commits land that the system can't vouch for, like an agent's push or a merge someone resolved by hand, the approval has to be given again."
- "Some paths always need a person, anything owners have listed as sensitive and any CI workflow file."
- "The team collected past PRs that caused incidents, with their fix-forwards and reverts, and had engineers who know that code confirm each bug and where it lived. The reviewer runs against that set daily."
- "We sort every comment the reviewer leaves by how the person on the PR responded: they fixed it, said it was wrong, said the behavior was intentional, or decided it didn't matter."
- "We also run the reviewer on PRs we know are clean and count how often it reports something that would have led someone to make a harmful change."
- "`REVIEW.md`, written by code owners, tells the reviewer what matters in their part of the code."

"Our PRs doubled every 45 days. Here's how code review kept up.", Mohamed Hegazy, Dec 8, 2026, https://claude.dev/blog/our-prs-doubled-every-45-days/
- "If they are green, the change goes in with one human in the loop, which means it has been looked at by just one person. Usually that is the person who instructed Claude to build the change in the first place."
- "By early November, 96% of our changes across our web and desktop, mobile and CLI repos went in with one human or fewer, and about a third went in with no human review at all, where policy allows."
- "And later rounds focus on the new changes, without reopening findings that were already closed."
- "We have established eval baselines that tell us when there is a problem. When there is, we go look at the problem and update our classifiers."

## What the posts support, per question

1. **Who settles a disagreement, and round limits.**
   - Supported, blog only: the author fixes the finding or resolves the thread with a reason, and later rounds do not reopen closed findings. No person arbitrates and no escalation step is described.
   - Round limits differ: the Claude Code team caps at three, Peter's April post says up to five loops, and his May skill loops until the review is clean.
   - Against: Lauren (relayed) calls adversarial review mostly a waste of tokens and prefers empirical and formal verification; Thariq (relayed) agrees.
2. **Blocking, and a review that fails to run.**
   - Supported, blog only: open bug-review or security-review findings block the merge.
   - Boris's posts say only that Approvals "approves what your team’s policy allows".
   - No source says what happens when the review errors or times out.
3. **Human override and sign-off.**
   - Boris runs Code Review on all his PRs and no longer waits for human review. He does not say how often he reads agent-written code himself.
   - Blog: low-risk changes need one human, usually the person who prompted the change; about a third merge with none; an agent's approval never counts as a person's; new commits void an approval.
   - Thariq (relayed) merges only after passing a quiz Claude writes about the change.
4. **Testing the reviewer.**
   - Blog: a daily eval built from past incidents and reverts, a clean-PR run to count harmful false positives, and noise measured by how people respond to comments.
   - Boris advises running Approvals in observe mode first.
   - Nothing on testing a REVIEW.md or CLAUDE.md change, or on lint rules grown from findings.
5. **Prompt injection, isolation, permissions.**
   - Nothing specific to a review agent in CI. Boris's Oct 15 post is general, and the fetch tool reported that neither blog post mentions injection, sandboxing, permissions or forks.
   - The nearest control is that CI workflow files always need a person.

## Could not read

- **X search, both attempts.** `ok: false`, code `UPSTREAM_BROKEN`, message "OpenCLI finished but returned no items". A call between them never reached X: "opencli is temporarily paused after UPSTREAM_BROKEN; retry later", `retry_after_seconds: 116`. So no keyword search ran for anyone.
- **Web reader, not X.** `agent-reach web read https://korrents.com/u/peter-steinberger/views` returned code `RATE_LIMITED`, message "HTTP 429", from the Exa backend, with no wait time given. The Jina backend was skipped as "jina is temporarily paused after UPSTREAM_BROKEN; retry later", `retry_after_seconds: 118`. I stopped web reads there. I did make three more X thread reads afterwards, because the 429 came from the web channel; none was limited.
- **Full text of two reposts.** The ClaudeDevs post Boris reposted and the @build review guide Lauren reposted (https://x.com/poteto/status/2132686599775539602) are cut off by X. A thread read on the repost ID returned only the truncated text.
- **Boris's replies.** The thread reads of his Claude Ship and Code Review posts returned 50 replies each, none by him.

I saved scratch copies of tool output under /tmp while working and deleted them at the end.

## Second attempt at keyword search

Added after the report above. A second agent tried the keyword search again later on 2026-12-18, once the tool's own pause had passed. `from:poteto review since:2026-06-18` failed twice, 150 seconds apart, with the same `UPSTREAM_BROKEN` error ("OpenCLI finished but returned no items"). The agent stopped there and ran none of the other five searches. The error can't tell a broken search from an empty one. No further retry was made, because this is not a rate limit and waiting doesn't clear it.

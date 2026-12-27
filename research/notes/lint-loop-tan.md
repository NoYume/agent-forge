# What Lauren Tan says and does about turning corrections into checks

Research agent report, 2026-12-27, for [the lint loop's design](../../docs/superpowers/specs/2026-12-27-lint-loop-design.md), which says which of its proposals were taken. It checked the design's first version. Lauren Tan is @poteto, the author of pstack. She worked on the React Compiler at Meta and now works on Grok Bot at SpaceXSI, which bought Cursor.

**[R]** means I read the raw text, **[E]** that I read somebody's summary or paraphrase, **[S]** that I saw it only in a search result. Her talks and interviews are machine transcripts. They write "lit rules" for lint rules and "graphbot" for Grok Bot, so a quote from them can be off by a word.

**[R, screenshot]** means I read a post or reply on X from screenshots supplied by the owner. Those have a date and no link.

## The short version

Her practice supports the idea of the loop well. Since August she has said the same thing in talks, interviews, pstack and many posts: when you correct an agent, turn the correction into something the code enforces. She has also described a routine close to the design's: agents read all commits for shortcuts, and she adds lint rules and fixes the old cases. She supports the message that names the fix, the proof on a real past mistake, a human's approval for each exception, collecting mistakes before acting on them, and comparing old with new behaviour.

It doesn't support five of the design's choices as they stand:

- **One new check for ten merged PRs.** pstack's `/correct` says to fix the most frequent kinds now, one commit each.
- **Exceptions without an expiry date.** `/correct` asks for a date. She gives no reason for it anywhere I looked.
- **No pattern rules.** Lint rules are her main tool. But hers ban a thing by name, which takes no judgement, and the rules that failed in this repo's trial had to judge.
- **A test before a pattern rule.** `/correct` puts them the other way round. A post of hers from October puts both on one level, so this one is weak.
- **A line in `REVIEW.md` that nobody tests.** She wants the written rules that remain to prove that they help.

Two PRs as the trigger has the support of `/correct` and one interview. In her own posts she doesn't wait: "every nit and every annoyance" has to become a constraint.

The first check also skips her first question, which is step 4's first question too: can the code be changed so that the mistake can't be written? Setup already has a helper that tells "no" from "the call failed". The gate's scripts don't, and the design doesn't say why.

What she offers is experience, reported by herself, from a TypeScript app with a large team. She has published no measurement that shows the lint rules caused her results, and no number of rules or of CI minutes.

## Where this comes from

| Source | Date | Read |
| --- | --- | --- |
| [Workshop](https://www.youtube.com/watch?v=PaPpyQocMww) ([transcript](https://sozai.app/transcript/spacex-ai-engineer-lauren-tan-part-1/)) | 12 Aug 2026 | [R] |
| [Talk "how i shipped 2,500 PRs"](https://x.com/poteto/status/2102050467505430555), 38 minutes, on X | 21 Sep 2026 | only through [a blog post](https://redreamality.com/blog/lauren-tan-poteto-trust-before-parallel/) [E] |
| [Interview with another author of skills](https://sozai.app/transcript/lauren-tan-30-ai-agents-ship-prs/), Matt Pocock as far as I can tell | about 1 Oct 2026, since he says the talk above was about ten days old | [R] |
| [pstack `/correct`](https://github.com/cursor/plugins/tree/main/pstack) and the rest of pstack 0.15.51 | `/correct` added 3 Oct 2026 | [R] |
| [Talk "All Code Is Slop (Except Mine)"](https://www.youtube.com/watch?v=O_zcc6Xl12g) | published 14 Nov 2026 | [R] |
| [Y Combinator interview](https://sozai.app/transcript/rise-of-ai-coworkers/) | Nov 2026 | [R] |
| [Latent Space, Grok Bot 1.0](https://lspace.beehiiv.com/podcast/s/latent_space_the_ai_engineer_podcast/deep_dive_on_grok_bot_1_0_lauren_tan_matt_palmer_spacexsi) (the [podcast's own transcript](https://rss.beehiiv.com/podcasts/transcriptions/01a23f49-35b8-7e4b-966e-e7154afe9eb1.vtt)) | 4 Dec 2026 | [R] |
| [Syntax 1064](https://syntax.fm/show/1064/stop-writing-markdown-for-your-ai/transcript) | 16 Dec 2026 | [R] |
| Her last 200 posts on X, back to 14 Nov | to 27 Dec 2026 | [R] |
| More posts and replies on X | 27 Aug to 10 Dec 2026 | [R, screenshot] |
| [poteto/noodle](https://github.com/poteto/noodle), her own Go project with a linter written in shell | Mar 2026 | [R] |

## Findings

### When a correction becomes a check

She says two things. Mostly it's every time, and in two places it's a repeat.

For a mistake that she corrects herself, it's every time. "every time we correct our agents, it turns into one of these deterministic checks or we think about how to categorically eliminate that problem in the code" (talk, [9:08](https://www.youtube.com/watch?v=O_zcc6Xl12g&t=548s)) [R]. On Syntax: "every time I see a failure mode from an agent, I go off and add a lint rule or I refactor some APIs" (1:13) [R]. In the workshop she calls a review comment that has to guard a rule of the codebase "a code smell", every time it happens (46:29) [R]. Her most liked post on this says: "whenever you find yourself correcting your agent, tell it to "shift left"" ([20 December](https://x.com/poteto/status/2134680206749352047)) [R].

Other posts go further. On 12 October: "every nit and every annoyance you've ever seen, every mistake and bad pattern you observe from agents, needs to turn into a constraint, or the agents will just keep repeating those same mistakes like a virus in your code." On 1 November, about a game she wrote as a side project: "every time i found an issue in the code i asked bot to make a lint rule against it". That was about 1,150 PRs in four days [R, screenshot].

For mistakes dug out of history, she has said both. On 27 August she described agents that "constantly look through all the commits going into our codebase to look for code smells and shortcuts taken by agents. then i add those as lint rules and fix existing cases", with no word about a repeat [R, screenshot]. The limit of two came with `/correct` in October. It reads commits, reverts and review comments, groups them into classes, and says: "A class counts once it has happened twice." [R] In the October interview she says: "if it was a one-off incident, it's fine. You know that maybe there's nothing to fix there", and that the sign to act is that "multiple agents are are having the same issue" (49:53) [R]. An older skill in noodle says the same about notes: record patterns, not incidents [R].

`/correct` has a third rule, and the design lacks it. When the operator corrects the agent, the agent fixes the mistake and adds the rule to a table. "If the rule was already there and nothing enforces it, that's a repeat, so fix it at the highest level in the same change." [R] So a written rule that gets broken needs no second mistake.

She gives no evidence for the number two. The commit that added `/correct` ([9511e60321](https://github.com/cursor/plugins/commit/9511e60321)) doesn't explain it either [R].

### In what order she picks a remedy

`/correct` has four levels [R]:

1. Architecture: "Give each piece of state one owner and each task one supported way." Delete old ways and dead code that an agent would copy.
2. Types, "so the bad state can't be written. If bad code still compiles, add a lint or CI check whose error names the file, type, or function to use instead."
3. A test of the behaviour.
4. Docs or agent rules, "only for judgment calls. Nothing fails when an agent skips them."

The guide adds: "Human review isn't on the list." [R] The agent's reply has to say, for each class, "why a higher level didn't work" [R].

The talk has the same order, with prose last (1:32) [R]. In the workshop she calls architecture "the strongest level of enforcement because agents just love to copy existing patterns" (42:41), and says of rules, skills and Bugbot: "I like to layer them, but I don't I don't like to rely on them as the only source of enforcement" (45:18) [R].

The order between a lint rule and a test isn't firm. On 16 October she gives four levels: the codebase, then "static analysis: lint rules, tests, CI, verification", then prose ("use it minimally"), then human review, "the hardest to scale". Lints and tests share a level there. On 13 October she writes that "agents are very capable at writing lint rules for most things, and you can refactor your code (eg use types and other ways to enforce invariants) so that it can be statically checked. of course there will be some things that can only be checked at runtime". And on 5 November, about all the layers: "none of these catch everything on their own, but layered  together, they catch a lot more and shrink what's left for you to review" [R, screenshot].

Hooks have no place in her order. I found one in noodle. It blocks `sleep` and names what to use instead [R].

### What makes a good rule

It bans something outright. "anything that requires nuance to use well often leads to slop" (talk, 5:18) [R]. Her examples all ban by name or by place: `useEffect` in product code, except inside a few APIs of their framework, imports between two folders, comments unless they link a URL, and memory allocation in files whose name ends in `.hot` [R]. A linter decides each of them without understanding the code.

The ban works because one allowed way is left. On 30 August: for a note that says "always use the new X package instead of the legacy Y API", "you're better off adding a lint rule forbidding new uses of Y + completing the migration so X is the only way forward" [R, screenshot].

She also warns against rules that are only a list of accidents. On Latent Space (28:41 to 30:03) one of the others describes asking a skill to note a bug so it never comes back, and ending up with "a list of bugs", and calls that overfitting. She agrees and says of her own skills: "where you start listing the very concrete accidents that did happen. You can start there, but then I try to extract it into something higher level." The transcript doesn't name the speakers, so who says which line is my reading. She means skills there, not lint rules [R].

### What makes a good message

It names what to use instead. `/correct`: the error "names the file, type, or function to use instead" [R]. In the talk: "good and very helpful error messages telling the agent to fix the root cause, the real problem, uh rather than just patch around it" (8:23) [R]. I found no wording from Grok Bot's code, which isn't public.

Her shell linter in noodle prints three parts: `Violation:`, `Fix:` and a line that points to the principle behind the rule [R]. She has measured none of this, as far as I can find.

### How she proves a rule

For checks she asks for one thing: "Prove each new check fails on a real past mistake." [R] `/no-prose` asks for the same, "on a real violation" [R].

She says more about formal checks, in a skill she added on 18 October: "A check that you have never seen fail proves nothing. Show each property failing on a broken variant of the code it guards" [R]. The [skill that maintains them](https://github.com/cursor/plugins/tree/main/pstack/skills/maintain-formal-verification-skill) covers later changes too: "the check can now pass on a description that has lost the ability to fail. Break the new code the way the property guards against […] and confirm that the check catches it." [R]

I found nothing about false alarms, about counting hits on today's code, or about cases written by somebody who hasn't seen the check. The design asks for all three.

Her own repo shows what happens without a test of the linter. The fourth rule in [noodle's `lint-arch.sh`](https://github.com/poteto/noodle/blob/main/scripts/lint-arch.sh) (line 147) runs `if rg -n … 2>/dev/null; then`. When `rg` is missing or fails, the condition is false and the rule reports nothing [R]. I ran that construction with a tool that doesn't exist, and it passes without a word. The CI job installs only `tmux`, and the package list of GitHub's Ubuntu image doesn't show ripgrep, so the rule has probably never run in CI. I couldn't check that in the logs. It is the mistake that the design's first check looks for: a failed call taken for "nothing found".

### Existing violations

Stop new ones first, then clean up: "start with a lint rule to prevent new occurrences of anti-atterns and then clean up those uh old patterns as well" (talk, 15:13) [R]. `/correct`: "If the pattern is already common, fail only when a change adds more." [R] Old code matters to her because agents copy it: she fixes existing cases "because agents love copying what is already there" (27 August). For a migration she would "create a lint rule to block new usages of the old pattern to stop the bleed, then open PRs to rewrite all previous patterns to the new one" (13 October) [R, screenshot]. On 20 November she [recommended](https://x.com/poteto/status/2123898792487576021) a prompt by Matt Pocock that bans comments with "a ratchet approach", so that the count may only fall [R].

### Exceptions, expiry and approval

`/correct` has one sentence: "Exceptions go on the offending line with a reason, an expiry date, and a human's approval." [R] That sentence was there from the first version. I looked for a reason for the date in the commits, the guide, the talks and her posts, and found none. She doesn't mention expiry anywhere else.

Two other parts of pstack say more about when an exception is right:

- The agent that hunts comments lets a lint suppression live "only when their rule is faulty, pedantic, or style-only". When the rule "catches real bugs or protects correctness or safety", the suppression goes [R].
- The playbook for unattended work says: "Anything that loosens a gate, such as a raised budget or an allowlist entry, needs a verifier's proof and then your fresh countersign, because the owner is the one who wants green." The owner there is the agent whose PR it is. It goes on: "A disabled or soft-failed check always comes out, because it stops guarding every case." [R]

Noodle's linter has no exceptions at all [R].

### How she stops agents from gaming a rule

She makes the right way the shortest one: "the shortest path is the best path" is a principle of her framework, because agents "like to take shortcuts" (workshop, 43:46) [R]. She takes away places to excuse a shortcut. Comments were banned because a comment "gives an agent the an escape hatch to justify not doing the right thing because it's hard" (talk, 8:23) [R]. pstack names the usual ways to hide a fault: "Guards, retries, swallowed errors, clamped values, and discarded state" [R]. And somebody other than the author approves anything that loosens a gate.

On Syntax a host brings up people who switch ESLint off for a line. She doesn't answer that point [R]. I found no figure for how often agents get around her rules.

### When a rule goes

"Drop a rule once its mistake can't happen." [R] That's all pstack says. From React there is one example: she [removed a rule](https://github.com/facebook/react/pull/34703) because it "doesn't actually lint anything useful" [R].

Prose goes as soon as a check replaces it: "Verify each new check fails on a real violation, then delete the replaced prose completely. Never leave duplicate prose beside the check." But "Keep operational, risk, and policy guardrails until real enforcing code exists and passes verification." (`/no-prose`) [R]

The text that remains has to earn its place. On [7 December](https://x.com/poteto/status/2130046873268334977) she writes of rules and skills: "these need to be eval-ed so you can rigorously confirm if they actually improve outcomes or not". Her [prompt of 3 December](https://x.com/poteto/status/2128595523787431957) says how. Sort each written claim into three kinds: it restates code (delete it), a machine can enforce it (convert it, then delete the text), or it needs judgement (keep it if it's short). Then do one or two real tasks with all of the text, with part of it and with hardly any, three runs each. The judge doesn't know which is which, and the rule for keeping the text is fixed before the first run. "Turn any recurring failure modes into tests or lints, not new prose." [R]

### How often, and by whom

In the interview she describes an agent that looks for bad patterns all the time and doesn't fix them: "I tell it to append it to a document and then every couple of days I look at it and I see actually these are all the same thing". She compares it to a buffer or a queue, which makes you think about the big picture (47:08) [R]. At her team's October rate of 11,000 PRs a month, two days are some 700 PRs.

The replies of 27 August describe the same work: a skill that "goes through all the commits to the grok bot codebase and checks if we let any slop or perf regressions in" [R, screenshot]. To start in another codebase, her post of 16 October tells the agent to read the owner's chat messages and review comments, then past transcripts "to learn how i steer agents", then to run `/correct` "on past commits to find the most common pitfalls agents fall into", and to "back the plan with real data". On 18 November she calls `/correct` "a shortcut to make your agent reflect on its mistakes and then build the deterministic checks for you" [R, screenshot].

On 5 December she published [samwise](https://x.com/poteto/status/2129302748898484386), a bot with "a regular routine". [Its page](https://x.ai/bot/XVhPCRTLUKviN4Lr4-AlP) says it "turns every weed it pulls into a rule so it can't grow back" [R]. Its instructions aren't public.

`/correct` has no limit on the number of checks: "Then fix the most frequent classes now, one commit each." [R]

### How many rules, and what they cost

She never gives a number. She says "a ton of constraints and CI" (workshop, 35:06) and "We have a lot of lints for bad patterns that we observe" (44:44) [R].

On cost: "with all those deterministic checks that are running, CI gets very expensive with, you know, lots of pull requests coming in". On a side project she runs no CI, and the agents "just run their own checks before they merge it. And it actually works pretty well" (Syntax, 2:56) [R]. No minutes, no price.

### Checks that run code

Comparing old and new behaviour is in her practice. The refactoring playbook says "Type check and lint are not a pin", meaning they don't hold the behaviour in place, and asks for "an equivalence check: a script that diffs old-vs-new outputs, a recorded baseline replayed against the new code" [R]. Her [list of techniques from 7 December](https://x.com/poteto/status/2130046873268334977) names "differential testing (comparing two implementations)", property-based testing, fuzzing, and mutation testing, "which checks whether your tests would actually catch a bug" [R]. She also wants fixed bugs turned into permanent property tests ([28 November](https://x.com/poteto/status/2126754224843473374), [12 December](https://x.com/poteto/status/2131783153215766591)) [R].

I found nothing on making a dependency fail on purpose. The nearest thing is "Deterministic simulation testing" in the same list, named without a word of explanation.

One note in pstack is about the design's first mistake. The Bugbot triage file says that a fallback for `ENOENT` must stay narrow, because "binary is not installed" is a different situation from "the command ran and failed", and treating both alike hides the true error [R].

### What changed in pstack since 0.15.51

Nothing. Version 0.15.51 is still the newest on `main`. The last commit that touches pstack is [aa9d1dfec8](https://github.com/cursor/plugins/commit/aa9d1dfec8) of 4 December, which added `/no-prose`, and it's in the installed copy. I compared the eight files that matter here, and they are identical [R].

Three older changes are worth knowing:

- [9511e60321](https://github.com/cursor/plugins/commit/9511e60321) (3 October) added `/correct`, with "twice", the expiry date and the approval already in it. [e5136d8241](https://github.com/cursor/plugins/commit/e5136d8241) (15 October) only reworded the step about tests.
- [64fe0147d3](https://github.com/cursor/plugins/commit/64fe0147d3) (5 June) had a fuller version of the order: a state that can't compile, then a lint or a banned API, "then a canonical helper, then a runtime check". It also said to decide for each correction whether it is a one-off or a pattern.
- [08bd59b378](https://github.com/cursor/plugins/commit/08bd59b378) (12 October) cut that text to save length.

### React Compiler and Cursor

These are team practice and only partly hers, but she says where her view comes from. On 10 December: "a lot of what i say is informed by the 6 years i spent at meta working on the react team. prior to agents, we spent considerable effort codemodding and linting against anti-patterns in react that humans would write" [R, screenshot].

In React, a new rule starts in a preset for early adopters (`recommended-latest`) before it reaches the one everybody gets. A component that switches off a React rule is itself reported, with "Remove the ESLint suppression and address the React error". A removed rule stayed for a while as an entry that does nothing, so that configs didn't break. The docs tell users: "you don't need to fix all violations immediately" [R].

Cursor's [post on Bugbot](https://cursor.com/blog/bugbot-learning) (8 April) describes learned rules that start as candidates, become active as signals add up, and are switched off when an active rule "starts generating consistent negative signal" [R]. Those are written rules for a model, not lints. [Cursor's advice on agents](https://cursor.com/blog/agent-best-practices) says to add a rule "only when you notice the agent making the same mistake repeatedly" [R]. I found no Cursor post about custom lint rules for agents.

### How far this is from agent-forge

Her numbers are 11,000 PRs in October, about 227 contributors and about half a percent of PRs reverted (talk, 13:42 to 14:27) [R]. They are her team's own. They come with a new framework, a rebuilt app and heavy testing by agents, so nobody can say what the lints did. The code is TypeScript with a compiler and a mature linter. agent-forge is bash with one owner who signs off each check. Her advice to ban things until CI is "very annoying" for people costs her little, because agents absorb it. Here each check costs Daniel a review.

She sets a limit herself. Adding strict checks too early is like "pour concrete on something that isn't ready to be so rigid" (Syntax, 11:12, about formal verification) [R].

## What it means for the design

1. **Two PRs as the trigger: keep, with one addition** (*The routine*, step 3). A mistake that breaks a rule already written in `AGENTS.md` or `REVIEW.md` should count as a repeat at once. That is `/correct`'s own rule, and it needs no second PR. Under *What the research supports*, say that pstack uses two, that Tan in her own posts acts on every mistake, and that neither is tested. Two is the right side to err on here, because each check costs Daniel a review, while she lets her agents "merge their own pull requests" (Y Combinator, 26:40) [R]. She counts nits too, and the design leaves them out. That can stay, since a Nit costs no round.

2. **At most one new check for ten PRs: change, and it's Daniel's decision** (*What Daniel sees* and step 3). Of the 26 kinds, 20 have no decision yet. A round settles between one and five, so the backlog takes 4 to 20 rounds, or 40 to 200 merged PRs. The review of the whole routine comes after 50. Two changes keep his reading small and still shorten this. Let PR C propose a decision for all 20 in the table, since that costs no check. And let a line in `REVIEW.md` or a "none" with its reason not use up the round. The limit on checks can then stay at one, or go to two while the backlog lasts. Collecting first and acting later has her support. A limit on the number of checks has none: in the game she made a rule for every issue.

3. **Ask first whether a helper removes the mistake: change** (*How a failed call is found*, and PR A). Step 4 puts this first, and so does she, but the design never says why it isn't the answer for its own first check. The material is there. `look` in `agent-repo-setup` returns 1 for "GitHub says it isn't there" and 2 for "the call failed". The gate's `checks` writes the same warning out twice as a comment, at lines 415 and 440: "jq -e exits 1 for false. Any other failure is an error". One shared yes/no helper that stops the script on any other failure would give the fixes of that kind one form. I didn't count how many of the 13 are yes/no questions. It would also make a pattern rule possible that needs no judgement: no `jq -e` in a condition outside the helper. That is how she bans `useEffect`, and it's what she means by refactoring the code "so that it can be statically checked". The check that fails each call stays, because a helper covers only the questions that go through it, and the rest is what she calls things that "can only be checked at runtime". If this was considered and dropped, one sentence with the reason is enough.

4. **No pattern rules for now: keep, and give the narrower reason** (*Not in this plan*). The trial shows that rules which have to judge don't work here: 2 of 16 hits were real. It says nothing about rules that ban a name. As written, the section reads like a stand against her main tool.

5. **A test before a pattern rule: change step 4 a little.** `/correct` puts the lint first, and her post of 16 October puts both on one level, so the difference is small. The split that fits both her practice and the trial is to put a ban that needs no judgement right after the linter setting, then a test, then a pattern rule that has to judge. Correct the line under *What the research supports*, which cites `/correct` for the order without saying that it differs here. Fix the old cases in the same PR, as the design says: she does the same, for the reason that agents copy them.

6. **Exceptions without an expiry date: keep, and add a second look** (*Exceptions*, step 7). One unexplained sentence is weak evidence for a date. A date would also turn CI red on a day when nobody changed anything. But the design only catches an exception that fits nothing any more. It misses one that still fits and whose reason has gone. Step 7 should read each exception's reason again, and ask whether the check itself is wrong or only pedantic there. pstack lets a suppression live in no other case, apart from rules about style. The separate file is fine. She puts exceptions on the line, but she also calls comments an escape hatch, and here the file is what makes Daniel's approval work.

7. **An exception should come with its evidence: small change** (*The message*). Ask for the normal and the failed output in the PR, not only a reason. That is the "verifier's proof" before the countersign.

8. **Keep the old mistakes as tests of the check: change** (*How it is checked*, step 5 and step 7). The design proves each check once, before it's proposed. Her maintenance skill and the silent `rg` in her own linter both show that a check can lose its ability to fail later. The old mistakes should be test cases that run whenever the check, its wrapper or its generators change. A check that is widened under step 7 goes through step 5 again.

9. **A script listed as unstable is a gap: open** (*The first check*, the table). When two normal runs differ, the script is listed, isn't judged, and the job stays green. pstack takes such a check out "because it stops guarding every case". Red, or an exception that Daniel approves, would fit the design's own rule that a check must not be green because it looked at nothing.

10. **Delete the written rule when a check takes over: small change** (step 6). The same PR should remove the line in `AGENTS.md` or `REVIEW.md` that the check replaces, once the check is proven.

11. **Stale documents: open** (*What it can and can't save*, step 4). This is the largest kind without a useful check, with about 32 cases. Her answer is to delete text that restates code, because text that isn't there can't go stale. For that kind, step 4 could first ask her three questions of 3 December: does the sentence restate code, can a machine enforce it, or does it need judgement? It doesn't fit plans and specs, and she calls stray Markdown "kind of an unsolved problem" herself (Syntax, 7:02).

12. **The comparison of the old guard with the new: keep.** It's the equivalence check from her refactoring playbook. When a review finds a new way past the guard, add the kind of spelling to the generator and not just the one command, for the reason she gives about lists of accidents.

13. **The proof in step 5, the message, the removal rules and the protected folder: keep.** The design asks for more proof than she does. Her messages have the same parts. Her rule for removal is one of the design's three.

14. **What her practice can carry: change the wording** (*What the research supports*). She supports the idea, the order and the message. She doesn't support a claim that later findings go down, and the design rightly calls that unknown.

15. **Test a line for `REVIEW.md` before it goes in: change** (steps 5, 6 and 7). The design doesn't ask for it. Step 5 proves checks only, step 6 lets a line go out without proof, and step 7 looks only at checks. The table can't show it either: a good line makes the review find the mistake more often, so a high `reported since` could mean that the line works. The reviewer's eval in `evals/reviewer/` doesn't fill the gap. Its README lists what calls for a new run (model, version, level, cases), and `REVIEW.md` isn't on the list. With five known bugs its margin runs from 23% to 88%, so the effect of one line would not show. A direct test is small. Take the code of both old mistakes before their fix and one healthy PR, and review each three times with the line and three times without. Decide beforehand what keeps the line, for example that the mistake is found more often with it and the healthy PR gets no more Important findings. That is 18 reviews, as many as one run of the eval, which came to $14.28. Three reviews of each show only a large effect. I didn't check whether the eval's tool can run with a changed `REVIEW.md`.

16. **Daniel's own corrections are missing from the routine: open** (step 1). It reads PRs and his comments there, and not his sessions with agents. Her list of 16 October starts with the owner's chat messages, review comments and transcripts, because that is where he corrects agents. A mistake that he catches in a session never reaches the table, and it's the kind that costs him most. The table is public, so only the cause could go in, in new words, and never text from a session.

## What I couldn't find or read

- **The 38-minute talk of 21 September.** I know it only from the blog post, whose author worked from X's captions. According to it, she says that a mistake an agent keeps making can get a lint rule, and that her first reaction to a bad pattern is to write one, stop the bleeding, and let agents clean up later [E].
- **A stream with Matt Palmer on 10 December** ([video](https://www.youtube.com/watch?v=7_kbBlaCQ9k)). YouTube refused its captions, and no transcript site had it. I read only [a Japanese write-up](https://ai-heartland.com/agent/software-factory/). It says: "Don't automate a bad loop", and before adding a rule ask whether a linter or a type could stop the mistake [E].
- **Two more interviews without a transcript**: [MTS, 13 August](https://podcasters.spotify.com/pod/show/mts-production/episodes/Are-Agents-About-to-Replace-Software-Engineering---Lauren-Tan-and-Roshan-Sadanani-e3ncgoe), and [Behind the Craft, 27 September](https://creatoreconomy.so/p/grok-bot-team-14-best-bots-peng-zheng-lauren-tan). Their descriptions mention tests before merging and no lints.
- **All of her replies on X.** Search on X was broken for me, and a thread shows only 50 replies, none of them hers. The screenshots cover posts and replies on lint rules from 27 August to 10 December, and I can't say what they leave out.
- **A remark about the limits of lint rules.** A [Chinese summary](https://redreamality.com/garden/notes/library/how-i-shipped-2500-prs-last-month/), indexed on 1 October, has her saying that weak type systems and lint rules only go so far and that a codebase which can verify itself formally goes further [E]. I couldn't find the post. Hers of 5 November isn't it: it came later, and it warns against expecting too much of formal methods.
- **What her team's rules look like**: their number, wording, false alarms, exceptions and running time. Neither Grok Bot's code nor its framework is public.
- **Any reason for "twice" or for the expiry date.**
- **Anything on failing a dependency on purpose.** I searched pstack, noodle, the transcripts, her last 200 posts and the screenshots.
- Her blog, no.lol, has nothing on lints or agents.

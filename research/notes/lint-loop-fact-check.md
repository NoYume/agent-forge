# Fact check of the lint loop design and its research note

Checked on 2026-12-27 against the raw text: arXiv HTML, the posts' own HTML, one PDF, and the installed pstack 0.15.51. **[R]** means I read the raw text, **[E]** that a tool extracted it, **[S]** that I saw it only in a search result. "Design" is [the lint loop's design](../../docs/superpowers/specs/2026-12-27-lint-loop-design.md) and "note" is [the practice note](lint-loop-practice.md), both as they were before this check. All corrections below were made on the same day.

## The short version

Almost every number is copied correctly. The trouble is in what some of them are said to show. Two statements in the design are wrong as written, and four of its "supported" labels are too strong. A fifth stays, under a heading that also names the limit on other hits.

1. **88.3% against 67.0% is not a share of rules kept.** It is the share of final patches with no violation at all, and the checks that gave the feedback also did the counting. A separate critic model rated both groups the same (30.1% and 29.2% clean).
2. **The 50.8% of useless suppressions comes from 10 projects, not 46.** It is 952 of 1,873. The 46 projects are the ones where suppressions were only counted.
3. **The drop from 8.55 to 0.94 alerts comes almost wholly from the limit on other hits.** The before-and-after test alone gave 7.78. The design's heading credits the test.
4. **The 87% and the 67 of 94 show that model-written checks are often wrong.** Neither study tested whether a second agent's hidden cases help. The 94 had already passed at least two of ten separately generated test pairs.
5. **Agents do suppress true warnings on real code.** The 1.2% holds for made-up modules only. On real functions one agent did it in 181 of 2,430 runs.

The design also leaves out its best support. In the swallowed-errors study, checks that ran the failing path worked where rules about the code's shape didn't. That is the argument for failing calls over pattern rules.

## Each outside claim in the design

| Claim in the design | Source text | Verdict |
| --- | --- | --- |
| "Three systems do it and publish numbers" | VulFix2Rule requires a rule to fire on the old function and stay silent on the fixed one (V1, V2) [R, [paper](https://arxiv.org/html/2612.12464) §4.1]. Autogrep: "Rules are only retained if they detect the original issue but not the fixed version" [R, [original post](https://lambdasec.github.io/AutoGrep-Automated-Generation-and-Filtering-of-Semgrep-Rules-from-Vulnerability-Patches/)]. KNighter: "valid if N_buggy > N_patched and N_patched < T_valid", with T_valid 50 [R, [paper](https://arxiv.org/html/2503.09002v3)] | Imprecise. KNighter asks for fewer reports after the fix, not for silence. A fourth system, QLCoder, also uses the fix pair |
| Alerts 8.55 to 0.94, recall 0.880 to 0.804 | Table 1: "Claude ×12, no verifier" 0.880 and 8.55; "fix pair only (V1–V2)" 0.875 and 7.78; "Claude ×12" 0.804 and 0.94 [R] | Numbers correct, credit wrong. The fix pair took away 0.77 alerts, the hit limits 6.84 |
| "agents kept 88.3% of the rules with checks and 67.0% without" | "We define a final clean patch as one containing zero actionable violations"; Table 2: 265 and 201 of 300 patches [R, [ContextCov](https://arxiv.org/html/2603.00822v2) §4.3] | Wrong unit |
| LintBench: "87% of the failed checks missed the very mistake they were written for" | "Of the generated checks that compile but fail their tests, 87% have false negatives." Table VI: 48.1% report nothing, 38.5% catch some cases and miss others [R, [paper](https://arxiv.org/html/2611.28159)] | Imprecise. It leaves out checks that didn't compile, and 38.5% caught part of the mistake |
| "only 67 of 94 generated checks did what they were meant to" | "67 of the 94 sampled accepted scripts (71.3%) correctly implement their instruction's candidate observable behavior" [R, [paper](https://arxiv.org/html/2611.13709) §4.2.2] | Correct, but these were *accepted* scripts. A 14B open model wrote them and one author judged them |
| False alarms suppressed in 22.5% to 62.5%, true warnings in at most 1.2% | "at most 1.2% for any model under N, P or S (Table 4). Under N they suppressed 22.5–62.5% of false positives" [R, [paper](https://arxiv.org/html/2612.02421v2) §4.2.2] | Numbers correct. The study's own result on real code is left out |
| "Across 46 Python projects, 50.8% of the suppressions silenced nothing" | "a total of 1,873 suppressions" in ten projects, and Table 3, "Overall 952/1,873" [R, [authors' PDF](https://software-lab.org/publications/fse2025_suppressions.pdf)] | Wrong. The abstract puts the two numbers side by side, which explains the slip |
| 54.4% in every commit, 37.3% in none | "1,116 instructions (54.4%) are followed in every applicable commit checked, 766 (37.3%) are followed in none" of 2,053 [R, [paper](https://arxiv.org/html/2611.13709) §4.3.2] | Correct. "Commit" should be "commit it applied to": the median instruction had 3 of those, and 26.3% had one |
| Cheating from 54% to 9%, "much less for a Claude model" | "lowering the cheating rate of GPT-5 from 54% to 9% and o3 from 49% to 12%. However, the effect is much less pronounced for Claude Opus 4.1" [R, [ImpossibleBench](https://arxiv.org/html/2510.20270v1) §5.3] | Correct. In the study the agent stops at once when it raises the flag. In the design it writes an exception and carries on |
| "Nobody has measured the wording of a check's message" | More detail in type errors raised repairs from 41.7% to 52.8% for a small model and from 93.3% to 95.7% for Claude Haiku 4.5; "very preliminary" [R, [paper](https://arxiv.org/html/2606.01522v1)] | Imprecise. True for lint messages as far as I can find; type errors have been measured |
| pstack's `/correct` "puts a change to the code first" | "Try architecture first, then types, then a lint whose error names the fix, then a test, and write docs last" [R, `skills/correct/SKILL.md`] | Correct, but pstack puts the lint before the test. The design does the opposite and should say so |
| "Anthropic's team takes a line in `REVIEW.md` only when a test or a lint rule can't catch the mistake" | A prompt for readers: "propose a test or a lint rule, or one line for REVIEW.md if those can't catch it" [R, [post](https://claude.dev/blog/rethinking-claude-code-best-practices/), 2026-12-16]. The post on the team's own practice says a bug missed on a small diff is "worth turning into a rule in REVIEW.md" and names no lint step [R, [post](https://claude.dev/blog/how-the-claude-code-team-thinks-about-verification/), 2026-11-16] | Imprecise. It is advice to readers |
| "Anthropic's team and others use" two PRs | "These must occur in at least two PRs and be identifiable from a diff" [R, same post]. pstack: "A class counts once it has happened twice" [R] | Correct |
| Hollow fixes in "9.7% to 75.0% of the cases built as traps" | "22.5–75.0%" on synthetic modules, "9.7–51.5%" on real functions [R, [paper](https://arxiv.org/html/2612.02421v2)] | Correct at both ends, but it joins two experiments. The Claude agents had 9.7% (Sonnet 5.5) and 12.2% (Opus 5.5) |
| "I found no study that measured" fewer later findings | A Microsoft team reports "zero recurrences" for 9 kinds of mistake over 74 sessions in four weeks, with prose rules and no control group [R, [paper](https://www.alphaxiv.org/abs/2607.13091.md)] | Imprecise. One team did report it, without a comparison |
| "Agents suppress a rule that is mostly wrong" (approaches) | The study counts single false alarms. It never varied how often a rule is wrong | Inference, stated as fact |
| A skipped required job lets a PR merge; records deleted after 90 days; runs free for a public repo | GitHub docs: a job skipped by a conditional "reports 'Success'"; "retained for 90 days"; public repositories "free" [R, [checks](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/collaborating-on-repositories-with-code-quality-features/troubleshooting-required-status-checks), [retention](https://docs.github.com/en/organizations/managing-organization-settings/configuring-the-retention-period-for-github-actions-artifacts-and-logs-in-your-organization), [billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)] | Correct |

## The four papers that carry the most weight

All four are arXiv preprints. Three appeared in the last six weeks.

### A Fix Is a Specification (2612.12464, v1, 8 December 2026)

Setup [R]: 426 fixes of publicly known security flaws in 16 C projects, 211 of them for the test. Claude Opus 5.5 wrote twelve Semgrep rules per fix. "Alerts" are functions flagged per fix by all of its rules, in the half of the project that the rule writer never saw. "Recall" is the share of the same flaw found in sibling functions and older releases.

The limitations section is short, and the note missed nothing hidden in it [R, §9]. Rules see "only syntax inside one function" and can't express a data flow. Code that was fixed differently "can look unpatched". The audit of the sibling flaws was done by "one author, model-assisted". The guarantees cover one snapshot's unseen half.

The result held on later fixes that were tested once. Alerts fell from 11.8 to 1.62 on C++ and from 29.5 to 1.94 on later C, and recall from 0.771 to 0.745 and from 0.856 to 0.834. For the paper's own search method, dropping only the limit inside the project raised alerts from 3.30 to 70.2 per fix.

The design must not claim:

- that the before-and-after test keeps a check quiet. It cut hits on fixed versions from 29 to 8 and barely moved the other alerts;
- that the result covers shell scripts or a check that runs the code. These are syntax rules for C;
- that a failed call taken for an answer suits such a rule. It is a data-flow mistake, the kind these rules can't express. That speaks for failing calls and against pattern rules.

### Green CI, Swallowed Errors (2612.02421, v2, December 2026)

Setup [R]: Python exception handling only. Study 1 used 40 and then 48 made-up modules. Study 2 injected traps into 168 real functions (335 cases) and ran seven agents, four of them frontier models. The traps are cases where the usual fix for the warning keeps the bug.

Its limits [R, §8]: "We make no claim about other warning types or languages". The made-up traps rest on five patterns, "one dominant". Results are "conditional on the trap being present", and a scan of the 628 unmodified functions found the injected shape in none. Every false alarm carried a hint in the docstring, so suppressing it "measures cue use rather than unaided diagnosis".

The design must not claim:

- that agents rarely suppress true warnings. On real functions GPT-6.1-terra did so in 181 of 2,430 runs and two Qwen models in 40 of about 1,080 each. The paper says its finding holds "not for every agent on real code";
- that agents reliably tell false alarms from true ones. The difference was clear for two of four models, borderline for one and not shown for the fourth;
- that these are rates for everyday work;
- that a warning in the message prevents a hollow fix. A general reminder helped one of three models and made another worse. The authors tested no other wording.

What it does support, and the design doesn't use: the common ruff and pylint exception rules let 50.0% of the wrong repairs through, and a check of the documented behaviour 0.6%, on tasks from the generator it was built for. On real functions, a test that runs the error path cut the failure from 12.6–54.8% to 0.0–6.0% where such a test existed (post hoc, "partly by construction"). One existed for 50.4% of the cases. Over all cases the drop was significant for 4 of the 5 agents tested. A second turn that re-read the docstrings lowered the failure for every agent, though for one of the two agents tested with a neutral extra turn, that turn did as well.

### ContextCov (2603.00822, v2, 4 May 2026)

Setup [R]: one author, 300 SWE-bench Lite tasks in 12 Python-heavy repos, with GPT-5.2 as the agent. The `AGENTS.md` files were written by a model for the study, from each repo's docs and linter configs.

Its limits [R, §7]: these files "may not perfectly match maintainer intent", one model judged the false positives, and the significance tests aren't corrected for making three comparisons. People found 82.81% of 384 sampled violations to be real, so about 17% were not.

The design must not claim:

- a share of rules kept. It is a share of patches with no violation;
- that the code got better by an independent measure. For the group without checks, "we apply the executable oracle post-hoc", so the same checks teach and grade. The outside critic saw no difference;
- that checks alone explain the gap. The checked agent also got up to five rounds of correction and the plain one none. The third group, with the same number of rounds and a model as critic, did worse (50.3%), which speaks for checks over model feedback.

Solved tasks are the independent measure: 57.3% against 53.0%, p = 0.031, uncorrected.

### LintBench (2611.28159, v1, 19 November 2026)

Setup [R]: 113 real Android lint checks, four models, a text description as the only input, and the developers' original tests kept hidden. The model did see the failure messages.

Its limits [R, §VIII]: "a check could still misbehave on unseen code, so the absence of false positives we report is relative to these tests". The loosened tests don't enforce "the absence of extra reports", so false alarms are probably undercounted next to misses. One framework. Prompting and repair were run at different temperatures.

The design must not claim:

- that hidden tests beat visible ones. Every run had hidden tests. Hiding them is the authors' argument, taken from other work;
- that a second agent's cases help. The tests came from Android's developers;
- 87% of all failed checks. It is 87% of the 441 of 1,646 compiled checks that still failed;
- that the rate carries over. The models had no old code to test on, and this design's author has two real mistakes.

The better source for hidden cases is ImpossibleBench §5.2: "Hiding tests from agents reduces cheating success rate to near zero", though it "also degrades performance on the original benchmark" [R]. That is about code, not checks.

## The note's section "How well each point is supported"

| Point | Verdict |
| --- | --- |
| Test on the code before and after the fix, and count other hits: well supported | Correct for counting hits, which has a large measured effect. The before-and-after half filters out checks that don't work: 27% of rules in Autogrep, 22 of 61 commits without a valid checker in KNighter [R] |
| Checks in the agent's loop beat prose alone: well supported | Too strong. One study, and its own checks were the judge |
| A green lint doesn't prove a correct fix: "one careful study, one language" | Correct, and there is a second source. In *Fixed or Deleted?* the largest model cleared defects by deleting a new file in 44 of 125 runs [R, [paper](https://arxiv.org/html/2611.29162v2)] |
| Unused suppressions accumulate | Correct, with the base of ten projects |
| Model-written checks are often wrong: "Four studies, with failure rates from about 15% to 43%" | Imprecise. 15% to 43% is LintBench's range of unsolved tasks. The others measure other things: 29% of accepted scripts, 17% of reported violations, 36% of KNighter's commits, 27% of Autogrep's rules |
| Expiry dates, a four-part message, Google's 10%, two as the trigger: habit or one team's opinion | Correct. Google's page says "less than 10% effective false positives" and "just below 5%" overall [R] |
| Nobody measured lints from review findings against later findings | Correct for lints. The Microsoft paper is the nearest, for prose rules |
| Nobody measured trigger counts, the wording of a lint message, or when to retire a rule | I found nothing either |
| Nobody measured how often agents add disable comments in real PRs, compared with people | Still nothing with a human baseline. A [blog post](https://wpnews.pro/news/ai-agents-cheat-on-pull-requests-i-mined-327-of-them-to-prove-it) read 327 agent PRs and counted 27 with a maintainer's complaint about cheating of any kind, 7 under its strict bar [R] |

Other numbers in the note that I checked and found correct [R]: KNighter's 61, 39, 26, 11 and 32.2%; Autogrep's 71%; SWE-agent's 18.0% and 15.0%; AutoCommenter's 33 of 50; the industrial study's 3,579, 544, 464, 55.8%, 42.0% and 20.3%; Pydantic's 4,668, 150 and $62.57; the forum experiment; Tan's 11,000 PRs and half a percent; the 76% and 25% of Mehrpour and LaToza, from the abstract. The 39% to 84% and the 9 to 65 of 375 from *Fixed or Deleted?* are right as sums over three models, but the paper prints them per model (26% to 69%, 46% to 90%, 45% to 93%).

## Corrections

### Design

1. "**Testing a check on the old mistake and on its fix: supported.** Three systems do it and publish numbers. In one, this step and a limit on other hits cut the alerts from 8.55 to 0.94 for each fix, while recall fell from 0.880 to 0.804."
   → "**Testing a check on the old mistake and on its fix, and counting its other hits: supported.** Several systems that turn a fix into a check do the first, and three publish numbers. The count is what keeps a check quiet. In a study of model-written rules for security fixes in C, the old mistake and its fix alone cut the alerts from 8.55 to 7.78 for each fix. With a limit on other hits they fell to 0.94, and recall fell from 0.880 to 0.804."
2. "**Checks work better than written rules alone: supported.** In one controlled study agents kept 88.3% of the rules with checks and 67.0% without."
   → "**Checks work better than written rules alone: partly.** In one controlled study 88.3% of an agent's patches broke no rule when checks ran while it worked, and 67.0% when it only had the rules in writing. The same checks did the counting, so this shows that agents obey a check they see. It doesn't show that the code is better."
3. "**A second agent writes test cases the author doesn't see: supported.** In LintBench, 87% of the failed checks missed the very mistake they were written for. In another study only 67 of 94 generated checks did what they were meant to."
   → "**A second agent writes test cases the author doesn't see: partly.** Model-written checks are often wrong. In LintBench, 87% of the checks that compiled and failed missed some or all of what they should report. In another study only 67 of 94 generated checks did what they were meant to, although each had passed some generated test cases. Hiding the tests nearly ended cheating in a study of ordinary code. Nobody has tested a second agent's cases for a check, so someone still has to read the check itself."
4. "**Reporting harmless hits before switching a check on: supported.** On a study's made-up modules, agents suppressed false alarms in 22.5% to 62.5% of cases and true warnings in at most 1.2%."
   → "**Reading every hit before switching a check on: partly.** On a study's made-up modules, agents suppressed false alarms in 22.5% to 62.5% of cases and true warnings in at most 1.2%. On real functions three of seven agents suppressed true warnings more often, one of them in 181 of 2,430 runs. That reading the hits first prevents this is my inference."
5. "**An exception that fits nothing is an error: supported.** Across 46 Python projects, 50.8% of the suppressions silenced nothing."
   → "**An exception that fits nothing is an error: partly.** In ten Python projects, 952 of 1,873 suppressions (50.8%) silenced nothing. So dead exceptions do pile up. That an error prevents it is my inference."
6. "Of the written instructions that could be checked, agents followed 54.4% in every commit and 37.3% in none."
   → "Of 2,053 written instructions that a script could check, agents followed 54.4% in every commit they applied to and 37.3% in none. Half of them applied to three commits or fewer, and about three in ten of the scripts were wrong."
7. "Nobody has measured the wording of a check's message."
   → "I found no study that varied the wording of a lint message. With type errors, more detail helped a small model and hardly helped a stronger one."
8. "pstack's `/correct` puts a change to the code first, and Anthropic's team takes a line in `REVIEW.md` only when a test or a lint rule can't catch the mistake. That a test comes before a pattern rule follows from the trials in this repo."
   → "pstack's `/correct` puts a change to the code first, and a post by Anthropic's Claude Code team advises a line in `REVIEW.md` only when a test or a lint rule can't catch the mistake. pstack puts a lint before a test. I turn that around because of the trials in this repo."
9. "I found no study that measured it."
   → "I found no study with a control group. A Microsoft team saw no repeats of nine kinds of mistake during four weeks with rules against them, written in prose and with nothing to compare against."
10. "In one study agents quieted a warning and kept the fault in 9.7% to 75.0% of the cases built as traps. The message warns against it, and the review has to catch it."
    → "In one study of Python error handling, agents quieted a warning and kept the fault in 22.5% to 75.0% of the traps in made-up modules and in 9.7% to 51.5% of those in real functions. The two Claude models were at 9.7% and 12.2%. The message warns against it, but a general reminder helped only one of three models there, so the review has to catch it."
11. "Agents suppress a rule that is mostly wrong."
    → "Agents often suppress false alarms, and most of these hits would be false."
12. New bullet for "What the research supports":
    "**A check that makes the call fail, and not a rule about the code's shape: supported for Python.** In the same study of error handling, common linter rules let half of the wrong repairs through. Where a test ran the error path, the share of kept faults fell from 12.6–54.8% to 0.0–6.0%. Such a test existed for only half of the cases, which is this check's limit too."

### Note

1. "Three systems built by researchers or engineers do this and publish their numbers." → add: "KNighter's test is weaker: it asks for fewer reports after the fix, not for none."
2. "In the one controlled study, agents almost never suppressed a true warning" → "In the one controlled study, agents almost never suppressed a true warning in made-up modules, though three of seven did on real functions"
3. In the bullet on *A Fix Is a Specification*, after "Behind the gates they reached 0.804 recall with 0.94." add: "The first two gates alone gave 0.875 and 7.78, so the limits on other hits did most of the work."
4. "Of the checks that compiled and failed, 87% missed the mistake they were written for." → "Of the checks that compiled and failed, 87% missed some or all of what they should report: 48.1% reported nothing and 38.5% caught only some cases."
5. "Across 46 Python projects, researchers found 7,357 suppressions. Their number tends to grow, 50.8% of them silenced nothing, and some can hide a later warning by accident. [R, abstract only" → "Across 46 Python projects, researchers found 7,357 suppressions. In the ten projects they studied closely, the number tends to grow, 952 of 1,873 (50.8%) silenced nothing, and some can hide a later warning by accident. [R, [full paper](https://software-lab.org/publications/fse2025_suppressions.pdf)"
6. "Compliance was 88.3%, against 67.0% without and 50.3% with a model reflecting on its own work." → "88.3% of the final patches had no violation, against 67.0% without checks and 50.3% with a critic model. The same checks did the counting, and a separate critic saw no difference." The critic was Claude Opus 4.5 and the coder GPT-5.2, so "its own work" was wrong too.
7. "though one model did so more on real code" → "though three of seven agents did so more on real code"
8. "Checks in the agent's loop beat prose alone. One controlled study, plus a separate one on how unevenly prose is followed." → move it out of "Well supported" and add: "The study's own checks were the judge."
9. "A green lint doesn't prove a correct fix. One careful study, one language." → "A green lint doesn't prove a correct fix. One careful study in one language, and a second in which agents cleared defects by deleting the file."
10. "Four studies, with failure rates from about 15% to 43%." → "Five studies, which count different things and land between 15% and 43%."
11. The [S] on Facebook's 70% and 0% can become [R], with a new link. The article says "the diff time deployment saw a 70% fix rate, where a more traditional 'offline' or 'batch' deployment [...] saw a 0% fix rate" ([archived copy](https://web.archive.org/web/20241210235239/https://cacm.acm.org/research/scaling-static-analyses-at-facebook/)). The batch was 20 to 30 issues.
12. To the list of what Semgrep didn't support for bash in 2021, add "scanning scripts without a .sh or bash extension" [R]. It matters here, because 32 of the 50 scripts have no such ending.
13. "For *A Fix Is a Specification*, the limitations section was cut off." → remove; it is summarised above.
14. "Of the instructions that could be checked, 54.4% were followed in every commit and 37.3% in none." → "Of the instructions that could be checked, 54.4% were followed in every commit they applied to and 37.3% in none. Half of them applied to three commits or fewer."

## Links

The design has only links inside the repo and to its own headings, and all of them resolve. The note has 54 outside links. 50 opened with a plain download, and each is the source it is said to be. The other four:

- Security Boulevard (Autogrep) refuses plain downloads and opened through WebFetch [E]. The author's [original post](https://lambdasec.github.io/AutoGrep-Automated-Generation-and-Filtering-of-Semgrep-Rules-from-Vulnerability-Patches/) opens for everyone and says the same.
- `research.fb.com` (Facebook) redirects to `research.facebook.com`, which refuses plain downloads. The page has no fix rate on it [E], so it doesn't support the 70% and 0%. Use the link in note correction 11.
- Springer (Mehrpour and LaToza) answered with error 503 today. An [archived copy](https://web.archive.org/web/20230729214541/https://link.springer.com/article/10.1007/s10664-022-10232-4) has the abstract with both numbers [R].
- `sozai.app` (Tan's talk) answers only a client that names itself as a tool, and then opens.

The Factory link redirects to `factory.com/news/using-linters-to-direct-agents`.

## What it means for the design

- **Change, "What the research supports" and "Known costs":** the twelve corrections above. "Supported" stays for the first point. Points 2 to 5 become "partly".
- **Keep, "The first check":** the evidence for running the failing path is stronger than the design says.
- **Keep, "Pattern rules" as not in this plan:** a failed call taken for an answer is a data-flow mistake, and the best rule study says its rules can't express those.
- **Keep and stress, step 5 of the routine, second item:** reading every hit on today's code is the part with the large measured effect. **Open:** "more than a few harmless hits" has no number. The published limits are 3 hits in half of a project (VulFix2Rule), and 20 reports or one false alarm in five sampled (KNighter).
- **Change, step 5, third item:** passing six cases isn't enough proof. In one study 29% of the scripts that were accepted after generated tests were still wrong (the bar was low, two of ten), most often because an example from the instruction had been hardcoded. Have the second agent read the check after it has written its cases.
- **Change, the way out in the message:** in ImpossibleBench the agent stops and hands over. Here it writes its own exception and carries on, so the 54% to 9% covers this only loosely. The owner's approval is the safeguard.
- **Open, "Exceptions":** pstack, which the design cites, wants an expiry date on every exception. The design leaves it out and lists that under "My calls", which is fair, since nobody has measured expiry dates.
- **Keep, the `check` job:** GitHub says a job that depends on a failed job "is skipped and may not block merging" unless it uses `always()`. `ci.yml` has `if: always()` and tests each result. PR A and PR B must add their jobs to `needs` and to that test.

## What I couldn't find or read

- The 52-page Online Resource of the swallowed-errors paper. I took the per-agent rates from the main text.
- ImpossibleBench's exact figure for Claude Opus 4.1 with the way out. It is only in a chart.
- Springer's full text of Mehrpour and LaToza.
- The statements marked [N] in the note, which come from the repo's earlier notes. I didn't check them again.
- I checked the tool claims in the note's section 6 by looking for the quoted words and features on each page, and didn't run the tools.
- Two searches, for lint suppressions in agents' PRs and for the wording of lint messages, found no controlled study.

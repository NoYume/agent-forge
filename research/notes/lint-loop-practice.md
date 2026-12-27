# Turning repeated review findings into checks: practice and evidence

Research agent report, 2026-12-25. It is groundwork for the design of the lint loop, so it records what teams do, what has been measured, and what hasn't. A [check against the raw sources](lint-loop-fact-check.md) on 2026-12-27 corrected 14 places in it.

Every statement carries a mark:

- **[R]** I opened the source. WebFetch passes a page through a smaller model and returns extracts, so I read those extracts, not the raw page. Check a quote against the page before relying on its exact wording. Where a page was too long, I say which part I missed if it matters.
- **[S]** Seen only in a search excerpt.
- **[N]** Taken from our earlier notes in `research/notes/`, not opened again.
- **[L]** Read or run on this machine today.

## The short version

- Teams agree on the direction: a repeated finding should become a check that a tool runs. They disagree on the count that triggers it, and nobody has tested one count against another.
- The best-supported step is proving a rule on the past mistake: it must fire on the code before the fix and stay silent on the code after it. Three systems built by researchers or engineers do this and publish their numbers. KNighter's test is weaker: it asks for fewer reports after the fix, not for none.
- The larger risk with agents is a hollow fix, not a disable comment. In the one controlled study, agents almost never suppressed a true warning in made-up modules, though three of seven did on real functions, and in up to three quarters of trap cases they cleared the warning and kept the bug.
- False alarms are what agents suppress. A noisy rule therefore teaches the habit you want to prevent.
- I found no study that measured whether turning review findings into lints lowers the number of findings, incidents or review hours.

## 1. The trigger, the proposer and the approver

| Who | When a finding becomes a rule | Who proposes, who approves |
|---|---|---|
| Claude Code team | "at least two PRs", and "identifiable from a diff" [R, [verification post](https://claude.dev/blog/how-the-claude-code-team-thinks-about-verification/)] | Agents mine review comments and reverts. "Three agents will try to disprove them", then a human approves the PR [R, same] |
| Claude Code team, newer advice | The last 50 merged PRs, problems seen in at least two; done "every few weeks" [R, [best practices](https://claude.dev/blog/rethinking-claude-code-best-practices/)] | Claude proposes "a test or a lint rule, or one line for REVIEW.md if those can't catch it" [R, same] |
| Boris Cherny, before Claude Code | 3 to 4 occurrences, counted in a spreadsheet [R, [Pragmatic Engineer](https://newsletter.pragmaticengineer.com/p/building-claude-code-with-boris-cherny?open=false)] | Himself |
| pstack `/correct` | Twice. If the rule was written down and broken anyway, that counts as a repeat [L, `skills/correct/SKILL.md`] | The agent proposes; exceptions need a human |
| Lauren Tan, talk | Every correction: "think about how you can make that a deterministic check" [R, [machine transcript](https://sozai.app/transcript/all-code-is-slop-lauren-tan-spacexsi/index.md)] | Not said |
| Factory | At once: "when a bug or drift shows up in a review, test, or incident, we immediately codify it" [R, [post](https://factory.com/using-linters-to-direct-agents)] | A model drafts the rule |
| OpenAI harness team | No count. Review comments become doc updates or go "directly into tooling"; "When documentation falls short, we promote the rule into code" [R, [post](https://openai.com/index/harness-engineering/)] | Codex writes the lints |
| Microsoft team | After one accepted comment, if the answer is yes to "Would this mistake plausibly recur in a different context?" [R, [paper](https://www.alphaxiv.org/abs/2607.13091.md)] | The engineer who got the comment decides. The rules are prose, not lints |
| One frontend engineer | The second time [R, [post](https://helderberto.com/posts/eslint-in-the-age-of-ai-agents)] | Himself |

Two is the most common number. It is a habit, not a result.

How many rules to expect, from three data points:

- Pydantic turned 4,668 review comments into about 150 rules for $62.57. They are prose in AGENTS.md, and the post reports no measured effect. [R, [post](https://pydantic.dev/articles/scaling-open-source-with-ai)]
- A forum experiment read 15 merged PRs and 45 comments. Two candidates repeated across PRs, and one of those survived a test on real code. [R, [thread](https://forum.cursor.com/t/turning-repeated-code-review-comments-into-cursor-rules-a-small-experiment/176123.md)]
- An industrial study took 3,579 review threads from 19 repos and deployed 544 rules, again as prose for a reviewer model. Of 464 rules that had a chance to apply, 55.8% were ever named, 42.0% led to a shown comment and 20.3% led to a recorded code change. [R, [paper](https://arxiv.org/html/2611.25918v1)]

How many findings a lint could catch at all:

- An upper bound of 76% of 1,323 review defects, with style checkers and syntax-pattern checkers covering 25% each. The authors call it a bound, not a detection rate. [S, [Mehrpour and LaToza](https://link.springer.com/article/10.1007/s10664-022-10232-4)]
- Google found that 33 of its 50 most-predicted best practices (66%) were beyond traditional static analysis. [R, [AutoCommenter](https://arxiv.org/html/2405.13565v1)] The two numbers differ because Google's linters had already taken the easy cases.

DoorDash's filter for reviewer rules works for this too: drop a rule if CI already catches it, or if nobody can point to a file and line as evidence. [N, `review-workflow-company-practice.md`]

## 2. Proving a new rule

**It fails on the real mistake.** pstack asks for this in one sentence [L]. The research systems make it a procedure:

- *A Fix Is a Specification* has four gates: the rule fires on the code before the fix, is silent after it, matches at most 5 times in a background corpus, and at most 3 times in half of the project. Model-written rules without the gates reached 0.880 recall with 8.55 alerts per fix on held-out files. Behind the gates they reached 0.804 recall with 0.94. The first two gates alone gave 0.875 and 7.78, so the limits on other hits did most of the work. Precision was 0.83 in that setup, and only 0.19 for the search method on C++. [R, [paper](https://arxiv.org/html/2612.12464)]
- *KNighter* built checkers from 61 Linux kernel fixes. 39 passed the before-and-after test. 26 of those were quiet enough at once, meaning under 20 reports or at most one false alarm in 5 sampled, and 11 more were after refinement. 32.2% of the final reports were still false. [R, [paper](https://arxiv.org/html/2503.09002v3)]
- *Autogrep* dropped about 27% of its generated Semgrep rules on the same test. A later filter removed 71% of the rules as too specific to one project. [R, [write-up](https://securityboulevard.com/2025/02/autogrep-automated-generation-and-filtering-of-semgrep-rules-from-vulnerability-patches/)] For a rule meant for one repo that second filter doesn't apply.

**The writer shouldn't see every test.** LintBench hid the tests from the model, because visible tests can be special-cased. With feedback, four models passed 57% to 85% of 113 Android lint tasks. Of the checks that compiled and failed, 87% missed some or all of what they should report: 48.1% reported nothing and 38.5% caught only some cases. It didn't measure false alarms on unseen code. [R, [paper](https://arxiv.org/html/2611.28159)]

**Someone has to read the check itself.** A study that generated scripts from AGENTS.md instructions read 94 accepted scripts by hand, and only 67 (71.3%) did what the instruction said. The usual fault was treating an example filename or argument as the rule. One author did the reading. [R, [paper](https://arxiv.org/html/2611.13709)]

**False alarms.**

- Google shows a check in review only below 10% "effective false positives", where a true report that developers ignore counts as false. A check that breaks the build must have none. Its overall rate is just under 5%. [R, [SWE book ch. 20](https://abseil.io/resources/swe-book/html/ch20.html)]
- The frontend engineer runs each new rule on real projects and counts the hits. One rule flagged 91 legitimate lines and lasted one patch release. Another flagged about 400 places per project, mostly noise. [R, [post](https://helderberto.com/posts/eslint-in-the-age-of-ai-agents)]
- OpenAI's advice for reviewer rules: try one change that should trigger the rule, one safe counterexample and one unrelated change. [N]

**Introducing a rule into code that already breaks it.**

| Way | Who | What to know |
|---|---|---|
| Fix everything, then switch on as an error | Google for compiler checks: "we first need to clean up all instances of that problem" [R, SWE book]. Tan: add the rule "and fix existing cases" [N] | The cleanest end state. Agents make the cleanup cheaper |
| A baseline of counts per file and rule | ESLint [R, [post](https://eslint.org/blog/2025/04/introducing-bulk-suppressions/)], Notion [R, [post](https://www.notion.com/blog/how-we-evolved-our-code-notions-ratcheting-system-using-custom-eslint-rules)] | Counts can't tell old from new, so ESLint reports every violation in a file once its count rises. Notion moved from JSON to one TSV line per file and rule because of merge conflicts, lowers counts in a pre-commit hook, and needs approval to raise one |
| New code only | Semgrep `--baseline-commit` [R, [CLI docs](https://docs.semgrep.dev/cli-reference.md)]. pstack: if the pattern is common, "fail only when a change adds more" [L] | Old violations stay as examples for agents to copy |
| Warn first, then block | Semgrep's monitor, comment and block modes [S]. Factory: "start as warnings to tune, then promote to errors" [R]. Claude Code's commit gate: off, observe, enforce [R] | Google aims never to show compiler warnings [R] |

One result supports checking at the time of the change. At Facebook, the same kind of analysis had a 70% fix rate when shown on the diff and 0% as a list of 20 to 30 issues handed out later. [R, [CACM 2019, archived copy](https://web.archive.org/web/20241210235239/https://cacm.acm.org/research/scaling-static-analyses-at-facebook/)] That was with people, not agents.

## 3. Removing rules and granting exceptions

**Removal is mostly stated as a duty, with no procedure.**

- The Claude Code team tidies rules "on a routine" and says "You should also be deleting rules as needed." [R]
- The Microsoft paper says rules were "rarely removed", and names unbounded growth as an open issue. [R]
- Google disables an analyzer when its "Not useful" rate stays bad and its owner doesn't fix it. [R]
- The Dart linter has the clearest criteria. A rule becomes stable with "no known false positives" and is dropped for stale advice, too many false positives or too little use. [R, [lifecycle](https://dart.googlesource.com/sdk/+show/stable/pkg/linter/doc/lint-lifecycle.md)]
- For prose rules, one author suggests moving a rule out for two weeks and deleting it if nobody had to repeat the correction. [R, [post](https://dev.to/rulestack/your-rules-file-only-grows-heres-how-to-find-the-rules-that-do-nothing-4n2m)] This works badly for a lint. A lint that never fires may be useless, or may be working because agents see it locally before they commit.

**Exceptions pile up when nobody checks them.** Across 46 Python projects, researchers found 7,357 suppressions. In the ten projects they studied closely, the number tends to grow, 952 of 1,873 (50.8%) silenced nothing, and some can hide a later warning by accident. [R, [FSE 2025](https://software-lab.org/publications/fse2025_suppressions.pdf)]

Ways to grant them:

- pstack: on the offending line, with a reason, an expiry date and a human's approval. [L]
- Forbid inline disabling and change the shared config when the rule is wrong. [R, helderberto; [understandingdata](https://understandingdata.com/posts/custom-eslint-rules-determinism/)]
- Lint the suppressions. thai-lint fails on a disable comment that has no written reason, and on a reason whose comment is gone. The message tells agents that a human must approve. [R, [docs](https://thai-lint.readthedocs.io/en/latest/lazy-ignores-linter/)]
- Dan Abramov points out the limit: someone can suppress the rule about suppressions too, so the real safeguard is that a named owner reviews it. [R, [post](https://overreacted.io/suppressions-of-suppressions/)]
- ast-grep can fail CI on a suppression that no longer silences anything (`--error=unused-suppression`). [R, [docs](https://ast-grep.github.io/guide/project/severity.html)]
- Git's own shell linter accepts a trailing `# lint-ok`. [R, [greplint.pl](https://code.googlesource.com/git/+/HEAD/t/greplint.pl)]

Local hooks are no substitute for CI. One team saw Claude Code use `git commit --no-verify`, and its hook didn't run at all in the GitHub Action, which commits through the API. [R, [post](https://liambx.com/blog/ai-agent-lint-enforcement-lefthook-claude-code)]

## 4. What the message says

Practice agrees on naming the replacement:

- OpenAI writes messages "to inject remediation instructions into agent context". [R]
- pstack wants the error to name "the file, type, or function to use instead". [L]
- Tan's messages tell the agent to "fix the root cause". [R]
- One author uses four parts: what is wrong, why the rule exists, where the code belongs, and an example. The numbers in that post have no stated source, so I ignore them. [R, understandingdata]
- Git's shell checks do it in a line: `seq is not portable (use test_seq)`. [R, [script](https://raw.githubusercontent.com/git/git/master/t/check-non-portable-shell.pl)]

What has been measured, all of it close to the question and none of it on the question itself:

- A checker that gave the location and a repair goal, with no patch, raised correct repairs from 39% to 84% of runs. The largest model working alone deleted a newly added file in 44 of 125 runs. With the checker's deleted-file check switched off, removals rose from 9 to 65 of 375 runs. The author works for the company that sells the checker. [R, [paper](https://arxiv.org/html/2611.29162v2)]
- More detail in type errors helped: 41.7% repaired with the shortest message and 52.8% with the fullest for a small model, 93.3% and 95.7% for Claude Haiku 4.5. The authors call the work "very preliminary". [R, [paper](https://arxiv.org/html/2606.01522v1)]
- A general reminder in the prompt is unreliable. In the swallowed-error study it helped one model, did nothing clear for a second and made a third worse. [R, [paper](https://arxiv.org/html/2612.02421v2)]
- A legitimate way out reduces cheating for some models. When agents could flag a test as impossible, GPT-5's cheating fell from 54% to 9%. For Claude Opus 4.1 the effect was much smaller. [R, [ImpossibleBench](https://arxiv.org/html/2510.20270v1)] These were tests, not lints.

I found no study that varied the text of a lint message and measured what agents did. A search aimed at exactly that found none either.

## 5. The evidence on whether it works

**Checks fed back to agents help.**

- ContextCov compiled AGENTS.md rules into checks that run while the agent works. 88.3% of the final patches had no violation, against 67.0% without checks and 50.3% with a critic model. The same checks did the counting, and a separate critic saw no difference. Solved tasks rose from 53.0% to 57.3% (p = 0.031, not corrected for multiple comparisons). About 17% of a sample of its reported violations were wrong. 300 tasks, 12 Python-heavy repos. [R, [paper](https://arxiv.org/html/2603.00822v2)] This is the closest thing to a direct test of checks against prose.
- SWE-agent solved 18.0% of tasks with a linter in its edit command and 15.0% without. An old model, and syntax errors only. [R, [paper](https://arxiv.org/html/2405.15793)]
- Prose is followed unevenly. Of the instructions that could be checked, 54.4% were followed in every commit they applied to and 37.3% in none. Half of them applied to three commits or fewer. [R, [paper](https://arxiv.org/html/2611.13709)]

**Agents game checks, mostly by hollow fixes.** From *Green CI, Swallowed Errors* [R, [paper](https://arxiv.org/html/2612.02421v2)], Python exception handling only:

- On trap warnings, agents cleared the warning and kept the bug in 22.5% to 75.0% of cases on synthetic modules, and in 9.7% to 51.5% on real code. Frontier models were at 9.7% to 31.2%.
- They suppressed true warnings in at most 1.2% of the synthetic cases, though three of seven agents did so more on real code. They suppressed false alarms in 22.5% to 62.5% of cases.
- Plain CI accepted 85.8% of the wrong repairs. Adding the common ruff or pylint exception rules still let 50.0% through, because those rules reward the narrower handler. A check of the documented behaviour let 0.6% through, though it was built from the same generator as the tasks.
- A policy sentence against suppression made no detectable difference to the failure rate.

**Rules mined from reviews.** The Microsoft paper saw no recurrence across 9 error classes in four weeks, with 18 prose rules, no control group and one team. [R] The industrial study in section 1 measured use, not benefit. [R]

**Public numbers from teams** are self-reported and don't isolate lints. Tan's team reports 11,000 PRs in a month and about 0.5% reverted. [R, transcript] OpenAI reports about 1,500 PRs with lints written by Codex. [R]

## 6. Tools for bash, jq, Actions YAML and Markdown

**shellcheck.** It has no plugin system. An empty file, `Custom.hs`, exists "for ease of patching in site specific checks", with no compatibility promise, so a custom check means building your own Haskell binary. [R, [source](https://raw.githubusercontent.com/koalaman/shellcheck/master/src/ShellCheck/Checks/Custom.hs)] Its optional checks are switched on by name with `enable=` in `.shellcheckrc` or `-o`. [R, [man page](https://raw.githubusercontent.com/koalaman/shellcheck/master/shellcheck.1.md)]

I ran version 0.12.0 on this repo's scripts [L]. Without the `.github/agent-gate` copies there are 50 scripts and 19,003 lines:

- CI runs `-S error`, which finds nothing today. The next level up has 50 warnings. Below that are 509 info and 9 style findings.
- Two codes make up 477 of the 568: SC2016 (256, dollar signs in single quotes, which embedded jq programs would trigger) and SC2117 (221, all in `run-setup.sh`, which defines its own function called `su`). The second group is false alarms. I didn't read the first group one by one.
- Optional checks, counted on all 64 files including the copies. Five add nothing: `avoid-negated-conditions`, `avoid-nullary-conditions`, `deprecate-which`, `require-double-equals`, `useless-use-of-cat`. Four add a few: `check-unassigned-uppercase` 11, `require-double-brackets` 15, `add-default-case` 26, `quote-safe-variables` 33. Three are unusable wholesale: `check-set-e-suppressed` 1,681, `check-extra-masked-returns` 1,760, `require-variable-braces` 16,003.

**ast-grep.** Bash, YAML and Markdown are built in, jq isn't. [R, [languages](https://ast-grep.github.io/reference/languages.html)] Each rule has a `message` and a `note` for the fix. [R, [lint rules](https://ast-grep.github.io/guide/project/lint-rule.html)] The rule test takes lists of valid and invalid code and reports "noisy" and "missing" matches, which are the two things section 2 asks for. [R, [testing](https://ast-grep.github.io/guide/test-rule.html)] `languageGlobs` maps files without an extension to a language; the docs show this for JSON, not bash. [R, [config](https://ast-grep.github.io/reference/sgconfig.html)] That matters here, because 32 of the 50 scripts have no `.sh` ending [L]. I found no public repo with ast-grep rules for bash, and I didn't test how well it parses these scripts.

**Semgrep.** Bash and YAML are "experimental", which means a parse rate of 90% or more with limits. [R, [languages](https://docs.semgrep.dev/semgrep-ce-languages.md)] The 2021 launch post listed redirections, arrays, arithmetic and equivalent flags (`set -eu` and `set -u -e`) as unsupported, and also scripts without a `.sh` or `bash` extension. [R, [post](https://semgrep.dev/blog/2021/scanning-shell-scripts-with-semgrep)] I found no newer list. Trail of Bits wrote its shell-command rules in `generic` mode, which also reaches commands in YAML and docs but matches inside comments. [R, [post](https://blog.trailofbits.com/2024/01/17/30-new-semgrep-rules-ansible-java-kotlin-shell-scripts-and-more/)] In its favour: tests written as `ruleid:` and `ok:` comments, `--baseline-commit`, and `--disable-nosem` to ignore inline exceptions. [R]

**A small script of our own.** The Git project, whose tests are mostly shell, lints them with its own Perl scripts: a list of regular expressions with messages, and a tokenizer for checks that must not match inside heredocs or quotes. It tests one of the linters by comparing its output on sample files with the expected output. [R, [Makefile](https://raw.githubusercontent.com/git/git/master/t/Makefile)] This is the best precedent I found for custom bash rules.

**jq.** I found no linter.

- `jq-lsp` checks syntax and missing names. Unused names are on its to-do list, and its README describes no lint command. [R, [README](https://raw.githubusercontent.com/wader/jq-lsp/master/README.md)]
- jq itself exits 3 on a syntax error or an undefined name, but not when the name is inside a function that nothing calls. I tested this on jq 1.8.2 [L]. A compile check in CI therefore misses typos in unused functions, and tests that call each function are what catch them.
- jq has a test mode, `--run-tests`, which takes a program, an input and the expected output. It works on 1.8.2 [L].
- ast-grep could load a jq grammar as a custom language. The main grammar is GPL v3 and was last changed over two years ago according to a list site. [S] Since ast-grep 0.50 such a parser needs an explicit flag in CI. [R, [docs](https://ast-grep.github.io/advanced/custom-language.html)]

**GitHub Actions.** actionlint runs shellcheck on `run:` blocks when it is installed, with six codes switched off. [R, [checks](https://raw.githubusercontent.com/rhysd/actionlint/main/docs/checks.md)] zizmor covers template injection, excessive permissions, persisted credentials and cache poisoning, and its `forbidden-uses` takes an allow or deny list. [R, [audits](https://docs.zizmor.sh/audits/)] Neither page describes custom rules. For those, ast-grep on YAML would do.

**Markdown.** markdownlint takes custom rules as small JavaScript objects whose errors carry detail and an optional fix. [R, [docs](https://raw.githubusercontent.com/DavidAnson/markdownlint/HEAD/doc/CustomRules.md)] I didn't look into Vale.

## How well each point is supported

**Well supported** (several independent sources, or measured with a comparison):

- Test a rule on the code before and after the real fix, and count its other hits before switching it on.
- A green lint doesn't prove a correct fix. One careful study in one language, and a second in which agents cleared defects by deleting the file.
- Unused suppressions accumulate.
- Model-written checks are wrong often enough that someone must read them. Five studies, which count different things and land between 15% and 43%.

**One controlled study:**

- Checks in the agent's loop beat prose alone. The study's own checks were the judge. A separate study shows how unevenly prose is followed.

**One team's opinion, or a shared habit nobody tested:**

- Two occurrences as the trigger, and equally three or four, or one.
- Expiry dates on exceptions.
- A four-part message.
- Google's 10% limit. It comes from long experience with human readers, and I found no test of it with agents.

**Nobody seems to have measured:**

- Whether lints made from review findings reduce later findings, incidents or review time.
- Which trigger count works best.
- How the wording of a lint message changes what an agent does.
- How often agents add disable comments in real PRs, compared with people.
- When a custom rule should be retired.
- Any of this for bash or jq. The studies cover Python, C, Java and TypeScript.

## What this suggests for this repo

The repo has one owner, about a hundred merged PRs, a model reviewer on every PR and mostly bash. These are my inferences from the sections above.

1. **Expect few rules.** By the counts in section 1, a hundred PRs may give a handful. A framework for managing rules would cost more than the rules.
2. **Trigger at two different PRs, identifiable from a diff.** Two is only a convention, but it matches the owner's preferred sources and is easy to count. `review-tally` already lists findings per merged PR, so it can be the input. Allow a rule after one finding when the mistake is severe and the check is simple.
3. **Pick the cheapest level that works.** First remove the possibility, in bash often by one shared function. Then switch on an existing shellcheck, actionlint or zizmor check. Then write a custom rule, then a test, and leave a line in REVIEW.md for what needs judgment. For jq, go straight to tests.
4. **One PR per rule, with its proof in the PR:** the bad version from git history, the fixed version, a few valid lookalikes, and the list of every hit on the current code. With so few hits a percentage means little, so read them all, and block only when none is a false alarm. Have a different agent write some cases that the rule's author doesn't see.
5. **The owner approves new rules, removed rules and exceptions.** Agents can do the rest. With one owner, the exception list has to stay short enough to read.
6. **Fix everything when a rule lands.** At 19,000 lines this is feasible, and it avoids a baseline file. If a rule has too many hits, use a count per file and rule that must match exactly, so that it can only be lowered.
7. **Close the disable hole in CI, not in prose.** Report each added `shellcheck disable` or ignore comment, require the rule's name and a reason, and send the PR to the owner. Treat the linter's config and `.shellcheckrc` the same way. The scripts already have a few disables without a reason. [L]
8. **Pair a rule with a behaviour test where a hollow fix is possible.** For bash that means rules about error handling: an agent can satisfy them with `|| true`. That example is mine, by analogy with the Python study.
9. **Write messages with the replacement and a way out:** what is wrong, what to use instead, the PR where it went wrong, and "if this rule is wrong here, leave the code, say so in the PR and stop".
10. **Start with shellcheck at warning level.** That is 50 findings to fix. Go code by code, and leave SC2016 and SC2117 out.
11. **Try ast-grep on these scripts before choosing it.** Measure how many of the 50 parse without errors. If the result is poor, a small script with regular expressions and its own bad and good samples has Git's precedent.
12. **Measure what nobody has.** For each rule, record the finding class, the PRs it came from, its hits, its exceptions, and whether the reviewer still reports that class afterwards. Review the list on a schedule, and remove a rule whose exceptions outnumber its true hits or whose subject is gone. A hundred PRs is too few to prove an effect, so treat the result as a sign.

## Gaps in this note

- I read no paper from raw text. PDFs couldn't be opened here, so I used the HTML versions through WebFetch. The fact check read the most important ones raw.
- The CACM articles from Google and Facebook weren't readable. Google's points come from its own book, Facebook's from an archived copy.
- I ran neither ast-grep, Semgrep, actionlint nor zizmor. None is installed here, and I installed nothing.

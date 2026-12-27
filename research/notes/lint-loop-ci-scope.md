# How the two checks run in CI

Research agent report, 2026-12-27, saved with its references to a draft of the plan taken out. It builds on [the practice note](lint-loop-practice.md) and covers what the lint loop's two checks run on a PR, how long that may take, and what makes such a check unreliable. [The design](../../docs/superpowers/specs/2026-12-27-lint-loop-design.md) says which of its proposals were taken. The job `failing-calls` and the test runner `run-failing-calls.sh` are planned and not in the repo yet.

Marks: **[R]** raw text read, **[E]** read through a tool that extracts or summarises, **[S]** seen only in a search result. **[local]** is something I checked in the repo, read-only. **[calc]** is my own arithmetic. Where I draw a conclusion that no source states, I say that it is mine.

## The short version

Checking only the changed scripts on a PR is well supported, on one condition that the design's first version didn't meet: everybody I could read who does this also runs everything soon afterwards, after each merge, every few hours or at each deploy. Nobody waits for the release. At present the PR from `dev` to `main` comes almost daily, so the gap is about a day, but nothing guarantees that. A full run after each merge into `dev` closes it.

Three identical runs prove very little. They only rule out that the check gives a different answer in more than 63% of its runs. To rule out 10% takes 29 runs, and 5% takes 59.

The guard comparison has a source of chance built in. The guard stops judging after 7 seconds and then refuses. On a slow machine the old guard's time-out looks like a rule that the new one dropped, and the new guard's time-out hides a rule that it did drop.

The design's rule on "looked at nothing" is right, and GitHub's documentation shows why it's needed: a skipped required job counts as passed. The rule catches zero, though, and not a drop from 300 calls to 5.

The 8 to 12 minutes fit what teams use. I found no measurement of what waiting does to agents.

## Findings

### Selecting by what changed

**How much a selection misses.** Meta's selection, a model that picks tests by the chance that they fail, catches over 95% of single test failures and over 99.9% of the faulty changes, for a third of the test runs. The paper is explicit about what makes that acceptable: all tests run "once every few hours" on the newest `master`, and a release can only be cut from a version that passed. Most faults found in that later run come from changes that landed at the same time, and fewer from the selection. A batch run also has a price: it doesn't show "which of the diffs was a culprit". **[R]** [Machalica et al. 2018](https://arxiv.org/abs/1810.05286)

On 935 replayed builds of 22 Java projects, selection missed 39 failures, and 38 of those were flaky. The same paper warns about our kind of change: files that aren't source code (`.json`, `.properties`) were touched in 7.5% of commits on average, and the dynamic tool Ekstazi "has a relatively high risk to miss selecting a test affected by non-source-code changes". **[R]** [Shi, Zhao and Marinov 2019](https://par.nsf.gov/servlets/purl/10175678)

**Static against dynamic.** For Java, dynamic selection by file (Ekstazi) picked 20.6% of the tests and static selection by class 29.4%. The static one was unsafe in 0.2% of revisions, because of reflection. Static selection by method was unsafe in 10.6%. **[R]** [Legunsen et al. 2016](https://www.cs.cornell.edu/~legunsen/pubs/LegunsenETAL16StaticRTSStudy.pdf) Files, rather than functions, are the right unit for both.

The closest thing to our textual rule is BabelRTS, which finds dependencies in any language with regular expressions. On 500 commits of 10 Python projects it was safe for only 76.6% of them. The misses came from imports that nobody writes out, wrong assumptions about the source folder, and plugins loaded at run time. A rule that takes too much, by going on names alone, was safe for 99.6% and still skipped 69.9% of the test files. **[R]** [Names Are All You Need, 2026](https://arxiv.org/html/2605.25356) The distance to our case is large: these are big Python projects, and I found no study of shell scripts.

**In this repo the textual rule is complete today. [local]** I looked for a loader of every `.jq`, `.md`, `.json`, `.sh`, `.pl` file and Dockerfile in `.github/agent-gate` and `.github/verifier` with the design's rule. Each has at least one, and every `source` line names its file literally. The three causes in the Python study don't occur here. The rule has no answer yet for a file without a loader: it picks nothing, and the check is green.

**It leaves callers out. [local]** The design says that a script that others call is checked itself, so its callers aren't added. That covers how the script handles its own failing calls. It doesn't cover a change to what the script returns, which can make a caller take a failure for an answer. `checks` is named by 13 scripts, `classify` by 6, `text-check` and `verify-rules` by 5 each, and `apply` and `gate` by 3 each. The fault around `checks` that shows up in `review-rerun` is of this kind.

### What teams run in full, and when

| Team | On a PR | Everything |
|---|---|---|
| Meta **[R]** | selected | every few hours, and before a release is cut |
| [Google](https://abseil.io/resources/swe-book/html/ch23.html) **[R]** | fast, reliable tests | after submit |
| [Shopify](https://shopify.engineering/spark-joy-by-running-fewer-tests) **[R]** | selected by a recorded call graph | at every deploy |
| [GitLab](https://docs.gitlab.com/development/pipelines/) **[R]** | selected until the change is approved | after approval, so before the merge, and on `master` |
| [Microsoft's tool](https://learn.microsoft.com/en-us/azure/devops/pipelines/test/test-impact-analysis) **[R]** | selected | "recommended" at a set interval |
| [Anthropic](https://www.anthropic.com/engineering/redesigning-source-control) **[R]** | selected | after merge and before deploy |

Shopify counted what its selection missed: 5 failing tests in 8,360 merged commits. **[R]**

**A full run only at the release is a known weak spot.** The most direct evidence is Google's Takeout team. Its broken configurations came to light after the nightly deploy. Checking before the submit that every server starts prevented 95% of the servers broken by configuration and halved the failed nightly deployments. Running the end-to-end tests within two hours of the submit, and no longer after the nightly deploy, cut the "culprit set" (the changes that could have caused a fault) "by 12 times". **[R]** [Software Engineering at Google, ch. 23](https://abseil.io/resources/swe-book/html/ch23.html) It is one team's account, not a controlled study.

**In this repo [local]:** `main` got 21 merges between 15 and 26 December, one to three on most days, while `dev` got 27 to 165 commits a day. A fault found on the release PR is therefore about a day old, and hides among dozens of commits.

**What teams do when the selection doesn't know a file.** Microsoft's tool runs everything for a file type it doesn't know. Shopify runs "every single test" for a file it can't trace. GitLab runs everything when files change that the selection can't trace. Stripe always runs tests that search for files. **[R]** ([Stripe, 2026](https://stripe.dev/blog/selective-test-execution-at-stripe-fast-ci-for-a-50m-line-ruby-monorepo))

**Would a dynamic selection be better?** Stripe records which files each test opens, because static analysis picks too little in Ruby. Shopify and GitLab record too. The price is a stored index that ages. Shopify's can be out of date, which is why everything still runs at each deploy, and Anthropic reports that with stale data a new or repaired test "won't run until the listener catches up". **[R]** ([Anthropic, 2026](https://claude.com/blog/agentic-coding-is-straining-ci-heres-how-we-scaled-test-impact-analysis-at-anthropic)) For a few dozen scripts with literal file names I see no gain in replacing the textual rule. Recorded data is a good way to test it.

### Waiting time

[DORA](https://dora.dev/capabilities/continuous-integration/) names an "upper limit of about 10 minutes" and [Fowler](https://martinfowler.com/articles/continuousIntegration.html) has the same guideline. **[R]** A survey by Hilton et al. found 10 minutes to be the most accepted duration, and Ghaleb et al. found that 40% of 104,442 builds took over 30, both as cited in a [2024 paper](https://arxiv.org/html/2405.00796); I didn't read the originals. Google's developers waited about 11 minutes on average to submit. **[R]**

A Google experiment with build times found no threshold: every improvement helped. It also found that people plan by the time they expect, so a predictable duration counts as well. **[E]** ([a newsletter's account of Jaspan and Green 2023](https://newsletter.getdx.com/p/build-times-and-developer-productivity); I didn't read the paper.) So 10 minutes is a convention, not a measured limit.

**For agents I found no study that varies CI duration.** Two things come near. A Claude Code subagent's prompt cache lasts five minutes, against an hour for the main conversation on a subscription, so any longer wait makes a subagent read its context again; 10 or 12 minutes makes no difference there. **[E]** ([Claude Code docs](https://code.claude.com/docs/en/prompt-caching)) And in 3,000 repair attempts, forbidding agents to run tests changed the share of solved tasks by 1.25 points, which wasn't significant. Of the failed cases, 81 to 100% had passed the agent's own validation. **[R]** ([To Run or Not to Run, 2026](https://arxiv.org/html/2606.26978)) That supports a check the agent didn't write itself.

The strongest opposing view is OpenAI's report on a repo written by agents. It keeps "minimal blocking merge gates", handles flakes "with follow-up runs", and says that "corrections are cheap, and waiting is expensive". **[R]** ([Harness engineering](https://openai.com/index/harness-engineering/)) It gives no measurement, and here one owner has to notice what needs correcting.

### Flaky checks

**What they do to trust.** At Google, 84% of the changes from pass to fail involved a flaky test, and people started to ignore real failures. **[R]** ([Google 2016](https://testing.googleblog.com/2016/05/flaky-tests-at-google-and-how-we.html)) Its book says that tests "begin to lose value" near 1% flakiness; Google sits around 0.15%. **[R]** ([ch. 11](https://abseil.io/resources/swe-book/html/ch11.html)) In 1,960 Java projects on GitHub Actions, 3.2% of builds were rerun, and 67.73% of the examined reruns came from a flaky build. **[R]** ([2026](https://arxiv.org/html/2602.02307))

**What agents do with a red check.** I found no study that counts how often agents rerun until green. The nearest evidence comes from a production system that lets agents repair flaky tests. Of nine PRs that engineers closed with a stated reason, four only raised a time limit and one divided the time budget differently, "which hid a real failure". **[R]** ([Eon, 2026](https://arxiv.org/html/2612.14604)) An [opinion piece](https://tianpan.co/blog/2026/07/02/flaky-tests-poison-agent-loops) says agents "fix" correct code after a flake. It has no data. **[R]**

**What repeated runs prove. [calc]** If n runs agree, this is the highest rate of deviating runs that is still compatible with that, at 95% confidence:

| Identical runs | Rate not ruled out |
|---|---|
| 3 | up to 63% |
| 5 | up to 45% |
| 10 | up to 26% |
| 20 | up to 14% |
| 29 | up to 10% |
| 59 | up to 5% |
| 299 | up to 1% |

Put the other way round, three runs miss a check that deviates in 1 of 10 runs 73% of the time, and one that deviates in 1 of 20 runs 86% of the time. The Eon system uses this formula as its rule for calling a repair done. **[R]** Another study ran 24 test suites 10,000 times. Ten reruns would have found 26% of the 811 flaky tests, and 100 reruns 45%. **[R]** ([FlakeFlagger 2021](https://www.jonbell.net/preprint/icse21-flakeflagger.pdf))

The number of cases makes it worse. With 7,400 commands, a chance of 1 in 10,000 per command makes 52% of the runs differ. **[calc]**

**What finds flakiness cheaply.** GitHub found that repeating on the same machine exposed 25% of its flaky failures, and repeating three times under different conditions (same process, shifted clock, another host) exposed 90%. Commits with a flaky red build went from 1 in 11 to 1 in 200. **[R]** ([GitHub](https://github.blog/engineering/engineering-principles/reducing-flaky-builds-by-18x/)) In 52 projects, 46.5% of the flaky tests depended on the machine's resources, CPU most of all. **[R]** ([RAFT 2023](https://arxiv.org/html/2310.12132)) Added load doesn't always help: for Python tests it found 37.2% against 35.8% for plain reruns. **[R]** ([2026](https://arxiv.org/html/2609.25528)) Meta computes a score from runs that happen anyway. **[R]** ([Meta 2020](https://engineering.fb.com/2020/12/10/developer-tools/probabilistic-flakiness/))

**This repo's own flakes come from time limits. [local]** `research/notes/repeated-mistakes.md` records that the guard's test runner fails up to 5 of 1,640 cases on a busy Mac, mostly different ones each time, and none on an idle one. The cause is in `review/git-guard.sh`: after 7 seconds it stops judging, refuses the command if it may name git, and otherwise lets it through. The refusal text is the same as for a command that is too long to read, so only the elapsed time tells the two apart. At the worst rate seen, 7,376 commands judged by two guards would give about 45 time-outs. **[calc]** I don't know the rate on GitHub's machines.

### Checks that pass because they looked at nothing

**GitHub's rules, from the current docs. [R]**

- "A job that is skipped will report its status as "Success". It will not prevent a pull request from merging, even if it is a required check." ([conditions](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-jobs-with-conditions))
- A job that depends on a failed job is skipped and "may not block merging". The documented remedy is `always()` together with `needs`. ([troubleshooting](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks))
- A whole workflow that a path or branch filter skips stays "Pending" and blocks the merge.
- `needs.<job>.result` is `success`, `failure`, `cancelled` or `skipped`. With `continue-on-error`, a failing step counts as `success`.
- Runs started by `schedule` or `workflow_dispatch` don't count for a PR's required checks.

The existing `check` job in `ci.yml` uses `always()` and compares each result with `success`, so it already handles all of these.

**How common it is.** In 142,387 GitLab jobs of one company, about 11% of the green jobs were rerun, which the authors take as a sign of a silent failure. Those reruns came a median of 6.9 hours later, against 11.4 minutes after a red job. Of 92 public reports of silent failures, 18% came from an ignored exit status. **[R]** ([2025](https://arxiv.org/html/2509.14347)) In 3.7 million Travis jobs, 12% of the passing builds held a failure that was deliberately ignored. **[R]** ([Gallaba et al. 2018](https://keheliya.github.io//papers/ase2018_gallaba.pdf)) In 19,905 Pharo tests, 294 had an assertion that never ran. **[S]**

**Guards in tools.** pytest ends with [status 5](https://docs.pytest.org/en/stable/reference/exit-codes.html) when it collected no test. GoogleTest has [flags](https://google.github.io/googletest/advanced.html) that fail a run in which no test was linked or selected. These catch only zero. TAP goes further: a test file announces how many tests it will run, as "a check that the test file hasn't stopped prematurely". **[R]** ([TAP 14](https://testanything.org/tap-version-14-specification.html)) I found no measurement of what a minimum count catches.

### GitHub's machines in December 2026

All **[R]**, from the [runner reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners), the [limits page](https://docs.github.com/en/actions/reference/limits) and the [image lists](https://github.com/actions/runner-images).

| | `ubuntu-latest` | `ubuntu-slim` |
|---|---|---|
| CPU and memory, public repo | 4 cores, 16 GB | 1 core, 5 GB |
| Job limit | 6 hours | 15 minutes |
| System | Ubuntu 26.04 | Ubuntu 24.04 |
| bash | 5.3.9 | 5.2.21 |
| jq | 1.8.1 | 1.7 |
| Docker | 29.4.2 | none inside the container |
| Ruby | 3.3.8 | not listed |

A free account runs 20 jobs at a time, over all its repos and both kinds of machine; Pro runs 40. A matrix holds at most 256 jobs. Standard machines are free for public repos.

`ubuntu-latest` moved from 24.04 to 26.04 between 19 October and 19 November. ([announcement](https://github.com/actions/runner-images/issues/14748)) The docs' own table still links it to the 24.04 list.

A `schedule` runs only from the default branch, can be delayed or dropped at busy times, and is switched off after 60 days without activity in a public repo.

### Splitting a run over machines

CircleCI splits by name, size or measured time, and calls time "the most accurate split". **[R]** ([docs](https://circleci.com/docs/guides/optimize/parallelism-faster-jobs/)) GitLab uses the times of the last pipeline on its main branch. **[R]** Playwright balances by the number of tests, and advises small, even files. **[R]** ([docs](https://playwright.dev/docs/test-sharding))

For completeness, Bazel fails a test that was split but whose runner never touched the status file, because such a runner would do all the work in each part or not know about parts at all. **[R]** ([test encyclopedia](https://bazel.build/reference/test-encyclopedia)) Knapsack lists files without a recorded time as leftovers. **[R]** I found no tool that afterwards compares what the parts did with the full list. That step is my own suggestion.

## What it means for the design

### Change

**1. Run everything after each merge into `dev`.** Design "How much runs on a PR". Add `push` to `dev` as a trigger for `failing-calls` with `--all`, with a concurrency group so that a newer merge replaces a waiting run. The 30 minutes the owner accepts are fine there, because nobody waits. It isn't a required check, so a red one has to reach somebody: the session-start note is the natural place. Use `push` and not `schedule`, which runs `main`'s copy and can be dropped. The comment in `ci.yml` says that a run after a merge adds nothing because the PR's run tested the merged result. That's true for tests that run in full, and not for a check that selects. Keep the full run on the PR to `main`.

**2. Give the comparison a third verdict for a time-out.** Measure how long each guard takes. An answer that took 7 seconds or more is `slow`, neither `deny` nor `allow`. Run it again alone. If it's still slow with the new guard only, that's a finding of its own; if the check can't settle it, exit 2. Without this, a time-out of the new guard hides a loosening, which is the one thing the check exists to find.

**3. Replace "three runs" as the proof against chance.** Design "Chance".

- Repeat each red hit on the spot. It's red only if it comes back; otherwise it's listed as unstable and counted. If the two runs are independent, a false hit that appears in 10% of runs then turns a run red in 1%. Flakes from a busy machine aren't fully independent, so the gain is smaller there.
- Before switching the check on, do 20 runs with a temporary matrix, some of them with the CPU kept busy, and write in the PR that 20 equal runs rule out a rate above 14%.
- Afterwards, count: every run after a merge on unchanged scripts is another sample.

**4. A changed file with no known loader means: check everything.** Exempt documentation by name. Microsoft, Shopify and GitLab do this.

**5. Add the direct callers of a changed script.** Design "What a PR checks". Only one level up. For most scripts that's 0 to 6 more; for `checks` it's 13, which comes close to a full run. If time doesn't allow it, leave callers to the run after the merge and say so under "Known costs".

**6. Use minimum counts as well as "not zero".** Design "Looking at nothing". In the comparison, each set needs a minimum number of commands and a minimum number that bash found to be forbidden. If the stand-ins break, no command counts as forbidden, and every guard passes. For the failing calls, compare the number of calls per script with the last full run and exit 2 on a large drop. Only a file the owner approves lowers a minimum. TAP's announced count is the precedent; the size of the allowed drop is a guess until there's data.

**7. Test the check on the machine it runs on, and pin that machine.** `run-failing-calls.sh` runs on `ubuntu-slim` with bash 5.2 and jq 1.7, while the check runs on `ubuntu-latest` with bash 5.3 and jq 1.8.1. Run that test runner in the `failing-calls` job too, or at least one script with a known fault. Name `ubuntu-26.04` instead of `ubuntu-latest`: the label moved two months ago, and a new bash or jq can change what the check finds on an unchanged script. It's also the system in the verifier's image.

**8. Tell agents what a red check means.** The message of both checks and `AGENTS.md`. A rerun is no fix. A different result on the same commit is a fault of the check and gets reported. GitHub's `run_attempt` field shows reruns for free, so the routine can list runs whose result changed.

### Keep

**9. The selection by text.** It's complete in this repo today. Let the full run test it: record which files of the repo each script really loaded, and turn red when the textual rule wouldn't have made that connection. That gives the safety of recorded data without an index that ages.

**10. The `check` job with `always()` and `== success`,** and jobs that start on every PR and say that there was nothing to check. Design "Looking at nothing".

**11. The split by measured time, with a fixed matrix and the test that compares it with the list of scripts.** Add two things: a listed script without a part is red, and each part prints the scripts it checked, so that `check` can compare them all with the full list.

**12. The 8 to 12 minutes.** Design "Constraints". They match common practice. Count the time in the queue as well.

**13. Exit status 2 for "the check itself failed",** and the test for a runner that stops early.

### Open, to be settled by measuring

**14. Whether a selection is needed at all.** Design "How much runs on a PR". The 12 minutes that ruled out "everything on every PR" were measured on the Mac. If a full run in a few parts stays within 12 minutes on GitHub's machines, run it on every PR that touches the three folders. That removes the selection, its tests and points 1, 4 and 5. Cost isn't the limit, since the repo is public. The 20 jobs at a time are: a PR starts 7 today plus the review and the gate, so two PRs with three more parts each reach the limit.

**15. How long the guard takes on GitHub's machines,** alone and with several at a time. It decides how many guards may run in parallel.

## What I couldn't find or read

I searched arXiv and the web for each of these and found nothing that measures it: what CI duration does to coding agents; how often agents rerun a check until it's green; how much a selection misses for shell scripts; what minimum counts catch.

Not read: Hilton 2016 and Ghaleb 2019 for their numbers on duration, Jaspan and Green 2023, Lam et al. 2020 and Gruber et al. 2021 on flaky tests, the rotten green tests paper, and Elsner et al. 2022 on selection across languages by tracing system calls, which would have been the closest match for bash. The files weren't available as text.

I didn't look at the repo's own runs on GitHub, because the brief forbids sending anything about the repo outside. So it's unchecked which image the jobs really get. The "Set up job" step of a `containers` run shows it.

I ran no test and changed nothing in the repo.

# Evaluating a reviewer and deciding when a human reviews

Research agent report, 2026-12-15, saved as returned.

Read-only research; I created no files. **[P]** means I fetched the primary page (quotes were extracted by the fetch tool, except the code.claude.com pages and the two bundled Claude Code skills, which I read in full). **[S]** means snippet or second-hand.

## A. Evaluating a review agent

**1. Benchmarks**
- **SWR-Bench** (academic, Sep 2025) [P] https://arxiv.org/html/2509.01494v1: a case is a whole PR. The set is 500 Change-PRs plus 500 Clean-PRs, not the 1,000 Change-PRs the saved report implies. An LLM judges whether each ground-truth point is "hit". Best F1 is 19.38%.
- **Martian** (2026) [P] https://github.com/withmartian/code-review-benchmark: 50 PRs, 173 golden comments. Three LLM judges ask "do these describe the same underlying issue?" Its own caveat: "Different LLM judges can score differently." The follow-up paper (Nov 20, 2026) [P abstract] https://arxiv.org/abs/2611.26942 scores 500K+ PRs by "if a developer acts on a bot's suggestion, we treat it as useful."
- **GitHub ReviewBench** (Oct 5, 2026) [P] https://blog.github.com/ai-and-ml/github-copilot/reviewbench-an-open-benchmark-for-ai-code-review/: 219 PRs, graded by Claude Sonnet 5; a hit must be "true, relevant, and non-trivial". Vendor-run. The post gives no scores and doesn't mention clean PRs.
- **Qodo** (Feb 4, 2026) [P] https://qodo.ai/blog/how-we-built-a-real-world-benchmark-for-ai-code-review: 100 PRs with 580 injected issues. A hit needs the right issue and the right file and line. Vendor-run, no clean set.
- **LangChain ReviewBench** (Jul 31, 2026) [P] https://langchain.com/blog/evaluating-code-review-agents-with-reviewbench: 59 tasks built from trusted reviewers' comments. A match is the "same underlying problem in the same code path"; best runs cover about 30%.
- **OpenAI** (Dec 1, 2025) [P] https://openai.com/safety-alignment/scaling-code-verification/: no public benchmark. "This evaluation has limits because the test set only includes issues humans have already identified."
- **Synthetic vs real** (Apr 9, 2026) [P abstract] https://arxiv.org/abs/2606.15689: "on real PRs alone, the best model achieves F1 = 0.066, compared to F1 = 0.847 on synthetic samples".

**2. Cases from own history**
- **Anthropic** (Oct 15, 2026) [P] https://claude.dev/blog/solving-code-review-at-anthropic/: "The team collected past PRs that caused incidents, with their fix-forwards and reverts, and had engineers who know that code confirm each bug and where it lived. The reviewer runs against that set daily."
  - Negatives: "We also run the reviewer on PRs we know are clean and count how often it reports something that would have led someone to make a harmful change."
- **Claude Code `/eval-builder`** [P] https://code.claude.com/docs/en/eval-builder: traces a fix, revert or incident back to the introducing PR. It pairs each with a healthy PR "of like size, area and age" (bundled skill text) and holds out a third once there are 20 bug PRs.
- **SWR-Bench** [P]: clean PRs are resampled to match on lines changed and commit count.
- **DoorDash** [S, ZenML summary; primary returned 403] https://www.zenml.io/llmops-database/building-trust-in-ai-code-review-through-comprehensive-benchmarking: about 1,000 candidates cut to 105 cases, covering benign PRs and reverted or hotfixed PRs, annotated by the PR authors.

**3. Judging a match**
- Every source above uses an LLM judge on "same issue"; Qodo adds a file and line check.
- Agreement: SWR-Bench "between any two evaluators ranged from 89.2% to 94.9%" [P]; GitHub's re-labelers "agreed with ReviewBench 96.6% of the time" [P].
- eval-builder [P]: "A bug counts as caught when more than half of its pull request's reviews give it a severity of important."

**4. Production metrics**
- **Anthropic** [P]: sorts every comment by response ("they fixed it, said it was wrong, said the behavior was intentional, or decided it didn't matter") and tracks rounds-to-pass. "Revert and incident rates are the guardrail".
- **Uber** (Aug 12, 2025) [P] https://www.uber.com/blog/ureview/: 75% marked useful, 65% addressed. Humans are a low bar: "only 51% of human-written comments are considered as bugs by the author and addressed".
- **Atlassian** (Jan 2026) [P abstract] https://arxiv.org/abs/2601.01129: 38.70% of comments led to a code change.
- **Queen's University** (Mar 16, 2026) [P] https://arxiv.org/html/2603.15911v1: agent suggestions adopted "16.6% vs. 56.5%" for humans.
- Called misleading: recall alone (Anthropic [P]: "It's easy to catch more bugs if you don't mind flagging a lot of non-bugs"), and acceptance ("human acceptance is a useful signal but not ground truth", DoorDash [S]).

**5. Tooling**
- **`/eval-builder`** [P]: needs a Claude subscription ("API keys aren't supported"), v2.1.346+, telemetry on and a full clone. It tests `/code-review` only: "These scores are for the `/code-review` command."
- **`claude plugin eval`** [P] https://code.claude.com/docs/en/plugin-evals: v2.1.269+, three runs per case, regex/tool/LLM graders, a no-plugin baseline and `--threshold`. "There are no custom-code graders." It fits a reviewer packaged as a plugin or skill.
- **promptfoo** [P] https://www.promptfoo.dev/docs/providers/custom-script/: an `exec:` provider runs any script, so you write the wrapper and rubric yourself.
- **Inspect** [P] https://inspect.aisi.org.uk/llms-guide.txt: Python, `--epochs`, `stderr()`, and `solver=claude_code()` with `sandbox="docker"`.
- **Braintrust, LangSmith**: pricing snippets only [S].

**6. How many cases**
- **Miller** (Nov 2024) [P] https://arxiv.org/html/2411.00640v1: detecting a 3-point gap needs "≈969" questions. At n = 198, raising samples per question from 1 to 10 cuts the minimum detectable effect from 13.2% to 7.5%.
- **Kotawala** (May 28, 2026) [P] https://arxiv.org/html/2605.30315: gives a paired formula. Applied by me, not reported in the paper, 50 cases detect only about a 23-point gap and 100 cases about 16.
- **eval-builder** [P]: "Aim for at least 20 that introduced a bug, and as many healthy ones", with two unchanged runs first to measure chance. Its skill text adds "200 findings ... suit a rollout decision".

## B. When a human must review

**1. Tiering schemes**
- **Anthropic** [P]: "A classifier reads the change and picks its risk tier. A second classifier asks whether this particular change needs another person". Low needs none, medium one person, high two. "Some paths always need a person, anything owners have listed as sensitive and any CI workflow file."
- **Claude Approvals** [P] https://code.claude.com/docs/en/approvals-policy:
  - Rules read paths, facts (`pr/diff_lines`, `pr/files_changed`, `pr/authors`, `pr/base`) and classifiers (`claude/code_review`, custom `repo/change_risk`).
  - "A condition can't read CI results". Classifiers get tested with `/eval-builder classifier <name>`.
  - Team and Enterprise plans only, so a solo plan can copy the design but not run it.
- **Rootly** (Nov 17, 2026) [P] https://rootly.com/blog/when-should-ai-be-allowed-to-approve-a-pull-request: AI approves only with "`risk:low`, confirmed by the reviewer", "a review score of 5 on the current head commit" and "no sensitive paths touched, including migrations". Shadow mode hasn't started.
- **GitHub** [P] https://docs.github.com/en/copilot/concepts/agents/cloud-agent/risks-and-mitigations: Copilot's draft PRs "must be reviewed and merged by a human", and workflows wait for a write-access user. Since Sep 1, 2026, admins may let Copilot approve on chosen paths [P] https://blog.github.com/changelog/2024-10-28-copilot-code-review-can-now-approve-pull-requests/.
- **Vercel** (Apr 6, 2026) [S]: LOW auto-approves; 100+ files or CODEOWNERS paths always go to a human; 0.2% of LOW PRs were reverted.
- **Meta** [P] https://arxiv.org/html/2410.06351v1: features include prior SEVs in the file, service criticality and author history.

**2. Diff size**
- Dropped: Rootly, "line count is a poor proxy for risk when an agent writes the diff" [P]; via InfoQ (Aug 7, 2026) [P], "The blast radius is."
- Still informative:
  - Anthropic [P]: "Most PRs over 1,000 lines get findings, and most small ones come back clean."
  - LLM reviewer F1 falls from 0.657 under 10 lines to 0.043 over 150 [P abstract, 2606.15689].
  - Meta keeps relative size as one of about a dozen features.
  - Rootly concedes of one miss: "A size cap would have kept it with a human."
- Replacements: path lists, a risk classifier, flags and an undo plan. Size survives as a capacity cap (Vercel's 100 files; Rewind's roughly 10,000 lines, per Rootly).

**3. The directing human**
- Counts: Anthropic [P], "the person directing the agent counts as one of the required reviewers". Claude Approvals [P], "the author alone can meet `seats: 1`", though "an agent's commits under another account don't make a person an author."
- Doesn't count: GitHub [P], "Prevents the user who asked Copilot cloud agent to create a pull request from approving it."
- Conditions: "An approval covers one specific commit" (Anthropic). Rootly found "In almost half, the last approval was attached to an earlier commit than the PR's final head."

## C. Repos CI can't prove

**1. Practice**
- **Isaac Lab** [P, workflow file] https://raw.githubusercontent.com/isaac-sim/IsaacLab/main/.github/workflows/build.yaml: GPU suites run on `[self-hosted, gpu]`. PR runs trigger on `labeled`/`synchronize`, with a performance-regression baseline job.
- **LeRobot** [P] https://raw.githubusercontent.com/huggingface/lerobot/main/.github/workflows/full_tests.yml: the GPU job runs after an approving review on non-fork PRs, on push to main, or manually. It runs `pytest ... -m gpu` and `make test-end-to-end`.
- **ROS `replay_testing`** [P] https://index.ros.org/p/replay_testing/: replays recorded MCAP into nodes; "Easy-to-use CMake for running in CI".
- **PX4** [P] https://docs.px4.io/main/en/contribute/ai_assistants: contributors state exactly what they ran (SITL, bench or flight) with logs. "An AI cannot have flown your vehicle."
- **ROS PMC** (Jun 29, 2026) [P] https://discourse.openrobotics.org/t/guidelines-for-ai-assisted-contributions-in-the-ros-project/55903: "You must understand every line of code you submit."
- **openpilot process replay** against reference logs [S; README returned 404].

**2. Reviewer without the sim**
- **PX4's AI review** [P] https://docs.px4.io/main/en/test_and_ci/ai_review: "It never builds or runs the pull request's code." It checks "test evidence, an accurate description, upgrade notes and documentation", lists missing evidence under "Before merge", and "never blocks a merge".
- **GitHub** (May 7, 2026) [P] https://blog.github.com/ai-and-ml/github-copilot/agent-pull-requests-are-everywhere-heres-how-to-review-them/: check CI weakening first; "Require a new test that fails on the pre-change behavior."

## Could not confirm
- Vercel and DoorDash primaries (404 and 403); their numbers are second-hand.
- Whether Isaac Lab's GPU runs are maintainer-gated, and what LeRobot's `make test-end-to-end` covers.
- Any team requiring human sign-off specifically on robot control code, or a HIL merge gate.
- Whether GitHub ReviewBench includes clean PRs; Copilot's 40.1% is second-hand.
- LLM "static simulation" accuracy (arXiv 2512.02002, abstract only).
- Agreement rates for Martian's and DoorDash's judges.

## What I would change in the saved recipe
1. Make real bug-introducing PRs (traced from fixes and reverts) the main recall set. Report mutation-style seeded bugs separately, since synthetic scores ran 0.847 against 0.066 on real PRs.
2. Pair each bug PR with a clean PR matched on size, area and age, at 1:1 rather than 15–20 against 20–30.
3. Call clean PRs "no known bug". Label comments on them as real or not before counting false positives.
4. Replace pass^k with majority-of-3 per finding. Run the unchanged reviewer twice before any prompt change to get the noise band.
5. Hold out about a third once there are 20 bug PRs, and don't tune on it.
6. Treat 30–50 cases as a regression check that only shows gaps of roughly 20 points. Grow toward 200 findings before choosing between close prompts.
7. Fix the SWR-Bench line: 500 Change-PRs plus 500 Clean-PRs.
8. Add a risk-classifier eval: past PRs labelled with the tier you would have wanted.
9. For sim-bound repos, add cases where the right finding is "no test evidence stated".
10. In production, sort comments by response (fixed, wrong, intentional, didn't matter) rather than tracking a single addressed rate.

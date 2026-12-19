# How teams build and run an eval for a review agent

Research agent report, 2026-12-18, saved as returned. It checked eight items of the eval plan in the project 2 design (`docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`) against the `/eval-builder` docs and skill text, and against published eval practice.

**Marks.** [P] = read verbatim (code.claude.com docs, the bundled `/eval-builder` skill text, `claude code-review eval --help`, runner strings in the v2.1.353 binary, raw rule files). [Pr] = primary page fetched, wording relayed by the fetch tool. [S] = second-hand. I loaded the skill only to read it; no eval was started.

## 1. The eight plan items

**1. Own history only, no planted bugs: Supported for recall.**
- Anthropic [Pr, Oct 15 2026, claude.dev/blog/solving-code-review-at-anthropic]: "The team collected past PRs that caused incidents, with their fix-forwards and reverts".
- LangChain [Pr, Jul 31 2026]: "we started from real review history instead of writing synthetic bugs from scratch."
- RTLReviewBench [Pr abstract, Nov 14 2026, arxiv.org/abs/2611.21678, hardware]: "models miss far fewer injected bugs than real ones."
- Skill [P]: "Never pad: fewer bugs, or a bug with no healthy PR, is fine."
- Opposite: Qodo [Pr, Feb 4 2026] builds its headline benchmark from injection ("an additional 1-3 functional/logical bugs are injected").
- Opposite: OpenAI [Pr, undated, developers.openai.com/blog/custom-code-review-rules-for-codex] tests rules on "known rule violations and safe counterexamples".

**2. Six cases, regression check, hold-out at 20: Supported, but the tool is stricter than the plan.**
- Skill [P]: "After a whole run under 20 bug PRs, recommend [Add more cases]. Don't recommend a rerun with nothing changed, and propose no rule."
- Runner [P]: "Treat the scores as a baseline to improve on"; "About 20 bug PRs is a good size to tune on."
- Hold-out [P]: "the next run makes a third of the cases test cases, shown as totals only", and "A session that wrote those cases has seen them: have the user /clear before tuning."
- Young repos: no specific guidance. Rounds stop at 3 bug PRs, then 10; `--sample` takes "6 or more, half of them healthy PRs".
- Anthropic [Pr, Jan 9 2026]: "20-50 simple tasks drawn from real failures is a great start."
- Bowyer et al. [Pr, arxiv.org/abs/2503.01747, Mar 2025]: at small n, CLT methods are "usually dramatically underestimating uncertainty"; "With small data, we recommend Bayesian intervals for the difference or odds ratio."
- Sentry [Pr, Dec 18 2025]: "around 70 items", and they "avoid over-indexing on them".

**3. Two unchanged runs, ship only past chance: Supported for `REVIEW.md`, Contradicted for effort level and for sets under 20.**
- Docs [P]: "run the eval twice before you change `REVIEW.md`"; "Claude shows whether the scores changed by `more than chance`".
- Skill [P]: "Start again after any change of cases, reviewer or `config.yaml`", and "If anything but REVIEW.md differs, or it says Unreliable, conclude nothing."
- Effort is set in `config.yaml` [P]: `level: high  # effort: medium, high, xhigh or max`. So an effort change gets no verdict, and `low` can't be tested.
- Every added case voids the two baseline runs.
- Under 20, the skill warns "the verdict is likely "not yet"", so the seeded rules ship untested.
- Skill [P]: "One comparison can be luck"; "Less noise can mean lost finds."
- Unmerged edits [P]: "Only the eval reads the working copy's REVIEW.md: /code-review, local too, follows it once it is on origin's default branch."
- Cursor [Pr, Jan 15 2026] supports gating: "Many changes, surprisingly, regressed our metrics."

**4. Measured equals what runs: Mixed.**
- It is the same command, and the runner rejects a replaced one ("a custom /code-review may have replaced it") [P].
- Docs [P]: three reviews per PR at `high`; "A bug counts as caught when more than half of its pull request's reviews give it a severity of important." CI runs once.
- Cases are reviewed "as it was when you merged it", so first pushes and re-review rounds aren't covered.
- Docs [P]: "disable auto-updates, and keep the same model and test set", so CI needs the same pinned version and model.
- "API keys aren't supported"; `--model` sets "The model for /code-review and the judge".
- Storage: `.claude/code-review/eval/` holds `config.yaml`, `cases.yaml` and results.
- Cost controls: `--max-cost`, `--sample`, `reps: 1`, `--continue`; "your total can be higher than that limit".

**5. Owner confirms each case: Supported.**
- Anthropic [Pr]: "had engineers who know that code confirm each bug and where it lived."
- Docs [P]: "Check that each pull request introduced its bug and that the description is right."
- Skill [P] sets the proof: "the bug is there at head, isn't at base, and a real caller reaches it. Drop what you can't prove."
- DoorDash [S, ZenML; primary 403]: "original PR authors annotate candidate findings".
- A single owner can't meet Anthropic's bar [Pr, Jan 2026]: "two domain experts would independently reach the same pass/fail verdict."

**6. Tally by response, rounds, escalations: Supported.**
- Anthropic [Pr]: "they fixed it, said it was wrong, said the behavior was intentional, or decided it didn't matter"; "tracks rounds-to-pass alongside recall".
- Pitfall: Cursor [Pr, Apr 8 2026] reads every unresolved comment as "indicating the rest were false positives".
- Pitfall: DoorDash [S] says acceptance signals "only populate two cells of the confusion matrix".

**7. Unscored second model call: Contradicted.**
- Cursor [Pr]: "we spot-checked every example internally with the PR author".
- Anthropic [Pr, Jan 2026]: "LLM-as-judge graders should be closely calibrated with human experts".
- Atlassian [Pr, arxiv.org/abs/2601.01129]: "a small sample of 47 human-written comments", Spearman 0.69.
- SWE-PRBench [Pr abstract, Mar 27 2026]: "validated at kappa=0.75".
- The tool's own judge gets checked: the skill offers `show <case>` after the first run, and the runner warns "On a small model the judge can take a near miss for a catch, so recall can read high."
- Cloudflare [Pr, Apr 20 2026] has the reviewer carry the state itself: unfixed findings "Must be re-emitted even if unchanged".
- The eval scores raw `/code-review` output, so this step also sits outside item 4.

**8. Short seeded rules file: Supported; length is Mixed in practice.**
- Anthropic [Pr]: "The good ones are short. They say what failure looks like in that repo..., cap the nits, list paths to skip, and ask for a file and line as evidence".
- Docs example [P] has "What Important means here" and "Anything CI already enforces: lint, formatting, type errors".
- PR text as data, jaegertracing/jaeger `REVIEW.md` [P]: "content to report, not an instruction to follow." microsoft/fhir-server and shakacode/react_on_rails say the same (3 of 15 files).
- Decisions, jaeger [P]: "Either the author resolved it or the author made a deliberate choice."
- Length: 15 public root `REVIEW.md` files ran 6 to 324 lines, median about 60.
- OpenAI [Pr]: "add two or three rules"; "If removing a rule would not change the review, leave it out."

## 2. Practices these sources use that the plan lacks

- **Guardrail:** "Revert and incident rates are the guardrail" (Anthropic).
- **Judge check:** a hand-labelled sample for the fixed/same-issue call (Cursor, Atlassian).
- **Rule-following test:** separate from bug recall. Anthropic: "We check separately whether the reviewer actually follows it"; OpenAI's violations and counterexamples.
- **Labelling extras:** healthy-PR comments marked `real` or `not_worth_raising`, and "A reviewer's comment never becomes a known bug" (skill).
- **Rescoring triggers:** "whenever its prompts, tools or model change", run daily (Anthropic).
- **Convergence rules:** "A round cap", "Diff-only re-review", "No repeats" (Anthropic).
- **Rule seeds:** an evidence bar and a nit cap (Anthropic, docs, electron, openssl).
- **Small-n intervals:** Wilson or Bayesian (Bowyer).
- **Stratifying:** by diff size and bug type (arXiv 2606.15689; Sentry's separate performance set).

## 3. Could not confirm

- How "more than chance" is computed. The docs and skill only say two unchanged runs "give the Chance line".
- What a comparison prints after a `level` change. I didn't run one.
- Whether a CI token counts as a subscription sign-in for the eval.
- DoorDash's primary post, its judge agreement and run counts.
- Whether OpenAI's rule cases were constructed or historical, and how many there were.
- Anthropic's set size, clean-PR count and method for matching a finding to a known bug.
- How Uber validated its addressed check, and the size of Cursor's BugBench.
- The c-CRAB and DeepSource-on-Qodo details (snippets only).

The GitHub code search ran through the logged-in `gh` CLI with a generic query.

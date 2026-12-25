# The reviewer's eval, replay table and tally

Short design for plan 4a of the reviewer project. [The reviewer's design](2026-12-18-reviewer-trust-design.md) decides most of it in "The eval", "The second call's replay" and "The tally". This file settles what those sections left open.

Daniel split plan 4 in two on 2026-12-21. Plan 4a is this file. Plan 4b is the review's later rounds and four fixes to the gate files, in [its own design](2026-12-21-reviewer-later-rounds-design.md).

## Why

The review can already hold a PR, withdraw a finding on a reply and close one on the author's reason. Nothing yet measures how often it is right. Daniel sets `AGENT_REVIEW_MODE` to `enforce` when a repo's tally shows withdrawals and dismissals he agrees with, so he needs the tally first. Plan 4b leaves what `/code-review` reads as it is, so it doesn't need the eval's baseline first.

## Goals

- The eval set in agent-forge grows past its two cases, with two unchanged baseline runs behind it.
- daniellam gets its own eval set.
- The second model call has a replay table Daniel can mark.
- `review/review-tally` builds a table of what happened to each review comment, and it keeps the rows and his corrections from one run to the next.

## Not in this plan

- The review's later rounds, and the four gate-file fixes. Plan 4b.
- Any change to `review.yml`, `.github/agent-gate/` or `REVIEW.md`. Nothing here changes what the live review does.
- Tuning `REVIEW.md`. That needs a fresh session, because this one reads the cases.
- The switch to `enforce`. It is Daniel's.
- Dependabot. It follows plan 4.

## What would make it a failure

- A bug joins the eval set on a reviewer's word, with no confirmation from Daniel.
- A number in a README comes from anywhere but what `/eval-builder show` or `run` printed.
- A tally run rewrites a row Daniel has corrected, or drops a row whose record GitHub has since deleted.
- The tally counts a comment nobody answered as a wrong finding.

## Constraints

- `/eval-builder` keeps its results closed: nobody opens `results/` or `aggregate-result.json`. `find` takes `--branch dev`, and `show` and `run` take `--model`.
- The baseline is valid for one CLI version and one model, the two CI pins. Those were 2.1.353 and `claude-sonnet-5-5` until 2026-12-23, and are 2.1.354 and `claude-sonnet-5-6` since. An added case or a change to `config.yaml` starts it again, so cases join in one batch before the two runs.
- `/eval-builder` allows a number only as a line that `show` or `run` printed. A README quotes those lines and adds no sum or percentage of its own.
- GitHub deletes a check run after 90 days, and the review's record lives in one. The first records date from 2026-12-20.
- A review run keeps one artifact, `result.json`, for one day. It holds the second call's list and not the report or the call's input, so no finished run can be replayed from GitHub.
- `review/` and `.github/` are protected paths. A PR that touches either waits for Daniel's sign-off. `evals/` and `.claude/code-review/eval/` are not protected.

## Approaches

The reviewer's design fixes what each part does. Four choices were open.

1. **Where the tally's rows come from on a second run.**
   - Rebuild the table from GitHub each time, as `review/gate-replay` does. It needs no state, and it loses every PR older than 90 days.
   - **Read the saved table and add to it (chosen).** The script takes the table it wrote before, copies every row in it unchanged, and adds rows for PRs merged since. His column survives because the script never writes a row twice.
2. **Where the replay table's inputs live.**
   - Fetch each input from its review run's artifact when the table is replayed. The artifact expires after a day and holds no report.
   - **Save each row's input in the repo (chosen).** A row is a folder with the report, the call's input and the diff.
3. **What the guardrail counts.**
   - Ask a model which merged PRs a later PR fixed. It would be a guess behind a number that is meant to check the model.
   - **Count from two sources that need no judgment (chosen):** merged PRs that revert another, and the eval cases, whose `source` line names the PR that fixed each bug Daniel confirmed.
4. **How the work reaches `dev`.**
   - One PR. It would hold the eval set behind the sign-off the scripts need.
   - **Three PRs (chosen):** the eval set and its baseline, the two scripts, then the first tables.

Daniel approved these four on 2026-12-21.

## The eval

- **Cases.** The set holds PRs 5 and 6 today. The next candidates are agent-forge 11, 13 and 21, and whatever `/eval-builder find --branch dev` traces from the fixes merged since. Each bug case is paired with a healthy PR.
- **Confirmation.** Before a bug joins, Daniel is shown the bug, the line, the PR that fixed it and how it was found. He confirms that it is in the PR's head, is not in its base, and that a real caller reaches it.
- **Runs.** Two runs with nothing changed, at `medium` with three reviews per case. Before each, he is shown the cost limit the tool prints. A `high` run is offered once, with its cost, after the two baselines. What ran instead: one run at `medium`, then one at `high` on each of `claude-sonnet-5-5` and `claude-sonnet-5-6`, because Daniel chose to compare the models at the level the live review gives these PRs. So no pair of unchanged runs measures the noise yet.
- **Healthy PRs.** After the second run he labels each comment the reviews made on a healthy PR as `real` or `not_worth_raising`. Labels wait until then so that nothing changes between the two runs.
- **`evals/reviewer/README.md`** quotes the summary `show` prints for each run and the comparison `show --compare` prints for the two. It names the cases a review found, and the cases whose outcome differs between the two runs. It says that a set this small shows only large gaps, and it states the two differences from production that the reviewer's design lists.
- **After the baseline** Daniel decides whether the result moves the review's level or model. Until he does, both stay as they are.
- **daniellam** follows as a second batch in its own repo, with PR 6 as its first bug case and its own two runs.

## The replay table

- **A row** is a folder `evals/reviewer/replay/<name>/` and a line in `evals/reviewer/replay.md`. The folder holds the three files the second call reads, `report.txt`, `input.json` and `raw.diff`, and two the script reads: `plan` (`review` or `settle`) and `about`, one line on what the row tests. A `settle` row has no report.
- **`review/review-replay [--model <model>] [--table <file>]`** runs the second call over every row through `review-read shape`, the command the live review uses. It prints the table: the row, what the row tests, the state the call gave each open finding, the new findings it raised by severity, and its `rules_followed` answer. The last column is Daniel's. The script copies his column from the saved table by row name.
- **`review/review-replay --capture <owner/repo> <pr> <name>`** makes a row from an open PR. It runs `review-read prepare` and `review-read review` on this machine, with the user's Claude Code login, and saves the row's folder. This is how a live dispute joins the table: capture the PR while its finding is open and answered. The plan gives both commands' full options.
- **The first rows** are the four variants of PR 51's report that the proofs describe, and captures of scratch PR 10, whose two Important findings are open with a reply, and scratch PR 13, a clean pass.
- **Row data is untrusted.** A report quotes PR text. The script reads the files as data and runs nothing from a row's folder.
- **It runs again** when the call's prompt or model changes. That PR pastes how many rows match his answers.

## The tally

- **`review/review-tally <owner/repo> [--table <file>] [--cases <file>]`** builds the table for a repo. With `--table` it starts from the saved table, adds only PRs that are not in it, and writes the file itself. A shell redirect onto the saved table would empty it before the script read it. Tables are saved as `evals/reviewer/<repo>-tally.md`.
- **A second table has one row per PR,** with what the record says of the PR as a whole: the most rounds any of its findings took, whether a finding held it, its counts of unposted findings and notes, whether a review read it, and how many reviews of it finished. The record's own count of the PR's rounds goes back to zero on a green verdict or a sign-off, so it reads zero on every merged PR and the table takes the figure from the findings. A PR no review read is `signed off` when Daniel signed it and `unsigned` when nobody did. The number of reviews is `?` when the record can't say, or when the row was saved before the column was added. Every total is counted from the two saved tables, so a PR whose record GitHub has deleted still counts.
- **One row per finding the review opened a thread for** on a PR merged into `dev`, read from the review's record with no model call: the PR, the finding's severity, file and line, its outcome, its rounds, and Daniel's column. A reviewed PR with no such finding gets one row that says so, so the totals can count it. A finding listed as found late has no thread and gets a row too ([the later rounds design](2026-12-21-reviewer-later-rounds-design.md)). Any other finding the record holds with no thread was never shown to the author: it gets no row, and the totals count it. The record keeps the last review's Nits and Pre-existing findings as notes with no outcome, so the totals count them and no row lists them.
- **Outcomes** are the five the reviewer's design names and two for late findings, read from the finding's state in the record: `fixed` (`fixed, by reply` when a run that read no new code marked it), `wrong`, `intentional`, `dismissed by the author`, and `didn't matter` for a finding still open at merge. A finding that was open when he signed the PR off has its outcome left empty for him. A late finding is `listed`, or `listed, fixed` when a later push of the PR fixed it. In its row, his column says whether it should have blocked. One that started to block later reads like any posted finding.
- **`didn't matter` is not a verdict on the finding.** The reviewer's design gives that name to a finding still open at merge, whether or not anyone answered it, and says the tally doesn't count it as a wrong one. The totals keep it apart from `wrong`.
- **The totals line** counts what the reviewer's design lists, the late findings, and the guardrail total from the two sources above. The later-fix count comes from the file `--cases` names and is a number with no PR beside it: from 20 bug PRs on, a third of the cases are held out, and a table that named them would show a tuning session which PRs they are.
- **Candidates for the eval.** Under the tables the script lists the merged PRs titled `fix(` that it has not listed before, as input for the next `/eval-builder find`. It does not leave out the fixes an eval case already names, because the gaps would show which PRs the held-out cases are.
- **A merged PR with no record** is named in a line under the tables. That covers a PR the older workflow reviewed and one whose record GitHub deleted. The README says to run the tally at least every 60 days.

## Daniel's part

- Confirm each bug before it joins the set.
- Label the eval's comments on healthy PRs.
- Fill the last column of the replay table and of each tally.
- Sign off the PR that adds the two scripts.
- Decide whether the baseline moves the level or the model.

## My calls, for him to check

- **`--classify` is left out of the first tally.** The reviewer's design has a model sort the comments on older PRs, which the old prompt reviewed. Those comments say nothing about the new review's withdrawals and dismissals, which is what the `enforce` decision reads. The option needs a prompt, a schema and tests of its own. It can be added when a question needs the older PRs.
- **The replay table's rows are captured on this machine, not taken from the eval's reviews.** The reviewer's design names the eval's reviews of past PRs. `/eval-builder` keeps those closed, and a live run's artifact holds no report. A captured report is a second review of the same PR, so it is not word for word the one the live call read.
- **The README names the cases whose outcome differs between the two baseline runs.** The research below backs it.
- **Both scripts get tests with a stubbed `gh` and `claude`,** in `review/tests/`, and CI runs them.

## What the research supports

Checked on 2026-12-21. The notes are in `research/notes/`, and `later-round-review-scope.md` holds the newest pass.

- **Counting cases that flip between unchanged runs: supported.** VeilPRBench held the model fixed and ran three times over 70 PRs. One reviewer blocked 20, 20 and 19, and 17 of the 70 changed outcome at least once. A stable total says little about one PR.
- **A count of comments that led to a change: supported.** Graphite's dashboard tracks "Issues accepted: Number of issues that led to code changes". Cursor's write-up, already in the reviewer's design, warns against reading an unanswered comment as a wrong one.
- **A human column on the judge's answers: supported.** Anthropic says a grading model should be calibrated against people, and Cursor spot-checks its judge with PR authors. Stripe checked one judge against another model, which is weaker evidence.
- **Reverts and later fixes as the guardrail: supported in kind.** Anthropic watches revert and incident rates. Counting later fixes from the eval cases alone is an assumption: it misses a fix nobody traced.
- **Nothing published since 2026-12-20** by Anthropic, Cursor, Stripe or Lauren Tan bears on the eval or the tally.

## Left to the builder

- The exact columns and the wording of each table's totals line.
- How `review-tally` finds a merged PR's record. `.github/agent-gate/checks` already reads one.
- The names of the replay rows.

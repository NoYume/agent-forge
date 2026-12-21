# Reviewer Eval, Replay Table and Tally Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Measure the reviewer: a larger eval set with two baseline runs, a replay table for the second model call, and a tally of what happened to each finding.

**Architecture:** The eval set is built and run with `/eval-builder`, in a conversation with Daniel. Two new scripts in `review/` write Markdown tables, on the pattern of `review/gate-replay`: `review-tally` reads the review's records through `checks last`, and `review-replay` runs `review-read shape` over rows saved in `evals/reviewer/replay/`. Nothing in `.github/agent-gate/`, `review.yml` or `REVIEW.md` changes.

**Tech Stack:** bash 3.2, jq 1.8.1, `gh`, the `claude` CLI at 2.1.353, model `claude-sonnet-5-5`.

**Spec:** `docs/superpowers/specs/2026-12-21-reviewer-eval-and-tally-design.md`. It builds on "The eval", "The second call's replay" and "The tally" in `docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`.

## Who runs what

- **Tasks 1, 2 and 6 are conversations with Daniel.** `/eval-builder` saves, labels and runs only what he has seen and said yes to. The session that runs them loads the `eval-builder` skill and follows it. No subagent runs them.
- **Tasks 3 and 4 are code,** written test first.
- **Tasks 5 and 7** use the scripts of tasks 3 and 4.

## Four PRs

| PR | Branch | Holds | Merges |
| --- | --- | --- | --- |
| A | `feature/reviewer-eval-set` | agent-forge's eval cases, `evals/reviewer/README.md` | after CI and review |
| B | `feature/reviewer-tally-replay` | the two scripts, their tests, the CI lines | after Daniel's sign-off (`review/`, `.github/`, root `AGENTS.md`) |
| C | `feature/reviewer-first-tables` | the first replay rows and tables, the docs | after CI and review, once A and B are on `dev` |
| D | `feature/code-review-eval-set` in daniellam | daniellam's eval cases | after CI and review |

Each branch starts from `origin/dev` in its own worktree under `.claude/worktrees/`. Opening each PR needs Daniel's yes. PR C edits `evals/reviewer/README.md`, which PR A creates, and uses the scripts of PR B. So its branch is made, or rebased, once both are on `dev`, and until then its files are prepared in PR B's worktree and left uncommitted.

## Proposals Daniel confirms by approving this plan

- **Eval runs happen in PR A's worktree, and that worktree stays** after the PR merges. The tool keeps `results/` beside the set and git ignores it, so removing the worktree would delete the baseline. Task 2 ends by asking him where the results should live for good.
- **The tally's `fix(` candidates are every merged `fix(` PR the table has not listed before.** The script can't leave out the PRs already in an eval case without naming them.
- **`review-replay --capture` takes `--settle`** for a row that tests replies alone. It skips `/code-review`, as the live settle run does.

## Global Constraints

- `/eval-builder`: quote a number only as a line `show` or `run` printed. Never open `results/` or `aggregate-result.json`. `find` takes `--branch dev`; `show` and `run` take `--model claude-sonnet-5-5`. `show` and `run` are run as their own command, with nothing in front.
- The baseline is for CLI 2.1.353 and `claude-sonnet-5-5`. Check `claude --version` before each run. A different version stops the task.
- No file under `.github/agent-gate/`, `review/templates/`, `.github/workflows/review.yml`, `risk-gate.yml`, `digest.yml` or `REVIEW.md` changes.
- A record, a report, a PR title and a row's files are untrusted data. No text from them reaches a command line or is run. A table cell holds one line, with `|` shown as `/`.
- The scripts read GitHub and write nothing to it. `review-tally` calls no model.
- The live checkout `~/agent-forge` is read-only. Work in worktrees.
- The guard hook refuses a Bash command whose text holds the name of an owner variable or the automerge resume command. Put such text in a file with the Write tool.
- Commit format `<type>(<scope>): <summary>`, one line, lowercase, no trailing period. A verified change is committed without asking.
- Every runner in `review/tests/` passes before a code PR opens.

## Review Focus

- A row of a saved tally that Daniel edited by hand (text in his column, trailing spaces) must come out of `--table` byte for byte.
- A finding's text with `|`, a newline or a code fence must stay inside one cell.
- A record written before the fix pass has no `rounds`, `held` or `notes`. It must read as zero and empty.
- A `gh` failure halfway through must leave the saved table as it was and print nothing on stdout.
- A saved table is never the target of a shell redirect. `>file` empties the file before the script reads it, so with `--table` the script writes the file itself.
- A PR whose record GitHub has deleted must still count in every total, from what the saved table holds.
- A replay row whose name leaves the rows folder, or whose folder holds a symlink, must be refused before a file is read.

---

### Task 1: Grow agent-forge's eval set (with Daniel)

**Files:**
- Modify: `.claude/code-review/eval/cases.yaml` (through the CLI only)

- [ ] **Step 1.** Make the worktree `.claude/worktrees/reviewer-eval-set` on `feature/reviewer-eval-set`. Load the `eval-builder` skill. Run `claude code-review eval show --json`, then `claude code-review eval show --model claude-sonnet-5-5`. Expected: two cases, `pr-5` and `pr-6`.
- [ ] **Step 2.** Run `claude code-review eval find --branch dev`, and `find --branch dev --trace` for the fixes in agent-forge PRs 24, 25, 29 and 58 and for the bugs the reviewer's design names in PRs 11, 13 and 21. Prove each bug from the code: it is at the PR's head, it is not at its base, and a real caller reaches it. Drop what can't be proven. Stop at 10 new bug PRs.
- [ ] **Step 3.** Take each case's `base` and `head` from `find --branch dev --resolve`. Pick a healthy PR for each bug PR with `find --branch dev --controls-for`.
- [ ] **Step 4.** Show Daniel the table the skill describes, one row per finding and per healthy PR, with how each bug was found (a review, or use). He confirms each bug. Ask [Save] [Change something].
- [ ] **Step 5.** On Save, add the cases with `claude code-review eval init --add-cases -`. Run `show`. Expected: the new count of cases.
- [ ] **Step 6: Commit** the eval folder alone: `chore(eval): add the confirmed cases to the code review eval set`

### Task 2: Two baseline runs and the README (with Daniel)

**Files:**
- Create: `evals/reviewer/README.md`

- [ ] **Step 1.** `claude --version`. Expected: 2.1.353. Run `show --model claude-sonnet-5-5` and put the command, cost, size, cost limit, time and billing in the question to Daniel. Ask [Run] [Not now].
- [ ] **Step 2.** Run 1: `claude code-review eval run --model claude-sonnet-5-5`, in the background, as the skill says for the sandbox. When it ends, run `show` and give him its summary line for line.
- [ ] **Step 3.** Run 2, with nothing changed, after the same question. The skill advises against a rerun under 20 bug PRs. Daniel's design asks for it: the two runs are the baseline and its noise. Then `show --compare`.
- [ ] **Step 4.** Labels: `show --extras`. Daniel labels each extra `real` or `not_worth_raising` himself. One `label` call per extra. Then `show`.
- [ ] **Step 5.** Write `evals/reviewer/README.md`, by the technical-writing rules:
  - the summary `show` printed for each run and the comparison, each in a code block, unedited;
  - the CLI version, the model, the level and the reviews per case;
  - which cases a review found and which use found;
  - the cases whose outcome differs between the two runs, by name, read from `show <case> --run <run>`;
  - that a set this small shows only large gaps;
  - the two differences from production: the eval counts a bug caught when two of three reviews rate it Important and production reviews once, and the eval scores the report and not the second call;
  - how to run it again, and what starts the baseline again.
- [ ] **Step 6.** Offer one `high` run with the cost `show` gives for it. If he says yes, run it with `level: high` in a copy of the eval folder given with `--eval-dir`, so `config.yaml` and the baseline stay as they are, and add its summary to the README.
- [ ] **Step 7.** Ask Daniel whether the baseline moves the review's level or model, and where `results/` should live once the worktree could go. Record both answers in the README and in the PR body as `Decided with the owner:` lines.
- [ ] **Step 8: Commit** `doc(eval): add the reviewer eval's baseline`. With his yes, open PR A: `chore(eval): grow the code review eval set and record its baseline`.

### Task 3: `review/review-tally`

**Files:**
- Create: `review/review-tally`, `review/tests/run-tally.sh`, `review/tests/tally-cases/bin/gh`, `review/tests/tally-cases/*.json`
- Modify: `.github/workflows/ci.yml` (the `bash -n` list, the `shellcheck` list, one test step), `AGENTS.md` (the list of runners), `docs/claude-code-setup.md` (the line that lists what CI runs)

**Interfaces:**
- Consumes: `review/templates/agent-repo/.github/agent-gate/checks last <owner/repo> <pr> "review verdict" code-review-penguin <head sha>`, which prints `{"sha", "state"}` and exits 3 for no record. The record's fields: `rounds`, `held`, `signoff.no_review`, `notes.nits`, `notes.pre_existing`, and `findings[]` with `id`, `state` (`open`, `fixed`, `wrong`, `intentional`, `dismissed`, `overridden`), `comment` (the thread's first comment, or null when the finding was never posted), `severity`, `path`, `line`, `text`, `rounds`, `by_reply`.
- Produces: `review-tally <owner/repo> [--table <file>] [--cases <file>] [--limit N]`. `--limit` defaults to 100. Without `--table` the Markdown goes to stdout. With it, the script reads the file when it exists, builds the new text in its temp folder and moves it over the file. It then prints one line on stdout that says how many PRs it added.

The file holds two tables. Under `## Findings`:

```
| PR | finding | severity | where | outcome | rounds | text | yours |
```

Under `## PRs`, one row per PR listed, with what the record says of the PR as a whole:

```
| PR | rounds | held | never posted | notes | no review |
```

- `rounds` in the first table is the finding's count and in the second the record's count for the PR. `notes` is the number of Nits and Pre-existing notes.

- One row per entry of `findings` whose `comment` is not null, which is a finding the author was shown in a thread. `text` is its first 120 characters. A finding with a null `comment` gets no row and is counted in the totals as never posted. A reviewed PR with no row gets one row with `-` for the finding and `clean` as the outcome, or `signed off, no review` when `signoff.no_review` is true.
- Outcome by state: `fixed` → `fixed` (`fixed, by reply` when `by_reply`), `wrong` → `wrong`, `intentional` → `intentional`, `dismissed` → `dismissed by the author`, `open` → `didn't matter`, `overridden` → empty. `overridden` is what the record calls any finding that was open when Daniel signed the PR off, so the empty outcome is his to fill. `didn't matter` is the name the reviewer's design gives a finding still open at merge, answered or not. It is deliberate: the totals count it apart from `wrong`, and nothing counts it as a wrong finding.
- Under the tables: one totals line, then `No record: #a, #b` when any, then `Candidates for the eval: #c, #d`, the merged PRs titled `fix(` among the newly listed.
- The totals line counts: PRs listed; findings per outcome; PRs at 0, 1, 2 and 3 or more rounds; PRs held (`held` true); findings withdrawn on a reply (`wrong`, `intentional`, `fixed, by reply`) and dismissed, each with how many have `agree` in his column; PRs signed off with no review; findings never posted; Nits and Pre-existing notes; reverts (merged PRs titled `Revert` or `revert`); later fixes (the bug cases in the `--cases` file, a number with no PR named, or `not counted` without the option).
- With `--table`, every line of either saved table that starts `| #` is kept first, unchanged, and a PR named in the `## PRs` table is not asked for again.
- Every total is counted from the two tables' rows, saved and new alike, and never from a record directly. So a PR whose record is gone counts as it did when it was read.

- [ ] **Step 1: Write the failing tests** in `run-tally.sh`, with `gh` stubbed as in `review/tests/signoff-cases/bin/gh`:
  - one PR whose record holds a finding in each of the six states gives the six outcomes above, and a Nit left `overridden` by a sign-off gives the empty outcome too;
  - a clean PR and a PR signed off with no review each give their one row;
  - a finding with a null `comment` gives no row and adds one to "never posted", and a PR whose only finding is such a one gets the `clean` row;
  - a PR with no record is named in `No record:` and has no row;
  - a record with no `rounds`, `held` or `notes` gives a row with `0` rounds and no error;
  - a text with `|`, a newline and a code fence stays in one cell;
  - `--table` with a hand-edited row keeps that row byte for byte in the file, adds only the PR that is new, and counts `agree` in the totals;
  - a second run with `--table`, in which the stub has no record left for a PR the file lists, gives the same totals line as the first;
  - `--table` on a file that does not exist creates it;
  - the totals line for a fixed set of four PRs, compared as one string;
  - `--cases` on a file with two bug cases and one healthy case counts 2 and prints no PR number from it;
  - a `gh` failure on the third PR gives a non-zero exit and nothing on stdout, and with `--table` the file is unchanged;
  - a repo argument that is not `owner/repo` is refused.
- [ ] **Step 2: Run** `review/tests/run-tally.sh`. Expected: every test fails, because the script is missing.
- [ ] **Step 3: Implement** `review/review-tally`. Follow `review/gate-replay` for the option loop, `die`, the temp folder and the trap. Build the whole output in the temp folder, and print it or move it over the `--table` file last.
- [ ] **Step 4: Run** `review/tests/run-tally.sh`, then `shellcheck -S error review/review-tally review/tests/run-tally.sh review/tests/tally-cases/bin/gh`. Expected: all pass, no finding.
- [ ] **Step 5.** Add the script, the runner and the stub to the two lists in `ci.yml`, add a test step after "run-review-flow", and add `run-tally.sh` to the runners named in `AGENTS.md` and `docs/claude-code-setup.md`.
- [ ] **Step 6: Run it for real,** read-only: `review/review-tally NoYume/agent-forge --limit 12`. Expected: rows for PRs 51, 55, 58 and 59 that match what their PR pages show, and the older PRs under `No record:`.
- [ ] **Step 7: Commit** `feat(review): add the tally of what happened to each review finding`

### Task 4: `review/review-replay`

**Files:**
- Create: `review/review-replay`, `review/tests/run-replay.sh`, `review/tests/replay-cases/` (two rows, a stub `gh`)
- Modify: `.github/workflows/ci.yml`, `AGENTS.md`, `docs/claude-code-setup.md`, as in task 3

**Interfaces:**
- Consumes: `review-read prepare <owner/repo> <pr> <head sha> <app slug>`, `review-read review <level>` and `review-read shape review|settle` from `review/templates/agent-repo/.github/agent-gate/`, with `REVIEW_DIR`, `REVIEW_MODEL` and `REVIEW_CLAUDE` set. `shape` needs `head`, `input.json`, `raw.diff` and an `empty/` folder in `REVIEW_DIR`, plus `report.txt` for `review`, and writes `list.json`: `rules_followed`, `not_checked`, and `findings[]` with `ref` (a finding's id, or `new`), `state`, `severity`, `path`, `line`.
- Produces:
  - `review-replay [--model <model>] [--table <file>] [--rows <dir>]`. `--rows` defaults to `evals/reviewer/replay` beside `review/`. The model defaults to `claude-sonnet-5-5`. Without `--table` the table goes to stdout. With it, the script reads the file when it exists and moves the new table over it, as `review-tally` does.
  - `review-replay --capture <owner/repo> <pr> <name> --about <text> [--settle] [--level medium|high|xhigh] [--rows <dir>]`. The level defaults to `medium`.
  - A row is `<rows>/<name>/` with `input.json`, `raw.diff`, `plan`, `about`, and `report.txt` unless the plan is `settle`.

The table opens with one line that names the CLI version and the model. Then:

```
| row | plan | about | settled | new | rules followed | yours |
```

- `settled` lists each finding the call answered that is not new, as `<id> <state>`. `new` counts the new ones by severity, such as `1 important, 2 nit`. A row whose call fails shows `error: <first line>` in `settled`, the other rows still run, and the script exits 1.
- `--table` copies the `yours` cell of the saved line with the same row name.
- A row name must match `^[a-z0-9][a-z0-9-]*$`. A row folder that holds a symlink, or lacks a file its plan needs, is refused by name before any of its files is read.
- `REVIEW_DIR` allows no underscore, so each run uses `mktemp -d /tmp/review-replay.XXXXXX`. The script writes `head` from `input.json`.
- `REVIEW_CLAUDE` is the caller's value when set, else `command -v claude`.
- `--capture` runs `prepare` with `GH_TOKEN` from `gh auth token` and the PR's head from `gh pr view`, then `review` unless `--settle`, and copies the row's files out. It refuses a name that exists.

- [ ] **Step 1: Write the failing tests** in `run-replay.sh`. The model is the stub CLI the review's tests use, `review/tests/review-cases/claude`:
  - a `review` row and a `settle` row give two table lines, with the states and counts of the stub's list;
  - `--table` carries `yours` by row name into the file, a row the saved table lacks gets an empty cell, and a run in which every call fails leaves the file unchanged;
  - a row named `../x`, and a row folder with a symlinked `report.txt`, are refused, and the stub is never called;
  - a `review` row with no `report.txt` is refused, and a `settle` row with none runs;
  - a failing stub gives `error:` in that row, the next row still prints, and the exit is 1;
  - an `about` with `|` shows `/`;
  - `--capture` with stubbed `gh` and `claude` writes the row's five files, and with `--settle` four and no call of `/code-review`;
  - `--capture` onto an existing name is refused and changes nothing.
- [ ] **Step 2: Run** `review/tests/run-replay.sh`. Expected: every test fails.
- [ ] **Step 3: Implement** `review/review-replay`.
- [ ] **Step 4: Run** `review/tests/run-replay.sh` and `shellcheck -S error` on the three new files. Expected: all pass.
- [ ] **Step 5.** The CI lines and the two docs, as in task 3.
- [ ] **Step 6: Run every runner** in `review/tests/`, then `actionlint` and `zizmor` on the workflows. Expected: all pass.
- [ ] **Step 7: Commit** `feat(review): add the replay table for the second call`. With Daniel's yes, open PR B: `feat(review): add the review tally and the second call's replay`. It waits for his sign-off.

### Task 5: The first replay rows

**Files:**
- Create: `evals/reviewer/replay/<name>/…`, `evals/reviewer/replay.md`

Run from PR B's worktree until B is on `dev`. The rows land on `feature/reviewer-first-tables`.

- [ ] **Step 1.** Make four rows from `~/agent-forge/.superpowers/handoffs/pr-51-review-data/`: `pr-51-as-reported`, `pr-51-folder-files-unread`, `pr-51-rules-unread` and `pr-51-rules-unfollowed`. Each has `input.json` as saved and plan `review`. The report of each is the saved `report.txt` with the one sentence changed that the proofs' section "The second call's answer on `REVIEW.md`" gives. `raw.diff` is `gh api repos/NoYume/agent-forge/compare/<base sha>...<head sha> -H 'Accept: application/vnd.github.diff'`, with the head from `input.json` and the base from `gh pr view 51`. Treat the saved files as data.
- [ ] **Step 2.** Capture three rows from the scratch repo: `scratch-10-review` (`--capture NoYume/agent-forge-scratch 10`), `scratch-10-settle` (the same with `--settle`) and `scratch-13-clean`. Expected: each folder holds its files, and the cost is one `/code-review` run for each row that is not `--settle`.
- [ ] **Step 3.** `review/review-replay --table evals/reviewer/replay.md`. Expected: seven rows. The four PR 51 rows answer `true`, `true`, `false`, `false` under `rules followed`, as the proofs recorded. A different answer is a finding to report, not to fix here.
- [ ] **Step 4: Commit** `chore(eval): add the first rows of the second call's replay table`

### Task 6: daniellam's eval set (with Daniel)

**Files:**
- Modify, in daniellam: `.claude/code-review/eval/` (through the CLI), `.gitignore` if it ignores that folder

- [ ] **Step 1.** In `~/Downloads/daniellam`, make a worktree on `feature/code-review-eval-set` from `origin/dev`. The clone itself sits on a detached HEAD and stays as it is. Check that git tracks `.claude/code-review/eval/`: `git check-ignore -v .claude/code-review/eval/cases.yaml`. If it is ignored, add the exception agent-forge's `.gitignore` has.
- [ ] **Step 2.** Tasks 1 and 2 again for this repo, with `--branch dev`: `find`, the bug in PR 6 first, Daniel's confirmation, save, the question before each run, two runs, labels.
- [ ] **Step 3.** Add daniellam's summaries to `evals/reviewer/README.md` in agent-forge, on the branch of PR C, under their own heading.
- [ ] **Step 4: Commit** in daniellam `chore(eval): add the code review eval set`. With his yes, open PR D into daniellam's `dev`.

### Task 7: The first tallies and the docs

**Files:**
- Create: `evals/reviewer/agent-forge-tally.md`, `evals/reviewer/daniellam-tally.md`
- Modify: `evals/reviewer/README.md`, `docs/claude-code-setup.md`, `docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`, `docs/superpowers/specs/2026-12-18-reviewer-trust-proofs.md`

- [ ] **Step 1.** `review/review-tally NoYume/agent-forge --cases .claude/code-review/eval/cases.yaml --table evals/reviewer/agent-forge-tally.md`, and the same for daniellam with its own cases file. Every later run is the same command. Compare three rows of each with their PR pages.
- [ ] **Step 2.** Add to `evals/reviewer/README.md`: what each table is, the command that makes it, each column, what the totals line counts, that Daniel fills `yours` with `agree` or his correction, that the tally must run at least every 60 days because GitHub deletes a record after 90, and how a dispute on a live PR becomes a replay row with `--capture`.
- [ ] **Step 3.** Update the docs, by the technical-writing rules. Daniel pre-approved doc changes for plan 4.
  - `docs/claude-code-setup.md`: a short section on the eval, the tally and the replay table, with the three commands.
  - The reviewer's design: in "The second call's replay", the rows are captured locally; in "The tally", `--classify` is not built and why; one line each, pointing to the 4a design.
  - The proofs: take "The second baseline run of the eval" out of "Not tested" and add the two runs' summaries as `show` printed them.
- [ ] **Step 4: Commit** `chore(eval): add the first review tallies` and `doc(review): describe the eval, the tally and the replay table`. With his yes, open PR C once A and B are on `dev`.
- [ ] **Step 5.** Give Daniel the three tables to fill: `evals/reviewer/replay.md` and the two tallies. His answers go in with a later commit, `chore(eval): record the owner's answers`.

## Not in this plan

- The narrower diff for later rounds, and the three gate-file fixes. Plan 4b.
- A longer life for the review's artifact, with the report and the call's input in it, so a live run could be replayed without a second review. It changes `review.yml`, so it is a candidate for plan 4b.
- `--classify` for the tally.
- Tuning `REVIEW.md`. It needs a fresh session.
- The switch to `enforce`, which is Daniel's.
- Dependabot.

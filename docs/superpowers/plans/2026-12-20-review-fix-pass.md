# Review Fix Pass Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix what the first night of the three-job review showed, before plan 4 builds its tally and eval set on the review's record.

**Architecture:** Every change is in the review's scripts and their tests. The rules stay in `review.jq`, the reading job's checks in `review-read result`, and the gate's rerun in `review-rerun`. The workflow files do not change, so this ships as an ordinary gate-files update with no rollout steps.

**Tech Stack:** bash 3.2, jq 1.8.1, the pinned `claude` CLI 2.1.353 for one local model check.

**Spec:** `docs/superpowers/specs/2026-12-18-reviewer-trust-design.md`, with the owner's decisions of 2026-12-20 listed below. Task 9 writes them into the spec.

## Decisions this plan implements

Daniel decided these on 2026-12-20:

- A disputed finding gets three rounds, not two, before it is closed on the author's reason or reaches him. Anthropic's reviewer uses three.
- A PR whose review is still red after three rounds reaches him with `needs-review`, whatever the findings.
- Later rounds review a narrower diff. This is not in this plan: it changes what the model reads and needs its own design and proof runs, so plan 4 designs it.
- Dependabot is added after plan 4. Not in this plan.

These four are the executor's proposals, and Daniel confirms them by approving this plan:

- **A finding the reviewer marks fixed in a run that only settles replies is recorded as `fixed`, and in `observe` it holds the PR.** Today the rules record it as `wrong`. On scratch PR 10 the push had removed the file, the next review kept the finding open by mistake, and the settle run then saw it was gone. The tally would have counted a real, fixed finding as a false one.
- **The second call says whether the report followed `REVIEW.md`, as a field in its answer.** Today a pattern searches the report for a sentence that says the file went unread. It gave two false reds on the first night. The commit's file, the logged read and the report's line naming the commit stay as script checks.
- **A line the reviewer gives is checked against the file.** The reviewer sometimes gives the line of the diff file, as in `src/ok.sh:87` for a 5-line file. Such a line is mapped back to the source line when the diff shows which one it is, and dropped otherwise.
- **The gate reruns the review after a sign-off when the review is green but still lists findings as waiting for the owner,** so the summary stops saying so.

Looked at and left alone: the `\'` in a summary's raw text. GitHub renders it as `'`, so nothing shows.

## Global Constraints

- Change the template in `review/templates/agent-repo/.github/agent-gate/` and copy it to `.github/agent-gate/`. CI compares them.
- No model runs in a job that can read `agent-verdict` unless it has no tools. No text the PR controls goes into a command line, a `run:` text or an environment file.
- Never read or print the model token or the app's key. Tests stub `security`.
- Bot text follows the technical-writing conventions: plain words, the point first, real names in backticks.
- Commit format `<type>(<scope>): <summary>`, one line, lowercase, no trailing period.
- Every runner in `review/tests/` passes before the PR opens.

## Review Focus

- A record written before this change has no `rounds` or `held` at its top level. It must read as 0 and false.
- A list from the second call without `rules_followed` must fail closed as `rules-not-read`, not crash.
- A finding's path that leaves the PR's tree (`../x`, an absolute path, a symlink) must get no line check that opens a file outside it.
- A sign-off dropped after it cleared waiting findings must list them as waiting again.
- A PR held for three red rounds that then passes must lose the count, so a later red review starts at one.

---

### Task 1: Three rounds for a disputed finding

**Files:**
- Modify: `review/templates/agent-repo/.github/agent-gate/review.jq` (`settle`, `why_held`)
- Test: `review/tests/review-cases.json`

- [ ] **Step 1: Change the tests.** Rename the six cases "two rounds, …" to "three rounds, …" and move each one's finding from `rounds: 1` to `rounds: 2` going in. Add "two rounds with a reply stay open": a finding at `rounds: 1` with a counted reply, kept open by the list, ends `open`, `rounds: 2`, not held, no label. The texts wanted: "Closed on the author's reason after three rounds. The summary keeps both reasons.", "Still open after three rounds. The owner decides this one.", and in the summary "It is still open after three rounds, and it is one the owner decides." and "It was closed on the author's reason after three rounds."
- [ ] **Step 2: Run** `review/tests/run-review.sh`. Expected: the renamed cases and the new one fail.
- [ ] **Step 3: Implement.** The two `.rounds >= 2` tests on an answered finding become `>= 3`, and the four texts change.
- [ ] **Step 4: Run** `review/tests/run-review.sh`. Expected: all pass.
- [ ] **Step 5: Commit** `fix(review): give a disputed finding three rounds`

### Task 2: A PR still red after three rounds reaches the owner

**Files:**
- Modify: `review.jq` (`fresh`, `judged`, `outcome`, `summary`, `bare`, the record comment)
- Test: `review/tests/review-cases.json`

**Interfaces:**
- Produces: the record's top-level `rounds` (number) and `held` (boolean). A record without them reads as 0 and false.

A run counts a round when it ends `open-findings` and the code or a thread changed since the last run: its plan is `settle`, or its plan is `review` and the record has a `reviewed` whose files differ from the facts'. The first review of a PR counts none.

- [ ] **Step 1: Write the cases.**
  - "a first red review counts no round": no record, one new Important finding → `record.rounds` 0.
  - "a red review after a push counts a round": `rounds` 0, files changed → 1.
  - "a red settle run counts a round": `rounds` 1, new reply, kept open → 2.
  - "a re-review for left-out findings counts no round": `left_out` 1, same files → unchanged.
  - "a carry counts no round".
  - "the third red round holds the PR": `rounds` 2 → 3, `record.held` true, `labels.add` `["needs-review"]`, and the summary holds "The review is still red after three rounds, so the owner decides this PR." Run it in `observe` and in `enforce`.
  - "a held PR is labelled once": `rounds` 3, `held` true → 4, `labels.add` `[]`, the sentence stays.
  - "a pass resets the count": `rounds` 2, the list marks every finding fixed → `rounds` 0, `held` false.
  - "a sign-off resets the count": plan `signoff` → `rounds` 0, `held` false.
  - "an older record has no count": a record with no `rounds` key, red after a push → 1.
- [ ] **Step 2: Run** the runner. Expected: the new cases fail.
- [ ] **Step 3: Implement** in `review.jq`. The label comes once, on the run that sets `held`. The sentence goes after the lead line of the summary while `held` is true.
- [ ] **Step 4: Run** the runner. Expected: all pass.
- [ ] **Step 5: Commit** `feat(review): hold a pr whose review is still red after three rounds`

### Task 3: A finding marked fixed in a settle run stays fixed

**Files:**
- Modify: `review.jq` (`settle`, `why_held`)
- Test: `review/tests/review-cases.json`

- [ ] **Step 1: Write the cases.** "a settle run that finds the code fixed, observe": plan `settle`, the list gives `fixed` → state `fixed`, `held` true, `labels.add` `["needs-review"]`, the reply starts "Fixed." and ends "The owner checks this before the PR merges.", and the summary lists it under "Waiting for the owner" with "The reviewer marked it fixed after a reply, with no new code." The same in `enforce`: state `fixed`, not held, no label. Change the existing case that wants `wrong` from a settle run's `fixed`.
- [ ] **Step 2: Run** the runner. Expected: they fail with state `wrong`.
- [ ] **Step 3: Implement.** Drop the mapping of `fixed` to `wrong`. In a settle run a `fixed` finding is held in `observe`, as a withdrawn one is.
- [ ] **Step 4: Run** the runner. Expected: all pass.
- [ ] **Step 5: Commit** `fix(review): record a finding a settle run finds fixed as fixed`

### Task 4: A sign-off clears the findings that waited for the owner

**Files:**
- Modify: `review.jq` (`sign_off`, `drop_signoff`, `summary`, the record comment); `review-rerun`
- Test: `review/tests/review-cases.json`; the `review-rerun` section of `review/tests/run-review.sh`

**Interfaces:**
- Produces: a finding's `cleared` (boolean), set by `sign_off` on every closed finding with `held` true, and removed by `drop_signoff`.

- [ ] **Step 1: Write the rule cases.** "a sign-off clears a withdrawn finding that waited": a record with one `wrong`, `held` finding and one open one, plan `signoff` → the summary has no "Waiting for the owner", and the finding has `cleared` true. "a dropped sign-off makes it wait again": that record, the gate shows no sign-off → "Waiting for the owner" lists it and `cleared` is gone.
- [ ] **Step 2: Write the rerun cases** in `run-review.sh`. "green with a finding waiting, and the gate has a fresh sign-off": the record's cause is `clean`, one finding `held` and not `cleared`, the gate's state `fresh` → one POST to the run's rerun, and the line names the reason "the review still lists findings as waiting for the owner". The same with the gate's state `stands` → no POST. The same with `cleared` true → no POST.
- [ ] **Step 3: Run** the runner. Expected: the new cases fail.
- [ ] **Step 4: Implement.** `summary` leaves a `cleared` finding out of "Waiting for the owner". `review-rerun`'s `read_review` also reads whether the record has a finding with `held` true, `cleared` not true and a state other than `overridden`.
- [ ] **Step 5: Run** the runner. Expected: all pass.
- [ ] **Step 6: Commit** `fix(review): stop listing findings as waiting once the owner signed off`

### Task 5: The gate reruns the review only when a rerun can change it

**Files:**
- Modify: `review-rerun`
- Test: the `review-rerun` section of `review/tests/run-review.sh`

- [ ] **Step 1: Write the cases.**
  - "a signed-off draft is not rerun": the gate `stands`, the review red, cause `draft` → no POST, and the line says "a rerun would not change a draft's review".
  - "a sign-off the review already counted is not rerun": the gate `stands`, the review red, cause `open-findings`, the record's `signoff` not null → no POST, "the review already counts the sign-off".
  - "a fresh sign-off over that record is rerun": the same with the gate `fresh` → one POST.
  - "a sign-off the review never saw is rerun": the gate `stands`, red, the record's `signoff` null → one POST.
  - "a run that started for another commit is not rerun": the run's `head_sha` differs from the head → no POST, "run <id> started for another commit, so nothing is rerun. Push, or reopen the PR, to start a review for this one."
- [ ] **Step 2: Run** the runner. Expected: the new cases fail.
- [ ] **Step 3: Implement.** `read_review` also returns whether the record holds a sign-off. The run's `head_sha` is read from the run the script already fetches.
- [ ] **Step 4: Run** the runner. Expected: all pass.
- [ ] **Step 5: Commit** `fix(review): rerun the review from the gate only when it can change the verdict`

### Task 6: The second call says whether the report followed REVIEW.md

**Files:**
- Modify: `review-shape-schema.json`, `review-shape-prompt.md`, `review-read` (`result`), `review.jq` (`list_ok` if it needs the field)
- Test: `review/tests/run-review.sh` (the `review-read result` checks and the prompt checks)

**Interfaces:**
- Produces: the list's top-level `rules_followed`: `true`, `false` or `null`. `report_ok` is true only when the commit has `REVIEW.md`, the log shows its read without an error, a line of the report names `REVIEW.md` beside the commit, and `rules_followed` is `true`.

- [ ] **Step 1: Write the checks.** "a list that says the rules were followed" → `report_ok` true. "a list that says they were not" → false. "a list with no `rules_followed`" → false. "a report with a sentence about folder files and a list that says followed" → true, in the three wordings seen: "Folder REVIEW.md files were not read", "Folder-level `REVIEW.md` files were not read", "it did not read folder REVIEW.md files". The schema requires the field, and the prompt holds the phrase "the root `REVIEW.md`". Remove the checks of the sentence pattern.
- [ ] **Step 2: Run** the runner. Expected: the new checks fail.
- [ ] **Step 3: Implement.** The schema gains `"rules_followed": {"type": ["boolean", "null"]}`, required. The prompt gains this, before "not_checked":

```
"rules_followed": whether the report read and followed the root `REVIEW.md` of the repository.
- true when the report says it read or followed that file.
- false when the report says it could not read it, did not follow it, or says nothing about it.
- A sentence about `REVIEW.md` files in folders, such as "Folder REVIEW.md files were not read", is
  not about the root file. It does not make the answer false.
- null when there is no report.
```

  `result` reads the field from `list.json` and drops the sentence pattern.

  Changed while executing: with the text above, the fourth model check in step 5 answered `true`. The shipped prompt says `true` also needs "no sentence says otherwise", and that one sentence saying the file went unfollowed is enough for `false`. `review-shape-prompt.md` has the wording that passed the four checks.
- [ ] **Step 4: Run** the runner. Expected: all pass.
- [ ] **Step 5: Check it with the model, locally.** Run `review-read shape review` four times with the pinned CLI, on the report of PR 51 unchanged, on it with "Folder-level `REVIEW.md` files were not read", on it with its first sentence replaced by "REVIEW.md could not be read from the default branch.", and on one that follows the rules in one sentence and says in a later one "e.g. REVIEW.md was not followed for the test files". Expected: true, true, false, false. Record the four answers and the cost in the ledger.
- [ ] **Step 6: Commit** `fix(review): let the second call say whether the report followed REVIEW.md`

### Task 7: A finding's line is a line of its file

**Files:**
- Modify: `review-read` (`result`)
- Test: `review/tests/run-review.sh`

A line is kept when the file is a regular file inside `pr/tree` and has that many lines. Otherwise, when line L of `pr/pr.diff` is an added or unchanged line in that path's part of the diff, the finding gets the source line it stands for. Otherwise the line becomes null. A path that is absolute, has a `..` part or is a symlink gets null.

- [ ] **Step 1: Write the checks,** on a fixture with a 5-line `src/ok.sh` whose line 5 is line 87 of `pr.diff`: line 3 stays 3; line 87 becomes 5; line 400 becomes null; a path not in the tree becomes null; `../outside` becomes null and no file outside the tree is opened; a symlink in the tree becomes null; a finding with a null line stays null.
- [ ] **Step 2: Run** the runner. Expected: they fail.
- [ ] **Step 3: Implement** in `result`, after the status is `ok` and before the result is written.
- [ ] **Step 4: Run** the runner. Expected: all pass.
- [ ] **Step 5: Commit** `fix(review): map a line the reviewer took from the diff file back to its source line`

### Task 8: Two failures in `review-run` that say nothing useful

**Files:**
- Modify: `review-run` (`start`, `finish`)
- Test: `review/tests/run-review-flow.sh`

- [ ] **Step 1: Write the checks.** "a PR answer with no state": `start` exits non-zero with "can't read the state of PR #7". "the facts can't be rewritten when the head moved": with a `jq` stub that fails on that call, `finish` ends the check red with a reason, not on the old facts.
- [ ] **Step 2: Run** `review/tests/run-review-flow.sh`. Expected: they fail.
- [ ] **Step 3: Implement.** The state is read once into a variable and checked. The `jq … && mv` line ends in `|| die`.
- [ ] **Step 4: Run** the runner. Expected: all pass.
- [ ] **Step 5: Commit** `fix(review): name two failures in review-run`

### Task 9: Copies and docs

- [ ] **Step 1: Copy** the changed templates to `.github/agent-gate/`. Run every runner and the template diffs. Expected: all pass.
- [ ] **Step 2: Docs.**
  - The spec: three rounds for a dispute, the count per PR, a settle run's `fixed`, the second call's `rules_followed`, the line check, and the decisions of 2026-12-20 (the narrower later rounds go to plan 4, Dependabot comes after it). The research table's row on the round count now cites Anthropic for three.
  - `global/AGENTS.md`, step 4: three rounds, and a PR still red after three rounds waits for the owner. Use `writing-for-agents`.
  - `docs/claude-code-setup.md`: the same, the new causes of `needs-review`, and when the gate reruns the review.
  - The proofs: the dropped sign-off ran on GitHub on scratch PR 10 at 20:23 UTC on 2026-12-20, when the pause dropped it; the `src/ok.sh:87` line is line 87 of the diff file; `\'` renders as `'`.
- [ ] **Step 3: Commit** each as `doc(<scope>): …`.

### Task 10: Prove it in the scratch repo, then open the PR

- [ ] **Step 1.** Copy `.github/agent-gate/` to the scratch repo's `main` and push.
- [ ] **Step 2.** Push a small change to scratch PR 13's branch. Expected: a full review runs, `review verdict` is written, and the record holds `rounds` and a list with `rules_followed`.
- [ ] **Step 3.** Open the PR into `dev` in agent-forge: `fix(review): fix what the first reviews showed`. It waits for the owner's sign-off, as every change under `review/` does.
- [ ] **Step 4.** After it merges and `dev` reaches `main`, run `agent-repo-setup --update` in daniellam and give Daniel the PR link.

## Not in this plan

- A narrower diff for later reviews of the same PR. Plan 4 designs it.
- Dependabot. After plan 4.
- The other deferred minors of plan 3.

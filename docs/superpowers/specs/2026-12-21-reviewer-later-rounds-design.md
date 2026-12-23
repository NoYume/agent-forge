# Later rounds of the review

Design for plan 4b of the reviewer project. [The reviewer's design](2026-12-18-reviewer-trust-design.md) says how the review works. This file changes what blocks a PR from its second review on, and fixes four faults in the gate files. Plan 4a's design is [the eval, the replay table and the tally](2026-12-21-reviewer-eval-and-tally-design.md).

## Why

Every review reads the whole PR, and two reviews of the same code don't find the same things. So a second review often raises a problem the first one missed, in code the author has not touched since. Each one blocks the PR and costs another round. PR 61 got three new Important findings at its first review, one at its second and two at its third.

Daniel wants fewer rounds without losing the finds. On 2026-12-21 he decided: when a later review finds a real problem in code the last push did not change, the review lists it without blocking, except for security and data loss, which still block.

## Goals

- From a PR's second review on, a new finding blocks only when the last push touched or caused it, or when it is about security or data loss.
- A listed finding stays visible, in the summary comment and in the tally, until it is fixed.
- A finding's line number is the line it is about.
- Daniel can see from the tally whether listed findings turn out to matter, and how many reviews each PR took.

## Not in this plan

- A change to what `/code-review` reads, to its level or model, or to `REVIEW.md`. The eval's baseline stays valid.
- A change to a PR's first review. Everything Important in it blocks, as today.
- The switch to `enforce`. It is Daniel's.
- Keeping the review's report for longer than a day. `review-replay --capture` already saves the inputs of an open PR.

## What would make it a failure

- A finding is listed when the script could not tell whether the push touched its code.
- A field the model fills in turns a finding the script would block into a listed one.
- A real problem disappears: it neither blocks nor shows in the summary.
- A run ends red or stops because the last reviewed commit can't be read.

## Constraints

- `.github/agent-gate/` is a copy of `review/templates/agent-repo/.github/agent-gate/`. Both change together.
- Workflows run from `main`, so nothing here acts on a live PR until Daniel merges `dev` into `main`. Records written by the current scripts must still work.
- The reading job holds the model token and can only read. The verdict job can write and calls no model. The files of a commit are only in the reading job.
- Text from a PR, a report or a record is data. No script runs it or puts it on a command line.
- A ruleset on `dev` requires every review thread to be resolved, so a finding that must not block can't have a thread.

## Approaches

### Telling whether the push caused a finding

1. **A script compares lines.** A finding blocks when the push changed its line. The answer is the same every time and PR text can't influence it. It misses a push that breaks a caller it did not touch.
2. **The second model call decides.** It can see the broken caller. Its answer can vary between runs, and PR text could talk it into not blocking.
3. **The script decides, and the model can only add a block (chosen).** The script sorts by line. For a finding on untouched code, the second call can say that the push caused it, and the finding then blocks. It can never unblock one.

Daniel picked the third on 2026-12-21.

### What a later review reads

1. **Only what the push changed.** Cheaper, and it would raise no late finding at all. It would also miss a push that breaks earlier code of the same PR.
2. **The whole PR, sorted afterwards (chosen).** Late findings can only be listed if the review still finds them.

On 2026-12-20 Daniel had decided that later rounds review a narrower diff. His decision of 2026-12-21 needs the second way, so it replaces that one.

### Finding the right line

The reviewer reads a diff file, and it sometimes reports that file's line number instead of the source file's. Today a number that fits inside the source file is kept as it is.

1. **Always prefer the diff file's reading.** Right for PRs 54, 56, 57, 61 and 62, where the reviewer had read docs from the diff. Wrong for PR 63, where it had opened the script and gave true lines.
2. **Ask the second call to quote the line.** It adds a field to the prompt and another answer to check.
3. **Compare the finding's words with both lines (chosen).** It picked the right line in all 19 recorded cases where the two readings differ. The cases are in [the note on line readings](../../../research/notes/finding-line-readings.md).

## What blocks from the second review on

A new Important finding blocks when any of these holds. Otherwise it is listed.

- No earlier review finished on this PR, or the last one left findings out because it hit the limit of 10. Those were found before the push and never shown, so nobody had the chance to fix them.
- Its category is `security` or `data loss`, or missing.
- The last push changed its line, or the script can't tell.
- It repeats a finding that was marked fixed. The author already had that one, and Daniel decided on 2026-12-20 that it comes back with its own thread and rounds.
- The second call says the push caused it, or doesn't answer whether it did.

"The last push" means everything between the last commit a review finished on and the PR's head. After a failed review that can be several pushes.

**A changed line** is one that is new or different in the head compared with the last reviewed commit. The lines just before and just after a deletion count too, because a removed check leaves its bug on a line nobody edited. So do the lines beside an edited one, because a diff shows a removed check as part of an edit when the push also changed the line next to it. And so do the lines beside an added one, because a new line can break the one below it. A finding on a line that merging `dev` changed counts as changed.

**The script can't tell** when the finding has no line, its file is not in the head, or the last reviewed commit can't be read or compared. A file the push changed can be missing from GitHub's archive, when a `.gitattributes` file marks it `export-ignore`, and then the two commits can't be compared. It also can't tell when the finding's line has two readings, the push changed only one of them, and the words favour one by less than two. The same goes for a number that the diff file shows as a removed line of the finding's file, because the finding is then likely about the removed line, and for a file whose name git writes in quotes, such as one with an accented letter, because the script doesn't find its lines in the diff file. Then the finding blocks, as it does today. When the commit can't be read or compared, the summary says so in one sentence.

A finding in a path the gate flags gets no exception, because Daniel named two. Such a PR waits for his sign-off anyway, and he sees the list in its summary.

Checked on the five findings that later reviews have raised so far, each at its true line:

| finding | push changed its line | category | result |
| --- | --- | --- | --- |
| PR 55 f2 | yes | data loss | blocks |
| PR 55 f3 | yes | other | blocks |
| PR 61 f4 | yes | other | blocks |
| PR 61 f5 | no | other | listed |
| PR 61 f6 | no | data loss | blocks |

PR 61 f4 was posted 35 lines too low. At that line it would have been listed, so the line fix has to come first.

## How it works

**The reading job's `prepare` step** already fetches the head and the base. When the record names a last reviewed commit other than the head, it also fetches that commit's archive, cleans it the same way, and keeps it outside the folder the model is given. From the two it writes the push's diff. A failed fetch is logged and does not stop the run.

**The second call** gets a new part, "What changed since the last review", with the push's diff for the files the PR changes. It is cut by the same size rule as the PR's diff. Each item in its answer gets a field `from_push`: `true` when the changes in that part caused the problem, even though its line did not change, `false` when they did not, and `null` when there is no such part. When the part is cut and what is left can't tell, the answer is `true`. Only a clear `false` lets a finding be listed, so a `null` where the part was there blocks too, and a push too large to show doesn't let its bugs through. A second field, `returns`, holds the id of the fixed finding that a new one repeats, or `null`. The script uses it only when the record has that finding as fixed. Both fields can only add a block. The prompt also says that "Pre-existing" is judged against the whole PR. Without that sentence, the call could take code from an earlier push for code the PR did not change.

**The `result` step** picks the line of each new finding and of each listed one the report repeats, then writes `changed` on it: `true`, `false` or `null`. The script writes that field itself, whatever the model's answer held. The result also names the commit it compared with. The verdict job uses `changed` only when that is the commit its own record names.

**The rules in `review.jq`** apply the list above. Blocking findings take the limit of 10 first. Listed ones have a limit of 10 per review of their own, and the summary says how many more there were.

### A listed finding

- The record keeps it as a finding with its own id and a new state, `listed`. It gets no thread, no rounds and no hold, and it never turns the verdict red.
- The summary comment shows it in a part of its own, above the Nits:

  > Found late, not blocking. When these were found, an earlier review had already read the code and the last push had not changed it:
  >
  > - `docs/superpowers/plans/plan.md:111` (f5): The tally counts its totals over every row, but several totals are not in any column.

- Each later review shows the second call the listed findings too. When the code no longer has the problem, the finding becomes `fixed` and leaves the list. When the report repeats it, the call answers with that finding's id and the line the report gives now, so it is not listed twice. When the report doesn't repeat it, the line in the answer is `null` and the finding stays listed as it was. When the call gives a listed finding's id to a problem in another file, the script takes that as a new finding.
- A repeated one goes through the rules above, except the one on the limit of 10, because it was already shown. So it starts to block, with a thread, when a push changes its code and that push's review still finds the problem. The thread shows the text and line of the new report. When the second call gives no text for it, which it did in one of six test runs, the thread keeps the saved text. If that review misses it and a later one finds it, it stays listed. A review that reads the same commit again doesn't make it block either, unless it is about security or data loss, because nothing was pushed.
- A run that only settles replies leaves listed findings alone. So does Daniel's sign-off, which covers what blocks.

### The author agent

The workflow rules in `global/AGENTS.md` get one sentence: a listed finding needs no reply and no push, but fix it when you push for another reason, and name the ones still listed when you report the PR.

### The tally

- A listed finding gets a row like a posted one, with the outcome `listed`, or `listed, fixed` when a later push of the same PR fixed it. Daniel's column says whether it should have blocked.
- The totals line counts both.
- The record gets a count of finished reviews that nothing sets back to zero, and the PR table a column `reviews`. Today's count returns to zero on a green verdict, so no merged PR says how many reviews it took. A row saved before this change shows `?`.

## The four fixes

1. **The line number.** A finding can have two readings: the line as given, and the source line that the diff file shows at that number. When only one exists in the finding's own file, that one is used. When both do, the script counts the words of four or more characters that the finding's text shares with each line, and takes the line with more. On a tie it posts at the diff file's reading, which was right in 16 of the 19 cases.
2. **A push after a sign-off.** When Daniel signs a PR off and the author then pushes a fix, the gate drops the sign-off and the findings block again. The second call was shown them as closed, so nobody checked the fix and the review stayed red. PR 63 did this. A review will show the second call signed-off findings among the open ones. When the sign-off still stands, the answer is used only for the findings it doesn't cover.
3. **The report's sentence on `REVIEW.md`.** The second call says whether the report followed `REVIEW.md`. A script check joins it: when a sentence names `REVIEW.md` and the rules' commit and also says the file was not read or not followed, the review counts as one that did not follow it, whatever the call answered. A sentence that opens by saying the rules were followed is taken at its word, because its "not" is usually about something else, such as a file that was not read. That counts only when the opening is about `REVIEW.md` at that commit, so "followed the PR's copy" doesn't count. An exception later in such a sentence is left to the call.
4. **`review-rerun` and a run with no commit.** When GitHub's answer has no `head_sha`, the script says the run started for another commit and skips the rerun. It will say that it could not read the run's commit, and rerun nothing.

## Order of the work

1. **PR 1: the four fixes.** Each stands alone, and the line fix has to be in place before the rest.
2. **Plan 4a's last PR,** with the replay rows and the first tables. PR 2 adds to both. The files are on the local branch `feature/reviewer-first-tables`, and that PR waits for the eval's baseline.
3. **PR 2: the late findings,** with the tally's changes and the docs.
4. **Proofs on `NoYume/agent-forge-scratch`,** then Daniel merges `dev` into `main`.

PR 1 and PR 2 touch protected paths and wait for his sign-off.

## How it is checked

- **Rule tests.** `review/tests/run-review.sh` gets a case for each line of "What blocks", for each way the script can't tell, and for each change of a listed finding. The five findings in the table and the 19 line readings become fixtures. The readings, with the text of each finding and of both lines, are in `research/notes/finding-line-readings.jsonl`.
- **Replay rows.** Four new rows for the second call: a late finding the push did not cause, a push that breaks a caller it did not touch, a fixed finding that comes back, and a signed-off finding that the push fixed. Their reports are written by hand, because the real ones were deleted after a day. The seven saved rows must keep their answers.
- **Proofs on the scratch repo,** each with a real review:
  1. A late finding is listed and the verdict is green. To get one on purpose, push a change elsewhere and edit the PR's description so that untouched code no longer does what it says.
  2. A push that breaks an untouched caller blocks.
  3. A later push that fixes a listed finding takes it off the list.
  4. After a force-push, the run finishes whether or not GitHub still serves the old commit.
  5. A push that fixes a signed-off finding ends green.

## What the research supports

Checked on 2026-12-21. The notes are in `research/notes/later-round-review-scope.md`.

- **Later reviews raising problems in unchanged code: supported.** One engineer counted 16 comments over 9 rounds on a PR, of which 12 were on code that had not changed. Cursor's support blames the model's variation, and Anthropic writes that its reviewer "was rarely finding new bugs, it was finding a few more old ones each round".
- **Finding them and not blocking on them: supported.** Anthropic's managed review still finds problems outside a later review's scope and does not post them. Qodo records the findings it leaves out. Showing them in the summary goes further than either.
- **Blocking everything when the last commit is gone: supported in kind.** CodeRabbit's editor plugin reviews the whole branch again in that case.
- **Sorting by changed line: an assumption.** No vendor says how it tells old findings from new ones. The evidence is five findings from two PRs.
- **The model's added block: an assumption.** I found no measurement of how often a push breaks code it did not touch.
- **Matching words to pick a line: an assumption.** The 19 cases come from one repo and one model, and one word decides four of them. I judged which line was right, and nobody else has checked it.

## Known costs

- A real bug the first review missed can merge as a listed finding. The tally shows how often.
- The category is the second call's judgment. A data loss bug it labels `other` would be listed. The prompt already tells it to choose `security` when it can't tell.
- A returning finding is listed when the second call doesn't notice that it repeats a fixed one and the push did not touch its line.
- When a PR moves from level `medium` to `high` between two reviews, the second finds more in old code, and those findings are listed.

## My calls, for Daniel to check

- Late findings are kept as findings in the record, not as notes. Notes are replaced at each review, so a finding the next review didn't repeat would vanish.
- A listed finding starts to block when a push changes its code and that push's review finds the problem again.
- The lines next to a deletion count as changed, and a thin word match between two lines counts as "can't tell".
- The count of reviews per PR is in, because it is the only number that shows whether this plan saves rounds.
- The sentence for the author agent in `global/AGENTS.md`.
- The four fixes. Three come from the last handoff and one from PR 63.

## Left to the builder

- The names of files and fields that this design does not name.
- How the two folders are compared, as long as no setting or attribute file from the PR can change the result.
- Which words count as "not read" in the third fix. The four saved variants of PR 51's report must keep their answers. PR 1's tests can copy their sentences.
- The wording of the summary's new sentences, in the style of the ones around them.

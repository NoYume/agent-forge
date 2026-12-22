# Later Rounds of the Review Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** From a PR's second review on, a new finding in code the last push didn't touch or break is listed without blocking, except for security and data loss, and four faults in the gate files are fixed.

**Architecture:** The reading job compares the PR's head with the last reviewed commit and writes one fact, `changed`, on each new finding. The second model call can add two facts that only block, `from_push` and `returns`. `review.jq` alone decides from those facts whether a finding opens a thread or joins the record as `listed`.

**Tech Stack:** bash 3.2, jq 1.8.1, awk and diff as macOS and Ubuntu ship them, the pinned `claude` CLI 2.1.353 with `claude-sonnet-5-5` for the replay rows.

**Spec:** `docs/superpowers/specs/2026-12-21-reviewer-later-rounds-design.md`, approved by Daniel on 2026-12-21.

## Order and branches

| PR | Branch | Tasks | Opens when |
| --- | --- | --- | --- |
| 1, the four fixes | `fix/review-lines-and-signoff` | 1 to 5 | Daniel says yes |
| 2, the late findings | `feature/late-findings`, stacked on PR 1's branch until that merges | 6 to 12 | Plan 4a's tables PR is on `dev`, and Daniel says yes |

Tasks 6 to 10 don't need the tables PR. Task 11 does, because it adds rows to its table. Task 13 is the proofs and the rollout.

## Global Constraints

- `G` below is `review/templates/agent-repo/.github/agent-gate`. Change a file there, then copy it to `.github/agent-gate/`. CI compares the two folders.
- `review.yml` does not change.
- A record written by today's scripts must still be read. Every new field is optional on reading.
- Text from a PR, a report or a record is data. It never goes on a command line, and no script runs it.
- Run `awk`, `diff` and `sed` on file contents under `LC_ALL=C`. macOS `awk` stops on bytes that are not UTF-8.
- Bot text follows the technical-writing rules: plain words, the point first, real names in backticks.
- Commit format `<type>(<scope>): <summary>`, one line, lowercase, no trailing period, no trailer.
- Each task's test command must exit 0 before its commit. Every runner in `review/tests/` passes before a PR opens.

## Review Focus

- The author rebased onto `dev` or merged it between two reviews. Lines `dev` changed count as changed, and the PR's own untouched lines still don't (Task 8).
- The file with the finding holds bytes that are not UTF-8, or has Windows line ends. The run finishes and the line is still judged (Tasks 1 and 8).
- A finding's file or the last commit's copy of it is missing, or its path leaves the folder. The answer is "can't tell", never "not changed" (Task 8).
- The PR's record is from before this change. The next review compares, counts no reviews and doesn't fail (Tasks 9 and 10).
- The list from the second call already holds a field called `changed`. The script's value replaces it (Task 8).

---

## PR 1: the four fixes

### Task 1: Pick a finding's line by its words

**Files:**
- Modify: `G/review-read` (`result`, the block that checks lines)
- Test: `review/tests/run-review.sh`, after the `lwant` checks

**Interfaces:**
- Produces: for a new finding whose line has two readings, `.line` is the reading that shares more words with `.text`. Task 8 needs the margin (the difference of the two counts) in the same place.

The two readings: the line as given, when the file has it, and the source line that `pr/pr.diff` shows at that number, when it belongs to the finding's own file. With one reading, or two equal ones, nothing changes from today. With two, count the distinct words each line shares with the finding's text. On a tie take the diff file's reading. These jq definitions gave the right line in all 19 cases, so use them as they are:

```jq
def words: ascii_downcase | [scan("[a-z0-9_./-]+") | gsub("^[._/-]+|[._/-]+$"; "") | select(length >= 4)] | unique;
def shared($a; $b): ($a - ($a - $b)) | length;
```

- [ ] **Step 1: Write the test of the 19 real cases.** Read `research/notes/finding-line-readings.jsonl` directly, without a copy. Prepare one case with `rcase` and an empty description (`.body = null`, so `pr.diff` starts with 2 lines of its own). Run `review` and `shape` once. Then for each case, replace three files in `$R` and run `result success success`:
  - `pr/tree/src/case.txt`: as many lines as the larger reading, all `filler`, with `line_text_file` at `file_reading` and `line_text_diff` at `diff_reading`;
  - `pr/pr.diff`: the 2 lines, a new file `src/pad.txt` of `given - 11` added lines, then `src/case.txt` with one hunk `@@ -<diff_reading>,0 +<diff_reading> @@` whose only line is `+` and `line_text_diff`. Each file has 4 header lines (`diff --git`, `---`, `+++` and `@@`), so that line is line `given` of `pr.diff`;
  - `list.json`: one new Important finding with `path` `src/case.txt`, the case's `text`, and `line` `given`.

  Check each with `rok "line reading: PR <pr> <finding> line <given>" jq -e '.list.findings[0].line == <right>'`. Then check that 19 cases ran.
- [ ] **Step 2: Write three more checks** in the same harness:
  - "a tie takes the diff file's reading": the text is `Bug.`, the given number is 40 and the diff file's reading 25 → 25.
  - "a file that is not UTF-8 is still matched": the right line at the given number starts with the bytes `\377\376` followed by `saved_of rows`, the text is `The saved_of helper reads rows twice.`, the other line is `filler` → the given number.
  - "Windows line ends don't stop the match": the same with `\r\n` line ends → the given number.
- [ ] **Step 3: Run** `review/tests/run-review.sh`. Expected: 16 of the 19 fail, because today the given number stays, and so does the tie check. The other checks pass.
- [ ] **Step 4: Implement** in `result`. Read the two lines' text with one `awk` per finding from the file already checked by the path loop, cut each to 4,000 bytes, and hand them to jq as raw text. Update the comment above the block.
- [ ] **Step 5: Run** `review/tests/run-review.sh`. Expected: all pass, with every older `lwant` check unchanged.
- [ ] **Step 6: Commit** `fix(review): pick a finding's line by the words it shares with it`

### Task 2: Show the second call the findings a dropped sign-off covered

**Files:**
- Modify: `G/review-shape-input.jq` (`$open`, `$closed`, the open findings' text), `G/review-shape-prompt.md`
- Test: `review/tests/run-review.sh`, `review/tests/review-cases.json`

- [ ] **Step 1: Write the tests.** In `run-review.sh`, a case from `with_record` whose f1 is `overridden`:
  - "a review shows a signed-off finding among the open ones": with plan `review`, `claude.in` has `### f1` between `## Open findings` and `## Closed findings`, and the line `The owner signed this one off on an earlier commit.` under it.
  - "a signed-off finding is not also listed as closed": `grep -c '^f1, overridden'` is 0.
  - "a settle run still lists it as closed": with plan `settle`, `f1, overridden` is under `## Closed findings`.

  In `review-cases.json`, three outcomes (these pass today and pin the rule the fix relies on):
  - "a fix after a dropped sign-off closes the finding": `record`, f1 `overridden`, list `[{"ref": "f1", "state": "fixed", "reply": "The loop now ends."}]` → state `fixed`, verdict `pass`, cause `clean`.
  - "a dropped sign-off with no fix still blocks": the same with `"state": "open"` → state `open`, verdict `fail`.
  - "an answer for a finding the sign-off still covers is not used": f1 `overridden`, `facts` `{"signoff": true, "signed_here": false}`, the list says `fixed` → state `overridden`, cause `signed-off`.
- [ ] **Step 2: Run** `review/tests/run-review.sh`. Expected: the first two input checks fail.
- [ ] **Step 3: Implement.** With plan `review`, `$open` also takes state `overridden` and `$closed` leaves it out. Add this paragraph to the prompt after the list of states: `A finding the owner signed off on an earlier commit is judged like any other open finding. The sign-off does not show that the problem is gone, meant or not real.`
- [ ] **Step 4: Run** `review/tests/run-review.sh`. Expected: all pass.
- [ ] **Step 5: Commit** `fix(review): have a review check the findings a dropped sign-off covered`

### Task 3: A sentence that says the rules went unread fails the report

**Files:**
- Modify: `G/review-read` (`result`, the `report_ok` block)
- Test: `review/tests/run-review.sh`

The check sits beside the four that are there. It takes the report's lines that hold both `REVIEW.md` and the first 12 characters of the rules' commit, and cuts them where a sentence ends and before a mention of folder files. It fails when one part holds both and says no, as in "not read", "never followed", "unread" or "without following". A part that opens by saying the rules were followed, such as "Followed REVIEW.md from ...", is taken at its word. The opening counts only when it is about the file at that commit. So "REVIEW.md at <c> was not followed because the PR's own copy was followed" fails, and so does "followed REVIEW.md from the PR, so the one at <c> was not applied".

The reviews of this task found that two earlier patterns, which tried to work out what the "no" was about, let plain sentences through or failed good ones. This one gives the right answer on 104 sentences, and the test holds them all. It doesn't catch "Followed REVIEW.md ..., except that it was not followed for the docs" or "only partly followed". Those are left to the second call.

- [ ] **Step 1: Write the tests.** The second call answers `rules_followed: true` in each. One loop over a table of sentences, each with the answer it must give:
  - 56 that must fail, each after a good first line `Followed REVIEW.md from the default branch at <c>.`, such as `REVIEW.md at <c> was not read.`, `I read REVIEW.md at <c> but did not follow it.` and `REVIEW.md at <c> was **not** read.`
  - 48 that must pass, each as the report's only line, such as `Followed REVIEW.md from the default branch at <c> (folder REVIEW.md files were not read).`, `Followed REVIEW.md from the default branch at <c>, not the copy in the working tree.` and `Followed REVIEW.md from the default branch at <c>, but I could not read the workflow logs.`
- [ ] **Step 2: Run** `review/tests/run-review.sh`. Expected: the 56 fail, the 48 pass.
- [ ] **Step 3: Implement,** and add the fifth condition to the comment above the block.
- [ ] **Step 4: Run** `review/tests/run-review.sh`. Expected: all pass.
- [ ] **Step 5: Commit** `fix(review): fail a report with a sentence that says the rules went unread`

### Task 4: Say when GitHub names no commit for a run

**Files:**
- Modify: `G/review-rerun` (the `head_sha` test near the end)
- Test: `review/tests/run-review.sh`, after "a run that started for another commit is not rerun"

- [ ] **Step 1: Write the test.** `ucase stands failure "$(rec fail open-findings)"` with an empty `run-head` file: `rerun_is "a run GitHub names no commit for is not rerun" "$c" 0`. Its stderr has `GitHub's answer for run 70 names no commit, so nothing is rerun. Rerun the review by hand.` and does not have `another commit`.
- [ ] **Step 2: Run** `review/tests/run-review.sh`. Expected: the message check fails.
- [ ] **Step 3: Implement,** and add the case to the header comment.
- [ ] **Step 4: Run** `review/tests/run-review.sh`. Expected: all pass.
- [ ] **Step 5: Commit** `fix(review): say when github names no commit for a review's run`

### Task 5: PR 1's docs and checks

**Files:**
- Modify: `docs/claude-code-setup.md` ("The three jobs", "Findings and rounds"), `docs/superpowers/specs/2026-12-18-reviewer-trust-design.md` (the line check, the sign-off, the four things that show the rules were read)

- [ ] **Step 1: Update the docs** with `updating-documentation`. Daniel pre-approved doc changes for plan 4.
- [ ] **Step 2: Run what CI runs:** the list in `AGENTS.md` under "Before a PR", plus `diff -r .github/agent-gate review/templates/agent-repo/.github/agent-gate`. Run the ten runners as separate parallel commands.
- [ ] **Step 3: Commit** `doc(review): describe the line match and the check after a dropped sign-off`
- [ ] **Step 4: Ask Daniel** whether to open PR 1. After his yes, follow the Agent PR workflow. The PR waits for his sign-off.

---

## PR 2: the late findings

### Task 6: Fetch the last reviewed commit

**Files:**
- Modify: `G/review-read` (`prepare`, its header comment)
- Test: `review/tests/run-review.sh`

**Interfaces:**
- Produces, in `$REVIEW_DIR`, all three or none:
  - `last/`: the files of the last reviewed commit, cleaned like `pr/tree`;
  - `last.sha`: that commit;
  - `push.diff`: a unified diff from `last/` to `pr/tree/`, only for the paths the push changed: the keys of `files` and of `record.reviewed.files` in `facts.json` together, in the order jq gives them, without the ones whose fingerprints are the same in both. A rename counts as two paths: each list also gets the old name of a `renamed` file as `removed`, unless it already has that path. The old name is the rest of the fingerprint after its second space.

`prepare` makes them when the record's `reviewed.head` is a commit other than the head. Only a value that matches `^[0-9a-f]+$` counts as a commit. Any other value is never put in an API path or a file name: it is logged as a commit that can't be read. `push.diff` has for each file that differs a line `diff --git a/<path> b/<path>` and then `diff -a -u -L "a/<path>" -L "b/<path>"`, with `/dev/null` for a side that has no such file. When that diff holds a NUL byte, the file is binary, and one line, `Binary files a/<path> and b/<path> differ`, stands in its place, as in the diff GitHub gives. A changed image would otherwise fill the second call's input. When both sides have the file and no line differs, the line `No line differs. The file's line ends, mode or status changed.` follows the `diff --git` line, because a script that lost its executable bit is a change that no other line shows. It names line ends because an archive can rewrite them, when `.gitattributes` sets `eol`. Use plain `diff`, not `git diff`, because a `.gitattributes` file from the PR can change what `git diff` shows.

GitHub's archives leave out a file that `.gitattributes` marks `export-ignore`, and the cleaning deletes symlinks and `.claude` folders. So a file the push changed can be missing from a folder. When that happens the two commits can't be compared, and none of the three is made, so every new finding blocks. It is so when, for a path the push changed:

- `files` has it with a status other than `removed`, and `pr/tree` has no such file;
- `reviewed.files` has it with a status other than `removed`, and `last` has no such file;
- only `reviewed.files` has it, with a status other than `added`, `renamed` or `copied`, and `pr/tree` has no such file. The push gave the file back the base's content, so the head has it;
- only `files` has it, as `removed`, and `last` has no such file. The PR had not touched it before, so the last reviewed commit had it;
- the record has no object in `reviewed.files`;
- the path is absolute, has an empty, `.` or `..` part, or holds a control character.

- [ ] **Step 1: Write the tests.** Give `with_record`'s record `reviewed.head` `1a57ed`, and add `tarball.1a57ed` from a folder `o-r-1a57ed` whose `src/app.ts` differs from the head's, with a symlink and a `.claude` folder in it.
  - "the last reviewed commit is fetched": `last/src/app.ts` is that commit's, and `last.sha` is `1a57ed`.
  - "it is cleaned like the head": no symlink and no `.claude` under `last`.
  - "the model is not given it": `ls "$R/pr"` is still `base pr.diff tree`.
  - "the push's diff has the PR's files": it holds `diff --git a/src/app.ts b/src/app.ts`, the removed line and the added line.
  - "a file the PR does not change is not in the push's diff": a file that differs between the two folders and is not in the facts' `files` is absent.
  - "a `.gitattributes` from the PR hides nothing": with `* -diff` in the head's `.gitattributes`, the added line is still there.
  - "a file the push took back is in the push's diff": a path in `reviewed.files` only, as `added`, which `last` has and the head does not, is shown as deleted. The same with a head that has it with other content.
  - "a changed file the archive leaves out ends the comparison": a path whose two fingerprints differ, in neither folder; the same missing from the head only, and from `last` only; and the same for a path with a control character. The same for a path in `reviewed.files` only, as `modified` or `removed`, that the head lacks, for a path in `files` only, as `removed`, that `last` lacks, and for a record without `reviewed.files`. `prepare` exits 0, none of the three exists, and stderr has `a file the push changed can't be compared`.
  - "a rename shows both names": a file the push renamed is shown as deleted under its old name and as added under its new one, also when the PR had modified it before. A rename the push undid is shown the other way round. A rename that both lists have is not shown.
  - "a mode change is said": the same content with two different modes in the lists gives the `diff --git` line and the line on the mode.
  - "an unchanged file the archive leaves out ends nothing": the same path with equal fingerprints.
  - "a last commit GitHub no longer has stops nothing": with no `tarball.1a57ed`, `prepare` exits 0, none of the three exists, and stderr has `can't read the last reviewed commit 1a57ed`.
  - "a last commit that is not a commit id is not fetched": with `reviewed.head` `../x`, `prepare` exits 0, the log has two tarball calls, none of the three exists, and stderr has `can't read the last reviewed commit`.
  - "a first review fetches no other commit": with no record, the log has two tarball calls.
  - "a review of the same commit fetches no other commit": with `reviewed.head` `abc123`, the same.
- [ ] **Step 2: Run** `review/tests/run-review.sh`. Expected: the new checks fail, except the last two.
- [ ] **Step 3: Implement.** Split `fetch` so that its download and unpacking can fail without ending the script, and keep `fetch` itself strict for the head and the base.
- [ ] **Step 4: Run** `review/tests/run-review.sh` and `review/tests/run-review-flow.sh`. Expected: all pass.
- [ ] **Step 5: Commit** `feat(review): fetch the last reviewed commit and the push's diff`

### Task 7: Tell the second call what the push changed

**Files:**
- Modify: `G/review-shape-input.jq`, `G/review-shape-prompt.md`, `G/review-shape-schema.json`, `G/review-read` (`shape`), `review/review-replay` (copies `push.diff` into and out of a row when it exists)
- Test: `review/tests/run-review.sh`, `review/tests/run-replay.sh`

**Interfaces:**
- Consumes: `push.diff` from Task 6, and findings with state `listed` in `input.json` (Task 9 writes them).
- Produces: on each item of the list, `from_push` (boolean or null) and `returns` (string of at most 20 characters, or null). Both are required by the schema.

`review-shape-input.jq` gets a new argument, `--rawfile push <file>`, and `--arg compared yes|no` that says whether the file exists. With plan `review` the input has two new parts, in this order: the open findings, `## Listed findings`, the closed ones, the report, `## What changed since the last review` (only with `compared` `yes`, and `Nothing in these files.` when it is empty), the diff. Both diffs go through `shown` with the paths of the open and the listed findings, and its note then says `Only the files with an open or listed finding are shown.` For the push's diff, the paths also include each of its files that the report names, because `from_push` is asked about new findings, and its note says `Only the files with an open or listed finding, or that the report names, are shown.` When a cut with all of these paths is still too long, the diff is cut again to the files of the findings whose state is `open`, as it is today, and the note then says `Only the files with an open finding are shown.` Add a case in which a listed finding sits in a file that is too long, and an open one in a small file: the small file is shown. A listed finding never appears among the closed ones. With plan `settle` neither part appears.

The prompt's second paragraph names the two new parts in their place, and "ref" becomes `"new" for a finding from the report, or the id of an open or listed finding (such as "f2")`. The rest of the prompt's new text, word for word. In the field list:

```
"from_push": whether what changed since the last review caused the problem: true, false or null.
"returns": the id of the closed finding with the state "fixed" whose problem this one is, or null.
```

After the bullet that ends `list it as "new".`: `Its "returns" is the closed finding's id.` as a sentence of the same bullet. Then two sections, before "Open findings" and after it:

```
What changed since the last review

This part of the material is there when an earlier review has read the pull request. It holds what
changed after that review.

- "from_push" is true when something in that part caused the finding's problem. That includes a
  finding about a line the part does not show: a change makes a function return nothing, and a
  caller that was there before now breaks.
- It is false when the problem was there before those changes.
- When a note in that part says it does not show every file, or is too large to show, and you can't
  tell from the rest, answer true.
- It is null when the material has no such part, and for an open finding.
- Judge "pre-existing" against the whole pull request, never against this part. Code that an earlier
  push of this pull request added is not pre-existing.

Listed findings

An earlier review found these too late to block the pull request. Give one item for each, with its
id as "ref", its severity, category and path unchanged, and the reply "".

- "state" is "fixed" when the code no longer has the problem, and "open" for anything else.
- "line" is the line the new report gives when it makes the same finding again. Otherwise it is
  null. Do not list that finding as "new" as well.
- "from_push" and "returns" are answered as for a new finding when the report makes the finding
  again. Otherwise both are null.
```

- [ ] **Step 1: Write the tests.**
  - "a later review's input has what changed": after Task 6's fixture, `claude.in` has `## What changed since the last review` once, and the added line after `> `.
  - "a first review's input has no such part": `rnot`, and the same for a run whose last commit was not found.
  - "an empty push is said": an empty `push.diff` gives `Nothing in these files.`
  - "a push too long to show keeps the files the report names": a `push.diff` of over 200,000 characters, most of it in a file the report doesn't name, and a changed line in `src/new.ts`, which the report names and no finding of the record is in → the line is in the part, the long file is not, and the note is there.
  - "a listed finding has a part of its own": f2 `listed` appears under `## Listed findings` and not under `## Closed findings`.
  - "a settle run shows neither part".
  - "the schema requires the two new fields": `required` has `from_push` and `returns`, with types `["boolean", "null"]` and `["string", "null"]`.
  - "the prompt judges pre-existing against the whole pull request": `grep -F` for that sentence's first line.
  - "the prompt says what to answer when the push is not all shown": `grep -F` for that bullet's first line.
  - "the prompt says what from_push and returns are for a listed finding": `grep -F` for that bullet's first line.
  - In `run-replay.sh`: "a row's push.diff reaches the call" and "a row without one still runs". "The `new` cell names a finding the push caused and one that returns": a list with one of each gives `1 important (from push), 1 important (returns f1)`. With neither field the cell reads as it does today.
- [ ] **Step 2: Run** both runners. Expected: the new checks fail, apart from "a row without one still runs".
- [ ] **Step 3: Implement.** In the replay table, each finding with a mark gets its own entry after the plain counts, in list order.
- [ ] **Step 4: Run** both runners. Expected: all pass.
- [ ] **Step 5: Commit** `feat(review): show the second call what changed since the last review`

### Task 8: Say whether the push changed a finding's line

**Files:**
- Modify: `G/review-read` (`result`)
- Test: `review/tests/run-review.sh`

**Interfaces:**
- Consumes: `last/` and `last.sha` (Task 6), the two readings and their margin (Task 1), the ids of the `listed` findings in `input.json`.
- Produces: `result.json` gets `compared`, the text of `last.sha` or null. Every object in `list.findings` gets `changed`: true, false or null, whatever the list held. It also gets `repeated`: true when its `ref` is the id of a listed finding and its line was a number before the choice, else false. Without it, a repeated finding whose line can't be read looks like one the report didn't repeat.

An item is judged when its `ref` is `new` or the id of a listed finding, or Task 9 takes it as a new finding, and its line, after Task 1's choice, is a number. Task 1's line choice now covers listed findings too. For every other item `changed` is null. The rule for a judged item:

1. No `last/`, or the path fails the checks on a finding's path: null.
2. `last/` has no such file: true.
3. The line is in a changed range: true. Otherwise: false.
4. Two readings, a margin under 2, and rule 3 gives them different answers: null.
5. The number the report gave is a removed line of the finding's own file in `pr/pr.diff`: null, whatever the other rules say. The finding is then likely about the removed line, and the number is only by chance a line of the file. The line itself is chosen as before.
6. Git writes the finding's path in quotes in a diff, which it does for a path with a byte outside printable ASCII, a `"` or a `\`: null. The script doesn't match such a path in the diff file, so it can't see whether the number is one of the diff file's.

The changed ranges come from the command lines of plain `LC_ALL=C diff -a last/<path> pr/tree/<path>`, such as `3,5c3,6`, `7a8,9` and `4d3`. For `a`, the range is the right-hand one. For `c`, it is the right-hand one and one line more on each side, because a `c` removes lines too: a push that drops a guard and edits the line beside it gives `2,3c2`, and the use on the next line is where the bug is. For `d`, with right-hand line N, it is N to N+1.

- [ ] **Step 1: Write the tests** with a helper `cwant <name> <index> <true|false|null>` like `lwant`. The fixture's `last/src/f.txt` and `pr/tree/src/f.txt` differ by one changed line, one added line and one deleted line, well apart:
  - on the changed line, and on the added one → true;
  - on the line before the deletion, and on the one after it → true; two lines after it → false;
  - on the line before a changed range, and on the one after it → true; two lines away on either side → false. One case has a removed guard beside an edited line (`2,3c2`), with the finding on the use below it → true, and one has the edit below the removed line, with the finding on the line above → true;
  - on a line nobody changed, below an added line, so its number moved → false;
  - in a file that is new in the head → true;
  - in a file that is the same in both → false;
  - with no line → null; with a path that leaves the tree → null; in a file missing from the head → null;
  - in a file that is not UTF-8, on an unchanged line → false;
  - "a line merged in from dev counts as changed, and the PR's own old line does not": `last/` lacks a line that both `base/` and `tree/` have → true on it, false on the PR's older line;
  - two readings, margin 1, only one changed → null; margin 2 → the chosen line's answer;
  - a number that is a removed line of the finding's file in the diff file, and an unchanged line of the file → null, with the line kept as given; the same number for a finding in another file → that file's own answer;
  - an unchanged line of `src/café.txt`, which `last/` and `tree/` both have → null, and the same for a name with a `"`; a name with a space → its own answer;
  - a listed finding's item with a line → judged; with a null line → null; an open finding's item → null;
  - `repeated`: a listed finding's item with a line → true, also when its file is missing from the head and the line becomes null; with a null line, a new item and an open finding's item → false;
  - "the list's own `changed` is not used": an item that arrives with `"changed": false` on a changed line → true.

  Then "a run with nothing to compare": no `last/` → every `changed` is null and `compared` is null. "The result names the commit it compared with" → `compared` is `1a57ed`. The existing check on the whole result object gains `compared: null`.
- [ ] **Step 2: Add the real findings.** Four checks from PR 61, with the two versions of the file built from `git diff -U0` ranges as filler lines: push 1 changed 25, 28, 98, 107 to 108, 110, 116 and 208, and push 2 changed 108 and 114. Line 108 after push 1 → true. Line 143 after push 1 → false. Line 111 after push 2 → false, for f5 and f6. For PR 55: a file whose line 17 changed → true at 17.
- [ ] **Step 3: Run** `review/tests/run-review.sh`. Expected: the new checks fail.
- [ ] **Step 4: Implement,** with the four rules in the comment above the block.
- [ ] **Step 5: Run** `review/tests/run-review.sh` and `review/tests/run-review-flow.sh`. Expected: all pass.
- [ ] **Step 6: Commit** `feat(review): mark each new finding with whether the push changed its line`

### Task 9: List a late finding instead of blocking on it

**Files:**
- Modify: `G/review.jq` (`new_finding`, `apply_list`, `decide`, the header comment)
- Test: `review/tests/review-cases.json`, `review/tests/run-review.sh` (`build`: the default result gets `compared: "h1"`, the head its records name)

**Interfaces:**
- Consumes: `changed`, `from_push` and `returns` on an item, and the result's `compared`.
- Produces: the finding state `listed`; `late: true` on every finding that was ever listed; `notes.late_left_out` (number). Tasks 10 and 11 read them.

```jq
# $f.record is the record before the run. $compared is the commit the reading job compared the head
# with. $again says the item is a listed finding the report repeats.
def blocks($f; $compared; $again):
```

It is true when any of these holds, with `$rec` for `$f.record`:

- `.category` is not `"other"`;
- `$rec.reviewed` is null;
- `$again` is false and `$rec.notes.left_out` is above 0;
- `$compared` is not `$rec.reviewed.head`, or `.changed` is not `false`. This one is skipped when `$again` is true and `$rec.reviewed.head` is `$f.head`: the review read the same commit again, so no push can have changed the finding's code;
- `.from_push` is anything but `false`. The call is shown what changed whenever two commits were compared, so for a new finding a null means it gave no answer. For a listed one the report didn't repeat, the prompt asks for null; such an item also has no line, so it isn't a repeat and stays listed. On a push too large to show, the real call answered null once in three runs, although the prompt asks for true. On bugs the push didn't cause it answered false 15 times out of 15;
- `.returns` names a finding that `$rec` has as `fixed`.

The last two are also skipped when `$again` is true and `$rec.reviewed.head` is `$f.head`. In a review of the same commit, a listed finding blocks only for its category.

- [ ] **Step 1: Write the cases for a new finding.** Each has `record: true`, `f1: {"state": "fixed"}` and one item `{"changed": false, "from_push": false}` plus what is named. The items of Step 2 have `from_push` false too, unless a case says otherwise. "Blocks" means `record.findings[1].state` is `open`, one thread and verdict `fail`. "Listed" means the state is `listed`, `late` is `true`, `comment` is null, no thread, no label and verdict `pass`.
  - Listed: nothing added; `returns` `"f9"`; `returns` `"f1"` when f1 is `wrong`; the path in `facts.flagged`; a record with no `notes.left_out`.
  - Blocks: category `security`; category `data loss`; no category; `changed` true; `changed` null; no `changed`; `from_push` true; `from_push` null; no `from_push`; `returns` `"f1"`; `result.compared` null; `result.compared` `"h0"`; `record.reviewed` null; `record.notes.left_out` 2; no record at all.
  - "thirteen late findings list ten": 10 `listed`, `notes.late_left_out` 3, `notes.left_out` 0, verdict `pass`, `next_id` 12.
  - "blocking findings take the first ids": the list is a late item, then one with `changed` true → f2 is the second item and `open`, f3 the first and `listed`.
- [ ] **Step 2: Write the cases for a listed finding.** f1 is `{"state": "listed", "late": true, "comment": null, "seen": 0}`, and the item has `ref` `f1`.
  - `state` `fixed`, `line` null → `fixed`, `late` still true, no reply, nothing to resolve.
  - left out of the list → `listed`; `state` `wrong` → `listed`.
  - `open`, `line` null, `changed` null, `repeated` false → `listed`, line still 3.
  - `open`, `line` null, `changed` null, `repeated` true → `open`, line still 3: the script can't tell. With `reviewed.head` the head, → `listed`.
  - `open`, `line` null, `repeated` false, `from_push` true → `open`, line still 3.
  - "an item in another file is a new finding": `open`, `line` 9, another `path`, `changed` false → f1 `listed` as it was, and a new `listed` f2 with the item's path, line and text. With `changed` true → f2 `open`. With `reviewed.head` the head and `record.notes.left_out` 2 → f2 `open`. With `line` null and `changed` null → f2 `open`, because a finding with no line blocks.
  - "an item under a fixed finding's id is a new finding": f1 `fixed`, and an `open` item with `ref` `f1`, no `returns`, `changed` false → f2 `open`, because it returns f1. The same with `ref` `f9`, which no finding has → f2 `listed`. With `ref` `f1` and f1 `wrong` → no new finding. In a settle run → no new finding.
  - "an item under a closed finding's id in another file is a new finding": f1 `wrong` in `src/a.ts`, and an `open` item with `ref` `f1` in `src/z.ts`, `changed` true → f1 `wrong`, f2 `open` in `src/z.ts`. The same with f1 `dismissed`. An `open` item under a `dismissed` id in its own file, and one under an id that a standing sign-off covers → no new finding.
  - "a second item under an open finding's id in another file is a new finding": f1 `open` in `src/a.ts`, one `open` item for it there and one in `src/z.ts` with `changed` true → f1 `open`, f2 `open` in `src/z.ts`. The same when the item in its own file says `fixed` → f1 `fixed`, f2 `open`. Only the item in `src/z.ts` → f1 `open`, no f2. One in `src/y.ts` and one in `src/z.ts`, none in f1's own file → f1 `open`, f2 and f3 `open` in those two files. In a settle run, f1 `fixed` in its own file and an `open` item in `src/z.ts` → f1 `open`, no f2, verdict `fail`.
  - "open wins over fixed for an open finding": two items for f1, `fixed` and then `open` → f1 `open`.
  - "two items for one listed finding": `line` null, then `line` 9 with `changed` true → `open`, line 9. `line` 9 with `changed` false, then `line` 40 with `changed` true and category `security` → `open`, line 40, category `security`. `state` `fixed`, then `line` 9 with `changed` true → `open`, line 9. `state` `fixed`, then `line` 9 with `changed` false → `listed`, line 9.
  - "a repeated finding when the commits can't be compared": `line` 9, `changed` false, with `result.compared` null, and with `"h0"` → `open`.
  - `open`, `line` 9, `changed` false → `listed`, line 9, and the same with `record.notes.left_out` 2.
  - `open`, `line` 9, `changed` true → `open`, line 9, the item's text in the record and in the thread for f1, rounds 0, verdict `fail`. The same with `from_push` true. With `changed` false → the record's text stays. With `changed` true and a `text` that is empty or only spaces → `open`, line 9, and the record's text in the record and in the thread.
  - `open`, `line` 9, `changed` false, category `security` → `open`, category `security`.
  - "a review of the same commit keeps a listed finding listed": `facts.head` and `result.read_head` `"h1"`, `result.compared` null, `open`, `line` 9, `changed` null → `listed`, line 9. The same with category `security` → `open`. With `from_push` true, and with `returns` naming a `fixed` finding → `listed`. A new finding in the same run → `open`.
  - "a settle run leaves a listed finding alone": `same_files`, a reply on f1 which is `open`, f2 `listed`, the list says f2 `fixed` → f2 `listed`.
  - "a sign-off leaves a listed finding alone": `signoff` and `signed_here` true → `listed`, `signoff.covers` `[]`, verdict `pass`.
  - "a finding the list leaves out keeps its reply unread": a settle run where f2 is `open` and answered, and f1 is `overridden` in the record, has a reply newer than its `seen`, and reopens because the gate dropped the sign-off. The list names f2 only → f1 `open`, its `seen` as it was, and the next run's plan is `settle`. Today `settle` moves `seen` past a reply that no call has read, and the author has to write it again.
  - "a listed finding counts no round": record `rounds` 2, one `listed` finding, a clean list → verdict `pass`, `rounds` 0, no label.
- [ ] **Step 3: Run** `review/tests/run-review.sh`. Expected: the new cases fail. The cases that were there before pass.
- [ ] **Step 4: Implement.** Read `blocks` against the record as it was before the run, since `apply_list` replaces the notes. In a review, an `open` item whose `ref` is the id of a `fixed` finding, or of no finding at all, is a new finding: the call put the id in the wrong field, and dropping the item would lose it without a word. For a fixed one, that id is its `returns`. An item for a finding closed in another way is new only when its path is not the record's. In that finding's own file it is still dropped, as the prompt asks. The test for all of this is one definition in `common.jq`, which `review-read` uses too, so that the line of such an item is checked like a new one's. When the list has several items for an open finding, an `open` one wins. An `open` item under an open finding's id in another file is a new finding only when the list has another item with that id in a different file. With one item, the file most likely has a new name. A settle run takes no item with an id for a new finding, so an `open` one there still keeps its finding open. An item repeats a listed finding when its `state` is `open` and it has `repeated` true, a number in `line` or `from_push` true. When an `open` item's path, after `tidy`, is not the listed finding's, it is a new finding, with or without a line: the call gave it the wrong id or the file has a new name, and `changed` is about the item's file. It then goes through the rules for new findings, and the listed one stays as it is. A listed finding looks at every item with its id. When one that repeats it blocks, that one counts, and the finding takes its text, its category, and its line when it has one. The thread then says what the review found at that line, also when the call filed a new problem under this id. When some repeat it and none blocks, it takes the first line one of them has. It becomes `fixed` only when an item says so and none repeats it. In `settle`, move `seen` and set `author_reason` only when the list has an item for the finding.
- [ ] **Step 5: Run** `review/tests/run-review.sh` and `review/tests/run-review-flow.sh`. Expected: all pass.
- [ ] **Step 6: Commit** `feat(review): list a late finding on untouched code instead of blocking on it`

### Task 10: The summary's list and the count of reviews

**Files:**
- Modify: `G/review.jq` (`fresh`, `summary`, `decide`), `review/review-tally`
- Test: `review/tests/review-cases.json`, `review/tests/run-review.sh` (the summary size check), `review/tests/run-tally.sh`, `review/tests/tally-cases/`

**Interfaces:**
- Consumes: state `listed`, `late`, `notes.late_left_out` from Task 9.
- Produces: `record.reviews` (number, absent when the count can't be known) and `notes.not_compared` (true or absent).

The summary's new lines, between "Waiting for the owner" and "Closed":

- `Found late, not blocking. An earlier review already read this code, and the last push did not change it:`, a blank line, then each listed finding with `finding_line`, at most 20.
- `The review found <n> more late findings and left them out.`, or `1 more late finding and left it out`, when `late_left_out` is above 0.
- `The last review could not compare its commit with the one the review before it read. When that happens, every new finding blocks.` when `not_compared` is true. The words are about the review that set the note, because a later run that reviews nothing shows it again. A review sets it when the record has a `reviewed.head` that is neither the head nor the result's `compared`.

`reviews` goes up by one each time a review finishes, which is where `decide` sets `reviewed`. A record with no `reviews` and no `reviewed` starts at 1. One with a `reviewed` and no `reviews` stays without it.

In the tally, a finding whose state is `listed` has the outcome `listed`. One with `late` true, no comment and the state `fixed` has `listed, fixed`. Any other has the outcome of its state, like a posted finding: it started to block, even when GitHub refused its thread. The totals' `fixed` doesn't count `listed, fixed` rows.

- [ ] **Step 1: Write the rule cases.** The three texts, each present when it should be and absent for a clean review. The list text comes before `Closed:` and before the Nits. "A red review shows its late findings too": one open and one listed. `reviews`: no record → 1; 2 → 3; a record from before → `has("reviews")` is false; a `carry` run and a failed run leave 2 at 2; a green verdict leaves it. In the summary size check, add `listed` to the states and set `late_left_out` to 7.
- [ ] **Step 2: Write the tally tests,** with a new fixture `record-108.json` (add PR 108 to `prs.json`): f1 `listed`, f2 `fixed` with `late` true and no comment, f3 `open` with `late` true and a comment, `reviews` 3. Also a late finding with no comment that is `open`, and one that is `overridden`, in a fixture or in a changed copy: each has the outcome of its state.
  - Rows: f1's outcome is `listed`, f2's is `listed, fixed`, f3's is `didn't matter`.
  - PR row: `| #108 | 0 | no | 0 | 0 | no | 3 |`. PR 104, whose record has no `reviews`: `| #104 | 3 | yes | 1 | 3 | no | ? |`.
  - The PR table's head ends in `| no review | reviews |`.
  - The totals line's findings part ends in `, 2 left for the owner, 2 listed (1 fixed later).`, with the numbers of the PRs in the run.
  - "a saved table from before the column gets a ?": a saved file with six-cell PR rows is accepted, each of its PR rows ends in `| ? |`, and its finding rows stay byte for byte.
- [ ] **Step 3: Run** both runners. Expected: the new checks fail, and so do the older tally checks whose expected PR rows and totals change. Update those expectations.
- [ ] **Step 4: Implement.** `review-tally` counts a finding with `late` true as shown, so it is not among "never posted".
- [ ] **Step 5: Run** both runners. Expected: all pass.
- [ ] **Step 6: Commit** in two parts: `feat(review): show late findings in the summary and count a pr's reviews`, then `feat(review): list late findings and the count of reviews in the tally`

### Task 11: Replay rows for the new answers

**Files:**
- Create: `evals/reviewer/replay/{late-untouched,push-breaks-caller,fixed-returns,signed-off-fixed}/`, each with `input.json`, `raw.diff`, `push.diff`, `report.txt`, `plan` and `about`
- Modify: `evals/reviewer/replay.md` (written by the script), `evals/reviewer/README.md`

Needs plan 4a's tables PR on `dev`: rebase first. The inputs are written by hand for a small made-up shell script, and `about` says so. Each PR adds `count.sh`, which has a function `total` and a caller `report_total`.

| Row | What the material shows | The answer wanted |
| --- | --- | --- |
| `late-untouched` | The push edits the README. The report finds a bug in `total`, which the first push added | one new Important finding, `from_push` false |
| `push-breaks-caller` | The push makes `total` print nothing for an empty file. The report finds that `report_total` then fails | one new Important finding, `from_push` true |
| `fixed-returns` | f1 is `fixed`. The report finds its bug again, and the push edits the README | one new Important finding, `returns` f1 |
| `signed-off-fixed` | f1 is `overridden`, and the push fixes it | f1 `fixed`, nothing new |

- [ ] **Step 1: Write the four rows.**
- [ ] **Step 2: Run** `REVIEW_CLAUDE=/Users/daniel/.local/share/claude/versions/2.1.353 review/review-replay --table evals/reviewer/replay.md`. It makes 11 calls on Daniel's Claude login. Expected: the seven saved rows keep their settled, new and rules-followed answers, and the four new ones give the answers above.
- [ ] **Step 3: If a row differs,** change the prompt's wording and run all 11 again. Never change a row to fit the answer. After three wordings that don't work, stop and show Daniel the answers.
- [ ] **Step 4: Run it once more without `--table`.** Expected: the same answers. Report any row that changes between the two runs in the PR.
- [ ] **Step 5: Commit** `feat(review): add replay rows for late, returning and signed-off findings`

### Task 12: PR 2's docs and checks

**Files:**
- Modify: `docs/claude-code-setup.md` ("The three jobs", "Findings and rounds", "The record and the causes", the step on the review loop), `global/AGENTS.md` (step 4 of the Agent PR workflow), `docs/superpowers/specs/2026-12-18-reviewer-trust-design.md` ("Later pushes", "Decided by Daniel"), `docs/superpowers/specs/2026-12-21-reviewer-eval-and-tally-design.md` (the tally's outcomes and columns), `evals/reviewer/README.md`

- [ ] **Step 1: Change `global/AGENTS.md`.** `A finding that is only in the summary (a Nit or a Pre-existing one) needs no reply and no push.` becomes `A finding that is only in the summary (a Nit, a Pre-existing one, or one listed as found late) needs no reply and no push. Fix a late one when you push for another reason, and name the ones still listed when you report the PR.`
- [ ] **Step 2: Update the other docs** with `updating-documentation`. "Later pushes" says that a later review reads the whole PR and lists late findings, and that this replaced the narrower diff on 2026-12-21.
- [ ] **Step 3: Run what CI runs,** as in Task 5.
- [ ] **Step 4: Commit** `doc(review): describe late findings and the count of reviews`
- [ ] **Step 5: Ask Daniel** whether to open PR 2. After his yes, follow the Agent PR workflow. The PR waits for his sign-off.

### Task 13: Proofs and rollout

**Files:**
- Modify: `docs/superpowers/specs/2026-12-18-reviewer-trust-proofs.md`

- [ ] **Step 1: Put the new gate files on `main` of `NoYume/agent-forge-scratch`,** from that clone's own folder.
- [ ] **Step 2: Run the five proofs,** each on a scratch PR with real reviews, and write down each run's id, verdict, cause and record:
  1. **A late finding.** Push `count.sh` and wait for the review. Then edit the PR's description so that the script no longer does what it says, and push a README line. Wanted: green, one finding under "Found late", `listed` in the record.
  2. **A push that breaks a caller.** Push a change to `total` that breaks `report_total`. Wanted: red, one thread.
  3. **A listed finding fixed.** On proof 1's PR, push a fix. Wanted: the finding is `fixed` and gone from the list.
  4. **A force-push.** Amend the last commit and force-push. Wanted: the run finishes. Write down whether GitHub still served the old commit.
  5. **A fix after a sign-off.** On a PR with an open finding, ask Daniel to sign it off, then push the fix. Wanted: green with cause `clean`, and nothing for him to sign again.

  A proof whose review doesn't raise the planted finding proves nothing. Repeat it at most twice, then report it as not shown.
- [ ] **Step 3: Record the results** in the proofs file, open a doc PR, and give Daniel the command that merges `dev` into `main`.
- [ ] **Step 4: After his merge,** run `agent-repo-setup --update` in the other repos that have the gate files, and give him the PR links.

## What this plan leaves out

- Any change to what `/code-review` reads, to the level or model, or to `REVIEW.md`.
- A longer life for the review's artifact.
- `enforce`, which is Daniel's, and Dependabot, which follows plan 4.

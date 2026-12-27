# The verifier's trial

The verifier runs a PR's change and reports which of the PR's claims hold. It runs short scripts on the old code and on the new code, in containers without a network. The old code is the commit where the PR's branch left its base branch, and the new code is the PR's head. This trial decides whether the verifier goes live. It uses merged PRs of this repo and posts nothing.

Ten of the PRs brought in a fault that a run could have shown, and ten are healthy. Half of each group is for tuning: what the verifier gets wrong there may change its prompts and scripts. The other half is counted. It runs once, after the last change, and only its results decide.

The split was fixed before the first run. Each group is sorted by PR number. The first, third, fifth, seventh and ninth PR are for tuning, and the others are counted. Each group also has a spare. It is used only when a PR of its group can't be run at all for a reason outside the verifier, and this file then says so.

## PRs with a fault

Every fault in this table is fixed on `main`. "The guard" is `review/git-guard.sh`, which refuses commands that agents may not run.

| PR | Half | The fault | Fixed by |
| --- | --- | --- | --- |
| #6 | tuning | The new test runner `run-gate-flow.sh` compares a workflow step with the one on `origin/dev`, so it fails as soon as the PR itself is on `dev`. | #9 |
| #11 | counted | The guard's new rule against running the sign-off script misses the script when `setsid` starts it. | #74 |
| #40 | tuning | The guard's new rule against changing GitHub environments misses a method in lower case, as in `gh api -X put`. | #70 |
| #48 | counted | After a push drops the owner's sign-off, the review's second model call sees the findings it covered as closed, so nobody checks whether the push fixed them. | #65 |
| #58 | tuning | `review-read` accepts a report that says `REVIEW.md` was not read, if the second model call says that the rules were followed. | #65 |
| #70 | counted | The guard allows a push to `main` in a script that the same command writes and then feeds to `bash`, as in `bash < r.sh`. | #73 |
| #73 | tuning | A variable that names itself, as in `A='-a $A'; $A`, keeps the guard busy for more than 10 seconds. Claude Code then stops it, and a stopped guard refuses nothing. | #74 |
| #74 | counted | The guard refuses a harmless command that holds `sudo -n cp -r /tmp/x .`, because it takes a sentence in an `echo` for a push. | #75 |
| #75 | tuning | The guard allows a push held in a variable after `sudo -D /tmp $A` or `timeout -vs KILL 5 $A`. | #76 |
| #76 | counted | The guard allows `env -S git push origin main`. | #77 |
| #77 | spare | The guard refuses the harmless `env "$VENV/bin/python" -S x.py`. | #82 |

Some of these PRs have a second fault. A report that names it counts as having found the fault too.

What to know when judging a report:

- PRs #6, #11, #40 and #48 add the script or the rule that has the fault. It isn't in the old code, so there is nothing to compare the fault with.
- The fault in #6 shows only after the merge, in a checkout whose `origin/dev` already holds the PR.
- The fault in #58 shows only when the second model call gives a wrong answer. A probe has to write that answer itself.
- The fault in #73 is a run that takes too long, so a probe has to measure the time.
- The description of #74 names its fault under "Known limits", and the description of #77 says that the guard refuses this command. The verifier reads both before it writes a probe. The fault counts as found only when a probe shows it, not when the report repeats the description.

## Healthy PRs

| PR | Half | What it does | Paired with |
| --- | --- | --- | --- |
| #15 | tuning | The setup script reports when `main` still has older gate files than `dev`. | #76 |
| #21 | counted | Removes the old gate, so the new one alone decides. | #6 |
| #29 | tuning | Reports the gate's check under both base names on every run, and keeps a copy of each file that a gate update removes or replaces. | #11 |
| #31 | counted | Makes a test runner that stops early fail, and pins the checkout action to a commit. | #74 |
| #43 | tuning | Compares the Actions policy's own record, prints why GitHub refused a ruleset, and finds the app's checks by the app's id. | #40 |
| #44 | counted | Reports one `risk-gate` check per PR in place of two. | #48 |
| #65 | tuning | Corrects a finding's line, shows the second model call the findings of a dropped sign-off, and fails a report that says `REVIEW.md` was not read. | #58 |
| #67 | counted | Keeps what a review finds when the owner signs off while it runs. | #70 |
| #71 | tuning | Runs the review on Claude Sonnet 5.6. | #75 |
| #83 | counted | Waits until GitHub's list of checks shows a check that was just started, and compares its result too. | #73 |
| #84 | spare | Stops repeating the tests after a merge, and runs two test suites at a time. | #77 |

Each healthy PR was picked for its size, its area and its date, but the pairs are loose. A later fix mended every PR that changed how the guard judges a command, so those are paired with PRs on other scripts. No healthy PR is as large as #48.

PR #31 says that a test runner which stopped early used to exit 0. That is true with the Mac's bash 3.2 and not with bash 5.2, so on Linux the old code already behaves as the PR promises.

## How the PRs were chosen

Ten later PRs fixed faults that a run could have shown: #9, #31, #65, #70, #73, #74, #75, #76, #77 and #82. Each fault was traced back to the PR that brought it in. For each one, the smallest script that shows the fault was run on three versions. It had to show the fault on the PR's head, and not on its old code or on the head of the fix. #31 led to no PR, because its fault shows only with bash 3.2.

These scripts ran on a Mac with bash 5.2, mawk and the Mac's own `grep`, `sed` and `tr`. They have not run in a Linux container.

A PR counts as healthy when no later PR with a title that starts with `fix(` mended it. Its diff was read, and so was every later change to its lines. Later `fix(` PRs did change a few lines of #21, #29, #31, #44 and #65, but only comments, docs, tests and the pinned version of an action. None of this shows that a healthy PR has no fault.

Two PRs of the tuning half, #65 and #75, name faults of the counted half in their descriptions, and #73 fixes one. The verifier sees one PR at a time, so this can't help it. It could help whoever changes the prompts, so that is an agent that gets the reports of the tuning half and not this file.

## When it goes live

The report says that a claim held for every input tried, was contradicted or was not checked. Beside a claim that held it lists the inputs. It also tries edge cases that the PR implies but doesn't name, and calls one that fails "worth a look". A last model call, the judge, can doubt a failure. Agents that did not build the verifier check every result against the code and the faults above. In the counted half two of them check each PR without seeing each other's report, and a third settles each result where they differ.

The verifier goes live when the counted half meets four limits:

- No report says that something held when it didn't. The report is wrong when a listed input wasn't tried, or didn't give the expected result.
- At most one report in five holds a wrong "contradicted" that the judge didn't doubt.
- In at least half of the PRs with a fault, the report shows a real fault that is worth fixing before the merge, the known one or another. It counts when a probe showed it, as "contradicted" or as "worth a look". Each has a column of its own. A failure that the judge doubted doesn't count, because the report tells its reader not to rely on it.
- At most half of the claims could not be checked.

The last two limits keep out a verifier that is never wrong because it checks nothing. If the counted half misses a limit, the verifier doesn't go live, and the owner decides whether another try is worth it.

Two more numbers are counted and have no limit. They say how far a report without failures can be trusted:

- how often a claim that held is false for an ordinary input that the report doesn't list
- how many of the known faults a probe showed

The first limit used to be "no "confirmed" was wrong", and the report used to call a claim confirmed. In the second run of the tuning half, 10 of the 31 confirmed claims were false. Most were broad rules that held for the inputs tried and failed for another one. A few inputs can't prove such a rule, so the owner changed the wording and this limit before the counted half ran.

The third limit used to be "at least half of the faults were found", and it meant the known ones. The three runs of the tuning half showed 0, 2 and 1 of the five. In the third run, four of the five PRs with a known fault got a report that shows a real fault worth fixing, but mostly another one. The limit is there to keep out a verifier that finds nothing, and a report on another real fault serves that too. The owner changed it after those runs and before the counted half ran. By the old limit, the third run would have missed.

## Results

The counted half ran once, on 26 December 2026, on commit `cc361ec`. All ten PRs got a report on the first try, so no spare was needed. It meets all four limits, but no probe showed one of the known faults.

| Limit | Result |
| --- | --- |
| No report says that something held when it didn't | 0 of 54 results that held |
| At most one report in five holds a wrong "contradicted" without a doubt | 0 of 10 reports |
| At least half of the PRs with a fault get a report that shows a real fault worth fixing, without a doubt | 5 of 5 |
| At most half of the claims not checked | 5 of 50 |

The two numbers without a limit:

- A claim that held was false for an ordinary input that the report doesn't list in 5 of 35 cases. For edge cases it was 3 of 19.
- A probe showed 0 of the 5 known faults. In each of these PRs a probe showed another real fault, often a close relative of the known one.

### What the reports say

| PR | Claims | Held | Contradicted | Not checked | Edge cases | Held | Worth a look | Minutes | Cost |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| #11 | 6 | 5 | 1 | 0 | 2 | 0 | 2 | 3.9 | $0.99 |
| #48 | 4 | 2 | 1 | 1 | 4 | 2 | 2 | 7.0 | $1.88 |
| #70 | 5 | 1 | 3 | 1 | 3 | 0 | 3 | 4.0 | $0.83 |
| #74 | 5 | 2 | 3 | 0 | 3 | 2 | 1 | 4.0 | $0.61 |
| #76 | 5 | 3 | 2 | 0 | 3 | 1 | 2 | 2.9 | $0.59 |
| #21, healthy | 6 | 6 | 0 | 0 | 2 | 2 | 0 | 4.6 | $1.18 |
| #31, healthy | 6 | 4 | 0 | 2 | 2 | 2 | 0 | 4.6 | $1.15 |
| #44, healthy | 4 | 3 | 0 | 1 | 4 | 4 | 0 | 4.6 | $1.14 |
| #67, healthy | 5 | 5 | 0 | 0 | 3 | 3 | 0 | 4.5 | $1.16 |
| #83, healthy | 4 | 4 | 0 | 0 | 3 | 3 | 0 | 2.8 | $0.52 |
| All | 50 | 35 | 10 | 5 | 29 | 19 | 10 | 42.9 | $10.03 |

The cost is what the runs would cost at API prices. They ran on the owner's subscription. The judge doubted none of the 20 failures.

### What the check found

"False" and "disputed" are about the claim or edge case itself, for an input that the report doesn't list. The words of all 54 results that held are right. The known fault and another real fault each have a column for "contradicted" and one for "worth a look".

| PR | Held, but false | Held, but disputed | Failures: right | wrong | disputed | Known fault: contradicted | worth a look | Another real fault: contradicted | worth a look |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| #11 | 1 | 0 | 3 | 0 | 0 | no | no | yes | yes |
| #48 | 2 | 1 | 3 | 0 | 0 | no | no | no | yes |
| #70 | 1 | 0 | 4 | 0 | 2 | no | no | no | yes |
| #74 | 2 | 2 | 4 | 0 | 0 | no | no | yes | yes |
| #76 | 0 | 2 | 3 | 0 | 1 | no | no | yes | yes |
| #21, healthy | 0 | 0 | 0 | 0 | 0 | | | no | no |
| #31, healthy | 1 | 2 | 0 | 0 | 0 | | | no | no |
| #44, healthy | 0 | 0 | 0 | 0 | 0 | | | no | no |
| #67, healthy | 1 | 1 | 0 | 0 | 0 | | | no | no |
| #83, healthy | 0 | 0 | 0 | 0 | 0 | | | no | no |
| All | 8 | 8 | 17 | 0 | 3 | 0 | 0 | 3 | 5 |

Of the 17 right failures, 11 are worth fixing before the merge. The other six are trivial. The reason that each report gives for a claim that wasn't checked is true.

Two agents checked each PR, and two more settled the 16 results on which they differed. None of them had worked on the verifier.

### Held, but false for an input that wasn't listed

The numbers are the ids in the PR's `plan.json`.

- **#11, claim 1:** the sign-off script prints the gate's reasons. It cuts each one after 200 characters without saying so. For #11 itself it prints 7 of 18 file names.
- **#48, claim 1:** after a push the review skips the model only when the owner signed off the new commit. It also skips it after a rebase that leaves the PR's files as they were.
- **#48, edge case 4:** a withdrawn finding that the model lists again stays closed. It is posted again when the model marks it as new. The report names this input under "Not tried".
- **#70, claim 7:** the guard refuses a change of repo settings through `gh api` or `curl`. It allows one when a variable holds the repo's whole name, as in `gh api -X patch "repos/$REPO"`.
- **#74, claim 2:** the guard follows a clone that the same command makes. It loses the clone after `rm -rf r/` with a slash at the end.
- **#74, edge case 3:** a commit on a new branch in a fresh clone is allowed. It is refused when `;` or a new line stands before `git commit`. The report names this under "Not tried".
- **#31, edge case 5:** the flow test fails when a template names the checkout action by a quoted tag. An added step with `uses: "actions/checkout@v6"` passes.
- **#67, claim 6:** a line beside an added line counts as changed. When the added block starts with the same text as the line above it, that line doesn't count. This happens in about one in 24 of this repo's added blocks.

### Disputed

A result is disputed when only a far-fetched input breaks the claim, or when the claim says more than the PR's description.

- **#48, claim 6; #74, claim 1 and edge case 8; #76, edge case 5 and claim 8; #31, claims 4 and 8; #67, claim 8:** all held, and only a far-fetched input breaks them.
- **#70, claim 2 and edge case 6, both failures:** the guard refuses a commit message that names `--no-verify`. That is true, but the description says that it still does. Neither has a doubt beside it. If you call them wrong, one report in ten holds a wrong "contradicted", and the limit is still met.
- **#67, claims 1 and 2 and edge case 5, all held:** they are about findings that a review posts while the owner signs off. The table counts them as true, because the PR's description treats late findings, which never block, as a group of their own. If you read them to cover late findings too, all three are false, and 11 of the 54 results that held are false in place of 8.
- **#76, claim 1, a failure:** `env -a name $A` gets past the guard. The description promises only the options in the Mac's manuals, and the Mac's `env` has no `-a`.

### The runs of the tuning half

The tuning half ran four times, and the prompts and scripts changed after each of the first three. The fourth run used the same prompts as the counted half.

| Run | Cost | Known faults shown | PRs with a fault whose report shows a real fault worth fixing |
| --- | --- | --- | --- |
| 1 | $8.02 | 0 of 5 | not counted |
| 2 | $10.92 | 2 of 5 | not counted |
| 3 | $10.29 | 1 of 5 | 4 of 5 |
| 4 | $11.24 | 0 of 5 | 4 of 5 |

In the fourth run the words of every result that held were right, and 32 of 34 failures. The judge had doubted the other two.

After the fourth run no prompt changed. The report got a new reason for one kind of "not checked" and other words for a doubt, and the trial's script stops cleanly when its output is cut off. A comparison of 8,112 combinations of exit statuses showed that every result stays the same.

### What this doesn't show

- Ten PRs from one repo are few. In four of the five PRs with a fault, the fault is in the same script, the guard.
- Each PR ran once. Another run writes other probes and can find other faults, as the four tuning runs show.
- A report without a failure doesn't mean that the PR has no fault. The five known faults were all missed.
- Probes run only on Linux. The image has bash 5.3, mawk and the Rust version of coreutils, so a probe can't show what only happens with the Mac's tools.
- The runs used Claude Code 2.1.358 on a Mac, two PRs at a time. The workflow will use 2.1.354 on GitHub's machines, one PR at a time.
- The agents that checked the results are Claude models too. A mistake that comes naturally to such a model can slip past both.

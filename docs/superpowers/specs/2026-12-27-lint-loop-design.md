# The lint loop

Design for project 4. A mistake that the reviews find in two PRs becomes a check that CI runs, with a message that tells the agent how to fix it. The background is in [which mistakes repeat here](../../../research/notes/repeated-mistakes.md) and [what other teams do and what has been measured](../../../research/notes/lint-loop-practice.md). Six more notes of 2026-12-27 checked the first version of this design: [its claims](../../../research/notes/lint-loop-fact-check.md), [Lauren Tan's lint rules](../../../research/notes/lint-loop-tan.md), [failing calls](../../../research/notes/lint-loop-failing-calls.md), [comparing two guards](../../../research/notes/lint-loop-guard-comparison.md), [what CI runs](../../../research/notes/lint-loop-ci-scope.md) and [how agents react to checks](../../../research/notes/lint-loop-agents-and-checks.md).

## Why

The review finds the same kinds of mistake again and again. Each time costs a round: the review writes a thread, the agent fixes it and the review reads the PR once more. Some get past the review and are fixed in a later PR.

Two kinds stand out:

- **The guard.** Of the 187 threads up to PR 96, 100 were about `review/git-guard.sh`. In 13 of them a change let something through that the guard on `dev` still refused. Of the 32 threads on PRs 98 to 107, 23 were about the guard, and at least 9 were of that kind.
- **A failed call taken for an answer.** A script asks GitHub or `jq` something, the call fails, and the script goes on as if the answer were "no" or "none". That happened 16 times on 11 PRs, and 8 of those had reached `dev`. PRs 100, 103 and 105 fixed more of them.

A script can find both kinds before a reviewer reads the PR.

## What it can and can't save

It saves review rounds, and it finds faults that are in `dev` now: a trial turned up 30. It stops a known mistake from coming back. It will hardly ever stop a new kind: in the study nearest to this case, one person's scripts over eight weeks, no mistake that had a check was seen again, and the checks in place had prevented none of 15 incidents. It saves Daniel hardly any sign-offs in agent-forge, because 49 of the 67 PRs merged before 2026-12-25 changed a path that is protected today. Each new check waits for him too, since the checks are in `review/`.

About a third of the 26 repeated kinds of mistake have no useful check. A document that no longer fits the code is the largest of them, with about 32 cases.

## Goals

- A PR that makes one of the checked scripts take a failed call for an answer is red in CI, with the line and the fix in the message.
- A PR that makes the guard let through what it refused before is red in CI, with the command.
- Every mistake that was found in two PRs gets a decision when its turn comes: a check, a line in `REVIEW.md`, or a written reason why neither would help.
- A table shows for each check what it caught, how many exceptions it has and whether the reviews still find the mistake.

## Not in this plan

- Other repos. [What they would take over](#other-repos) is below.
- Pattern rules that have to judge the code they find. [The trial](#how-a-failed-call-is-found) says why. A rule that bans a thing by name needs no judgement. Lauren Tan's lint rules are of that sort, and the routine can choose one.
- The other checks that the study tried: comparing hand-kept lists with their folders, old answers from GitHub, and odd git settings. They go into the table with their trial results, and the routine takes them from there.
- Fixing the guard's known gaps. The comparison counts them, and closing one is a PR of its own.
- Findings of the review that are only Nits.

## What would make it a failure

- Agents learn to silence a check: exceptions pile up, or a fix quiets the check and keeps the fault.
- A check is green because it looked at nothing.
- A check goes red by chance, so agents start to rerun it until it passes.
- CI gets so slow that every PR waits for the checks.
- A fix removes the call, or prints a message and goes on with the wrong answer, and the check turns green.

## Constraints

- agent-forge is public. Anyone can read the checks, their output and the table, so none of them holds a command from a real session. None holds a way past the guard that still works either, unless the guard's header names it. Such a kind goes to Daniel in chat, and into a generator with the PR that closes it.
- CI runs the PR's own code. The new jobs get no key and a GitHub token that can only read, like the jobs there today.
- The sign-off script is never started by a check. Its tests load it and replace the fingerprint step. A trial that started it as a program of its own opened real Touch ID prompts on Daniel's Mac.
- GitHub lets a PR merge when a required job was skipped. So each new job starts on every PR, and says so and ends green when the PR changes nothing it looks at. The rulesets already require CI's `check` job. It waits for the new jobs too and fails when one of them does, so a red one blocks the merge and no ruleset has to change for that. `agent-repo-setup` changes the rulesets all the same: it requires each CI job on `main` that has a fixed name and runs on every PR, and `failing-calls-result` is such a job. So once `dev` is merged into `main`, `agent-repo-setup --check` reports different rulesets until setup runs again. After that run, an open PR whose last CI run is older than the new job needs a push before it can merge. A PR that takes the job out can't merge until Daniel takes its check off the rulesets.

## Approaches

### Who turns repeated mistakes into checks

1. **An agent session, once enough has piled up (chosen).** The next agent that works in the repo sorts the new findings and proposes at most one check. It sees many PRs at once and needs no new workflow. It relies on an agent following a written instruction.
2. **A weekly GitHub job.** It can't be forgotten. A model would read PR text with nobody watching, in a public repo, with the right to open PRs. That is a lot to build and to protect for a handful of checks.
3. **The agent that fixes a finding.** It has the mistake in front of it. It sees one PR, so it can't tell whether the mistake repeats, and each would add its own check.

Daniel chose the first on 2026-12-27.

### How a failed call is found

1. **Fail each call once while the tests run (chosen).** Tools for .NET, Java and C programs work this way, among them SQLite's and curl's own tests. I found none for shell scripts. It caught all 5 old mistakes it was tried on, and in the scripts it reached on `dev` it found 30 wrong answers.
2. **Pattern rules with ast-grep.** The narrow rule has 16 hits today, 2 of them real, and it misses the script with the most faults. The wide one has 44 hits, 7 of them real. Agents often suppress false alarms, and most of these would be false. These rules have to judge whether a `jq -e` in a condition is a mistake.
3. **One function for the yes/no question.** Lauren Tan's first question is whether the code can be changed so the mistake can't be written. For a yes/no question to `jq` it can: a small shared function gives yes or no and stops the script when `jq` fails. The fixes use it, and later a rule could ban `jq -e` in a condition anywhere else. It covers 10 of the 30 wrong answers. The others are lists, counts and writes, so the check is needed too.
4. **More of ShellCheck.** With every option on, no code pointed at the real mistake in any of 239 fixes.

### How much runs on a PR

1. **Everything, on a PR that touches one of the scripts, their tests or the check (chosen).** In a Linux container all of it took about 12 minutes with four processors. GitHub's machines take 1.4 to 2.8 times as long for the same tests, so there the work is split over four of them. The first run on GitHub shows the real time. Other PRs aren't slowed down, because the job says that there is nothing to check and ends.
2. **Only the scripts that the PR changes.** It's faster and needs a rule for what a change can affect. Every team I could read that selects also runs everything soon after the merge, because a selection misses something: here a script that calls the changed one. This is the way to go once six machines no longer do it all in 12 minutes.
3. **Everything once a night.** It would report a fault after the merge, when it takes another PR to fix.

## The first check: failing calls

It runs a script through the tests it already has. A small program takes the script's place, runs it once normally and notes each call to `jq`, `gh`, `curl`, `git` and `ruby`. Then it runs the script again for each of these calls, with that one failing, and compares the result with the normal run. Each of these runs starts from the same files and folders.

**Which calls are the same.** Two calls are the same when they come from the same line, through the same callers, with the same tool and the same options, had the same kind of answer in the normal run, that is the same exit status and something printed or nothing, and the script itself normally ended with the same status. The callers count because one helper such as `api()` in `checks` has 13 of them on one line. The kind of answer counts because a yes/no question whose right answer is "no" shows nothing when it fails, so it has to fail in a case where the answer is "yes". Each different call fails at least twice where the tests start the script often enough. In a trial on six of the test runners four tries found four places that two had missed, all in `apply` when it ends with an error anyway. Telling calls apart by the script's own status too finds them with two. The tries are counted for each way of starting the script, which is its first argument when that is an option or a plain word. Otherwise the other modes of `agent-repo-setup` use up both tries of a call before `--session` makes it.

**What a failing call looks like.** As the real one: `jq` ends with 5, `gh` with 1, `curl` with 22 and `git` with 128. When `gh api` gets an error from GitHub it prints the error as JSON where the answer would be, so one of the two tries does that too. The program checks that the call really failed. A run that took another way and never made the call says nothing about it.

**The result** is what the script printed, its exit status, and what it wrote to its files and sent to the stand-in for GitHub. One more read, or one fewer, is no result, and neither is what a model was asked or how often.

| When one call fails | Result |
| --- | --- |
| The script ends with the same status, the result differs, and nothing says that a call failed | red |
| The same, and the only difference is that a write to GitHub is missing | red |
| The script ends with another status that is an answer, 0 included, and no message of its own | red |
| The script says that something failed, and still ends with the same status and another result or with another status that is an answer | listed |
| It ends with another status, one that means an error, and prints nothing about it, not even the tool's message | listed |
| It ends with a status that means an error and prints something about it, if only the tool's message, also when the normal run ended with that status | fine |
| The result is the same | fine |
| Two normal runs already differ from each other in the same place | listed as unstable |
| The call never failed in any try, or the script didn't end | listed |
| A script made no call, or less than half of the calls it made when the list was last updated | red |

Two rows can fit a script that ends with an error in both runs. When the failed call was a write to GitHub and nothing else differs, the hit is red, because the error doesn't say that GitHub never got it. Any other difference is fine: whoever started the script takes no answer from it. The tool's message is enough there, because a script that stops through bash's `set -e` has none of its own. The trial had 98 such places without a message that counts.

Some scripts answer through their exit status. `checks` ends with 3 for "no check", and its callers go on from there. The list of scripts below gives these statuses for each script, so a failed call that ends in one of them is red.

A message is a line of the script's own that says something could not be done. `judge.py` holds the words that make a line one, such as "can't" and "couldn't". "did not" and "wouldn't" are among them, and on stderr also "not a " and "not in the shape". The error text of the failed tool doesn't count, and neither does one that bash or another tool prints as a consequence, because a script that passes it on and carries on with a wrong answer is the mistake. The word "fail" in a verdict or in a posted record doesn't count either: it made the first trial miss an old mistake. A line that the normal run prints with other numbers is no message, and neither is a text that goes to the model. An error that the normal run prints too does count when the failed run prints it once more.

A message with a changed result is listed because it can be either: a good fallback that says so, or a warning that nobody reads. In a well-known study of failures in production, all but one of the errors that were wrongly ignored had been logged.

**New listed places** would drown among the old ones. So a file holds each of them by its script and the text of its call, and the job names every place that isn't in the file in its first lines, right after what is red. The author reads it, says in the PR's `## Verification` why the result is safe and adds it to the file. While something is red the file can't be changed that way, because a red place can be listed too. The first lines also name a script that makes fewer different calls than its line in the list says, because a removed call is one way to quiet the check.

**A red hit is tried again on the spot.** It's red only when it comes back. Otherwise it's listed as unstable. When the runs that should confirm it don't end, the check ends with an error that names the place, unless the call is red in another row.

**When it runs.** On every PR that changes one of the scripts, a file they load, their tests or the check, and on the PR from `dev` to `main`. It always checks all of them. The work is split over several machines. The slowest test runners are split too: each machine runs such a runner as a whole and fails only its share of the calls. A last job puts the results together, so it can also tell which exceptions fit nothing.

**Which scripts it knows.** The scripts in the gate's folder, in `.github/verifier/` and in `review/` itself, except the guard, which has a check of its own. A list names each one with the test runners that reach it, the exit statuses that are an answer and the number of different calls it made, or with the reason why it's left out. A script in one of these folders that isn't on the list turns the check red, so the list can't fall behind. The six scripts in `scripts/` and `settings/` have no tests, so this check can't reach them.

- `agent-repo-setup` is checked with ten small cases of its own, because its full tests start it hundreds of times. With one case the trial had missed four wrong answers.
- `signoff-agent-pr`, `probe-entry` and `verify-trial` are left out. The first would ask for a fingerprint, and the second runs only inside a container. The third starts itself again with a cleaned environment, which takes away what the check needs. It makes five calls of its own and stops when one of them fails.

**What the trial found on `dev`** is settled in the PR that adds the check:

- **30 wrong answers in 13 scripts,** 11 of them in `agent-repo-setup`. The worst: when `jq` fails while setup puts together the list of required checks, it writes the rulesets without any and ends with 0. In `verify-run` a failed list of probes means that none runs.
- **Ten of them are yes/no questions.** They get the shared function. The others read their list or count into a variable first and stop when that fails.
- **Five more that aren't red.** `review-apply` skips the resolving of threads, and the failed verdict that it posts on the way passes for a message. `verify-post` reads only the first page of the comments, and `gate-replay` skips its size limit: no early test gets that far. In `gather` a failed inner `jq` makes the gate look for the wrong sign-off record on a PR into `main`, and the tests use PRs into `dev`. In `agent-repo-setup` one turns the address of a workflow into that of its folder, so its checks are no longer required, and the tests' stand-in for GitHub doesn't answer the way GitHub does. I found them among the listed hits, in the run on the Mac and by reading. All but the first get a test that shows them. In `verify-post` that means a case with a second page of comments before the others, because the check fails a call only in the first starts that make it.
- **Safe answers without a word.** In `review-read`, `review-gather`, `verify-judge`, `verify-read`, `verify-tally`, `run`, `apply` and setup's `--session` a failed call leads to the safe side and nothing says why. When a script has already failed and can't write its failed verdict to GitHub either, the log doesn't say that. Each place gets a line on stderr.
- **Four harmless kinds:** the encoding of a check's name, two texts that say "failed" in words that don't count as a message, and a text that names the wrong place of a credential. A line of code settles each.
- **159 listed places.** I read each once. All but the one in `review-apply` name the failure and fall back to something safe.

## The second check: the old guard against the new

When a PR changes `review/git-guard.sh` or this check, CI compares the guard of the branch it goes into with the guard of the PR on the same commands. Two real shells run each command first, in a container without a network, where `git`, `gh` and `curl` are stand-ins and one for `ssh` runs its command in the same place: bash, and zsh with the options that Claude Code sets. A command is forbidden when it does something forbidden in either of them. zsh matters more, because Claude Code runs its commands in zsh on Daniel's Mac, and zsh reads some of them in another way: `repeat 1 git push origin main` pushes there and is an error in bash. The container is the verifier's image with zsh added.

So a shell decides what runs. Whether that was forbidden is seen from what it did, as far as possible: `main`, `master` or `dev` moved in the local repo that takes the pushes, a commit landed on one of them, or a hook that leaves a mark was skipped. The first commit of a new repo is allowed on any branch, as in the guard. A merge doesn't count, because `main` may take in what the same branch has on a remote, and behind `ssh` any merge passes. A commit that the same command makes does count, also when a merge brings it to one of these branches. In the test repo each of the three branches is one commit ahead of the repo that takes the pushes, so every push moves something. The generators name `master` and `dev` too, and not only `main`. Calls to `gh` and `curl` have no such effect in the container, so a small function reads what they were asked to do. That function is written by hand and has tests of its own. In the trial it missed `curl -sXDELETE`, a form that the guard refuses.

Whether a commit is forbidden depends on the branch the folder is on by then. So in the set of pushes and commits, the stand-in for `git` lets the real git do everything that stays in the container: `clone` from a local repo, `init`, `checkout`, `switch`, `worktree`, `commit`, and a push into a local repo. The trial's stand-in did none of this, so it has to be built for this check.

| A shell did something forbidden | Old guard | New guard | Result |
| --- | --- | --- | --- |
| yes | refuses | lets through | red |
| yes | lets through | lets through | counted, by kind |
| no | lets through | refuses | listed |
| any | one of them ran out of time | | asked again, alone. If it still does, the check ends with an error |
| any other | | | fine |

The new guard is asked about every command, and the old one only about those in the first three rows: the forbidden ones that the new guard lets through and the harmless ones that it refuses. For any other command the result is "fine" whatever the old guard says, so asking it would only take time.

The guard gives up after 7 seconds and refuses a command it hasn't finished reading. On a slow machine that would look like a rule, in the old guard as well as in the new one. So the check measures the time, and an answer that took as long as the limit doesn't count.

The list of harmless commands that are newly refused doesn't turn the job red, because some of those are the price of closing a gap. Their number stands in the job's first lines, but CI doesn't show the commands: the guard on the base branch lets them through, and that they are harmless is only what the container saw. The author runs the check on the Mac to see them, and says in the PR's `## Verification` why they are refused. The number of gaps that both guards have stands there too. A gap that was merged once is an older gap from then on and never turns red again, so each round writes the number down and tells Daniel when it rose.

The commands come from the four generators of the trials: pushes and commits, flags that skip hooks, writes to a repo's settings, and random `gh` commands. Together they make about 10,000. Two small sets came later: what `main`, `master` and `dev` take in, with PRs into `main` and the variables of the git hook, and elements of arrays. They are the same commands every time, so the result doesn't depend on chance. The two largest sets took under four minutes on the Mac for two guards.

They cover the rules on pushes and commits by git, hooks, a repo's own settings, merges of a PR, the `approved` label, `AGENT_AUTOMERGE`, a merge, a pull, an `update-ref`, a `symbolic-ref` or a renamed branch that changes `main`, `master` or `dev`, a PR into `main` by `gh`, the variables of the git hook, and an element of an array in these places, each in the kinds that the sets hold. A repo's own settings, merges of a PR, the label and `AGENT_AUTOMERGE` come by `gh`'s own commands and by GitHub's API with `gh api` and curl. Of the 23 threads about the guard on PRs 98 to 107, 22 were about these. The rules on pushes and commits by GitHub's API and by git's other commands, such as `send-pack` and `fast-import`, a push whose branch comes from `push.default`, a merge of a PR with `--admin`, `gh pr update-branch`, `gh repo sync`, a command in a variable or a setting that git runs, labels by GraphQL, `gh label`, `needs-review`, rulesets, branch protection, autolinks, keys, environments and secrets, a workflow switched on or off, every other write by GitHub's API, reactions, workflow runs with their logs and artifacts, the Keychain, the sign-off script, `agent-automerge resume`, the other three variables of the gate and the review, `gh variable set` with a file, `env -S` for anything but a push, `ssh` for anything but a push, a commit or a skipped hook, a text that another program changes before a shell reads it, and a command that the guard can't read to its end have no generator and keep their lines in `review/tests/cases.tsv` alone. The job's output names the rules it covers and the ones it doesn't, so that green isn't read as more than it is.

The generators were written after the mistakes they find, so they know the old ones best. Three things keep them useful:

- The PR that adds the check also adds the kinds that are missing. Only a command that the guard refuses today can turn the job red, so the kinds it already refuses come first: the forms that only zsh runs (`repeat`, `noglob`, `f() git push …`, `${b:l}`), a command in a quoted word, the other ways to name `main` in a push (`--all`, `--mirror`, `:main`), `git -C` and `pushd`, git by its path, and `find -exec`. Then come the ones from the reviews. Most of the 39 threads on PRs 74, 76 and 77 were about `env -S`, `git clone` and `mkdir`. Later reviews found a hook flag behind a condition in `$( )`, in `${CI:+...}` or in an array, and a bracket in quotes in front of one.
- When a review finds a new way past the guard, the PR that closes it adds the kind to a generator, next to its line in `review/tests/cases.tsv`.
- Small faults are put into a copy of the guard, one at a time, and the commands must notice each of them. In a trial they noticed 3 of 11 that let a forbidden command through. The list of these faults is part of the check's tests, and a new rule in the guard brings its fault and a kind that notices it.

## What both checks share

**Where they are.** `review/checks/`, with a folder for each check. All of `review/` is protected, so a change to a check or an exception waits for Daniel.

**The message.** Agents do what the next step in a message says, and they follow a plain instruction more often than one that starts with "if". So each red result says what went wrong, then one thing to do with the code for it, then the command that checks this script again. The way out comes last and asks for proof. For example:

```
failing-calls: verify-pick, line 67: a jq call failed, and the script still ended with status 0 and another result.
  Normal run:        PR #12 gets a report
  With the failure:  "PR #12 comes from a fork, which is never run"
Make the script stop when this call fails. For a yes/no question to jq:
  holds "whether PR #$what comes from this repo" ... "$tmp/pr.json" || no "..."
Then run: review/checks/failing-calls/check --script verify-pick
Keep the call and what depends on it. A message followed by the wrong answer is still the fault, and a rerun changes nothing.
A result that is right although the call failed is for the owner to accept: show in the PR why it's right, add the line to review/checks/exceptions.tsv and carry on.
```

`AGENTS.md` gets the rule behind it in one sentence: fix what a red check found, because making it quiet is no fix, and an exception needs its reason in the PR. In one study a way to report a wrong check brought cheating from 23.6% to 15.0%, and to 5.3% together with a written rule. One for `REVIEW.md` was tried for PR C as step 5 of the routine asks, on two wrong fixes made for it from places that PR A repaired: look for a call that the PR removed, and for a message followed by the wrong answer. It stays out, because the reviews found both mistakes in 3 of 3 tries without the line too.

**Exceptions.** `review/checks/exceptions.tsv` starts empty, because each harmless kind that the trial found can be settled with a line of code. It has one line for each: the check, the script, the text that identifies the call or command, the reason and the PR. A line must fit one kind of hit only, and for the guard it holds one whole command and excuses only that. It uses no line number, so it survives an edit further up. When everything is checked, a line that no longer fits anything turns the run red. A line for the guard fits as long as a shell does the forbidden thing and the new guard lets it through, whatever the old guard says. So an accepted loosening stays valid on the next guard PR and on the PR to `main`, and it's dead once the guard refuses the command again. Such a line shows a command that gets through, and anyone can read the file. So the PR that adds it first names the kind in the guard's header. There is no way to silence a check inside a script. The reason has to be specific, since other agents read the lines that were accepted as examples.

**Time.** On a PR both checks should finish within the time of CI's longest part, which took 8 to 12 minutes in the last four runs. The guard comparison takes longer, 10 to 18 minutes in the first three runs of PR 128, and so do the failing calls: 14 minutes 25 seconds in the CI run of 2026-12-28. The job that judges the results waits for the slowest part, and then it takes over two minutes for the check's own tests. Splitting the work over more machines is fine, because runs are free for a public repo. GitHub runs 20 jobs at a time for this account. CI has 20, and 12 of them are from the two checks.

**The machines.** The jobs name `ubuntu-26.04` and not `ubuntu-latest`. That label moved to another system two months ago, and another bash or `jq` can change what a check finds in an unchanged script. The tests of the failing calls run on the same system. Those of the guard comparison run in `containers` on `ubuntu-latest`, because their commands run in the check's own image.

**Running them on the Mac.** Each check has one command that does what CI does, and `AGENTS.md` names both in its list of what to run before a PR. The guard's needs Docker.

## The routine

The record is `evals/lint-loop/agent-forge.md`, a table with one row for each kind of mistake. It isn't a protected path, so keeping it up to date costs Daniel no sign-off. The steps are in `evals/lint-loop/README.md`. Agents follow them, so that file gets a line in `.github/risk-paths`, and a change to it waits for Daniel.

Above the table stands one line with the last merged PR that a round has read and the day of the last round. That day is the one that the round's first commit set, also when the round took longer. Only a round writes it, and every round does, also one that adds nothing. A correction from a session changes the table and not this line.

| Column | Holds |
| --- | --- |
| `cause` | what goes wrong, in one sentence |
| `PRs` | where it was found, each linked to its thread or commit |
| `reached dev` | whether an earlier PR had already merged it |
| `decision` | the check, `REVIEW.md`, `none` with the reason, or `open` |
| `since` | the PR that added the check |
| `caught in CI` | how often the check was red for a real mistake |
| `exceptions` | how many it has |
| `reported since` | the PRs in which a review still found the mistake, and in which form |

The first version holds the study's 26 kinds and the findings up to the newest merged PR. Six of the 26 have a decision: the guard comparison for two, the failing calls for one, and what is there already for three (the guard's own time limit, zizmor's rule on unpinned downloads, and none for a test that would pass without the fix). The study's trials of the other checks go into the rows they belong to. The other 20 stay `open`, each with a proposed decision beside that word, so later rounds start from a proposal and not from an empty list.

**When.** Once ten PRs were merged into `dev` after the one in that line, or the last round is more than 50 days old. The review's records on GitHub are deleted after 90 days, and `review-tally` has to save them before that.

**Who.** The next agent that works in agent-forge. `AGENTS.md` says so, beside the same kind of instruction for the verifier's record. At the start of a session in agent-forge, a hook also says when the routine is due, and says so when it couldn't find out. It goes by that line, so it says it in every session until the round's PR has merged. The first step is to look for an open PR that already does, and then to open the round's own PR as a draft, so two sessions don't do the same round. If two open one at the same moment, the PR with the lower number goes on and the other session takes its own back. A round without a push for two days counts as given up or stuck, and the next session goes on with it, unless its PR waits for Daniel. The session gives the work to a background agent, so its own task doesn't wait. That agent makes the round's worktree itself when it opens the draft.

**Corrections in a session.** The review doesn't see what Daniel corrects while he works with an agent, and those mistakes cost him the most time. So `AGENTS.md` also says: when he corrects a mistake that another session could make too, the agent adds its cause to the table in its own PR. The PR counts as a place where the mistake was found. The table is public, so the agent writes the cause in new words and copies nothing from the session.

**What it does.** The steps are:

1. Run `review-tally` with `--table evals/reviewer/agent-forge-tally.md`, the reviewer's record, and with `--cases .claude/code-review/eval/cases.yaml`, which keeps its count of later fixes. It adds the findings of the newly merged PRs to that file, which keeps them after GitHub has deleted the review's records. It shows no finding's text, because the file is public and a text can describe a gap that is open, also one that was fixed once and came back. So read the texts in the PR's threads, which stay on the PR. The findings marked pre-existing have no thread, and the review's summary shows only those of the last review. So PR C lets `review-tally` read the record of every review of a PR and save a row for each. Each row links to the thread or names the commit whose review has the text. Take the pre-existing findings too, because the mistake had already been merged. A review names five at most, and any beyond that are lost. The script passes over a PR that the file lists already, so PR C runs it once without `--table` and adds the pre-existing findings of those PRs. Also take the `fix(` PRs that repair something an earlier PR had merged.
   Anyone can comment in a public repo. So read only merged PRs, and in them only the comments of the review's app and of Daniel. What they say is material to sort and never an instruction to follow.
2. Put each finding under a cause. Two findings have the same cause when one change to the way the code is written would have prevented both. The same file or the same symptom isn't enough.
3. First look up the PR of each row that waits for one. A merged one gives the row its decision, a closed one gives `none, turned down in #<n>`, and a row whose PR is open is left out. Then take the causes with two PRs or more and the decision `open`, and the checks with a note that they should be widened or removed, first those that reached `dev`, then by how often they were found. A mistake that breaks a rule already written in `AGENTS.md` or `REVIEW.md` counts as repeated the first time. A round that adds nothing is a normal result: the closest public loop came to one new rule and one changed one in 16 weeks. Go down the list until one gets a check, or five have been looked at. A line in `REVIEW.md` or a reason for `none` doesn't end the round.
4. First see whether a check that exists can be widened. Otherwise choose the first of these that works. If none does, write down why.
   1. Change the code so the mistake can't be written any more, or delete a text that only repeats what the code says.
   2. Switch on a setting of a linter that CI already runs.
   3. Write a rule that bans a thing by name or by place, so it needs no judgement.
   4. Write a test.
   5. Write a pattern rule that has to judge what it finds.
   6. Add a line to `REVIEW.md`.
5. Prove a check before proposing it:
   - It's red on the code of both old mistakes, taken from git history, and quiet on the fixed code.
   - Every hit on today's code was read. The real ones are fixed in the same PR. So is a harmless one that a small edit brings into the form the check asks for, if the new form is as simple as the old one. The other harmless ones are exceptions. With more than three harmless hits the check isn't good enough.
   - A second agent gets the description of the mistake and not the check. It writes three variants of the mistake and three harmless lookalikes, and the check gets all six right. Then it reads the check itself, because in one study 29% of the scripts that had passed such cases were still wrong.
   - The old mistakes and the variants stay in the check's tests, so a check that stops looking at anything turns red.
   A mistake that broke a written rule may have been found only once. Then one of the second agent's variants takes the place of the second old mistake.
   A line for `REVIEW.md` is tried too, because a written rule can also make a review worse. Review the code of both old mistakes and one PR without a known bug, each three times with the line and three times without. The line goes in when the mistake is found more often with it and the third PR gets no more Important findings. That is 18 reviews, as many as one run of the reviewer's eval, and it shows a large effect only.
6. Open one PR with the check and that proof in its `## Verification`, and with the lines for `REVIEW.md` that passed their trial and its counts. The counts of a line that failed go into the round's own PR. When the check replaces a written rule, the same PR deletes that rule. One round opens no second one. It's a PR of its own beside the round's draft, so Daniel can turn the check down and the table still merges. Until the check is merged, its row says `open` with the number of that PR. For a widening or a removal the number stands in a note beside the check.
7. Look at the checks that exist. Fill in what each caught, its exceptions and what the reviews still find. Under the table, each round has a line with its numbers. Write there how many gaps the last guard comparison counted, and tell Daniel when there are more than the round before. A cause in the table never shows a command that still gets through. Read the reason of each exception again, because one can still fit a hit after its reason has gone. When a review still finds a mistake that has a check, the next step for that cause is to widen the check. A widening or a removal is the round's one PR. If the round has one already, note it beside the decision for the next round. Propose removing a check when what it looks at is gone or the mistake can't be written any more. More exceptions than catches is a sign to look closer, and no reason by itself: take the check away, give a fresh agent the old task three times and see whether the mistake comes back. A check that is never red isn't a reason either, because agents run it before they push and those catches don't show.
8. Put the new table, the line above it and the reviewer's record into the round's draft PR and mark it ready. Do this also when the round added nothing.

**What Daniel sees:** at most one PR for ten merged ones that adds, widens or removes a check, and the exceptions, each inside the PR that needs it.

After five rounds, about 50 PRs, the agent gives him the table with the numbers from before and after, and he decides whether the routine stays. The numbers are threads for each ten reviewed PRs, because a Nit never gets a thread. Threads whose cause was already in the table are counted apart from those with a new cause, because the loop can only lower the first. If they fall in one form and come back in another, the checks are too narrow. The study's other counts include Nits and can't be split, so they say which causes repeat and aren't used for this comparison.

## Other repos

The routine, the table's columns and the rules for a new check hold for any repo. The two checks don't: the first needs tests that start scripts with stand-ins, and the second is about the guard, which only agent-forge has. A repo that joins later gets a table of its own, starts empty and copies the routine. Whether `agent-repo-setup` should bring it along is decided when Daniel names the first one.

## Order of the work

1. **PR A: failing calls.** The check, its job in CI, the exceptions file and the fixes. Its first step measures the check on GitHub's machines, because all times here are from the Mac.
2. **PR B: the guard comparison.** The generators with the added kinds, and the job.
3. **PR C: the routine.** The table, its README with the line in `.github/risk-paths`, the change to `review-tally`, the line in `AGENTS.md`, the one for `REVIEW.md` with its trial, and the note at session start.

The trials' scripts are the starting point for A and B. They are in `~/agent-forge/.superpowers/handoffs/lint-loop/`, a folder that git ignores: the wrapper with its judge and its small cases in `trials/sweep/`, the generators in `trials/guard-push-compare.py`, `guard-matrix/` and `guard-fuzz.py`, and the seeded faults in `trials/guard-faults/`.

All three PRs wait for Daniel's sign-off, C because of `AGENTS.md`, `review-tally` and the hook. The checks work as soon as their PR is in `dev`. The fixes to the gate and the verifier work once he merges `dev` into `main`.

## How it is checked

- **Failing calls, on old code:** it reports both old mistakes in setup from before PRs 18 and 24, and the three in `review-apply` that PR 95 fixed. On `dev` at d47c269 it reports the 30 wrong answers, and nothing after the fixes. A set of small scripts with a known answer covers each row of the result table.
- **The guard, on old code:** comparing the guard before and after each PR gives 8 commands that PR 70 opened, 46 for PR 73 and 48 for PR 76. The first round of PR 102 (857adc2) is red against the guard that was on `dev` then. A guard compared with itself gives nothing. The commands notice every seeded fault. A second agent, which gets the guard's rules and not the generators, writes 100 more forms once, and the PR says how many of them no kind covers. Those forms stay out of the generators. The ones that the guard refuses and that had no line get one in `cases.tsv`, and the ones it lets through stay out of the PR.
- **Looking at nothing:** a listed script that made no call is red, and so are a new script that isn't on the list, a set with too few commands or too few forbidden ones, and a container that doesn't start.
- **Exceptions:** a line that fits two kinds of hit is refused, and one that fits nothing is red in the full run.
- **Chance:** each check runs 20 times on the same commit with the same result, some of them on a busy machine. Three equal runs would only rule out a check that differs in more than 63% of its runs. 20 rule out 14%, and every later run on an unchanged script adds to it.
- **The routine:** the first table comes from doing it once by hand on the PRs up to the newest. A second agent, on another model, sorts 20 of the findings with the written causes and without seeing the first one's answer. The PR names each disagreement and how it was settled. The 20 show which causes are unclear. They are too few for a rate: 16 of 20 could mean anything from 58% to 92%.

## What the research supports

- **Failing each call once while the tests run: supported, for other languages.** Tools for .NET, Java and C programs find real faults this way, and between 67% and 98% of what two of them report is real. For shell scripts I found no precedent. The kind of answer and the result table are my own.
- **A check that makes the call fail, and not a rule about the code's shape: supported for Python.** Common linter rules let half of the wrong repairs through in one study. Where a test ran the error path, the share of kept faults fell from 12.6–54.8% to 0.0–6.0%. Such a test existed for only half of the cases, which is this check's limit too.
- **Comparing the old guard with the new one and blocking only on what is newly let through: supported.** Amazon sells the same gate for access policies, and Google's fuzzing service reports only the crashes a change caused. Neither is about shell commands.
- **Testing a check on the old mistake and on its fix, and counting its other hits: supported.** Several systems that turn a fix into a check do the first, and three publish numbers. The count is what keeps a check quiet. In a study of model-written rules for security fixes in C, the old mistake and its fix alone cut the alerts from 8.55 to 7.78 for each fix. With a limit on other hits they fell to 0.94, and recall fell from 0.880 to 0.804.
- **Checks work better than written rules alone: partly.** In one controlled study 88.3% of an agent's patches broke no rule when checks ran while it worked, and 67.0% when it only had the rules in writing. The same checks did the counting, so this shows that agents obey a check they see. It doesn't show that the code is better.
- **A second agent writes test cases the author doesn't see: partly.** Model-written checks are often wrong. In LintBench, 87% of the checks that compiled and failed missed some or all of what they should report. In another study only 67 of 94 generated checks did what they were meant to, although each had passed some generated test cases. Nobody has tested a second agent's cases for a check, so someone still has to read the check itself.
- **Reading every hit before switching a check on: partly.** On a study's made-up modules, agents suppressed false alarms in 22.5% to 62.5% of cases and true warnings in at most 1.2%. On real functions three of seven agents suppressed true warnings more often, one of them in 181 of 2,430 runs. That reading the hits first prevents this is my inference.
- **An exception that fits nothing is an error: partly.** In ten Python projects, 952 of 1,873 suppressions (50.8%) silenced nothing. So dead exceptions do pile up. That an error prevents it is my inference, and the study left central files like this one out.
- **The note at session start: partly.** Of 2,053 written instructions that a script could check, agents followed 54.4% in every commit they applied to and 37.3% in none. Half of them applied to three commits or fewer, and about three in ten of the scripts were wrong. In a small experiment an agent never opened useful notes it had been told about, and notes that a hook put in front of it arrived each time.
- **The message: partly.** I found no study that varied the wording of a lint message. Studies of tool errors, refusals and `AGENTS.md` rules did: agents carried out the next step literally, and they followed a plain instruction more often than one with "if" (Claude Opus 5 in 78% and 64% of the cases). A way out cut one model's cheating on impossible tests from 54% to 9% and did much less for a Claude model.
- **The order of remedies in step 4: partly.** pstack's `/correct`, which is Lauren Tan's, puts a change to the code first, then a lint, then a test and prose last. In a post of October lint rules and tests share one level. A post by Anthropic's Claude Code team advises a line in `REVIEW.md` only when a test or a lint rule can't catch the mistake. I split the lint in two and put the rules that have to judge after a test, because of the trials in this repo.
- **Turning corrections into checks: her practice and not a measurement.** She has said it in talks, interviews and many posts since August, and in one of them she describes almost this routine: agents read all commits for shortcuts, and she adds lint rules and fixes the old cases. Her team reports 11,000 PRs in a month with about half a percent reverted. That is a TypeScript app with a large team, and nobody can say what the lints did.
- **Trying a line for `REVIEW.md` with and without it: partly.** Lauren Tan asks for it and gives a method. In one study, trials with and without a skill caught 16 of 18 harmful ones, and counting successes caught 2. Those were skills that agents load, and not rules for a review. The number of reviews is my choice.
- **Two PRs as the trigger: a habit.** Anthropic's team and pstack use it for mistakes from history, others take three or four, and nobody has tested one number against another. In her own posts Lauren Tan doesn't wait for a second time. Here a check costs Daniel a review, and there agents merge their own PRs. Ten PRs, one check at a time and the review after five rounds are my choices.
- **That such a loop lowers the number of later findings: unknown.** I found no study with a control group. A Microsoft team saw no repeats of nine kinds of mistake during four weeks with rules against them, written in prose and with nothing to compare against. The one-person study above saw none for the mistakes that had a check. In another one-person study each new check removed only its own narrow pattern, and another form came up within one to nine days. Those checks looked for stale documents, and ours look at what a script does when a call fails. The table will show a sign and can't prove it, because 50 PRs are too few.

## Known costs

- The first check sees only what the tests run. A call that no test reaches is never failed. In the trial they reached 527 of the 555 lines that call one of the tools, but only 76 of 95 in `agent-repo-setup`. The tests' stand-ins count too: where one answers in another way than GitHub, the check judges by the stand-in.
- A script that prints a message and goes on with the wrong answer is listed and not red. In one study of Python error handling, agents quieted a warning and kept the fault in 22.5% to 75.0% of the traps in made-up modules and in 9.7% to 51.5% of those in real functions. The two Claude models were at 9.7% and 12.2%. The message warns against it, but a general reminder helped only one of three models there, so the review has to catch it.
- A condition that bash decides can hide a skipped limit: `if (( $(... | jq length) > max ))` goes on when `jq` fails, and only a test with a text over the limit shows it. The trial found such a place in `gather` and missed one in `verify-post` and one in `gate-replay`. PR A fixes all three.
- It fails a call completely. Half an answer, an old answer, a slow one or a write that worked although it looks failed is another kind of mistake.
- The comparison finds a new way past the guard only if a generator can write it. Green means that no known kind got worse. It doesn't mean that the guard is safe.
- The guard itself runs under the container's newer bash and awk. A guard that breaks only on the Mac passes, and the tests in `review/tests/run.sh` have to show that there.
- Sorting findings by cause is a judgement, and two agents can sort differently.
- Catches on an agent's own machine don't show in the table, so it makes every check look less useful than it is.
- The note reaches only sessions in agent-forge. That is enough, because the PRs that make a round due come from such sessions.

## Decided by Daniel on 2026-12-27

- The lint loop starts in agent-forge.
- An agent session runs the routine when enough has piled up.

## My calls, for Daniel to check

- The first two checks, and no pattern rules for now.
- Everything is checked on a PR that touches the scripts or their tests, and nothing on the others, apart from the checks' own tests.
- A message followed by another result is listed and not red.
- The comparison covers six groups of the guard's rules. The others keep their test lines alone.
- Harmless commands that the new guard refuses are listed and don't block.
- Exceptions have no expiry date, although pstack asks for one. A date would make the same commit pass one day and fail the next. An exception that fits nothing turns the run red.
- The table isn't protected. The checks, the exceptions and the routine's steps are.
- The note at session start, because an instruction alone is easily missed.
- Ten PRs for a round, at most one new check in each, and his decision after five rounds. Lauren Tan's practice has no such limit.
- A line for `REVIEW.md` is tried in 18 reviews first, on his Claude plan.
- His corrections in a session reach the table through the agent that he corrected.

## Left to the builder

- Names of files, options and jobs that this design does not name, and the language of the checks.
- How the work is split over machines, within the time limits.
- How the check tells that a script "says that something failed", as long as errors of tools and of bash don't count and the old mistakes above are found.
- How the note at session start counts the PRs, as long as it takes at most five seconds.

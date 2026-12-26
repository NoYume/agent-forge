# The verifier

Design for project 3. The verifier runs a PR's change, on the old code and on the new, and reports which of the PR's claims held. It is not the agent that wrote the PR. The background is in [how others verify](../../../research/notes/verifier-practice.md) and [how to run a PR's code safely](../../../research/notes/verifier-isolation.md).

## Why

The review reads a PR and runs nothing. The `## Verification` section says what was run, in the words of the agent that wrote the change. So when a PR waits for Daniel, nobody but its author has seen it work.

On 2026-12-25 Daniel chose the order. First the verifier only informs him. Once its record is good, a pass replaces his sign-off on paths he picks.

## What it can and can't save

Of the 67 PRs merged into `dev` before 2026-12-25, 56 waited for his sign-off, so agent-forge gives the first stage plenty of PRs to report on. The second stage would save almost nothing here. A pass must never be enough for the gate, the guard, the setup and sign-off scripts or the workflows, because those decide what a pass is worth. Of the 67 PRs, 49 change a path on today's protected list, and 42 of those touch the files just named. In 5 of the 7 left, the only protected file is `AGENTS.md` or `global/AGENTS.md`, whose text nothing can run.

The second stage saves sign-offs in project repos, and Daniel wants it for Python and backend code first. None of his Python repos uses the PR workflow yet, so how many sign-offs it would save is unknown.

## Goals

- When a PR waits for Daniel, a report says which of its claims held for every input tried, which were seen to fail and which could not be checked.
- He can trust "held": a script decided it from two recorded runs, no model can raise a result to it, and the inputs that were tried stand beside it.
- "Could not check" is a result of its own and never counts as a pass.
- The record shows how often the verifier is right, so he can decide on the second stage.

## Not in this plan

- The second stage. It gets its own design, and [what this one leaves ready for it](#the-second-stage) is below.
- Blocking a merge. A report never turns a check red.
- Any repo but agent-forge. The files stay out of the template that `agent-repo-setup` copies until the first stage has a record.
- Web pages and other screens.
- Packages installed from a PR's own lock file. agent-forge has none, and [a Python project](#the-second-stage) will need them.
- Behaviour that exists only on GitHub's servers. Of 22 PRs that fixed something already merged, 12 fixed a fault that only the real GitHub or a real model's answer showed. Those trials stay by hand on the scratch repo.

## What would make it a failure

- A report says that something held when it didn't.
- Code from a PR reaches the model token, the app's key or a GitHub token that can write.
- Daniel stops reading the reports, because they are long or often wrong.

## Constraints

- agent-forge is public, so every probe, its output and every report can be read by anyone.
- A model never runs in a job that can read the app's key, and no model has a GitHub token that can write.
- The PR's description, its code and the output of its code are data. None of them reaches a command line outside the container.
- Workflows act on live PRs from `main`, so nothing here starts until Daniel merges `dev` into `main`.

## Approaches

### What a report does

1. **It informs Daniel, and a pass later replaces some sign-offs (chosen).** The record comes before the trust.
2. **A pass replaces a sign-off from the start.** Saves time sooner, on a tool nobody has measured.
3. **A failed report blocks the PR.** Published AI testers raise many false alarms, and each would cost a round.

Daniel chose the first on 2026-12-25, with the second to follow.

### Where the PR's code runs

1. **On a fresh machine with no keys and no network (chosen).** The model writes the commands beforehand in another job. It can't look around and try again.
2. **In a container beside the model.** The model could explore, and code that broke out of the container would find the model token.
3. **In a hosted sandbox.** It keeps both advantages, and adds a vendor, a key and a bill.

### When it starts

1. **At every push, beside the review.** It would verify code that the next round changes.
2. **When the PR starts to wait for Daniel (chosen).** One run per PR in most cases, at the moment he decides.
3. **At every green review.** That adds the PRs that merge by themselves, and their reports would come after the merge.

## How it works

A workflow of its own, `verify.yml`, starts when a run of the review or of the risk gate ends, because either can be the one that puts `awaiting-owner` on a PR. It can also be started by hand with a PR's number. It has five jobs:

| Job | Holds | Does |
| --- | --- | --- |
| pick | a token that can read | Finds the PR for the commit that run was about. It stops unless the PR is open, goes into `dev`, has the label `awaiting-owner`, changes something other than Markdown and has no report for this commit yet. A start by hand also takes a PR that isn't waiting or is merged, and stops only when the commit has a finished report. A PR from a fork is never run, however the workflow starts. Neither is one whose earlier reports can't be read, such as a PR with more than 250 commits, because the report job would then post nothing. When that leaves no PR, the job fails, so that the run is red and can be repeated. |
| plan | the model token | Two model calls write the claims and the probes. |
| run | nothing | Gets both versions of the code and the probes from the plan job. Runs each probe on both and records what happened. |
| judge | the model token | A model call with no tools reads the record. It can only lower a result, or doubt a failure. |
| report | the app's key | Checks every string, as the review does, and posts the comment and a check with the counts. It calls no model. |

The environments that hold the two keys accept only `main`, so a copy of the workflow started from another branch gets neither.

**One report per commit.** Runs for the same commit wait for each other, and the pick job looks for a report only after that wait. So when the review and the gate both end, the second run finds the first one's report and stops. A start by hand names a PR and no commit, so it can overlap with an automatic one. For that case the report jobs of one PR also take turns, and the second finds the first one's report and posts nothing. When a push came while the verifier ran, the report is still posted, but folded, and its failures count as earlier ones in the next report.

A commit with a finished report never gets another, however the workflow is started. Otherwise an agent could start it again until the result looks better. A push still brings a new report, so an agent could push a small commit to get one. The report and the sign-off line therefore also say what earlier reports on the PR found: how many claims were contradicted and how many edge cases were worth a look. The line says it too when the newest commit has no report or was not verified. Only a run that ended as "not verified" can be repeated, and the repeat posts a comment of its own, unless it fails again with the very same plan. The report job writes the check with the counts before it posts the comment, so a report that was seen always has its check. Two ways around this are left. Closing the PR and opening another from the same branch starts afresh. The old PR keeps its report and its place in the record. And a run that somebody cancels by force ends before its report job, so it leaves no check. Only GitHub's list of runs shows it, so the git guard refuses to delete a run. The app changes an older comment only to fold it away, so a reaction always belongs to the text that Daniel read.

**Files between the jobs.** The jobs hand each other files through the run's artifact store. I assume that code which broke out of its container could replace any file there. So the plan job also passes on the plan's fingerprint, a SHA-256 hash, as a job output, which a later job can't change. The run, judge and report jobs compare the plan with it. The judge job passes on the fingerprints of its answers and of the record it read, and the report job compares those. When one differs, the PR is reported as not verified.

**What the models can reach.** The first plan call and the judge have no tools. The second plan call can read and search the two copies of the code and the diff. It can't run a command, reach the network or read anything else on the machine. The plan and judge jobs check everything a model wrote before they upload it, for the model token itself and for anything shaped like a credential, as the review does. When the check finds one, none of that model's text is uploaded. A probe is the exception: when it or its list of inputs holds such a text, both are left out and the claim is not checked, because a stand-in can need a made-up key. Neither job prints a model's text to its log. The PR's code writes the outputs, so a hit there costs only that output: the report leaves it out, says so, and keeps every result. Otherwise a PR could get rid of its failures by printing something shaped like a key.

**The old code** is the commit where the PR's branch left its base branch, and **the new code** is the PR's head. The diff is taken between the same two. A PR that is behind `dev` is judged on its own change, and CI already tests it merged into `dev`.

The old commit is worked out from the base commit that GitHub keeps with the PR. Comparing with `dev` as it is now would fail for some merged PRs, whose head is already part of it. On eight merged PRs (9, 31, 65, 77, 86, 88, 91 and 92) the kept commit gave as many changed files as the PR's page. `dev` as it is now gave none for 9, 31 and 92.

A release PR from `dev` to `main` waits for Daniel too, and gets no report. Its changes came in through PRs of their own. Some of those had no report either, because they merged without waiting for him or changed only Markdown.

### Claims come first

The first call gets the PR's title and description, without `## Verification`, `## How to undo` and any text that GitHub doesn't show, such as an HTML comment, and no code. It reads GitHub's own rendering of the description, because any other reading of the Markdown finds the hidden text in slightly different places. With an empty description no model is called. It lists at most eight claims, each with the result someone should see, and touches each part of the change before it gives one part a third. The second call reads the old code, the new code and the diff, and writes the probes. It refers to a claim by its number and can't change the claim or its expected result. So the expectation is fixed before any model reads the code. In one study a tester that was given the spec found 27 of 30 bugs, and 2 of 30 without it.

A claim has one of three kinds:

- **new**: the PR says this works now and did not before.
- **kept**: the PR says this still works as it did.
- **edge**: a case the description implies but does not name, such as an empty file. The first call must give at least one and is asked for two to four, so every report holds an attempt to break the change. The call hasn't seen the code, so where the description is silent it expects only what every good version would show. An edge case can name a kind of input and leave the exact input to the second call, which sees what the code looks for.

A claim that needs GitHub, macOS, a real model or hardware gets no probe. The report lists it as not checked, with the reason.

### Probes

A probe is a short shell script. It exits with status 40 when every input it tried gave the expected result, 41 when one gave another result, and 42 when it can't find what the claim is about, such as a script that the PR adds. Any other status means that it could not tell. A shell script that stops early ends with whatever status the last command left, mostly 0 or 1, so neither of those counts. Otherwise a probe that loads a changed file which ends in `exit 0` would pass for one that tested its claim. A probe that reaches its end without naming a status gets a 1, so one that ends on the code's own command doesn't pass that command's status on.

A probe starts the PR's code as a separate process and looks at what comes out: its output, its exit status and the files it leaves. It must not load that code into its own shell, where an `exit` in the code would end the probe. It must not end with that code's exit status either, because a script of the project can end with 40 too.

The plan job looks for both and leaves out a probe that has one of these, so its claim is not checked: a file loaded with `source` or `.`, `set -e`, `exec` with a command, or an `exit` without a plain number. An `exit` with a variable is fine when the probe sets that variable to plain numbers alone, or compares it with 40 and 41 first, as after a Python part that gives the verdict. The check reads lines and doesn't parse bash. What it doesn't look at, such as `eval` and traps, is left to the judge.

A probe gets a copy of one version of the repo and doesn't know which. A script outside the container runs each probe twice on both versions, each time in a new container, and writes down the exit status, the time and the output. The probe runs in a copy of bash that the PR's code can't read or change while it runs, so the code can't simply rewrite the exit status.

The container has no network, no key and limits on memory, processes and time. It sets what a login shell sets, such as `USER`. Its image is built from a Dockerfile in agent-forge's `main`, before any code of the PR is on the machine.

When a claim is a rule about many inputs, its probe tries the author's example and three to six others, picked from the code to show the rule wrong, first from the lines that the change adds or takes out. When the second call sees that the code gets an input wrong, it tries that input under every claim that covers it. It holds only when every input gave the expected result. With each probe the second call lists the inputs it tries, eight at most. It also names the ordinary inputs that the claim covers and the probe leaves out, with the reason, such as one that the project's docs call a known limit. The report shows both under each claim and edge case that held. Under a failure it drops the list when the claim's text names every input on it. When the comment would be longer than GitHub allows, the lists go after the probes and outputs, and what was left out goes last. A probe that comes without the list isn't run, because "held" would then say nothing.

A few inputs can't prove a rule. In the second run of the trial's tuning half, 10 of the 31 claims reported as confirmed were false. Nearly all of the ten were broad rules: the inputs that the probe tried did hold, and another ordinary input broke the rule. So the report no longer says "confirmed". It says "held for every input tried" and lists those inputs.

### Results

A script works out each claim's result from the exit statuses. Here "holds" is 40, "fails" is 41 and "absent" is 42:

| Kind | Old code | New code | Result |
| --- | --- | --- | --- |
| new | fails or absent | holds | confirmed |
| new | holds | holds | could not check: the probe passes on the old code too |
| new | any | fails | contradicted |
| new | any | absent | could not check: the probe didn't find what the claim is about |
| kept | holds | holds | confirmed |
| kept | holds | fails | contradicted |
| kept | holds | absent | could not check: the probe found it in the old code only, so it may have moved or gone |
| kept | fails or absent | any | could not check: it did not hold before either |
| edge | any | holds | held |
| edge | any | fails | worth a look |
| edge | any | absent | could not check: the probe didn't find what the claim is about |

"Any" means that the script doesn't look at that run. "Absent" on the new code never counts as a failure, because a probe that looks in the wrong folder would then accuse a change that works. Everything else is "could not check": any other status, a timeout, two runs that differ, or a missing record.

The files keep these names. The report shows "confirmed" as "held for every input tried", and "held" as "edge case held for every input tried".

Then the judge reads each probe and its output. It lowers "confirmed" or "held" to "could not check" when the probe doesn't test the claim, when it tried a rule on one input alone, when its list names an input that it doesn't run or check, when it leaves out an ordinary input on purpose and doesn't name it, when another claim's probe shows an input that breaks this claim too, when the old code failed for a reason that has nothing to do with the claim, when the probe only looks for text in a changed file, when it loads the PR's code into its own shell, or when it can end with that code's exit status.

It can't lower a failure. The PR's code writes the output that the judge reads, so an output could otherwise talk it into hiding one. When it thinks the probe itself is wrong, or sees that an edge case expects something else than the project does, the report shows the failure with that doubt beside it.

### The report

The app posts a comment for each commit it verified, and folds away the one before it. The comment names the commit and starts with the counts. The failures come first, then what was not checked, and then what held. What held and what failed comes with the inputs that were tried, their number and what was left out. The lists are the model's own account, and the report says so. Edge cases are counted apart from the claims, because the PR didn't promise them:

> **Verifier: 3 of 5 claims held for every input tried, 1 contradicted, 1 not checked. Edge cases: 1 worth a look, 1 held.** Ran commit `abc1234` against `def5678`, the last commit that it shares with its base branch.
>
> - **Contradicted:** "`review-tally` refuses a file with two tables."
>   Expected: It exits 2 and leaves the file as it was.
>   The output on the new code: `exit status 0`
>   Tried (1): `two.md`, with a blank line between the tables.
>   Not tried: tables in a code block, which the help names as a limit.
> - **Edge case worth a look:** "A tally file that can't be read gives an error."
>   Expected: It exits 2 and writes nothing.
>   The probe printed nothing on the new code.
> - **Not checked:** "The digest lists the PR the next morning."
>   Reason: This needs GitHub's schedule.
> - **Held for every input tried:** "`review-tally` counts a PR once when it is listed twice."
>   Tried (2): PR 101 twice in a row; PR 101 twice with another PR between.
>   Not tried: a PR that is listed three times.
> - **Held for every input tried:** "A file with one table is still updated in place."
>   Tried (2): a table with a line before it and one after it; a table at the end of the file.
> - **Held for every input tried:** "`--help` names the option `--into`."
>   Tried (1): `--help`.
> - **Edge case held for every input tried:** "An empty tally file gives an error that names the file."
>   Tried (2): a file of 0 bytes; a file with one line break.
>
> Every probe and its output are below. Each probe ran beside the PR's code, so code written to fool a probe could have done it. "Held" speaks only for the inputs that were tried, and another one can still fail. The lists of inputs are in the words of the model that wrote the probes.
>
> React with 👍 if this matches what you see, and 👎 if it doesn't.

The full record stays with the run for 90 days. The gate's comment that asks for a sign-off is unchanged. The report arrives some minutes after it.

### The line in the sign-off

Daniel signs off with `/signoff-agent-pr`, which reads no comments, so he could sign without seeing that a claim failed. The command therefore gets a line about the verifier, in what it prints and in the fingerprint prompt, ahead of the PR's title:

| What it finds | The line |
| --- | --- |
| a report for this commit | Verifier: 3 of 5 held, 1 contradicted, 1 not checked; edge cases: 1 worth a look, 1 held |
| a run in which an earlier job failed | Verifier: not verified |
| nothing, because the report isn't there yet, the PR changes only Markdown, or the report job failed before it wrote its check | Verifier: no report for this commit |
| an answer it can't read | Verifier: the report could not be read |

When an earlier report on the PR held a failure, each of the first three lines ends with it: "; earlier: 1 contradicted, 1 worth a look". A count of zero is left out, except the number of claims that held. When only the earlier reports can't be read, the line for this commit's report ends in "; other reports could not be read". An edge case that could not be checked is counted as such. None of these stops him from signing. A repo has the verifier when `.github/verifier/verify-post` is on its default branch. In a repo without it the line is left out, and so it is for a PR that doesn't go into `dev`.

The line comes from the check that the report job posts on the commit. Only the app can write that check, and the command finds it by the app's id, as it does the gate's verdict. The check holds the PR's number, the commit and each count, with the three for edge cases on their own. It also holds the failures of the PR's earlier reports, which the report job takes from the app's earlier checks. The command builds the line from those numbers, so no text from the PR or a model reaches the prompt. The check is always neutral, which GitHub shows in grey: never red, because a report blocks nothing, and never green, because green would look like a pass.

When the report job wrote its check and could then not post the comment, the line shows the counts of a report that isn't on the PR. Running the failed job again posts it.

The report job runs even when a job before it failed or ran out of time. The comment then says that the PR was not verified and why, and the check says it too, so the sign-off shows it. A push doesn't change an older report. It names its commit, and the push shows below it on the PR's page.

## Before Daniel sees a report

The verifier is first tried on merged PRs, on Daniel's Mac, from the branch that builds it. OrbStack runs the containers, and the model calls use his Claude login. Nothing is posted, and no merge is needed to change a prompt.

- **With a fault:** up to 10 PRs that shipped a fault which a run could have shown. Ten later PRs fixed such faults (9, 31, 65, 70, 73, 74, 75, 76, 77 and 82), and the PRs that brought them in are found by tracing back.
- **Healthy:** the same number of PRs with no known fault.

Half of each group is for tuning the prompts. The other half is run once, after the last change, and only its numbers count. An agent that did not build the verifier checks every result against the code and the known faults. Daniel gets the table with each wrong result and each disputed one.

The trial counts the faults found, the healthy PRs with a wrong "contradicted", the reports that say something held when it didn't, the claims that could not be checked, the minutes and the cost at API prices. A fault counts as found when a probe showed it. One that shows up as "worth a look" counts too, in a column of its own. The table also says where a probe showed another real fault that is worth fixing before the merge. A failure that the judge doubted doesn't count for the third limit below, because the report tells its reader not to rely on it. The table lists those apart. The descriptions of some PRs of the tuning half name faults of the counted half. So the agent that changes the prompts gets the reports and not the list. After the first two PRs I tell Daniel what the rest will use, and he says whether to go on.

I would go live when the counted half meets four limits:

- no report says that something held when it didn't;
- at most one report in five holds a wrong "contradicted" that the judge didn't doubt;
- in at least half of the PRs with a fault, the report shows a real fault that is worth fixing before the merge, the known one or another;
- at most half of the claims could not be checked.

The first limit is about the inputs that a report lists. The check also counts how often a claim that held turns out false for an ordinary input which the probe didn't try, and how many of the known faults a probe showed. Those two numbers have no limit. They say how far a report without failures can be trusted.

The last two limits keep out a verifier that is never wrong because it checks nothing. If it misses one after tuning, it doesn't go live. I bring him the numbers, and he decides whether another try is worth it.

## The record

The unit is a PR. A script lists each PR with a report in `evals/verifier/agent-forge-tally.md`, with the counts of its last report and Daniel's reactions to all of its reports. A last column names a later PR that fixed something in a claim that had held. The agent that makes such a fix fills it in, because no script can tell. The script reads everything else again from GitHub each time, so a row that was dropped or changed comes back. A closed PR is listed like a merged one. An open one is listed too, so that its counts are saved in time, and it counts once it is merged or closed. GitHub deletes a check after about 90 days, and the counts with it. From then on the saved row is what counts, so the script has to run at least every 60 days. The trial's results are in a file of their own, `trial.md`, beside the record. `evals/verifier/` is a protected path, so a PR that changes the record waits for Daniel. The record is updated every ten reports, which keeps that to a few sign-offs.

A PR counts as wrong when Daniel reacted with 👎 to any of its reports or when that last column is filled, whether or not he reacted. So a wrong report still counts after a push brought a better one. A PR with no reaction and an empty last column doesn't count towards the 20. Neither does one with only 👍 in whose reports no claim held and none was contradicted, because it shows nothing about the verifier. A 👎 always counts. When a report's comment is gone or was never posted, the row reads `report missing` and the PR counts as wrong, because a deleted comment could have held a 👎. A PR with no report comment left and no saved row is left out, because checking every PR for that would take too many calls. When somebody other than the app has edited one of the app's comments on the PR, the row reads `report changed` and counts as wrong too, because Daniel may have marked a text that the verifier didn't write. The reaction is Daniel's alone. Agents use the same GitHub account, so the script can't tell their reactions from his. `global/AGENTS.md` therefore gets a sentence that says whose it is, and the git guard refuses an agent's command that adds or removes a reaction.

After 20 reports he decides about the second stage. If none of the 20 is wrong, the true error rate can still be as high as about 14% (at 95% confidence), so 20 is enough to find a bad verifier and too few to prove a good one.

## The second stage

The gate would read the check that the first stage already posts. It also needs a file of paths Daniel picks, and a fixed list in the gate's script that no such file can override: the gate, the guard, the setup and sign-off scripts, the workflows and the verifier. A pass would mean that every claim held for every input tried, at least one edge case did too, and nothing was contradicted, worth a look or left unchecked. The record of one repo says little about another, so each repo needs its own 20.

Daniel wants it for Python and backend code first, so the first repo after agent-forge is a Python project. It can join as soon as the verifier has shown in agent-forge that it works, and it collects its own 20 reports there. It needs two things that this plan leaves out:

- **The PR's packages.** They would be installed from each version's own lock file in a container that has a network and no key, before the probes run without a network. Only packages that come ready built would be allowed, because building one runs its code. uv has the options for this (`--frozen`, `--no-build` and `--no-install-project`). A PR that needs any other package ends as "could not check".
- **A place in the template.** `agent-repo-setup` copies the verifier's files only to the repos Daniel names.

Both get their own short design once he picks the repo.

## Order of the work

1. **PR A** moves the pieces of the review and the gate that the verifier shares into files of their own.
2. **The scripts, on a branch:** the one that runs probes in containers, the results table, the two model calls, the judge and the report.
3. **The trial,** from that branch. Then PR B brings the scripts and the trial's table into `dev`.
4. **PR C** adds `verify.yml`, the line in the sign-off, the record's script and the docs, with the sentence in `global/AGENTS.md`.
5. **PR D** adds the guard's rule on reactions, with its cases in `review/tests/cases.tsv`. It was part of PR C and came out because another PR was changing the same lines of the guard. Then Daniel merges `dev` into `main`, and the first 20 reports begin.

All of these PRs touch protected files and wait for his sign-off.

## How it is checked

- **Rules:** a test for each row of the results table, for every way of "everything else", with the statuses 0 and 1 among them, and for a judge that tries to raise a result or lower a failure.
- **Isolation:** CI runs hostile probes in the real container. They try to reach the network, read the host, fill the memory, run forever, print a credential, print a fake record, rewrite the probe's exit status while it runs and load a changed file that ends in `exit 0`. Each must end as "could not check" or as plain output.
- **Files between the jobs:** a plan or a judge's answer that was swapped after its job ended gives "not verified", and nothing from it is shown. So does a record that was swapped after the judge read it.
- **The old commit:** a test for an open PR behind `dev`, a merged PR whose head is part of `dev`, and a release PR, which the automatic start skips.
- **The sign-off:** a test for each line in its table, for a check of the same name from another app, for a record that names another PR or commit, and for counts that aren't numbers. In each of them the sign-off itself still works.
- **Text:** a description, a probe or an output that carries markup or a credential never reaches the comment as it is. An output with instructions for the judge can't raise a result or hide a failure. The model token in a claim, a probe or a judge's reason is in no uploaded file and no log.
- **To try first, because the docs leave it open:** whether a review that the gate reran starts the verifier. GitHub's general rule suggests it doesn't, and then an agent starts it by hand.

## What the research supports

- **Running old and new code: supported.** OpenClaw's Mantis and pstack both demand it, and a paper scores each patch against its own reverted tree.
- **A script that records and decides: supported.** Agents misreport what they ran. Greptile's tester claimed tests it had not done.
- **Informing before blocking: supported.** CodeRabbit's Verify and OpenClaw's Mantis never block a merge.
- **Reporting what was tried, and never that a claim is confirmed: supported.** Dijkstra wrote in "Notes on Structured Programming" (EWD249): "Program testing can be used to show the presence of bugs, but never to show their absence!" That about five inputs for each claim are enough to be useful is my assumption, and the trial measures it.
- **No keys on the machine that runs the code: supported.** Anthropic's own action recommends the split.
- **Fixing the expectation before a model sees the code: partly.** The study shows that a tester needs the spec. That the code must stay hidden in the first call is my inference.
- **Shell scripts and gate files: an assumption.** I found nobody who verifies a repo like this one. The trial is there to find out.
- **The trial's four limits and the 20 reports: a choice.** Daniel decided the first limit and the third, and the other two are mine. The one large published count, Meta's, had four false alarms in five and was still found useful.

## Known costs

- The claims come from the author's description. A wrong goal, well described, is reported as one that held.
- A claim that held can be false for an input that wasn't tried. The report lists what was tried, and the reader has to judge what is missing.
- A probe sees one commit and no other branch. So it misses a fault that starts only when the PR is merged, such as a test that compares a file with the one on `dev`.
- Probes run on Linux. The guard and the setup scripts run on Daniel's Mac, with an older shell, so a fault that shows only there is missed.
- The probes run on Ubuntu's own tools, where many of the basic commands are the Rust versions (uutils) and awk is mawk, so a difference to the GNU tools of CI or to the Mac's could show as a wrong failure or hide a fault.
- The model can't react to what a probe shows. A probe with a mistake in it often ends as "could not check". One that finds the right thing and tests it wrongly can still call a working claim contradicted. The judge can put a doubt beside that, and the trial counts how often it happens.
- A probe and the PR's code share a container. Code written to fool its probe can do it, by acting differently when it is tested or by forging the verdict. The verifier finds mistakes, and it is no defence against a PR that means harm.
- Code that broke out of the container could forge its own record. In the workflow it would find no key and nothing private. In the trial it would be in OrbStack's machine on Daniel's Mac, which can read and change his files, so it could get at whatever he can. `verify-trial` runs the code of any repo it is given. It is for repos whose code he would run himself.
- The author, the reviewer and the verifier are all Claude models, so they can share a blind spot.
- Each report uses Daniel's plan. How much is not known until the trial.

## Decided by Daniel on 2026-12-25

- The verifier informs him first. A pass replaces sign-offs later, on paths he picks.
- The result shows in the PR's comment and in the sign-off.
- Only PRs that wait for him get a report.
- He marks each report with 👍 or 👎 on GitHub. One he didn't mark doesn't count.
- The second stage is for Python and backend projects first.
- The first limit for going live: no report says that something held when it didn't. How often an untried input breaks a claim that held is counted and has no limit.
- The third limit: in at least half of the PRs with a fault, the report shows a real fault that is worth fixing before the merge, the known one or another.
- The plan's proposals, among them three PRs and the guard's rule on reactions. The protected record was added to them later, so it is under the next heading.

## My calls, for Daniel to check

- The record in `evals/verifier/` is a protected path, so a PR that changes it waits for him.
- The verifier starts in agent-forge, although the second stage will pay off elsewhere, because this is where PRs are being written.
- Python support waits until he picks the repo, because nothing in agent-forge could test it.
- The trial on merged PRs, on his Mac, and the other two limits for going live after it.
- A PR that changes only Markdown gets no report, even when it waits for him and the file is a prompt or a rules file. A run without a model can't show how a model reads it.
- The judge can doubt a failure but not hide it.
- All three calls use Claude Sonnet 5.6 and the same pinned CLI as the review.
- A probe that only searches a changed file for text doesn't count.
- The exit statuses 40, 41 and 42 for a probe's verdict. The scripts here use 0 to 4, 64, 127 and 130.

## Left to the builder

- Names of files, fields and steps that this design does not name.
- The limits on time, memory and output, as long as a whole run stays under 30 minutes.
- What the Dockerfile installs, as long as the repo's own tests could run in it.
- How the comment is cut when it would be too long, as long as every claim and result stays, a failure's probe and output go after the others', and the lists of inputs go last.

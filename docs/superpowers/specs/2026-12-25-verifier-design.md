# The verifier

Design for project 3. The verifier runs a PR's change, on the old code and on the new, and reports which of the PR's claims held. It is not the agent that wrote the PR. The background is in [how others verify](../../../research/notes/verifier-practice.md) and [how to run a PR's code safely](../../../research/notes/verifier-isolation.md).

## Why

The review reads a PR and runs nothing. The `## Verification` section says what was run, in the words of the agent that wrote the change. So when a PR waits for Daniel, nobody but its author has seen it work.

On 2026-12-25 Daniel chose the order. First the verifier only informs him. Once its record is good, a pass replaces his sign-off on paths he picks.

## What it can and can't save

Of the 67 PRs merged into `dev` before 2026-12-25, 56 waited for his sign-off, so agent-forge gives the first stage plenty of PRs to report on. The second stage would save almost nothing here. A pass must never be enough for the gate, the guard, the setup and sign-off scripts or the workflows, because those decide what a pass is worth. Of the 67 PRs, 49 change a path on today's protected list, and 42 of those touch the files just named. In 5 of the 7 left, the only protected file is `AGENTS.md` or `global/AGENTS.md`, whose text nothing can run.

The second stage saves sign-offs in project repos, and Daniel wants it for Python and backend code first. None of his Python repos uses the PR workflow yet, so how many sign-offs it would save is unknown.

## Goals

- When a PR waits for Daniel, a report says which of its claims were seen to hold, which were seen to fail and which could not be checked.
- He can trust "confirmed": a script decided it from two recorded runs, and no model can raise a result to it.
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

- A report says "confirmed" for something that did not hold.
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
| pick | a token that can read | Finds the PR for the commit that run was about. It stops unless the PR is open, has the label `awaiting-owner`, changes something other than Markdown and has no report for this commit yet. A start by hand skips these conditions and also takes a merged PR. A PR from a fork is never run, however the workflow starts. |
| plan | the model token | Two model calls write the claims and the probes. |
| run | nothing | Gets both versions of the code and the probes from the plan job. Runs each probe on both and records what happened. |
| judge | the model token | A model call with no tools reads the record. It can only lower a result, or doubt a failure. |
| report | the app's key | Checks every string, as the review does, and posts the comment and a check with the counts. It calls no model. |

The environments that hold the two keys accept only `main`, so a copy of the workflow started from another branch gets neither.

**The old code** is the commit where the PR's branch left `dev`, and **the new code** is the PR's head. The diff is taken between the same two. A PR that is behind `dev` is judged on its own change, and CI already tests it merged into `dev`.

### Claims come first

The first call gets the PR's title and description, without `## Verification` and `## How to undo`, and no code. It lists at most eight claims, each with the result someone should see. The second call reads the old code, the new code and the diff, and writes the probes. It refers to a claim by its number and can't change the claim or its expected result. So the expectation is fixed before any model reads the code. In one study a tester that was given the spec found 27 of 30 bugs, and 2 of 30 without it.

A claim has one of three kinds:

- **new**: the PR says this works now and did not before.
- **kept**: the PR says this still works as it did.
- **edge**: a case the description implies but does not name, such as an empty file. The first call must give at least one, so every report holds an attempt to break the change.

A claim that needs GitHub, macOS, a real model or hardware gets no probe. The report lists it as not checked, with the reason.

### Probes

A probe is a short shell script. It exits 0 when the claim holds, 1 when it saw that the claim doesn't hold, and anything else when it could not tell. When the claimed thing isn't there at all, such as a script the PR adds, the claim doesn't hold and the status is 1. It gets a copy of one version of the repo and doesn't know which. A script outside the container runs each probe twice on both versions, each time in a new container, and writes down the exit status, the time and the output.

The container has no network, no key and limits on memory, processes and time. Its image is built from a Dockerfile in agent-forge's `main`, before any code of the PR is on the machine.

### Results

A script works out each claim's result from the exit statuses:

| Kind | Old code | New code | Result |
| --- | --- | --- | --- |
| new | 1 | 0 | confirmed |
| new | 0 | 0 | could not check: the probe passes on the old code too |
| new | any | 1 | contradicted |
| kept | 0 | 0 | confirmed |
| kept | 0 | 1 | contradicted |
| kept | 1 | any | could not check: it did not hold before either |
| edge | any | 0 | held |
| edge | any | 1 | worth a look |

"Any" means that the script doesn't look at that run. Everything else is "could not check": a status other than 0 or 1, a timeout, two runs that differ, or a missing record.

Then the judge reads each probe and its output. It lowers "confirmed" or "held" to "could not check" when the probe doesn't test the claim, when the old code failed for a reason that has nothing to do with the claim, or when the probe only looks for text in a changed file.

It can't lower a failure. The PR's code writes the output that the judge reads, so an output could otherwise talk it into hiding one. When it thinks the probe itself is wrong, the report shows the failure with that doubt beside it.

### The report

The app posts a comment for each commit it verified, and folds away the one before it. The comment names the commit, starts with the count, and shows failures first:

> **Verifier: 3 of 5 claims confirmed, 1 contradicted, 1 not checked.** Ran commit `abc1234` against `def5678`, where its branch left `dev`.
>
> - **Contradicted:** "`review-tally` refuses a file with two tables." It exited 0 and wrote the first table.
> - **Not checked:** "The digest lists the PR the next morning." This needs GitHub's schedule.
> - **Edge case held:** An empty tally file gives an error that names the file.
>
> The confirmed claims, every probe and its output are below.
>
> React with 👍 if this matches what you see, and 👎 if it doesn't.

The full record stays with the run for 90 days. The gate's comment that asks for a sign-off is unchanged. The report arrives some minutes after it.

### The line in the sign-off

Daniel signs off with `/signoff-agent-pr`, which reads no comments, so he could sign without seeing that a claim failed. The command therefore gets a line about the verifier, in what it prints and in the fingerprint prompt, ahead of the PR's title:

| What it finds | The line |
| --- | --- |
| a report for this commit | Verifier: 3 of 5 confirmed, 1 contradicted, 1 not checked |
| a run that failed | Verifier: not verified |
| nothing, because the report isn't there yet or the PR changes only Markdown | Verifier: no report for this commit |
| an answer it can't read | Verifier: the report could not be read |

None of these stops him from signing. In a repo without the verifier the line is left out.

The line comes from the check that the report job posts on the commit. Only the app can write that check, and the command finds it by the app's id, as it does the gate's verdict. The check holds the PR's number, the commit and the counts. The command builds the line from those numbers, so no text from the PR or a model reaches the prompt. The check is always neutral, which GitHub shows in grey: never red, because a report blocks nothing, and never green, because green would look like a pass.

When a job fails, the comment says that the PR was not verified and why. A push doesn't change an older report. It names its commit, and the push shows below it on the PR's page.

## Before Daniel sees a report

The verifier is first tried on merged PRs, on Daniel's Mac, from the branch that builds it. OrbStack runs the containers, and the model calls use his Claude login. Nothing is posted, and no merge is needed to change a prompt.

- **With a fault:** up to 10 PRs that shipped a fault which a run could have shown. Ten later PRs fixed such faults (9, 31, 65, 70, 73, 74, 75, 76, 77 and 82), and the PRs that brought them in are found by tracing back.
- **Healthy:** the same number of PRs with no known fault.

Half of each group is for tuning the prompts. The other half is run once, after the last change, and only its numbers count. An agent that did not build the verifier checks every result against the code and the known faults. Daniel gets the table with each wrong result and each disputed one.

The trial counts the faults found, the healthy PRs with a wrong "contradicted", the wrong "confirmed", the claims that could not be checked, the minutes and the cost at API prices. A fault that shows up as "worth a look" counts as found, in a column of its own. After the first two PRs I tell Daniel what the rest will use, and he says whether to go on.

I would go live when no "confirmed" was wrong and at most one report in five holds a wrong "contradicted" that the judge didn't doubt. If it misses that after tuning, it doesn't go live. I bring him the numbers, and he decides whether another try is worth it.

## The record

The unit is a PR, judged by its last report. A script lists each reported PR with its counts and Daniel's reaction in `evals/verifier/README.md`. A last column names a later PR that fixed something the verifier had confirmed. The agent that makes such a fix fills it in, because no script can tell.

A report counts as wrong when Daniel reacts with 👎 or when that last column is filled. A PR with no reaction doesn't count towards the 20. The reaction is Daniel's alone, and `global/AGENTS.md` gets a sentence that says so, because agents use the same GitHub account.

After 20 reports he decides about the second stage. If none of the 20 is wrong, the true error rate can still be as high as about 14% (at 95% confidence), so 20 is enough to find a bad verifier and too few to prove a good one.

## The second stage

The gate would read the check that the first stage already posts. It also needs a file of paths Daniel picks, and a fixed list in the gate's script that no such file can override: the gate, the guard, the setup and sign-off scripts, the workflows and the verifier. A pass would mean that every claim is confirmed, at least one edge case held, and nothing was contradicted or left unchecked. The record of one repo says little about another, so each repo needs its own 20.

Daniel wants it for Python and backend code first, so the first repo after agent-forge is a Python project. It can join as soon as the verifier has shown in agent-forge that it works, and it collects its own 20 reports there. It needs two things that this plan leaves out:

- **The PR's packages.** They would be installed from each version's own lock file in a container that has a network and no key, before the probes run without a network. Only packages that come ready built would be allowed, because building one runs its code. uv has the options for this (`--frozen`, `--no-build` and `--no-install-project`). A PR that needs any other package ends as "could not check".
- **A place in the template.** `agent-repo-setup` copies the verifier's files only to the repos Daniel names.

Both get their own short design once he picks the repo.

## Order of the work

1. **Build the scripts on a branch:** the one that runs probes in containers, the results table, the two model calls, the judge and the report.
2. **The trial,** from that branch. Then PR 1 brings the scripts and the trial's table into `dev`.
3. **PR 2: `verify.yml`, the line in the sign-off, the record's script and the docs.** Daniel merges `dev` into `main`, and the first 20 reports begin.

Both PRs touch protected files and wait for his sign-off.

## How it is checked

- **Rules:** a test for each row of the results table, for every way of "everything else", and for a judge that tries to raise a result or lower a failure.
- **Isolation:** CI runs hostile probes in the real container. They try to reach the network, read the host, fill the memory, run forever, print a credential and print a fake record. Each must end as "could not check" or as plain output.
- **The sign-off:** a test for each line in its table, for a check of the same name from another app, for a record that names another PR or commit, and for counts that aren't numbers. In each of them the sign-off itself still works.
- **Text:** a description, a probe or an output that carries markup or a credential never reaches the comment as it is. An output with instructions for the judge can't raise a result or hide a failure.
- **To try first, because the docs leave it open:** whether a review that the gate reran starts the verifier. GitHub's general rule suggests it doesn't, and then an agent starts it by hand. Also whether the lint tools accept the setting that keeps a job away from the shared cache, and whether the app may fold away its own comment.

## What the research supports

- **Running old and new code: supported.** OpenClaw's Mantis and pstack both demand it, and a paper scores each patch against its own reverted tree.
- **A script that records and decides: supported.** Agents misreport what they ran. Greptile's tester claimed tests it had not done.
- **Informing before blocking: supported.** CodeRabbit's and OpenClaw's verifiers never block a merge.
- **No keys on the machine that runs the code: supported.** Anthropic's own action recommends the split.
- **Fixing the expectation before a model sees the code: partly.** The study shows that a tester needs the spec. That the code must stay hidden in the first call is my inference.
- **Shell scripts and gate files: an assumption.** I found nobody who verifies a repo like this one. The trial is there to find out.
- **The trial's limits and the 20 reports: my choice.** The one large published count, Meta's, had four false alarms in five and was still found useful.

## Known costs

- The claims come from the author's description. A wrong goal, well described, is confirmed.
- Probes run on Linux. The guard and the setup scripts run on Daniel's Mac, with an older shell, so a fault that shows only there is missed.
- The model can't react to what a probe shows. A probe with a mistake in it ends as "could not check".
- Code that broke out of the container could forge its own record. It would find no key and nothing private.
- The author, the reviewer and the verifier are all Claude models, so they can share a blind spot.
- Each report uses Daniel's plan. How much is not known until the trial.

## Decided by Daniel on 2026-12-25

- The verifier informs him first. A pass replaces sign-offs later, on paths he picks.
- The result shows in the PR's comment and in the sign-off.
- Only PRs that wait for him get a report.
- He marks each report with 👍 or 👎 on GitHub. One he didn't mark doesn't count.
- The second stage is for Python and backend projects first.

## My calls, for Daniel to check

- The verifier starts in agent-forge, although the second stage will pay off elsewhere, because this is where PRs are being written.
- Python support waits until he picks the repo, because nothing in agent-forge could test it.
- The trial on merged PRs, on his Mac, and the two limits for going live after it.
- The judge can doubt a failure but not hide it.
- All three calls use Claude Sonnet 5.6 and the same pinned CLI as the review.
- A probe that only searches a changed file for text doesn't count.

## Left to the builder

- Names of files, fields and steps that this design does not name.
- The limits on time, memory and output, as long as a whole run stays under 30 minutes.
- What the Dockerfile installs, as long as the repo's own tests could run in it.
- How the comment is cut when it would be too long, as long as failures are never what is cut.

# The reviewer, its eval and checks that can be trusted

Design for the second of five stage 2 projects. The first (the gate) is on `main`. The independent verifier, the lint loop and sign-off for organisations get their own designs later.

Every decision here was checked against published practice on 2026-12-18, and the review workflow's decisions again on 2026-12-20. "What the research supports" near the end says which decisions other teams' practice backs, which it splits on, and which are assumptions.

## Why

Daniel wants a green `review` check and a recorded sign-off to mean what they say, so fewer PRs need him. Today they don't, for three reasons found on 2026-12-18.

- **The reviewer rarely blocks.** Across the 38 PRs merged into `dev` in agent-forge and daniellam, it raised one blocking finding (daniellam 15). The final review of the gate project then found a way for a flagged PR to merge without Daniel, plus a list of smaller bugs, in PRs the reviewer had passed (fixed in agent-forge 24, 25 and 29).
- **A green `review` check can mean no review ran.** Six PRs merged that way: agent-forge 7, 13, 31 and 33, and daniellam 10 and 12. PR 13 was 803 lines of gate code. The review action skips, without failing, when `review.yml` on the PR differs from the copy on `main`.
- **The verdicts rest on an identity any workflow can use.** The gate's sign-off record is a comment by `github-actions[bot]`, and every workflow run in the repo posts under that name. `review.yml` runs from the PR's own branch. Required checks are matched by name. The reviewer's model token is a repo secret, which a workflow file supplied by a PR can read.

## Goals

- Every PR into `dev` is reviewed by the built-in `/code-review` pipeline, steered by a `REVIEW.md` the PR can't change.
- The `review` check is red whenever no usable review exists for the head commit, unless Daniel signed the PR off.
- The `review` and `risk-gate` verdicts and the gate's sign-off record come from an identity that only a trusted run can use.
- An eval set built from the repos' real history gives the reviewer a measured baseline and shows a change that makes it clearly worse. Once it holds 20 bug PRs, it can also show that a `REVIEW.md` change helped.
- A tally shows what happened to each comment the reviewer posted.

## Not in this project

- A second reviewer from another model family. The plan keeps it for after the eval exists.
- The independent verifier, the lint loop and sign-off for organisations.
- Planted bugs and cases borrowed from public repos. Daniel chose real cases only.
- Scoring today's review prompt. `/eval-builder` can't score it. Its record above is the baseline.
- A reviewer that builds or runs the PR's code. That is the verifier's job.
- Repos Daniel doesn't own.
- The CI check (`check`). It still runs the PR's own `ci.yml`. A PR that edits that file is flagged by the path rule, as now.
- `/signoff-agent-pr` and Touch ID. They stay as they are.
- `gate-replay`'s stand-in proof for PRs older than the proof rule. It stays.

## What would make it a failure

- A PR merges with a green `review` verdict and neither a review of its head commit nor Daniel's sign-off.
- A file in the PR acts as the reviewer's configuration or instructions.
- A model that has tools shares a machine with the identity's key, or any model holds GitHub write access.
- A workflow file supplied by a PR can write a verdict, a record or a secret-backed call that the rulesets or the gate accept.
- A person or an agent with write access, and without the key, can change a record the gate or the review trusts.
- Text the model wrote reaches a PR with a secret in it.
- Nits bring Daniel more interruptions than the old reviewer did.
- A change to `REVIEW.md` ships on the strength of a gap the eval set is too small to show.

## Constraints

- **Personal plan.** Managed Code Review and Claude Approvals need Team or Enterprise. On GitHub Pro, a private repo gets environments, environment secrets and deployment branch rules. It doesn't get required reviewers on an environment.
- **`pull_request_target`.** GitHub runs the default branch's workflow file for it, whatever the PR's base. An environment's branch rule is tested against the default branch for these runs, and against `refs/pull/<n>/merge` for `pull_request` runs. So an environment limited to the default branch admits the first and refuses the second. A change to a trusted workflow takes effect once `dev` reaches `main`.
- **Public repos.** Since 2026-12-02 GitHub blocks `pull_request_target` by default in public repos. `agent-repo-setup` already creates an Actions policy that allows it for `.github/workflows/risk-gate.yml` only. daniellam has that policy, which is why its gate runs.
- **One environment per job.** A job can name a single environment, so a job that needs both the model token and the key needs an environment that holds both.
- **Check sources.** A ruleset can tie a required check to one app. A job's own check always belongs to GitHub Actions (app 15368). A check from any other identity has to be written through the API.
- **Comments and check runs.** Anyone with write access can edit or delete any comment, an app's included. Only a GitHub App can create a check run. GitHub's docs don't say whether one app can change another app's check run. The second proof showed GitHub refuses it.
- **Events.** A write made with the workflow's own token starts no workflow run. A write made with an app's token does.
- **GitHub Apps.** A personal account can own one. Its key is stored as a secret. Keyless sign-in needs an organisation.
- **`/eval-builder`.** It needs a Claude subscription, Claude Code 2.1.346 or later, telemetry on and a full clone. It scores only the built-in `/code-review`, runs at the Claude Code prompt, and keeps its set in `.claude/code-review/eval/`.
  - It reviews each PR three times and counts a bug as caught when more than half of those reviews rate it Important.
  - Under 20 bug PRs it gives a baseline and proposes no rule. At 20 it holds out a third.
  - It gives a "more than chance" verdict only when `REVIEW.md` is the one thing that changed. A change of cases, level, model or Claude Code version starts the baseline again.
  - Its `level` can be `medium`, `high`, `xhigh` or `max`. It can't test `low`.
- **`REVIEW.md`.** `/code-review` reads it from the default branch, never from the PR. It needs Claude Code 2.1.333 or later. So a `REVIEW.md` change steers production reviews only once `dev` reaches `main`. The eval alone reads the working copy.
- **History is short.** The two repos hold about six PRs that introduced a bug Daniel later fixed.
- **Agents act as Daniel on his machine.** Nothing on GitHub can tell his action from an agent's there. The local guard is what stops an agent, and that stays true.
- **agent-forge is bash and jq,** checked by shellcheck and case tables in CI. Templates in `review/templates/agent-repo/` and their copies in `.github/` change together.
- **One question is untested:** whether a job in a PR-supplied workflow, named like a required check, satisfies that check. This design assumes it can.

## Approaches considered

**Where the checks get their trust**

1. **Trusted runs with their own identity.** Chosen by Daniel. The reviewer runs from `main` like the gate, and a GitHub App he owns writes the verdicts and the record. It closes all three gate limits and the no-review hole, and takes the model token out of reach of PR workflows. It costs him one app to create by hand.
2. **Trusted runs, same identity.** The reviewer moves to `main` but everything still posts as `github-actions[bot]`. No app. Rejected: check names stay open to imitation on the strength of a test that never ran, and the token stays readable.
3. **Keep the reviewer on the PR branch and fail closed.** Smallest change. Rejected: a PR could still alter its own reviewer.

Using an existing bot's identity was also considered and rejected by Daniel. Vendors hold the keys of Cursor's and Dependabot's bots. `claude[bot]` is granted by an undocumented rule that could change, and the model's own run holds its token.

**What reviews**

1. **The built-in `/code-review`.** Chosen. It is what `/eval-builder` scores, so the thing measured is the thing that runs.
2. **The `code-review` plugin inside the action.** Documented, but the docs don't say it is the same pipeline, and it is fetched at run time.
3. **Finder and checker prompts of our own.** Full control, and nothing could score it without a harness of our own.

**What the eval is built from**

1. **Real cases only, with a tally of live comments.** Chosen by Daniel.
2. **Real cases plus planted bugs.** Numbers sooner. Rejected for now: planted bugs flatter a reviewer (F1 0.847 against 0.066 on real PRs in one study).
3. **Public repos' history.** Reaches 20 cases fast, on code that isn't his.

## The identity

Daniel creates one GitHub App on his account. It is a name and a key. It has no code and no server.

- **Permissions:** Checks, Pull requests and Issues read and write; Contents read. No webhook. Installed only on his account, on the repos that run the gate. GitHub's ruleset docs say an app chosen as a check's source needs Commit statuses write. The second proof showed a ruleset accepts the app without it, so the app has no Commit statuses permission.
- **Tokens.** Each job mints its own short-lived token with `actions/create-github-app-token`, pinned by commit. It asks for this repo and for the permissions that job uses, and no others.
- **The key** lives in his macOS Keychain, as the reviewer's token does, base64-encoded on one line because the Keychain tool returns a multi-line value as hex. `agent-repo-setup` decodes it and copies it into each repo without printing it.
- **Two environments per repo,** both limited to the default branch:
  - `agent-model` holds `CLAUDE_CODE_OAUTH_TOKEN` and nothing else. The review's reading job uses it.
  - `agent-verdict` holds the app's key and a second copy of the token. The review's verdict job, the gate's jobs and the digest use it.
  - The repo-level secret `CLAUDE_CODE_OAUTH_TOKEN` is deleted.
- **Rule:** a model that has any tool never runs in a job that can read `agent-verdict`. The gate's classifier and the digest's summary call have no tools and see text only, so they may.

Each trusted workflow writes with the least it needs:

| Write | Token | Why |
| --- | --- | --- |
| Verdict checks and the records in them, the gate's comment, the review's comments | the app | The rulesets and the gate accept these from the app only |
| `needs-review`, added by the review | the app | The label must start a gate run |
| `awaiting-owner`, and dropping `approved`, by the gate | the workflow's token | These must not start a run, or the gate would loop |
| Resolving the review's own threads | the workflow's token, in the review's verdict job, with `contents: write` on that job only | GitHub refuses the app without write access to Contents, and the app doesn't get it |

The environment names are my call.

## Verdicts and rulesets

Each trusted run reports twice. The job ends red or green as it does today, and the run writes the same verdict as a check from the app.

| Base | Required from GitHub Actions | Required from the app |
| --- | --- | --- |
| `dev` | `check`, `review`, `risk-gate (dev)` | `review verdict`, `risk-gate verdict (dev)` |
| default branch | `check`, `risk-gate (<default>)` | `risk-gate verdict (<default>)` |

- An old pass on the same commit must not stand while a new run decides. The required job check covers this once GitHub creates it. The builder confirms when that is. If a gap is left, the first job that holds the key sets the verdict check to in progress.
- The job checks stay required because a run that dies before it can write anything still has to block.
- The gate runs as one job, named `risk-gate (<base>)` from the PR's base, and writes this base's `risk-gate verdict`. When the PR's head carries a pass from the app under the other base's verdict name, the run writes a failed check over it. Daniel asked for one check per PR on 2026-12-19, in place of the two jobs that reported both names on every run.
- The verdict names differ from the job names on purpose. Requiring both, and the names, are my calls.

### Where the records live

The gate's sign-off record and the review's record move out of comments. Each one lives in the output of its workflow's verdict check on the head commit.

- **Why.** Anyone with write access can edit or delete a comment, and every agent acts with Daniel's access. A comment's author proves who posted it and nothing about its body. policy-bot and Claude Approvals both refuse edited comments for this reason.
- **Reading.** A trusted run reads a record only from a check run that the app created on the commit in question. The app's comments still show the same facts to a reader, and no run trusts them.
- **Size.** A check's output holds 65,535 bytes. GitHub's docs don't say what a longer text gets, and the API has refused an oversized summary. The job that writes a record keeps it under that size in bytes, reads it back and compares.
- **Lifetime.** GitHub deletes a check run at the repo's retention period, 90 days by default. A PR open for longer has no record: the review is a full one, and a sign-off has to be given again.
- **A new head.** The run finds the last record on the PR's earlier head commits. It takes the earlier head from the event's `before` commit, which the second proof showed is right after a push and after a force-push, and from GitHub's own history of the PR when that commit has no record. It never takes it from a comment. When it finds no record, the PR has none: the review is a full one, and a sign-off has to be given again. The summary says so.
- **The second proof passed.** GitHub refused Daniel's own token and another workflow's token when each tried to change the app's check run. The fallback of signed comments is not built.

## The review

The review runs from `main` through `pull_request_target` on PRs into `dev`: opened, synchronize, reopened and ready for review. The gate also reruns it (see "Daniel's sign-off"). It never runs a file from the PR and never treats one as configuration.

The model runs for every PR whose branch is in this repo, whoever its author is, bots included. Daniel decided that, so fewer PRs wait for him. A PR from a fork gets no model run. It is red with that reason and merges on his sign-off. A run that Dependabot starts is no exception: the sixth section of the proofs file shows such a run reading the environment's secret, minting the app's token and resolving a thread with the workflow's token.

**Before the two jobs, `review: start`** (environment `agent-verdict`, no model). It sets the `review verdict` check to in progress, so an old pass on the same commit can't stand while the run decides. It reads the PR's facts and decides what the run needs. A draft, a fork, a sign-off, an unchanged PR and a PR that shares its head commit with another open PR need no model, and such a run never enters `agent-model`. Every run reads the PR's head from the API, because a rerun carries the first attempt's event.

**Job 1, `review: read`** (environment `agent-model`, read-only GitHub token):

1. A script gathers the PR's facts: files with content hashes, the description, the review's last record, and the replies in its open threads. It holds no model token.
2. `/code-review` reads the PR's code and returns its report. It runs on the `claude` CLI at the pinned version, which the job downloads and checks against the release's published checksum. The action's base action bundles an older version and is not used. When the CLI exits with an error inside the job's time limit, the job runs it once more. Its tools are `Read`, `Grep`, `Glob` and `Bash`, with no allow rule, no network tool and `--permission-prompts none`. A hook admits one `Bash` command, `git show <default branch's commit>:REVIEW.md`, which is how the review reads its rules, and refuses every other. [The proofs](2026-12-18-reviewer-trust-proofs.md) list the exact flags and the settings that break this.
3. A second model call, with no tools, turns that report and the open findings into one list that matches a JSON schema. Each finding has an id, a severity, a path and line, the text, and a state. The first proof showed `/code-review` does not return its findings in a schema, and that its report's shape changes with the diff, so this call always does the shaping. The list also says whether the report read and followed the root `REVIEW.md`, in a field `rules_followed`. A pattern over the report's text did that at first and gave two false reds on the first night, because `/code-review` words the sentence itself and also writes about `REVIEW.md` files in folders. A script check backs the answer: a report with a sentence that names the file beside its commit and says it was not read or followed does not count, unless the sentence opens by saying the rules were followed. That opening counts only when it is about `REVIEW.md` at that commit, so "followed the PR's copy" doesn't count.
4. A script checks each new finding's line against its file in the PR's copy and against the diff file. The reviewer sometimes gives the line of the diff file it read, as in `src/ok.sh:87` for a 5-line file. So a number has up to two readings: the file's line with that number, and the source line that line of the diff file shows, when it is an added or unchanged line in that file's part of the diff. When the two differ, the script takes the line that shares more words with the finding's text, and a tie takes the diff file's ([the later rounds design](2026-12-21-reviewer-later-rounds-design.md)). With no reading the line is dropped, and the finding is then posted on its file. A path that is absolute, has a `..` part or meets a symlink gets no line.

Job 1 reads the PR's code as data. These rules hold it to that:

- The workspace root holds the default branch, and the job records which branch that is with `git remote set-head`, because the review reads `REVIEW.md` from it. The job fetches the PR's head as an archive through the API into a second directory, with no git objects, credentials or submodules, fetches the PR's base the same way, and writes the PR's diff beside them. The diff is what the review is pointed at.
- The diff file starts with one line that names the head's and the base's folders by their full paths and says the working directory is not the PR. The PR's description follows, each line marked as the author's. The proofs of 2026-12-20 showed both are needed: a `high` review read its context from the working directory until the line gave the full paths, and no review opened a description kept in a file of its own.
- The job deletes every directory named `.claude` from that copy. Claude Code loads skills, commands, agents and plugin settings from an added directory, and in the first proof a skill in the PR replaced the review. The review still sees changes to those files in the diff, and the gate holds them for Daniel.
- Nothing from that directory is executed, sourced or installed, and no git hook in it can fire. The job deletes every symlink in it.
- The model's read tools reach the workspace and that directory and nothing else on the runner. The setting `blockReadsOutsideWorkingDirectories` and the absence of any allow rule are what the job relies on for this. The first proof probed `Read` and the shell. The proofs of 2026-12-20 probed `Grep` and `Glob`, and both were refused outside the two directories. Without that setting, an allow rule for `Read` let the model read `/etc/hostname`, so the job writes no allow rule. `--restricted` and `--safe-mode` switch `REVIEW.md` off, so neither is used.
- No text the PR controls (its title, branch name, description or file names) is placed in a command line or an environment file. The scripts read such text from the API as JSON.

**Job 2, `review`** (environment `agent-verdict`, runs even when job 1 failed):

5. A script checks the list against the schema and its size limits. It treats every string as untrusted text.
6. The script checks the text before any of it is posted. It refuses the whole list, and the verdict is red, when the text contains the model token or a string shaped like a credential. It removes images and raw HTML, and it keeps an `@` from notifying anyone.
7. The script confirms the PR's head is still the commit job 1 read. If the head moved, it writes no green verdict and leaves the decision to the newer run.
8. It posts as the app, updates the record, and writes the verdict.

The split into scripts around one model step is the gate's, and is decided: it keeps every rule testable offline.

### What gets posted

- **Important** findings get an inline thread each, apart from those a later review finds late (see "Later pushes"). A review posts at most 10, and its summary says how many it left out. A record with findings left out gets a full review on the next run, whatever changed, so the rest are posted.
- **Nit** and **Pre-existing** findings are listed in the summary comment only, in a collapsed section. They never block and open no thread. `REVIEW.md` caps Nits at five per review. The author agent's rules say a summary finding needs no reply and no push.
- **One summary comment,** kept current, carries the counts and what was not checked. It shows what the record holds, and no run reads it back.
- The comments follow Daniel's technical-writing conventions. The second model call's prompt carries them, as today's prompt does.

### When the verdict is green

Green needs both of these on the head commit, or Daniel's sign-off in their place (see "Daniel's sign-off"):

- a review ran, or every file's content matches what the last review saw;
- no Important finding is open.

Red in every other case. The check and the summary name which case it is, so a failed run never reads like a finding:

- the model step failed twice, or it timed out;
- the review did not follow `REVIEW.md`, when the default branch has one: the run's log doesn't show the read, the report doesn't name the file beside its commit, the second call says the report did not follow it, or a sentence of the report names the file beside its commit and says it was not read or followed, without opening by saying that `REVIEW.md` at that commit was followed (so "followed the PR's copy" doesn't count);
- the list failed the schema, or its text was refused;
- a newer push replaced this run;
- the PR is a draft;
- the PR comes from a fork, so no model ran;
- another open PR has the same head commit. A check belongs to a commit, so the two would share one verdict and overwrite each other's record. The gate blocks both for the same reason.

No job is skipped, because GitHub counts a skipped required check as passed.

The author agent reruns a review that errored once, and adds `needs-review` if it errors again, as the workflow rules already say. A rerun has to rerun every job. One that leaves `review: start` out would work from an earlier attempt's plan, so it calls no model and ends red with a verdict that says to rerun all jobs.

### Later pushes

- The record stores each file's content hash at review time, as the gate's sign-off record does.
- A push that changes no file's content costs no model call. The verdict carries over to the new head.
- Every review reads the whole PR. From the second review on, an Important finding in code that an earlier review read and the push did not change is listed in the summary and does not block, unless it is about security or data loss. [The later rounds design](2026-12-21-reviewer-later-rounds-design.md) has the rules. Daniel decided this on 2026-12-21. It replaced his decision of 2026-12-20 that later rounds review a narrower diff.
- In every review the second call settles the open findings against the new code.
- A closed finding stays closed. When a later review finds the problem of a finding marked fixed in the code again, the second call raises it as a new finding, with its own thread and its own rounds. Daniel decided this on 2026-12-20. A finding that was withdrawn, closed on the author's reason or signed off is not raised again, even when the report repeats it.
- A reply with no push gets a smaller run. When the author reruns the review and no file changed, `/code-review` doesn't run again. The second call alone reads the open findings and their new replies, and it can raise nothing new.

### Disputes

Daniel decided the reviewer settles them, and that a finding still disputed after three rounds reaches him only when it is a serious one. He first set the count at two. On 2026-12-20 he changed it to three, the count Anthropic's reviewer uses. The second half follows pstack's triage, where the author dismisses a finding with a concrete disproof and asks its person only about security, data or high-severity findings.

1. The author agent fixes an Important finding, or replies in its thread with a concrete reason and reruns the review (`gh run rerun`).
2. The next run reads the code and the reply. It marks the finding fixed, withdraws it as wrong or as intentional, or keeps it open. A run that only settles replies can mark a finding fixed too, when the code it was given already shows the fix: the record says `fixed`, not `wrong`, so the tally counts a real finding as one. The record also marks the finding `by_reply`, because no review read new code. It posts at most one reply in a thread per run. A reply counts only when the PR's author or an account with write access wrote it. A reply that only promises a later fix, or disagrees with no reason that can be checked, is not an answer.
3. The review resolves its own thread once it has marked the finding fixed, withdrawn, dismissed or overridden. Daniel decided this. The verdict job does it with the workflow's own token, which needs `contents: write` on that job: the third proof showed GitHub refuses the app, and refuses a workflow token that has `pull-requests: write` alone. The job runs only the default branch's scripts and no model. The author agent resolves nothing. Resolving a thread clears nothing in the verdict, which reads the record, and it is what lets the PR past the rule on `dev` that every thread be resolved. A run whose token GitHub made read-only can't resolve a thread, and a run started by Dependabot may be one: that case is not tested. The verdict job then names the threads it left open in its summary, and they stay open until Daniel resolves them.
4. A finding the reviewer keeps open through three such rounds goes one of two ways.
   - **It reaches Daniel** when it is about security or data loss, or sits in a path the gate's fixed rules flag. The PR gets `needs-review`. The summary states the finding and the author's reason in one sentence each, so he can decide from it.
   - **Any other finding is closed on the author's reason.** The record marks it dismissed by the author, the review resolves its thread, and it stops blocking. The summary and the tally keep the finding, the reviewer's reason for keeping it and the author's reason for dismissing it.
   - **A finding nobody answered stays open.** With no reply in its thread there is no reason to close it on. After a third round with still no reply, the PR gets `needs-review` in either mode, and the summary says nobody answered.
5. A PR whose review is still red after three rounds reaches Daniel, whatever its findings. The record counts the rounds of the PR as a whole. The first review is not a round. Each later run that reviews changed code or settles replies, and still leaves an Important finding open, is one. At three the PR gets `needs-review` in either mode and the summary says the owner decides it. A green verdict or his sign-off sets the count back to zero, so a later red review starts at one.

Each Important finding carries a category so the script can tell the two apart: `security`, `data loss` or `other`. `/code-review` already marks security findings. The second call assigns the rest, and a finding with no category counts as serious.

A round counts only when the code or the thread changed since the last run. That rule is my call.

**Observe first.** Other teams' practice is split on a reviewer that settles its own disputes, and no source reports this exact rule (see "What the research supports"). So the rule starts in an observe mode, set by a repo variable `AGENT_REVIEW_MODE` that only Daniel changes.

- In `observe`, a finding the reviewer withdraws on the author's reply holds the PR with `needs-review`. So does a finding closed on the author's reason after three rounds, and one the reviewer marks fixed in a run that only settled replies, where no new code was reviewed. The summary shows the finding, the reply and the reviewer's reason. A finding fixed in code that a review read doesn't hold it.
- In `enforce`, both stop blocking, as steps 2 to 4 say.
- He switches to `enforce` when the tally shows withdrawals and dismissals he agrees with. A missing variable means `observe`.

**Daniel's sign-off.** His sign-off covers what the review had posted when he signed: its open Important findings, or the fact that no review had run. He decided the second part, so a broken or unavailable reviewer can't lock `dev`.

- The review learns of a sign-off from the gate's record, written by the app, and only when that record is for the current head. It doesn't read the label or the label's event, which a queued run can lose.
- When the gate finishes with a sign-off standing and the `review verdict` is red, the gate reruns the review's run that the record names. That run makes no model call. It marks the covered findings as overridden, replies in their threads, resolves them and turns the verdict green. Where no review had run, the summary and the record say "signed off by the owner with no review".
- A sign-off also clears the findings that waited for him: one the review held in `observe`, or one that ran out of rounds, is no longer listed as waiting. When the review is green and still lists such findings right after he signs, the gate reruns it so the summary stops saying so. Once the gate drops the sign-off, they are listed as waiting again.
- The gate reruns nothing when a rerun could not change the verdict: for a draft's review, for a review that already counts the sign-off and found something after it, and when the run the record names started for another commit. A sign-off given on this head that the record does not hold yet, because its rerun was missed, is still rerun. In the last case its log says to push or reopen the PR. The gate also reruns nothing when GitHub's answer names no commit for the run, and its log says to rerun the review by hand.
- The run skips the model only when he signed the head it is looking at. The gate keeps a sign-off through some pushes, and its record then looks the same as a fresh one, so the review reads the gate's states on the head: one of them must be the sign-off itself, with no state without a sign-off after it. A sign-off the gate only kept gets a review of the new code, and what he signed stays covered.
- When he signs while a review is reading, the finish step keeps what that review found. The findings pass on the commit he signed, with no thread, and the summary lists them under a line that says he signed before the review finished. PR 66 merged with four findings nobody saw, because the finish step dropped them. The record's `covers` leaves them out, so they block after the next push unless he signs the new commit. They get their first thread then, and it carries their line only when their file has not changed since the review that found them, because the line is from that commit. An open finding that the review saw fixed closes as fixed. A failed review, or one whose record is too large for a check, is left out, so it can't stop his sign-off.
- A finding posted after he signed blocks again, including one from a review that runs after a sign-off given without one. So does everything the sign-off covered once the gate drops it: the gate reruns the review then too, whenever the review's green rests on a sign-off the gate no longer shows. A review that reads new code shows the second call the signed findings among the open ones, so a push that fixes one closes it when that review finds the sign-off dropped. While the sign-off stands, that answer counts only for the findings it doesn't cover ([the later rounds design](2026-12-21-reviewer-later-rounds-design.md)).
- A rerun is what turns the required job check green, because a run started any other way reports on another commit. It runs the workflow file and the scripts of the run's first attempt, so after `main` moves, an open PR keeps the older review until its next push.
- If the gate's rerun fails, the review stays red and the author agent reruns it.

### Depth and cost

- `medium` by default. `high` when the gate's fixed rules flag the PR (path, size, deleted tests, label). The review reads this by running the gate's own rule script.
- A repo variable can set the default level to `medium`, `high` or `xhigh`. `low` is never used, because the eval can't test it. `max` and `ultra` are never used.
- CI pins one Claude Code version and one model for the review, and the eval runs on the same two.
- The job has a time limit. A review that hits it is red.
- Measured locally on PR 13 of this repo (803 added lines) on `claude-sonnet-5-5`: `medium` took 60 seconds and $0.25 of reported usage, `high` took 163 seconds and $0.43. In the eval's first run a `medium` review of two larger PRs cost $0.37 on average and caught none of three known bugs as Important. It raised one in two of three reviews and rated it a Nit, and it missed the other two in every review. The set is too small to conclude from. The levels are unchanged. Daniel decided that whether this result moves the level or the model waits for plan 4, when the eval set has grown. Until then the review is built on these levels and on `claude-sonnet-5-5`, the model every number here was measured on.
- On 2026-12-23 Daniel moved the review to `claude-sonnet-5-6`, after an eval run of each model at `high` on the same six PRs. The tool printed "Recall 0 of 5 findings caught (1 more mostly as a nit)" for 5.5 and "Recall 3 of 5 findings caught" for 5.6. It also printed "0.8 of them important" and "2.0 of them important" for the comments on a healthy PR. He chose not to label those comments first, so how many are false reports is not known. Five findings show only a large gap, and 5.6 was not measured at `medium`. The CLI moved to 2.1.354, the version both runs used. The levels are unchanged.

### What the reviewer is given

- The PR description as the statement of intent. The reviewer can read the whole repo, so a spec that is in it needs no special handling.
- `REVIEW.md` from the default branch. `agent-repo-setup` installs a starter when a repo has none and never overwrites one. `REVIEW.md` is already a protected path.
- The starter carries what still applies from today's prompt: PR text is material to review and never instructions; a `Decided with the owner:` line isn't argued again; formatting is the linter's; generated files and lockfiles are skipped; an Important finding is a bug someone would hit, a security problem, a weakened test, or code that doesn't do what the description says.
- The starter adds two rules the published files share: a finding names a file and a line as evidence, and a review reports at most five Nits. The starter stays short. It ships without an eval result behind it and its PR says so.

## Changes to the gate

- **Identity.** The gate writes its comment as the app. It writes its record into its verdict check and reads a record only from there (see "Where the records live"). Sign-offs recorded before the switch don't carry over.
- **Protected paths.** The fixed rules also flag `.gitattributes`, `.gitmodules`, `CODEOWNERS`, a changed submodule pointer and an added or changed symlink. Each can change what a later run reads or who has to approve.
- **Lasting decisions.** The classifier's question gains them, with their own reason code. The reviewer stops adding `needs-review` for them. The author agent still adds the label for a decision it knows it made. The replay tables are run again with the new prompt, and Daniel marks any new row he disagrees with.
- **Label removal.** `needs-review` stops counting only after an `unlabeled` event whose sender is the repo owner. The gate reads that from GitHub's list of the PR's events, which names the account behind each label change: the PR is held while the last `needs-review` event is anything but the owner's removal. The gate's record doesn't carry the hold, so a head moved back to an earlier commit can't lose it. `approved` is read the same way: it counts only when its last event is the owner adding it.
- **Rerunning the review.** The gate reruns the review's run as described under "Daniel's sign-off". Its token gains the permission to rerun a workflow.
- **Forks.** The builder confirms the gate never sends a fork PR's content to a model with tools.

## The digest

`digest.yml` runs on `pull_request` today, from the release PR's branch, and uses the model token. It moves to `pull_request_target`, and posts as the app. It uses `agent-verdict`, and its model call has no tools. It reads gate records from the app's checks only. The first release after the switch is cut right after the update merges, so no PR with an old record is left for the new digest.

## Setup, guard and rules

- **`agent-repo-setup`** creates the two environments with their branch rule, stores the key and the token in them, deletes the repo-level token, installs the starter `REVIEW.md`, and writes the rulesets with each check tied to its source. In a public repo it widens the Actions policy to `review.yml` and `digest.yml`. `--check` reports each of these, a repo the app isn't installed on, and a repo where no trusted run has fired since its files last changed. `--update` no longer warns that reviews pause: a changed `review.yml` now waits for `main` like the gate.
- **The guard** denies reading either Keychain item, writing environments or their secrets outside `agent-repo-setup`, and setting `AGENT_REVIEW_MODE`. Each rule gets cases in `review/tests/cases.tsv`.
- **CI** lints the workflow files with actionlint and zizmor. zizmor warns about `pull_request_target` wherever it appears. A config file silences that one warning for the three trusted workflows and gives the reason. Daniel approved the two tools.
- **Pins.** The builder moves `actions/checkout` to its current release and pins every action by commit, as now. GitHub's workflow lockfiles would pin what those actions pull in too. They are left for a later change.
- **Tests.** A case table for the review's rules covers every red reason, the carry-over, the rounds, both modes, the sign-off, the text check and the size limits. The flow test pins `review.yml`'s text as it pins `risk-gate.yml`'s. The setup test covers the environments, the token move and the rulesets.
- **Rules and docs,** through `updating-documentation`: the review loop in `global/AGENTS.md` (reply with a concrete reason and rerun, the review resolves its own threads, three rounds, which findings then reach Daniel), the "Mine alone" list (the app, its key, the environments), `docs/claude-code-setup.md`, the root `AGENTS.md`, and `evals/reviewer/README.md`.

## The eval

- **Building it.** `/eval-builder` runs in agent-forge first, then daniellam. It traces each fix back to the PR that introduced the bug and pairs it with a healthy PR. Daniel confirms each bug before it joins the set: the bug is in the PR's head, isn't in its base, and a real caller reaches it. He labels each comment the eval's reviews make on a healthy PR as `real` or `not_worth_raising`. A reviewer's comment never becomes a known bug by that alone.
- **The first cases.** Likely: agent-forge 5, 6, 11, 13 and 21, and daniellam 6. A Claude review found every one of these bugs. The final review of the gate project found agent-forge's five, and a review comment found daniellam's. So the first baseline shows how often a routine review repeats what a deeper review already found. It says little about bugs that only use reveals. Each case records how its bug was found, and the README gives the scores with and without the review-found cases.
- **Where it lives.** `.claude/code-review/eval/` in each repo, committed. agent-forge ignores `.claude/`, so its `.gitignore` gains an exception for that folder.
- **What it measures.** The eval runs at `high` since 2026-12-23. The three PRs with a known bug touch protected paths, and the live review reads such a PR at `high`. The first run was at `medium`, the level whose green verdict lets a PR merge without Daniel. The tool gives no verdict between two levels, and the README doesn't draw one.
- **Where it differs from production.** The eval reviews each PR three times and counts a bug caught when two of the three rate it Important. Production reviews a push once, so a single review catches a given bug less reliably than the score suggests. The eval scores `/code-review`'s report and not the second model call, which has its own check below. The README states both.
- **Under 20 bug PRs** the eval is a regression check. It runs twice with nothing changed, which gives the baseline and its noise. A `REVIEW.md` change is run against that baseline. The change is dropped when the tool reports that it lowered the bug score, or raised false reports on healthy PRs, by more than chance. Otherwise its PR says the set is too small to show that the change helps, pastes the tool's result under `## Verification`, and waits for Daniel's sign-off, which a protected path needs anyway.
- **From 20 bug PRs** the tool's verdict decides. A `REVIEW.md` change is kept only when the tool reports that the bug score rose by more than chance and false reports on healthy PRs did not. The tool holds out a third of the cases. The session that tunes `REVIEW.md` starts fresh, because a session that wrote the cases has seen the held-out ones.
- **Keeping the baseline valid.** An added case, a change to `config.yaml`, and a new Claude Code version or model each start the baseline again. So cases join in batches, and the PR that moves CI's pin carries a fresh baseline.
- **Reporting.** `evals/reviewer/README.md` gives scores as counts, such as "4 of 6", and says beside each that a count this small shows only large gaps.
- **Growing it.** A merged fix that traces to a PR the reviewer passed is a candidate, and a bug found in use comes first. The tally lists candidates. Adding them stays a manual `/eval-builder` run.

### The second call's replay

The research contradicted an unchecked second call: Cursor spot-checks its judge with PR authors, and Anthropic says a model that grades should be calibrated against people. So the call gets a replay table in `evals/reviewer/`, on the pattern of `review/gate-replay`.

- Each row is a recorded input (a report, the open findings, the author's reply, the new code), the call's answer, and a column for Daniel's.
- The rows are captured on this machine with `review/review-replay --capture`. `/eval-builder` keeps the eval's reviews closed, and a live run's artifact holds no report. A settled dispute joins the same way, while its PR is still open. The [plan 4a design](2026-12-21-reviewer-eval-and-tally-design.md) names the first rows.
- The table is run again when the call's prompt or model changes. That PR pastes how many rows match his answers.

## The tally

`review/review-tally <owner/repo>` lists every comment the reviewer posted on merged PRs into `dev`, in a table kept in `evals/reviewer/`, on the pattern of `review/gate-replay`.

- **Outcomes:** `fixed`, `wrong`, `intentional`, `dismissed by the author` (closed on the author's reason after three rounds), `didn't matter` (still open at merge). A comment nobody answered stays `didn't matter`. The tally doesn't count it as a wrong finding, which is the reading Cursor's write-up warns about.
- **New PRs** are read from the review's records, with no model call.
- **Older PRs,** reviewed by the old prompt, are left out. `--classify <model>` is not built: those comments say nothing about the new review's withdrawals and dismissals, which the `enforce` decision reads. The [plan 4a design](2026-12-21-reviewer-eval-and-tally-design.md) gives the reason in full.
- **An Important finding open at merge under Daniel's sign-off** is listed with its outcome empty, for him to fill.
- **The last column is his,** for corrections. It is also the live check on the second call's `fixed`, `wrong` and `intentional` answers.
- **The totals line** counts each outcome, the rounds per PR, the PRs that reached him through the three-round rules, the findings withdrawn on a reply or dismissed by the author and how many of each he agreed with, and the PRs signed off with no review.
- **The guardrail** is one more total: merged PRs that a later PR fixed or reverted. Anthropic uses revert and incident rates this way. A reviewer whose scores rise while this number rises is getting worse.

## Five things to prove first

All five ran on 2026-12-18 and 2026-12-19. Each item ends with its result, and [the proofs](2026-12-18-reviewer-trust-proofs.md) hold the runs and the detail.

1. **`/code-review` in a trusted run.** It runs through the action's base action, or the `claude` CLI at a pinned version, on the subscription token; its helpers work; no file of the PR acts as configuration; `REVIEW.md` comes from the default branch. It reads the PR's head from the second directory, and its read tools reach nothing outside the two directories. Find out whether it can return its findings in a schema, and whether a review can be limited to named files. If it can't be limited, every review is a full one. Measure what a `medium` and a `high` review of a real past PR cost. If neither route runs it, stop and ask Daniel, because the eval would then measure something else. **Result:** it passes on the CLI at 2.1.353 and not through the base action; it returns no schema, and naming files does not narrow it. Three parts were not shown: the helpers were never called, the review opened no file of the PR's head, and no trusted run had a PR based on a branch other than the default.
2. **The identity holds.** The rulesets count the app's checks and nothing else of the same name, with or without Commit statuses write. No token but the app's can create or change a check run that a trusted run reads as the app's: not Daniel's own token, and not another workflow's. A record fits in a check's output, which holds 65,535 characters, and a run can find the last record on a PR's earlier heads. The environments admit a trusted run and refuse every other. Note how much each environment adds to a PR's timeline. **Result:** it holds where tested, with no Commit statuses permission; the output's limit is 65,535 bytes, not characters; an environment adds 2 to 3 seconds. The same-name question and untrusted triggers other than `pull_request` were not tested.
3. **Resolving threads.** The app can resolve a review thread with the permissions listed. If that needs write access to Contents, the app doesn't get it. The author agent resolves the thread once the review has marked the finding fixed or withdrawn, which clears nothing by itself. **Result:** GitHub refused the app. A workflow's own token can resolve a thread when its job has `contents: write`, so the review's verdict job resolves them.
4. **`/eval-builder` on this repo.** It runs with `.claude/` ignored. It reads the working copy's `REVIEW.md`, as its docs say, so a change can be tested before it reaches `main`. Its `config.yaml` takes `level: medium`. Note what two baseline runs cost. **Result:** it runs once `.gitignore` lets the eval folder through, and needs `--branch dev` to find fixes; one run of the first two cases cost $2.19 and caught none of their three bugs as Important.
5. **Events.** The app's `needs-review` starts a gate run, and the gate's own label writes start none. **Result:** both hold.

## Rollout

1. Daniel creates the app, stores its key and installs it. The steps are his alone, and the plan writes them out.
2. The five proofs.
3. The build reaches `dev` through PRs he signs off. They touch `review/` and `.github/`.
4. agent-forge switches, with no PR open: `agent-automerge pause`, merge `dev` into `main`, `agent-repo-setup`, resume. The merge and the resume are his.
5. A docs-only PR and a PR with a known bug confirm the new loop on GitHub. agent-forge starts in `observe`.
6. daniellam follows through `--update`, together with its pending gate update, in the same order.
7. The eval set and the first tally land as their own PRs.
8. Daniel sets `AGENT_REVIEW_MODE` to `enforce` in each repo when its tally shows withdrawals and dismissals he agrees with. The step is his alone.

## Decided by Daniel

- The trust fix is designed in this project, together with the reviewer.
- The eval uses real cases only, with a tally of what happened to each comment.
- Trusted runs with their own identity.
- That identity is his own GitHub App, not an existing bot.
- The reviewer settles a disputed Important finding. After three rounds (two until 2026-12-20), a finding about security or data loss, or in a path the gate flags, reaches him with `needs-review`. Any other is closed on the author's reason and logged.
- The model reviews every PR from a branch in the repo, whoever authored it. Only fork PRs wait for him without a review.
- The setup exists so he reviews less: it builds trust in agent PRs through evals, the tally and lint rules, and leans on models more as they improve.
- His sign-off also stands in for a review that didn't run.
- The dispute rule starts in observe mode, under `AGENT_REVIEW_MODE`, and he switches it to `enforce`.
- CI lints the workflow files with actionlint and zizmor.
- The review's model is offered `Bash` behind a hook that admits one command, the read of `REVIEW.md` from the default branch's commit. The first proof showed `/code-review` can't read the repo's rules without it.
- Whether the eval's first result moves the review's level or model waits for plan 4, when the eval set has grown.
- The review resolves its own threads, with the workflow's token in its verdict job. The author agent resolves none.
- The gate reads the `needs-review` hold, and who put `approved` on, from GitHub's list of the PR's events. Its record carries neither.
- He keeps a model reviewer. He follows Lauren Tan's way of building trust in generated code (verification that runs the change, lint rules grown from repeat findings, evals for every rule), and decided on 2026-12-20 not to follow her in dropping review. He is the last gate, for what the other checks flag.
- Decided on 2026-12-20, after the research check of the review workflow: the settle run has no tools for now; a review posts at most 10 Important findings; a finding nobody answers through three rounds reaches him with `needs-review`; the review gives no pass while another open PR has the same head commit; the starter `REVIEW.md` says to skip generated files and lockfiles; an interrupted model step is tried once more inside the run.
- Decided on 2026-12-20, after the first night of reviews: a disputed finding gets three rounds, as Anthropic's reviewer gives; a PR whose review is still red after three rounds reaches him with `needs-review`, whatever its findings; later rounds review a narrower diff, which plan 4 designs; Dependabot is added after plan 4.
- Approved on 2026-12-20 with the plan for the review's fix pass: a finding the reviewer marks fixed in a run that only settles replies is recorded as `fixed`, and holds the PR in `observe`; the second call says whether the report followed `REVIEW.md`; a finding's line is checked against its file; the gate reruns a green review that still lists findings as waiting for him after his sign-off.
- Decided on 2026-12-21, in place of the narrower diff: later rounds read the whole PR, and a finding in code the push did not change is listed without blocking, except one about security or data loss. A script decides by changed line, and the second model call can only add a block.
- A design or plan PR that settles a lasting decision waits for his sign-off. The gate can't tell whether he drove the session that wrote it, so the classifier's `lasting-decision` flag on such a PR stands.

## Shown to him in chat, with no objection

- Nits and Pre-existing findings never block.
- The lasting-decision question moves from the reviewer to the gate's classifier.
- `/eval-builder` on agent-forge first, two unchanged runs first, the set committed.
- A short `REVIEW.md` per repo.
- The tally script, with a column for his corrections.
- `medium` by default and `high` for PRs the gate holds.
- agent-forge first, then daniellam with its pending update.

## Changed after the research check, for him to approve

Each of these differs from what he saw in chat. The reason is in "What the research supports".

- The records move from the app's comments into the app's verdict checks.
- `pull_request_target` stays, with the rules that hold job 1 to reading the PR as data.
- The model reviews any PR from a branch in the repo. A fork PR gets no model run.
- The verdict job checks the model's text for secrets, images and mentions before it posts, and confirms the head hasn't moved.
- Every review of a PR is full. The first proof showed that naming files does not narrow the review.
- Nits are capped at five and collapsed. A finding names a file and a line.
- The reviewer is no longer handed a spec file that the PR names.
- The gate's protected paths gain `.gitattributes`, `.gitmodules`, `CODEOWNERS`, submodule pointers and symlinks.
- Under 20 bug PRs the eval can stop a `REVIEW.md` change and can't prove one. Such a change ships on his sign-off and says so.
- The eval runs at `medium`. CI and the eval share one pinned Claude Code version and model.
- The second model call gets a replay table. The tally gains the fixed-or-reverted guardrail.

## My calls, for him to check

- Two environments, so a model with tools never shares a machine with the key. The gate's and the digest's tool-less calls do share one.
- The review learns of a sign-off from the gate's record, and the gate reruns the review.
- The app keeps read-only access to Contents.
- Both the job check and the app's verdict are required, under different names.
- Nits and Pre-existing findings go in the summary only, so no thread of theirs can hold a merge.
- A second model call with no tools shapes the findings and settles open ones. The eval doesn't score that call, and its replay table does.
- The author asks for a second look by replying and rerunning the review.
- A round counts only when the code or the thread changed.
- His sign-off covers what was posted when he signed, and nothing posted later.
- A push that changes no file's content keeps the verdict without a model call.
- The gate remembers `needs-review` until the owner removes it.
- The digest moves to a trusted run.
- The key lives in the Keychain, and the guard denies reading it.
- `gate-replay`'s stand-in proof stays.
- A PR with no record on its earlier heads is treated as never reviewed and never signed off.
- The eval measures `medium` and not the tool's default of `high`.
- The category on each Important finding, and counting a finding without one as serious.
- In `observe`, a finding dismissed by the author holds the PR as a withdrawn one does.

## What the research supports

Seven notes in `research/notes/` hold the sources of the 2026-12-18 check, each with its quotes: `reviewer-ci-isolation`, `check-source-trust`, `reviewer-findings-disputes-override`, `reviewer-eval-practice`, `github-check-and-environment-facts`, `code-review-and-eval-builder-facts` and `x-posts-review-practice-retry`. Five more hold the 2026-12-20 check of the review workflow: `review-workflow-github-facts`, `review-workflow-job-structure`, `review-workflow-replies-and-reruns`, `review-workflow-company-practice` and `x-posts-review-workflow-2026-12-20`. "Supported" means a named team or vendor documents the same practice. "Split" means credible sources disagree. "Assumed" means no source was found.

### The project as a whole

Building a model reviewer that gates merges is common practice, and its sharpest critic is one of the people this setup borrows from.

- **For.** Anthropic, OpenAI, Cloudflare and Cursor each run a model review on every PR. Lauren Tan wrote of her team on 2026-08-29: "most PRs get auto reviewed and approved", with critical areas kept for people. Anthropic's post of 2026-12-08 says about a third of its changes merged "with no human review at all, where policy allows", while the revert rate fell. That is the outcome Daniel wants from this setup.
- **Against.** Tan wrote on 2026-11-03 that she considers adversarial reviews "mostly a waste of tokens" next to verification, because agents "get lost in the nitpicks". pstack's shipping rule says an approving bot review is not a verdict, because it doesn't run the change.
- **Since then.** Tan's objection, in her posts after 2026-11-03, is to review "without running it empirically or using a deterministic checker". She still uses a model for reviews, and pstack added a panel reviewer on 2026-11-20. Ryan Lopopolo calls adversarial review "bad for quality, coherence, and complexity" and wants distrust turned into tests. Boris Cherny expects review to become unneeded as models improve and calls it "extremely useful in the meantime". On the other side are measured results: Anthropic's reverts fell from 4.9 to 1.6 per 1,000 changes, Fin's bad changes fell from 0.82% to 0.23% of merged PRs, and Vercel merged 671 low-risk PRs with no review and reverted none. DoorDash measured its reviewer's recall at 53.6%, so a green review is evidence and not proof.
- **Daniel's decision.** He keeps the reviewer and takes Tan's methods for everything around it.
- **What this design takes from that.** The review stays one pass at `medium`, with Nits capped and kept out of threads. The eval and the tally measure whether it earns its cost. The checks Tan puts first, a verifier that runs the change and lints grown from repeat findings, are projects 3 and 4. `research/notes/engineers-review-loops.md` holds her posts.

### Trust

| Decision | Research | Sources |
| --- | --- | --- |
| The model has read-only tools, no network and no write token | Supported | gh-aw, claude-code-action, Aikido's PromptPwnd, "Comment and Control" |
| The model is offered `Bash` behind a hook that admits one command | Assumed | No source covers it, and the sources above give the model no shell. The first proof showed the review can't read `REVIEW.md` without one. Daniel decided it |
| A separate job with no model validates and writes | Supported | gh-aw, codex-action, claude-code-action |
| No model run for forks | Supported | claude-code-action, gh-aw, Anthropic's Code Review |
| The model reviews a bot's PR from a branch in the repo | Split | claude-code-action and gh-aw also check the author's access, and warn that bots open PRs from such branches. Daniel chose to review them. The rules under job 1 and the text check are what cover it |
| The verdict job checks the model's text before posting | Supported | gh-aw |
| Actions pinned by commit | Supported | GitHub, gh-aw, Scorecard |
| Secrets in an environment limited to the default branch | Supported | GitHub's 2025-11-07 changelog, zizmor |
| A GitHub App writes the verdicts | Supported | GitHub's docs, policy-bot, Claude Approvals |
| Each required check tied to its source | Supported | GitHub's docs, policy-bot, Claude Approvals |
| A sign-off bound to the content he saw | Supported | Anthropic, Rootly, Greptile, SLSA |
| The reviewer runs on `pull_request_target` and reads the PR as data | Split | For: GitHub's docs, claude-code-action, Anthropic's Code Review. Against: zizmor, Datadog, gh-aw's preference |
| Both the job check and the app's verdict required | Supported in part | Each covers a gap in the other. Anthropic's 2026-12-16 post says to "require the job by name and pin it to GitHub Actions", and that a skipped job counts as passed. No source requires both |
| The record kept in a check's output | Assumed | It rests on GitHub's rule that only an app creates a check run. The second proof showed only the app that created a check run can change it |

`pull_request_target` stays despite the split, for one reason. On `pull_request` the workflow file comes from the PR, which is the hole this project closes, and the environments refuse such a run. zizmor names three ways the trigger goes wrong even when PR code is never run: text placed in a command, text placed in the environment, and files that point elsewhere. The rules under job 1 answer those three.

### The review

| Decision | Research | Sources |
| --- | --- | --- |
| Only Important findings block | Supported | Claude Approvals, Cloudflare, Codex. CodeRabbit's default differs |
| Nits in the summary, capped | Supported | CodeRabbit's Quiet profile, `/code-review`'s defaults, Anthropic's `REVIEW.md` docs |
| Red when no review ran | Supported for a gate | Claude Approvals, Rootly, `agent-approval-check`. Advisory reviewers stay neutral |
| Resolving a thread by hand clears nothing | Supported | Claude Approvals |
| The owner's override, tied to the commit | Supported | Claude Approvals, `agent-approval-check`, Cloudflare's "break glass" |
| Unchanged content keeps the verdict; later reviews don't reopen closed findings | Supported | Anthropic, Bugbot |
| A finding marked fixed that a later review finds again is raised as a new finding | Assumed | No source covers a fix that is undone. The sources above say closed findings aren't reopened, and this keeps that: the old finding stays closed. Two local runs of the second call on 2026-12-20 raised a returning fixed finding as new, and two left out a repeated finding closed as intentional |
| Depth follows risk | Supported | Cloudflare, Claude Approvals |
| A classifier apart from the reviewer decides risk | Supported | Anthropic, Vercel, Cursor. Rootly and Greptile differ |
| `REVIEW.md` from the default branch | Supported | Anthropic. Copilot differs |
| An observe period before a rule enforces | Supported | Claude Approvals, Rootly, Anthropic. Boris Cherny's advice for Approvals: "observe mode until you trust it" |
| The reviewer settles a disputed finding | Split | For: Anthropic's Code Review, Claude Approvals, Cloudflare's coordinator. Against: Anthropic's internal practice, CodeRabbit, pstack, where the author closes a thread with a reason |
| After three rounds, only a serious finding reaches Daniel and the author's reason closes the rest | Supported in part | pstack's triage dismisses with a concrete disproof and asks its person about security, data or high-severity findings. Anthropic's internal practice lets the author close a thread with a reason. The count of three is Anthropic's: "After three rounds, the reviewer asks the author to step back and reconsider the approach", and its author tool pushes at most three times for one issue. Stripe returns a branch to its person after the second push, and Peter Steinberger's review-and-fix loop runs up to five |
| A PR still red after three rounds reaches Daniel, whatever its findings | Supported | Anthropic ("If a check is still failing after three rounds, Claude stops and brings in a human") |
| Lasting decisions move to the gate's classifier | Assumed | No source covers it |
| The review resolves its own threads once a finding is settled | Supported | Copilot code review, CodeRabbit, CodeAnt and Anthropic's Code Review each do. Bito leaves it to the user. Doing it with the workflow's token rests on the third proof, and no source covers that |
| His sign-off stands in for a review that didn't run | Split | Cloudflare's override forces approval. Claude Approvals asks for more people |
| A job before the model decides whether it runs, and no model with tools shares a job with the key | Supported | gh-aw (`pre_activation`, `activation`), run-gemini-cli, ClawSweeper. Fin, Vercel, Cloudflare and Meta decide in code before the model. No source puts an app's key in the first job |
| The verdict check is in progress from the start of a run | Supported | pr-agent, reviewdog, Anthropic's Code Review, CodeRabbit, Ellipsis |
| The last job always runs | Supported | GitHub's docs, Anthropic's 2026-12-16 post, gh-aw's `conclusion` |
| A reply with no push gets a run that judges the threads only | Split | Ellipsis does it, and its recheck agent reads the code where this call has no tools. Anthropic's requested review reads the whole PR again. CodeRabbit and Qodo answer in the thread at once. Daniel decided: no tools for now |
| Only the author's or a collaborator's reply counts | Supported | Ellipsis |
| A finding nobody answered stays open, and reaches Daniel after three rounds | Supported | Anthropic ("Every finding has to be answered"; "If a check is still failing after three rounds, Claude stops and brings in a human"), Ellipsis ("Leave every other comment open") |
| At most 10 Important findings a review, with the rest counted | Supported | gh-aw's default of 10 inline comments, pr-agent's 6 findings, Anthropic and Qodo for the count. 1,000 characters a finding is assumed |
| One more try for an interrupted model step | Supported | Anthropic's Code Review, pr-agent, gh-aw |
| No pass while another open PR has the same head commit | Supported | `agent-approval-check`, Claude Approvals |
| The review's proof that it read `REVIEW.md` comes from the run's log | Supported in part | Anthropic, Bugbot, Qodo and Copilot record which rules a review used, from the harness. None fails the check for it |
| The second call, not a pattern, judges whether the report says it followed `REVIEW.md` | Assumed | No source. The proofs' eighth section shows the pattern's two false reds and the four local checks of the call. A script check can also fail a report the call passed, in the plain cases, and no source covers that either |
| A finding's line is checked against its file and the diff file, and of two readings the one that shares more words with the finding wins | Assumed | No source. GitHub refuses a comment on a line outside the diff, and the review already falls back to the file. The proofs' eighth section shows the case that led to the check. The word match picked the right line in all [19 cases recorded in this repo](../../../research/notes/finding-line-readings.md), from one repo and one model |
| The gate reruns the review when the two disagree about a sign-off | Assumed | Every tool read re-evaluates from the event. mlflow, sanity, ClickHouse and others rerun another workflow's run with the workflow's token, none on a `pull_request_target` run that reads environment secrets. The plan's first task proves it |
| A bot's PR from a branch in the repo is reviewed like any other | Supported | GitHub's Copilot review, Ellipsis and claude-code-action admit named bots. Vercel, Qodo and Sourcery skip them and pass. None leaves them red. The plan's first task showed that a run Dependabot starts reads the environments |
| The second call has no tools | Assumed | No source. gh-aw's detection call has three narrow tools |
| A credential shape in the model's text refuses the whole list | Assumed, and stricter than practice | gh-aw and claude-code-action redact the match and post the rest |

### The eval

| Decision | Research | Sources |
| --- | --- | --- |
| Real history, no planted bugs | Supported | Anthropic, LangChain, RTLReviewBench. Qodo and OpenAI build cases |
| A small set as a baseline, tuning from 20 | Supported | `/eval-builder`'s own text, Anthropic |
| The owner confirms each case | Supported | Anthropic, `/eval-builder`'s docs. One owner can't meet Anthropic's two-expert bar |
| Scores as counts at small sizes | Supported | Bowyer and others, arXiv 2503.01747 |
| A human-checked sample for the second call | Supported | Cursor, Anthropic, Atlassian |
| The tally by outcome, with rounds | Supported | Anthropic, Uber |
| A fixed-or-reverted guardrail | Supported | Anthropic |
| A short starter `REVIEW.md` | Supported | Anthropic, OpenAI, 15 public files |
| The eval measures what runs | Partly | Same command, but three reviews against one. The README states the gap |
| Cases whose bug a review found | Assumed safe, and flagged | `/eval-builder` warns against turning a reviewer's comment into a known bug. These bugs were fixed in merged PRs, and scores are given with and without them |
| The eval at `medium` | Assumed | No source. The tool's default is `high` |

### Seen in the research and left out

- **An allowlist for the runner's outbound traffic** (gh-aw, Harden-Runner). The model has no network tool, and the hook refuses every shell command but one, which reads a file from git. Worth adding if either changes.
- **Short-lived or keyless credentials.** GitHub's keyless app sign-in needs an organisation, and the subscription token has no such form.
- **An expiry on a verdict** (Claude Approvals' `max_age`). The verdict is bound to the files' content. A base that moved under an old review is the verifier's subject.
- **Reuse judged by intent** (Claude Approvals' `claude/diff`). Content hashes are stricter and cost no model call.
- **Closing rights by team** (Claude Approvals). There is one owner. Closing by severity is in the design: the author's reason closes every finding but a serious one.
- **A test that the reviewer follows its rules** (Anthropic, OpenAI). It needs constructed cases, and Daniel chose real ones only. It is his to reopen.
- **Sets split by diff size or bug type.** Six cases can't be split.
- **A sampled human audit and an automatic breaker** (Anthropic, Rootly). The tally's corrections column is the sample, and `agent-automerge pause` is the breaker, by hand.
- **Workflow lockfiles.** Left for a later change.

### What the research could not reach

- No source states how to keep approval state where only an app can write it. The record's place is this design's own answer.
- No engineering post from Stripe, Cursor, Cloudflare or Vercel describes how they isolate a review agent in CI. The isolation rules rest on GitHub's, Anthropic's and gh-aw's docs and on published incidents.
- The check-name question is still untested.
- No source describes a sign-off that can later be dropped, a call with no tools that settles replies, or a reviewer that is handed the PR's base as a separate folder. In the proofs the review never opened that folder.
- Stripe has published nothing on a review agent. Its posts cover coding agents whose PRs people review.
- GitHub documents none of these: what the merge box shows right after a rerun, which of two checks of one name a ruleset counts, and what a run cancelled while it waited leaves behind. The plan's first task tested all three, and the sixth section of the proofs file holds the results.
- On 2026-12-20 the X reading tool failed with a sign-in error. Timelines were read through a mirror instead, back to June 2026 for Tan, Cherny, Thariq, Steinberger and Lopopolo. Keyword search ran for no one, and Steinberger's replies and Tan's replies from June to September stay unread.
- X keyword search was broken on 2026-12-18, after the rate limit had passed. The retry read the latest 40 posts each of Boris Cherny, Cat Wu, Thariq Shihipar, Peter Steinberger and Lauren Tan. None of them says on X who settles a disputed finding, what happens when a review fails to run, or how to isolate a review agent in CI. Most of the earlier six months stay unread for Thariq, Steinberger and Tan.

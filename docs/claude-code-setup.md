# Claude Code setup: writing, reviewing and shipping code

How this user's Claude Code is set up, as of 2026-12-20. The setup moved into `~/agent-forge` on 2026-12-15. It covers how code gets written, how it gets reviewed, what CI checks, and the Agent PR workflow that gets changes into `dev` and `main`.

The files below are the source of truth. This document summarises them; if one disagrees with this file, the file wins. Paths starting `global/`, `settings/`, `review/` and `scripts/` are inside `~/agent-forge`.


| File                                     | Holds                                                                                             |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------- |
| `global/AGENTS.md`                       | Global rules for every harness: how to write code, package managers, git, commit format, writing  |
| `global/CLAUDE.md`                       | Imports `AGENTS.md`, and adds the Claude Code parts: how the writing skill loads and which skill library drives a session |
| `settings/claude.json`                   | The user's keys of `~/.claude/settings.json`: model, hooks, permissions, `autoMode` git rules     |
| `review/git-guard.sh`                    | Blocks commits and pushes to `main`, `master` and `dev`, unsafe merges, PRs into `main`, label changes, the sign-off command, resuming auto-merge, changes to the gate's repo variables, reads of the Keychain items, writes to environments, other writes through GitHub's API outside a short list, workflow switches, new SSH and GPG keys, hook skips, and `env -S` |
| `review/home-guard`, `review/home-guard.sb` | The wrapper that starts a session's commands in macOS's sandbox, and the list of what they can't write. See "What a command can't damage" below |
| `review/refs-guard`                      | The hook that git starts in Claude's sessions. It refuses to move or push `main`, `master` and `dev`, however the command was written. See "The git hook behind the guard" below |
| `review/settings-guard`                  | The hook that keeps a running session on its settings when the file loses the guard. See "When the settings lose the guard" below |
| `review/tests/`                          | The guard's test cases (`cases.tsv`) and the test runners for the guard, the git hook, the home guard, the settings, the gate, the review, the pause switch, setup and sign-off, which CI runs |
| `review/checks/`                         | The checks that CI runs on the repo's scripts, and the exceptions the user accepted (`exceptions.tsv`). See "The checks in `review/checks/`" below |
| `review/agent-repo-setup`                | Sets up a GitHub repo for the Agent PR workflow and keeps its gate files up to date               |
| `review/templates/agent-repo/`           | What the setup script installs: the review, risk-gate and digest workflows, the gate's and the review's scripts in `.github/agent-gate/`, the `risk-paths` file and a starter `REVIEW.md` |
| `review/signoff-agent-pr`, `review/touchid.swift` | The sign-off command and the Touch ID prompt it runs                                     |
| `skills/signoff-agent-pr/`               | The `/signoff-agent-pr` skill the user types to run the sign-off command                          |
| `review/agent-automerge`                 | Pauses and resumes auto-merge in every repo that runs the risk gate                               |
| `review/gate-replay`                     | Runs the gate's rules over a repo's merged PRs and prints a table. The tables are kept in `evals/gate/` |
| `~/.claude/git-repo-overrides`           | Repos that follow their own `CLAUDE.md` git rules instead of the Agent PR workflow. It holds paths on one machine, so it stays out of agent-forge |
| A repo's `CLAUDE.md` / `CLAUDE.local.md` | That project's own rules, which override the global ones where they say so                        |

Claude Code still reads from `~/.claude`. `scripts/link.sh` links `~/.claude/CLAUDE.md`, `bin/agent-repo-setup`, `bin/agent-automerge`, `templates/agent-repo`, `statusline-command.sh` and each skill folder to its file in `~/agent-forge`. It puts copies of `git-guard.sh`, `home-guard`, `home-guard.sb` and `refs-guard` into `~/.claude/hooks/`. No command of a session can write there, and the guard stays when something happens to the checkout. So a change to one of the four is live from the next session start on, and `link.sh` doesn't copy a file with uncommitted changes. `~/.claude/settings.json` is a regular file, because Claude Code and Orca rewrite it; `scripts/settings.sh push` merges the user's keys into it and leaves Orca's hooks alone. Of `env` it owns only `CLAUDE_CODE_SHELL_PREFIX` and the seven `GIT_CONFIG` variables that name the git hook. `settings/claude.json` has `$HOME/.claude` in their paths, which `push` replaces with the real folder and `pull` puts back. A key counts as changed outside agent-forge when the live file has neither the value of the last push nor the one in the repo. `push` then writes nothing and names the key, and `diff` shows it. When the repo's value is the right one, `push --force` settles that. When `~/.claude/.forge-settings-base.json`, the record of the last push, is missing, each key that differs from the repo's counts as changed. The first push on a machine, where the live file has no hook of agent-forge yet, still writes all of them. The agent-forge `README.md` covers linking, the session-start sync and how to set up another machine.


## Environment

- Model: `opus` at high effort. Commits and PRs carry no attribution (`attribution.commit` and `attribution.pr` are empty, and `includeGitInstructions` is off).
- Package managers: Bun for JS/TS, uv for backend Python, often conda for robotics. In an existing project, follow its lockfile. Before picking one for a new project or environment, ask the user, suggesting the default as the recommended option.
- `.env`, `.env.*` and `secrets/` are deny-listed for reads.
- `~/agent-forge` is live in every session, so its checkout stays on `dev` with a clean tree. `Edit(...)` deny rules in `settings/claude.json` cover `global/`, `review/`, `scripts/`, `settings/`, `skills/` and `vendor/` there, and one more covers `~/.claude/hooks/`. In Claude Code an Edit rule also applies to the Write and NotebookEdit tools, and it matches when a `~/.claude` link resolves into one of those folders. Change agent-forge from a worktree in `~/agent-forge/.claude/worktrees/`, through a PR.
- At session start, `scripts/sync.sh` fast-forwards that checkout to `origin/dev` when it is on `dev` with a clean tree and `git config forge.autosync` is `true`. When GitHub gives no answer or the new commits can't be brought in, it says why. It runs `scripts/link.sh` when the links, the copies or the settings are behind the checkout, also when somebody else pulled, and says what isn't live when that fails. This repair doesn't need a clean checkout on `dev`. It only needs `scripts/`, `settings/` and the committed versions of the four copied files to be as on `dev`. A copy in `~/.claude/hooks/` that was changed there is replaced, and `sync.sh` names it. A file that was in the way of a link is moved to `~/.claude/.forge-displaced/`, and `sync.sh` says where it is now. It copies `settings.json` to `~/Backups/claude-settings/` when it has changed, then runs `scripts/doctor.sh`. `doctor.sh` prints nothing when the setup is healthy and warns about a broken link, a copy that differs, a checkout off `dev`, uncommitted changes, settings that changed outside agent-forge or don't name the home guard, a home guard that doesn't work, a git hook that is off, or no full archive in `~/Backups/` from the last 14 days. `sync.sh` gives what there is to say to Claude and to me. When something needs me, Claude Code shows it as a failed hook.
- A second SessionStart hook, `scripts/lint-loop-due.sh`, prints one line in a session in agent-forge when the lint loop's routine is due: ten or more PRs merged into `dev` since the last round, or a last round more than 50 days old. When it can't find that out, the line says why. It waits at most 5 seconds for GitHub. See "The lint loop" below.

## Writing code

**Which library drives the session.** Superpowers is the default. The user switches to pstack by asking for it or typing a `/pstack:` command, and back the same way. The full switching rules are in the "Development loops" section of `global/CLAUDE.md`. In pstack mode, read pstack's Claude Code adapter (`docs/harness/claude-code.md` in the pstack plugin) once per session.

**The superpowers flow for a feature or fix:**

1. `superpowers:brainstorming` before any new work, to settle the design with the user.
2. `superpowers:writing-plans` turns the design into a plan of small tasks.
3. `superpowers:subagent-driven-development` runs the plan, one implementer subagent per task. This is the user's most-used execution path; `superpowers:executing-plans` is the inline alternative.
4. `superpowers:test-driven-development` inside each task: a failing test first, then the code.
5. `superpowers:systematic-debugging` for any bug or unexpected failure, before proposing a fix.
6. `superpowers:verification-before-completion`: run the checks and read their output before claiming anything works.
7. `updating-documentation`: list the docs the change made wrong, propose the edits, and wait for approval before writing them.
8. `superpowers:finishing-a-development-branch` to integrate the work, within the git rules below.

**Rules from "How to write code" in `global/AGENTS.md`:**

- Turn each task into a check first: a failing test, a command whose output proves it, or behaviour the user can observe. Done means that check passes.
- State your assumptions. When a request has more than one reasonable reading, name the readings. When a simpler approach exists than the one asked for, say so before building.
- Write the minimum code that solves the problem, with no unrequested features, options or abstractions.
- Every changed line traces back to the request. Match the existing style; leave nearby code as it is. Remove imports and helpers your own change made unused, and point out other dead code without deleting it.
- Robotics: keep handling for sensor dropouts, timeouts, NaN or stale data, joint and velocity limits, and e-stop paths. Say whether something was verified by unit test, in simulation or on real hardware. Ask before running anything that moves actuators or flashes firmware.

**Prose.** Code comments, docstrings, READMEs, commit messages and replies follow the `humanizer:humanizer` skill in embedded mode. Comments and docstrings on code you are writing are written as you go; edits to other docs go through `updating-documentation`.

**Frontend.** `design-taste-frontend` for building or restyling public pages, and `impeccable` for improving existing UI (its `adapt` and `audit` commands cover mobile).

## Reviewing code

- **Per task.** `subagent-driven-development` reviews each task after its implementer finishes: a spec-compliance review, then a code-quality review. The next task starts only after both are clean.
- **Before integrating.** `superpowers:requesting-code-review` dispatches a reviewer over the finished branch.
- **Taking feedback.** `superpowers:receiving-code-review`: check each comment against the code before acting on it, and push back with evidence when it is wrong.
- **Built-in commands.** `/code-review [level]` finds correctness bugs, and `/simplify` handles cleanups. Use the `max` or `ultra` levels only when the user asks, since they start many reviewer agents.

## CI

Each repo defines its own pipeline in `.github/workflows/`. In the user's repos, CI runs on every push and every pull request and runs the same commands a developer runs locally. In agent-forge it runs only on pull requests into `dev` and `main`, and not again after a merge, to save Actions minutes. Three examples:


| Kind of repo                      | CI steps                                                                                                                                                        |
| --------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Python with uv                    | `uv sync --locked`, `uv run ruff check`, `uv run ruff format --check`, `uv run pytest`                                                                          |
| Bun website (Astro on Cloudflare) | `bun install --frozen-lockfile`, `bun run check`, `bun run test`, Playwright e2e on Chromium and WebKit, then `bunx lhci autorun` for phone performance budgets |
| agent-forge (shell and JSON)      | `bash -n` on every script, `dash -n` on `review/refs-guard`, `perl -c` on the verifier's Perl file, `python3 -m py_compile` on the Python files, `shellcheck -S error`, `jq empty settings/claude.json vendor/lock.json`, the test runners in `review/tests/` (`run.sh`, `run-refs-guard.sh`, `run-home-guard.sh`, `run-settings.sh`, `run-gate.sh`, `run-gate-flow.sh`, `run-automerge.sh`, `run-setup.sh`, `run-setup-cases.sh`, `run-signoff.sh`, `run-review.sh`, `run-review-flow.sh`, `run-tally.sh`, `run-replay.sh`, `run-verify.sh`, `run-verify-post.sh`, `run-verify-flow.sh`, `run-verify-tally.sh`, `run-lint-loop-due.sh`, `run-failing-calls.sh`, `run-exceptions.py`), `run-verify-container.sh` and `run-guard-check.sh` in a job of their own because they need Docker, `run-home-guard.sh`, `run-settings.sh` and `run-refs-guard.sh` without the installation once more in a job on a Mac, `review/checks/failing-calls/check` split over several jobs and `review/checks/guard/check` (see below), a diff of the repo's own workflows and `.github/agent-gate/` against the templates, `actionlint` on `.github/workflows/`, and `zizmor` on that folder and `.github/dependabot.yml` |


What to do about CI:

1. Read the repo's workflow files and run the same commands locally before handing over a commit or pushing. A green local run of those commands is the bar for "done".
2. Use the locked install the workflow uses (`--locked`, `--frozen-lockfile`) so local results match CI.
3. Never skip git hooks (`--no-verify`, `commit -n`, `-c core.hooksPath=...`, a hook manager's switch such as `HUSKY=0`, or removing the hook's file). Some repos enforce branch rules or add required files through hooks.
4. If CI fails after a push, treat it as a bug: run `systematic-debugging` and fix the cause.

### The checks in `review/checks/`

Only agent-forge has these checks. Each looks for a mistake that its reviews kept finding. "The guard comparison" below describes the second one, `review/checks/guard/check`.

`review/checks/failing-calls/check` finds the scripts that take a failed call for an answer, such as a script that reads "no" when `jq` could not read the file. It runs the test runners in `review/tests/` and lets one call to `jq`, `gh`, `curl`, `git` or `ruby` fail at a time in each script that they start. Then it compares the script's result with a normal run.

| Command | What it does |
| --- | --- |
| `check` | Checks every script if a file that it looks at differs from `origin/dev`, and otherwise says that nothing has changed. It looks at `.github/agent-gate/`, `.github/verifier/`, `review/` and `ci.yml`, without the guard's own files. Changes that aren't committed count |
| `check --script <name>` | Checks one script, given without its folder: `check --script verify-pick`. Repeat the option for more |
| `check --all` | Checks every script, whatever has changed |
| `check --script <name> --update` | Checks the script and writes its new numbers into the two lists beside `check`. While something is red or a run hangs, it writes nothing |

In a Linux container with three processors, `check --script verify-pick` took about a minute and `check --all` about half an hour. On a busy Mac `check --all` takes much longer, and it leaves out `settings-guard`, whose tests run in a container there. For `check --script settings-guard --update`, start the check itself in a Linux container with a copy of the checkout, and bring the two lists back. `FAILING_CALLS_JOBS=2` limits it to two test runners at a time.

The exit status is 0 when nothing is red, 1 when something is, and 2 when the check itself failed. The other options are in `check --help`.

In CI the numbered `failing-calls` jobs run the test runners, each its share, and `failing-calls-result` judges what they found. The red messages stand at the top of its step "Judge the failed calls", and the line before the total names the red places.

#### When the check itself fails

After a 2 nothing was judged, and the message says what to look at or what to start again. Which jobs you re-run in CI depends on the job that failed:

- A numbered job ends with a 2 when a test runner stopped, when a call could not be made to fail, or when a line in `scripts.tsv`, `listed.tsv` or `exceptions.tsv` can't be read. It also does when the `runners` lines in `ci.yml` name a runner that `scripts.tsv` doesn't have, for example the old name of a renamed one. Its log names the runner, the script or the line. After a repair, push: that starts a new run. When the machine was the cause, re-running the failed jobs is enough.
- GitHub ends a numbered job that runs past its `timeout-minutes` in `ci.yml`, and such a job has no 2 and no message from the check. Re-run all jobs. If it happens again, move one of its runners to another numbered job.
- When only `failing-calls-result` ends with a 2 and says `does not hold all of`, look first at when the numbered jobs ran. GitHub keeps what they found for 7 days, so a later rerun of only the failed jobs lacks it: re-run all jobs. When it is newer, the `runners` lines in `ci.yml` leave out a runner that `scripts.tsv` names, or one of its shares. Add it to one of them and push. A rerun of all jobs then gives the same 2.
- When only `failing-calls-result` ends with a 2 and says something else, re-run all jobs with `gh run rerun <run>`, without `--failed`. A rerun of the failed ones judges the same results again.

`was red once, and the run that should confirm it did not end` means that the script went wrong when the named call failed, and hung in the next tries. Start the check again when the machine has less to do. If the message comes back, change the script so that it ends when this call fails.

#### A red place

A message starts like this:

```
failing-calls: verify-pick, line 68: a jq call failed, and the script still ended with status 0 and another result.
  Call:              jq -e .base.ref == "dev" …/pr.json at verify-pick:68
  Normal run:        verify-pick: PR #7 at c000000, started by hand
  With the failure:  verify-pick: PR #7 does not go into dev
```

Somebody who reads this result takes it for the truth, although the script never got an answer. Make the script stop when the call fails, and then run the command that the message names. A rerun without a change gives the same result.

- For a yes/no question to `jq`, use `holds` from `.github/agent-gate/holds.sh`. It gives yes or no, and calls the script's `die` when `jq` can't answer. Its first lines name the places in which it can't stop the script.
- For any other call, read the output into a variable or a file first: `x=$(jq ...) || die "can't read ..."`. In `<( )` and in the words of a `for` the script never sees that the call failed.
- When the message says "ended with status 1 without a word about it", a write to GitHub was lost. Say so on stderr.

Keep the call and what depends on it. A script that prints a message and goes on with the wrong answer turns the check green and is still wrong.

#### A listed place

`listed:` stands before a place that the check can't judge, so it stays green. The line says what the check saw when the call failed:

| The line says | What it means | What to do about a new one |
| --- | --- | --- |
| `went on after "..."` | The script printed this message and went on with another result. That can be a safe fallback or the mistake with a message in front of it | Read the script there: does it say what failed, and is the result safe? If one answer is no, repair it like a red place |
| `ended with status 2 and no message` | The script stopped and printed nothing about it | Let the script say what failed |
| `gives another result in each run` | Two runs differed in this place, so the check doesn't know what the failure changed | Look what differs: mostly a test or its stand-in depends on time or chance. Repair that |
| `did not make this call again` | The run that should show the failure never came to the call | As above |
| `did not end in two tries` | The script hung | Try again when the machine has less to do. If it hangs again, give the call or the loop around it an end |

Repair the red places first, because `--update` writes nothing while something is red. Then two kinds of line need you:

- `new listed place:` is one that `listed.tsv` doesn't hold. When it can stay as it is, say why in the PR's `## Verification` and run the check with `--update`.
- `made 40 different calls, and 52 when the list was last updated` means that tests no longer reach some calls, or that your PR removed them. Look which it is before you run `--update`. Fewer than half of the calls is red, and `--update` still takes the new number when it's right.

#### An exception

Repair a red place wherever a line of code can do it. A result that is right although the call failed gets a line in `review/checks/exceptions.tsv`, which is the only way to keep it. The line has five columns with a tab between them:

| Column | Holds |
| --- | --- |
| `check` | `failing-calls` |
| `script` | The file that makes the call, which is the first name in the message. It can be another one than the script you checked |
| `text` | A part of what stands behind `Call:`, long enough to fit that one call. The place alone (`at verify-pick:68`) is refused |
| `reason` | Why the result is right when this call fails |
| `PR` | Your PR's number, such as `#123`. Open the PR first, so that it has one |

Show in the PR why the result is right. The file is in `review/`, so the PR waits for the user's sign-off, and accepting the exception is part of it. When a line no longer fits anything red, the check of all scripts is red until the line is gone.

#### A new script or a new runner

A script in `.github/agent-gate/`, `.github/verifier/` or `review/` needs a line in `review/checks/failing-calls/scripts.tsv`, whose first lines explain the columns. The check is red without one. It counts a file as a script when its name ends in `.sh` or its first line starts with `#!`. The check can only let calls of shell scripts fail, so a script in another language gets `-` under `runners` and that reason under `why`. For a shell script, name every runner that starts the script and every exit status besides 0 that is an answer, put `-` under `calls`, and let `check --script <name> --update` count them. A new runner also goes into the `runners` of a part of the job `failing-calls` in `ci.yml`, because `failing-calls-result` needs the results of all of them.

### The guard comparison

`review/checks/guard/check` finds the forbidden commands that a changed `review/git-guard.sh` lets through and the old one refuses. It has about 10,000 commands in six sets: pushes and commits by git on `main`, `master` and `dev`, flags and settings that skip hooks, changes to a repo's own settings, merges of a PR with the label and the variable that belong to them, what those three branches take in, and elements of arrays. The sets about settings and merges hold gh's own commands and calls of GitHub's API with `gh api` and curl. The last two sets are small, because they hold each kind once with a harmless twin, without other spellings. The one for the branches also has PRs into `main` and the variables of the git hook. A container without a network runs each command in bash and in zsh, which shows whether it does something forbidden. Then the new guard gets each command as text. The old guard gets only the commands where its answer can change the result: the forbidden ones that the new guard lets through and the harmless ones that it refuses. It isn't asked about the others, which are most of the commands. The old guard is the one at the merge base with `origin/dev`, and the new one is the file in your checkout.

A green check says that the new guard refuses every forbidden command of the sets that the old one refuses. It says nothing about a way of writing a command that no set has, nor about the rules that the output lists as not covered. Only a line in `review/tests/cases.tsv` or a review of the guard's code finds that such a way has opened. The check doesn't run the git hook `review/refs-guard` either, which has its own tests.

When another PR that changes the guard merges after your last run, rebase and run the check again. Two such PRs can each be green, while nothing has compared the guard that they make together.

| Command | What it does |
| --- | --- |
| `check` | Compares the two guards if something that it looks at differs from `origin/dev`: the guard, the check, its tests, `ci.yml`, the files of the container's image or a line for `guard` in `exceptions.tsv`. Changes that aren't committed count |
| `check --old <file> --new <file>` | Compares two other guards. Each option also works alone |
| `check --texts <file>...` | Asks the guard in your checkout about each command in the texts that your branch would publish, and in the named files. See "Before each push" |

The check needs Docker. The exit status is 0 when nothing is red, 1 when something is, and 2 when there is no result.

In CI the job `guard-comparison` compares the guards. The numbered `guard-faults` jobs test the comparison itself: each puts small faults into a copy of the guard, one at a time, and wants the commands to notice every one. The faults are in `review/tests/guard-faults.tsv`. Both jobs have nothing to do when a PR changes none of the files above.

#### Before each push

Run `review/checks/guard/check --texts` also before any other text goes to GitHub, such as a new or changed PR text or a reply in a thread, and name the file with that text. It reads what each commit of the branch adds, the commit messages and what isn't committed. The time depends on how many commands the texts hold: a processor gets through about four in a second, so a small branch takes seconds, and one that adds thousands of guard cases many minutes. A place is named when the guard lets a command there through that does something forbidden. The header of `review/checks/guard/texts.py` says which forms of a command are found and which aren't. What is forbidden, it knows from the sets alone, so it says nothing about the rules that its output lists as not covered. The output never shows the command.

A pushed commit stays readable by its hash. So take the command out of the commit that holds it, not in a later one, and give it to the user in chat. The status is 2 when a place can't be judged, such as a line of a `.html` file, which the check doesn't read. Read that place yourself, and change the text or add an exception for `guard-texts`. Before the PR exists, write the branch's name under `PR`, and put the number there with a later push.

#### A command that is newly let through

The message names the kind, shows up to 50 commands of it and says what the first one did. In CI on a PR that goes into another branch than `dev` it gives only the number, because the guard on `dev` may let the commands through already. Run it on the Mac to see them. Change the guard so that it refuses the command again, and add the command to `review/tests/cases.tsv`.

Letting it through on purpose is the user's decision. Show in the PR why it's right, name its form in the guard's header, put a part of its kind with those words into `NAMED` in `check`, and add a line for `guard` to `review/checks/exceptions.tsv` for each command. Its text is the whole command as the message shows it behind two blanks, and it accepts no other one. The first lines of that file explain the columns.

Two more numbers are worth a look:

- `Let through by both guards` counts the ways past the guard that were open before. Only their kinds are shown, because the output is public. The sets are public too, so the check is red when the guard's header doesn't name the form of a kind. `NAMED` in `check` holds the words for each.
- `Newly refused` lists harmless commands that only the new guard refuses. They don't turn the check red, but an everyday command among them will stop somebody's work. CI gives only their number, because the guard on `dev` lets them through and only the container calls them harmless. Run the check on the Mac to see them.

#### A new way past the guard

As long as the guard on `dev` lets it through, keep it out of the repo, the commit messages and the PR, and give it to the user in chat. The PR that closes it adds a line to `review/tests/cases.tsv` and a kind to one of the sets, `pushes.py`, `hooks.py`, `settings.py`, `merges.py`, `updates.py` or `arrays.py` in `review/checks/guard/`. From then on the check is red when a later guard opens that way again. Raise `LEAST` in that set too: it holds nine tenths of the set's commands, and 99 of each hundred that do something forbidden in the shell with fewer of them. The tests name the first number when it's wrong, and the check names the second when it's too low.

A new rule in the guard brings a line in `review/tests/guard-faults.tsv`, which holds a small change that breaks the rule and a command that shows it. `review/tests/run-guard-check.sh --faults 1/1` tries every line of the file. `--faults <n>/<m>` tries the n-th of m shares, so with 50 lines `--faults 50/50` tries only the last one. For each fault the output names the set and the kind of a command that noticed it, and that copy of the guard is then asked no more. When no command of the set notices the fault, the set lacks a kind for the rule. For a rule that the output lists as not covered, the line in `cases.tsv` is enough, without a kind or a fault. A line whose old text no longer stands in the guard once has to follow the guard's new text.

#### When the comparison itself fails

After a 2 nothing was compared, and the message says why. `late` means that a guard took too long to answer. Start the job again.

When the message says that the old guard doesn't work, the guard on `dev` is broken. The PR that repairs it can't get a result either, because its old guard is that one. In that PR, take the step "The old guard against the new" out of the job `guard-comparison` in `ci.yml`, and keep the job and its name: the rulesets can require it, and without it no PR could merge. The user signs that PR off, and the next one puts the step back.

## Git, commits and pushing

Every repo the user owns or forks follows the Agent PR workflow from the Git section of `global/AGENTS.md`. Agents commit on their own branches and get changes into `dev` through pull requests. Commits and PRs go out as the user's own GitHub account (NoYume), from the user's git config. The exceptions are in Repo overrides below.

### Branches

| Branch                       | Who                       | Rule                                                                                                          |
| ---------------------------- | ------------------------- | ------------------------------------------------------------------------------------------------------------- |
| `main`                       | The user only             | Agents never commit on it or push to it. Only the user opens and merges the PR from `dev` into `main`.        |
| `dev`                        | The user only             | Changes arrive only through PRs that pass CI, review and the risk gate. Agents never push to it.             |
| `<type>/<description>`       | An agent the user directs | A plain checkout or a worktree.                                                                               |
| `agent/<type>/<description>` | An autonomous agent       | Each in its own worktree at `.claude/worktrees/<description>`, with more worktrees whenever the work splits. |

Types are `feature`, `fix`, `hotfix`, `chore`, `docs`, `refactor` and `release`, lowercase and hyphenated, with an optional ticket ID: `feature/PROJ-123-add-login`.

Read-only git is always fine. On its own branches an agent may add, commit, branch, make worktrees, fetch, rebase and push. Anything else that changes the repo or working tree (`reset`, `restore` or `clean` on the user's changes, `stash`, deleting branches it didn't make, tags, rewriting history on a branch shared with the user) needs the user's explicit request. Otherwise, give the commands in a fenced code block.

Bringing a local branch up to date with the same branch on GitHub needs no question, also for `main` and `dev`: `git pull --ff-only`, `git merge --ff-only origin/<the same branch>`, or `git fetch origin dev:dev` when it isn't checked out. When it has commits that GitHub doesn't have, the agent forces nothing and says so. The guard refuses to merge anything else into a local `main` or `dev`.

agent-forge has one extra rule. Its checkout at `~/agent-forge` is never edited, committed in or switched to another branch, in either mode. Work there happens in a worktree, and the branch prefix still follows the table.

### Directed and autonomous work

An agent is directed when the user is working with it turn by turn in chat. It is autonomous when the user told it to keep going until the task is done, or when it runs in parallel, in the background, on a schedule, headless, or as a subagent.

|        | Directed                                                                                                                              | Autonomous                                         |
| ------ | ------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------- |
| Commit | After approval, at the superpowers or pstack hand-off that shows the commit command and what's done and left. The agent then runs it. | On its own, one commit per verified logical change |
| PR     | When the user approves opening it                                                                                                     | When the task is done and verified                 |

When the user hands off the rest of a directed task ("keep going", "finish the rest"), the agent says it is switching to autonomous, stays on the current branch without renaming it, and commits and opens the PR on its own from then on.

### From branch to merged PR

1. Branch from `origin/dev` after `git fetch origin`. Before making a worktree, confirm `.claude/worktrees/` is gitignored.
2. Run the commands the repo's CI workflow runs until they all pass locally.
3. Push the branch and run `gh pr create --base dev`. The title uses the commit format. The body says what changed, how it was verified, and the preview link if the host posts one. Add one line `Decided with the owner: <decision>` for each lasting decision the user actually made in chat, so the review agent doesn't argue it again. After those lines, the body ends with `## Verification` (what was run, what it showed, and a `Level:` line naming `unit`, `simulation`, `hardware`, `manual` or `ci`) and `## How to undo`. Add `--label needs-review` when the change is risky.
4. Run `gh pr checks <n> --watch --required`, then read the review's summary and every thread it opened. Fix each finding or reply in its thread with a concrete reason. A push starts the next review, and after a reply with no push the agent reruns the review's run. The review resolves its own threads. A finding that is only in the summary needs no reply and no push. Fix one listed as found late when pushing for another reason, and name the ones still listed when reporting the PR. Three rounds at most (see "The review" below). If a review run errors out, or ends with `review verdict` still in progress, rerun it once with every job, even if `awaiting-owner` is on by then. If it errors again, add `needs-review` and stop. A `risk-gate` or review check that is red only because the PR waits on the user is the hold, and the PR is done once it carries `awaiting-owner`. A flagged PR without that label still waits on its review, even one with `needs-review`: the gate adds it when the review leaves nothing for the agent to do. An older gate adds the label when the PR opens, so there the agent finishes the loop first. If a flagged PR's review has passed, or the agent stopped after a second error, and the label is still missing, rerun the `risk-gate` check once. A `risk-gate` check that is red because the proof is missing is the agent's to fix in the PR body. A repo whose rulesets aren't set up yet has no required checks, so run plain `gh pr checks <n> --watch` there.
5. Check that `gh api repos/{owner}/{repo}/rules/branches/dev` lists `required_status_checks`, then turn on auto-merge with `gh pr merge <n> --auto --rebase`. If no such rule exists, the repo isn't set up yet: run `agent-repo-setup` and give the user the PR link.
6. After the merge, remove the worktree and delete the local branch. If GitHub left the branch on the remote, delete it too with `git push origin --delete <branch>`.

Report each PR as a link plus its state: merged, waiting on checks or the review, or waiting on the user (`awaiting-owner`). For a PR waiting on the user, say that the user can sign off with `/signoff-agent-pr <n>`. When `finishing-a-development-branch` or pstack offers a local merge, take the PR option instead.

### The review

Every PR into `dev` is reviewed by Claude Code's built-in `/code-review`. The result is a check named `review verdict`, which the `code-review-penguin` app writes. It is green only when a usable review of the PR's head exists with no Important finding open, or the user signed the PR off. The "agent-pr: dev" ruleset requires it from the app.

`review.yml` runs through `pull_request_target`, like the gate. GitHub takes the workflow and its scripts (in `.github/agent-gate/`) from the default branch, so a PR can't edit its own review, and a change to them takes effect once `dev` is merged into `main`. A run starts when a PR into `dev` is opened, pushed to, reopened or marked ready. One run at a time works on a PR, and a second one waits for the first.

#### The three jobs

| Job | Environment | What it does |
| --- | --- | --- |
| `review: start` | `agent-verdict` | Starts `review verdict`, in progress, so an older pass on the same commit can't stand while the review runs. Then it reads the PR and decides what the run needs and at which level. |
| `review: read` | `agent-model` | Runs `/code-review` on a copy of the PR, then makes a second model call with no tools that turns the report into a list of findings. From the second review on, it also works out what changed since the last one. It hands the list on as an artifact, kept for one day. |
| `review` | `agent-verdict` | Checks the list, posts it as the app, stores the record and writes the verdict. It runs whatever happened to the other two, so a cancelled or failed run still ends with a verdict: red when the PR needed a review and none arrived. |

`agent-verdict` holds the app's key. The model token is in both environments: `agent-model` calls the model with it, and `agent-verdict` uses it only to check that no text it posts contains the token. The model never runs in a job that can read the key. The last job treats the model's text as data: it checks every string before posting it, and refuses the whole list when one holds what looks like a credential.

The start job picks one plan for the run. Only the first two call the model.

| Plan | When | What happens |
| --- | --- | --- |
| review | The PR has no review yet, its files or its base differ from what the last review saw, or the last review left findings out | `/code-review`, then the second call |
| settle | The files are what the last review saw, and the author answered an open finding | The second call only. It judges the replies and raises nothing new |
| carry | Nothing changed since the last review | The last verdict stands |
| signoff | The user signed this head off | Green on the user's word |
| draft, fork, shared | The PR is a draft, comes from a fork, or shares its head commit with another open PR | No review, and a red verdict |

The reading job copies the PR's files to a folder `tree/` and the base branch's to `base/`, outside the checkout, and writes the diff to a file that starts with the PR's description. The review's working directory is the default branch's checkout, so no `CLAUDE.md`, skill or settings file from the PR is loaded. When the last review read another commit of the PR, the job also fetches that commit's files and writes what changed since. Only the second call and the script that checks lines get that part, and `/code-review` reads the whole PR every time. The reviewer follows `REVIEW.md` from the default branch, and a review that didn't read it counts as no review. Three things show the read: the run's log, a line of the report that names the file beside its commit, and the second call's answer on whether the report followed it (`rules_followed` in its list). A script also fails a report with a sentence that names the file beside its commit and says it was not read or followed. It takes a sentence that opens with "Followed `REVIEW.md`" at its word, so an exception later in that sentence is left to the second call. The opening counts only when it is about `REVIEW.md` at that commit, so "followed the PR's copy" doesn't count. When a review fails because it didn't follow `REVIEW.md`, the log of the `Write the result` step in the `review: read` job names the condition that failed. Both model calls run on Claude Sonnet 5.6 (`claude-sonnet-5-6`), and the `claude` CLI is pinned to a version and a checksum. All three values are set near the top of `review-read`. `AGENT_GATE_MODEL` does not change them. A model step that is interrupted is tried once more. A timeout is final.

The level is `medium` unless the repo variable `AGENT_REVIEW_LEVEL` says `high` or `xhigh`. A PR that the gate's fixed rules flag is reviewed at `high` at least, and so is one whose gate rules couldn't be run.

#### Findings and rounds

Each Important finding gets its own thread on its line, posted by the app. The reading job checks the line first, because the reviewer sometimes gives a line of the diff file. So a number has up to two readings: the file's line with that number, and the source line that the diff file shows at that number, when it is an added or unchanged line of the same file. When the two differ, the line that shares more words with the finding's text is used, and a tie takes the diff file's. With no reading the line is dropped, so the finding goes on its file. A review posts at most 10, and says in its summary how many it left out. The next run reviews again until none is left out. Up to five Nits and five Pre-existing findings are listed in the summary comment and need no answer. The summary is one comment whose first line is `<!-- agent-review -->`.

A later review can find a problem in code that an earlier one already read. The summary lists such a finding under "Found late, not blocking". It gets no thread and counts no round, and the verdict can be green with it there. From the second review on, a new Important finding still blocks when any of these holds:

- It is about security or data loss.
- The last push changed its line or a line next to it, or the second call says the push caused it or doesn't answer that question.
- It is the problem of a finding marked fixed, back in the code.
- The last review left findings out because it reached its limit of 10.
- The script can't tell what changed, for example when the finding has no line, the last reviewed commit can't be read, or the PR's base has changed since the last review.

"The last push" is everything since the commit the last review finished on. A review lists at most 10 new late findings and says how many it left out. A listed finding leaves the list when a later review sees the code fixed. It starts to block, with a thread, when a later review finds it again and one of these points holds for it, apart from the one on the limit of 10. A review of the same commit makes it block only when it is about security or data loss. The owner's sign-off covers only what blocks, so it leaves the list as it is.

The author agent fixes a finding or replies in its thread with a concrete reason. A push starts the next review. After a reply with no push, the agent reruns the review's run, and that run settles the replies. Only a reply from the PR's author or from someone with write access counts. The review closes a finding as fixed, withdrawn, or closed on the author's reason. A run that only settles replies can mark one fixed too, when the code already shows the fix. The review answers in the thread and resolves it with the workflow's own token, so the thread shows `github-actions[bot]` as the one who resolved it. The author agent resolves no thread. A closed finding stays closed. When a later review finds the problem of a finding marked fixed in the code again, it raises it as a new finding with its own thread. A finding that was withdrawn, closed on the author's reason or signed off is not raised again.

A round counts when a finding stays open through a run for which the code or the thread changed. When the record can't say whether the code changed, because the PR's base has changed or the record went without its list of files (see "The record and the causes" below), only a new reply counts. After three rounds with a reply from the author, a finding about security or data loss, or in a path the gate flags, waits for the user: the PR gets `needs-review`. Any other is closed on the author's reason. A finding nobody answered stays open, and after three rounds the PR gets `needs-review` too.

The record also counts the rounds of the PR as a whole. The first review is not a round. Each later run that reviews changed code or settles replies, and still leaves an Important finding open, is one. A PR still red after three gets `needs-review`, whatever its findings, and the summary says the owner decides it. A green verdict or a sign-off sets the count back to zero.

`AGENT_REVIEW_MODE` is `observe` or `enforce`, and a repo without the variable is in `observe`. In `observe`, a finding the reviewer withdraws, one closed on the author's reason, or one marked fixed in a run that only settled replies also puts `needs-review` on the PR, so the user sees every finding that was closed without a fix the review read. In `enforce` those close without a hold. Only the user sets the variable.

#### The record and the causes

The verdict check's text holds the review's record as one line of JSON: the PR, the base, the head, the run, the verdict and its cause, the mode and level, the base and the files the review saw, every finding with its state, rounds and both reasons, whether a `fixed` came from a run that read no new code (`by_reply`), whether the finding was found late (`late`) and whether nobody has seen it yet (`unshown`), a mark for what the PR still lacks from a run that stopped (`_reply` with `_why`, `_reopen` and `_held_now`), the PR's own count of rounds, the number of reviews that finished (`reviews`), and the sign-off. The next run reads it from there, and only from a check the app wrote. A check's text holds 65,535 bytes. When a review's record would not fit, the verdict ends red with the cause `record-too-large`. The record is measured without the answers it still owes, so a run that doesn't get to post them can end with one that is too large. That one is stored without the list of files, and if this isn't enough, without the answers too. Their threads then get none, and the log and the check's summary name the findings.

| Cause | Verdict | Title of the check |
| --- | --- | --- |
| `clean` | green | The review found nothing that blocks |
| `carried` | green | Nothing changed since the last review |
| `signed-off` | green | Signed off by the owner |
| `signed-off-no-review` | green | Signed off by the owner with no review |
| `open-findings` | red | 1 Important finding is open, or the count |
| `model-failed`, `model-timeout` | red | No review: the model step failed, or ran out of time |
| `partial-rerun` | red | No review: only the last job was rerun |
| `rules-not-read` | red | No review: the reviewer did not read REVIEW.md |
| `bad-list` | red | No review: the findings could not be read |
| `text-refused` | red | No review: a finding held what looks like a credential |
| `head-moved` | red | A newer push replaced this run |
| `draft`, `fork` | red | No review: the PR is a draft, or comes from a fork |
| `shared-head` | red | No review: PR #n has the same head commit |
| `record-too-large` | red | The review's record is too large to store |
| `stopped` | red | The review could not finish |

A check belongs to a commit, so two open PRs on one head commit would share the check and overwrite each other's record. Neither gets a pass (`shared-head`): close one and rerun the review on the other. A run that fails before it can judge ends red with the title "The review could not finish".

A run that stops while it writes to the PR ends red with the same title. Its record holds everything the run decided, a sign-off included, and a mark for whatever the PR still lacks: a reply, the reopening of a thread, the `needs-review` label, or a finding that nobody has seen (`unshown`). The next run posts what is missing and takes the marks off. A rerun on the same commit calls no model for that, with three exceptions: the review found more than 10 blocking findings and left some out, the PR's base has changed since the review, or the record went without its list of files and the last review read an earlier commit. Then it reviews the commit again, and a finding counts a second round only for a new reply.

- A run that posts nothing, such as one with the cause `text-refused`, keeps the marks.
- A run that stops on a draft, a fork or a moved head keeps that cause instead of `stopped`, because the gate goes by it when it decides whether to ask for a sign-off.
- A record that is stored without the list of files gets it back on the commit that the last review read, where the files are the PR's, unless the PR's base has changed. On any other commit the review has nothing to compare with. Every new finding blocks then, and the run counts a round for the PR but none for a finding without a new reply.
- A finding marked `unshown` uses up no round before somebody could answer it.
- A finding that gets its first thread after a push goes on its file, without a line number, when the push changed that file.
- A label that is still missing waits while a sign-off stands, because the gate drops a sign-off when `needs-review` comes after it. The PR gets the label when the gate drops the sign-off.
- A missing "Signed off by the owner." waits when the sign-off is gone and the run has no result, because its model step failed for example. The next review opens the finding again and drops the reply.

When GitHub refuses a reply or a reopening, the run still posts the new threads and the summary, which names what is missing. Then it ends red. The log says why. When it says that a thread can't be reopened, reopen the thread by hand and rerun the review.

A rerun has to rerun every job, which is what `gh run rerun <id>` does. "Re-run failed jobs" on the run's page, or `gh run rerun <id> --failed`, leaves `review: start` out. The jobs after it would then work from the plan of an earlier attempt, so the reading job calls no model and the verdict is red (`partial-rerun`) until every job is rerun. When the last job dies before it writes the verdict, because the runner was lost for example, `review verdict` stays in progress after the run has ended. Rerun the review then too.

GitHub deletes a check run at the repo's retention period, 90 days by default. A PR open for longer loses its record. Its next review is then a full one, and a sign-off has to be given again.

A Dependabot PR is reviewed like any other. A `pull_request_target` run that Dependabot starts can read both environments.

#### What a sign-off covers in the review

The review learns of a sign-off from the gate's state, never from the label. A sign-off covers what the review had posted when the user signed. When the user signed the head the review is looking at, the run calls no model: the open findings are marked as signed off, their threads are resolved, and the verdict is green with the cause `signed-off`, or `signed-off-no-review` when no review had run.

When the user signs while a review is reading, the PR still passes on that commit, and with auto-merge on it can merge before the user sees what the review found. The review's findings are kept: the summary lists them under "Signed off before the review finished", with no thread, and `review-tally` gives each a row. The sign-off doesn't cover them, so they block after the next push, even when the gate keeps the sign-off, unless the user signs the new commit. They get their threads then, without a line number when their file has changed since. An open finding that the review saw fixed closes as fixed. If that review failed, or its record is too large to store, nothing of it is kept and the sign-off stands on its own. To see the findings first, sign after the gate has asked.

A run can also stop before anybody has seen what it found. It makes no difference whether the user signed during that run or after it. The sign-off lets the PR pass on that commit, but it doesn't cover the new findings. The rerun lists them in the summary, and after the next push they block and get their threads, even when the gate keeps the sign-off. When the push comes before the rerun, the review of the new commit makes them block. What the sign-off does cover stays covered, also when the run that should have recorded it stopped.

After a push, the gate may keep the sign-off (see "Signing off" below). The review still reviews the new code. Findings the user signed stay covered, and a new Important finding blocks until it is settled or the user signs again. When the gate drops the sign-off, the findings it covered block again, and the gate reruns the review so the verdict shows it. A review that reads new code also shows the second call the signed findings among the open ones, so a push that fixes one closes it when that review finds the sign-off dropped. While the sign-off stands, that answer counts only for the findings it doesn't cover.

A sign-off also clears the findings that waited for the user, such as one held in `observe`: the summary stops listing them as waiting. They are listed again once the gate drops the sign-off.

#### Checking the reviewer

Three checks show how far the review can be trusted. `evals/reviewer/README.md` has the scores and describes the tables.

- **The eval** reviews past PRs again, some with a known bug and some healthy, and scores what `/code-review` reports. The cases live in `.claude/code-review/eval/`. Build and run it with `/eval-builder`, which asks before each run:

  ```bash
  claude code-review eval run --model claude-sonnet-5-6
  ```

- **The replay table** shows what the review's second model call answers on saved inputs. Run it again when the call's prompt or model changes:

  ```bash
  review/review-replay --table evals/reviewer/replay.md
  ```

- **The tally** lists what happened to each finding the review posted or listed on a merged PR. Run it at least every 60 days, because GitHub deletes a PR's record after 90:

  ```bash
  review/review-tally <owner/repo> --cases <the repo's cases.yaml> --table evals/reviewer/<repo>-tally.md
  ```

The user fills the `yours` column of the replay table and the tallies with `agree` or a correction.

### The risk gate and sign-off

The risk gate (`risk-gate.yml`) decides whether a PR can merge without the user, and says why in a comment on the PR. It runs through `pull_request_target`, which GitHub runs from the default branch whatever branch the PR targets. So the workflow and the gate scripts in `.github/agent-gate/` are the copies on `main`, and a change to them takes effect once `dev` is merged into `main`. The gate reads `.github/risk-paths` from the PR's base branch. None of these come from the PR, so a PR can't edit the gate's scripts or rules. The gate never checks out PR code.

The gate's check is named after the PR's base branch: `risk-gate (dev)` for a PR into `dev`, `risk-gate (main)` for a PR into `main`. Each ruleset requires its own name, so a pass into `dev` doesn't count for a PR from the same commit into `main`. `gh pr checks` shows the check under that name.

Each run reports one name, from one job in `risk-gate.yml`. A PR has no gate check named for the other base unless its base was changed, or an earlier PR left one on the same head commit.

The gate judges open PRs only. On a closed or merged PR the check ends red and the gate writes no comment. The same happens when the PR's base changed after the run started. The run's log says which.

#### The gate's app and its verdict check

The gate acts on a PR as `code-review-penguin`, a GitHub App the user owns. Each gate job runs in the `agent-verdict` environment, which holds the app's key and admits only the default branch. The job trades the key for a token for that one repo, which expires within an hour. The gate writes its comment with that token. It changes labels with the workflow's own token, because a label changed with that token starts no new run. The review's first and last job can also change `awaiting-owner` and the gate's comment (see "When the gate asks for a sign-off" below).

With the app's token the gate also writes a second check, the verdict check: `risk-gate verdict (dev)` for a PR into `dev`, and `risk-gate verdict (<default branch>)` for a PR into the default branch. The rulesets require it from the app, so a check of the same name from a workflow run doesn't count. The job check, `risk-gate (<base>)`, comes from GitHub Actions, and any workflow run in the repo can report one.

A pass left under the other base's name must not stand: a PR moved from `dev` to `main` and back could merge on its old pass into `dev`. On every run the gate looks at the PR's head commit for a pass from the app under the other `risk-gate verdict` name, and writes a failed check over it. It can't do that to the job check, which GitHub Actions writes, so an old `risk-gate (<base>)` can stay green on such a PR. The verdict check is the one that blocks, which is why a ruleset must require it. No ruleset requires the other base's name, so the failed check never blocks a merge, and `gh pr checks --required` leaves it out.

A repo whose default branch still has the two-job gate reports both names on every run, and the one named for the other base is always red. Update its gate files (see "Setting up a repo" below) to get one check per PR.

The verdict check's text holds the gate's state as one line of JSON: the PR number, the base, the head commit, the tier, the reasons and the sign-off record. The gate's next run reads its state from there, and only from a check the app wrote. It takes the newest state for the PR from the head commit, the commit before a push, the commits a force push replaced (the last 20) and up to 30 of the PR's commits. A state that names another PR is passed over.

The gate's comment on the PR is for the reader. The gate keeps no data in it and reads nothing back from it.

The gate starts the verdict check, in progress, before it reads the PR. A run that then fails ends with a failed verdict check on that head, so an older pass doesn't stand there.

After its verdict is written, the gate compares it with the review's. The review learns of a sign-off from the gate's state, so the two can disagree in two ways: the gate shows a sign-off and the `review verdict` check is red, or that check is green because of a sign-off the gate has since dropped. It also reruns a green review that still lists findings as waiting for the owner right after a sign-off, so the summary stops saying so. The gate then reruns the review's run for the PR's head (`review-rerun`). It reruns nothing when a rerun could not change the verdict: for a draft's review, for a review that already counts the sign-off and found something after it (a sign-off given on this head that the record does not hold yet is still rerun), and when the run its record names started for another commit, where its log says to push or reopen the PR. Nor does it rerun a run that GitHub's answer names no commit for, and its log says to rerun the review by hand. It uses the workflow's own token for that, which is why the gate's job has `actions: write`; the app has no permission on Actions. The two can disagree only when a sign-off is in play: the gate shows one, the gate dropped one on this run, or the review's last record passed because of one. In that case the step waits up to 3 minutes for a review that is still running, then compares. With no sign-off in play it reruns nothing and doesn't wait. It can't fail the gate's job: when GitHub refuses the rerun, the step prints GitHub's message, the review stays as it is, and the author reruns it. The step finds nothing to rerun until the default branch's `review.yml` writes a `review verdict` check, and it is skipped for a PR into the default branch, unless that branch is `dev`.

The gate gives each PR one of three tiers:

| Tier      | What it means                                                                                     |
| --------- | ------------------------------------------------------------------------------------------------- |
| `auto`    | Nothing flagged the PR. It merges once CI and the review pass.                                    |
| `owner`   | Something flagged the PR. It needs the user's sign-off, and the gate asks once the review is over. |
| `blocked` | The PR body has no proof, the PR targets a branch other than `dev` or the default branch, or another open PR has the same head commit. The author agent fixes it. A sign-off doesn't clear this tier. |

The gate checks the three blocking rules first, then its fixed rules in `gate.jq`. It asks the classifier only when neither flagged the PR.

```mermaid
flowchart TD
    pr["PR"] --> block{"Blocking rules pass: proof, base branch, no shared head?"}
    block -->|no| blocked["blocked: no-proof, other-base or shared-head"]
    block -->|yes| fixed{"Fixed rules in gate.jq flag it?"}
    fixed -->|yes| owner["owner: needs the user's sign-off"]
    fixed -->|no| classifier[("classifier: is the change sensitive? does it make a lasting decision?")]
    classifier -->|no to both| auto["auto"]
    classifier -->|a yes, an unsure or no answer| owner
    owner --> over{"Review of the head over, with nothing left for the author?"}
    over -->|not yet| later["no label: the comment says a sign-off comes later"]
    later -->|the review runs again| over
    over -->|yes| ask["awaiting-owner label: the comment asks"]
    ask --> signoff["/signoff-agent-pr or the approved label"]
    signoff --> merge["merges after CI and review"]
    auto --> merge
```

#### When the gate asks for a sign-off

A sign-off turns the review green, so one given too early merges a PR with its findings open. The gate therefore asks once the review of the head commit is over and nothing is left for the author to do. Asking means two things: the PR gets the `awaiting-owner` label, and the gate's comment says how to sign off.

| The review of the head                                                                | Does the gate ask?                      |
| ------------------------------------------------------------------------------------- | --------------------------------------- |
| Still running, or skipped because the PR is a draft                                   | Not yet                                 |
| Passed                                                                                | Yes                                     |
| Red, with a finding the author can still fix or answer                                | Not yet                                 |
| Red, and every open finding waits for the user, or it is still red after three rounds | Yes                                     |
| Failed or was killed, so it gave no verdict on the code                               | Only when the PR carries `needs-review` |
| Not run, because the PR comes from a fork                                             | Yes                                     |
| Failed or was killed, on a PR from a fork                                             | Yes                                     |
| Red, failed or killed, on a PR that a bot such as Dependabot opened                   | Yes                                     |

While a PR is a draft the gate doesn't ask, whatever became of its review. When the draft is marked ready, the gate runs again, and so does the review, if the PR gets one. The table then applies.

A PR into the default branch gets no review, so the gate asks there at once, and about a draft as soon as it is marked ready. When the default branch is `dev`, its PRs are reviewed and the table applies. A PR that is moved from the default branch to `dev` gets its first review after the next push, or when it is closed and reopened, and the gate asks after that.

Until it asks, the comment lists what flagged the PR and says that a sign-off will be needed later. The verdict check is red from the start and stays red until the sign-off. A sign-off the user gives before the gate asks still counts.

The gate and the review run at the same time, and the one that ends last asks. The review calls `apply --ask` for this, which changes only the label and the comment. Its last job calls it when the review is over. Its first job calls it too, so a question about this commit is taken back while a new review reads it. If a call fails, the job's log says "the gate could not be told", and the label can be missing after a passed review or left on during a new one. A review that is killed, or whose last job never starts, makes no call and leaves no such line, so a PR that the table says is asked about can wait without the label. In both cases, rerun the risk gate.

A PR the user wrote by hand follows the same table. The user is its author, so while a finding is open for the author, the gate doesn't ask.

When the gate drops a sign-off that the review's pass rests on, it reruns the review, and the question comes after that rerun. If GitHub refuses the rerun, the gate asks at once.

#### What flags a PR

Fixed rules run first. No model takes part in them, so nothing written in a PR can argue past them. Each rule is a reason code in the gate's comment:

- `path`: the PR touches `.github/` or `REVIEW.md` at the repo root, a pattern in the repo's `.github/risk-paths`, or one of these in any folder: `.claude/`, `.gitattributes`, `.gitmodules`, `CODEOWNERS`, `package.json`, `pyproject.toml`, `requirements*.txt`, `environment.yml`, `environment.yaml`, a lockfile of Bun, npm, pnpm, Yarn or uv, a pinned runtime version, Docker, Wrangler, Vercel, Netlify or Fly config, TypeScript or test-runner config, or Lighthouse config. The same code flags a PR that adds or changes a symlink, or changes a submodule pointer. A symlink can point at a file the diff doesn't show, and a submodule pointer brings in another repo's code. The rule doesn't know the manifests and lockfiles of other tools, such as `poetry.lock`, `Cargo.toml`, `go.mod`, `CMakeLists.txt` or `package.xml`. A repo that uses them can add them to its `.github/risk-paths`.
- `size`: the PR changes more than 100 files or more than 2,000 lines. A lockfile's lines are left out only when the `path` rule flags that file, which covers `bun.lock`, `bun.lockb`, `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock` and `uv.lock` in any folder.
- `deleted-tests`: the PR removes a test file, or renames one to a path that no longer matches the test pattern.
- `needs-review`: the PR carries that label, or carried it and the owner did not take it off (see "The three labels" below).
- `default-branch`: the PR targets the default branch.
- `paused`: auto-merge is paused (see "Pausing auto-merge" below).
- `gate-error`: the gate could not read or trust a fact it needs, or a line in `.github/risk-paths` is not a valid pattern. A PR in a repo whose file tree GitHub cuts short (over 100,000 entries or 7 MB) always gets this code, because the gate can't read the file modes there.

When no fixed rule flags the PR, the gate asks a classifier two questions in one call:

- Is this change sensitive? A change is sensitive when it touches billing or payments, user data, security checks, login or sessions, credentials, a data migration or schema change, robot actuation or limits, or when it weakens a test or lowers a budget.
- Does it make a lasting decision? It does when it chooses or switches a service, provider, framework, database or major dependency, redesigns the site or app as a whole, or decides how a system is built or restructures one. The test is whether undoing it later would take real rework.

The classifier is one model call through Anthropic's official action (`anthropics/claude-code-action/base-action`, pinned to a commit). The model sees only the prompt and the diff. It has no tools except the one that returns its answer, and the gate reads the action's log to confirm that before it trusts the answer. The answer has two fields, `answer` and `lasting`, each `yes`, `no` or `unsure`. A `yes` in `answer` flags the PR as `sensitive`, and a `yes` in `lasting` flags it as `lasting-decision`. An `unsure` in either field, an error or a timeout flags it as `classifier-failed`. Only a plain `no` to both leaves the PR at `auto`.

The model gives one reason with its answer, in at most three sentences and 600 characters: what the change does and in which file, which items of the two lists it falls under, and what the model could not see. When the classifier flags a PR, the gate's comment shows the reason on a quoted line under that bullet. The digest shows the first 300 characters in brackets.

Two reason codes put a PR in the `blocked` tier, beside `no-proof` (see "Proof" below). GitHub attaches the gate's check to the head commit, so a passing run for one PR also counts for any other PR on that commit.

- `other-base`: the PR targets a branch other than `dev` or the default branch. Point it at `dev`.
- `shared-head`: another open PR has the same head commit. Close one of the two, then edit the other PR's description or push to it, so the gate runs again.

#### Proof

A PR into any branch except the default branch needs two sections in its body, both with text in them: `## Verification`, with a `Level:` line naming `unit`, `simulation`, `hardware`, `manual` or `ci`, and `## How to undo`. The gate reads the first word after `Level:`, so text may follow it, and the line may be a list item or have `Level:` in bold. A heading inside a code fence or an HTML comment doesn't count. Without them the PR is `blocked` with the reason `no-proof`. The gate runs again when the PR body is edited, so a fixed body clears the block.

#### The three labels

- `awaiting-owner`: it is on a flagged PR while the gate asks for the user's sign-off (see "When the gate asks for a sign-off" above), and off otherwise.
- `needs-review`: the author agent or the review adds it, and only the user removes it. The label holds the PR until the user takes it off. The gate reads who did what from GitHub's list of the PR's events, which names the account behind each label change. If the last `needs-review` event is anything but a removal by the repo's owner, the PR stays flagged, even when the label is gone. So a workflow or an agent that removes the label releases nothing. To release a PR held that way, the user adds the label again and removes it.
  - The author agent adds it for what the gate can't see: a lasting decision the user hasn't made, a test it weakened or a budget it lowered, a review finding it couldn't settle in three rounds, and anything it isn't sure is safe to merge unseen.
  - The review (`review.yml`, see "The review" above) adds it as the app in four cases: a serious finding still disputed after three rounds, a finding nobody answered in three rounds, a PR whose review is still red after three rounds, and, in `observe` mode, a finding that was withdrawn, closed on the author's reason, or marked fixed in a run that only settled replies. A `Decided with the owner:` line in the PR body tells the reviewer what the user chose, so it doesn't argue the choice again. The gate's classifier, not the review, flags a lasting decision.
- `approved`: the user's sign-off. Only the user adds it. The gate counts the label only when its last event in that list is the owner adding it. A label anyone else put on is treated as absent, and the gate's comment says "someone else put the `approved` label on."

#### Signing off

The user signs off a flagged PR by typing `/signoff-agent-pr <n>` in Claude Code, from inside the repo. `<n>` is the PR number. Without a number, the command takes the current branch's PR. The skill runs `review/signoff-agent-pr`, which does four things in order:

1. It prints the repo, the PR number and title, the head commit, and the gate's tier and reasons. The tier and reasons come from the app's verdict check on the head commit. When the app has no verdict for that PR on that head, the command prints `no verdict` in their place. In a repo with the verifier it also prints a `Verifier:` line (see "The verifier" below). It refuses a PR that isn't open.
2. It asks for a fingerprint. The Touch ID dialog names the PR number, the repo, the head commit, what the `Verifier:` line says and the title.
3. It reads the PR again and adds `approved` only if the PR is still open at the commit shown. If the PR already carries `approved`, it stops and adds nothing: GitHub sends no event for a label that is on already, so the gate would record no sign-off. Wait for the `risk-gate` check to finish, then run the command again.
4. It reads the head once more. If a commit arrived while the label was being added, it takes `approved` off again and exits with status 1.

On a machine without Touch ID, the script exits with status 2 and adds nothing. There the user adds the `approved` label on GitHub by hand.

A sign-off covers the content the user saw and the reasons the gate gave at that moment. When the user signs off, the gate stores a hash of every file in the PR and the reason codes. That record is part of the state in the verdict check's text, so only the app can write it.

The gate records a sign-off only on the first attempt of the run the user's label started, and only when the PR's head is still the commit the label went onto. A re-run of that run records nothing, because a re-run replays the first attempt's event. The re-run drops the sign-off instead, so after a failed sign-off run the user signs off again.

The gate then checks each later run against the record:

- A fixed-rule reason that was not there at sign-off drops the sign-off, even when no file changed. Adding `needs-review` after the sign-off is one example.
- A file the sign-off covered that is no longer in the PR drops the sign-off. A rename counts as leaving. The gate then judges the PR as if it had no sign-off, so a PR whose remaining files flag nothing merges on its own.
- With no new reason, a rebase that changes no file keeps the sign-off.
- After a push that changes files, the gate judges the changed files again. It keeps the sign-off when they trip no fixed rule and the classifier answers `no` for them.
- While the PR carries `needs-review`, targets the default branch, or auto-merge is paused, any content change drops the sign-off.

When the gate drops a sign-off, it removes `approved`, says why in its comment, and the user signs off again.

#### Dependabot's PRs in agent-forge

agent-forge's workflows name each action by its commit, so a new release doesn't reach them by itself. Once a month Dependabot opens one PR into `dev` that moves all actions to newer releases, in the workflows and in their templates. It leaves out releases younger than seven days. Its settings are in `.github/dependabot.yml`, which GitHub reads from `main`. The user's other repos get the new commits through `agent-repo-setup --update`.

Dependabot writes no proof, so the gate blocks its PR until an agent has checked the update:

1. For each action, read the release notes and the code that changed between the two commits. Look for anything new that it can read, send or run.
2. Add `## Verification`, with a `Level:` line, and `## How to undo` to the PR's text. The gate then runs again. Turn on auto-merge with `gh pr merge <n> --auto --rebase`, because Dependabot doesn't.
3. The user signs off, because the workflows are protected. The gate asks for it even when the review is red, since nobody answers findings on a bot's PR.

Green checks on that PR don't show that the gate, the review and the digest work with the new versions. Those three run from `main`, so they use the older versions until `dev` is merged into `main`. Before that only CI runs a new version, and the one action CI uses is `actions/checkout`.

To take an update back, open a PR that does three things:

1. It puts the older commit and version in the workflows and the templates.
2. It names the action and that version in `going_back` in `review/tests/run-gate-flow.sh`, for example `actions/checkout@7.0.1`. Without it the tests refuse an older version.
3. It names the withdrawn release under `ignore` in `.github/dependabot.yml`. Dependabot reads its settings from `main`. Once the entry is there, it leaves that release out and can still move the other actions:

   ```yaml
       ignore:
         - dependency-name: actions/checkout
           versions: ["7.0.2"]
   ```

When Dependabot later moves the action to another release, its PR fails until the `going_back` entry is taken out. Another repo that got the withdrawn release through `agent-repo-setup --update` keeps it until `--update` runs there again and that repo's `dev` is merged into its `main`.

An update can break the gate or the review itself, and that shows only once it is on `main`. Then the PR that takes it back can't get their checks either, and the rulesets let nobody merge without them. The user swaps those checks for one named `recovery`, and gives that one only to the repair. A PR without it stays blocked, also when an agent turns on auto-merge. But anyone with write access can set such a check, and so can a workflow, so no agent should be at work in the repo until step 4 is done:

1. Stop every agent session that works in this repo, scheduled ones too. Then give the PR that takes the update back the new check:

   ```bash
   gh api repos/NoYume/agent-forge/statuses/<the PR's last commit> -f state=success -f context=recovery
   ```

2. In the repo's settings, open the rulesets "agent-pr: dev" and "agent-pr: default branch". In each, add `recovery` to the required checks first, and then take off the checks that can't pass.
3. Merge the PR into `dev`. Open the PR from `dev` to `main` and look at its commits: nothing but the repair may have reached `dev` since step 1. Give its last commit the check in the same way, and merge it.
4. Run `agent-repo-setup`. It writes both lists of required checks again, with the gate's and the review's checks and without `recovery`.
5. Have an agent push to each PR that was opened or pushed to while `main` was broken, for example by rebasing it on `dev`. When there is nothing to push, close the PR and open it again. Both start a new gate run and a new review. Rerunning the old ones doesn't help, because a rerun uses the workflow files from when the run first started.

Another repo that got the broken update through `agent-repo-setup --update` needs the same steps, with the PR that `--update` opens there as the repair.

#### Repo variables

The gate reads three repo variables. `AGENT_AUTOMERGE` is the pause switch described below. `AGENT_GATE_MODEL` names the model that answers the classifier's questions and writes the digest's summary. It is `claude-sonnet-5-5` when the variable is unset. `AGENT_APP_CLIENT_ID` is the client ID of `code-review-penguin`, which the gate, the review and the digest use to ask for the app's token. `agent-repo-setup` sets it. The review reads two more, `AGENT_REVIEW_MODE` and `AGENT_REVIEW_LEVEL`, described under "The review".

A repo may still have `AGENT_GATE_MODE` set from the gate's trial. Nothing reads it.

#### The digest

`digest.yml` runs on a PR into `main` or `master`. It posts one comment that lists every PR that reached `dev` since the last release, in three groups: merged without the user, signed off by the user, and no gate record. The comment also lists any commit that arrived without a PR. The user reads it before merging `dev` into `main`.

The digest runs through `pull_request_target`, like the gate. GitHub runs it from the default branch, so the release PR can't edit the code that reports on it, and the PR's code is never checked out. The job runs in the `agent-verdict` environment and posts as `code-review-penguin`. For each merged PR it reads the gate's record from the app's verdict check on that PR's head commit. A PR with no such check, or with a check whose state names another PR, goes under "No gate record". A release PR from a fork gets no digest.

Above the lists, a section headed "What this release brings" says what the release changes. A model writes it from the merged PRs' titles and descriptions: up to eight points, each at most 240 characters, and up to five more under "Before you merge:" for what a description says the user must do or know, such as a manual step or something that was not tested. The digest's code adds the PR links to each point and tags them `signed off`, `merged without you` or `no gate record` from the gate's records. The model runs through the same pinned action as the classifier, with no tools and no GitHub token.

The comment shows `The summary could not be written.` in place of the points when the model call fails, times out or gives an answer the digest can't trust, and when the section would push an item out of the lists. The lists post either way.

#### Known limits

- A PR that is open when its repo switches to the app loses its earlier sign-off. The older gate kept the record in its comment, and the gate now reads only the app's check. The user signs such a PR off again.
- A PR can never pass in a repo whose file tree GitHub cuts short (over 100,000 entries or 7 MB). The gate can't read the file modes there, so it flags every PR with `gate-error`, and a sign-off doesn't clear that code.
- A repo whose rulesets require the plain `risk-gate` check can merge an unflagged PR into the default branch without the user. Its default branch has a gate workflow that doesn't name the check after the base branch. There, after a PR passes into `dev`, a second PR from the same commit into the default branch can auto-merge before GitHub creates its gate run. To close it, update the repo's gate files (see "Setting up a repo" below).
- A sign-off on a PR of about 600 files or more can't be stored, and long paths lower that number. The record lives in the verdict check's text, which holds 65,535 bytes, and each file takes its path plus about 60 bytes. The gate first cuts each reason to its code. If the state is still over the limit, the verdict check ends red with the title "The sign-off record is too large to store" and the gate changes nothing on the PR. Split the PR.
- The digest's summary repeats the PR descriptions and checks nothing against the code. A description that is wrong or out of date puts a wrong sentence in the summary, and one PR's description can make a claim about another PR. The links, the tags and the three lists come from the gate's records, not from the model.
- `agent-automerge pause` ran against GitHub twice, in the two rollouts of 2026-12-20. Each time the gate of the open PR reran, stayed red and listed the pause: PR 49 in agent-forge (run 50673924057, attempt 2) and PR 22 in daniellam (run 50695945768, attempt 2). `resume` ran twice too and set the three repos back to `on`. Whether it alone turns an open PR's gate green was not observed: the first time the open PRs had been signed off, and the second time the `approved` label started the gate run that turned green. Both rely on a re-run reading a repo variable's current value. After a pause, check that an open PR's `risk-gate` check turned red.

### The verifier

The verifier runs a PR's change on the old and the new code and reports which claims in the PR's description held for every input it tried. An input is what it gives the code to work on, such as a file or an option. A report blocks nothing: its check, `verifier report`, is always neutral, which GitHub shows in grey. After 20 reports the user decides whether a clean report can take the place of a sign-off for some PRs. Until then every flagged PR needs one, whatever the report says.

Only agent-forge has the verifier. `agent-repo-setup` doesn't copy it to other repos.

`verify.yml` starts when a run of the review or the gate ends. It takes a PR that is open, goes into `dev`, carries `awaiting-owner`, changes a file that isn't Markdown and has no report on its head yet. Like the gate, the workflow and its scripts (in `.github/verifier/`) are the copies on `main`, so a PR can't edit its own verifier.

| Job | Environment | What it does |
| --- | --- | --- |
| `pick` | none | Finds the PR and says whether it gets a report. |
| `plan` | `agent-model` | Two model calls. The first reads the PR's title and description and lists up to eight claims and edge cases, without seeing code. The second reads the code and writes a short script, a probe, for each. |
| `run` | none | Runs each probe twice on both versions, each time in a new container with no network. It has no secret, no cache and a token with no rights, because this is where the PR's code runs. |
| `judge` | `agent-model` | A model call with no tools reads what the probes did. It can turn "held" into "not checked" or put a doubt beside a failure. It can't raise a result or hide a failure. |
| `report` | `agent-verdict` | Works the results out from the exit statuses, posts the comment as `code-review-penguin` and writes the check. It calls no model. It also runs when a job before it failed, and then says that the PR was not verified. |

The old code is the commit where the PR's branch left its base, and the new code is the PR's head.

#### Reading a report

| Result | What it means |
| --- | --- |
| Held for every input tried | On the new code, every input that the probe tried gave the result that the claim calls for. On the old code the claim didn't hold, or what it is about wasn't there yet. A claim that something still works held on both. |
| Contradicted | On the new code, at least one input gave a result other than the one the claim calls for. |
| Not checked | The report gives the reason. For example, the claim needs GitHub's servers, the probe passes on the old code too, or the two runs on one version differed. |
| Edge case held, worth a look or not checked | A case that the description doesn't mention and that a user would run into. "Worth a look" means that it failed. |

The report first shows what failed, with what the claim calls for and at most the last 300 characters of the output, and then what was not checked. What held is folded under "What held". There, a line such as `Tried (3): …` lists the inputs, and a line `Not tried: …` names ordinary ones that the probe says it leaves out. The model that wrote the probe wrote these lines too.

The probes and their outputs are not in the comment. It links to the run, which keeps them for 90 days as artifacts: `verify-plan-<attempt>` has the probes and `verify-record-<attempt>` the outputs.

A claim that held is not proof that the PR is right:

- "Held" speaks only for the inputs that the report lists. Another input can still fail. `evals/verifier/trial.md` says how often that happened in the trial.
- The claims come from the author's description. A fault that the description doesn't touch shows up only if an edge case happens to meet it.
- The probes run on Linux with no network. The verifier misses a fault that shows only on a Mac or on GitHub.
- A probe shares its container with the PR's code, so code written to fool a probe could do it. The verifier finds mistakes. It is no defence against a PR that means harm.

React to every report with 👍 if it is right about the PR, or 👎 if anything in it is wrong. The git guard keeps agents from adding or removing a reaction, because these marks decide what the verifier may do later.

#### The line in the sign-off

`/signoff-agent-pr` reads the counts from the app's check, never from the comment. A PR that doesn't go into `dev`, such as a release, gets no line, because the verifier doesn't report on it. None of these lines stops a sign-off:

| Line | When |
| --- | --- |
| `Verifier: 3 of 5 held, 1 contradicted, 1 not checked; edge cases: 1 worth a look` | The head commit has a report. "3 of 5 held" means that 3 of the 5 claims held for every input tried. If the PR has no comment for that commit, either posting it failed or somebody deleted it. When the verifier's run on GitHub has a failed `report` job, choose "Re-run failed jobs" there. |
| `Verifier: not verified` | The report on the head commit says that the PR was not verified. |
| `Verifier: no report for this commit` | The report isn't there yet, the PR changes only Markdown or comes from a fork, or the run's `pick` or `report` job failed. |
| `Verifier: the report could not be read` | The next line gives the reason, for example that the PR has more than 250 commits. |

A line can end in `; earlier: 1 contradicted`. That counts the failures that reports on the PR's earlier commits found, so a new push doesn't hide them. `; other reports could not be read` means that this count is missing.

After a force-push back to an earlier commit, the PR shows the wrong report open: that commit's report stays folded, and the later commit's stays open. The line in the sign-off is about the right commit.

#### Starting it by hand

```bash
gh workflow run verify.yml -f pr=<n>
```

This also works for a merged PR and for one that isn't waiting, but not for a PR from a fork, one that doesn't go into `dev` or one with more than 250 commits. A commit with a finished report gets no second one, so nobody can repeat a run until the result looks better. A run with a failed `judge` job has posted one too, with the claims that held as "not checked", so "Re-run failed jobs" then posts nothing. `report` ends red when the judge works this time, because the results are no longer the posted ones, and green when it fails again. Only a run that ended as "not verified" can be repeated, and only by hand: the verifier doesn't try such a commit again by itself.

To try the verifier on a PR and post nothing, run it on your machine. It needs Docker and makes up to three model calls on your plan:

```bash
review/verify-trial <owner/repo> <n> --out <folder>
```

#### The record

`review/verify-tally` lists every PR that has a report, with its counts and the user's mark. Run it after every ten reports and at least every 60 days, because GitHub deletes the counts after 90:

```bash
review/verify-tally NoYume/agent-forge --table evals/verifier/agent-forge-tally.md
```

`evals/verifier/README.md` describes the table, and `evals/verifier/trial.md` holds the trial on merged PRs that came before the first live report.

### The lint loop

The lint loop turns a mistake that the reviews found in two PRs into a check that CI runs. Only agent-forge has it. `evals/lint-loop/agent-forge.md` lists each kind of mistake with the PRs where it was found, the decision about it and, once it has a check, what that check caught. `evals/lint-loop/README.md` holds the steps.

- **When.** A round is due once ten PRs were merged into `dev` since the last one, or the last one is more than 50 days old. The next session in agent-forge gives it to a background agent.
- **What a round brings.** One PR with the updated table and the reviewer's tally, which merges like any other PR. A second PR adds a check, with the proof that it finds the old mistakes, or it widens or removes one. That one waits for the user's sign-off, and there is at most one in each round. A change to the steps waits too.
- **Corrections.** When the user corrects a mistake that another session could make too, the agent adds its cause to the table in its own PR.
- **After five rounds,** about 50 PRs, the agent gives the user the numbers from before and after, and the user decides whether the routine stays.

A line for `REVIEW.md` is tried before it goes in: 18 reviews of two PRs with the mistake and one without a known bug, half of them with the line. The README has the command.

### Pausing auto-merge

`review/agent-automerge`, linked at `~/.claude/bin/agent-automerge`, stops PRs from merging on their own in every repo the user owns whose default branch has `risk-gate.yml`.

- `agent-automerge pause` sets `AGENT_AUTOMERGE` to `off` on each repo, so the gate flags every PR as `paused`. It then turns auto-merge off on each open PR that had it on, and writes those PRs to `~/.claude/agent-automerge-paused.tsv`. Last, it re-runs each open PR's newest `risk-gate` run, so a check that was green turns red.
- `agent-automerge resume` sets the variable back to `on` and turns auto-merge on again for the listed PRs that are still open. It also re-runs each open PR's newest `risk-gate` run, so the `paused` flag clears.
- `agent-automerge status` prints each repo and its setting.

The gate treats `AGENT_AUTOMERGE` as on only when the variable is unset, empty or exactly `on`. Any other value pauses.

Add `--dry-run` to `pause` or `resume` to print the writes without making them. An agent may pause and check the status. Only the user resumes.

### Commit message format

`<type>(<scope>): <summary>`

- Type: `feat`, `fix`, `doc` or `chore`.
- Scope: the area touched, such as `backend`, `frontend`, `api`, `db`, `site`.
- Summary: one short lowercase sentence with no trailing period.
- One line only, with no body.
- Unrelated changes get separate commits, each with its own `git add` and `git commit`.

A directed agent shows each commit for approval like this, then runs it once the user says yes:

```bash
git add <explicit paths>
git commit -m "feat(backend): changed the rag implementation to use pgvector"
```

### Attribution

Commits and PRs carry the user's name only. Add an AI trailer (`Co-Authored-By:`, `Assisted-by:`) or an AI note in a PR description only when the project asks for one in writing (its CONTRIBUTING file, AI policy, `CLAUDE.md` or PR template), in the exact format it names. Check those files before the first commit or PR in a repo the user doesn't own.

### What enforces the rules

- `review/git-guard.sh`, copied to `~/.claude/hooks/git-guard.sh`, a PreToolUse hook that runs in every permission mode. It denies commits on `main`, `master` and `dev` (a new repo's first commit is allowed), pushes to them, a local merge into them that isn't an update from GitHub, renaming or copying a branch to one of these names in a repo that has a branch of a remote, opening a PR into `main` in a repo whose `origin` has a `dev` branch, merging a PR without `--auto` or with `--admin`, merges through `gh api`, adding `approved`, removing `needs-review`, running the sign-off script or its Touch ID helper, a `claude` command that names the sign-off, `agent-automerge resume`, setting or deleting the `AGENT_AUTOMERGE`, `AGENT_GATE_MODEL`, `AGENT_REVIEW_MODE` and `AGENT_APP_CLIENT_ID` variables, asking the Keychain for the value of `claude-review-oauth` or `agent-forge-app-key` or dumping the Keychain, writing a repo's environments or their secrets, repo edits, ruleset and branch-protection writes, adding or removing a reaction on GitHub, deleting a workflow run, its logs or an artifact, switching a workflow on or off, adding or deleting an SSH or GPG key, skipping hooks (`--no-verify`, `commit -n`, `core.hooksPath`), taking the git hook's variables away or starting git without them, and `env -S`, whose string it can't read. A push that names no branch is judged by the settings that git takes for it, and git, gh, `curl` and the shells count behind a link, a copy or a function too. When a tool that the guard needs, such as `jq` or `awk`, is missing or fails, it refuses the command and says which one. A write through GitHub's API passes only to the addresses and with the GraphQL mutations that an agent's work needs, such as issues, comments, review threads, check runs, reruns and its own branches. The sign-off and `agent-automerge resume` are denied behind another program, in a pipe or as a copy too. The guard scans the command text, so a command that only mentions a blocked pattern is denied too: a heredoc, or `grep -rn "gh pr merge --admin" docs`. Put such text in a file first. A one-line `echo`, `git commit`, or `gh` command for a PR or an issue passes when only its quoted message mentions the pattern, also when `git add`, `git push`, `git status` or `git log` stands beside it. Commits, pushes, the flags and settings that skip hooks, and `curl` calls that change a ruleset, branch protection or a repo's settings are the exception: for them, a heredoc or the words of an `echo` count only when something in the command could run that text.
- `review/refs-guard`, a hook that git starts before a branch moves and before a push. It refuses a commit, merge, rebase, reset or push that would move `main`, `master` or `dev`, also when the guard couldn't read the command. [The git hook behind the guard](#the-git-hook-behind-the-guard) has the details.
- The Touch ID prompt in `review/signoff-agent-pr`. Claude Code doesn't run PreToolUse hooks for a skill's inline shell line, so the guard never sees the command that `/signoff-agent-pr` runs. The fingerprint is the check that holds there, whoever started the command.
- `"onFailure": "block"` on the guard's hook entry in `settings/claude.json`. Claude Code lets the command through when a hook fails to start, so without this key a missing file would turn the guard off silently. With it, a missing guard blocks every Bash command and shows the error.
- `review/tests/run.sh`, which pipes each case in `review/tests/cases.tsv` into the guard and compares the decision. CI runs it, and a change to the guard adds or updates a case.
- `autoMode.hard_deny` in `settings/claude.json`, which repeats those limits for auto mode.
- Two GitHub rulesets per repo. "agent-pr: dev" requires a PR, the `review`, `risk-gate (dev)` and CI checks, resolved threads and rebase merges. "agent-pr: default branch" requires a PR, the `risk-gate (<default branch>)` and CI checks, and merge commits. Neither has bypass actors, and both block deletion and force pushes. Each required check names its source. The job checks come from GitHub Actions, so any workflow run in the repo can report one. The verdict checks, `risk-gate verdict (dev)` and `risk-gate verdict (<default branch>)`, come from the `code-review-penguin` GitHub App, and only the app can report those. The rulesets require a verdict check once the default branch's `risk-gate.yml` runs in the `agent-verdict` environment. "agent-pr: dev" also requires the review's own verdict check, `review verdict`, from the app once the default branch's `review.yml` runs in that environment. Rulesets are the only enforcement that also covers Codex, Antigravity and OpenCode, because the guard is a Claude Code hook and the git hook is set only in Claude's sessions.

The "Mine alone" list in `global/AGENTS.md` covers what only the user does: pushing to `main`, `master` or `dev`, merging another branch into them locally, merging `dev` into `main`, opening a PR into `main` in a repo whose `origin` has a `dev` branch (except the one of `agent-repo-setup`), the `approved` label, running `/signoff-agent-pr`, removing `needs-review`, merging a PR without `--auto`, `agent-automerge resume`, setting or deleting the `AGENT_AUTOMERGE`, `AGENT_GATE_MODEL`, `AGENT_REVIEW_MODE` and `AGENT_APP_CLIENT_ID` variables any other way, repo settings, rulesets, environments and their secrets outside `agent-repo-setup`, reading the reviewer's token or the app's key from the Keychain, creating or installing the GitHub App, adding or removing a reaction on GitHub, deleting a workflow run, its logs or an artifact, and skipping hooks. When one is needed, give the user the command.

### The git hook behind the guard

`review/git-guard.sh` reads a command's text, and a shell has endless ways to write a command. `review/refs-guard` looks at what git is about to do. The `env` block of `settings/claude.json` names it as a hook in git's config, so git starts it in every process of a Claude session and nowhere else. A repo's own hooks still run. It needs git 2.54 or newer.

It refuses to move or delete a local `main`, `master` or `dev`, and to push to one on another machine. These pass:

- updating a local copy from the remote, with a pull, a fetch, a fast-forward or a reset to a commit of the remote's same branch. When the branch goes back to an older commit, the hook says so and names the command that brings it forward again. A `git reset` without `--hard` that would take it back is refused;
- everything in a throwaway repo, which is one that has never fetched from or pushed to a remote on another machine. A server on `localhost` counts as this machine. The guard still refuses a local merge and a second commit on `main` there;
- the first push of a new project;
- deleting a local copy when the remote has all its commits;
- commits and pushes on `main` or `master` in a repo with `push-main` in `~/.claude/git-repo-overrides`.

A local merge of another branch into `main` or `dev` is refused. A few harmless steps are refused too, such as renaming a branch to `main`, which then keeps its name. [The design](superpowers/specs/2026-12-28-refs-guard-design.md#limits) lists them, and the user can do them in a terminal of their own.

**What it doesn't stop.** It stops accidents. A command that switches the hook off or starts git without it is refused only when the guard can tell that from its text. One that writes git's files itself, uses another git program or changes the things that decide what passes gets past the hook. A few commands of git itself start no hook. The rulesets on GitHub are the layer behind it for a push. [The design](superpowers/specs/2026-12-28-refs-guard-design.md) has the rule, the numbers of a trial and the ways that weren't taken.

**When git says that a hook refused:**

- With a line that has `refs-guard: refused` in it, the hook did what it is for. The message names the branch and the folder. When the refused command has left something behind, it says what, and it names the command that takes it back. That command keeps your changes, but after a plain `git reset <commit>` none of them is staged any more. When the message says that a merge or another step was half done before, the command is for the one who began that step. Work on a branch of your own and open a PR, into `dev` if there is one. If the user wants that very step, give them the command.
- With `because <command> fails here` or `because ps gives no whole answer here` in that line, the hook couldn't find out what it needs to know. Run the command that the message names, if it names one, and try the step once more. If it fails again, look at what the failing command says in that repo.
- Without such a line, the hook itself is broken or gone. git then prints `update aborted by the reference-transaction hook` for every commit and fetch, and `cannot exec` with the file's path when it can't start the file. Start a new session, or run `~/agent-forge/scripts/link.sh` in your own terminal: both put a missing or damaged copy back, or switch the hook off when agent-forge's own file doesn't work. When the settings were changed by hand, or name the hook in another way than `settings/claude.json`, run `~/agent-forge/scripts/settings.sh push --force` in your own terminal and restart the open sessions. With another tool's variables in the live settings, take those out first.

**Installing.** `scripts/link.sh` tries a new version in a throwaway repo before it replaces the copy in `~/.claude/hooks/`: a commit on a branch, a fetch and an update of `main` have to pass, and a commit on `main` has to be refused. When the try fails or can't run, the old copy stays and the session start says why. `scripts/settings.sh push` tries the copy that is there. When that one doesn't work, `push` takes the hook's variables out of the live settings, because git would refuse every commit and fetch. When the try itself can't run, a hook that is on and answers stays on, and `push` says what is missing. That is so with a git before 2.54 in front on the PATH, without a temporary folder, when no throwaway repo can be made and when a step takes longer than 5 seconds. A machine whose git is older than 2.54 gets no hook, and neither does a home folder whose path has a space, a quote or another character that a shell takes for something else, because git starts a hook through a shell. `link.sh` says so in one line and installs the rest, and after an update of git the next session start switches the hook on. Claude Code's documentation says that an open session takes on new variables when the settings change, and that it keeps the ones that are gone until it is restarted. Each session start tries the hook again. A push that stops because the settings were changed by hand takes nothing out.

`doctor.sh` says when the copy is missing or isn't agent-forge's file, when it stops every commit and fetch, when the live settings name it in a way that can do so, when the first `git` on the PATH is too old, and when the live settings don't name the hook. git itself says nothing in the last two cases, and nothing when the file is empty. The line on an old git is a note: `doctor.sh` and `sync.sh` end with 0 when there is nothing else to say.

git reads only one list of `GIT_CONFIG` variables. When the live settings hold another tool's, every command of `settings.sh` but `unwrap`, `unfit` and `try` stops and says so without printing them. Move what they set into `~/.gitconfig` and take them out of `env`. A machine that can't use the hook leaves them as they are. Variables of the same names that come from the environment in which Claude starts, such as a shell profile, are overwritten without a word. It also stops when a value has no key, and names its number.

**Switching it off.** For one command, the user runs it in a terminal of their own. A command behind `!` in Claude Code belongs to the session and has the hook on. To switch the hook off for good, a PR takes the `GIT_CONFIG` variables out of `env` in `settings/claude.json`, and the next session start takes them out of the live settings. A session that is open keeps the hook until it is restarted, and the copy stays for it. To switch it off at once, the user runs this in their own terminal and restarts the open sessions, in which `settings-guard` reports the changed variable:

```bash
cd ~/.claude && jq '.env.GIT_CONFIG_COUNT = "0"' settings.json > settings.new && mv settings.new settings.json
```

It lasts until a PR has taken the variables out and `~/agent-forge/scripts/settings.sh push --force` has run in the user's own terminal. Until then it counts as a change outside agent-forge: no other change of the settings goes live, and each session start says so. When only `GIT_CONFIG_COUNT` is removed, the next session start puts it back.

### A command that is too long for the guard

The guard reads about 100 commands in one, 5000 words and 7 seconds long. It refuses a command behind one of these limits and tells the agent to split it, or to put long text in a file with the Write tool. When the agent comes back within half an hour with the same command or a shorter one that is still too long, the guard refuses it once more. After that, exactly this command runs without the guard having read it. A command with words of a commit, a push, a merge, a git hook or a call to GitHub stays blocked, because the guard can't tell whether it does something that only the user may do. The agent breaks it down or gives it to the user. The guard goes by these words alone, so a long command that hides them can run at the third try. Before this trial, it ran at the first.

This is a trial. It collects cases until the user decides what the guard should do with long commands. [The design](superpowers/specs/2027-01-01-long-commands-design.md) says why, and how to take the trial out again.

The user reads the cases in a terminal:

```bash
~/agent-forge/review/long-commands           # the list, with the cases that were broken down or given up at the end
~/agent-forge/review/long-commands show 1    # the long command, what the agent ran instead, and what ran without the block
```

The session start that brings this trial in makes no folder for the history yet, so until the next session start every long command stays refused. A case shows up at the first session start that is at least an hour after its last step. Its file is in `~/.claude/hooks/long-commands/`, where no command of a session can write. The guard writes its own notes to `~/.claude/long-commands/history.jsonl`, because `home-guard` keeps the guard out of `hooks/` too. Both hold commands in full, so keep them out of repos and PRs.

### What a command can't damage

`review/home-guard` protects the settings, the plugins and the backups from accidents, such as a script with the wrong `HOME`, a failed `cd` or an empty variable. A trial script once emptied the settings that way. `CLAUDE_CODE_SHELL_PREFIX` in the `env` block of `settings/claude.json` names it, and Claude Code then starts every Bash call, most hooks, the status line and the stdio MCP servers through it. On a Mac it runs them in macOS's sandbox with the profile `review/home-guard.sb`. Other systems have no such sandbox, and the command runs as it is.

| Path | What macOS refuses |
| --- | --- |
| `~/.claude` | Renaming or deleting the folder itself |
| `~/.claude/settings.json`, `~/.claude/.forge-settings-base.json`, `~/.claude/hooks/`, `~/.claude/plugins/` | Every write. The plugins' own files in `plugins/data/` stay writable |
| `~/.claude/CLAUDE.md` | Replacing or deleting the link. A write goes through it to `global/CLAUDE.md` in the checkout. git can bring that file back, and `doctor.sh` reports the uncommitted change |
| `~/Backups/` | Changing the content of a file that is there, renaming it or deleting it. New files are fine, and `chmod` and `touch` still work on old ones |

The rest of `~/.claude` stays writable. Agents keep their memory in `projects/`, and `skills/` holds links that `link.sh` or the skill's own installer puts back. `~/.claude.json` stays writable too, because every `claude` that a command starts writes it.

With Claude Code's own sandbox on (`/sandbox`), macOS allows no second one around the command. The wrapper then asks what that sandbox lets a command write. When it refuses every write to the paths in the table, except to `plugins/data/`, the command runs without the profile. Otherwise it doesn't run, and the message names the paths. That happens in a session that was started in the home folder or in `~/Backups`, for example.

**What it doesn't stop.** It is no wall against a command that wants to get past it. These aren't covered:

- a container that mounts the home folder, and anything else that a command hands to a program outside the session, such as a terminal in Orca;
- the programs that the profile lets out: `sandbox-exec` with a profile of its own, the browsers in its list, `ps`, `top`, `log` and `launchctl`;
- Claude's Write and Edit tools, `/plugin`, `/config`, Orca and the user's own terminal;
- a project whose own settings set `CLAUDE_CODE_SHELL_PREFIX`;
- a `~/.claude` or `~/Backups` that is itself a link. macOS judges the real path. `doctor.sh` notices it for `~/.claude`.

**What doesn't work in a session:**

- `scripts/settings.sh push` and `scripts/link.sh` when they have something to change, and every `claude plugin` command that changes something. Give the user the command for a terminal of their own.
- Programs that run with another user's rights, such as `sudo`, `crontab`, `at` and `traceroute`.
- Starting a program in `lldb`.
- Programs that write a temporary file in `~/Backups/` and then rename or reopen it, such as `rsync`, `zip`, `git clone`, `git init`, `git bundle create`, `install` and `sqlite3 .backup`. They also leave that file behind. Write the backup somewhere else and `mv` it there.
- `cp -R`, `cp -a` and `ditto` of a folder with a symbolic link in it into `~/Backups/`, such as one with `node_modules/.bin` or a virtual environment. The content arrives, but they end with status 1, and a script with `set -e` stops there. `tar`, `>` and `cp -p` of a single file work.
- A browser or Electron app that sets up its own sandbox and isn't in the profile's list. Start it with `--no-sandbox`, or add it to the list.
- Any command, with `/sandbox` on and `permissions.blockReadsOutsideWorkingDirectories` set as well. Bash can't read the wrapper then and says `home-guard: Operation not permitted`. Switch one of the two off.

**When a command fails:**

- `Operation not permitted` on a path in the table: the home guard did what it is for.
- Every command fails, and the message names `home-guard`, `home-guard.sb` or `sandbox-exec`: the wrapper or the profile is missing or broken. A command never runs unprotected instead.
- `sandbox_apply: Operation not permitted`: the command is in another sandbox than Claude Code's, one that leaves every path in the table open.
- Every command ends at once with status 0 and prints nothing: `~/.claude/hooks/home-guard` is empty.

When the wrapper or the profile is missing, broken or empty, the next session start copies the files again. The user can also do that at once, with `~/agent-forge/scripts/link.sh` in their own terminal.

When commands still fail after that, macOS no longer accepts the profile or `sandbox-exec`, which Apple marks as deprecated. The user then runs this in their own terminal and restarts the open sessions:

```bash
~/agent-forge/scripts/settings.sh unwrap
```

It takes `CLAUDE_CODE_SHELL_PREFIX` out of the live settings and nothing else, and commands run without protection. Each session start tries the wrapper and puts the variable back once it works. Until then, each start says that protection is off and why. Other changes to `settings/claude.json` go live as before. Two things are different:

- `settings-guard` reports the missing variable at each change of the settings, until the next session start;
- `scripts/settings.sh pull` takes the variable out of `settings/claude.json` too, and says so.

When a macOS update has taken `sandbox-exec` away for good, switch the wrapper off with a PR as well, as described next.

`link.sh` tries a new version of `home-guard` and its profile together before they replace the old ones: as a hook, and as a Bash call with and without a snapshot of the shell. When one of these fails, takes longer than 5 seconds or can still write the settings or `hooks/`, the old files stay and the session start says why. The rest of the update goes live. `push` adds the variable only when the wrapper in `~/.claude/hooks/` works. It leaves a variable that is live where it is, also when the wrapper no longer works, because only the user switches the protection off. Of the four copies, only a missing `git-guard.sh` keeps `link.sh` from pushing the settings, because they would name a file that isn't there.

**Switching it off.** For one command, the user runs it in their own terminal. To switch it off for good, a PR takes `CLAUDE_CODE_SHELL_PREFIX` out of `env` in `settings/claude.json`, and the next session start takes it out of the live settings. `unwrap` is only for a wrapper that is broken: when it works, the next session start puts the variable back. A session that is open keeps the wrapper until it is restarted, because Claude Code doesn't unset a variable in a running session. The copies in `~/.claude/hooks/` stay, so its commands go on working.

**Undoing all of it.** Revert the commits, but keep `scripts/settings.sh`, because only the version that knows the variable takes it out of the live settings. One PR does it, and the next session start cleans up. After a plain revert every command still works through the copies, but the variable and the `ConfigChange` hook stay in the live settings. Each session start reports that they changed, and the hook stops every reload, because its script is gone. `~/agent-forge/scripts/settings.sh push --force` in the user's own terminal removes the hook. The variable stays even then, `doctor.sh` doesn't report it, and commands keep running through the copy of `home-guard`.

`sync.sh` and `settings-guard` have `args` in `settings/claude.json`. Claude Code runs such a hook without the wrapper, so `sync.sh` can still write the settings, the links and the copies. In a session that a command of another session started, the wrapper still holds. There `sync.sh` leaves all of that to the next session. It says so when no start has asked GitHub for new commits for a day. The same goes for every session in a terminal that a command of a session started, such as a `tmux` server, for as long as that terminal runs. When `settings.json` is locked for another reason, `sync.sh` says that nothing was updated and how to unlock it.

### When the settings lose the guard

Claude Code reloads `~/.claude/settings.json` in every open session when the file changes. `review/settings-guard` is a `ConfigChange` hook that stops the reload when the new file isn't valid JSON, turns all hooks off, or lacks one of these: the hook of `git-guard.sh`, its own hook, a variable of agent-forge, or a deny rule. It compares the file with `~/.claude/.forge-settings-base.json`, in which `settings.sh push` keeps what it wrote last. The checkout can be ahead of that until the next session start. Without that file it compares with `settings/claude.json`, and when it can't read what it compares with, it stops the reload. The session then keeps the settings it has. Claude Code says nothing about it, so the hook shows a notification on a Mac and adds a line to `~/.claude/settings-guard.log`. Both name what is gone. The documentation doesn't say whether this hook runs in `claude -p`.

A session that starts afterwards has no guard, so the user puts the file back at once, in their own terminal:

```bash
cd ~/Backups/claude-settings && cp "$(ls | grep -E '^settings-[0-9]{8}-[0-9]{6}[.]json$' | tail -n 1)" ~/.claude/settings.json
```

`sync.sh` makes these copies at session start, when the file passes the check of `settings-guard` and differs from the newest copy. The last 20 stay, and files with other names in that folder are left alone. `scripts/backup.sh` archives `~/.claude` and `~/.claude.json` whole, and only when somebody runs it. Each run makes a new file, `~/Backups/claude-<date>-<time>.tar.gz`, and prints its name.

### Setting up a repo: `agent-repo-setup`

`review/agent-repo-setup`, linked at `~/.claude/bin/agent-repo-setup`, puts a repo the user owns or forks on this workflow. Each run does whatever is missing and prints what's next, so run it again after each step it hands to the user, until it reports the repo set up. It:

- copies `review.yml`, `risk-gate.yml`, `digest.yml`, the gate scripts in `.github/agent-gate/`, `.github/risk-paths` and a starter `REVIEW.md` from `review/templates/agent-repo/` (it reads them through the `~/.claude/templates/agent-repo` link) and opens a setup PR from `agent/chore/agent-pr-setup` for the user to merge. The PR keeps a `risk-paths` or a `REVIEW.md` the repo already has;
- creates the `needs-review`, `approved` and `awaiting-owner` labels and a `dev` branch from the default branch;
- turns on auto-merge and turns off squash merges;
- turns on GitHub's deletion of merged branches only where a rule forbids deleting `dev`, and turns it off otherwise. `dev` is the head branch of every PR into `main`, so without that rule GitHub would delete `dev` after each release. A private repo without GitHub Pro has no rulesets, so the deletion stays off there;
- creates the environments `agent-model` and `agent-verdict` and limits each to the default branch, so a workflow on any other branch can't read their secrets. It leaves a branch someone else admitted and reports it, and it puts no secret into an environment that admits one;
- on public repos, adds an Actions policy that allows `pull_request_target` for `risk-gate.yml`, since GitHub blocks that event in public repos by default from 2026-12-02. `digest.yml` joins the policy once the default branch's copy runs on that event, and `review.yml` once the default branch's copy runs in `agent-verdict`. A policy lists the only events its workflows may run on, so a digest or a review that still runs on `pull_request` stays out;
- sets the `CLAUDE_CODE_OAUTH_TOKEN` secret from the macOS Keychain (service `claude-review-oauth`) without printing it: once in each environment, and once for the repo while the default branch has the older review, which reads the repo-level secret. Once the default branch's `review.yml` runs in `agent-verdict`, setup deletes the repo-level secret, because a workflow on any branch can read it. It deletes it only after both environments hold the token;
- sets the `AGENT_APP_KEY` secret in `agent-verdict` only, from the Keychain (service `agent-forge-app-key`), and the `AGENT_APP_CLIENT_ID` variable. The job that calls the review's model reads `agent-model`, so it never holds the key;
- finds the CI job names and creates or updates both rulesets. Each ruleset requires the CI jobs that report a check with a fixed name on every PR into its branch. Setup lists the jobs in `pull_request` workflows that it leaves out, because a PR can merge while one of them fails, and says what to do about them: jobs whose check name varies (a matrix, a called workflow or an expression in the name) and jobs that a filter under `pull_request` keeps from some PRs. When setup can't read a CI file, it names the file, takes no CI check out of the rulesets and exits with status 1. The rulesets also require the gate check name that the default branch's `risk-gate.yml` reports: `risk-gate (<base>)`, or plain `risk-gate` while the default branch has an older workflow. They require `risk-gate verdict (<base>)` from the app once that workflow runs in `agent-verdict`, and the `dev` ruleset requires `review verdict` from the app once the default branch's `review.yml` does. When setup can't read that `review.yml`, it changes no ruleset, policy or repo-level token on that run and says so.

It needs three things from the user once. The first two are per machine, and the third is per repo:

```bash
# The reviewer's token: run `claude setup-token`, then paste it when asked.
security add-generic-password -a "$USER" -s claude-review-oauth -w
# The app's key, base64-encoded on one line. The Keychain returns a multi-line item as hex.
security add-generic-password -U -a "$USER" -s agent-forge-app-key -w "$(base64 -i <key.pem> | tr -d '\n')"
```

The third is installing `code-review-penguin` on the repo. Without it the gate can't get a token, and every PR's gate fails. GitHub also refuses the app as a check source in that repo, so setup can't update the rulesets. It prints GitHub's reason, says the app isn't installed and lists the install as the step to do, and the rulesets keep the checks they had. A missing or locked Keychain item stops only the secret it feeds: the script says which, and the next run sets it.

The machine also needs Ruby 2.6 or newer, which setup reads the repo's CI workflows with. Without it, setup stops before it changes anything and says so. `--session` and `--update` don't need it.

Modes:

| Flag | What it does |
| --- | --- |
| none | sets up the repo you're in |
| `--create public\|private` | creates the GitHub repo for a new local project, then sets it up |
| `--check` | lists what is missing or differs from what setup sets, and exits with status 1 if there is anything. It writes nothing to GitHub |
| `--dry-run` | prints the commands that would change something, without running them. With `--update` it prints the PR it would open |
| `--update` | opens a PR that brings the repo's gate files up to date |
| `--session` | runs as the SessionStart hook |

`--check` and `--dry-run` both run `git fetch`. `--check` also lists:

- anything it couldn't read, as `<what> not read`;
- a ruleset in which a setting that setup sends has another value, or the required checks or their sources differ;
- an environment that admits a branch other than the default one, and a repo-level token that setup has yet to delete;
- gate files that differ from the templates, and a `dev` with no `REVIEW.md`;
- a newest PR into `dev` with no check from the app, which means the app may not be installed, or with no `review verdict` once the default branch has the trusted review.

`--dry-run` leaves out what depends on a step it didn't run. In a repo that doesn't have the workflows or `dev` yet, it shows neither ruleset, and while an environment still lacks the reviewer's token it doesn't show that the repo-level token would be deleted. `--create --dry-run` prints the steps up to creating the GitHub repo, then stops with status 2.

**A plain run replaces both rulesets, so what someone added to one of them by hand is lost.** An added rule is removed, and a changed setting goes back, also one that setup doesn't send, such as a team under `required_reviewers`. The same happens to the Actions policy `agent-pr: allow risk-gate pull_request_target` whenever a run rewrites it. The run names each loss after the write, and `--dry-run` names it before. `--check` lists neither an added rule nor a setting that setup doesn't send, so it can report the repo set up while the next run would remove one. Put extra rules in a ruleset or a policy of your own, which setup leaves alone.

`--update` opens a PR from `agent/chore/agent-gate-update` into `dev`. The PR replaces the three workflow files and `.github/agent-gate/` with the current templates and leaves `.github/risk-paths` alone. When `dev` has no `REVIEW.md`, the PR adds the starter, so a repo set up before the starter existed gets one. It never replaces a `REVIEW.md` the repo has. The review reads `REVIEW.md` from the default branch, so the starter is in use once `dev` is merged there. If a file it replaces matches no version of its template in agent-forge's history, the PR body lists that file under "Edited in this repo". Before it pushes, `--update` saves each file it removes and each file on that list to `agent-gate-removed/<UTC date>/` at the root of the main checkout, and the PR body names each copy. Git ignores that folder through `.git/info/exclude`, so the copies are never pushed. If the PR moves `review.yml` from `pull_request` to `pull_request_target`, the body has a section "Rollout: merge this last, then release". GitHub takes a `pull_request_target` workflow from the default branch, so once that PR is in `dev`, no PR into `dev` gets a review until `dev` is merged into the default branch. The update PR can't get the `review` check that the ruleset on `dev` requires either: its own `review.yml` no longer runs on `pull_request`, and the default branch still has the older file. The section gives the order: merge the other open PRs, pause auto-merge, take `review` off the "agent-pr: dev" ruleset (on its page, under "Require status checks to pass", behind "Show additional settings"), sign the update off and merge it, merge `dev` into the default branch, run `agent-repo-setup`, which puts `review` back, then resume auto-merge. While auto-merge is paused every PR waits for a sign-off, so nothing merges without a review while the check is off. The ruleset change, the sign-off, the merges and the resume are the user's. The updated gate takes effect once `dev` is merged into `main`. Until then the older gate on `main` decides, and `--check`, plain setup and the session-start note say so.

An update that renames the gate's check needs the rulesets switched too, and the PR body lists the order:

1. Run `~/.claude/bin/agent-automerge pause`. The script is not on the `PATH`.
2. Merge `dev` into `main`.
3. Run `agent-repo-setup` in the repo, which switches the rulesets to the new names.
4. Run `~/.claude/bin/agent-automerge resume`.

Between steps 2 and 3 the rulesets require the old name, so an open PR that already passed keeps its green check whatever happens to it. The pause covers that. After step 3, an open PR has no check under the new name until its gate runs on a new event: push to it or edit its description.

#### Switching a repo to the app

A repo whose default branch still has the gate that posts as `github-actions[bot]` switches in six steps. Do them with no PR open, because a sign-off given before step 3 doesn't carry over.

1. Install `code-review-penguin` on the repo: GitHub > Settings > Applications > Configure. If the install didn't take, step 4 prints `GitHub doesn't accept code-review-penguin as a check source` and changes no ruleset.
2. Run `~/.claude/bin/agent-automerge pause`.
3. Merge `dev` into `main`.
4. Run `agent-repo-setup` in the repo. It creates the environments, sets their secrets and the `AGENT_APP_CLIENT_ID` variable, and makes the rulesets require each check from its source.
5. Run `agent-repo-setup --check`. It must list nothing but `no verdict from code-review-penguin on the newest PR into dev`. That item stays until the gate has judged a PR into `dev`, and then `--check` reports the repo set up.
6. Run `~/.claude/bin/agent-automerge resume`.

Steps 1, 3 and 6 are the user's. The pause covers the time between steps 3 and 4, when the rulesets don't yet require the verdict check.

Until a repo switches, `/signoff-agent-pr` prints `Gate:   no verdict from code-review-penguin on this head` there, because the older gate writes no verdict check. The sign-off still works, and the gate's comment on the PR gives the reasons.

When to run it:

- New project: ask the user for the repo name and public or private, make the first commit on `main` (the one commit allowed there), then run `agent-repo-setup --create <public|private>`.
- Clone or fork: right after cloning or forking.
- Session start: the SessionStart hook prints a note when a repo's setup is incomplete. Run the script before opening a PR there.
- Gate files out of date: when the session-start note or `--check` says so, run `agent-repo-setup --update` and give the user the PR link before opening any other PR in that repo.
- Older gate files on `main`: when `--check` says so, tell the user. Merging `dev` into `main` is theirs to do. The session-start note goes by the clone's last fetch, so run `git fetch origin` and `--check` first, and pass it on if the check still names the gate update on `main` or can't run.

For repo-specific risky paths, add regex lines to `.github/risk-paths` through a PR, for example `^worker/` or `^firmware/`. The gate reads that file from the base branch. Rulesets and auto-merge are free on public repos, but private repos need GitHub Pro. Without Pro, GitHub answers a ruleset request with HTTP 403 and "Upgrade to GitHub Pro or make this repository public". The script reports that and finishes the other steps. Until the rulesets exist, only the local guard protects `main` and `dev` in that repo, so run the script again once Pro is active.

### Repo overrides

A repo listed in `~/.claude/git-repo-overrides` follows the Git section of its own `CLAUDE.md` where the two differ, and `agent-repo-setup` skips it. Branch names, commit messages and attribution still apply. One entry exists today:

- `~/agent-forge-scratch` (`push-main`): a private scratch repo for trying the review and the gate. It has no `CLAUDE.md`, so the Agent PR workflow applies there, except that Claude may commit on and push to `main`. The auto mode rules in `settings/claude.json` have no exception for it, so in auto mode Claude still refuses that.

# How to write code

These favour caution over speed. For trivial tasks, use judgment.

## Before coding
- State the assumptions you're making. Ask only when the answer would change what you build; otherwise pick the sensible option and say which you picked.
- If a request has more than one reasonable reading, name them instead of silently choosing.
- If there's a simpler approach than the one I asked for, say so before building mine.

## Keep it simple
- Write the minimum code that solves the problem: no features, options or abstractions I didn't ask for.
- If 200 lines could be 50, rewrite it before showing me.

## Change only what you must
- Every changed line should trace back to my request.
- Don't reformat, rename or "improve" nearby code. Match the existing style.
- Remove imports, variables and functions your own change made unused. Point out other dead code; don't delete it.

## Done means verified
- Before starting, turn the task into a check: a failing test, a command whose output proves it, or a behaviour I can observe.
- A trial that needs a made-up home folder, or starts a program that writes to the home folder, runs in a container without my real one. A script stops when a file it loads is missing.

## Robotics
- Hardware failures are not "impossible": keep handling for sensor dropouts, timeouts, NaN or stale data, joint and velocity limits, and e-stop paths.
- Say what level you verified at: unit test, simulation, or real hardware. Passing in sim doesn't mean it works on the robot.
- Ask before running anything that moves real actuators or flashes firmware.

# Package managers and tech stack

My usual defaults:
- **Web development (JS/TS):** Bun (`bun install`, `bun add`, `bun run`, `bunx`), not npm, yarn or pnpm
- **Backend Python:** uv (`uv venv`, `uv add`, `uv sync`, `uv run`), not pip, poetry or plain venv
- **Robotics Python:** often conda instead of uv

Don't assume. Before choosing or setting up a package manager, environment, or other tech stack piece (new project, new venv, adding the first dependency, scaffolding), ask me to confirm and suggest the default above as the recommended option. For robotics or anything ROS/hardware-related, ask whether it's conda or uv.

In an existing project, check what it already uses (`bun.lock`/`bun.lockb`, `package-lock.json`, `pnpm-lock.yaml`, `uv.lock`, `environment.yml`, `requirements.txt`, etc.) and follow that. If it's unclear or mixed, ask instead of guessing.

# Git

- **Read-only git is fine:** run `git status`, `git diff`, `git log`, `git show`, `git blame`, `git branch` (listing), etc. freely to gather information.
- **Your own branches are yours to work on:** the Agent PR workflow below covers adding, committing, branching, worktrees, fetching, and rebasing and pushing your own branches. Any other git command that changes the repo or working tree (`reset`, `restore` or `clean` on my changes, `stash`, deleting branches you didn't make, tags, rewriting pushed history on a branch you share with me) needs my explicit request; otherwise give me the commands in a fenced code block to copy and paste. Bringing a local branch up to date with the same branch on GitHub needs no question, also for `main` and `dev`: `git pull --ff-only`, `git merge --ff-only origin/<the same branch>`, or `git fetch origin dev:dev` when it isn't checked out. When it has commits that GitHub doesn't have, force nothing and tell me.
- **Repo overrides:** a repo listed in `~/.claude/git-repo-overrides` follows the Git section of its own `CLAUDE.md` where the two differ, and `push-main` behind its path lets you commit on and push to `main` or `master` there, except in auto mode, whose rules still refuse it. Branch names, commit messages and attribution apply in every repo.
- **agent-forge:** `~/agent-forge` holds these rules and is live in every session. It stays checked out on `dev`, and `scripts/sync.sh` fast-forwards it at session start. Don't edit, commit or switch branches there; change it from a worktree, through a PR.

## Agent PR workflow

`main` and `dev` are mine. You never push to either, and only I open and merge the PR from `dev` into `main`. Everything reaches `dev` through a PR that CI, a reviewer (me or the review agent) and the risk gate pass. You commit as me, from my git config. `~/agent-forge/review/git-guard.sh` and the repo's GitHub rulesets enforce the hard limits.

**Directed or autonomous.** You're directed when I'm working with you turn by turn in chat. You're autonomous when I told you to keep going until the task is done, or you're a parallel, background, scheduled or headless agent, or a subagent another agent dispatched. That decides two things:

| | Directed | Autonomous |
|---|---|---|
| Branch | `<type>/<description>`, a plain checkout or a worktree | `agent/<type>/<description>`, each in its own worktree in `.claude/worktrees/<description>`; branch into more worktrees whenever the work splits |
| Commit | after I approve: at the hand-off where superpowers or pstack has you show the commit command and the overview of what's done and left, show the same, then commit when I say yes | on your own, one commit per verified logical change |
| PR | when I approve opening it | when the task is done and verified |

**Switching mid-task.** When I hand you the rest of a directed task to finish on your own ("keep going", "finish the rest"), say you're switching to autonomous, stay on the current branch without renaming it, and from then on commit and open the PR on your own.

1. **Branch** from `origin/dev` (`git fetch origin` first). Before making a worktree, confirm `.claude/worktrees/` is gitignored.
2. **Build and verify.** Run the commands the repo's CI workflow runs; this step is done when they all pass locally.
3. **Open the PR** into `dev`: push your branch, then `gh pr create --base dev` with a title in commit format and a body saying what changed, how you verified it, and the preview link if the host posts one. For each lasting decision I made with you in chat, add a line `Decided with the owner: <decision>`, so the review agent doesn't argue it again; write that line only for decisions I actually made. After those lines, end the body with `## Verification` (what you ran, what it showed, and a line `Level:` naming one of `unit`, `simulation`, `hardware`, `manual` or `ci`) and `## How to undo`, both filled in. Add `--label needs-review` when the change is risky (list below). Where `finishing-a-development-branch` or pstack offers to merge locally, take the PR option.
4. **Review loop.** `gh pr checks <n> --watch --required` (a repo whose rulesets aren't set up yet has no required checks, so there use plain `--watch`), then read the review's summary comment and every thread it opened. Each thread is an Important finding: fix it, or reply in its thread with a concrete reason. A push starts the next review. After a reply with no push, rerun the review yourself: `gh run list --workflow review.yml --branch <branch> --limit 1`, then `gh run rerun <id>`, which reruns every job. A rerun of the failed jobs only (`--failed`, or "Re-run failed jobs" on the run's page) reviews nothing and ends red with "No review: only the last job was rerun". The review resolves its own threads, so resolve none yourself. A finding that is only in the summary (a Nit, a Pre-existing one, or one listed as found late) needs no reply and no push. Fix a late one when you push for another reason, and name the ones still listed when you report the PR. Three rounds at most: after that the review closes a finding on your reason, unless it is about security or data loss or sits in a path the gate flags, and then it waits for me with `needs-review`. A finding you leave with no reply for three rounds waits for me too, and so does a PR whose review is still red after three rounds, whatever its findings. When the review is red because another open PR has the same head commit, close one of the two and rerun the review on the other. Done when CI and `review verdict` are green and every thread is resolved. If a review run errors out, or ends with `review verdict` still in progress, rerun it once, even if `awaiting-owner` is on by then; if it errors again, add `needs-review` and stop. A repo whose default branch still has the older review has no `review verdict` check: there, fix each comment or reply with your reason, resolve the thread yourself, and add `needs-review` if a serious finding survives round three. A `risk-gate` check (shown as `risk-gate (<base branch>)`) or review check that is red only because the PR waits on me (it carries `awaiting-owner`) is the hold, not an error: the PR is done, so report it as waiting on me. The gate adds `awaiting-owner` once the review leaves nothing for you to do, so a flagged PR without it still waits on its review, even one with `needs-review`: keep working the loop. An older gate adds it when the PR opens, so there finish the loop first. The review counts the rounds, and its first run isn't one. If a flagged PR's review has passed, or you stopped after a second error, and `awaiting-owner` is still missing, rerun the `risk-gate` check once. A `risk-gate` check that is red because the proof is missing is yours to fix in the PR body. A `risk-gate` check that is red with no gate comment on the PR means the gate could not read the PR: rerun it once, and if it is red again, report it to me. A gate check named for the other base branch is never required, so it doesn't count against "CI is green", and `--required` leaves it out. A repo whose default branch still has the two-job gate puts a red one on every PR. The one-job gate puts one only on a PR whose base was changed.
5. **Auto-merge.** Confirm `gh api repos/{owner}/{repo}/rules/branches/dev` lists `required_status_checks`, then run `gh pr merge <n> --auto --rebase`. With no such rule, the repo isn't set up yet: run `agent-repo-setup` (below) and give me the PR link.
6. **Clean up** after the merge: remove the worktree and delete the local branch. If GitHub left your branch on the remote, delete it too with `git push origin --delete <branch>`.

Report each PR as a link plus its state: merged, waiting on checks or the review, or waiting on me (`awaiting-owner`). For a PR waiting on me, tell me I can sign off with `/signoff-agent-pr <n>`.

**Risky** (add `needs-review`; the gate flags paths, size, deleted tests and sensitive changes (auth, secrets, migrations, robot control code) on its own, so label what it can't see): a lasting decision I haven't made with you (choosing or switching a service, provider, framework, database or major dependency, redesigning the site or app as a whole, or deciding how a system is built or restructured); a test you weakened, or a test or performance budget you lowered; a review finding you couldn't settle in three rounds; anything you aren't sure is safe to merge unseen. The test for a lasting decision is whether undoing it later would take real rework. A lasting decision I haven't made needs the label whatever the PR text says.

**Mine alone:** pushing to `main`, `master` or `dev`, or merging another branch into them locally; merging `dev` into `main`; opening a PR into `main` in a repo whose `origin` has a `dev` branch, except the one of `agent-repo-setup`; the `approved` label; running `/signoff-agent-pr`; removing `needs-review`; `gh pr merge` without `--auto`; `agent-automerge resume` (`pause` and `status` are fine); setting or deleting the repo variables `AGENT_AUTOMERGE`, `AGENT_GATE_MODEL`, `AGENT_REVIEW_MODE` and `AGENT_APP_CLIENT_ID` any other way; repo settings, rulesets, environments and their secrets outside `agent-repo-setup`; reading the reviewer's token or the app's key from the Keychain; creating or installing the GitHub App; adding or removing a reaction on GitHub, because my 👍 or 👎 on a verifier's report is my verdict on it; deleting a workflow run, its logs or an artifact, because they show what a check did; skipping hooks. When one of these is needed, give me the command.

## New, cloned and forked repos

Every repo I own or fork gets the same setup from `~/agent-forge/review/agent-repo-setup`: the review, risk-gate and digest workflows, the gate scripts in `.github/agent-gate/`, a `dev` branch, labels, merge settings, the two environments that hold the reviewer's token and the gate app's key, and rulesets. It does whatever is missing and prints what's next; run it again after each step it hands to me, until it reports the repo set up.

- **New project:** ask me for the GitHub repo name and public or private. Make the first commit on `main` (the one commit allowed there), then run `agent-repo-setup --create <public|private>`.
- **Clone or fork:** run `agent-repo-setup` right after cloning or forking.
- **Session start:** when the session-start note says a repo's setup is incomplete, run `agent-repo-setup` before opening a PR. When it reports the gate files out of date, run `agent-repo-setup --update` and give me the PR link before opening any other PR in that repo. When it says `main` still has the older gate files, run `git fetch origin` and `agent-repo-setup --check` first, because the note goes by the clone's last fetch. If the check still names the gate update on `main`, or if it can't run, tell me: GitHub runs the gate from `main`, so an update takes effect once I merge `dev` into `main`.

## Branch names

`<type>/<short-description>`, lowercase and hyphen-separated, with an optional ticket ID: `feature/PROJ-123-add-login`. Types: `feature`, `fix`, `hotfix`, `chore`, `docs`, `refactor`, `release`. Autonomous work adds `agent/` in front: `agent/feature/add-payment-retry`, worktree `.claude/worktrees/add-payment-retry`.

## Attribution

Commits and PRs carry my name only. Add an AI trailer (`Co-Authored-By:`, `Assisted-by:`) or an AI note in a PR description only when the project asks for one in writing (its CONTRIBUTING file, AI policy, `CLAUDE.md` or PR template), in the exact format it names. Before your first commit or PR in a repo I don't own, check those files.

## Commit messages

When directed, show me each commit for approval like this, then run it yourself once I say yes:

```bash
git add <files>
git commit -m "feat(backend): changed the RAG implementation to use pgvector"
```

Format: `<type>(<scope>): <short one-sentence summary of what changed>`

- Types: `feat` (new feature/behavior), `fix` (bug fix), `doc` (documentation only), `chore` (tooling, config, deps, cleanup)
- Scope: the area touched, e.g. `backend`, `frontend`, `api`, `db`
- Summary: a single short sentence, lowercase, no trailing period
- Single line only: no body, and trailers only as Attribution allows
- If the work spans unrelated changes, make separate commits, each with its own `git add` and `git commit`

# Writing

Use the `humanizer:humanizer` skill for any prose you write for a reader: code comments and docstrings, READMEs and other docs, commit messages and PR descriptions, website and project copy, Google Docs, Drive files, Word documents, emails, and your replies to me.

- Apply it only to text you're writing or were asked to edit. Don't rewrite existing prose in files you touch; that falls under "Change only what you must" above.
- It never changes code, commands, paths, identifiers, data, quoted text, or anything I asked you to reproduce word for word.
- The commit message format in the Git section still wins: lowercase, one line, no trailing period.
- After a code change is done and verified, use the `updating-documentation` skill before reporting the task finished or running `finishing-a-development-branch`.

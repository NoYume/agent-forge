# A git hook behind the guard

Short design for `review/refs-guard`, a script that git itself starts in Claude's sessions. It refuses a command that moves or pushes `main`, `master` or `dev`.

## Why

`review/git-guard.sh` reads a command before it runs and decides by its text. A shell has endless ways to write the same command, so the guard knows only those that someone has met. Each new rule also risks refusing an ordinary command.

git knows what a command really does. However a commit on `main` was written, git is about to move `refs/heads/main`. Since version 2.54 git can start a hook that is named in its config, and one of its hooks runs before any branch moves.

Daniel wanted proof before a second layer was built. A trial on 2026-12-28 ran 371 ways to move or push the three branches, in containers without a network, and compared all branches before and after:

| Active | Of the 371 commands, moved or pushed `main`, `master` or `dev` |
| --- | --- |
| Neither guard nor hook | 347 |
| The guard | 240 |
| The hook | 9 |
| Both | 7 |

Many of these commands are variants of one gap, so 240 is no count of separate holes. The commands aren't listed here, because the repo is public and the guard lets many of them pass.

## Goals

- An agent that commits, merges, resets, rebases or pushes to one of the three branches by accident is stopped, however it wrote the command.
- Ordinary work is never refused. Updating a local `main` or `dev` from the remote is ordinary work.
- A fault in the hook never leaves the sessions unable to commit or fetch.
- When the hook is off, the session start says so.

## Not in this change

- What only the guard can judge: merges and labels on GitHub, settings and skipped hooks. The guard stays in front.
- Daniel's own terminal and other harnesses. The hook is set only in Claude's sessions.
- A command that sets out to get around the hook.

## What would make it a failure

- An agent's ordinary command is refused, so agents learn to work around the hook.
- A broken file stops git in every session, and the repair needs git.
- It is off for weeks and nobody notices.
- A rebase takes so long that it's in the way.

## Approaches

### How git learns of the hook

1. **Variables that hold git settings, in the `env` block of the settings (chosen).** `GIT_CONFIG_COUNT` and its keys reach every process that a session starts and nothing outside it. git runs the hook besides the repo's own hooks.
2. **`GIT_CONFIG_SYSTEM`.** It puts a file in the place of git's system config. Homebrew's git names its credential helper there, so a push would lose its login. In the trial it closed nothing more once the guard was active too.
3. **`core.hooksPath` in the global config.** It takes the place of each repo's own hooks, and it would hold in Daniel's terminal too.

### Where the file lies

1. **A copy in `~/.claude/hooks` that was tried first (chosen).** It lies beside the guard and the home guard, which are copies too, and the home guard keeps a session's commands from changing it. The hook in use changes only after a real run of the new file, and another branch in the live checkout doesn't reach it.
2. **A link into the checkout.** Every merge into `dev` would be live in every session without a try. git takes an error in a hook for a refusal, so one bad line would stop every commit and fetch.

## The rule

git starts the script before it moves branches (`reference-transaction`) and before a push (`pre-push`). It refuses when `main`, `master` or `dev` would move or go away, or would be pushed to on another machine. The names count with capitals too, because a Mac keeps `Main` and `main` in one file. A git server on this machine, at `localhost` for example, isn't another machine, and a push to it passes. For a push into a folder it asks the repo in that folder, because there a branch moves. It looks for that repo where git does, so a push to `../x` asks `../x.git` when `../x` is no repo. git starts the hook only once it has found the repo itself. When the hook can't find one, it has read the address in another way than git, and it refuses the push.

A push with `--mirror` also deletes each branch on the other side that is missing here, and git doesn't tell the hook which ones. The hook sees from the words of the git process, or from the remote's `mirror` setting, that the push is one. Then it asks the remote for the three branches and refuses the push when one of them is missing here. When `ps` doesn't give it the whole command, or `git config` ends with an error, any push may be one, so it asks then too.

These are the exceptions. In the trial the rule without them stopped `run-setup.sh` after 3 seconds.

| What passes | Why it has to |
| --- | --- |
| Everything in a throwaway repo. A repo counts once it has a remote on another machine and has fetched from it or pushed to it | Tests and trials commit on `main` all day. Many of their repos carry a made-up GitHub address, so the address alone doesn't make a repo count. In a worktree of a bare repo it does: a `git clone --bare` takes the remote's branches for its own and leaves no other trace of the fetch |
| An update: the branch goes to the newest commit that the same branch has on a remote on another machine. It may also go to an older one of that branch when no commit is lost, which means that there was no such branch here or that the remote's same branch has its old commit. When the branch goes back that way, the hook says so in one line and names the command that brings it forward again. A `git reset` without `--hard` can't take it back: an agent undoes a commit with it, and after a refused commit it would stage the files of one of the remote's. A commit that was just fetched from the branch by the remote's address counts too, and so does the remote's `HEAD` for the branch that it stands for. Of such an address the hook compares the owner and the repo's name and not the host, because the host can be an alias from the ssh config. A `main` that tracks a branch of another name follows that one, as long as this clone knows no `main` of that remote. A `main` that tracks the `main` of a remote in a folder follows that one too | `git pull`, `git merge --ff-only origin/dev`, `git fetch origin dev:dev`, `git reset --hard origin/main`. A build tool sets a fresh clone to an older commit, and another agent's fetch can move the remote's branch on during a merge |
| The first push of a new project, while the branch isn't on the remote yet and no remote counts | A new project starts with a commit and a push on `main` |
| Deleting a local branch when the remote's same branch has all its commits | `git branch -D dev` and then `git switch dev` is how a stale copy is renewed |
| Packing: git's cleanup removes the file of each branch that it has packed | It looks like a deletion, and it runs by itself after many commands |
| `main` and `master` in a repo with `push-main` in `~/.claude/git-repo-overrides` | The guard has the same exception. It never covers `dev` |

A local merge of another branch into `main` or `dev` is refused. Daniel's rule is that everything reaches `dev` through a PR.

The hook finds the overrides file from its own place: the installed copy lies in `~/.claude/hooks`, so the file is one folder up. No variable can name another file. The tests install the hook into a made-up home folder and need no variable either.

## What a refusal says

It names the branch and the folder, and tells the agent to work on a branch of its own and open a PR, into `dev` if there is one. git asks the hook late, so a refused command can leave something behind. The message says what, and it names no command that throws away staged work without saying so:

| What the command left | What the message says |
| --- | --- |
| A merge, rebase, cherry-pick, revert or `git am` that is half done | git's own command that ends it, such as `git merge --abort`, and that what was resolved by hand goes with it. After a refused commit or `--continue` the step was half done before, so the message says that this is for the agent that began it. A rebase can begin on another branch than the one it names, so the message also says on which one the agent is then |
| A half-done step that isn't the refused command's own, in this folder or in the one that a push goes to | Nothing about it, because ending it could throw away somebody else's work |
| The agent's changes put away, after a merge or rebase with `--autostash` | Where they are, and the commands that end the merge or rebase and bring them back with what was staged. git's own `--abort` would bring them back too, but it loses a version that was staged and then changed again |
| A rebase that is done but still open, when `git rebase --update-refs` was to take one of the three branches along | The agent's own branch is rebased, and `git rebase --quit` closes the rebase and keeps everything. With `--abort` the later changes would be lost |
| The files of another commit, after a fast-forward, a `reset --hard`, a `checkout -B`, a `switch -C` or a single revert | `git read-tree -m -u <commit> HEAD` with the full id of that commit. It brings the files back and keeps staged changes, other changes and files that git doesn't know. Where one of them would be lost it stops and changes nothing |
| Staged work, after a commit | It is still there, and it comes along to a branch of the agent's own |
| The index of another commit, after a plain `git reset <commit>`. The files are as before | The index may have changed, and `git reset` unstages everything and leaves each file as it is |
| No branch checked out, after a `rebase --apply` that only had to move the branch forward | `git switch` back to the branch |
| The branch with its old name, after a refused rename to one of the three names | That the branch keeps its name. git takes the old name away before it asks about the new one, and it doesn't bring it back after a refusal. So the hook refuses that first step |
| Nothing | Only that the branch hasn't moved |

When nothing is half done and `ps` doesn't tell which command it was, the message is the one for a plain reset. It is true after any command. After a fast-forward `git reset` leaves the other commit's files where they are, and `git status` shows them as changes that nobody staged. After a plain reset in the middle of a merge the message says only that the branch hasn't moved, although the index has changed, because `git reset` would also end the merge.

`git reset --merge` would bring the files back too, but it throws away what was staged. After a refused `reset --hard`, or a checkout with `--force`, the message adds that what git has overwritten doesn't come back.

The guard lets each of these commands pass on the three branches.

It doesn't say how to switch the hook off.

## What the guard adds

The guard reads the command before git starts, so it holds what the hook can't:

- It refuses a command that sets, changes or drops git's variables of the session, or that starts a git without them for anything but a few commands that only read. An ordinary `env -i` would otherwise leave the hook out, and nobody would notice.
- It refuses a local merge or pull of another branch into `main` or `dev` as well. The agent then reads the reason before anything has changed, and nothing has to be taken back.
- It refuses to rename or copy a branch to one of the three names in a repo that has a branch of a remote. A new project can still name its first branch `main`.

A pull or a merge behind `ssh` to another machine passes, because the branch that is checked out here says nothing about the repo there. That holds for a script that the `ssh` reads from a heredoc too, unless a shell here gets what the `ssh` prints. An `ssh` to this machine is judged like a command without it, and so are `docker exec` and `docker run`: the repo there can be the one here, and the session's variables don't come along.

The guard leaves some of this to the hook: a merge where only a run would tell the folder, a merge or a pull where only a run would tell the name of the remote's branch, and a `git update-ref` in a clone that the same command makes. Where only a run would tell which branch is checked out, as behind `gh pr checkout 5`, it takes the merge for one into the branch that was checked out before, as it does with a commit.

## A fault in the hook

The script ends early when none of the three branches is in the list that git hands it. Up to that point it starts no other program for a branch that moves. For a branch that goes it starts `ps`, because only the command's words tell a rename from a deletion. For a push it starts `ps` and `git config`. dash reads a script piece by piece, so an error further down never reaches this usual case.

Further down the hook asks git about the remotes and the branch. A call that fails there has answered nothing, so the hook refuses the step, names the call and says to try once more. It also says what the step has left behind, because git starts a rebase a second time only once the first is gone. Without that, a failed call would look like a throwaway repo or like a branch that doesn't exist. The words of the command decide three steps: whether a push may delete one of the three branches on the remote, whether a branch that goes is deleted or renamed, and whether a reset may take a branch back. When `ps` gives no answer, or not the whole command, the hook refuses these steps, says that `ps` is the reason and asks for a shorter command if this one is very long. Linux's `ps` stops after 131,071 characters. A commit or a push with a longer command still passes when none of the three branches is in play.

`scripts/link.sh` installs the script. It copies the file into a folder beside the installed one, and `scripts/settings.sh try` runs the copy in a throwaway repo with the variables of `settings/claude.json`. A commit on a branch, a fetch and an update of `main` have to pass, and a commit on `main` has to be refused. Each command of the try is stopped after 5 seconds. Only then does the copy take the place of the installed file. When the try fails, the installed file stays and the command says what went wrong. When the try itself can't run, because there is no temporary folder, no throwaway repo can be made or a step takes longer than 5 seconds, it says that instead and calls nothing broken. The next session start tries again.

Then `scripts/settings.sh push` tries the installed file in the same way. When it doesn't work, the live settings are written without the hook's variables. This is another choice than for the home guard, whose variable stays: without the home guard a command runs unprotected, while a broken git hook stops all work and has the guard in front of it. When this try can't run, a hook that is on stays on, provided that the installed file has just answered for an ordinary branch, and `push` says what is missing.

Some machines can't use the hook at all: the first `git` on the PATH is older than 2.54, or the path of the home folder has a character in it that a shell takes for something else, such as a space or a quote. git starts a hook through a shell, so it can't start one there. That is no fault of the file, and running `link.sh` again wouldn't change it. So `link.sh` leaves the file and the variables out there, says once in one line why and what would change it, and ends with 0. The settings count as in sync without the variables. After an update of git the next session start switches the hook on. An old git never takes out a hook that is on and answers, because another session on the same machine can have a newer git in front.

The installed file can still go missing or lose its execute bit by hand. git then refuses every commit and fetch and names the file. This is on purpose. A command in the variables that first asks whether the file is there would let git work, but without protection and without a word, and it would start one more shell for each step. The next session start puts the file back.

The file can also stop working although nobody changed it, for example after an update of the system. So each session start asks the installed file about an ordinary branch, as git does. When that ends with an error, `push` tries the file as above and takes the hook out of the live settings. When these were changed by hand, that takes `push --force`, as for any other change.

The same goes for live settings that name the hook in another way than the repo's, for example with a count that is too high. git can then refuse everything, so a session start says that, and that `settings.sh push --force` and a restart of the open sessions repair it.

`scripts/sync.sh` switches the hook off for itself, so a broken one can't keep its own repair away.

Daniel or a tool can set `GIT_CONFIG` variables of their own in the live settings. git reads only one list of them, and a value in it can be a password. The hook's own keys begin with `hook.agent-forge-`. When `settings.sh` finds any other, or a value whose key is gone, it stops and says so without printing them, and neither file changes. On a machine that can't use the hook they are in nobody's way, and it leaves them as they are.

## When it is off

At session start `scripts/doctor.sh` prints a line when the first `git` on the PATH is older than 2.54, when the installed file is missing, can't run or differs from the repo's, as an empty one does, or when the live settings don't name the hook. With an old git, an empty file or without the variables git itself says nothing. The line on an old git is no error, so `sync.sh` ends with 0 when there is nothing else. A home folder where git can't start a hook isn't named at each start, because nobody can act on it.

## Limits

The hook stops accidents. These kinds of command get past it:

- one that switches the hook off, or that starts git without the session's variables, in a way that the guard doesn't see;
- one that changes what an exception looks at;
- one that writes git's files without git, or uses another git program;
- a few commands of git itself that start no hook;
- a push to an address of this machine that leads on to another one, as through a tunnel.

git settings that another tool hands over in the same variables, for example from a shell profile, don't reach a session: the `env` block overwrites them without a word. `settings.sh` sees only those in the live settings.

For a push to GitHub the repo's rulesets are the layer behind both, and nothing here replaces them.

The hook also refuses a few harmless steps, because they look like any other move:

- renaming a local branch to `main` or away from it, as after the default branch got a new name on GitHub. The branch keeps its name, and only its reflog has moved, to `.git/logs/refs/.tmp-renamed-log`;
- `gh pr checkout` of a PR whose branch is called `main`, `master` or `dev` in the fork, because gh gives the local branch the same name. `gh pr checkout <number> -b <name>` works;
- a tool that sets its own clone, on `main`, to a tag that isn't part of the remote's `main`, as `pip` can for an editable install;
- setting the `main` of a shallow clone to another commit that was fetched by its id, because the clone can't tell that the remote's `main` has it. `git switch --detach FETCH_HEAD` works;
- a pull from an address that is no remote of the repo;
- in a worktree of a bare clone, which has no copy of the remote's branches to compare with: a `git fetch origin main:main` with `--atomic` or `--no-write-fetch-head`, `git branch -D dev`, and `git reset --hard HEAD~1` on `main`. A plain `git fetch origin main:main` passes. The first commit on `main` of a new project that begins with `git init --bare` and a worktree is refused too once the repo has its GitHub address;
- while `ps` doesn't give the whole command: deleting or renaming a local branch, and a push from a clone that lacks one of the three branches of the remote;
- a pull into a `main` or `dev` with commits of its own, because that makes a merge.

The guard refuses harmless steps too, such as a merge or a pull behind `docker exec` or `docker run` while the folder is on one of the three branches. It works from a folder that isn't on one of them.

The user can do each of these steps in a terminal of their own.

## Numbers

Measured with the finished hook, the finished guard and git 2.54.0. The trial above ran with the guard of that day, which let 16 more of the 371 through.

| Commands that moved or pushed one of the branches, with | Neither | The guard | The hook | Both |
| --- | --- | --- | --- | --- |
| Of the trial's 371 | 347 | 224 | 9 | 6 |
| Of 61 pushes and commits from a list by an agent who had seen nothing of the hook | 61 | 11 | 1 | 0 |

Two of the 6 reach the remote, where the rulesets apply. The guard that was on `dev` on the day of the trial lets 29 of the 61 through alone, and 1 together with the hook.

| Ordinary work | Refused |
| --- | --- |
| 92 steps of an agent's days: worktrees, rebases, force-pushes of an own branch, pulls, clones, submodules, a new project, throwaway repos | 0 |
| `run-setup.sh`, 2299 checks, in which the hook looked at a protected branch 5924 times | 0 |
| `run.sh`, 6802 cases | 0 |
| `run-gate-flow.sh` and `run-review-flow.sh`, which hardly use git | 0 |

| On the Mac under load, shortest of several runs | Without | With the hook |
| --- | --- | --- |
| A commit on a branch | 0.016 s | 0.036 s |
| `git switch -c` | 0.013 s | 0.053 s |
| A rebase of 30 commits | 0.15 s | 2.3 s |
| A push of a new branch | 0.32 s | 0.35 s |
| A fetch of 5000 new branches | 1.30 s | 1.57 s |
| `git pack-refs` with 1000 branches of one's own | 0.21 s | 7.3 s |

git starts the hook about 640 times in that rebase. A script that does nothing costs almost as much, so a faster one would gain little. When git packs its branches, it starts the hook for each of them. `ps` takes 1 to 4 ms of each start.

## Tests

`review/tests/run-refs-guard.sh` makes a home folder of its own and runs real git against local repos that seem to be on GitHub. It covers the rule, each exception with a command that needs it and one that must not fit it, the messages with the way back that they name, and whole working days in which nothing may be refused. Then it installs the hook through `link.sh`, damages the installed file, brings in broken versions and switches the hook off. This part runs only in a container or on GitHub's Linux, because its scripts write to the home folder. Anywhere else it stops before it does anything. CI runs the rest on a Mac too, where the hook is in use. For each command after which the message names a way back the runner follows that way and compares staged changes, other changes and unknown files with those before. It fails on a git older than 2.54, because no hook would start there. I put 384 faults into the scripts and the settings one at a time, such as an exception left out or made wider, and the tests notice each of them.

The commands that it wants refused are of three kinds: those that the guard refuses too, plain ones that move a local branch, such as a merge or a reset, and a few of the kinds that the guard's header names as not seen, such as an alias, a script or another program.

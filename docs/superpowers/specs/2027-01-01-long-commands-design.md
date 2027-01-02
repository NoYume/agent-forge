# Commands that are too long for the guard

Short design for a trial in `review/git-guard.sh`. It lasts until its history shows what the guard should do with such a command. Then it comes out again.

## Why

`review/git-guard.sh` has limits, so that it answers before its hook times out: about 100 commands in one, 5000 words, 7 seconds. Until now it refused a command behind a limit when the text named something it looks for, and let the others pass unread. In a comparison of 39,653 past commands, 27 reached a limit. 17 of them were refused and 10 passed unread.

Daniel wants to decide from real cases whether the guard should read more, refuse or let pass. For that he needs to see what the long commands were, how the agent broke them down, and which ones couldn't be broken down.

## What happens

1. The guard refuses each command that is too long and tells the agent to split it or to put long text in a file.
2. The same session comes within half an hour with the same command, or with a shorter one that is still too long. The guard refuses it once more. It asks the agent to make it smaller, and to run exactly this command again if that isn't possible.
3. The same command comes again. It runs, and the history says so.

A long command that names something only the owner may do never gets to step 3. The guard hasn't read it, so it can't tell a push to `main` from a push of the agent's own branch. So each long command with words of a commit, a push, a merge, a git hook or a call to GitHub stays blocked. These are the long commands that the guard refused before this trial too, and more on top, such as local merges, git's variables and any `gh`. They are in the history like the others. The guard goes by words here, so a long command that hides them can get to step 3. Before this trial it ran at the first try.

Two kinds of command aren't part of the trial, and the guard treats them as before: one that it can't read for another reason, such as a quote that never closes, and a long script inside a heredoc or a `bash -c` that has none of these words.

## Approaches

- **Block, break down, then allow and write it down.** Daniel picked this one. The work goes on, and each case is there to read.
- **Always refuse.** Nothing runs unread, but a command that can't be split is stuck, and nobody learns how often that happens.
- **Read more of a long command.** It was tried before. Each of three reviews found a serious fault in it.

## The parts

- `too_long` in `review/git-guard.sh` decides and writes a line for each step to `~/.claude/long-commands/history.jsonl`. `review/home-guard` starts the guard's hook too and refuses writes in `~/.claude/hooks/`, so the history can't be there. A command of a session could change it, and would gain nothing: what stays blocked doesn't depend on it. When the folder is missing or the line can't be written, the command stays refused. So the tests and CI write nothing.
- `review/long-commands collect` makes a readable file of each case: the long command and its limit, what the agent ran instead, and the command that ran without the block with its result. The files are in `~/.claude/hooks/long-commands/`, where no command of a session can write. `scripts/sync.sh` calls it at session start, because Claude Code deletes a session's record after 30 days.
- `review/long-commands` lists the cases, first those that ran or stayed blocked, and `review/long-commands show <number>` prints one. A character that a terminal would act on stands in the files as a code such as `\x1b`.

The commands can hold private text. They stay on the Mac and never go into the repo.

## Taking it out

1. Decide from the cases what `give_up` in `review/git-guard.sh` does with a command that is too long.
2. In `review/git-guard.sh`, delete `needs_reading`, `feeds_shell`, `too_long`, the line with `collects` in `take_answer`, and `collects=1`. In the last line of `guard`, call `give_up` again.
3. Delete `review/long-commands`, its call in `scripts/sync.sh`, its line in `review/checks/failing-calls/scripts.tsv`, its name in `.github/workflows/ci.yml`, `long_commands` and `judged` in `review/tests/run.sh`, the tests in `world long` in `review/tests/run-settings.sh` and the section in `docs/claude-code-setup.md`. If harmless long commands pass again, the PR of this trial shows which tests have to expect that, and which line of `review/tests/guard-faults.tsv` comes back.
4. Daniel deletes `~/.claude/long-commands` and `~/.claude/hooks/long-commands` when he no longer needs the history.

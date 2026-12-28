# agent-forge

My agent setup in one place: the instructions, skills, review gates, evals and research notes that Claude Code loads on every machine I use. Codex, Antigravity and OpenCode will load from here too; for now only Claude Code is wired up.

## What's here

| Folder | Contents |
| --- | --- |
| `global/` | Rules for every project. `AGENTS.md` works in any harness. `CLAUDE.md` imports it and adds the Claude Code parts. |
| `settings/` | My keys of `~/.claude/settings.json`, and the status line script. |
| `skills/` | Skills I wrote, and forks of other people's that I edited. |
| `vendor/` | Third-party skills at the versions listed in `vendor/lock.json`, which also records plugin versions. `licenses/` holds the licence of each repo they came from and of a library that one of them bundles. |
| `review/` | The git guard hook, the home guard that keeps a session's commands from damaging my settings, plugins and backups, `agent-repo-setup` and the workflow and gate templates it installs in each repo, the sign-off command, the auto-merge pause switch, the gate replay, and the tests for all of them. `checks/` holds the checks that CI runs on these scripts, with the exceptions I accepted. |
| `evals/` | Eval sets and scores for the review loop. `gate/` holds the replay tables: the gate's rules run over past PRs, with my answer for each one. `reviewer/` holds the review's scores, its replay table and the tallies of its findings. `verifier/` holds the verifier's trial and the record of its reports. `lint-loop/` holds the table of repeated mistakes and the steps that turn one into a check. |
| `research/` | Notes and sources behind the setup's design. |
| `docs/` | `claude-code-setup.md`: how writing, review, CI and the Agent PR workflow fit together in Claude Code, and what enforces each rule. |
| `scripts/` | Backup, linking, settings merge, session-start sync and health check. |

## Set up a machine

```bash
git clone git@github.com:NoYume/agent-forge.git ~/agent-forge
cd ~/agent-forge && git switch dev
scripts/backup.sh          # archive the existing ~/.claude first
scripts/link.sh --dry-run  # see what would change
scripts/link.sh            # link into ~/.claude and merge settings
```

`link.sh` moves any file that a link replaces into `~/.claude/.forge-displaced/`. Install the plugins in `vendor/lock.json` through `/plugin`; they aren't stored here. `~/.claude/git-repo-overrides` holds paths on one machine and stays out of this repo.

## How it stays current

`~/.claude` holds links into this checkout, so the checkout is what every session loads. It stays on `dev`. At session start `scripts/sync.sh` fast-forwards it to `origin/dev` and renews the git guard, the home guard and the git hook in `~/.claude/hooks/`, which are copies. Then `scripts/doctor.sh` reports a broken link, a copy that differs, a wrong branch, uncommitted changes, settings that changed outside this repo or a git hook that is off. It also warns when `~/Backups/` has no full archive from the last 14 days. A second hook, `scripts/lint-loop-due.sh`, says in a session in agent-forge when the lint loop's routine is due, or that it couldn't find out. Turn updating on with `git config forge.autosync true` once the `dev` ruleset is active on GitHub.

`settings.json` is merged, not linked, because Claude Code and Orca rewrite it. `scripts/settings.sh diff` shows what changed on my keys, `pull` brings it into a worktree, and `push` writes this repo's values back. `push` stops and names the key when I changed one to a value that is neither the last pushed nor this repo's. `push` and `link.sh` run in my own terminal, because the home guard refuses their writes to a session. `sync.sh` keeps the last 20 versions of the file in `~/Backups/claude-settings/`.

## Change something

Work in a worktree and open a PR into `dev`; `AGENTS.md` has the rules. A PR that changes how agents behave waits for my sign-off: `/signoff-agent-pr <n>` in Claude Code, or the `approved` label on GitHub.

## Stop using it

First take the hooks that name `~/agent-forge` out of `~/.claude/settings.json` by hand, because the next session start would otherwise link everything again. Then run two scripts in my own terminal. `scripts/settings.sh unwrap` switches off the home guard, whose messages name scripts of this folder. `scripts/link.sh --unlink` replaces every link with a real copy. When it ends without an error, `~/.claude` works without this folder, and the git guard and the git hook stay on as copies. `scripts/backup.sh` writes a dated archive of `~/.claude` and `~/.claude.json` to `~/Backups/`.

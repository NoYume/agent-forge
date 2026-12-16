# Working on agent-forge

This repo is the source of my agent setup. `~/.claude` links into the checkout at `~/agent-forge`, so that checkout is live in every session. It stays on `dev` with a clean tree, and `scripts/sync.sh` fast-forwards it at session start.

- **Work in a worktree, in both modes.** Directed or autonomous, make changes in `.claude/worktrees/<description>` on a branch from `origin/dev`, and open a PR into `dev`. Treat the live checkout as read-only: edits, commits and branch switches all happen in the worktree.
- **Before a PR,** run what CI runs: `bash -n` on every script, `shellcheck` when it is installed, `jq empty settings/claude.json vendor/lock.json`, and `review/tests/run.sh`.
- **A guard change carries a test.** A change to `review/git-guard.sh` adds or updates a line in `review/tests/cases.tsv`.
- **Settings.** `settings/claude.json` holds my keys of `~/.claude/settings.json` and nothing else. To capture a change made inside Claude Code, run `scripts/settings.sh pull` from your worktree. `link.sh` and `settings.sh push` run only from the live checkout and refuse elsewhere.
- **Workflows.** `.github/workflows/review.yml` and `risk-gate.yml` are copies of the templates in `review/templates/agent-repo/`. Change both together; CI compares them.
- **Third-party skills** live in `vendor/skills/` at the versions in `vendor/lock.json`. Update one by replacing its folder and its lock entry in the same PR. My own skills, and forks I've edited, live in `skills/`.
- **What loads where.** `global/` is linked into `~/.claude` and applies to every project. This file and `CLAUDE.md` apply only inside this repo.

The risk gate holds a PR that touches `global/`, `review/`, `scripts/`, `settings/`, `skills/`, `vendor/`, `.github/` or the root instruction files until I add `approved`. `research/`, `evals/`, `docs/` and `README.md` merge after CI and review.

## Documentation targets

None. This project has no docs outside the repo, so a change here never needs a Notion, Google Docs or ticket update.

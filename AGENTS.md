# Working on agent-forge

This repo is the source of my agent setup. `~/.claude` links into the checkout at `~/agent-forge`, so that checkout is live in every session. It stays on `dev` with a clean tree, and `scripts/sync.sh` fast-forwards it at session start.

- **Work in a worktree, in both modes.** Directed or autonomous, make changes in `.claude/worktrees/<description>` on a branch from `origin/dev`, and open a PR into `dev`. Treat the live checkout as read-only: edits, commits and branch switches all happen in the worktree.
- **Before a PR,** run what CI runs: `bash -n` on every script, `shellcheck` when it is installed, `actionlint` on `.github/workflows/` and `zizmor` on that folder and `.github/dependabot.yml`, when they are installed, `jq empty settings/claude.json vendor/lock.json`, and every runner in `review/tests/`: `run.sh`, `run-gate.sh`, `run-gate-flow.sh`, `run-automerge.sh`, `run-setup.sh`, `run-signoff.sh`, `run-review.sh`, `run-review-flow.sh`, `run-tally.sh`, `run-replay.sh`, `run-verify.sh` and `run-verify-container.sh`, which needs Docker.
- **A guard change carries a test.** A change to `review/git-guard.sh` adds or updates a line in `review/tests/cases.tsv`.
- **Settings.** `settings/claude.json` holds my keys of `~/.claude/settings.json` and nothing else. To capture a change made inside Claude Code, run `scripts/settings.sh pull` from your worktree. `link.sh` and `settings.sh push` run only from the live checkout and refuse elsewhere.
- **Workflows and gate scripts.** `.github/workflows/review.yml`, `risk-gate.yml` and `digest.yml`, and the folder `.github/agent-gate/`, are copies of the templates in `review/templates/agent-repo/`. Change the template and the copy together; CI compares them. `review/tests/run-gate-flow.sh` holds a copy of `risk-gate.yml`'s text and `review/tests/run-review-flow.sh` a copy of `review.yml`'s. Each fails when the two differ, so a change to either workflow also updates the copy in its test. The copies leave out the commit and version of each action, so those can move to a newer release without an edit there.
- **Third-party skills** live in `vendor/skills/` at the versions in `vendor/lock.json`. Update one by replacing its folder and its lock entry in the same PR. `vendor/licenses/` holds the licence of each repo they come from and of each library they bundle, so a skill from a new repo brings its licence along. My own skills, and forks I've edited, live in `skills/`.
- **What loads where.** `global/` is linked into `~/.claude` and applies to every project. This file and `CLAUDE.md` apply only inside this repo.

The risk gate holds a PR that touches `global/`, `review/`, `scripts/`, `settings/`, `skills/`, `vendor/`, `.github/`, `evals/verifier/` or the root instruction files until I sign it off, with `/signoff-agent-pr <n>` or the `approved` label. `research/`, the rest of `evals/`, `docs/` and `README.md` merge after CI and review.

## Documentation targets

None. This project has no docs outside the repo, so a change here never needs a Notion, Google Docs or ticket update.

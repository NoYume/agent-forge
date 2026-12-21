# The reviewer's replay table and tallies

Two checks on the review live here. The replay table shows what the review's second model call answers on saved inputs. The tallies list what happened to every finding the review posted on a merged PR. In both, the last column, `yours`, is for the owner.

| File | Made by | What it holds |
| --- | --- | --- |
| `replay.md` | `review/review-replay` | one row per saved input of the second call |
| `replay/<row>/` | `review/review-replay --capture` | a row's saved input |
| `agent-forge-tally.md` | `review/review-tally` | the findings and PRs of NoYume/agent-forge |
| `daniellam-tally.md` | `review/review-tally` | the findings and PRs of NoYume/daniellam |

## The replay table

The second call turns `/code-review`'s report into the list of findings, settles the open findings from the author's replies, and says whether the report followed `REVIEW.md`. The eval scores the report and not this call, so the call has this table.

Run it again when the call's prompt or model changes:

```bash
review/review-replay --table evals/reviewer/replay.md
```

It makes one model call per row, with your Claude Code login.

| Column | Meaning |
| --- | --- |
| `row` | the row's folder under `replay/` |
| `plan` | `review` for a report with the open findings, `settle` for the replies alone |
| `about` | what the row tests |
| `settled` | the state the call gave each finding that was open |
| `new` | how many findings it took from the report, by severity |
| `rules followed` | whether it says the report followed `REVIEW.md` |
| `yours` | `agree`, or what you would have answered |

| Option | Default | Meaning |
| --- | --- | --- |
| `--table <file>` | none, the table goes to stdout | the saved table to rewrite |
| `--model <model>` | `claude-sonnet-5-5` | the model for the call |
| `--rows <dir>` | `evals/reviewer/replay` | where the rows are |

Things to know:

- `--table` rewrites the file and carries `yours` over by row name. Commit your answers before a run.
- When a row's answer differs from the saved one, your cell is kept and reads `answer changed; was: agree`. Read the new answer and write your cell again.
- Never redirect the output onto the saved table (`> replay.md`). The shell empties the file before the script reads it.
- A call that fails puts `error: ...` in its row, and the script exits 1. When every call fails, the file is left as it was.
- A row's files are text a model and a PR's author wrote. The script reads them as data and refuses a row whose folder holds a symlink.

### Adding a row from a live PR

When you disagree with how the review settled a finding, capture the PR while the finding is still open and answered:

```bash
cd <a clone of the PR's repo>
~/agent-forge/review/review-replay --capture <owner/repo> <pr> <name> --about "<what the row tests>"
```

- It reads the PR and runs `/code-review` on this machine, which costs one review of usage. `--settle` makes a row for the replies alone and runs no review. `--level` sets the review's level (`medium` by default).
- It must run from a clone of the PR's repo, because the review takes `REVIEW.md` from that clone's `origin/HEAD`. It stops in any other folder.
- The captured report is a second review of the PR. It is not word for word the report the live call read.
- `<name>` is lowercase letters, digits and dashes. A name that exists is refused.

## The tallies

A tally reads the review's record of each merged PR into `dev` and writes two tables: one row per finding that got a thread, and one row per PR. It calls no model.

```bash
review/review-tally NoYume/agent-forge --cases .claude/code-review/eval/cases.yaml --table evals/reviewer/agent-forge-tally.md
```

Every later run is the same command. It keeps the saved rows as they are and adds the PRs the table does not list yet. For daniellam, name its repo, its own cases file and `evals/reviewer/daniellam-tally.md`.

**Run each tally at least every 60 days.** GitHub deletes a PR's record after 90 days, and a PR that is not in the saved table by then can no longer be listed.

The findings table:

| Column | Meaning |
| --- | --- |
| `PR`, `finding` | the PR and the finding's id in its record. A PR with no posted finding has one row: `clean`, `signed off, no review` or `no review` |
| `severity`, `where`, `text` | as the review posted it, cut to 120 characters |
| `outcome` | `fixed`, `fixed, by reply`, `wrong`, `intentional`, `dismissed by the author`, or `didn't matter` for a finding still open at merge. Empty when the finding was open at your sign-off: fill it in |
| `rounds` | how many rounds the finding stayed disputed |
| `yours` | `agree`, or your correction |

The PRs table:

| Column | Meaning |
| --- | --- |
| `most rounds` | the most rounds any one finding of the PR took. The record's own count of the PR's rounds goes back to zero on a green verdict or a sign-off, so it reads zero on every merged PR and is not shown |
| `held` | `yes` when a finding held the PR for you |
| `never posted` | findings the review recorded and never posted |
| `notes` | Nits and Pre-existing notes in the summary |
| `no review` | `signed off` when you signed a PR no review had read, `unsigned` when no review read it and nobody signed, otherwise `no` |

The totals line counts every outcome, the PRs by `most rounds`, the PRs held, the findings withdrawn on a reply or dismissed by the author and how many of each you marked `agree`, the PRs with no review, and the notes. All of these come from the tables' rows, so a PR whose record is gone still counts. Two totals come from elsewhere:

- **Reverts** are counted from the titles of the merged PRs the run looked at (`--limit`, 100 by default).
- **Later fixes** is the number of bug cases in the `--cases` file. It names no PR. Without `--cases` it reads `not counted`.

A reviewer whose scores rise while reverts and later fixes rise is getting worse.

Under the tables, `No record` names merged PRs with no record: the older workflow reviewed them, or GitHub deleted the record. `Candidates for the eval` names the `fix(` PRs this run added, to trace with `/eval-builder`.

| Option | Default | Meaning |
| --- | --- | --- |
| `--table <file>` | none, the tables go to stdout | the saved tally to add to |
| `--cases <file>` | none | the repo's eval cases, for the later-fix count |
| `--limit N` | 100 | how many merged PRs to look at, newest first |

Things to know:

- `--table` writes the file itself. Never redirect the output onto it.
- A saved row is kept byte for byte, and its PR is not read again. To read a PR again, delete its rows from both tables.
- Keep the two headings, `## Findings` and `## PRs`, as they are, and keep each row on one line starting with `| #`. A file the script can't read in full is refused and left as it was.
- A `gh` failure stops the run. The file is left as it was and nothing is printed on stdout.

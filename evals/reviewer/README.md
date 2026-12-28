# The reviewer's eval, replay table and tallies

Three checks on the review are described here. The eval scores what `/code-review` reports on past PRs. The replay table shows what the review's second model call answers on saved inputs. The tallies list what happened to every finding the review posted or listed on a merged PR. In the replay table and the tallies, the last column, `yours`, is for the owner.

| File | Made by | What it holds |
| --- | --- | --- |
| `replay.md` | `review/review-replay` | one row per saved input of the second call |
| `replay/<row>/` | `review/review-replay --capture` | a row's saved input |
| `agent-forge-tally.md` | `review/review-tally` | the findings and PRs of NoYume/agent-forge |
| `daniellam-tally.md` | `review/review-tally` | the findings and PRs of NoYume/daniellam |

The eval's own files are in `.claude/code-review/eval/`: `cases.yaml` holds the PRs and their known bugs, and `config.yaml` the level and the number of reviews.

## The eval

The set has three PRs that shipped a bug, with five known bugs between them, and three healthy PRs, which have no known bug. A run reviews each PR three times, and a second model call matches the comments to the known bugs. This is the latest run, as `claude code-review eval show` prints it:

```
Run 2026-12-23T02-46-31Z: 6 of 6 cases scored
Recall      3 of 5 findings caught
Noise       5.0 comments per review of a healthy PR, 2.0 of them important (18 important not labelled yet: see "show --extras", then "label")
            Each PR is reviewed 3 times, so the same unlabelled comment can count 3 times. Treat the scores as a baseline to improve on.
Comments    7.4 per review
Margin      recall could be 23% to 88% with 5 findings. About 20 bug PRs is a good size to tune on
Cost        $14.28 for 18 reviews on claude-sonnet-5-6
```

It ran at level `high`. The live review uses `high` for a PR the gate flags, and all three bug PRs touch protected files.

```
Run                   Recall  Test  Noise  Important  Comments  Cost    Changed
2026-12-22T02-15-48Z  0 of 5  -     4.9    0.7        5.7       $8.20
2026-12-23T02-20-00Z  0 of 5  -     5.6    0.8        6.1       $15.81  Claude Code version, level
2026-12-23T02-46-31Z  3 of 5  -     5.0    2.0        7.4       $14.28  reviewer, judge
```

The first run was at `medium` and the other two at `high`. The first two used `claude-sonnet-5-5` and the last `claude-sonnet-5-6`, for the reviews and for the judge, the call that matches comments to bugs. So part of the change in the last row may come from the judge. After the last run the owner moved the live review to `claude-sonnet-5-6`. The bugs it caught are the one in PR 5, the third one in PR 6 and the one in PR 48.

How far to trust these numbers:

- A set this small shows only large gaps, as the `Margin` line says.
- No two runs had the same setup, so the part chance plays in a score is not measured.
- Nobody has labelled the comments on the healthy PRs. Some of the important ones may be real bugs, and until the owner labels them they all count as noise.
- The eval calls a bug caught when at least two of the three reviews rate it Important. The live review reads a push once, so it misses more than the score suggests.
- The eval scores the report of `/code-review`. The second model call, which decides what is posted, has the replay table below.

Run it again when the model, the Claude Code version, the level or the cases change. Each of those starts the baseline again. Name the live review's model with `--model`, because a run without it takes the model your own Claude Code is set to. `/eval-builder` shows the cost and asks first. The results are not in git: they stay in the `results/` folder of the checkout that ran the eval.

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
| `new` | how many findings it took from the report, by severity. A finding the last push caused reads `1 important (from push)`, and one that brings back a fixed finding `1 important (returns f1)` |
| `rules followed` | whether it says the report followed `REVIEW.md` |
| `yours` | `agree`, or what you would have answered |

| Option | Default | Meaning |
| --- | --- | --- |
| `--table <file>` | none, the table goes to stdout | the saved table to rewrite |
| `--model <model>` | `claude-sonnet-5-6` | the model for the call |
| `--rows <dir>` | `evals/reviewer/replay` | where the rows are |

Things to know:

- `--table` rewrites the file and carries `yours` over by row name. Commit your answers before a run.
- When a row's answer differs from the saved one, your cell is kept and reads `answer changed; was: agree`. Read the new answer and write your cell again.
- Never redirect the output onto the saved table (`> replay.md`). The shell empties the file before the script reads it.
- A call that fails puts `error: ...` in its row, and the script exits 1. When every call fails, the file is left as it was.
- The table's first line names the Claude Code version that made it, which is the one installed on the machine that ran it. The live call uses the version pinned in `review-read`, so an answer can differ for that reason too.
- A row with a `push.diff` stands for a PR that was reviewed before. The file holds what the last push changed.
- A row's files are text a model and a PR's author wrote. The script reads them as data and refuses a row whose folder holds a symlink.

### Adding a row from a live PR

When you disagree with how the review settled a finding, capture the PR while the finding is still open and answered. Run the script of an agent-forge worktree, because it saves the row beside itself:

```bash
cd <a clone of the PR's repo>
<an agent-forge worktree>/review/review-replay --capture <owner/repo> <pr> <name> --about "<what the row tests>"
```

- It reads the PR and runs `/code-review` on this machine, which costs one review of usage. `--settle` makes a row for the replies alone and runs no review. `--level` sets the review's level (`medium` by default).
- It must run from a clone of the PR's repo, because the review takes `REVIEW.md` from that clone's `origin/HEAD`. It stops in any other folder.
- Don't run the copy in `~/agent-forge`. The new row would sit there uncommitted, and `sync.sh` doesn't update a checkout with uncommitted files.
- The captured report is a second review of the PR. It is not word for word the report the live call read.
- `<name>` is lowercase letters, digits and dashes. A name that exists is refused.

## The tallies

A tally reads the review's record of each merged PR into `dev` and writes two tables: one row per finding that got a thread or was listed as found late, and one row per PR. The pre-existing findings that those records still hold have a row each: a record keeps at most 5 for each review, and the tally reads the record of every review. It calls no model.

```bash
review/review-tally NoYume/agent-forge --cases .claude/code-review/eval/cases.yaml --table evals/reviewer/agent-forge-tally.md
```

Every later run is the same command. It keeps the saved rows as they are and adds the PRs the table does not list yet. For daniellam, name its repo, its own cases file and `evals/reviewer/daniellam-tally.md`.

**Run each tally at least every 60 days.** GitHub deletes a PR's record after 90 days, and a PR that is not in the saved table by then can no longer be listed.

The findings table:

| Column | Meaning |
| --- | --- |
| `PR`, `finding` | the PR and the finding's id in its record. A PR with no posted or listed finding has a row that reads `clean`, `signed off, no review` or `no review`, and can have pre-existing rows besides. A pre-existing finding has no id and reads `-`. A review that finds no earlier record of the PR starts a new one at `f1`. Then the findings of both have rows, and an id can come up twice |
| `severity`, `where` | as the review posted them |
| `text` | where the finding's text stands: a link to its thread, or for one that got no thread the commit whose review found it, until GitHub deletes that record after 90 days. The table is public, and the text can describe a gap that is open, also one that was fixed once and came back, so the row doesn't show it. A row saved before 2026-12-28 can still show a text |
| `outcome` | `fixed`, `fixed, by reply`, `wrong`, `intentional`, `dismissed by the author`, or `didn't matter` for a finding still open at merge. `listed` is a finding found too late to block, and `listed, fixed` one that a later push of the PR fixed. `pre-existing` is a finding about code the PR did not change, from the records of its reviews, once for the same path and text. Empty when the finding was open at your sign-off, or when the review lost its record while the finding was open: fill it in |
| `rounds` | how many rounds the finding stayed disputed |
| `yours` | `agree`, or your correction. For a listed finding, say whether it should have blocked |

The PRs table:

| Column | Meaning |
| --- | --- |
| `most rounds` | the most rounds any one finding of the PR took. The record's own count of the PR's rounds goes back to zero on a green verdict or a sign-off, so it reads zero on every merged PR and is not shown |
| `held` | `yes` when a finding held the PR for you |
| `never posted` | findings the review recorded and never posted |
| `notes` | Nits and Pre-existing notes in the summary |
| `no review` | `signed off` when you signed a PR no review had read, `unsigned` when no review read it and nobody signed, otherwise `no` |
| `reviews` | how many reviews of the PR finished. It is `?` when the record can't say |

The totals line counts every outcome but `pre-existing`, the PRs by `most rounds`, the PRs held, the findings withdrawn on a reply or dismissed by the author and how many of each you marked `agree`, the PRs with no review, and the notes. All of these come from the tables' rows, so a PR whose record is gone still counts. Two totals come from elsewhere:

- **Reverts** are counted from the titles of the merged PRs the run looked at (`--limit`, 1000 by default).
- **Later fixes** is the number of bug cases in the `--cases` file. It names no PR. Without `--cases` it reads `not counted`.

A reviewer whose scores rise while reverts and later fixes rise is getting worse.

Under the tables, `No record` names merged PRs with no record: the older workflow reviewed them, or GitHub deleted the record. `Candidates for the eval` names the `fix(` PRs this run added, to trace with `/eval-builder`.

A PR that can't be read stops no other PR. A line under the tables and on stderr names it with the reason, and it gets no row, so the next run tries it again. When not one new PR can be read, the run ends with an error and writes nothing. A PR with more than 250 commits or 100 force-pushes can't be read at all.

| Option | Default | Meaning |
| --- | --- | --- |
| `--table <file>` | none, the tables go to stdout | the saved tally to add to |
| `--cases <file>` | none | the repo's eval cases, for the later-fix count |
| `--limit N` | 1000 | how many merged PRs to look at, newest first |

Things to know:

- `--table` writes the file itself. Never redirect the output onto it.
- A saved row is kept byte for byte, and its PR is not read again. To read a PR again, delete its rows from both tables.
- Keep the two headings, `## Findings` and `## PRs`, as they are, and keep each row on one line starting with `| #`. A file the script can't read in full is refused and left as it was.
- A `gh` failure stops the run. The file is left as it was and nothing is printed on stdout.

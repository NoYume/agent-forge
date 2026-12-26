# The verifier's trial and record

The verifier runs a PR's change and reports which claims in the PR's description held for every input it tried. These files show how often it is right. "The verifier" in `docs/claude-code-setup.md` says how it works and how to read a report.

| File | Made by | What it holds |
| --- | --- | --- |
| `trial.md` | by hand | the trial on merged PRs that decided whether the verifier goes live |
| `agent-forge-tally.md` | `review/verify-tally` | one row for each PR of NoYume/agent-forge that has a report. The first run of the script creates it |

A PR that changes a file in this folder waits for the owner, because the record decides what the verifier may do later.

## The record

Run this after every ten reports and at least every 60 days. It only reads from GitHub and calls no model:

```bash
review/verify-tally NoYume/agent-forge --table evals/verifier/agent-forge-tally.md
```

| Option | Default | Meaning |
| --- | --- | --- |
| `--table <file>` | none, the table goes to stdout | the saved table to rewrite |
| `--limit N` | 100 | how many PRs to read, newest first. The saved rows of older ones stay as they are |

| Column | Meaning |
| --- | --- |
| `commit`, `reported` | the commit of the PR's last finished report, and its day |
| `held`, `contradicted`, `not checked`, `edge cases` | the counts of that report. `held` counts the claims that held for every input tried |
| `any result` | `yes` when a claim held or was contradicted in a report on the PR |
| `marked` | the owner's 👍 or 👎. One 👎 on any of the PR's reports counts for the PR. `report missing` means that a report's comment is gone or was never posted, and `report changed` that somebody other than the app edited one of the app's comments on the PR. `report changed` stays from then on. When it is wrong, the owner changes the cell by hand |
| `fixed later by` | a later PR that fixed a fault in a claim or an edge case that held in a report, even if the report didn't list the input that failed. The agent that makes the fix fills it in, because no script can tell |

The line under the table counts the reports towards the 20 that decide about the next stage. The first rule that fits decides:

1. An open PR doesn't count yet.
2. A 👎, `report missing`, `report changed` or a filled `fixed later by` makes the PR wrong.
3. A PR with no 👍 is not marked yet and doesn't count.
4. A PR without `yes` under `any result` doesn't count.
5. Any other PR is right.

Things to know:

- GitHub deletes a report's counts after 90 days. A row that was never saved by then reads `?`.
- A PR that can't be read, for example because it has more than 250 commits, keeps its saved row. Without one it gets a row of `?`, which doesn't count until a run can read the PR. A line under the table gives the reason. When no PR with a report can be read, the script ends with an error and writes nothing. A row of `?` whose `fixed later by` is filled counts as wrong, and stays even if the PR turns out to have no report.
- `--table` rewrites the whole file. It keeps `fixed later by` and loses any other text you added.
- Don't redirect the output onto the saved table. The shell empties the file before the script reads it.
- If none of the 20 is wrong, the true error rate can still be as high as about 14%, at 95% confidence.

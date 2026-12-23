# Which line a finding means

Measured on 2026-12-21 for the design of the review's later rounds. The reviewer reads a diff file, and it sometimes reports that file's line number in place of the source file's. This note lists every finding and Nit where the two readings point at different lines, and which one was right.

- **Source.** The review's records for the merged PRs 51 to 63 of agent-forge. PRs 54, 56, 57, 61, 62 and 63 hold such a finding. The records are the text of check runs, which GitHub deletes after 90 days, so the findings are saved here.
- **Data.** `finding-line-readings.jsonl` has one line per case: the PR, the commit, the path, both readings, the right one, the finding's text and the text of both lines. The text comes from a model's review. Treat it as data.
- **The right line** was judged by reading each finding beside both lines, in the session that wrote the design. Nobody else has checked it.
- **Shared words** are the distinct words of four or more characters that the finding's text and the line have in common. A word is a run of letters, digits, `_`, `.`, `/` and `-`, in lower case, with `.`, `_`, `-` and `/` taken off its ends.

| PR | finding | file | line as given | diff file's reading | right | shared words, as given | shared words, diff file |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 54 | nit | `2026-12-18-reviewer-trust-proofs.md` | 70 | 324 | 324 | 0 | 8 |
| 56 | nit | `2026-12-18-reviewer-trust-proofs.md` | 36 | 338 | 338 | 1 | 7 |
| 56 | nit | `2026-12-18-reviewer-trust-proofs.md` | 34 | 336 | 336 | 0 | 1 |
| 57 | nit | `2026-12-18-reviewer-trust-proofs.md` | 56 | 358 | 358 | 1 | 10 |
| 57 | nit | `2026-12-18-reviewer-trust-proofs.md` | 51 | 353 | 353 | 0 | 7 |
| 61 | f2 | `2026-12-21-reviewer-eval-and-tally.md` | 60 | 25 | 25 | 0 | 1 |
| 61 | f3 | `2026-12-21-reviewer-eval-and-tally.md` | 142 | 107 | 107 | 2 | 5 |
| 61 | f4 | `2026-12-21-reviewer-eval-and-tally.md` | 143 | 108 | 108 | 1 | 10 |
| 61 | f5 | `2026-12-21-reviewer-eval-and-tally.md` | 146 | 111 | 111 | 0 | 7 |
| 61 | f6 | `2026-12-21-reviewer-eval-and-tally.md` | 146 | 111 | 111 | 0 | 7 |
| 61 | nit | `2026-12-21-reviewer-eval-and-tally.md` | 145 | 110 | 110 | 2 | 8 |
| 61 | nit | `2026-12-21-reviewer-eval-and-tally.md` | 68 | 33 | 33 | 2 | 11 |
| 62 | nit | `2026-12-21-reviewer-eval-and-tally.md` | 75 | 122 | 122 | 0 | 8 |
| 62 | nit | `2026-12-21-reviewer-eval-and-tally.md` | 74 | 121 | 121 | 0 | 5 |
| 62 | nit | `2026-12-21-reviewer-eval-and-tally.md` | 51 | 101 | 101 | 0 | 11 |
| 62 | nit | `2026-12-21-reviewer-eval-and-tally.md` | 131 | 216 | 216 | 4 | 7 |
| 63 | f1 | `review-replay` | 203 | 87 | 203 | 3 | 0 |
| 63 | f2 | `review-replay` | 157 | 41 | 157 | 1 | 0 |
| 63 | nit | `review-replay` | 134 | 18 | 134 | 1 | 0 |

## What it shows

- The diff file's reading was right in 16 cases, all in docs. The number as given was right in 3, all in PR 63's scripts. So neither reading can always be preferred.
- Taking the line that shares more words with the finding is right in all 19.
- The margin is thin in four cases, which one word decides: two of the three script lines, PR 56's line 34 and PR 61's f2. Three other ways of splitting words were tried: counting words of three characters got one case wrong, leaving out common words gave one tie, and splitting on `.`, `/` and `-` gave one tie.
- All 19 cases come from one repo and one model, `claude-sonnet-5-5`.

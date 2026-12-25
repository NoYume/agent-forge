Review tally of NoYume/daniellam: what happened to each finding the review posted or listed on a PR merged into dev, read from the review's records.

## Findings

| PR | finding | severity | where | outcome | rounds | text | yours |
| --- | --- | --- | --- | --- | --- | --- | --- |
| #29 | - | - | - | clean | - | - |  |
| #27 | f1 | important | .github/agent-gate/review.jq:139 |  | 0 | A late finding can be demoted to non-blocking even when its file is a flagged risk path. 'blocks' only checks '.category |  |
| #25 | f1 | important | .github/agent-gate/review-read:448 |  | 2 | The PR deletes the deterministic check that the report did not say REVIEW.md went unread. The gate now trusts 'rules_fol |  |
| #25 | f2 | important | .github/agent-gate/review-read:98 |  | 2 | The remap from a diff-file line to a source line runs only when the given line is outside 1..N of the finding's file. A |  |
| #24 | - | - | - | clean | - | - |  |

## PRs

| PR | most rounds | held | never posted | notes | no review | reviews |
| --- | --- | --- | --- | --- | --- | --- |
| #29 | 0 | no | 0 | 2 | no | 1 |
| #27 | 0 | no | 0 | 5 | no | ? |
| #25 | 2 | yes | 0 | 3 | no | ? |
| #24 | 0 | no | 0 | 0 | no | ? |

Totals: 4 PRs. Findings: 0 fixed (0 by reply), 0 wrong, 0 intentional, 0 dismissed by the author, 0 didn't matter, 3 left for the owner, 0 listed (0 fixed later). PRs by the most rounds on a finding: 3 at 0, 0 at 1, 1 at 2, 0 at 3 or more. PRs held: 1. Withdrawn on a reply: 0 (0 agreed). Dismissed by the author: 0 (0 agreed). Signed off with no review: 0. Merged with no review and no sign-off: 0. Findings never posted: 0. Nits and Pre-existing notes: 10. Reverts among the 19 merged PRs read: 0. Later fixes: not counted.

No record: #22, #20, #18, #17, #15, #13, #12, #10, #9, #8, #7, #6, #5, #3, #2

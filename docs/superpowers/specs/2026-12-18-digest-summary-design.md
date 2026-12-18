# A release summary in the digest

Short design for one addition to the digest comment (`digest.yml`, `.github/agent-gate/digest`).

## Why

Before Daniel merges `dev` into `main`, the digest lists each PR in the release by title and by why the gate flagged it. It never reads a PR's description, so to learn what the release brings he opens each PR. He wants the comment to say it: the features and notable changes, from the PRs he signed off and the PRs that merged without him.

## Goals

- The digest opens with a short review of what the release brings, written from the PR descriptions.
- Each point names its PRs and whether Daniel signed them off or they merged without him.
- The text is short and plain. It follows the rules of his `humanizer` skill and pstack's `technical-writing` skill.

## Not in this change

- The lists under the summary. They keep their content and order.
- Any effect on a label, a check or a merge. The digest decides nothing, and the summary doesn't either.
- A summary of commits that arrived without a PR. They have no description.

## What would make it a failure

- A PR description can make the comment show a link, a mention, a heading or hidden text through the summary.
- A failed model call stops the digest from posting.
- The summary is long enough that he skips it.

## Approaches

1. **A model reads the descriptions and writes the summary (chosen).** One model call per digest run, through the same pinned action as the gate's classifier. It reads like a review and groups related PRs. It costs a call each time the release PR opens or gets a push, and it repeats what the descriptions claim, so a wrong description gives a wrong summary.
2. **No model: each PR's opening lines under its entry.** Exact and free, but it is a longer list, and it doesn't group or rank anything.
3. **Both.** More to read for the same facts.

Daniel picked 1.

## What he sees

```
## Merged since the last release

3 PRs reached this branch since the last release.

### What this release brings

Written from the PR descriptions.

- The `risk-gate` check is named after the PR's base branch, so a pass into `dev` can't count for a PR into `main`. ([#25](…), signed off)
- A sign-off is dropped when a file it covered leaves the PR. ([#25](…), signed off)
- The setup doc describes the gate as it is. ([#23](…) and [#27](…), signed off; [#28](…), merged without you)

Before you merge:

- Run `agent-repo-setup` after this merge in repos that have rulesets. ([#25](…))

### Merged without you
…
```

Decided by Daniel:

- The line under the heading reads `Written from the PR descriptions.`
- The count line no longer says "No commit arrived without a PR." My reading: the sentence is left out when the count is zero. When commits did arrive without a PR, the line still says how many, because that is a warning.

## Rules

- **Length.** Three to eight points under the heading, most important first, and up to five under "Before you merge:". The schema holds a point to 240 characters. The code cuts a longer list and cuts a point at 300 characters.
- **"Before you merge:"** holds what a description says he must do or know: a manual step, a rollout order, something that was not tested. It is left out when empty.
- **PR references come from the code, not the model.** The model returns PR numbers with each point. The digest turns them into links and adds "signed off", "merged without you" or "no gate record" from the gate's records. A number that is not in the release is dropped, and a point left with no PR is dropped.
- **All merged PRs are summarised,** including those with no gate record, which are tagged as such.
- **The model's text is untrusted,** like every PR text. Before it reaches the comment, the digest puts it on one line and takes out what could open a link, an HTML tag or comment, a mention, a heading or list, or a code span that doesn't close.
- **The model** runs through `anthropics/claude-code-action/base-action` at the gate's pinned commit, with the model the repo variable `AGENT_GATE_MODEL` names (`claude-sonnet-5-5` when unset). It has no tool but the one that carries its answer, no GitHub token and an empty folder. It sees each PR's number, title and description. A description longer than 120,000 characters divided by the number of PRs (at most 12,000, at least 400) keeps its start and its end, with a line between them that says how many characters were left out.
- **Failure.** If the call fails, times out, answers in another shape, or its log shows it had tools, the digest posts as before with one line under the heading: `The summary could not be written.` The same line shows when the summary would push an item out of the lists: the lists keep their room and the summary gives way. A release with no PR gets no heading and no call.
- **Writing rules.** The GitHub runner has no skills installed, and the model runs with no tools, so it can't load `humanizer` or `technical-writing`. Their rules that apply to a one-sentence summary go into the prompt as text (`summary-prompt.md`).

## Known limits

- `digest.yml` is a `pull_request` workflow that takes its scripts from the PR's head, and it now passes the reviewer token to the action step. A PR into `main` that changes the workflow can already read that secret, as it can through `review.yml`, so this adds no new way in. It belongs with the forgeable sign-off record, to be raised when the reviewer project is designed.
- A PR from a fork gets no secrets, so its digest has no summary.

## Left to the builder

- How `digest` splits into a step before the model call and a step after it.
- The exact cleaning of the model's text, as long as the failure list above can't happen.
- Test layout.

## How it is checked before the PR

Besides the tests, the prompt is run on two real past releases (agent-forge's PRs 23 to 27 and one daniellam release) and Daniel reads the output before the PR opens.

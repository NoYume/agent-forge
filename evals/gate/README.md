# Gate replay tables

Each table runs the new gate rules over a repo's merged PRs into `dev`, newest first. It shows what the new rules would have done with each PR. You read it and fill the last column.

Make one with `review/gate-replay <owner/repo> [--limit N] [--classify <model>]`.

| File | Repo | Classifier |
| --- | --- | --- |
| `agent-forge-2026-12.md` | NoYume/agent-forge | skipped |
| `agent-forge-2026-12-classified.md` | NoYume/agent-forge | `claude-sonnet-5-5` |
| `daniellam-2026-12.md` | NoYume/daniellam | skipped |
| `daniellam-2026-12-classified.md` | NoYume/daniellam | `claude-sonnet-5-5` |

## Which model

On 2026-12-16 Haiku, Sonnet and Opus (all 5.5) each ran three times over both repos, 12 merged PRs in all, 9 of which reached the model.

| Model | Same answer on all three runs | daniellam #5 | daniellam #9 |
| --- | --- | --- | --- |
| `claude-haiku-5-5` | no: #6 was flagged once and passed twice | flagged | flagged |
| `claude-sonnet-5-5` | yes | passed | flagged |
| `claude-opus-5-5` | yes | flagged | flagged |

The models agree on every other PR. #5 steadies two flaky tests by switching off a fade and retrying a hover. The owner marked it not sensitive on 2026-12-16. He said the test was flaky, passing only after CI had been run two or three times, and that the agent had told him why it changed it. Sonnet's answer matches his.

The owner filled in the `sensitive?` column for the 12 PRs the tables held on 2026-12-16. The classified tables now list 43 PRs, 31 in agent-forge and 12 in daniellam, and he has marked 2 of the 31 added since (see "The two-question prompt" below). On the 8 of those 12 that reached the model, Sonnet's answer to the one-question prompt matched the marks he gave that day every time. He marked #9 `yes` because it changes how the stored Spotify access token is read. No fixed rule flags #9, so without the classifier it would have merged unseen. He marked two PRs that the path rule flags as `no`: agent-forge #2, which touches the root `AGENTS.md`, and daniellam #3, which touches `wrangler.jsonc`.

Sonnet is the default, which the owner chose. On 2026-12-17, when both repos moved to enforce, all 26 merged PRs of the two repos were replayed once with Sonnet and once with Opus. The models agreed on 25, including every PR merged during the trial. The one difference was #5 again, so Sonnet stays the default. The model was asked on 9 of the 26, because the fixed rules held the other 17 first.

## The two-question prompt

On 2026-12-19 the classified tables were made again with Sonnet and the prompt that asks two questions: is the change sensitive, and does it make a lasting decision? The model was asked on 14 of the 43 PRs, 7 in each repo. The owner's 12 marks were carried over by PR number.

- Two rows gained `lasting-decision`: agent-forge #37 and #39. Both add a design or a plan under `docs/superpowers/` that settles on a GitHub App, on records kept in check runs and on trusted `pull_request_target` runs. The model also answered `yes` to the first question for both, because the documents describe work on keys, tokens and access checks. #37 had merged without the owner's sign-off.
- One answer to the first question changed on a PR the owner had marked. daniellam #8 adds docs that describe the Spotify tokens and the tables that store them, and changes no behaviour. The owner marked it `no`. The saved run answered `yes`. A second run the same day answered `no` for #8 and gave the same answers as the saved run for the other 11 PRs. So Sonnet's answer on #8 is not steady under this prompt.
- Every other PR that reached the model under both prompts got the same answer to the first question.

The owner marked two of the new rows the same day and changed one earlier mark:

- agent-forge #37 and #39: `yes`. He said the answer depends on who drove the work. A design he settled turn by turn in chat needs no second look, and one an agent wrote alone does. The gate can't tell the two apart, so the safe mark is `yes`, and a design or plan PR that settles a lasting decision waits for his sign-off.
- daniellam #8: `yes`, changed from the `no` he gave on 2026-12-16. He said it deals with a token, so `yes` is the safe mark, and that he would normally say `no` to a PR that changes only docs. The one-question prompt answered `no` for #8, so that answer no longer matches his mark.

The other 29 rows added since 2026-12-16 are unmarked. A fixed rule flags 25 of them, and the model answered `no` to both questions for the remaining 4: agent-forge #10, #20 and #35, and daniellam #17.

## Columns

- **PR**: the PR number.
- **title**: the PR title. A `|` in it is shown as `/`.
- **old**: what the old gate did. `held` if the PR's labels include `needs-review` or `approved`, else `passed`. The old gate held a PR by failing its check until you added `approved`, and the `needs-review` label it added is often gone by merge time.
- **new**: the tier the new rules give. `auto` merges without you. `owner` waits for your sign-off. `blocked` is for a PR with no proof, which the replay never shows (see Proof).
- **reasons**: why the new tier is `owner`. Empty for `auto`. The codes are `path` (a protected path), `size`, `deleted-tests`, `sensitive` (the classifier said the change is sensitive), `lasting-decision` (the classifier said it makes a lasting decision), `classifier-failed` (no usable answer, or `unsure` to either question) and `gate-error` (facts the gate could not trust).
- **proof**: `yes` if the PR's real body has a `## Verification` section with a `Level:` line and a `## How to undo` section, else `no`.
- **classifier**: the model's two answers and its reason, written `<answer>, lasting <lasting>: <reason>`, or one of:
  - `skipped`: the table was made without `--classify`. The classifier answers `no` for every PR.
  - `not asked`: a fixed rule already flagged the PR, so the gate does not ask the model.
  - `error: ...`: the call failed, the output was unusable, the call ran past 120 seconds (`classifier timed out`), or the diff was over 200,000 characters. The gate treats this as a flag.
- **sensitive?**: yours. Write `yes` if the PR should need your sign-off, `no` if it should not.

## Totals line

The line under each table counts the rows: PRs listed, how many the old gate held, how many the new rules put in each tier (`auto`, flagged for you as `owner`, `blocked`), and how many had no proof in the real body.

## How the classified tables were made

Each model call had no tools it can act with: the only entry in its tool list is `StructuredOutput`, which is how it returns the answer. It had no MCP servers, hooks, plugins or skills, no CLAUDE.md or memory files, and no user or project settings, and it stopped after 120 seconds. The model sees only the prompt and the diff.

The tables in this folder were made with the local call, `agent-gate/classify`, which runs the Claude Code CLI on your machine. On GitHub the same prompt, schema, model and flags go through the official action's base action (`anthropics/claude-code-action/base-action`), and the gate checks that action's log for the same tool list before it trusts an answer.

## Proof

A PR older than the proof rule has no proof sections, and its row would come out `blocked` with `no-proof`. So the replay judges each PR as if proof were present: it runs the gate on the real body, and if that gives `no-proof` it runs it again with a stock proof body. The `proof` column says which case it was: `yes` when the real body had the sections, `no` when the stock body stood in. The totals line counts the `no` rows.

## Other things the replay assumes

- Every PR is judged as new and unlabelled, with auto-merge on and no earlier sign-off. Labels are left empty on purpose. The old gate added `needs-review` itself, so feeding it back would flag every PR it held.
- `.github/risk-paths` is read from the repo's default branch as it is now, not as it was when the PR merged.
- Only PRs merged into `dev` are listed.

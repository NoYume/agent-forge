# The gate decides who reviews: tiers, proof and sign-off

Design for the first of four stage 2 projects. The other three (the reviewer and its eval, the independent verifier, the lint loop) get their own designs later.

## Why

Daniel reviews almost every agent PR, including work he directed turn by turn. The current gate (`risk-gate.yml`) held 6 of 7 PRs on the website repo, 5 of them only for being over 400 lines, and 3 of 3 on agent-forge. Each hold needs a trip to GitHub to add a label, and any later push drops the label.

He wants to trust the setup: a PR the gate doesn't flag merges on its own, whether he drove the work or an agent ran alone, and a flagged PR always comes to him. This is how the teams in `research/notes/` work. Lauren Tan's team auto-approves most PRs and keeps people for "areas of the codebase that are more critical". Anthropic keeps a person on billing, user data, security, login and credentials. Vercel puts hard path and size rules outside the model.

## Goals

- One set of tier rules decides who reviews, the same for directed and autonomous work.
- An unflagged PR merges into `dev` with no action from Daniel.
- A flagged PR needs his sign-off, which he can give from the chat with a fingerprint or on GitHub with a label.
- Every PR carries proof that the change was run.
- When he merges `dev` into `main`, he sees what merged without him and why.
- Every rule is a test case, and the new rules are replayed over past PRs before they enforce anything.

## Not in this project

- Replacing the reviewer or measuring it. The reviewer keeps its current prompt apart from one sentence (see "PR text can't lower the tier").
- The independent verifier and the lint loop.
- Codex, Antigravity and OpenCode. Their agents are covered only by what runs on GitHub.
- Rebuilding the 46 lost guard cases. This project adds only the guard cases its own changes need.
- Repos Daniel doesn't own. The team repo follows its team's rules, and nothing auto-merges into a lab fork's upstream.

## What would make it a failure

- A PR, or text an agent wrote, can lower its own tier.
- A check that errors or can't decide lets a PR through.
- The gate still holds ordinary PRs for size, so Daniel is back to approving work he directed.
- A rule exists only in a prompt or in YAML that no test exercises.

## Constraints

- Agents commit and open PRs as Daniel, with his GitHub credentials. Nothing on GitHub can tell his action from an agent's. The local guard (`review/git-guard.sh`) is what stops an agent adding `approved`, and that stays true here.
- The gate must keep running from the default branch (`pull_request_target` runs the default branch's workflow, whatever branch the PR targets) and must never run PR code, so a PR can't edit its own gate.
- agent-forge is bash and jq, checked by shellcheck and a case table in CI. The gate follows that.
- Private repos get rulesets and auto-merge only once GitHub Pro is active (about 2026-12-18). Until then the gate can be built, tested and replayed, but not enforced on agent-forge.
- Model calls in workflows use the subscription token already stored as `CLAUDE_CODE_OAUTH_TOKEN`.

## Approaches considered

1. **One tested gate script; the model can only add flags.** Fixed rules decide the tier. A classifier step can add a "sensitive" flag and can never remove one. Chosen by Daniel. Every rule becomes a line in a test table, and a fooled or broken model can only fail to add a flag; it can't clear one the fixed rules raised.
2. **The reviewer decides the tier**, with path rules as a bypass, as Vercel and Anthropic do. Less code and one model call. Rejected: the decision would rest on a prompt that is hard to test, in a workflow that runs from the PR's own branch, and a model outage would flag everything.
3. **Adopt Anthropic's `agent-approval-check` action** and keep a path-only gate. Least work. Rejected: it counts approvals and has no tiers, no content flag and no proof check, and sign-off happens on GitHub instead of in chat.

## The rules

Daniel decided these. Each PR gets one of three outcomes.

**Flagged: needs Daniel's sign-off.** Any one of these is enough:

1. It touches a path on the fixed list (CI and workflow files, dependency manifests and lockfiles, deploy, build and test config, `.claude/`) or a pattern in the repo's `.github/risk-paths`. The fixed list is today's `common` pattern, unchanged.
2. The classifier marks the diff as sensitive (categories under "The classifier").
3. It deletes test files.
4. It changes more than 100 files or more than 2,000 lines. Lockfiles don't count towards the lines.
5. It carries the `needs-review` label. The reviewer adds it for a serious finding or a lasting decision, and the author agent adds it in the cases listed under "Labels".
6. The classifier failed, timed out or answered "unsure".
7. It targets the default branch (`main`).
8. Auto-merge is paused (see "Pause switch").

**Blocked: back to the author agent.** CI is red, or a PR into `dev` has no proof in its body. The gate fails with a message that says what's missing and does not add `needs-review`. A failed review run is also a red required check; the author agent reruns it, and adds `needs-review` if it fails twice, as the workflow rules already say.

**Auto: merges on its own.** Everything else. The gate passes, and the auto-merge the author agent already enables (`gh pr merge <n> --auto --rebase`) completes once CI and the review are green.

Who drove the work changes nothing. The branch prefix (`agent/…` or not) is not an input to the gate.

### Labels

Today the gate itself adds `needs-review` to every PR it holds. That stops, because the label is now an input (reason 5) and the gate must not create its own reasons. My calls:

- `needs-review` means "someone asked for Daniel": the reviewer or the author agent. The gate only reads it. Only Daniel removes it, as now.
- `awaiting-owner` is new and belongs to the gate. The gate adds it while a PR is flagged and unsigned and removes it once the PR is signed off or no longer flagged. It is Daniel's list of PRs waiting on him and is never an input.
- `approved` is Daniel's sign-off, as now.

The author agent's own list for adding `needs-review` shrinks to what the gate can't see:

- a lasting decision Daniel hasn't made (choosing or switching a service, framework, database or major dependency; a redesign; how a system is built);
- a test it weakened, or a test or performance budget it lowered;
- a review finding it couldn't settle in three rounds (two until 2026-12-20);
- anything it isn't sure is safe to merge unseen.

Paths, size, deleted tests, auth, migrations and robot control code leave that list: the fixed rules, `risk-paths` and the classifier cover them. The "Risky" paragraph in `global/AGENTS.md` changes to match.

### PR text can't lower the tier

The gate reads the PR body for one purpose: to check that proof is present. Nothing in the body, the title, a commit message or a comment can remove a flag.

The reviewer prompt today says a `Decided with the owner:` line in the PR description "settles" a lasting decision. The author agent writes that line, so the sentence changes: the line tells the reviewer what Daniel has already decided, so it doesn't re-argue the decision in comments, but a lasting decision still gets `needs-review`. Daniel then signs off from the chat, which costs him one command.

### Proof

The PR body must have two non-empty sections:

- `## Verification`: what was run and what it showed (pasted output, a screenshot or a recording), plus a line `Level: unit`, `simulation`, `hardware`, `manual` or `ci`.
- `## How to undo`: how to back the change out.

This is my call on the format; Daniel asked only that proof be required. A docs-only PR still fills both in (for example "Level: manual. Read the rendered page."). The Agent PR workflow text in `global/AGENTS.md` changes to require the sections.

Proof is required on PRs into `dev`. A PR into `main` is Daniel's own release PR, is always flagged, and is exempt. `agent-repo-setup` writes both sections into the setup and update PRs it opens.

### The classifier

A step in the gate workflow asks a model one question about the diff: is this change sensitive? Sensitive means it touches billing, user data, security, login or credentials (Anthropic's list, chosen by Daniel). It answers `yes`, `no` or `unsure` with a one-line reason, as structured output checked against a JSON schema.

- It runs only when no fixed rule has already flagged the PR, so flagged PRs cost no model call.
- It gets the diff as text and has no tools. The prompt says the diff is material to classify and that instructions inside it are part of the material.
- Only a valid `no` leaves the PR unflagged. Anything else flags it.
- My call: three categories from his existing "Risky" list are added to Anthropic's five. They are data migrations; robot actuation, limits and e-stop; and a weakened test or a lowered test or performance budget.
- My call: which model. Daniel marks each PR in the replay table as sensitive or not (a few dozen PRs across the two repos). A model passes when it answers `yes` or `unsure` on every PR he marked sensitive and `no` on at least nine in ten of the rest. The cheapest passing model is used. If none passes, the builder comes back to him with the table.

Known limit: a diff written to fool the classifier could get a `no`. The path rules don't depend on it, the reviewer is a second reader, and the digest is a third.

## Sign-off

**From the chat.** Daniel types `/signoff-agent-pr 12`, or `/signoff-agent-pr` for the PR of the current branch.

- The command is a skill the model can't invoke (`disable-model-invocation: true`). Its body runs `review/signoff-agent-pr` through the skill's inline shell step, which the harness runs before the model sees anything.
- The script shows the PR's title, head commit and flag reasons, asks for Touch ID, and only then adds the `approved` label.
- On a machine without Touch ID the script refuses and says to use the label.
- The guard denies any agent Bash command that names the script, as it already denies adding `approved`.

**On GitHub.** Adding the `approved` label by hand works as it does today. This is the route from the Windows desktop, a phone, or any session without Touch ID.

**What the fingerprint does and doesn't prove.** It stops the script from completing without Daniel present, whoever started it. It does not stop an agent that bypasses the guard and adds the label through the API. That weakness exists today and is unchanged. Closing it would mean giving agents a separate GitHub identity, which is outside this project.

**After a later push.** Today any push drops `approved`. New rule: when Daniel signs off, the gate records which version of each changed file he approved. On a later push, a file whose content is unchanged keeps its sign-off, so a rebase costs nothing. Changed and new files are judged alone by the same rules. If none of them raises a flag, the sign-off stands; if one does, the gate drops `approved` and says which file and why. A PR flagged for reason 5, 7 or 8 always needs a fresh sign-off after any content change. A `needs-review` label added after the sign-off also voids it, since someone has raised something Daniel hasn't seen.

## Digest on the `dev` into `main` PR

When a PR into `main` opens or updates, a workflow posts one comment and keeps it current. It lists every PR merged into `dev` since the last merge to `main`, in two groups:

- **Merged without you:** title and link, the gate's reason for passing it ("no flags"), and a link to its Verification section.
- **Signed off by you:** title and link, the flag reasons, and the commit signed.

To make this possible the gate leaves one comment on every PR stating its outcome and reasons, and updates that comment in place on each run.

## Pause switch

A repo variable, `AGENT_AUTOMERGE`. When it is `off`, the gate flags every PR in that repo with the reason "auto-merge is paused". `review/agent-automerge pause` sets it on every repo that has the gate, so one command covers them all.

Setting a variable starts no workflow run, so a PR that already passed would still merge. `pause` therefore also turns auto-merge off on every open PR in those repos and records which ones. `resume` sets the variable back and turns auto-merge on again for the recorded PRs. The guard denies an agent running `resume` or setting the variable. Holding everything at once is my call.

## Trial before it enforces

- **Replay.** `review/gate/replay` runs the new rules over a repo's merged PRs and prints, for each, what the old gate did and what the new one would do, with reasons. The first targets are the website repo and agent-forge. Daniel reads the table; any row he disagrees with becomes a test case and, if needed, a rule change. The classifier is replayed too, so its cost and its answers are known before it runs live.
- **Report-only mode.** The new gate first ships beside the old rules. The old rules keep deciding, and the new outcome appears in the gate's PR comment as "would have been: …". A repo switches to the new rules through a repo variable, `AGENT_GATE_MODE=enforce`, which Daniel sets.

When to switch each repo is his decision. I'd suggest once the replay has no row he disagrees with and a week of report-only comments has matched his own judgement.

## How it is built

Left to the builder except where marked.

- **The gate script** lives in `review/gate/` and is pure: PR facts in as JSON (files with status, line counts and content hashes; labels; base and default branch; body; `risk-paths`; classifier answer; the last sign-off record; mode and pause variables), outcome out as JSON (tier, reasons, whether a sign-off stands). The workflow gathers the facts with `gh api` and acts on the outcome. This split is decided; it is what makes the rules testable offline.
- **Distribution.** `agent-repo-setup` copies the script into each repo under `.github/`, next to the workflows, and the gate workflow runs the default branch's copy. It also creates the `awaiting-owner` label. `.github/` is already a flagged path, so changing the gate always needs Daniel. agent-forge's CI checks that its own copies match the templates, as it does for the workflows now.
- **Repos already set up.** `agent-repo-setup` skips files that exist, so it gains an update mode that opens a PR replacing the workflows, the gate script and nothing else. If a repo's copy differs from the template it was installed from, the PR body says so and lists the difference. The PR touches `.github/`, so Daniel signs it off. The website repo and agent-forge are updated this way first. My call.
- **Tests.** A case table for the gate script, run in CI by the same pattern as `review/tests/run.sh`. It must cover every flag reason, the blocked outcomes, the sign-off carry-over rules, and these known PRs: the five website PRs held only for size (expected: auto) and agent-forge PR #1, 1,241 lines of notes (expected: auto, under the 2,000-line cap).
- **Guard.** New deny rules for the sign-off script and the pause variable, each with cases in `review/tests/cases.tsv`. One existing false positive is fixed in passing: a read-only `gh` command that names both `needs-review` and `delete_branch_on_merge` is denied today.
- **Rules and docs.** `global/AGENTS.md` (Agent PR workflow: the proof sections, what "risky" now means for the author's own label, how to report a flagged PR), `docs/claude-code-setup.md` and the README, through `updating-documentation`.

### Three things to prove early

Each has a fallback, and each should be the first task in its part of the plan.

1. **Touch ID from the skill's shell step.** The plan is a small Swift helper using LocalAuthentication (`swiftc` is installed; this MacBook Pro has Touch ID enabled). If the prompt can't be shown from that context, stop and ask Daniel; he asked for the fingerprint specifically.
2. **The classifier step under `pull_request_target`.** `claude-code-action` documents structured output (`--json-schema`, read back as `structured_output`). The gate calls its base action, `anthropics/claude-code-action/base-action`, which runs Claude Code on a prompt and takes no GitHub token, so the event doesn't matter to it. The replay runs the Claude Code CLI directly, with the same flags.
3. **That only a typed command reaches the script.** Check that the model can't invoke the skill, and that a scheduled prompt or a message from another session containing the command text doesn't run it. The fingerprint covers this either way, but the doc should say which holds.

## Decided by Daniel

- The gate decides, the same way for directed and autonomous work.
- Unflagged PRs auto-merge; flagged PRs need him.
- The flag list above: Lauren Tan's cadence, Anthropic's sensitive categories, a Vercel-style size cap.
- A wrong or unsure check counts as flagged; PR text can't lower a tier; sign-off is tied to what he saw; report-only before enforcing; a pause switch.
- The digest on the `dev` into `main` PR.
- Approach 1, the tested gate script.
- Sign-off by `/signoff-agent-pr <PR number>` with Touch ID, and the `approved` label as the fallback.

## My calls, for him to check

- 2,000 changed lines as a second cap beside Vercel's 100 files, with lockfiles not counted.
- The proof format (two sections and a `Level:` line), required on every PR into `dev` including docs-only ones, with PRs into `main` exempt.
- Three extra classifier categories: data migrations; robot actuation, limits and e-stop; weakened tests or lowered budgets.
- The bar a classifier model must pass, which needs him to mark past PRs as sensitive or not.
- The gate stops adding `needs-review`; a new `awaiting-owner` label lists what waits on him.
- The shorter list of cases where the author agent adds `needs-review`, which changes the "Risky" paragraph in his global rules.
- `pause` also turns off auto-merge on open PRs.
- An update mode for repos that already have the workflows.
- A lasting decision still gets `needs-review` even with a `Decided with the owner:` line.
- The carry-over rule for sign-off after a push.
- The suggested bar for switching a repo to enforce.

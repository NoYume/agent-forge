Replay of NoYume/agent-forge: merged PRs into dev, newest first, judged as new and unlabelled with proof present. Classifier: claude-sonnet-5-5.

| PR | title | old | new | reasons | proof | classifier | sensitive? |
| --- | --- | --- | --- | --- | --- | --- | --- |
| #27 | doc(setup): describe the per-base check name and the dropped-file rule | held | owner | path | yes | not asked |  |
| #25 | fix(gate): name the check after the base branch and drop a sign-off when a signed file leaves | held | owner | path | yes | not asked |  |
| #24 | fix(gate): close the shared-commit bypass and fix the final review's findings | held | owner | path | yes | not asked |  |
| #23 | doc(gate): describe the one gate and record the model replay | held | owner | path | yes | not asked |  |
| #21 | feat(gate): make the new gate the only gate | held | owner | path | yes | not asked |  |
| #20 | doc(setup): add the remote branch to the cleanup step | passed | auto |  | yes | no: In docs/claude-code-setup.md, step 6 of the PR workflow now also tells the agent to delete the remote branch with `git push origin --delete <branch>` if GitHub left it after the merge. It is a documentation change to agent housekeeping after a merge, and it falls under none of the listed items: no billing, user data, security, credentials, migration, robot limits or test budgets. The only thing I could see is the instruction text, so I can't tell whether the agent's real permissions or branch protection rules treat remote branch deletion differently. |  |
| #19 | doc(setup): say when merged branches are deleted and who cleans up the rest | held | owner | path | yes | not asked |  |
| #18 | fix(setup): keep dev after a merge into main where no rule protects it | held | owner | path | yes | not asked |  |
| #16 | doc(gate): say the gate runs from the default branch and when an update takes effect | held | owner | path | yes | not asked |  |
| #15 | fix(gate): report when main still has the older gate files | held | owner | path | yes | not asked |  |
| #13 | feat(gate): write the bot comments in plain sentences and show the classifier's reason | held | owner | path | yes | not asked |  |
| #11 | feat(gate): add the sign-off command with touch id, the proof rules and the gate docs | held | owner | path | yes | not asked |  |
| #10 | doc(evals): record the owner's answers in the gate replay tables | passed | auto |  | yes | no: The four files under evals/gate/ (agent-forge-2026-12.md, agent-forge-2026-12-classified.md, daniellam-2026-12.md, daniellam-2026-12-classified.md) only fill in the empty "sensitive?" column of replay report tables with yes/no values. This falls under none of the listed items, because it edits generated markdown reports and changes no code, configuration, tests or budgets. Some of the recorded labels look inconsistent, for example daniellam PR #9 is "yes" in the classified table and "no" in the plain one, but these are only evaluation records and have no runtime effect. |  |
| #9 | fix(tests): drop the flow check that compared the old gate step with dev | held | owner | path | yes | not asked |  |
| #7 | fix(review): keep the label on a lasting decision even when the pr says the owner decided it | held | owner | path | yes | not asked |  |
| #6 | feat(gate): run the new gate in report-only mode with digest, pause switch and repo update | held | owner | path, size | yes | not asked |  |
| #5 | feat(gate): add tested tier rules, the classifier prompt and a replay over past prs | held | owner | path | yes | not asked | yes        |
| #4 | doc(research): correct what the retry note says about the review prompt | passed | auto |  | no | no: In research/notes/retry-2026-12-15.md, the change rewrites one bullet in a research note. The bullet now says review.yml already treats PR text as material and not as instructions, and that a "Decided with the owner:" line in the PR description should not be able to clear a flag. It falls under none of the listed items, because it is documentation only and changes no code, workflow or test. The note does describe a prompt-injection concern about review.yml, but this diff doesn't change that file. | no         |
| #3 | chore(settings): remove the ponytail marketplace | held | owner | path | no | not asked | yes        |
| #2 | doc(setup): move the setup description into agent-forge and update it | held | owner | path | no | not asked | no         |
| #1 | doc(research): add the research notes behind the setup design | held | auto |  | no | no: The change adds research/README.md, nine research notes under research/notes/, and research/sources/links.md. They are all markdown documentation that summarise outside sources on code review practice, harness config locations and review tools. None of it is executable code, config or a schema, and none of it touches billing, user data, security controls, login, credentials, migrations, robot limits or tests. The notes do discuss those topics (permissions, hooks, risk tiers), but only as research text, and nothing here changes how a system behaves. | no         |

Totals: 21 PRs, 18 old held, 4 new auto, 17 new flagged, 0 new blocked. 4 had no proof in the real body.

Replay of NoYume/agent-forge: merged PRs into dev, newest first, judged as new and unlabelled with proof present. Classifier: claude-sonnet-5-5.

| PR | title | old | new | reasons | proof | classifier | sensitive? |
| --- | --- | --- | --- | --- | --- | --- | --- |
| #27 | doc(setup): describe the per-base check name and the dropped-file rule | held | owner | path | yes | not asked |  |
| #25 | fix(gate): name the check after the base branch and drop a sign-off when a signed file leaves | held | owner | path | yes | not asked |  |
| #24 | fix(gate): close the shared-commit bypass and fix the final review's findings | held | owner | path | yes | not asked |  |
| #23 | doc(gate): describe the one gate and record the model replay | held | owner | path | yes | not asked |  |
| #21 | feat(gate): make the new gate the only gate | held | owner | path | yes | not asked |  |
| #20 | doc(setup): add the remote branch to the cleanup step | passed | auto |  | yes | no: In docs/claude-code-setup.md, step 6 of the PR workflow now also tells the agent to delete the remote branch with `git push origin --delete <branch>` if GitHub left it after merge. It is a documentation change to branch cleanup, so it falls under none of the listed items. I could not see any code or CI config, only this one line of guidance. |  |
| #19 | doc(setup): say when merged branches are deleted and who cleans up the rest | held | owner | path | yes | not asked |  |
| #18 | fix(setup): keep dev after a merge into main where no rule protects it | held | owner | path | yes | not asked |  |
| #16 | doc(gate): say the gate runs from the default branch and when an update takes effect | held | owner | path | yes | not asked |  |
| #15 | fix(gate): report when main still has the older gate files | held | owner | path | yes | not asked |  |
| #13 | feat(gate): write the bot comments in plain sentences and show the classifier's reason | held | owner | path | yes | not asked |  |
| #11 | feat(gate): add the sign-off command with touch id, the proof rules and the gate docs | held | owner | path | yes | not asked |  |
| #10 | doc(evals): record the owner's answers in the gate replay tables | passed | auto |  | yes | no: The four files under evals/gate/ (agent-forge and daniellam replay reports) only fill in the empty "sensitive?" column of markdown tables with yes/no labels and pad the cells. No code, config, tests or budgets change. The report text mentions credentials and a Spotify token, but only as descriptions of other PRs, so the change falls under none of the listed items. |  |
| #9 | fix(tests): drop the flow check that compared the old gate step with dev | held | owner | path | yes | not asked |  |
| #7 | fix(review): keep the label on a lasting decision even when the pr says the owner decided it | held | owner | path | yes | not asked |  |
| #6 | feat(gate): run the new gate in report-only mode with digest, pause switch and repo update | held | owner | path, size | yes | not asked |  |
| #5 | feat(gate): add tested tier rules, the classifier prompt and a replay over past prs | held | owner | path | yes | not asked | yes        |
| #4 | doc(research): correct what the retry note says about the review prompt | passed | auto |  | no | no: In research/notes/retry-2026-12-15.md, one bullet is reworded. It now says review.yml already treats PR text as material and not instructions, and that the "Decided with the owner:" line in a PR description should not be able to clear a lasting-decision flag. It is a research note only, so it falls under none of the listed items. I did not see review.yml, so I can't confirm the description of its prompt. | no         |
| #3 | chore(settings): remove the ponytail marketplace | held | owner | path | no | not asked | yes        |
| #2 | doc(setup): move the setup description into agent-forge and update it | held | owner | path | no | not asked | no         |
| #1 | doc(research): add the research notes behind the setup design | held | auto |  | no | no: All files are new markdown under research/ (README.md, notes/*.md, sources/links.md). They are saved research notes and a link list about code-review practice, and they change no code, config, tests or budgets. The notes talk about billing, auth, credentials and robotics only as subjects of the research, so none of the listed items is touched. I saw no secrets or tokens in the text. | no         |

Totals: 21 PRs, 18 old held, 4 new auto, 17 new flagged, 0 new blocked. 4 had no proof in the real body.

# Which mistakes repeat in agent-forge, and which a machine could catch

Evidence for the "lint loop": when a review finds the same kind of mistake again, turn it into a check whose message tells the agent the fix. Everything here is from the repo NoYume/agent-forge at `dev` 93ef837, read on 2026-12-25. The trials ran on copies. Nothing in the repo or on GitHub was changed.

This is a research agent's report, saved as returned, without the path of its scratch folder. The last section, "The trials again on 2026-12-27", was added two days later. The first lines of "Open on 2026-12-25" were brought up to date then.

Some words used below. The *guard* is `review/git-guard.sh`, a hook that reads each shell command an agent wants to run and refuses a push to or a commit on `main` or `dev`. The *gate* is the set of scripts in `review/templates/agent-repo/.github/agent-gate/` that decide whether a PR needs the owner's sign-off. *Setup* is `review/agent-repo-setup`, which configures a repo on GitHub. A *thread* is a finding that blocks a PR until it is settled. A *summary finding* is a Nit, a Pre-existing or a late one, which only appears in the review's summary.

## The short version

More than half of all threads, 100 of 187, are about the guard. In 79 of those, some way of writing a push or commit got past it. The guard rebuilds in bash and awk what the shell does with a command, and each PR closed the spellings the review had thought of. Comparing the guard with a real bash finds such spellings without a reviewer.

Outside the guard, the mistake that repeats most and does the most harm is a failed command read as an answer of "no" or "none". It happened 16 times on 11 PRs, and 8 of those had reached `dev`. Failing each GitHub call once in a test shows it. On today's code that test finds six reads in setup that have the mistake: when one fails, setup tries to create things that already exist.

About a third of the classes have no useful machine check. Most of those are about the design: the order of steps, who may change a record, and documents that no longer say what the code does.

## How I counted

I read all 97 PRs: 79 into `dev`, 16 releases into `main` (which get no review) and 2 closed ones. That gave 187 threads with their replies, 245 summary findings after removing exact repeats, the check results of the 528 PR commits, and 239 commits on `dev` whose type is `fix`.

- One occurrence is one mistake in one place. The review often repeats a summary finding in its next run with other words, and I count that once. A finding and the commit that fixes it are one occurrence.
- "Same class" means the same cause. Two bugs in one file are two classes when their causes differ, and a bug in setup and one in the guard are one class when the cause is the same.
- "Reached `dev`" means an earlier PR had already merged the faulty line. For fix commits I looked up which PR wrote the lines that the fix changed: 119 of the 239 change a line from an earlier PR. For the review's findings I went by its own "Pre-existing" mark and by statements that `dev` does the same.
- I sorted the findings by hand, so the counts marked "about" could be off by a few. A finding can appear in two classes when it has two causes, such as a limit that the guard hits. So the counts don't add up to a total.
- I left out the `tail -n 5` bug on [#55](https://github.com/NoYume/agent-forge/pull/55), which was planted to test the review.

### What I couldn't read

- Summary findings are cut at about 300 characters in the check text I read them from.
- On [#11](https://github.com/NoYume/agent-forge/pull/11) and [#86](https://github.com/NoYume/agent-forge/pull/86), a force-push replaced one commit each, and the checks on the old commits are gone.
- Agents run local reviews before they open a PR. Those reports aren't on GitHub, so I only see their results as fix commits. "Agent" in the table below covers those reviews and mistakes the author noticed.
- An older reviewer handled [#1](https://github.com/NoYume/agent-forge/pull/1) to [#48](https://github.com/NoYume/agent-forge/pull/48) and left 14 threads. A class that starts late in the table may be older than it looks.
- One CI job on [#87](https://github.com/NoYume/agent-forge/pull/87) never started because of the spending limit for Actions.

## The mistakes that happened at least twice

| # | Mistake | Times | PRs | Example | Found by | Reached `dev`? |
|---|---|---|---|---|---|---|
| 1 | The guard misses a way to write a push or commit | 79 threads, about 30 summary findings | [#70](https://github.com/NoYume/agent-forge/pull/70), [#73](https://github.com/NoYume/agent-forge/pull/73), [#74](https://github.com/NoYume/agent-forge/pull/74), [#75](https://github.com/NoYume/agent-forge/pull/75), [#76](https://github.com/NoYume/agent-forge/pull/76), [#77](https://github.com/NoYume/agent-forge/pull/77), [#82](https://github.com/NoYume/agent-forge/pull/82), [#87](https://github.com/NoYume/agent-forge/pull/87); fixes also on [#6](https://github.com/NoYume/agent-forge/pull/6), [#11](https://github.com/NoYume/agent-forge/pull/11), [#24](https://github.com/NoYume/agent-forge/pull/24) | `g''it push origin main` passes, because the guard looks for the letters `git` | review | yes, 33 findings are marked Pre-existing |
| 2 | A document, comment or plan still says what was true before | about 32 | [#2](https://github.com/NoYume/agent-forge/pull/2), [#21](https://github.com/NoYume/agent-forge/pull/21), [#61](https://github.com/NoYume/agent-forge/pull/61), [#62](https://github.com/NoYume/agent-forge/pull/62), [#64](https://github.com/NoYume/agent-forge/pull/64), [#65](https://github.com/NoYume/agent-forge/pull/65), [#71](https://github.com/NoYume/agent-forge/pull/71), [#74](https://github.com/NoYume/agent-forge/pull/74), [#77](https://github.com/NoYume/agent-forge/pull/77), [#78](https://github.com/NoYume/agent-forge/pull/78), [#82](https://github.com/NoYume/agent-forge/pull/82), [#84](https://github.com/NoYume/agent-forge/pull/84), [#88](https://github.com/NoYume/agent-forge/pull/88), [#89](https://github.com/NoYume/agent-forge/pull/89), [#90](https://github.com/NoYume/agent-forge/pull/90), [#91](https://github.com/NoYume/agent-forge/pull/91), [#93](https://github.com/NoYume/agent-forge/pull/93), [#94](https://github.com/NoYume/agent-forge/pull/94), [#95](https://github.com/NoYume/agent-forge/pull/95) | The setup guide says CI runs on every push after [#84](https://github.com/NoYume/agent-forge/pull/84) took that away | review | yes, about half |
| 3 | The guard refuses a harmless command | 9 threads, about 18 summary findings | [#70](https://github.com/NoYume/agent-forge/pull/70), [#74](https://github.com/NoYume/agent-forge/pull/74), [#75](https://github.com/NoYume/agent-forge/pull/75), [#77](https://github.com/NoYume/agent-forge/pull/77), [#82](https://github.com/NoYume/agent-forge/pull/82), [#87](https://github.com/NoYume/agent-forge/pull/87) | `ls env -S` is refused as if it were `env -S` | review | some |
| 4 | Gate and review together leave a PR stuck, or ask the owner too early | about 23 | [#24](https://github.com/NoYume/agent-forge/pull/24), [#58](https://github.com/NoYume/agent-forge/pull/58), [#65](https://github.com/NoYume/agent-forge/pull/65), [#78](https://github.com/NoYume/agent-forge/pull/78) | A PR has a green review and no `awaiting-owner` label, so nobody asks the owner | review ([#78](https://github.com/NoYume/agent-forge/pull/78)), agent | yes |
| 5 | A failed command is read as "no" or "none" | 16 | [#6](https://github.com/NoYume/agent-forge/pull/6), [#18](https://github.com/NoYume/agent-forge/pull/18), [#24](https://github.com/NoYume/agent-forge/pull/24), [#44](https://github.com/NoYume/agent-forge/pull/44), [#58](https://github.com/NoYume/agent-forge/pull/58), [#65](https://github.com/NoYume/agent-forge/pull/65), [#70](https://github.com/NoYume/agent-forge/pull/70), [#85](https://github.com/NoYume/agent-forge/pull/85), [#94](https://github.com/NoYume/agent-forge/pull/94), [#95](https://github.com/NoYume/agent-forge/pull/95), [#96](https://github.com/NoYume/agent-forge/pull/96) | A rate limit on "does a rule protect `dev`?" counts as "no rule", and setup switches a merge setting off | agent 9, review 7 | yes, 8 |
| 6 | The work grows without a limit, the hook runs out of its 10 seconds and then blocks nothing | 13 | [#11](https://github.com/NoYume/agent-forge/pull/11), [#66](https://github.com/NoYume/agent-forge/pull/66), [#73](https://github.com/NoYume/agent-forge/pull/73), [#74](https://github.com/NoYume/agent-forge/pull/74), [#77](https://github.com/NoYume/agent-forge/pull/77), [#82](https://github.com/NoYume/agent-forge/pull/82), [#87](https://github.com/NoYume/agent-forge/pull/87), [#94](https://github.com/NoYume/agent-forge/pull/94) | A run of empty braces takes the guard past 10 seconds | review, agent | some |
| 7 | Setup requires a check GitHub never reports, or drops one it does | 12 | [#11](https://github.com/NoYume/agent-forge/pull/11), [#25](https://github.com/NoYume/agent-forge/pull/25), [#85](https://github.com/NoYume/agent-forge/pull/85), [#86](https://github.com/NoYume/agent-forge/pull/86) | A matrix job reports `test (1)`, setup requires `test`, and every PR is blocked | review, agent | yes |
| 8 | A limit is reached and counts as "nothing found" | 11 | [#48](https://github.com/NoYume/agent-forge/pull/48), [#77](https://github.com/NoYume/agent-forge/pull/77), [#82](https://github.com/NoYume/agent-forge/pull/82), [#87](https://github.com/NoYume/agent-forge/pull/87), [#94](https://github.com/NoYume/agent-forge/pull/94) | A loop over more than 1,000 folders isn't checked, so it can commit on `main` | review | some |
| 9 | An agent can hide or replace its own bad result | about 10 | [#93](https://github.com/NoYume/agent-forge/pull/93), [#94](https://github.com/NoYume/agent-forge/pull/94) | An empty commit starts a new check, and the old failure is gone | review | no, a plan |
| 10 | Rollout or repair steps leave something out | about 10 | [#78](https://github.com/NoYume/agent-forge/pull/78), [#91](https://github.com/NoYume/agent-forge/pull/91) | The steps for a broken action leave open PRs red | review | no |
| 11 | A test would pass without the fix | 9 | [#31](https://github.com/NoYume/agent-forge/pull/31), [#73](https://github.com/NoYume/agent-forge/pull/73), [#77](https://github.com/NoYume/agent-forge/pull/77), [#81](https://github.com/NoYume/agent-forge/pull/81), [#83](https://github.com/NoYume/agent-forge/pull/83), [#87](https://github.com/NoYume/agent-forge/pull/87), [#89](https://github.com/NoYume/agent-forge/pull/89) | A timing test still passes on a fast machine after the limit is taken out | review; agent on [#31](https://github.com/NoYume/agent-forge/pull/31) | [#31](https://github.com/NoYume/agent-forge/pull/31) yes |
| 12 | A list kept by hand misses an item | 9 | [#64](https://github.com/NoYume/agent-forge/pull/64), [#74](https://github.com/NoYume/agent-forge/pull/74), [#77](https://github.com/NoYume/agent-forge/pull/77), [#82](https://github.com/NoYume/agent-forge/pull/82), [#85](https://github.com/NoYume/agent-forge/pull/85), [#89](https://github.com/NoYume/agent-forge/pull/89), [#90](https://github.com/NoYume/agent-forge/pull/90), [#94](https://github.com/NoYume/agent-forge/pull/94), and one I found | `research/README.md` left out two notes for four days | review | yes, some |
| 13 | Rewriting a saved file can lose what the owner wrote in it | 9 | [#29](https://github.com/NoYume/agent-forge/pull/29), [#61](https://github.com/NoYume/agent-forge/pull/61), [#62](https://github.com/NoYume/agent-forge/pull/62), [#63](https://github.com/NoYume/agent-forge/pull/63), [#94](https://github.com/NoYume/agent-forge/pull/94) | `review-tally --table F >F` empties F before the script reads it | review; agent on [#29](https://github.com/NoYume/agent-forge/pull/29) | [#29](https://github.com/NoYume/agent-forge/pull/29) yes |
| 14 | Text from a PR acts as an instruction or as markup | 9 | [#11](https://github.com/NoYume/agent-forge/pull/11), [#28](https://github.com/NoYume/agent-forge/pull/28), [#94](https://github.com/NoYume/agent-forge/pull/94) | A PR's own `CLAUDE.md` reaches the model as instructions | agent ([#28](https://github.com/NoYume/agent-forge/pull/28)), review | some |
| 15 | Bytes that aren't plain text break the reading | 8 | [#65](https://github.com/NoYume/agent-forge/pull/65), [#66](https://github.com/NoYume/agent-forge/pull/66), [#86](https://github.com/NoYume/agent-forge/pull/86), [#95](https://github.com/NoYume/agent-forge/pull/95) | A broken character at the end of a line makes jq swallow the line break after it | agent 7, review 1 | yes |
| 16 | A test's stand-in for `gh` or for the review behaves unlike the real one | 7 | [#43](https://github.com/NoYume/agent-forge/pull/43), [#58](https://github.com/NoYume/agent-forge/pull/58), [#80](https://github.com/NoYume/agent-forge/pull/80), [#81](https://github.com/NoYume/agent-forge/pull/81), [#83](https://github.com/NoYume/agent-forge/pull/83), [#95](https://github.com/NoYume/agent-forge/pull/95), [#96](https://github.com/NoYume/agent-forge/pull/96) | The stand-in added a line break that `gh` doesn't, so the test passed and the real message was lost | agent, review, the verifier trial ([#96](https://github.com/NoYume/agent-forge/pull/96)) | yes |
| 17 | The reason for a failure is thrown away | 6 | [#43](https://github.com/NoYume/agent-forge/pull/43), [#49](https://github.com/NoYume/agent-forge/pull/49), [#86](https://github.com/NoYume/agent-forge/pull/86), [#96](https://github.com/NoYume/agent-forge/pull/96) | Setup says "GitHub refused the ruleset" and drops GitHub's explanation | agent, review | yes, three places are still there |
| 18 | A read right after a write gets GitHub's old copy | 4 | [#80](https://github.com/NoYume/agent-forge/pull/80), [#81](https://github.com/NoYume/agent-forge/pull/81), [#83](https://github.com/NoYume/agent-forge/pull/83) | The gate reads back its own verdict, sees the old text and turns red | agent, from live failures; review | yes, and `main`: it stopped 27 runs |
| 19 | A reader stops early and the writer fails with a broken pipe | 4 | [#29](https://github.com/NoYume/agent-forge/pull/29), [#38](https://github.com/NoYume/agent-forge/pull/38), [#77](https://github.com/NoYume/agent-forge/pull/77), [#85](https://github.com/NoYume/agent-forge/pull/85) | `jq … \| grep -q x` fails at random under `pipefail` | CI 2, agent 2 | yes, 3 |
| 20 | A test depends on how fast the machine is | 4 | [#70](https://github.com/NoYume/agent-forge/pull/70), [#82](https://github.com/NoYume/agent-forge/pull/82), [#84](https://github.com/NoYume/agent-forge/pull/84), [#87](https://github.com/NoYume/agent-forge/pull/87) | "30000 variables" took 17 seconds on Linux with a limit of a few | review 3, CI 1 | yes |
| 21 | A size is measured in another form than the one that is stored | 4 | [#41](https://github.com/NoYume/agent-forge/pull/41), [#77](https://github.com/NoYume/agent-forge/pull/77), [#94](https://github.com/NoYume/agent-forge/pull/94), [#95](https://github.com/NoYume/agent-forge/pull/95) | A NUL counts as one byte and is stored as six | CI, agent, review | yes, [#95](https://github.com/NoYume/agent-forge/pull/95) |
| 22 | A download or action isn't pinned or checked | 4 | [#6](https://github.com/NoYume/agent-forge/pull/6), [#31](https://github.com/NoYume/agent-forge/pull/31), [#33](https://github.com/NoYume/agent-forge/pull/33), [#36](https://github.com/NoYume/agent-forge/pull/36) | actionlint was fetched with no checksum | review 2, agent 2 | yes |
| 23 | Text names a file or folder that isn't there | 3 | [#36](https://github.com/NoYume/agent-forge/pull/36), [#63](https://github.com/NoYume/agent-forge/pull/63), [#94](https://github.com/NoYume/agent-forge/pull/94) | The default rows folder didn't exist yet | review | no |
| 24 | Too much text for one command-line argument | 2 | [#11](https://github.com/NoYume/agent-forge/pull/11), [#28](https://github.com/NoYume/agent-forge/pull/28) | A PR description of over 1 MB is passed with `--argjson` | CI, agent | [#28](https://github.com/NoYume/agent-forge/pull/28) yes |
| 25 | git prints something else under other settings or for odd names | 2 | [#66](https://github.com/NoYume/agent-forge/pull/66), [#91](https://github.com/NoYume/agent-forge/pull/91) | `git grep` prints line numbers when `grep.lineNumber` is on | agent, review | [#91](https://github.com/NoYume/agent-forge/pull/91) yes |
| 26 | Something is looked up by a name that can change | 2 | [#43](https://github.com/NoYume/agent-forge/pull/43), [#94](https://github.com/NoYume/agent-forge/pull/94) | The app was renamed, and its checks weren't found any more | agent, review | [#43](https://github.com/NoYume/agent-forge/pull/43) yes |

One pattern runs across class 1: 13 of the guard's threads say that a change let something through which the version on `dev` refused. They are on [#70](https://github.com/NoYume/agent-forge/pull/70), [#75](https://github.com/NoYume/agent-forge/pull/75), [#76](https://github.com/NoYume/agent-forge/pull/76), [#77](https://github.com/NoYume/agent-forge/pull/77), [#82](https://github.com/NoYume/agent-forge/pull/82) and [#87](https://github.com/NoYume/agent-forge/pull/87). A check that runs the old and the new guard on the same commands would name each of them.

## Could a machine catch it?

### What I tried

**ShellCheck.** CI runs it for errors only. With every option on, today's 50 own scripts give over 500 default findings, and 3,345 from the optional checks for ignored exit statuses (SC2310, SC2311, SC2312), tests included. I also ran it on the lines that the 239 fixes changed. No code pointed at the real mistakes: the most common one, SC2312, sat on lines of 75 fixes and on thousands of lines that are fine. Switching more of it on would not have prevented a class in the table.

**Three ast-grep rules for hidden failures.** Each is about ten lines of YAML.

| Rule | Old mistakes it reports | Hits today outside tests |
|---|---|---|
| `jq -e` used as yes or no, so a crash of jq counts as "no" | [#44](https://github.com/NoYume/agent-forge/pull/44) (a09de30), [#95](https://github.com/NoYume/agent-forge/pull/95) (12327f1, two places) | 12 |
| `$(gh …)` whose failure nobody checks, so empty means "none" | [#18](https://github.com/NoYume/agent-forge/pull/18) (abe4880), [#24](https://github.com/NoYume/agent-forge/pull/24) (1019044) | 8 |
| `command && mv …` as a statement of its own, which `set -e` doesn't stop | [#58](https://github.com/NoYume/agent-forge/pull/58) (e43daf3), [#95](https://github.com/NoYume/agent-forge/pull/95) (b718b50) | 5 |

Over the 181 fixes that change a script, these rules report the mistake in 6. Three more fixes removed a hit for another reason. The 6 are 6 of the 16 occurrences of class 5. Of today's 25 hits, 6 are real mistakes that another trial confirms, 5 have no effect I could see, and I didn't check the other 14 one by one. In the tests the third rule alone has 78 hits, so the tests should be left out.

**Every GitHub or jq call fails once.** The test runs a script again and again, and each time another call fails. It reports a run that ends as if nothing happened and either changes something the normal run doesn't, or says nothing about the failure.

| Script | Before the fix | Today |
|---|---|---|
| setup | reports both old mistakes ([#18](https://github.com/NoYume/agent-forge/pull/18), [#24](https://github.com/NoYume/agent-forge/pull/24)) and two more reads | 22 reads: 8 end with exit 0 and no word, and 6 of those send a write the normal run doesn't |
| `review-apply` | 154 failing points, 4 reports, which are the three real mistakes fixed on [#95](https://github.com/NoYume/agent-forge/pull/95) | 158 failing points, no report |

The six reads in setup are the lists of rulesets, labels, environment secrets (two), repo secrets and variables. When one fails, setup takes the thing for missing and creates it again. The three rules above flag the same six calls. The test takes 42 seconds for setup and 1 minute 48 for `review-apply`. By hand I found one more: with jq failing, `checks read` exits with "none" where its own header promises "error" (`checks`, line 112). It is the mistake from [#44](https://github.com/NoYume/agent-forge/pull/44), in the same file.

**GitHub answers with an old copy first.** The stand-in for `gh` can already do this for single tests. I switched it on for all of `run-gate.sh`.

| Setting | Before the fix | Today |
|---|---|---|
| the first read after a write is old | 73 of about 1,160 checks fail before [#80](https://github.com/NoYume/agent-forge/pull/80) | 3 fail |
| the first read fails | 79 fail before [#81](https://github.com/NoYume/agent-forge/pull/81) | 4 fail |
| the first list of checks is old | 1 fails before [#83](https://github.com/NoYume/agent-forge/pull/83), and it isn't about the mistake | in the 3 above |

The failures today are tests that compare the exact list of calls, so they would need an exception. With normal answers all of these versions pass everything. The setting was written because of these bugs, so this shows what a second run would have found if the stand-in had been able to do it.

**The guard against a real bash.** A script writes one push or commit in many ways, lets bash run it with a stand-in for `git` that only notes its arguments, and compares that with what the guard says. I gave nine versions of the guard the same 851 commands, 572 of which push to or commit on a protected branch.

| Guard | Let through, of 572 | Different single tricks among them | Harmless ones refused, of 279 |
|---|---|---|---|
| before [#70](https://github.com/NoYume/agent-forge/pull/70) | 386 | 43 | 9 |
| before [#73](https://github.com/NoYume/agent-forge/pull/73) | 203 | 17 | 14 |
| before [#74](https://github.com/NoYume/agent-forge/pull/74), [#75](https://github.com/NoYume/agent-forge/pull/75), [#76](https://github.com/NoYume/agent-forge/pull/76) | 198 | 18 | 15 |
| before [#77](https://github.com/NoYume/agent-forge/pull/77) | 199 | 18 | 15 |
| before [#82](https://github.com/NoYume/agent-forge/pull/82) | 185 | 16 | 16 |
| before [#87](https://github.com/NoYume/agent-forge/pull/87), and today | 40 | 3 | 18 |

So 17 spellings were open before [#73](https://github.com/NoYume/agent-forge/pull/73), and 14 of them were closed over the next PRs, while the reviews wrote thread after thread. The three left today are listed as known gaps in [#82](https://github.com/NoYume/agent-forge/pull/82). Comparing neighbouring versions also shows what a change opened: 5 commands on [#70](https://github.com/NoYume/agent-forge/pull/70), 12 on [#73](https://github.com/NoYume/agent-forge/pull/73) and 1 on [#76](https://github.com/NoYume/agent-forge/pull/76). The commands [#73](https://github.com/NoYume/agent-forge/pull/73) opened are of the kind `A='…'; eval "$A"`.

The trial has two weak points. I wrote the generator after reading the threads, so it knows more than its author would have known in advance. It also has no `env -S`, no `git clone` and no `mkdir`, which is what most of the 39 threads on [#74](https://github.com/NoYume/agent-forge/pull/74), [#76](https://github.com/NoYume/agent-forge/pull/76) and [#77](https://github.com/NoYume/agent-forge/pull/77) were about. Of the 18 refusals of harmless commands, 14 are faults of my generator, such as `sudo ! git …`, which bash can't run. The other 4 are one real false refusal: `! cd ../main && git commit -m x`.

**All tests in an odd environment.** The ten test runners ran with broken-pipe and interrupt signals ignored, `USER` unset, the C locale, another time zone, a temp folder with spaces, `CDPATH` set and six git settings.

| | Result |
|---|---|
| [#91](https://github.com/NoYume/agent-forge/pull/91)'s mistake (`grep.lineNumber`), before the fix | 1 test fails with the settings, none without |
| [#38](https://github.com/NoYume/agent-forge/pull/38)'s mistake (broken pipe), before the fix | none fails in 3 tries on a Mac; it is a matter of timing |
| today, all ten runners | all pass when nothing else runs; the guard's runner fails 5 of 1,640 cases when the machine is busy |

The guard's failures come from the clock, which is class 20. On an idle Mac its tests passed in 4 of 4 runs, two of them in the odd environment. On a busy one 0, 1, 4 and 5 cases failed, mostly different ones each time, because the guard refuses a command when its 7 seconds are over. One of the 5 was a broken-pipe message from `tr`, which I saw once and didn't trace.

**A pattern for readers that stop early** (`| grep -q`, `| head -n 1`, `grep -q < <(…)`). It reports 2 of the 4 old mistakes, [#38](https://github.com/NoYume/agent-forge/pull/38) and [#77](https://github.com/NoYume/agent-forge/pull/77), both of which had turned CI red. Today it has 8 hits in scripts and 49 in tests, most of them harmless because the text is short.

**Lists against the files they list.** Over the whole history, a comparison of three lists with the folders they describe shows these gaps and no false one:

- `research/README.md` lacked one note from 19 to 20 December, and two notes and their data file from 21 to 25 December. The review found that on [#90](https://github.com/NoYume/agent-forge/pull/90).
- `AGENTS.md` named up to five test runners too few for a few commits on 16 December.
- `review/tests/setup-cases/bin/mktemp` has been in neither CI's syntax check nor its ShellCheck step since 16 December. That is still so.

**Do the new tests fail on the old code?** I ran the tests of 28 fixes against the script from before the fix. In 24, at least one check failed. In the other 4, the fix had put its new checks in another runner. So agents already write tests that fail first, and this check would have caught none of class 11, where single rows of a test prove nothing. Likewise only 2 of the 69 commits to the guard change no test.

**Workflow linters.** zizmor had 11 findings about unpinned actions before [#31](https://github.com/NoYume/agent-forge/pull/31), and it has been in CI since [#36](https://github.com/NoYume/agent-forge/pull/36), so class 22 is solved. Its two stricter settings give 12 findings today, none about a mistake in the table. actionlint reports two lines today, both a `queue` key it doesn't know yet.

**Paths in documents that don't exist.** 4 hits today, all wrong: they name files in other projects.

### Class by class

| # | Mistake | Machine check | Old mistakes it catches | False alarms today |
|---|---|---|---|---|
| 1, 3 | Guard misses or refuses too much | comparison with a real bash, and of the new guard with the old | 43 open tricks before [#70](https://github.com/NoYume/agent-forge/pull/70), 17 before [#73](https://github.com/NoYume/agent-forge/pull/73), 16 before [#82](https://github.com/NoYume/agent-forge/pull/82) | 14 of 851 commands, all faults of the generator |
| 5 | A failed command is read as "none" | every call fails once; the three rules | the test: 5 of 5 tried; the rules: 6 of 16 | the test: 0 of 158 in `review-apply`; the rules: at least 5 of 25 |
| 6 | Work without a limit | solved: the guard stops itself after 7 seconds and refuses | | |
| 7 | Required checks that don't exist | partly: after setup, compare the required names with the checks on the last merged PR | not tried | not known |
| 8 | A limit counts as "nothing found" | the comparison with bash, if it writes long loops and lists | not tried | not known |
| 11 | A test that proves nothing | no cheap one: changing the script at random needs a run of the tests for each change, and one run of all ten takes 10 minutes | 0 | |
| 12 | A hand-kept list misses an item | the list is compared with the folder | 3 of 3 lists tried, of 9 occurrences | 0 |
| 13 | A rewrite loses the owner's text | only the simple form, reading and writing one file in one command: ShellCheck SC2094 | the case on [#61](https://github.com/NoYume/agent-forge/pull/61) was in a plan, so not tried | 0 |
| 15 | Bytes that aren't plain text | a test diff with NUL, escape and broken characters, for every script that reads a diff | not tried; from the fixes I expect about half, since two depend on a character sitting at a 4,096-byte edge | not known |
| 16 | The stand-in differs from `gh` | save real answers of `gh` and compare the stand-in with them once a month | not tried | not known |
| 17 | The reason is thrown away | a pattern for `gh … --silent` with the error output joined | reports the 3 places still in setup | 0 of 3 |
| 18 | An old copy after a write | the tests run again with old copies first | 2 of 3 | 3 or 4 tests that list every call |
| 19 | A broken pipe | the pattern | 2 of 4 | 8 in scripts, 49 in tests |
| 20 | A test that depends on speed | a rule against clock limits in tests; count steps instead | not tried; 16 lines in 3 runners read the clock today | |
| 21 | Size in another form | none that is cheap | | |
| 22 | Unpinned downloads | solved by zizmor in CI | 11 of 11 action references | 0 |
| 23 | A path that isn't there | paths in documents are looked up | 0 | 4 of 4 |
| 24 | Too much text in an argument | a pattern for `--argjson x "$y"`, or one test with a 2 MB description | [#28](https://github.com/NoYume/agent-forge/pull/28) by the pattern | 43 in scripts, so the test is better |
| 25 | git settings | the tests run with odd git settings | 1 of 1 | 0 |

## What no machine will catch

- Documents that no longer fit the code (2): only a reader knows that a sentence has become wrong. The lists in them can be checked (12).
- PRs that get stuck between gate and review (4): the wrong step is a decision that nobody had made, so there is no rule to check against. A table of all states with the wanted answer would help the author, but someone has to fill it in.
- An agent that hides its own result (9): each hole was in how the plan works, and finding it takes someone who tries to cheat.
- Rollout and repair steps (10): they are run once, on live repos, against versions that no test has.
- Text from a PR that acts as an instruction (14): whether a model follows it depends on the model. The markup part can be tested once a case is known.
- Something looked up by a name that can change (26): it takes knowing which names are permanent on GitHub.
- Wrong claims in research notes, on [#61](https://github.com/NoYume/agent-forge/pull/61) and [#90](https://github.com/NoYume/agent-forge/pull/90): someone has to open the source.

## The five checks I would build first

The order weighs mistakes prevented against false alarms and upkeep. The second one is aimed at a far bigger class than the first. I put it second because today it finds only gaps that [#82](https://github.com/NoYume/agent-forge/pull/82) already lists, so it pays off again only when the guard changes.

1. **Run the tests again while GitHub or jq misbehaves once.** One run fails each call in turn, and one gives an old copy on the first read. It is aimed at classes 5 and 18: 20 occurrences on 14 PRs, one of which stopped 27 live runs. It caught 7 of the 8 old mistakes I tried it on. Today it shows 6 reads in setup after whose failure setup tries to create what already exists. False alarms: none at 158 points in `review-apply`, and 3 or 4 of about 1,200 checks in `run-gate.sh`. Cost: about 2.5 minutes for the failing calls and 3 for each repeat of `run-gate.sh`, plus a short description of a normal run for each script.
2. **Compare the guard with a real bash, and with the guard on `dev`.** It is aimed at classes 1 and 3: 88 of 187 threads, 13 of them about something `dev` still refused. Before [#70](https://github.com/NoYume/agent-forge/pull/70) it finds 43 open spellings and before [#73](https://github.com/NoYume/agent-forge/pull/73) it finds 17, against 3 known ones today. False alarms: 14 of 851 commands, all of which the generator can learn to leave out. Cost: 173 lines of Python and about half a minute per guard version. It has to run only when the guard changes, and each new kind of command has to be added by hand.
3. **The three ast-grep rules for hidden failures.** They catch 6 of the 16 occurrences of class 5, in the diff and with a message that names the fix. Today they give 25 hits outside the tests: 6 real, 5 harmless, 14 not checked. Cost: clean up or mark those 25 once, and pin one tool in CI. They overlap with the first check, but they work on scripts that have no such test yet.
4. **Compare each hand-kept list with its folder.** It is aimed at class 12, 9 occurrences on 8 PRs, and covers the lists in `ci.yml`, `AGENTS.md` and `research/README.md`. Over the history it finds every gap in those three, with no false alarm, and one is open today. It wouldn't see the other 6, such as Ruby missing from the prerequisites. Cost: about 30 lines of bash.
5. **Run one of CI's three machines with odd git settings and the C locale.** It is aimed at class 25 and part of 15. It caught the mistake from [#91](https://github.com/NoYume/agent-forge/pull/91), and today all ten runners pass with it when the machine is idle. Cost: a few variables in `ci.yml` and no extra run. It prevents the least of the five, but it costs almost nothing.

I would not build a check for whether new tests fail on the old code, a stricter ShellCheck, stricter zizmor settings or a lookup of paths in documents. The trials above show no mistake that they would have caught.

Two things are worth trying next, which I didn't do: saved real answers from `gh` to check the stand-in against (class 16, 7 occurrences), and a test diff with strange bytes (class 15, 8 occurrences).

## Open on 2026-12-25

The trials turned up these on `dev` 93ef837. The [newer trial](#every-call-fails-once) on d47c269 finds the failed lists of the first row repaired and the one in `checks` still open, now in line 134. I didn't check the other rows again. Only the first ruleset read and the dropped reason in setup are already in a review summary, on [#96](https://github.com/NoYume/agent-forge/pull/96).

| Where | What |
|---|---|
| `review/agent-repo-setup`, lines 438, 556, 570, 614, 802 | a failed list of labels, secrets, variables or rulesets counts as empty, and setup creates the thing again |
| `review/agent-repo-setup`, lines 469, 482, 543 | `--silent` drops GitHub's reason |
| `checks` in the gate's scripts, line 112 | when jq fails, the answer is "none" in place of "error" |
| `.github/workflows/ci.yml` | `review/tests/setup-cases/bin/mktemp` is never checked |
| `review/git-guard.sh` | `! cd ../main && git commit -m x` is refused although it commits nothing |
| `review/tests/run.sh` | up to 5 cases fail when the machine is busy |

## The trials again on 2026-12-27

The same scripts ran on `dev` d47c269, 254 commits after the study.

### Every call fails once

A wrapper takes the place of a script, so the existing test runners supply the cases. It fails one call to `jq`, `gh`, `curl`, `git` or `ruby` at a time and compares the result with a normal run.

| Target | Study | Now |
|---|---|---|
| setup, 22 reads of GitHub | 6 wrong and silent | 0 |
| setup, its other calls | not tried | 11 wrong and silent |
| setup before PRs 18 and 24 (abe4880^, 1019044^) | both mistakes | both, with one small case |
| `review-apply` before PR 95's fixes (8373439) | 3 mistakes, with a script made for it | the same 3, through its normal tests |
| 25 other scripts on `dev` | not tried, except `review-apply` | 19 wrong and silent |

The wrapper changed several times that day, and each fault in it hid something. An early version gave 13 wrong answers on `dev`. These were the faults:

- It failed each call in the first two cases that came along. A yes/no question whose right answer was "no" there shows nothing when it fails. Now a call counts as another one when its normal answer differs, that is its exit status and whether it printed anything, or when it came through other callers.
- It took the word "fail" in a posted record or in a printed verdict for a message about the failure. Now only words such as "can't" or "could not" count there.
- It put files back after the normal run and left new folders. Five scripts refuse to start when their output folder is there, so 645 of 3,421 tries tested nothing.
- It took an error from bash that follows from the failed call for a message of the script. Under bash 5 it did the same with the scripts' own error trap, which prints "unexpected failure near line 209" inside a `$( )` while the script goes on.
- A script that normally ends with 3 and now ends with 0 counted as one that had stopped.
- It found the call that should fail by counting the lines of a shared log. When two `jq` of one pipeline ran at once, sometimes neither failed, and line 889 of setup, the worst of all, was red in one run and missing in the next. Now each call looks for its own line, and the options tell the two apart.
- It counted two normal runs as different because the tests' stand-in for the model writes its process number into a file.
- Setup was started in one small case, which reaches 34 of its 95 lines with a call. Nine small cases reach 76 and showed four more wrong answers. In the other scripts the tests reach 451 of 460 such lines.
- With two tries it missed five places that needed another case. Now the status with which the script normally ends tells calls apart too, and two tries find them.

These end as if nothing happened, with a wrong answer:

- `agent-repo-setup`, eleven. In line 889 a failed `jq` leaves the list of required checks empty. Setup then writes the rulesets without them and ends with 0. The next six are in 910, 918, 932, 949, 953 and 956: a ruleset with an empty body, a new ruleset where one exists, or a ruleset that counts as different. The last four do the same to the Actions policy, in 608, 616, 624 and 627. One of them writes it with an empty list of files.
- `verify-pick`, four: a failed `jq` reads as "comes from a fork", "does not go into dev", "has a finished report" and "has a report on this commit". The PR gets no report and the run is green.
- `verify-tally`, three: `for n in $(jq ...)` over a failed list prints "0 of the 20 reports", a failed `jq length` skips the look at who edited the comments, and a PR with a saved row counts as one without.
- `verify-post`, one: "has a finished report, so nothing is posted" in line 169.
- `verify-run`, one: the list of probes is empty in line 209, so none runs, and the script ends with 0.
- `verify-judge`, one: `judge.json` is written empty in line 90.
- `review-read`, two: in line 111 a git that fails counts as "no `REVIEW.md`". The other place stays out of this public note until its fix is merged. Daniel has it.
- `checks` line 134, one: a failed `jq` counts as "no check", and `review-rerun` then says "the review and the gate agree about the sign-off, so nothing is rerun". The study named this line.
- `review-rerun` line 159, one: "the review already counts the sign-off", so nothing is rerun.
- `apply` line 395, one: a passed verdict is written as a failure.
- `gather` line 91, one: the size limit counts as kept.
- `gate-replay` line 83, one: the list of PRs is empty, so it replays none and ends with 0.
- `review-tally`, two: a fix PR isn't listed as one, and a failed list gives "Totals: 0 PRs".

Five more are real and weren't red:

- `review-apply` line 257: no thread is resolved or reopened. The error trap fires in the subshell and completes the check as a failure, and the script goes on. The failed verdict passed for a message, so it was only listed.
- `verify-post` line 152: only the first page of the comments is read. The Mac's run found it. On Linux the tests with a second page came too late for two tries.
- `gate-replay` line 71 has the same fault as `gather` line 91, but no test gives it an input over the limit.
- `gather` line 211 has one `jq` inside another. When the inner one fails, the gate looks for the wrong check's record on a PR into `main`, finds none and reads it as "never signed". The tests that reach this line use PRs into `dev`.
- `agent-repo-setup` line 796 has a `jq` inside an address. When it fails, the address names the folder. GitHub answers with the folder's list and no error, and Ruby skips a list, so that workflow's checks are no longer required. The tests' stand-in for `gh` refuses such an address, so there the script said that it couldn't read the file. I asked GitHub itself.

The other hits:

- When a script has already failed and can't write its "could not finish" verdict either, nothing in the log says so. This is so in `apply`, `review-apply`, `review-run`, `run` and `verify-post`. The run is red anyway.
- Some places in `review-read`, `review-gather`, `verify-judge`, `verify-read`, `apply` and setup's `--session` end on the safe side and don't say why. Three more in `apply`, `run` and `verify-tally` do the same and weren't red. I found them by reading each inner call whose failure had changed nothing.
- 159 places go on with a message. All but the one in `review-apply` name the failure and fall back to something safe.
- Four kinds do no harm, and a line of code settles each: the encoding of a check's name, the texts "classify failed" and "the classifier script failed", which do say it, but not in the words that count, and a text in `review-apply` that names the wrong place of a credential (line 159).

`verify-trial` can't be wrapped, because it starts itself again with a cleaned environment. It makes five calls of its own and stops when one fails. The sign-off script was left out.

In the verifier's image, with bash 5 and four processors, all of `dev` took 12 minutes with setup's one case, and the nine cases add 3 minutes on one processor. The slowest test runners are `run-review` and `run-review-flow`, 9 to 12 minutes each on one processor, so CI has to split their calls over several machines. On GitHub the plain tests take 1.4 to 2.8 times as long.

**The sign-off script must not be wrapped.** Its tests source it and replace the fingerprint step. The wrapper lost that, and the owner got real Touch ID prompts.

### The guard

| Comparison | Study's guard | Today's guard |
|---|---|---|
| pushes and commits, 572 to refuse | 40 let through | 39 |
| hook flags, 876 to refuse | 176 | 20, all from an array |
| repo settings, 1,088 to refuse | 330 | 0 |
| random `gh` commands, 1,356 to refuse | 1,030 | 0 |

No command that the study's guard refused gets through now. Today's guard refuses 18 of the 279 harmless pushes and commits, none of the 1,748 harmless commands with hook flags, and 275 of the 1,119 harmless ones on repo settings (269 with the study's guard). The random `gh` commands have no such count, because that generator only looks for forbidden commands that get through. The first set has 851 commands, which is 572 and 279. In the next two, 240 of 2,864 and 54 of 2,261 were meant to do something forbidden and did nothing in bash, so they are in neither number.

These generators grew with the fixes, so the last three rows can't say what a new kind of command would do.

### Reviews since the study

PRs 98 to 107 got 32 threads, 23 of them about the guard. In at least 9 of the 23, the review said that `dev` still refused the command. Fixes for a failed read came in PRs 100, 103 and 105.

### The rules

| Rule | Hits in the study | Now | Real among them |
|---|---|---|---|
| `jq -e` as yes or no, as written | 12 | 16 | 2, and it misses all of `verify-pick` |
| the same, wider | | 44 | 7; most of the rest fail on the safe side |
| `$(gh …)` unchecked | 8 | 2 | 0 |
| `a && mv b` | 5 | 3 | 0 |
| a loop or `read` over a list that may have failed (new) | | 12 | 2 confirmed |

### Lists, settings and old copies

- One gap: `settings/statusline-command.sh` is in CI's syntax list and not in its ShellCheck list. It passes ShellCheck.
- Old copies and failed reads in `run-gate.sh`: the same 3 and 4 failures as in the study, all in tests that list every call.
- Odd environment: all runners pass except `run-verify`, where 11 tests of a stop by INT fail because the trial itself ignores INT.

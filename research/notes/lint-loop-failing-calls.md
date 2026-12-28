# Failing calls: what published work says about the first check

Research agent report, 2026-12-27, saved with its local paths taken out. It covers the first check of the lint loop, which makes a script's calls fail one at a time. It read a trial that was still running, and [the design](../../docs/superpowers/specs/2026-12-27-lint-loop-design.md) says which of its proposals were taken.

Marks: **[R]** I read the raw text of the source. **[E]** Read through a tool that extracts or summarises. **[S]** Seen only in a search result. **[L]** Read or run on this Mac today.

## The short version

- **The method has strong precedents, though none for shell scripts.** Making one call fail at a time while the existing tests run is how SQLite, curl, Zig's test library, Rainmaker (NSDI 2023) and WASABI (SOSP 2024) find bad error handling. I found no tool or paper that does it to the commands of a shell script, so the shell part is our own.
- **The weakest rule is "it printed a message, so it's fine".** In the best-known study of failures, developers had logged the error in all but one of the catastrophic failures caused by ignoring it. In the trial's own data this rule passes 389 runs that ended with status 0, a message and a changed result.
- **How a call is identified needs the callers as well.** Published tools use the call stack. In our scripts a helper such as `api()` in `checks` has 13 callers on one line, and file plus line would merge them.
- **Two tries for each call may be too few.** In Rainmaker, one try for each call site found 47 of the 73 bugs that one try for each call site in each test found.
- **The trial has a fault that hides hits.** After the normal run it restores files but leaves new folders in place. Five scripts refuse to start when their output folder exists, so 645 of 3,421 tries stopped there and counted as "fine". For 240 of 1,375 different calls no other try exists. The count of 13 wrong answers is therefore a lower bound.
- **At least one more wrong answer is in `dev`.** When `jq` fails in `gather` line 91 or `gate-replay` line 71, the size limit counts as kept. The trial passed it because bash printed an error of its own.

## 1. How much harm wrong error handling does

**Failures in production.** Yuan et al. took 198 reported failures of five distributed systems. Of the 48 catastrophic ones, 92% came from wrong handling of an error that the software had already signalled, and 25% from ignoring such an error. "An error handler that only logs the error is also considered as ignoring the error", and "all the errors were logged except for one case". [R, [OSDI 2014](https://www.usenix.org/system/files/conference/osdi14/osdi14-paper-yuan.pdf), sections 4 and 4.1] These are Java servers and Redis, so the shares don't carry over to bash. The mechanism does.

**Dropped error codes in C.** In Linux file systems and storage drivers, 1,153 of 9,022 calls (13%) dropped the error code. [R, [FAST 2008](https://www.usenix.org/legacy/event/fast08/tech/full_papers/gunawi/gunawi.pdf)]

**CI jobs.** Of 92 public issues about jobs that were green and had failed, 17 (18%) were about an ignored exit status. The same study found that 11% of successful jobs in 81 company projects were run again, which it takes as a sign of silent failure. That proxy is weak, because people rerun green jobs for other reasons too. [R, [arXiv 2509.14347](https://arxiv.org/html/2509.14347v1)]

**Shell scripts.** SaSh, a static checker, found 104 bugs in 50 open-source projects. Several are our kind: "Dead failure checks hide CI cloning errors" in Ghorg, "Dead status checks hide driver update failures" in LibreELEC. [R, [SOSP 2026](https://atlas.cs.brown.edu/pdf/sash:sosp:2026.pdf)]

**Code written by agents.** In public changes co-authored by three coding agents, 17,375 exception handlers were added. 71% caught everything, and 41% of those were quiet, meaning they only passed, returned a constant or logged one line. It is Python, there is no comparison with people, and nobody checked which handlers were wrong. [R, [arXiv 2612.02421](https://arxiv.org/html/2612.02421v2), Study 3] I found no such count for shell scripts by agents.

**One agent system up close.** A report on 22 silent failures in one agent runtime, much of it cron jobs and bash, describes a script that fell back to an unfiltered mode for five days while "its own log line announcing the fallback scrolled past unread". The authors classified their own incidents. [R, [arXiv 2606.14589](https://arxiv.org/html/2606.14589)]

## 2. Tools that make one call fail at a time

| Tool | What counts as the same point | How often each fails | What counts as wrong | False alarms |
| --- | --- | --- | --- | --- |
| [Rainmaker](https://www.usenix.org/system/files/nsdi23-chen-yinfang.pdf), runs existing .NET tests [R] | the line in the app that calls the cloud library | the first call from each line, in every test | the test fails with an error other than the injected one, or an assertion breaks | 52 of 2,654 test failures (1.96%). Counted by failure and not by bug. 42 of the 52 came from flaky tests |
| [WASABI](https://bastoica.github.io/files/papers/2024_sosp_wasabi.pdf), runs existing Java tests [R] | the call site and its caller | in one test only, once with 1 failure and once with 100 | no limit on retries, no pause, or another exception than the injected one | 21 of 63 reports. For the "another exception" rule, 5 of 10 |
| [SQLite](https://www.sqlite.org/testing.html) [R] | the n-th allocation or disk operation | every one, twice: one failure, then that one and all later ones | wrong error code, or a damaged database | known harmless points are [marked in the source](https://raw.githubusercontent.com/sqlite/sqlite/master/src/fault.c) |
| [Zig's `checkAllAllocationFailures`](https://raw.githubusercontent.com/ziglang/zig/0.14.0/lib/std/testing.zig) [R] | the n-th allocation | every one, once | the function doesn't report the failure: `SwallowedOutOfMemoryError` | the docs say to ignore it where recovery is intended |
| [curl's torture tests](https://raw.githubusercontent.com/curl/curl/master/docs/runtests.md) [R] | the n-th call that can fail | every one, or a random sample with a fixed seed (`--shallow`) | crash or leak; the output isn't compared | not stated |
| [mallocfail](https://github.com/ralight/mallocfail) [R] | the call stack | once for each new stack, remembered over runs | left to the user | not stated |
| [LFI](https://www.usenix.org/legacy/event/atc10/tech/full_papers/Marinescu.pdf) [R] | the call stack, plus conditions the tester writes | chosen by a static search for unchecked calls | crash or abort | the static search was right for 83% to 100% of the calls checked by hand |
| [FATE](https://www.usenix.org/legacy/events/nsdi11/tech/full_papers/Gunawi.pdf) [R] | function, file and line, stack trace, machine, target of the message | every one, then pairs and triples | rules written by hand (74 checks) | not stated |
| [Filibuster](https://people.eecs.berkeley.edu/~rohanpadhye/files/filibuster-socc21.pdf) [R] | the call's target, stack and count | every one and all combinations | assertions the developer adds for the failure case | not stated |

An older paper does the same with Android tests: a failing external resource for each test. Its abstract says the method finds 67% of the reported faults of this kind and that 78% of what it flags was fixed. [S, Zhang and Elbaum, [TOSEM 2014](https://dl.acm.org/doi/10.1145/2652483)]

The trial had 43 hits, of which 33 were real (14 for wrong answers, 19 for failures without a word). The trial itself counted 13 wrong answers. The two were sorted separately. That is 77%, in the range of the tools above. With the eight mistakes of the wrapper repaired it would be 33 of 35.

### Judging without a written expectation

Three answers exist.

1. **Compare with the normal run.** Hardware fault injection calls this the golden run, and a run that ends normally with another output is "silent data corruption". [R, e.g. [arXiv 1604.00500](https://arxiv.org/pdf/1604.00500)] The design does the same. Robustness testing of operating systems has a name for our red row too: "Silent", no error reported where one was due. Its neighbour "Hindering", the wrong error code, is our row on an exit status that is an answer. [S, [Ballista](https://users.ece.cmu.edu/~koopman/ballista/overview/tsld012.htm); the site didn't respond]
2. **Ask whether the final error fits the injected one.** Rainmaker and WASABI pass a test that ends with the injected error, because passing an error on is correct. Without this filter Rainmaker would have reported 3.07 times as many failures. This supports the design's "the script says that something failed" for scripts that also end with an error.
3. **Have someone write down what should happen.** FATE and Filibuster do. In Filibuster's largest example 1,606 generated tests needed 9 assertions. The design avoids this, except for the list of exit statuses.

No tool I found puts the design's exact combination in one rule: same status, another result, no message.

### Judging a message

ConfDiagDetector is the closest precedent. It breaks one setting at a time, runs the system tests and judges the message. A message is good enough when it contains the name or the value of the broken setting, or is close to the manual's description of it. An empty message counts as a defect. Of 43 messages it called inadequate, three test readers agreed with 42. 25 of the 43 were missing altogether. It ignores tests that still pass, so it misses a silent wrong default there. [R, [ISSTA 2015](https://homes.cs.washington.edu/~mernst/pubs/inadequate-diagnostics-issta2015.pdf)]

So the published rule asks what the message names. The trial asks only whether a new line appeared on stderr.

Evidence that a message isn't enough:

- Yuan et al., above: nearly all the ignored errors had been logged. Their checker therefore warns about a handler that only logs. 19% of its warnings were false. [R]
- LFI's MySQL case: the server "logs the error but nonetheless tries to access an uninitialized data structure and crashes". [R]
- In an injection study on OpenStack only 8.5% of the experiments left nothing in the logs, yet 55.8% of the failures didn't stop the operation. The injected faults were bugs and not failed calls. [R, [arXiv 1907.04055](https://arxiv.org/pdf/1907.04055)]

## 3. What "the same call" means

**Location plus callers is the common answer.** FATE, Filibuster, LFI and mallocfail all use the call stack. Rainmaker takes the line in the application and skips the library's own frames, for the reason that matters here: every request leaves through the same library line. A paper on this question shows with small examples that neither the call alone, nor its count, nor its stack is enough when loops and helpers mix. [R, [arXiv 2209.08740](https://ar5iv.labs.arxiv.org/html/2209.08740), a work-in-progress report]

**Our scripts have such helpers.** `api()` has 13 callers in `checks`, 9 in `apply` and 6 in `review-apply`. [L] The design's text names no line at all: two calls are the same when they differ only in paths, numbers and commit names. The newest wrapper adds file and line, which still merges the callers of a helper. Bash can pass the chain on. In the trap that sets the line, `${BASH_LINENO[*]}` holds the lines of the callers. I tried it on bash 3.2 with one helper called from four places: file and line gave the same key four times, and the chain gave four keys. [L]

**The kind of the normal answer is our own invention.** I found nothing that groups by it. The nearest are Rainmaker, which doesn't inject into a call that already returned an error, and FATE, where developers can add the meaning of a message to the key. The trial shows that it helps: without it an old mistake was missed, and twelve tries for each call didn't find it.

**It misses questions that bash decides.** `gather` line 91 reads:

```
if (( $(printf '%s' "$input" | jq -R -s 'length') > max_input )); then
```

`jq` prints a number both for a short input and for one over the limit, so both count as the same kind of answer. When `jq` fails, bash prints a syntax error, takes the condition for false and goes on with status 0. The limit is skipped. `gate-replay` line 71 has the same line. I found no test with an input over the limit, so no try would show another result. [L: the trial's rows, the code, and a search of `review/tests`]

**How often to fail each call.** Rainmaker compared four rules on 11 applications. I read the numbers off figure 9; the column for the default rule adds up to the 73 bugs in the text. [R]

| Rule | Bugs found |
| --- | --- |
| each call site in every test, first call only (its default) | 73 |
| all tests and all call sites, paired | 51 |
| each call site once, in the cheapest test | 47 |
| first call of each test | 36 |

In three of the 11 applications the once-only rule found none of the bugs or one of them where the default found 2, 4 and 7. WASABI chose once per site to save time and gives no number for what that costs. It does spread the sites over as many different tests as possible. The trial takes the first two cases that come along, which can be two rounds of one loop.

The trial's "twelve tries didn't help" speaks against more tries. It was measured before the kind of answer was in the key, and on one old mistake. Nobody has compared two tries with more since then.

## 4. Shell scripts in particular

I found no fault injection for shell scripts. I ran four web searches and six searches of GitHub's repositories for fault injection, chaos testing, failing commands in turn, stubs in `PATH` and mutation testing. What exists:

- **Git's test library injects one failure into every test body.** It puts a command that returns 117 in front and expects 117 back, which proves that the chain of `&&` passes a failure on. The number is chosen "because it is unlikely to match the exit code of other programs". Git's rules for tests also ban piping git's output or using it inside another command, since both lose the exit status. [R, [test-lib.sh](https://raw.githubusercontent.com/git/git/master/t/test-lib.sh), [README](https://raw.githubusercontent.com/git/git/master/t/README)]
- **SaSh** assumes that a command succeeds or fails as a whole and "explores failure only for explicit conditional control", because warning on every possible failure "would flag nearly every part of any program". So by its own description it wouldn't report an unchecked call as such. On 61 buggy programs it missed one bug and had no false alarm. [R] That is an argument for the design's way, which reports only a failure whose effect was seen.
- **ShellCheck** explains both holes well: a masked status in `cd "$(get_dir)/etc"` ([SC2312](https://www.shellcheck.net/wiki/SC2312)) and `set -e` switched off inside a function called as a condition ([SC2310](https://www.shellcheck.net/wiki/SC2310)). [R] The earlier note counted 1,760 and 1,681 hits here, which rules them out as checks.
- **Mutation testing for shell** exists in a few very small projects. The two whose READMEs list what they do flip operators or run text rules; neither makes commands fail. [R]

## 5. What a failing call should look like

The wrapper prints nothing and ends with 2 for `jq`, 1 for `gh`, 22 for `curl` and 128 for `git`. LFI first works out which errors each function can really return and injects those. Rainmaker rejects faults that the real service can't produce. By that standard two of ours are off:

- **`gh api` prints the error on stdout.** On an HTTP error it writes the JSON body to stdout, skips the `--jq` filter and ends with 1. [R, [api.go](https://raw.githubusercontent.com/cli/cli/trunk/pkg/cmd/api/api.go)] So `x=$(gh api … --jq .name)` holds an error object and not an empty text. A script that checks for "empty" passes the trial and takes the error for a name.
- **`jq` ends with 5 on bad input, after it printed what it could.** `printf '1\n2\n{' | jq .` prints 1 and 2 and ends with 5. A missing file gives 2. [L, jq 1.8.2] A loop over `$(jq …)` then sees a short list.

## 6. Known weaknesses, with numbers where they exist

- **No test reaches the call.** In Microsoft Orleans, 155 of 7,002 tests touch the cloud at all. WASABI's tests reached 32% to 75% of the retry code in six applications and less in two. [R]
- **Slow or lost answers.** In Rainmaker, plain error codes found 46 of the 73 bugs. Losing the first answer after the request had taken effect found 67. [R] Most of that comes from automatic retries, which our scripts have few of. A write to GitHub that worked but looks failed is the case that carries over.
- **Failures that last.** SQLite runs each point twice, once with a single failure and once with all later calls failing too. WASABI does the same with 1 and 100. A single failure can't test a script that tries again. [R]
- **Two faults at once.** FATE needed pairs for five of its bugs, in protocols built to survive one crash. Triples found nothing that pairs hadn't, on the two workloads compared. [R] For scripts that stop at the first error I see little to gain.
- **A failure that was planned and never happened.** The Linux kernel's `fail-nth` lets the test read back whether the fault was injected. Zig returns `NondeterministicMemoryUsage` when it wasn't. [R, [kernel docs](https://www.kernel.org/doc/Documentation/fault-injection/fault-injection.rst)] The wrapper doesn't look.

## 7. The trial's own data

I read the finished run on `dev` at d47c269: 3,421 tries, 1,375 different calls by script and shortened text. [L] The wrapper was repaired afterwards and the trial repeated.

**Leftover folders.** The wrapper's `restore()` deletes new files but no new folders. `review-read`, `run`, `digest`, `verify-read` and `review-replay` stop with "the folder … already exists". 645 tries ended that way, and in 612 of them the normal run had ended with 0. Each was judged "told", so fine. For 240 of the 373 different calls in these five scripts there was no other try. I rebuilt it with a six-line script: a failing `jq` made it print a wrong answer with status 0, and the wrapper reported "told", because the second run had stopped at the leftover folder. The next run shows the same: 358 of its first 2,831 tries.

I can't rule out that in some of the 645 the failing call came before the folder check.

**What passes as a message.** I ran the trial's judge on four made-up results with a wrong answer. Only the tool's own text was judged wrong. An added line from bash (`s.sh: line 2: [: : integer expression expected`) was "told", and so was an added `checking PR 12`. In the data, bash's own errors were accepted 4 times (the size limit above) and a second `jq`'s own error 7 times.

**Message, same status, changed result.** 552 tries, of which 389 on 181 different calls ended with status 0. Many are good fallbacks that say so, such as "the gate's facts could not be read, so I read the files myself". The table calls all of them fine, so nobody would see the others.

## What it means for the design

| Part of the design | Support |
| --- | --- |
| one call at a time, through the existing tests | strong: Rainmaker, WASABI, SQLite, Zig, curl |
| comparing with a normal run | strong |
| same status, other result, no message is red | each part has a precedent; the rule as a whole is ours |
| an exit status that is an answer | the idea exists ("Hindering"); the list for each script is ours |
| any other status without a message is listed | ConfDiagDetector reports a missing message as a defect |
| a message makes it fine | contradicted when the script also goes on with status 0 |
| unstable runs are listed | supported: Rainmaker's false alarms were mostly flaky tests |
| no calls at all is red | sensible; curl's torture mode passes in that case. Two reports of 2026 tell of checks that ran on nothing for weeks or months |
| location of the call | supported when the callers are part of it |
| kind of normal answer | ours; helped in the trial |
| at most two tries | ours; the one published comparison speaks against it |

**Change**

1. *The first check, result table:* split the row "The script says that something failed, or the result is the same". With a message and a status other than 0 that isn't an answer, fine. With a message, the old status and another result, **listed**, grouped by message. Red would be too strict, because many are proper fallbacks.
2. *Same section, "A message is a line of the script's own":* say that bash's own errors (`name: line 12: …`) don't count, nor any error text of a tool, also from a later call. Copy ConfDiagDetector's rule as far as it goes: the line has to say what couldn't be done or name the thing that couldn't be read. A new progress line isn't a message.
3. *Same section, "Two calls count as the same":* the key is the file, the line, the lines of the callers, the tool and the kind of answer. The text about paths, numbers and commit names can go.
4. *Result table, new row:* the planned call never failed, because the run took another way or stopped earlier. That is not fine. List it, and make it red when a call has no try in which it really failed. Each try starts from the same state, folders included.
5. *What the trial found on `dev`:* say that 13 is a lower bound. Repair the wrapper and run it again before PR A is planned in detail. Add the size limit in `gather` and `gate-replay` to the fixes.
6. *A failing call:* the design doesn't say what one looks like. Add it: `gh api` ends with 1 and prints an error object, `jq` ends with 5, the others as in the trial.

**Open, to be measured in PR A's first step**

7. *"Each different call of a script fails at most twice":* spread the tries over different test cases first, which costs nothing. Then compare two tries with one try for each test case on the full run. If the second finds more, use it for the full run, which has 30 minutes, and keep two for a PR.
8. *Failures that last:* a second round in which all later calls of the same tool fail too, only for scripts that try again. SQLite and WASABI both do it.
9. *`jq` that prints half its answer:* a cheap variant for calls whose output feeds a loop. *Known costs* mentions half answers. It could say that this is how `jq` normally fails.

**Keep**

10. The method, the comparison with the normal run, and reading the answer statuses from a list.
11. Red for a listed script without any call, and the list for unstable runs.
12. Exceptions in a file and not in the scripts. SQLite marks harmless points in its source, but its authors aren't the ones being checked.
13. One fault at a time.
14. *What the research supports:* this check has no line there. It could read: "Failing each call once while the existing tests run: supported for Java, .NET and C programs, where 67% to 98% of the reports were real. For shell scripts I found no precedent. The rule on messages, the kind of answer and the two tries are my own." The 98% counts test failures and the 67% counts bugs, so the two can't be averaged.

## What I couldn't find or read

- Fault injection on the commands of a shell script, as a paper or a tool. The searches are in section 4. Code inside larger projects wouldn't have shown up.
- How often agents ignore exit statuses in bash.
- Anyone who measured whether a check like this lowers later failures.
- Any false-alarm rate for the exact rule of the design.
- The full text of Zhang and Elbaum (the library's page blocks downloads), the Ballista papers (the site didn't respond) and "Bash in the Wild" (blocked). A library record for a bash study names error handling among the common problem areas. [S]
- I read the Rainmaker figure by eye. Its totals fit the text for the default rule; the other three columns have no such cross-check.
- I ran the trial's judge and a six-line script, and didn't run the wrapper on the repo's scripts, because the long run was going on.

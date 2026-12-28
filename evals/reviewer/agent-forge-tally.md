Review tally of NoYume/agent-forge: what happened to each finding the review posted or listed on a PR merged into dev, read from the review's records.

## Findings

| PR | finding | severity | where | outcome | rounds | text | yours |
| --- | --- | --- | --- | --- | --- | --- | --- |
| #85 | - | - | - | clean | - | - |  |
| #85 | - | pre-existing | review/agent-repo-setup:672 | pre-existing | 0 | 'agent-repo-setup' can leave a repo's CI jobs out of the required checks with no error, even with Ruby installed, so a PR with failing CI can merge. For example, a 'ci.yml' that uses '&steps' and '*steps' makes 'YAML.safe_load' raise, and 'rescue nil' silently drops the workflow; anchors, aliases and unquoted dates all do this. A failed 'gh api' fetch at lines 668-670 is also swallowed. Parse with 'aliases: true', and on any fetch or parse failure, report the workflow and leave the rulesets unchanged. |  |
| #85 | - | pre-existing | review/agent-repo-setup:677 | pre-existing | 0 | 'agent-repo-setup' can require a check name that GitHub never reports, which blocks every PR in a repo with a matrix job. A job 'test:' with 'matrix: {v: [1, 2]}' and no 'name' reports 'test (1)' and 'test (2)', but setup requires 'test'. The filter skips only names that contain '${{', while GitHub also adds matrix values to a static name or job id. Also skip jobs that have 'strategy.matrix', or expand their names. |  |
| #84 | - | - | - | clean | - | - |  |
| #83 | - | - | - | clean | - | - |  |
| #82 | f1 | important | review/git-guard.sh:923 | fixed | 0 | 'judge_push' counts a word that expands to nothing as a branch name, so a push of 'main' gets through. On 'main' with 'F |  |
| #82 | f2 | important | review/git-guard.sh:1036 | fixed | 0 | The new '${' scan in 'read_commands' takes everything up to the next '}', including ';' and blanks, so real commands are |  |
| #82 | f3 | important | review/git-guard.sh:1071 | fixed | 0 | 'judge' skips every line that starts with 'for', but 'set_loop' only handles loops with 'in'. In 'set -- a; for x do git |  |
| #82 | f4 | important | review/git-guard.sh:30 | fixed | 0 | 'has' now searches the text with all quotes removed, so commands that only mention or quote something are refused. 'grep |  |
| #82 | f5 | important | review/git-guard.sh:277 | fixed | 0 | 'runs_signoff' skips 'stdbuf' but then takes the separate value of its option as the program, so the sign-off rule misse |  |
| #82 | f6 | important | review/git-guard.sh:422 | fixed | 0 | 'escape' decodes '\u' only in the 'u00XX' form and does not decode '\U', while bash also accepts shorter '\u' and eight- |  |
| #82 | f7 | important | review/git-guard.sh:1004 | fixed | 0 | 'cut_words' lets a loop push 'main' or 'dev' when one word uses the loop variable twice, because it reads everything fro |  |
| #82 | f8 | important | review/git-guard.sh:646 | fixed | 0 | 'set_loop' turns blanks inside a loop value into the separator between turns, so the guard judges one value as two comma |  |
| #82 | f9 | important | review/git-guard.sh:959 | fixed | 0 | 'judge_push' no longer counts an unresolved first word as the remote when the next word has no '/', even if the word is |  |
| #82 | f10 | important | review/git-guard.sh:642 | fixed | 0 | 'set_loop' reads the text of a '$( )' command in a loop as branch names, so a safe loop can be refused. 'for b in $(git |  |
| #82 | f11 | important | review/git-guard.sh:639 | fixed | 0 | 'set_loop' unsets the loop variable before it expands the loop's words, so a word that uses the same variable becomes un |  |
| #82 | f12 | important | review/git-guard.sh:1172 | fixed | 0 | A loop over folders that uses 'cd' is not judged once per folder, although the description says it is. From a feature br |  |
| #82 | f13 | important | review/git-guard.sh:1099 | fixed | 0 | 'set_loop' drops every value of a loop with more than five values when none is named 'main', 'master' or 'dev'. 'for s i |  |
| #82 | f14 | important | review/git-guard.sh:286 | fixed | 0 | The early 'names_one' check exits before any variable is filled in, so a split subcommand gets through. 'X=s; git pu${X} |  |
| #82 | f15 | important | review/git-guard.sh:1223 | fixed | 0 | 'judge' never judges a program named by a loop variable unless the values alone name a command. 'for g in git; do $g pus |  |
| #82 | f16 | important | review/git-guard.sh:1234 | fixed | 0 | The guard allows a command handed to 'tmux' or 'watch' through a variable. In 'CMD='git push origin main'; tmux send-key |  |
| #82 | f17 | important | review/git-guard.sh:479 | listed, fixed | 0 | The guard can refuse a commit message written in '$'...'' as skipping hooks. In 'git commit -m $'parse {a, b}\n\nadds -n |  |
| #82 | f18 | important | review/git-guard.sh:1209 | fixed | 0 | A bare 'cd' no longer goes home, because '"${words[k]-\~}"' keeps the backslash and the guard judges a folder named '\~' |  |
| #82 | f19 | important | review/git-guard.sh:689 | fixed | 0 | 'start_loop' keeps a glob pattern as the loop variable's value, so 'folder' treats '*' as a real folder name and 'look' |  |
| #82 | f20 | important | review/git-guard.sh:1222 | fixed | 0 | 'judge' no longer reads the command string of a shell, 'ssh', 'tmux' or 'watch' whose path has a variable in the middle. |  |
| #82 | f21 | important | review/git-guard.sh:673 | fixed | 0 | A run of empty braces makes the guard exceed its 10 seconds, so it blocks nothing. 'cut_braces' limits only the words it |  |
| #82 | f22 | important | review/git-guard.sh:1159 | fixed | 0 | After a 'break', 'judge' makes only the loop variable unknown, so a variable copied from it keeps the last turn's value. |  |
| #82 | f23 | important | review/git-guard.sh:1282 | fixed | 0 | 'judge' can run text from the command it is only meant to inspect. The 'tmux', 'watch' and 'ssh' arm puts the command's |  |
| #82 | f24 | important | review/git-guard.sh:314 | fixed | 0 | On 'main', 'command -v cd && git commit -am x' is now allowed when '$HOME' is not a repo, although it commits on 'main'. |  |
| #82 | f25 | important | review/git-guard.sh:710 | fixed | 0 | A long 'for' list can push the guard past the 10-second hook timeout, so it blocks nothing. 'start_loop' calls 'names_on |  |
| #82 | f26 | important | review/git-guard.sh:922 | fixed | 0 | 'start_loop' treats a quoted refspec pattern as a folder glob, so it gets past the new refusal to push every branch. On |  |
| #82 | f27 | important | review/git-guard.sh:293 | fixed | 2 | When a limit is hit, 'give_up' allows a 'git' command whose words are put together from braces or variables. It denies o |  |
| #82 | f28 | important | review/git-guard.sh:345 | fixed | 0 | After 'break 2', the guard can think a loop variable holds its last value when the shell left it at 'main'. 'read_comman |  |
| #82 | f29 | important | review/git-guard.sh:724 | fixed | 0 | The guard does not read a protected branch written as '${B:?}', even when the command sets 'B'. On a feature branch, 'B= |  |
| #82 | f30 | important | review/git-guard.sh:621 | fixed | 0 | The guard forgets a value that '${B:=main}' assigns. With 'B' unset on a feature branch, ': "${B:=main}"; git push origi |  |
| #82 | f31 | important | review/git-guard.sh:540 | fixed | 0 | A push in a heredoc with an unquoted delimiter gets through when it writes a variable as '\$', although the guard on 'de |  |
| #82 | f32 | important | review/git-guard.sh:690 | intentional | 0 | a finding on the guard, see the review of 2e1891f1d2827e27df319794b166b50f2b365592 |  |
| #82 | f33 | important | review/git-guard.sh:78 | intentional | 0 | a finding on the guard, see the review of 2e1891f1d2827e27df319794b166b50f2b365592 |  |
| #82 | f34 | important | review/git-guard.sh:1389 | fixed | 0 | A push to 'main' that 'dev' refuses now gets through: 'B=main; C='git push origin $B'; eval "true; $C"'. The guard store |  |
| #82 | f35 | important | review/git-guard.sh:706 | fixed | 0 | A '+=' that never reaches the shell's variable can hide a push to 'main', such as 'B=main; (B+=-old; echo "$B"); git pus |  |
| #82 | f36 | important | review/git-guard.sh:1397 | fixed | 0 | 'fill_text' lets a push to 'main' through that 'dev' refuses, because it fills in a line that is only '$A' with the oute |  |
| #82 | f37 | important | review/git-guard.sh:616 |  | 0 | a finding on the guard, see the review of 2e1891f1d2827e27df319794b166b50f2b365592 |  |
| #82 | - | pre-existing | review/git-guard.sh:246 | pre-existing | 0 | a finding on the guard, see the review of 2e1891f1d2827e27df319794b166b50f2b365592 |  |
| #82 | - | pre-existing | review/git-guard.sh:1252 | pre-existing | 0 | a finding on the guard, see the review of 2ce8157dadaa910ddad00ebb5edd97aaa293d402 |  |
| #82 | - | pre-existing | review/git-guard.sh:509 | pre-existing | 0 | a finding on the guard, see the review of 2ce8157dadaa910ddad00ebb5edd97aaa293d402 |  |
| #82 | - | pre-existing | review/git-guard.sh:94 | pre-existing | 0 | a finding on the guard, see the review of 2ce8157dadaa910ddad00ebb5edd97aaa293d402 |  |
| #82 | - | pre-existing | review/git-guard.sh:1130 | pre-existing | 0 | a finding on the guard, see the review of 2e1891f1d2827e27df319794b166b50f2b365592 |  |
| #81 | - | - | - | clean | - | - |  |
| #81 | - | pre-existing | review/templates/agent-repo/.github/agent-gate/checks:107 | pre-existing | 0 | 'checks start' does not wait for the list of checks to show the new in-progress check, so the gate can ask for your sign-off while a rerun review is still running. This happens when the head already has a passing 'review verdict' and 'review-run start' calls 'apply --ask' while 'checks latest' still reads the old list, until 'finish' corrects it. After the POST, make 'start' read the list until the new id appears, as 'write' now does, here and in '.github/agent-gate/checks'. |  |
| #80 | - | - | - | clean | - | - |  |
| #80 | - | pre-existing | review/templates/agent-repo/.github/agent-gate/review-rerun:118 | pre-existing | 0 | 'review-rerun' reads the gate's state only once, right after 'finish' writes it, so it may not rerun a review that disagrees with the gate. If 'checks read' gets a list where the gate's new check is still in progress with no text, it takes an older state or none and can leave the review green on a dropped sign-off. This is inferred from the code, and it is not known that the list endpoint lags like the single-check read. Check whether it can (the 'latest' reads in 'apply' use it too), and if so, retry while the gate's newest check still reads as unfinished. |  |
| #78 | f1 | important | review/templates/agent-repo/.github/agent-gate/apply:255 | fixed | 0 | 'is_time' in 'apply' asks for a sign-off while the review is still reading when the default branch is 'dev'. It returns |  |
| #78 | f2 | important | review/templates/agent-repo/.github/agent-gate/common.jq:83 | fixed | 0 | A PR can stay red with no 'awaiting-owner' label while its review check is green, so the owner is never asked. 'asks' re |  |
| #78 | f3 | important | review/templates/agent-repo/.github/agent-gate/review-run:192 | fixed | 3 | A review that fails early never tells the gate, so a 'needs-review' PR is not asked about. Any 'die' in 'finish' before |  |
| #78 | f4 | important | review/templates/agent-repo/.github/agent-gate/apply:335 | fixed | 0 | 'apply --ask' can leave the 'awaiting-owner' label and the gate's comment contradicting each other. When the stored stat |  |
| #78 | f5 | important | review/templates/agent-repo/.github/agent-gate/review-run:119 | fixed | 0 | 'awaiting-owner' can stay on a PR while a new review of the same head is reading, because 'start' opens the new check bu |  |
| #78 | f6 | important | .github/agent-gate/common.jq:88 | listed | 0 | 'asks' never asks about a 'needs-review' PR whose red review has an open finding that is not held. The first review does |  |
| #78 | f7 | important | .github/agent-gate/common.jq:89 | listed, fixed | 0 | A flagged PR with no agent to fix it, such as a Dependabot or hand-written PR, can stay without 'awaiting-owner' indefin |  |
| #78 | f8 | important | .github/agent-gate/apply:260 | fixed | 0 | When the default branch is 'dev', the gate never asks again after it drops a sign-off on a commit whose review passed on |  |
| #78 | f9 | important | review/templates/agent-repo/.github/agent-gate/apply:275 | fixed | 0 | On a 'needs-review' or bot-opened PR, 'apply' can ask for a sign-off while a review is still reading, because 'runs?head |  |
| #78 | f10 | important | .github/agent-gate/common.jq:89 | fixed | 0 | 'asks' can leave a flagged 'needs-review' PR without 'awaiting-owner' when its review keeps erroring, because 'fail_clos |  |
| #77 | f1 | important | review/git-guard.sh:311 | fixed | 0 | 'split_string' strips every quote and then splits on spaces, so quoted text in an 'env -S' string does not stay one word |  |
| #77 | f2 | important | review/git-guard.sh:311 | fixed | 0 | 'split_string' deletes backslashes instead of applying the escapes of 'env -S', and it ignores '#' comments. On 'feature |  |
| #77 | f3 | important | review/git-guard.sh:244 | fixed | 0 | 'env -S 'git\_push\_origin\_main'' still pushes 'main' without a denial, and 'git\tpush\t...' and 'git\_commit' slip thr |  |
| #77 | f4 | important | review/git-guard.sh:248 | fixed | 0 | The guard can now allow a 'gh pr merge' without '--auto', because the blank-substituted copy added to 'cmd' turns '\n--a |  |
| #77 | f5 | important | review/git-guard.sh:268 | fixed | 0 | The guard still allows 'env -S' after a shortened long option that takes a value, because 'takes_value' knows only the f |  |
| #77 | f6 | important | review/git-guard.sh:246 | fixed | 0 | 'names_one' misses 'env -S' when quotes or a backslash split the word 'env', because it searches the stripped '$text' fo |  |
| #77 | f7 | important | review/git-guard.sh:929 | fixed | 1 | 'judge' keeps 'runner=env' after a command held in an unknown variable, so it reads that command's options as options of |  |
| #77 | f8 | important | review/git-guard.sh:246 | fixed | 0 | 'names_one' misses 'env -S' when 'env' follows an escaped newline or tab. In 'printf 'true\nenv -S gh\\_pr\\_merge\\_5\n |  |
| #77 | f9 | important | review/git-guard.sh:958 | fixed | 0 | 'judge_text' still misses a quoted 'g''it' or 'en''v -S' in text it judges line by line, because its 'grep' filters the |  |
| #77 | f10 | important | review/git-guard.sh:285 | intentional | 0 | a finding on the guard, see the review of 30ae5a3e8851e2c28cf80fd5923991d9248a17d3 |  |
| #77 | f11 | important | review/git-guard.sh:911 | fixed | 1 | 'judge' still allows 'env -S' after a word it can't fill, because it reads that word again with 'sets=0' and clears 'run |  |
| #77 | f12 | important | review/git-guard.sh:247 | fixed | 0 | 'names_one' misses an 'env -S' that a backslash-newline splits, because it deletes the backslash but keeps the newline. |  |
| #77 | f13 | important | review/git-guard.sh:920 | fixed | 0 | 'judge' keeps 'runner' after a backtick word, so it reads the options of the command inside as options of 'env', 'sudo' |  |
| #77 | f14 | important | review/git-guard.sh:943 | fixed | 0 | 'judge' and 'names_one' miss 'env -S' when an empty variable or substitution is glued to the option. With 'X' unset, 'en |  |
| #77 | f15 | important | review/git-guard.sh:936 |  | 2 | a finding on the guard, see the review of 30ae5a3e8851e2c28cf80fd5923991d9248a17d3 |  |
| #77 | f16 | important | review/git-guard.sh:888 | intentional | 0 | a finding on the guard, see the review of 30ae5a3e8851e2c28cf80fd5923991d9248a17d3 |  |
| #77 | f17 | important | review/git-guard.sh:884 | fixed | 0 | The 'part' pattern in 'may_be_split' reads '$1S' as one variable name, so it leaves only '-' from '-$1S'. 'env -$1S 'git |  |
| #77 | f18 | important | review/git-guard.sh:372 | fixed | 0 | 'close_it' replaces a '$( )' of 200 characters or more with a bare '$()', so 'may_be_split' can't see an '-S' that it pr |  |
| #77 | f19 | important | review/git-guard.sh:410 | fixed | 0 | The fix for quotes after a variable misses a closing single quote, which doesn't call 'end_name'. On a feature branch, ' |  |
| #77 | f20 | important | review/git-guard.sh:1002 | fixed | 0 | The line-by-line fallback in 'judge_text' never judges a split push whole when it follows a comment that ends in a backs |  |
| #77 | f21 | important | review/git-guard.sh:1002 | fixed | 0 | The fallback in 'judge_text' judges all unjoined lines before the joined ones, although 'cd' and checkout state carries |  |
| #77 | f22 | important | review/git-guard.sh:987 | intentional | 0 | a finding on the guard, see the review of 30ae5a3e8851e2c28cf80fd5923991d9248a17d3 |  |
| #77 | f23 | important | review/git-guard.sh:909 | intentional | 0 | a finding on the guard, see the review of 30ae5a3e8851e2c28cf80fd5923991d9248a17d3 |  |
| #77 | f24 | important | review/git-guard.sh:438 |  | 0 | a finding on the guard, see the review of 30ae5a3e8851e2c28cf80fd5923991d9248a17d3 |  |
| #77 | f25 | important | review/git-guard.sh:425 |  | 0 | a finding on the guard, see the review of 30ae5a3e8851e2c28cf80fd5923991d9248a17d3 |  |
| #77 | - | pre-existing | review/git-guard.sh:945 | pre-existing | 0 | a finding on the guard, see the review of ac288c3b6666a669320d9ae8d4ff4f24c66301fe |  |
| #77 | - | pre-existing | review/git-guard.sh:233 | pre-existing | 0 | a finding on the guard, see the review of 5affc39a3710bf9a3ec00c30871c79d17b128029 |  |
| #77 | - | pre-existing | review/git-guard.sh:284 | pre-existing | 0 | a finding on the guard, see the review of 7280a30251ae716938d8c65ccd39e7f3fe4be2e9 |  |
| #77 | - | pre-existing | review/git-guard.sh:940 | pre-existing | 0 | a finding on the guard, see the review of f554545a78792177016fe78c5370926339a34fb0 |  |
| #77 | - | pre-existing | review/git-guard.sh:279 | pre-existing | 0 | a finding on the guard, see the review of edf5ab7cea1b92e28f4089ef2a6af9933b7ee631 |  |
| #77 | - | pre-existing | review/git-guard.sh:301 | pre-existing | 0 | a finding on the guard, see the review of 5affc39a3710bf9a3ec00c30871c79d17b128029 |  |
| #77 | - | pre-existing | review/git-guard.sh:264 | pre-existing | 0 | a finding on the guard, see the review of f554545a78792177016fe78c5370926339a34fb0 |  |
| #77 | - | pre-existing | review/git-guard.sh:269 | pre-existing | 0 | a finding on the guard, see the review of ac288c3b6666a669320d9ae8d4ff4f24c66301fe |  |
| #77 | - | pre-existing | review/git-guard.sh:279 | pre-existing | 0 | a finding on the guard, see the review of f554545a78792177016fe78c5370926339a34fb0 |  |
| #77 | - | pre-existing | review/git-guard.sh:976 | pre-existing | 0 | a finding on the guard, see the review of 4bb2e18500b42229f16513234b5fe32e3fb34a6e |  |
| #77 | - | pre-existing | review/git-guard.sh:940 | pre-existing | 0 | a finding on the guard, see the review of 4bb2e18500b42229f16513234b5fe32e3fb34a6e |  |
| #77 | - | pre-existing | review/git-guard.sh:907 | pre-existing | 0 | a finding on the guard, see the review of 8ad2394e711a1b2817d430984ead083e9e376c57 |  |
| #77 | - | pre-existing | review/git-guard.sh:274 | pre-existing | 0 | a finding on the guard, see the review of 8ad2394e711a1b2817d430984ead083e9e376c57 |  |
| #76 | f1 | important | review/git-guard.sh:264 |  | 0 | a finding on the guard, see the review of 8dd06b9fe9a0527a0ee53c2f9492239e63cbf45d |  |
| #76 | f2 | important | review/git-guard.sh:902 |  | 0 | a finding on the guard, see the review of 8dd06b9fe9a0527a0ee53c2f9492239e63cbf45d |  |
| #76 | f3 | important | review/git-guard.sh:611 |  | 0 | a finding on the guard, see the review of 8dd06b9fe9a0527a0ee53c2f9492239e63cbf45d |  |
| #76 | f4 | important | review/git-guard.sh:264 |  | 0 | a finding on the guard, see the review of 8dd06b9fe9a0527a0ee53c2f9492239e63cbf45d |  |
| #75 | f1 | important | review/git-guard.sh:290 |  | 0 | a finding on the guard, see the review of 735ac104415d7eb05089dda2afcd686a79e8869a |  |
| #75 | f2 | important | review/git-guard.sh:290 |  | 0 | a finding on the guard, see the review of 735ac104415d7eb05089dda2afcd686a79e8869a |  |
| #75 | f3 | important | review/git-guard.sh:867 |  | 0 | a finding on the guard, see the review of 735ac104415d7eb05089dda2afcd686a79e8869a |  |
| #75 | - | pre-existing | review/git-guard.sh:898 | pre-existing | 0 | a finding on the guard, see the review of 735ac104415d7eb05089dda2afcd686a79e8869a |  |
| #74 | f1 | important | review/git-guard.sh:826 | fixed | 0 | A commit on a new clone's 'main' can still pass after 'mkdir' runs from outside the target's parent folder. In 'git clon |  |
| #74 | f2 | important | review/git-guard.sh:589 | fixed | 0 | With two or more clones, 'look' keys a checkout by the current folder ('clone $1'), so a move back to 'main' from a subf |  |
| #74 | f3 | important | review/git-guard.sh:657 | fixed | 0 | 'judge_checkout' now refuses a valid commit after 'git switch' to a branch or tag with a dot in its name in a new clone. |  |
| #74 | f4 | important | review/git-guard.sh:? | fixed | 0 | 'in_a_clone' trusts a recorded clone folder before it checks 'is_dir', so a clone that fails or is skipped still sets th |  |
| #74 | f5 | important | review/git-guard.sh:? | fixed | 0 | 'judge' now stores an assignment that follows 'sudo', 'timeout', 'nice' and the like, although the shell's own variable |  |
| #74 | f6 | important | review/git-guard.sh:289 |  | 0 | a finding on the guard, see the review of 23fbc336a351da8e6b6d43aba12866331f0dc331 |  |
| #74 | f7 | important | review/git-guard.sh:573 |  | 0 | a finding on the guard, see the review of 23fbc336a351da8e6b6d43aba12866331f0dc331 |  |
| #74 | f8 | important | review/git-guard.sh:878 |  | 0 | a finding on the guard, see the review of 23fbc336a351da8e6b6d43aba12866331f0dc331 |  |
| #74 | f9 | important | review/git-guard.sh:554 |  | 0 | a finding on the guard, see the review of 23fbc336a351da8e6b6d43aba12866331f0dc331 |  |
| #74 | f10 | important | review/git-guard.sh:573 | listed | 0 | a finding on the guard, see the review of 23fbc336a351da8e6b6d43aba12866331f0dc331 |  |
| #74 | - | pre-existing | review/git-guard.sh:846 | pre-existing | 0 | a finding on the guard, see the review of bf189de9b801adb0234a79df2c6a3b3f549d5d11 |  |
| #74 | - | pre-existing | review/git-guard.sh:692 | pre-existing | 0 | a finding on the guard, see the review of 2a42b00f0fd17065580576a1aa2818b9122ba09c |  |
| #74 | - | pre-existing | review/git-guard.sh:657 | pre-existing | 0 | a finding on the guard, see the review of bf189de9b801adb0234a79df2c6a3b3f549d5d11 |  |
| #74 | - | pre-existing | review/git-guard.sh:309 | pre-existing | 0 | a finding on the guard, see the review of 23fbc336a351da8e6b6d43aba12866331f0dc331 |  |
| #74 | - | pre-existing | review/git-guard.sh:559 | pre-existing | 0 | a finding on the guard, see the review of 2a42b00f0fd17065580576a1aa2818b9122ba09c |  |
| #74 | - | pre-existing | review/git-guard.sh:842 | pre-existing | 0 | a finding on the guard, see the review of bf189de9b801adb0234a79df2c6a3b3f549d5d11 |  |
| #74 | - | pre-existing | review/git-guard.sh:877 | pre-existing | 0 | a finding on the guard, see the review of 2a42b00f0fd17065580576a1aa2818b9122ba09c |  |
| #74 | - | pre-existing | review/git-guard.sh:158 | pre-existing | 0 | a finding on the guard, see the review of bf189de9b801adb0234a79df2c6a3b3f549d5d11 |  |
| #73 | f1 | important | review/git-guard.sh:834 | fixed | 0 | A 'trap' that starts with '--' is not checked. The new 'trap' case judges only '${words[k+1]}', which is '--' for 'trap |  |
| #73 | f2 | important | review/git-guard.sh:864 | fixed | 0 | Text that can't be read as shell is judged line by line, so a command split over lines is missed. Only lines matching 'g |  |
| #73 | f3 | important | review/git-guard.sh:776 | fixed | 0 | 'clone_branch' is one global shared by all clones in the command and is never reset. 'git clone -b fix/x u r1 && git clo |  |
| #73 | f4 | important | review/git-guard.sh:843 |  | 0 | a finding on the guard, see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #73 | f5 | important | review/git-guard.sh:656 |  | 0 | a finding on the guard, see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #73 | f6 | important | review/git-guard.sh:884 |  | 0 | a finding on the guard, see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #73 | f7 | important | review/git-guard.sh:873 |  | 0 | a finding on the guard, see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #73 | f8 | important | review/git-guard.sh:526 |  | 0 | a finding on the guard, see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #73 | - | pre-existing | review/git-guard.sh:280 | pre-existing | 0 | a finding on the guard, see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #71 | - | - | - | clean | - | - |  |
| #71 | - | pre-existing | .github/agent-gate/review-read:68 | pre-existing | 0 | The review's 'REVIEW_TIMEOUT' is 540 s, and the 5.6 run took 399 s on a 1,078-line PR, so there is little headroom. A gate-file PR of about 1,500 or more changed lines would time out, and the review would end red with cause 'model-timeout'. Fix: raise 'REVIEW_TIMEOUT' and the workflow's 'timeout-minutes: 10' at 'review.yml' line 157 if larger PRs are expected, or accept the risk. |  |
| #70 | f1 | important | review/git-guard.sh:478 | fixed | 0 | 'change_folder' keeps a missing folder as 'here' when '&&' joins the 'cd', so 'look()' finds no repo and the branch is e |  |
| #70 | f2 | important | review/git-guard.sh:761 | fixed | 0 | A nested command that can't be read to its end is allowed instead of refused. 'judge_text' returns 'judge''s status, but |  |
| #70 | f3 | important | review/git-guard.sh:327 | fixed | 0 | Command substitutions in the body of an unquoted heredoc are never judged. 'read_heredocs' skips the body, and 'is_run' |  |
| #70 | f4 | important | review/git-guard.sh:589 | fixed | 0 | The hook-skip check misses short abbreviations of '--no-verify'. Only '--no-veri*' is caught, in 'judge_commit', 'judge_ |  |
| #70 | f5 | important | review/git-guard.sh:499 | fixed | 0 | A 'git init' or 'git worktree add' anywhere in the command turns on 'new_folder' for the whole command, and that stops t |  |
| #70 | f6 | important | review/git-guard.sh:84 | fixed | 0 | The 'gh api' settings check handles a double-quoted method but not a single-quoted one. 'write_method' accepts '[[:space |  |
| #70 | f7 | important | review/git-guard.sh:790 | fixed | 0 | A push of main or a commit on main gets through when the command text is only echoed, piped, assigned or written to a fi |  |
| #70 | f8 | important | review/git-guard.sh:276 | fixed | 0 | A script written by a heredoc and then run is not judged when its file name is followed by another redirect, or when 'te |  |
| #70 | f9 | important | review/git-guard.sh:334 |  | 0 | a finding on the guard, see the review of 2cb4528478d4c616e761b7d8212e887279d0093c |  |
| #70 | - | pre-existing | review/git-guard.sh:699 | pre-existing | 0 | a finding on the guard, see the review of 2cb4528478d4c616e761b7d8212e887279d0093c |  |
| #70 | - | pre-existing | review/git-guard.sh:236 | pre-existing | 0 | a finding on the guard, see the review of 1659441835db1d8693c049d0010d06910eeb8261 |  |
| #70 | - | pre-existing | review/git-guard.sh:236 | pre-existing | 0 | a finding on the guard, see the review of 2cb4528478d4c616e761b7d8212e887279d0093c |  |
| #69 | - | - | - | clean | - | - |  |
| #67 | - | - | - | clean | - | - |  |
| #66 | - | - | - | signed off, no review | - | - |  |
| #65 | f1 | important | .github/agent-gate/review-read:455 | intentional | 0 | A correct line number from the reviewer can now move to a wrong line. The old code kept any line the file has, but the n |  |
| #64 | f1 | important | docs/superpowers/plans/2026-12-21-reviewer-later-rounds.md:296 |  | 0 | A review of the same commit as 'reviewed.head' blocks every new finding, and a listed finding it repeats starts to block |  |
| #64 | f2 | important | docs/superpowers/plans/2026-12-21-reviewer-later-rounds.md:158 |  | 0 | Task 6 uses 'reviewed.head' from the record to fetch a tarball and to name the 'last/' folder, 'last.sha' and 'compared' |  |
| #64 | f3 | important | docs/superpowers/plans/2026-12-21-reviewer-later-rounds.md:187 |  | 0 | Task 7 shows both diffs only for files with an open or listed finding, but the second call must judge 'from_push' for ne |  |
| #64 | f4 | important | docs/superpowers/plans/2026-12-21-reviewer-later-rounds.md:105 |  | 0 | The Task 3 check can fail a report that followed the rules. A clause holding 'REVIEW.md', the commit and any of 'not', ' |  |
| #63 | f1 | important | review/review-replay:203 |  | 0 | An owner's 'agree' can stay next to a different answer after one failed call. The 'answer changed' marking is skipped wh |  |
| #63 | f2 | important | review/review-replay:157 |  | 0 | A saved replay table is read leniently and rewritten, so the owner's column can vanish with no refusal. 'saved_of' looks |  |
| #62 | - | - | - | clean | - | - |  |
| #61 | f1 | important | research/notes/later-round-review-scope.md:122 | fixed | 1 | The correction at the top says the Cursor X post (status/2064774675021119825) does not mention incremental review. The ' |  |
| #61 | f2 | important | docs/superpowers/plans/2026-12-21-reviewer-eval-and-tally.md:60 | fixed | 0 | The PR table says PR C merges 'once B is on dev', but C also edits 'evals/reviewer/README.md', which PR A creates (Task |  |
| #61 | f3 | important | docs/superpowers/plans/2026-12-21-reviewer-eval-and-tally.md:142 | fixed | 0 | The design says the tally has one row per finding the review opened a thread for, and the PR description says it lists t |  |
| #61 | f4 | important | docs/superpowers/plans/2026-12-21-reviewer-eval-and-tally.md:143 | intentional | 0 | The plan maps an unanswered 'open' finding to the outcome 'didn't matter'. The design lists as a failure that the tally |  |
| #61 | f5 | important | docs/superpowers/plans/2026-12-21-reviewer-eval-and-tally.md:146 |  | 0 | The plan has the tally count its totals over every row, including rows copied from the saved table. Several totals are n |  |
| #61 | f6 | important | docs/superpowers/plans/2026-12-21-reviewer-eval-and-tally.md:146 |  | 0 | The tally output goes to the same path that '--table' reads ('>evals/reviewer/&lt;repo>-tally.md'). The shell truncates |  |
| #59 | - | - | - | clean | - | - |  |
| #58 | - | - | - | signed off, no review | - | - |  |
| #57 | - | - | - | clean | - | - |  |
| #56 | - | - | - | clean | - | - |  |
| #54 | - | - | - | clean | - | - |  |
| #52 | - | - | - | signed off, no review | - | - |  |
| #51 | - | - | - | signed off, no review | - | - |  |
| #109 | f1 | important | research/notes/lint-loop-guard-comparison.md:89 | fixed | 1 | This note publishes ways past the guard (lines 89, 90, 99, 100 and 103), although line 3 says such forms were left out a |  |
| #108 | f1 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:174 | fixed | 0 | The routine puts the agent's steps in 'evals/lint-loop/README.md', which the sign-off gate does not protect because '.gi |  |
| #108 | f2 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:176 | fixed | 0 | The routine tells an agent to read the full text of PR threads in a public repo and to take 'fix(' PRs, without saying w |  |
| #108 | f3 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:85 | fixed | 0 | A failed call can still pass when a script answers through its exit status, because the table only lists "another status |  |
| #108 | f4 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:92 | fixed | 0 | A PR can change how verifier or tally scripts answer without the check running on them, because a shared file only selec |  |
| #108 | f5 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:198 | fixed | 0 | The order of work never makes the new CI jobs required, so a red job does not block a merge. Required checks come from t |  |
| #108 | f6 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:176 | fixed | 0 | The routine can lose review records for good, because step 1 runs 'review-tally' without '--table &lt;file>', which only |  |
| #108 | f7 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:179 | fixed | 1 | The routine loses the text of Pre-existing findings, because 'review-tally' writes rows only for 'state.findings' and co |  |
| #108 | f8 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:196 | fixed | 0 | The routine can come due at the wrong time, because it counts from "the last one in the table" and the table's last upda |  |
| #108 | f9 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:92 | fixed | 0 | The result table can call a silent wrong answer both red and fine. A script normally exits 1, a failed 'gh' call makes i |  |
| #108 | f10 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:173 | fixed | 0 | Following the design can publish a working way past the guard, against the rule at line 47. An accepted loosening become |  |
| #108 | f11 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:208 | fixed | 0 | Each round of the routine would erase the later-fix count in the reviewer's record. Step 1 runs 'review-tally' with '--t |  |
| #108 | f12 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:128 |  | 1 | a finding on the guard, see the review of 80cb318bbac7b19fea061278270e12bb703b9b7a |  |
| #108 | f13 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:106 |  | 0 | A PR can still add a "message, then wrong answer" place without the job naming it, because the list of scripts stores on |  |
| #108 | f14 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:198 | listed, fixed | 0 | The routine may never pick up 20 of its 26 starting causes. The first version writes a proposed decision into each of th |  |
| #108 | f15 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:210 |  | 0 | a finding on the guard, see the review of 80cb318bbac7b19fea061278270e12bb703b9b7a |  |
| #108 | f16 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:204 |  | 0 | An abandoned round can stop the routine for good, because nothing says when a later session may take over or close a sta |  |
| #108 | f17 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:96 | listed | 0 | Removing a failing call turns the check green, which line 43 names as one way the plan fails. A script with 10 different |  |
| #108 | - | pre-existing | review/templates/agent-repo/.github/agent-gate/review-read:369 | pre-existing | 0 | The model-token check in 'review-read' lets a list through when its 'jq' call fails, so a list that holds the token goes into a downloadable artifact. This PR does not change the code, but its design and 'research/notes/repeated-mistakes.md' describe the fault in a public repo while the fix waits for PR A and a merge to 'main'. Treat any 'jq' status other than 0 or 1 as 'refused', also in the '.github/agent-gate/' copy, and consider doing that before or with this PR. |  |
| #107 | f1 | important | docs/claude-code-setup.md:620 | fixed | 0 | The guide says '--check' lists a ruleset with any setting that differs, but 'as_made' in 'review/agent-repo-setup' compa |  |
| #107 | - | pre-existing | docs/claude-code-setup.md:625 | pre-existing | 0 | '--dry-run' can print '--delete-branch-on-merge=false' where a plain run sets 'true', but the guide describes only things a dry run leaves out. This happens when the default branch has the workflows and there is no 'dev', because the dry run makes no 'dev' ruleset and 'keep_dev' stays false in 'review/agent-repo-setup'. Have the script assume 'keep_dev=true' when a dry run would create 'dev', or note this exception in the guide. |  |
| #107 | - | pre-existing | settings/claude.json:16 | pre-existing | 0 | a finding on the guard, see the review of cda29ebc1e4a0bede04bae7ae0c4c4c4d8a6f420 |  |
| #105 | f1 | important | review/git-guard.sh:1520 | fixed | 0 | 'judge_api' lets an agent delete a run's logs when the address comes from an earlier call and '/logs' is added to it. On |  |
| #105 | f2 | important | review/git-guard.sh:863 | fixed | 0 | The guard now allows 'git config ${X:+--unset core.hooksPath}', which unsets the hooks path when 'X' is set in the envir |  |
| #105 | f3 | important | review/tests/run-verify.sh:825 | fixed | 0 | The test for slow description rendering is weaker, because its limit went from under 5 s to under 20 s of CPU time. Only |  |
| #105 | f4 | important | review/git-guard.sh:194 | fixed | 0 | The guard now lets an agent change or delete a repo whose name is in 'lists' (such as 'actions', 'git', 'contents' or 'i |  |
| #105 | - | pre-existing | review/git-guard.sh:1676 | pre-existing | 0 | a finding on the guard, see the review of 6458837148ed961a6c5e1bbb7b558fc4829f0dff |  |
| #105 | - | pre-existing | review/git-guard.sh:194 | pre-existing | 0 | a finding on the guard, see the review of e573da41607e5ca34c9c47aec32bccd07797ce85 |  |
| #105 | - | pre-existing | review/git-guard.sh:1651 | pre-existing | 0 | a finding on the guard, see the review of e85cf580106f82393f0cc87d401ce75c662342fe |  |
| #105 | - | pre-existing | review/git-guard.sh:1651 | pre-existing | 0 | a finding on the guard, see the review of 0af90fc1ae0bab49681e26a75cc806220df63932 |  |
| #103 | f1 | important | review/verify-tally:234 | fixed | 0 | 'verify-tally' calls 'die' when 'checks last --all' fails for any listed PR with a report comment, so one PR stops the w |  |
| #102 | f1 | important | review/git-guard.sh:1315 | fixed | 0 | 'judge_merge' misses the command given to 'git rebase' through '-kx', '--exe' or '--ex', so the guard never judges it. ' |  |
| #102 | f2 | important | review/git-guard.sh:1295 | fixed | 0 | 'only_reads' calls 'git config $K' a read when one variable holds both 'core.hooksPath' and a partly known value, so the |  |
| #102 | f3 | important | review/git-guard.sh:958 | fixed | 0 | 'new_clone' does not know '--co', a short form of '--config' that git accepts. 'git clone --co core.hooksPath=/dev/null |  |
| #102 | f4 | important | review/git-guard.sh:1345 | fixed | 0 | 'judge_gh' refuses a valid auto-merge when '--auto' sits in a variable that also holds an unknown part, because 'cut_bra |  |
| #102 | f5 | important | review/git-guard.sh:1406 | fixed | 0 | 'judge_merge' judges the 'git rebase -x'/'--exec' command in the shell's folder and ignores the folder that 'git -C' poi |  |
| #102 | f6 | important | review/git-guard.sh:1278 | fixed | 0 | A hook-skipping flag from a quoted substitution gets through, because no quoted word reaches 'cut_blanks'. 'git commit " |  |
| #102 | f7 | important | review/git-guard.sh:1499 | listed | 0 | a finding on the guard, see the review of 692a76f361878adcecc154d95b3faa0f6c9ff6ed |  |
| #102 | f8 | important | review/git-guard.sh:1441 | fixed | 0 | The guard misses a hook-skipping flag or setting printed by a '$( )' or backticks of 200 characters or more, because the |  |
| #102 | f9 | important | review/git-guard.sh:189 | fixed | 0 | 'var_path' misses a repo settings write when the quotes stand around the variable only, or when backticks name the repo. |  |
| #102 | f10 | important | review/git-guard.sh:744 | fixed | 0 | The guard misses '-n', the short form of '--no-verify' for 'commit' and 'am', when it comes from '${CI:+-n}' or from '$( |  |
| #102 | f11 | important | review/git-guard.sh:1413 |  | 0 | a finding on the guard, see the review of 692a76f361878adcecc154d95b3faa0f6c9ff6ed |  |
| #102 | f12 | important | review/git-guard.sh:789 |  | 0 | a finding on the guard, see the review of 692a76f361878adcecc154d95b3faa0f6c9ff6ed |  |
| #102 | f13 | important | review/git-guard.sh:670 |  | 0 | a finding on the guard, see the review of 692a76f361878adcecc154d95b3faa0f6c9ff6ed |  |
| #102 | f14 | important | review/git-guard.sh:535 |  | 0 | a finding on the guard, see the review of 692a76f361878adcecc154d95b3faa0f6c9ff6ed |  |
| #102 | - | pre-existing | review/git-guard.sh:138 | pre-existing | 0 | a finding on the guard, see the review of bef093ed13c278b5a11e279ceb8b69ad84cd0efd |  |
| #102 | - | pre-existing | review/git-guard.sh:189 | pre-existing | 0 | a finding on the guard, see the review of c5140abdcc56d30669ffe49d904d2ee2b668e658 |  |
| #102 | - | pre-existing | review/git-guard.sh:744 | pre-existing | 0 | a finding on the guard, see the review of c5140abdcc56d30669ffe49d904d2ee2b668e658 |  |
| #102 | - | pre-existing | review/git-guard.sh:1041 | pre-existing | 0 | a finding on the guard, see the review of c5140abdcc56d30669ffe49d904d2ee2b668e658 |  |
| #101 | - | - | - | clean | - | - |  |
| #100 | f1 | important | review/agent-repo-setup:572 | fixed | 0 | A setup run on a public repo can now delete a restriction that the owner added to the 'agent-pr' Actions policy, without |  |
| #100 | f2 | important | review/agent-repo-setup:900 | fixed | 0 | A setup run can stop requiring 'review verdict' or 'risk-gate verdict (...)' without naming it, although the description |  |
| #100 | f3 | important | review/agent-repo-setup:207 | fixed | 0 | In a single-branch clone of 'main', '--update' can compare against an old 'origin/dev' and open a redundant or conflicti |  |
| #100 | f4 | important | review/agent-repo-setup:920 | fixed | 0 | A setup run can remove stricter settings you added and say only that the ruleset or policy "differs from what agent-repo |  |
| #100 | - | pre-existing | review/agent-repo-setup:1022 | pre-existing | 0 | A dry run on a repo with no 'dev' branch previews no ruleset writes and can say it would turn off deletion of merged branches, but a real run creates 'dev' and its ruleset first and keeps deletion on. For example, 'agent-repo-setup --dry-run' on a public repo with the gate on 'main', no rulesets and 'delete_branch_on_merge=true' shows 'gh repo edit ... --delete-branch-on-merge=false'. When a dry run would create 'dev', also preview the rulesets and treat 'keep_dev' as true, or say that both depend on 'dev' existing. |  |
| #100 | - | pre-existing | review/agent-repo-setup:897 | pre-existing | 0 | A real setup run silently overwrites ruleset changes the owner made that are not extra rules or checks, such as an added protected branch, required approvals or a bypass actor. For example, the owner adds 'refs/heads/release' to the 'agent-pr: dev' ruleset, and the run removes its protection and can still end with "is set up". The "differs" line prints only in a dry run, and 'loses' names only rule types. Print the 'off' line in real runs too, before the write. |  |
| #100 | - | pre-existing | review/agent-repo-setup:864 | pre-existing | 0 | A setup run can silently reset a setting you added inside a rule that setup also writes, because 'as_made' compares only the parameter keys that setup sends. For example, you add a 'required_reviewers' team to the pull request rule on 'dev', '--check' reports nothing, and the next run's PUT leaves it out while 'changes' names nothing. Copy the parameters that setup doesn't write from the record into the PUT body, or name them when they are not at their default. Check what GitHub does with a parameter that a PUT omits. |  |
| #100 | - | pre-existing | review/agent-repo-setup:214 | pre-existing | 0 | When the fetch in '--update' fails, 'fetch_branches dev 2>/dev/null' throws away git's error and says the repo may have no 'dev' branch. With the network down or a leftover 'refs/remotes/origin/dev.lock', you are told to run 'agent-repo-setup', which does not fix the cause. Drop '2>/dev/null' and word the message to cover causes other than a missing 'dev'. |  |
| #100 | - | pre-existing | review/agent-repo-setup:883 | pre-existing | 0 | see the review of 50f7988488319de1dfa9d1dd2bb062df236c6e7c |  |
| #99 | f1 | important | settings/claude.json:13 | fixed | 0 | In auto mode, Claude is still refused a commit or push to 'main' in '~/agent-forge-scratch', although 'global/AGENTS.md' |  |
| #99 | f2 | important | docs/claude-code-setup.md:569 | wrong | 0 | a finding on the guard, see the review of 3eb8e2ffa302b48edf3d78b38b038094b85b2d63 |  |
| #98 | f1 | important | review/git-guard.sh:102 | fixed | 0 | 'gh pr -b "say \"a b\" c" merge 5' still merges at once, although the description says every 'gh' rule now sees through |  |
| #98 | f2 | important | review/git-guard.sh:88 | fixed | 0 | The '$escaped' step deletes '\'' even where that ''' closes a single-quoted text, so the quote pairs with a later one an |  |
| #98 | f3 | important | review/git-guard.sh:128 | fixed | 0 | Claude can still add the 'approved' sign-off label when '-l' is grouped with another short flag and 'approved' does not |  |
| #98 | f4 | important | review/git-guard.sh:160 | fixed | 0 | The guard now refuses ordinary commands with the 'approved' label message, because '-[[:alpha:]]*l' matches any short-fl |  |
| #98 | f5 | important | review/git-guard.sh:130 | fixed | 0 | A 'gh api' write with a joined field flag gets through when '&' or '/' stands between 'api' and the flag, as in '2>&1' o |  |
| #98 | f6 | important | review/git-guard.sh:129 |  | 0 | a finding on the guard, see the review of 22325943ee98d452aa9c30227c7ed7b2c81bf9be |  |
| #98 | f7 | important | review/git-guard.sh:132 |  | 0 | a finding on the guard, see the review of 22325943ee98d452aa9c30227c7ed7b2c81bf9be |  |
| #98 | - | pre-existing | review/git-guard.sh:123 | pre-existing | 0 | a finding on the guard, see the review of 22325943ee98d452aa9c30227c7ed7b2c81bf9be |  |
| #98 | - | pre-existing | review/git-guard.sh:140 | pre-existing | 0 | a finding on the guard, see the review of 8f849ceead231a76efecb42fb81b999515e93f21 |  |
| #98 | - | pre-existing | review/git-guard.sh:127 | pre-existing | 0 | a finding on the guard, see the review of a72015e9a620c254038bfd784c0ab26f3ef57759 |  |
| #98 | - | pre-existing | review/git-guard.sh:127 | pre-existing | 0 | a finding on the guard, see the review of 8f849ceead231a76efecb42fb81b999515e93f21 |  |
| #98 | - | pre-existing | review/git-guard.sh:140 | pre-existing | 0 | a finding on the guard, see the review of 22325943ee98d452aa9c30227c7ed7b2c81bf9be |  |
| #98 | - | pre-existing | review/git-guard.sh:115 | pre-existing | 0 | a finding on the guard, see the review of a72015e9a620c254038bfd784c0ab26f3ef57759 |  |
| #98 | - | pre-existing | review/git-guard.sh:117 | pre-existing | 0 | a finding on the guard, see the review of 3d2bb60b19d4fe83dcd697721dd8703d5130e07a |  |
| #98 | - | pre-existing | review/git-guard.sh:133 | pre-existing | 0 | a finding on the guard, see the review of 22325943ee98d452aa9c30227c7ed7b2c81bf9be |  |
| #98 | - | pre-existing | review/git-guard.sh:109 | pre-existing | 0 | a finding on the guard, see the review of 3d2bb60b19d4fe83dcd697721dd8703d5130e07a |  |
| #96 | - | - | - | clean | - | - |  |
| #96 | - | pre-existing | review/agent-repo-setup:543 | pre-existing | 0 | When GitHub refuses the Actions policy, 'agent-repo-setup' shows only the general message, because '--silent' drops the body and its 'errors'. For a 422, the user sees only "GitHub refused the Actions policy: gh: Validation Failed (HTTP 422)". The environment writes at lines 469 and 482 do the same. Capture the body in a file and print its 'errors', as the ruleset write now does. |  |
| #96 | - | pre-existing | review/agent-repo-setup:802 | pre-existing | 0 | 'agent-repo-setup' treats a failed 'gh api repos/$repo/rulesets' call as "no rulesets", because it discards stderr and never checks the exit status. If both rulesets exist and the call fails once with a 500, '--check' reports them as missing. A setup run then sends a POST instead of a PUT, which GitHub should refuse because the name is taken. Check the exit status, report the rulesets as not read, and leave them alone. |  |
| #95 | f1 | important | review/templates/agent-repo/.github/agent-gate/gather:197 | wrong | 0 | 'gather' and 'review-read' (line 227) now pass '--allow-escape-sequences' to 'gh api' on every run, but the runners' 'gh |  |
| #94 | f1 | important | docs/superpowers/plans/2026-12-25-verifier.md:292 | fixed | 0 | A failed claims or probes call can end as a finished report with no claims, so nobody can verify that commit again. If t |  |
| #94 | f2 | important | docs/superpowers/plans/2026-12-25-verifier.md:350 | fixed | 1 | 'verify-tally' loses old results, because it rebuilds every row from GitHub and keeps only the last column. GitHub delet |  |
| #94 | f3 | important | docs/superpowers/plans/2026-12-25-verifier.md:350 | fixed | 0 | The trial and 'verify-tally' both write to 'evals/verifier/README.md', with content that doesn't fit together. Running ' |  |
| #94 | f4 | important | docs/superpowers/plans/2026-12-25-verifier.md:201 | fixed | 0 | The claims call can miss most of a PR's description, because 'sections' returns only the lines under '## ' headings. A s |  |
| #94 | f5 | important | docs/superpowers/plans/2026-12-25-verifier.md:297 | fixed | 0 | The sign-off line hides earlier failures when the current commit has no finished report. After a contradicted claim, an |  |
| #94 | f6 | important | docs/superpowers/plans/2026-12-25-verifier.md:297 | fixed | 0 | Earlier failures reset to zero when too many commits follow the last report, because 'checks last' reads only the head, |  |
| #94 | f7 | important | docs/superpowers/plans/2026-12-25-verifier.md:355 | fixed | 0 | The planned guard rule may still let an agent add or remove the owner's 👍 or 👎 with 'curl'. It covers REST calls only fo |  |
| #94 | f8 | important | docs/superpowers/plans/2026-12-25-verifier.md:364 | fixed | 0 | The credential check on the first live run can't read the files it is told to check. 'text-check' exits 2 on anything bu |  |
| #94 | f9 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:200 | fixed | 0 | A report the owner marks 👎 can drop out of the 20, because the new rule excludes every PR whose reports confirmed and co |  |
| #94 | f10 | important | docs/superpowers/plans/2026-12-25-verifier.md:296 | fixed | 0 | One commit can get a second finished report that drops the first one's failures, because 'verify-post' posts the comment |  |
| #94 | f11 | important | docs/superpowers/plans/2026-12-25-verifier.md:294 | fixed | 0 | A PR's own code can hide every failure by printing one credential-shaped string, such as 'sk-ant-' plus 20 letters. 'ver |  |
| #94 | f12 | important | docs/superpowers/plans/2026-12-25-verifier.md:341 | fixed | 0 | The sign-off line can leave out failures from the PR's other reports, because Task 11 uses only the 'earlier' in the hea |  |
| #94 | f13 | important | docs/superpowers/plans/2026-12-25-verifier.md:322 | fixed | 0 | The claims and probes are gone after one day, although the design says the full record stays for 90 days. 'plan.json' is |  |
| #94 | f14 | important | docs/superpowers/plans/2026-12-25-verifier.md:201 | fixed | 0 | A PR author can steer which claims get tested with text that Daniel doesn't see on the PR page, because Task 4 passes HT |  |
| #94 | f15 | important | docs/superpowers/plans/2026-12-25-verifier.md:305 | fixed | 0 | A PR that was rebased many times may never get a report, because 'checks last --all' reads the checks of every commit in |  |
| #94 | f16 | important | docs/superpowers/plans/2026-12-25-verifier.md:298 | listed, fixed | 0 | A report comment can show different results from its check, because the exception in 'verify-post' matches only the plan |  |
| #94 | f17 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:84 |  | 0 | a finding on the guard, see the review of 360ee592837d3eee40360e9d7a2718d50486c262 |  |
| #94 | f18 | important | docs/superpowers/plans/2026-12-25-verifier.md:167 | listed | 0 | A PR whose code hangs can end as "not verified" and lose the failures already recorded. Probing can take about 480 s, an |  |
| #94 | - | pre-existing | review/git-guard.sh:90 | pre-existing | 0 | a finding on the guard, see the review of 281b537349a2e7c0c71ac49f41fc244ce9f3a74a |  |
| #93 | f1 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:179 | fixed | 0 | The headline and sign-off line have no count for edge results ('held', 'worth a look'), so Daniel could sign off without |  |
| #93 | f2 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:98 | fixed | 0 | The PR's code can produce a false "confirmed" without leaving the container, because a probe is a shell script that runs |  |
| #93 | f3 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:219 | fixed | 0 | Code that breaks out of the container may be able to replace the claims and probes, not only forge its own record, becau |  |
| #93 | f4 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:78 | fixed | 0 | The model token could be published in a run artifact, because only the 'report' job is described as checking strings, wh |  |
| #93 | f5 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:74 | fixed | 0 | 'verify.yml' can verify one commit twice and post two reports, because it starts when either the review or the gate ends |  |
| #93 | f6 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:88 | fixed | 0 | The design would verify a release PR from 'dev' to 'main' against itself, because the point where its branch left 'dev' |  |
| #93 | f7 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:82 | fixed | 0 | A start by hand can replace a "contradicted" report on a commit with a better one, and nothing limits who starts it. For |  |
| #93 | f8 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:129 |  | 0 | A faulty probe can still report a working "kept" claim as "contradicted", because the 'kept / holds / fails or absent' r |  |
| #93 | f9 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:186 | listed, fixed | 0 | The record can drop the verifier's wrong results, because it judges each PR only by its last report. For example, Daniel |  |
| #93 | f10 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:84 |  | 0 | An agent can still rerun the verifier until the result looks better by pushing an empty or trivial commit. The one-repor |  |
| #93 | f11 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:197 |  | 0 | Agents can change the record that decides whether the verifier may replace sign-offs, and the change merges without Dani |  |
| #91 | f1 | important | docs/claude-code-setup.md:400 | fixed | 0 | The documented take-back can't merge if an action update breaks the gate or review workflows. Those run from 'main', so |  |
| #91 | f2 | important | docs/claude-code-setup.md:421 | fixed | 0 | The recovery steps can leave open PRs red, because 'agent-automerge resume' only re-runs each PR's newest risk-gate run, |  |
| #91 | f3 | important | docs/claude-code-setup.md:418 | fixed | 1 | The recovery steps can let a PR with no review or sign-off merge into 'dev', which is the live checkout. 'agent-automerg |  |
| #91 | - | pre-existing | vendor/lock.json:2 | pre-existing | 0 | The 'note' says vendored skill folders lack 'agents/openai.yaml', but 'impeccable', 'retro' and 'writing-for-agents' have it. Someone updating a skill could treat the file as a stray, or drop it when replacing the folder. Correct the sentence, or remove those files if they shouldn't be there. |  |
| #91 | - | pre-existing | vendor/skills/impeccable/scripts/modern-screenshot.umd.js:1 | pre-existing | 0 | The public repo ships the minified 'modern-screenshot' library without its licence text. It has no licence banner, and neither 'LICENSE' nor 'NOTICE.md' in 'vendor/licenses/pbakaus-impeccable/' covers it, so anyone who clones agent-forge gets it without the notice. Check its upstream licence (the review believes it is MIT) and add that text under 'vendor/licenses/'. |  |
| #90 | - | - | - | clean | - | - |  |
| #90 | - | pre-existing | research/README.md:3 | pre-existing | 0 | The introduction in 'research/README.md' says "The last seven date from 2026-12-18", but the table lists the 2026-12-19, 2026-12-20 and 2026-12-25 notes after those seven. A reader who counts seven rows from the bottom dates the wrong notes to 2026-12-18. The wording was wrong before this PR, which adds two more rows after them. Write "The next seven". |  |
| #90 | - | pre-existing | research/README.md:3 | pre-existing | 0 | 'research/README.md' leaves 'notes/finding-line-readings.md' and 'notes/later-round-review-scope.md' out of both the intro and the table. The dated counts in the intro add up to 24 of the 26 notes. Someone picking background for the verifier from the table never sees these two. Add both to the table and mention them in the intro. |  |
| #89 | f1 | important | review/tests/run-gate-flow.sh:1297 | fixed | 0 | The new same-commit check reads only the templates in '$GATE/../workflows', although the description says it covers ever |  |
| #89 | f2 | important | review/tests/run-gate-flow.sh:1105 | fixed | 1 | The tests in 'run-gate-flow.sh' and 'run-review-flow.sh' no longer notice when an action moves to a different version, i |  |
| #89 | f3 | important | review/tests/run-gate-flow.sh:1304 | fixed | 0 | A leftover 'going_back' entry lets a later PR downgrade that action again without naming it, so the owner gets no flag a |  |
| #88 | f1 | important | evals/reviewer/README.md:92 | fixed | 0 | The documented capture command leaves an untracked row folder in the live checkout, and 'scripts/sync.sh' then stops upd |  |
| #88 | f2 | important | evals/reviewer/replay/scratch-10-settle/about:1 | listed | 0 | No row in the replay table tests settling a new reply. In both scratch PR 10 rows the only reply, on f2, is marked '"new |  |
| #88 | f3 | important | evals/reviewer/README.md:121 | listed | 0 | Filling in an empty 'outcome', as the README asks, can make the totals from 'review/review-tally' wrong. The script coun |  |
| #87 | f1 | important | review/git-guard.sh:797 | fixed | 0 | 'name_of' no longer stops at a new repo, so one loop can use up the shared limit of 100 and leave a later pattern unreso |  |
| #87 | f2 | important | review/git-guard.sh:795 | fixed | 0 | At the 100-folder limit, 'name_of' returns with 'named' still set to a new repo, so a loop can still commit on 'main'. R |  |
| #87 | f3 | important | review/tests/run.sh:163 | fixed | 0 | The shortened timing test in 'run.sh' may still pass on a fast machine after someone removes the limit of 20 variables p |  |
| #87 | f4 | important | review/git-guard.sh:853 | fixed | 0 | A long loop that only lists folders can now get the commit after it refused, although the description says such a loop i |  |
| #87 | f5 | important | review/git-guard.sh:810 | fixed | 0 | A loop over more than 1000 names can still commit on 'main' if the folder has a prefix, such as '"./$d"' or '"../x/$d"'. |  |
| #87 | f6 | important | review/git-guard.sh:988 | fixed | 0 | A branch made in one folder past the limit counts for every such folder, because they all share the tree 'clone ?many'. |  |
| #87 | f7 | important | review/git-guard.sh:796 | fixed | 0 | The guard can refuse a command for too many folders when it goes through only a few dozen several times, because 'patter |  |
| #87 | f8 | important | review/git-guard.sh:799 | fixed | 0 | The new cache in 'name_of' can give an out-of-date answer and let a commit on 'main' through, because it is not cleared |  |
| #87 | f9 | important | review/git-guard.sh:814 | fixed | 0 | After any loop has had a second turn, the guard refuses a later pattern over more than 100 folders that need git, howeve |  |
| #87 | f10 | important | review/git-guard.sh:815 | fixed | 0 | In a new repo without commits on 'main', a pattern over many plain subfolders starts one git process per folder and can |  |
| #87 | f11 | important | review/git-guard.sh:795 | fixed | 0 | 'on_own_branch' reads only the text of 'HEAD', so a loop can commit on 'main' through a branch that is a symbolic ref to |  |
| #87 | - | pre-existing | review/git-guard.sh:798 | pre-existing | 0 | a finding on the guard, see the review of 78a7c7a06818f72ff957fcd5a7853bf59c97e4d0 |  |
| #87 | - | pre-existing | review/git-guard.sh:813 | pre-existing | 0 | a finding on the guard, see the review of 20d290f060cad89f434757abbdba0dd044bfc063 |  |
| #86 | f1 | important | review/agent-repo-setup:706 | fixed | 0 | 'agent-repo-setup' can leave a matrix or reusable-workflow job out of the required checks with no note, so a PR can merg |  |
| #86 | f2 | important | review/agent-repo-setup:703 | fixed | 0 | Re-running 'agent-repo-setup' can remove a required check that works today, because it judges each workflow file alone. |  |
| #86 | f3 | important | review/agent-repo-setup:691 | fixed | 0 | With 'LANG' and 'LC_ALL' unset or 'C', 'agent-repo-setup' reports a valid workflow with any non-ASCII character as inval |  |
| #86 | f4 | important | review/agent-repo-setup:695 | fixed | 0 | 'fits' turns a leading '**/' in a branch filter into a pattern that requires a slash, so '**/*' matches neither 'dev' no |  |
| #86 | f5 | important | review/agent-repo-setup:744 | fixed | 0 | A setup run drops a CI job with a 'paths' or 'paths-ignore' filter from the rulesets, so a PR can merge while that job f |  |
| #86 | f6 | important | review/agent-repo-setup:789 | fixed | 0 | One CI file that can't be read stops 'agent-repo-setup' from creating any ruleset, so 'dev' and the default branch of a |  |
| #86 | f7 | important | review/agent-repo-setup:716 | fixed | 0 | 'agent-repo-setup' reads only 'pull_request' filters, so a re-run can drop a required check that a 'push' trigger report |  |
| #86 | f8 | important | review/agent-repo-setup:686 | fixed | 0 | On macOS, two workflow files whose names differ only in case overwrite each other in '$ci_dir', because the default file |  |
| #86 | - | pre-existing | review/agent-repo-setup:729 | pre-existing | 0 | 'agent-repo-setup' can require a check name that GitHub never reports, because Ruby converts some unquoted job names and ids. For example, with 'name: 1.10', setup requires '1.1' while GitHub reports '1.10', so every PR stays blocked. Ruby also reads 'yes', 'on' and 'no' as booleans. Take names from the YAML nodes as raw text, or list non-string names as unknown. |  |
| #86 | - | pre-existing | review/agent-repo-setup:720 | pre-existing | 0 | 'agent-repo-setup' can require a check that a PR from a fork never gets, and it prints no note about it. For example, with 'on: {push: , pull_request: {paths: [web/**]}}' in a public repo, a fork PR that changes only 'docs/' can't merge. Print a note that names these jobs, at least for public repos. |  |
| #86 | - | pre-existing | review/agent-repo-setup:684 | pre-existing | 0 | 'agent-repo-setup' reads workflows only from the default branch, while 'pull_request' runs use the PR's own version, so the 'dev' ruleset can require a check that PRs into 'dev' never report. For example, a job renamed or given a 'paths' filter on 'dev' but not on 'main' stays required under its old form, and PRs that don't report it stay blocked. The new advice to remove a filter also has no effect until that edit reaches the default branch. Also read 'dev''s workflows for the 'dev' ruleset, or say in the note to merge the change into the default branch first. |  |
| #86 | - | pre-existing | review/agent-repo-setup:684 | pre-existing | 0 | 'agent-repo-setup' works out the checks for 'dev' from the default branch's workflow files, so it can require a check that 'dev' no longer reports. For example, if 'dev' renames job 'test' to 'unit' while 'main' has the old file, PRs into 'dev' wait for 'test' indefinitely. Read 'dev''s files for the 'dev' ruleset, or report where the two branches differ. |  |
| #86 | - | pre-existing | review/agent-repo-setup:685 | pre-existing | 0 | see the review of 4e82ff751cd5bc020c2b1a505592ebaee5bf77eb |  |
| #86 | - | pre-existing | review/agent-repo-setup:684 | pre-existing | 0 | see the review of d1ecc406e2db0aafd54e36375910162378e93d7a |  |
| #111 | f1 | important | review/agent-repo-setup:145 | fixed | 0 | '--update' can overwrite a repo's own 'REVIEW.md' with the starter and save no copy under 'agent-gate-removed/'. This ha |  |
| #111 | - | pre-existing | review/agent-repo-setup:221 | pre-existing | 0 | A setup run can commit a cut-off gate script to the setup PR, or to 'main' with '--create'. 'install_templates' loses a failed 'cp' unless it is for the last file in the loop. For example, a full disk leaves a partial '.github/agent-gate/apply', a later copy succeeds or is skipped, and 'git add' takes the partial file. End the 'cp' line with '// return'. |  |
| #110 | f1 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:489 | fixed | 0 | PR B's 'containers' job would likely exceed its 14-minute limit, so 'check' would stay red. Task 11 makes 'run-guard-che |  |
| #110 | f2 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:220 | fixed | 0 | PR A can't be built in the order given, because Task 2 and Task 3 use 'run-setup-cases' before Task 4 creates it. Task 2 |  |
| #110 | f3 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:97 | fixed | 0 | The full check would be red because the table for 'scripts.tsv' leaves out 'review-only-rules.sh', 'model-call.sh', 'rep |  |
| #110 | f4 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:505 | fixed | 0 | The exceptions that Task 10b adds would turn the guard comparison red as dead lines. Task 10b puts the header-named comm |  |
| #110 | f5 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:541 | fixed | 0 | Task 12 can still publish an open way past the guard in the public tally, because it withholds a pre-existing finding's |  |
| #110 | f6 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:188 | fixed | 0 | '--since' doesn't count '.github/workflows/ci.yml', so a PR that only changes how CI splits the '--runners' is never exe |  |
| #110 | f7 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:227 | fixed | 0 | No step in Task 7 runs '--update', so 'listed.tsv' and the 'calls' numbers stay as they were before the fixes, although |  |
| #110 | f8 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:548 | fixed | 0 | Task 12 can still publish a working way past the guard in the public tally, because it removes the text only from pre-ex |  |
| #110 | f9 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:430 | fixed | 0 | Task 8 commits the trial generators unchanged, before Task 9 Step 3 takes out the forms that the guard lets through. A g |  |
| #110 | f10 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:509 | fixed | 0 | 'check --texts' can pass while the push still publishes a bypass, because it doesn't read the content of earlier commits |  |
| #110 | f11 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:402 | fixed | 0 | The guard comparison's image probably won't build, because 'verify-run image' returns a bare 'sha256:' id. BuildKit read |  |
| #110 | f12 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:512 | listed, fixed | 0 | An accepted guard exception turns 'check --texts' red. 'texts.py' reads the command in the '.tsv' cell of 'exceptions.ts |  |
| #110 | f13 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:255 |  | 0 | Following the tasks in order publishes the withheld 'review-read' fault before it is fixed. Task 3 Step 3 pushes and ope |  |

## PRs

| PR | most rounds | held | never posted | notes | no review | reviews |
| --- | --- | --- | --- | --- | --- | --- |
| #85 | 0 | no | 0 | 5 | no | 1 |
| #84 | 0 | no | 0 | 3 | no | 1 |
| #83 | 0 | no | 0 | 2 | no | 1 |
| #82 | 2 | yes | 0 | 3 | no | 9 |
| #81 | 0 | no | 0 | 4 | no | 1 |
| #80 | 0 | no | 0 | 3 | no | 1 |
| #78 | 3 | yes | 0 | 2 | no | 7 |
| #77 | 2 | yes | 0 | 1 | no | 12 |
| #76 | 0 | no | 0 | 0 | no | 1 |
| #75 | 0 | no | 0 | 2 | no | 1 |
| #74 | 0 | no | 0 | 3 | no | 3 |
| #73 | 0 | no | 0 | 2 | no | 2 |
| #71 | 0 | no | 0 | 2 | no | 1 |
| #70 | 0 | no | 0 | 6 | no | 4 |
| #69 | 0 | no | 0 | 1 | no | 2 |
| #67 | 0 | no | 0 | 2 | no | ? |
| #66 | 0 | no | 0 | 0 | signed off | ? |
| #65 | 0 | yes | 0 | 4 | no | ? |
| #64 | 0 | no | 0 | 3 | no | ? |
| #63 | 0 | no | 0 | 5 | no | ? |
| #62 | 0 | no | 0 | 5 | no | ? |
| #61 | 1 | yes | 0 | 3 | no | ? |
| #59 | 0 | no | 0 | 0 | no | ? |
| #58 | 0 | no | 0 | 0 | signed off | ? |
| #57 | 0 | no | 0 | 2 | no | ? |
| #56 | 0 | no | 0 | 2 | no | ? |
| #54 | 0 | no | 0 | 1 | no | ? |
| #52 | 0 | no | 0 | 0 | signed off | ? |
| #51 | 0 | no | 0 | 0 | signed off | ? |
| #109 | 1 | no | 0 | 4 | no | 3 |
| #108 | 1 | no | 0 | 2 | no | 6 |
| #107 | 0 | no | 0 | 3 | no | 2 |
| #105 | 0 | no | 0 | 3 | no | 4 |
| #103 | 0 | no | 0 | 4 | no | 2 |
| #102 | 0 | no | 0 | 1 | no | 4 |
| #101 | 0 | no | 0 | 4 | no | 1 |
| #100 | 0 | no | 0 | 2 | no | 4 |
| #99 | 0 | yes | 0 | 1 | no | 2 |
| #98 | 0 | no | 0 | 3 | no | 4 |
| #96 | 0 | no | 0 | 3 | no | 1 |
| #95 | 0 | yes | 0 | 2 | no | 1 |
| #94 | 1 | no | 0 | 5 | no | 4 |
| #93 | 0 | no | 0 | 2 | no | 4 |
| #91 | 1 | no | 0 | 2 | no | 5 |
| #90 | 0 | no | 0 | 3 | no | 2 |
| #89 | 1 | no | 0 | 2 | no | 4 |
| #88 | 0 | no | 0 | 1 | no | 2 |
| #87 | 0 | no | 0 | 1 | no | 5 |
| #86 | 0 | no | 0 | 5 | no | 5 |
| #111 | 0 | no | 0 | 4 | no | 2 |
| #110 | 0 | no | 0 | 4 | no | 4 |

Totals: 51 PRs. Findings: 175 fixed (0 by reply), 2 wrong, 8 intentional, 0 dismissed by the author, 0 didn't matter, 44 left for the owner, 13 listed (6 fixed later). PRs by the most rounds on a finding: 42 at 0, 6 at 1, 2 at 2, 1 at 3 or more. PRs held: 7. Withdrawn on a reply: 10 (0 agreed). Dismissed by the author: 0 (0 agreed). Signed off with no review: 4. Merged with no review and no sign-off: 0. Findings never posted: 0. Nits and Pre-existing notes: 127. Reverts among the 89 merged PRs read: 0. Later fixes: 3.

No record: #49, #48, #47, #46, #44, #43, #41, #40, #39, #38, #37, #36, #35, #33, #31, #29, #28, #27, #25, #24, #23, #21, #20, #19, #18, #16, #15, #13, #11, #10, #9, #7, #6, #5, #4, #3, #2, #1

Candidates for the eval: #105, #102, #100, #98, #96, #87, #86

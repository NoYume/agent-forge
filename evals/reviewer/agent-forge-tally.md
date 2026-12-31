Review tally of NoYume/agent-forge: what happened to each finding the review posted or listed on a PR merged into dev, read from the review's records.

## Findings

| PR | finding | severity | where | outcome | rounds | text | yours |
| --- | --- | --- | --- | --- | --- | --- | --- |
| #85 | - | - | - | clean | - | - |  |
| #85 | - | pre-existing | review/agent-repo-setup:672 | pre-existing | 0 | see the review of 192eccc985eb15cf00513f24d63cb631f5912cb3 |  |
| #85 | - | pre-existing | review/agent-repo-setup:677 | pre-existing | 0 | see the review of 192eccc985eb15cf00513f24d63cb631f5912cb3 |  |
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
| #82 | f32 | important | review/git-guard.sh:690 | intentional | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/82#discussion_r5043897563) |  |
| #82 | f33 | important | review/git-guard.sh:78 | intentional | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/82#discussion_r5043897741) |  |
| #82 | f34 | important | review/git-guard.sh:1389 | fixed | 0 | A push to 'main' that 'dev' refuses now gets through: 'B=main; C='git push origin $B'; eval "true; $C"'. The guard store |  |
| #82 | f35 | important | review/git-guard.sh:706 | fixed | 0 | A '+=' that never reaches the shell's variable can hide a push to 'main', such as 'B=main; (B+=-old; echo "$B"); git pus |  |
| #82 | f36 | important | review/git-guard.sh:1397 | fixed | 0 | 'fill_text' lets a push to 'main' through that 'dev' refuses, because it fills in a line that is only '$A' with the oute |  |
| #82 | f37 | important | review/git-guard.sh:616 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/82#discussion_r5050914374) |  |
| #82 | - | pre-existing | review/git-guard.sh:246 | pre-existing | 0 | see the review of 2e1891f1d2827e27df319794b166b50f2b365592 |  |
| #82 | - | pre-existing | review/git-guard.sh:1252 | pre-existing | 0 | see the review of 2ce8157dadaa910ddad00ebb5edd97aaa293d402 |  |
| #82 | - | pre-existing | review/git-guard.sh:509 | pre-existing | 0 | see the review of 2ce8157dadaa910ddad00ebb5edd97aaa293d402 |  |
| #82 | - | pre-existing | review/git-guard.sh:94 | pre-existing | 0 | see the review of 2ce8157dadaa910ddad00ebb5edd97aaa293d402 |  |
| #82 | - | pre-existing | review/git-guard.sh:1130 | pre-existing | 0 | see the review of 2e1891f1d2827e27df319794b166b50f2b365592 |  |
| #81 | - | - | - | clean | - | - |  |
| #81 | - | pre-existing | review/templates/agent-repo/.github/agent-gate/checks:107 | pre-existing | 0 | see the review of 57ce07548249b69abef20a90a088db0c447adb63 |  |
| #80 | - | - | - | clean | - | - |  |
| #80 | - | pre-existing | review/templates/agent-repo/.github/agent-gate/review-rerun:118 | pre-existing | 0 | see the review of b11427e74f70eab071d347e696c9827b934c5a9a |  |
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
| #77 | f10 | important | review/git-guard.sh:285 | intentional | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/77#discussion_r5032308273) |  |
| #77 | f11 | important | review/git-guard.sh:911 | fixed | 1 | 'judge' still allows 'env -S' after a word it can't fill, because it reads that word again with 'sets=0' and clears 'run |  |
| #77 | f12 | important | review/git-guard.sh:247 | fixed | 0 | 'names_one' misses an 'env -S' that a backslash-newline splits, because it deletes the backslash but keeps the newline. |  |
| #77 | f13 | important | review/git-guard.sh:920 | fixed | 0 | 'judge' keeps 'runner' after a backtick word, so it reads the options of the command inside as options of 'env', 'sudo' |  |
| #77 | f14 | important | review/git-guard.sh:943 | fixed | 0 | 'judge' and 'names_one' miss 'env -S' when an empty variable or substitution is glued to the option. With 'X' unset, 'en |  |
| #77 | f15 | important | review/git-guard.sh:936 |  | 2 | see [its thread](https://github.com/NoYume/agent-forge/pull/77#discussion_r5033703965) |  |
| #77 | f16 | important | review/git-guard.sh:888 | intentional | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/77#discussion_r5033704233) |  |
| #77 | f17 | important | review/git-guard.sh:884 | fixed | 0 | The 'part' pattern in 'may_be_split' reads '$1S' as one variable name, so it leaves only '-' from '-$1S'. 'env -$1S 'git |  |
| #77 | f18 | important | review/git-guard.sh:372 | fixed | 0 | 'close_it' replaces a '$( )' of 200 characters or more with a bare '$()', so 'may_be_split' can't see an '-S' that it pr |  |
| #77 | f19 | important | review/git-guard.sh:410 | fixed | 0 | The fix for quotes after a variable misses a closing single quote, which doesn't call 'end_name'. On a feature branch, ' |  |
| #77 | f20 | important | review/git-guard.sh:1002 | fixed | 0 | The line-by-line fallback in 'judge_text' never judges a split push whole when it follows a comment that ends in a backs |  |
| #77 | f21 | important | review/git-guard.sh:1002 | fixed | 0 | The fallback in 'judge_text' judges all unjoined lines before the joined ones, although 'cd' and checkout state carries |  |
| #77 | f22 | important | review/git-guard.sh:987 | intentional | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/77#discussion_r5034031279) |  |
| #77 | f23 | important | review/git-guard.sh:909 | intentional | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/77#discussion_r5034031483) |  |
| #77 | f24 | important | review/git-guard.sh:438 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/77#discussion_r5034281522) |  |
| #77 | f25 | important | review/git-guard.sh:425 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/77#discussion_r5034281738) |  |
| #77 | - | pre-existing | review/git-guard.sh:945 | pre-existing | 0 | see the review of ac288c3b6666a669320d9ae8d4ff4f24c66301fe |  |
| #77 | - | pre-existing | review/git-guard.sh:233 | pre-existing | 0 | see the review of 5affc39a3710bf9a3ec00c30871c79d17b128029 |  |
| #77 | - | pre-existing | review/git-guard.sh:284 | pre-existing | 0 | see the review of 7280a30251ae716938d8c65ccd39e7f3fe4be2e9 |  |
| #77 | - | pre-existing | review/git-guard.sh:940 | pre-existing | 0 | see the review of f554545a78792177016fe78c5370926339a34fb0 |  |
| #77 | - | pre-existing | review/git-guard.sh:279 | pre-existing | 0 | see the review of edf5ab7cea1b92e28f4089ef2a6af9933b7ee631 |  |
| #77 | - | pre-existing | review/git-guard.sh:301 | pre-existing | 0 | see the review of 5affc39a3710bf9a3ec00c30871c79d17b128029 |  |
| #77 | - | pre-existing | review/git-guard.sh:264 | pre-existing | 0 | see the review of f554545a78792177016fe78c5370926339a34fb0 |  |
| #77 | - | pre-existing | review/git-guard.sh:269 | pre-existing | 0 | see the review of ac288c3b6666a669320d9ae8d4ff4f24c66301fe |  |
| #77 | - | pre-existing | review/git-guard.sh:279 | pre-existing | 0 | see the review of f554545a78792177016fe78c5370926339a34fb0 |  |
| #77 | - | pre-existing | review/git-guard.sh:976 | pre-existing | 0 | see the review of 4bb2e18500b42229f16513234b5fe32e3fb34a6e |  |
| #77 | - | pre-existing | review/git-guard.sh:940 | pre-existing | 0 | see the review of 4bb2e18500b42229f16513234b5fe32e3fb34a6e |  |
| #77 | - | pre-existing | review/git-guard.sh:907 | pre-existing | 0 | see the review of 8ad2394e711a1b2817d430984ead083e9e376c57 |  |
| #77 | - | pre-existing | review/git-guard.sh:274 | pre-existing | 0 | see the review of 8ad2394e711a1b2817d430984ead083e9e376c57 |  |
| #76 | f1 | important | review/git-guard.sh:264 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/76#discussion_r5030511408) |  |
| #76 | f2 | important | review/git-guard.sh:902 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/76#discussion_r5030511599) |  |
| #76 | f3 | important | review/git-guard.sh:611 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/76#discussion_r5030511799) |  |
| #76 | f4 | important | review/git-guard.sh:264 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/76#discussion_r5030512006) |  |
| #75 | f1 | important | review/git-guard.sh:290 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/75#discussion_r5030183261) |  |
| #75 | f2 | important | review/git-guard.sh:290 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/75#discussion_r5030183401) |  |
| #75 | f3 | important | review/git-guard.sh:867 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/75#discussion_r5030183540) |  |
| #75 | - | pre-existing | review/git-guard.sh:898 | pre-existing | 0 | see the review of 735ac104415d7eb05089dda2afcd686a79e8869a |  |
| #74 | f1 | important | review/git-guard.sh:826 | fixed | 0 | A commit on a new clone's 'main' can still pass after 'mkdir' runs from outside the target's parent folder. In 'git clon |  |
| #74 | f2 | important | review/git-guard.sh:589 | fixed | 0 | With two or more clones, 'look' keys a checkout by the current folder ('clone $1'), so a move back to 'main' from a subf |  |
| #74 | f3 | important | review/git-guard.sh:657 | fixed | 0 | 'judge_checkout' now refuses a valid commit after 'git switch' to a branch or tag with a dot in its name in a new clone. |  |
| #74 | f4 | important | review/git-guard.sh:? | fixed | 0 | 'in_a_clone' trusts a recorded clone folder before it checks 'is_dir', so a clone that fails or is skipped still sets th |  |
| #74 | f5 | important | review/git-guard.sh:? | fixed | 0 | 'judge' now stores an assignment that follows 'sudo', 'timeout', 'nice' and the like, although the shell's own variable |  |
| #74 | f6 | important | review/git-guard.sh:289 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/74#discussion_r5029739630) |  |
| #74 | f7 | important | review/git-guard.sh:573 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/74#discussion_r5029739779) |  |
| #74 | f8 | important | review/git-guard.sh:878 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/74#discussion_r5029739962) |  |
| #74 | f9 | important | review/git-guard.sh:554 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/74#discussion_r5029740157) |  |
| #74 | f10 | important | review/git-guard.sh:573 | listed | 0 | see the review of 23fbc336a351da8e6b6d43aba12866331f0dc331 |  |
| #74 | - | pre-existing | review/git-guard.sh:846 | pre-existing | 0 | see the review of bf189de9b801adb0234a79df2c6a3b3f549d5d11 |  |
| #74 | - | pre-existing | review/git-guard.sh:692 | pre-existing | 0 | see the review of 2a42b00f0fd17065580576a1aa2818b9122ba09c |  |
| #74 | - | pre-existing | review/git-guard.sh:657 | pre-existing | 0 | see the review of bf189de9b801adb0234a79df2c6a3b3f549d5d11 |  |
| #74 | - | pre-existing | review/git-guard.sh:309 | pre-existing | 0 | see the review of 23fbc336a351da8e6b6d43aba12866331f0dc331 |  |
| #74 | - | pre-existing | review/git-guard.sh:559 | pre-existing | 0 | see the review of 2a42b00f0fd17065580576a1aa2818b9122ba09c |  |
| #74 | - | pre-existing | review/git-guard.sh:842 | pre-existing | 0 | see the review of bf189de9b801adb0234a79df2c6a3b3f549d5d11 |  |
| #74 | - | pre-existing | review/git-guard.sh:877 | pre-existing | 0 | see the review of 2a42b00f0fd17065580576a1aa2818b9122ba09c |  |
| #74 | - | pre-existing | review/git-guard.sh:158 | pre-existing | 0 | see the review of bf189de9b801adb0234a79df2c6a3b3f549d5d11 |  |
| #73 | f1 | important | review/git-guard.sh:834 | fixed | 0 | A 'trap' that starts with '--' is not checked. The new 'trap' case judges only '${words[k+1]}', which is '--' for 'trap |  |
| #73 | f2 | important | review/git-guard.sh:864 | fixed | 0 | Text that can't be read as shell is judged line by line, so a command split over lines is missed. Only lines matching 'g |  |
| #73 | f3 | important | review/git-guard.sh:776 | fixed | 0 | 'clone_branch' is one global shared by all clones in the command and is never reset. 'git clone -b fix/x u r1 && git clo |  |
| #73 | f4 | important | review/git-guard.sh:843 |  | 0 | see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #73 | f5 | important | review/git-guard.sh:656 |  | 0 | see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #73 | f6 | important | review/git-guard.sh:884 |  | 0 | see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #73 | f7 | important | review/git-guard.sh:873 |  | 0 | see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #73 | f8 | important | review/git-guard.sh:526 |  | 0 | see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #73 | - | pre-existing | review/git-guard.sh:280 | pre-existing | 0 | see the review of de3ca9d3c8ad9e5cf3bf54d1f687430b3ad578f3 |  |
| #71 | - | - | - | clean | - | - |  |
| #71 | - | pre-existing | .github/agent-gate/review-read:68 | pre-existing | 0 | see the review of 3e85904a810e82e2df62389f789adcf831e41d29 |  |
| #70 | f1 | important | review/git-guard.sh:478 | fixed | 0 | 'change_folder' keeps a missing folder as 'here' when '&&' joins the 'cd', so 'look()' finds no repo and the branch is e |  |
| #70 | f2 | important | review/git-guard.sh:761 | fixed | 0 | A nested command that can't be read to its end is allowed instead of refused. 'judge_text' returns 'judge''s status, but |  |
| #70 | f3 | important | review/git-guard.sh:327 | fixed | 0 | Command substitutions in the body of an unquoted heredoc are never judged. 'read_heredocs' skips the body, and 'is_run' |  |
| #70 | f4 | important | review/git-guard.sh:589 | fixed | 0 | The hook-skip check misses short abbreviations of '--no-verify'. Only '--no-veri*' is caught, in 'judge_commit', 'judge_ |  |
| #70 | f5 | important | review/git-guard.sh:499 | fixed | 0 | A 'git init' or 'git worktree add' anywhere in the command turns on 'new_folder' for the whole command, and that stops t |  |
| #70 | f6 | important | review/git-guard.sh:84 | fixed | 0 | The 'gh api' settings check handles a double-quoted method but not a single-quoted one. 'write_method' accepts '[[:space |  |
| #70 | f7 | important | review/git-guard.sh:790 | fixed | 0 | A push of main or a commit on main gets through when the command text is only echoed, piped, assigned or written to a fi |  |
| #70 | f8 | important | review/git-guard.sh:276 | fixed | 0 | A script written by a heredoc and then run is not judged when its file name is followed by another redirect, or when 'te |  |
| #70 | f9 | important | review/git-guard.sh:334 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/70#discussion_r5028388256) |  |
| #70 | - | pre-existing | review/git-guard.sh:699 | pre-existing | 0 | see the review of 2cb4528478d4c616e761b7d8212e887279d0093c |  |
| #70 | - | pre-existing | review/git-guard.sh:236 | pre-existing | 0 | see the review of 1659441835db1d8693c049d0010d06910eeb8261 |  |
| #70 | - | pre-existing | review/git-guard.sh:236 | pre-existing | 0 | see the review of 2cb4528478d4c616e761b7d8212e887279d0093c |  |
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
| #114 | - | - | - | clean | - | - |  |
| #111 | f1 | important | review/agent-repo-setup:145 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/111#discussion_r5071575628) |  |
| #111 | - | pre-existing | review/agent-repo-setup:221 | pre-existing | 0 | see the review of 201f65c1ffe99732ddae5514a6b48138bd29ebee |  |
| #110 | f1 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:489 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066416836) |  |
| #110 | f2 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:220 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066416888) |  |
| #110 | f3 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:97 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066416927) |  |
| #110 | f4 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:505 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066416977) |  |
| #110 | f5 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:541 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066417040) |  |
| #110 | f6 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:188 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066417075) |  |
| #110 | f7 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:227 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066474599) |  |
| #110 | f8 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:548 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066517885) |  |
| #110 | f9 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:430 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066517933) |  |
| #110 | f10 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:509 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066517986) |  |
| #110 | f11 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:402 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066518036) |  |
| #110 | f12 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:512 | listed, fixed | 0 | see the review of af996bc1ad87187a18a447bd7580dbcb6ddb29aa |  |
| #110 | f13 | important | docs/superpowers/plans/2026-12-27-lint-loop.md:255 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/110#discussion_r5066570740) |  |
| #109 | f1 | important | research/notes/lint-loop-guard-comparison.md:89 | fixed | 1 | see [its thread](https://github.com/NoYume/agent-forge/pull/109#discussion_r5065948460) |  |
| #108 | f1 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:174 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5065323326) |  |
| #108 | f2 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:176 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5065323373) |  |
| #108 | f3 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:85 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5065323417) |  |
| #108 | f4 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:92 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5065323461) |  |
| #108 | f5 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:198 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5065323509) |  |
| #108 | f6 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:176 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5065323539) |  |
| #108 | f7 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:179 | fixed | 1 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5065361953) |  |
| #108 | f8 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:196 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5066008482) |  |
| #108 | f9 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:92 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5066008541) |  |
| #108 | f10 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:173 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5066033636) |  |
| #108 | f11 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:208 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5066033685) |  |
| #108 | f12 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:128 |  | 1 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5066058496) |  |
| #108 | f13 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:106 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5066090118) |  |
| #108 | f14 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:198 | listed, fixed | 0 | see the review of 6d1317aadfc203839fa27dde915ad31200b9e2bd |  |
| #108 | f15 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:210 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5066090160) |  |
| #108 | f16 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:204 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/108#discussion_r5066090210) |  |
| #108 | f17 | important | docs/superpowers/specs/2026-12-27-lint-loop-design.md:96 | listed | 0 | see the review of 80cb318bbac7b19fea061278270e12bb703b9b7a |  |
| #108 | - | pre-existing | review/templates/agent-repo/.github/agent-gate/review-read:369 | pre-existing | 0 | see the review of 17b74c359110c4b56d4ca16565a443a5bac56000 |  |
| #107 | f1 | important | docs/claude-code-setup.md:620 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/107#discussion_r5064683998) |  |
| #107 | - | pre-existing | docs/claude-code-setup.md:625 | pre-existing | 0 | see the review of 68cf300fa96c8752c63c9908e069924b4f840283 |  |
| #107 | - | pre-existing | settings/claude.json:16 | pre-existing | 0 | see the review of cda29ebc1e4a0bede04bae7ae0c4c4c4d8a6f420 |  |
| #105 | f1 | important | review/git-guard.sh:1520 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/105#discussion_r5063710464) |  |
| #105 | f2 | important | review/git-guard.sh:863 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/105#discussion_r5063710505) |  |
| #105 | f3 | important | review/tests/run-verify.sh:825 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/105#discussion_r5063710557) |  |
| #105 | f4 | important | review/git-guard.sh:194 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/105#discussion_r5064043967) |  |
| #105 | - | pre-existing | review/git-guard.sh:1676 | pre-existing | 0 | see the review of 6458837148ed961a6c5e1bbb7b558fc4829f0dff |  |
| #105 | - | pre-existing | review/git-guard.sh:194 | pre-existing | 0 | see the review of e573da41607e5ca34c9c47aec32bccd07797ce85 |  |
| #105 | - | pre-existing | review/git-guard.sh:1651 | pre-existing | 0 | see the review of e85cf580106f82393f0cc87d401ce75c662342fe |  |
| #105 | - | pre-existing | review/git-guard.sh:1651 | pre-existing | 0 | see the review of 0af90fc1ae0bab49681e26a75cc806220df63932 |  |
| #103 | f1 | important | review/verify-tally:234 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/103#discussion_r5059769735) |  |
| #102 | f1 | important | review/git-guard.sh:1315 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5059405000) |  |
| #102 | f2 | important | review/git-guard.sh:1295 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5059405066) |  |
| #102 | f3 | important | review/git-guard.sh:958 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5059405130) |  |
| #102 | f4 | important | review/git-guard.sh:1345 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5059405188) |  |
| #102 | f5 | important | review/git-guard.sh:1406 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5060901050) |  |
| #102 | f6 | important | review/git-guard.sh:1278 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5060901153) |  |
| #102 | f7 | important | review/git-guard.sh:1499 | listed | 0 | see the review of c5140abdcc56d30669ffe49d904d2ee2b668e658 |  |
| #102 | f8 | important | review/git-guard.sh:1441 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5061013697) |  |
| #102 | f9 | important | review/git-guard.sh:189 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5061013835) |  |
| #102 | f10 | important | review/git-guard.sh:744 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5061013978) |  |
| #102 | f11 | important | review/git-guard.sh:1413 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5061831661) |  |
| #102 | f12 | important | review/git-guard.sh:789 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5061831706) |  |
| #102 | f13 | important | review/git-guard.sh:670 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5061831769) |  |
| #102 | f14 | important | review/git-guard.sh:535 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/102#discussion_r5061831848) |  |
| #102 | - | pre-existing | review/git-guard.sh:138 | pre-existing | 0 | see the review of bef093ed13c278b5a11e279ceb8b69ad84cd0efd |  |
| #102 | - | pre-existing | review/git-guard.sh:189 | pre-existing | 0 | see the review of c5140abdcc56d30669ffe49d904d2ee2b668e658 |  |
| #102 | - | pre-existing | review/git-guard.sh:744 | pre-existing | 0 | see the review of c5140abdcc56d30669ffe49d904d2ee2b668e658 |  |
| #102 | - | pre-existing | review/git-guard.sh:1041 | pre-existing | 0 | see the review of c5140abdcc56d30669ffe49d904d2ee2b668e658 |  |
| #101 | - | - | - | clean | - | - |  |
| #100 | f1 | important | review/agent-repo-setup:572 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/100#discussion_r5059063474) |  |
| #100 | f2 | important | review/agent-repo-setup:900 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/100#discussion_r5059323567) |  |
| #100 | f3 | important | review/agent-repo-setup:207 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/100#discussion_r5059323733) |  |
| #100 | f4 | important | review/agent-repo-setup:920 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/100#discussion_r5059727329) |  |
| #100 | - | pre-existing | review/agent-repo-setup:1022 | pre-existing | 0 | see the review of 57dc88b9b79c185c2af0bf6c1b7de86fe99a646f |  |
| #100 | - | pre-existing | review/agent-repo-setup:883 | pre-existing | 0 | see the review of 50f7988488319de1dfa9d1dd2bb062df236c6e7c |  |
| #100 | - | pre-existing | review/agent-repo-setup:897 | pre-existing | 0 | see the review of 423a95bde4a6f1e7330bf81ecb75149793cec7d5 |  |
| #100 | - | pre-existing | review/agent-repo-setup:864 | pre-existing | 0 | see the review of 62175e80ba2dfdd8f57cb3e4570f7c2dd3fae7f8 |  |
| #100 | - | pre-existing | review/agent-repo-setup:214 | pre-existing | 0 | see the review of 62175e80ba2dfdd8f57cb3e4570f7c2dd3fae7f8 |  |
| #99 | f1 | important | settings/claude.json:13 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/99#discussion_r5058953109) |  |
| #99 | f2 | important | docs/claude-code-setup.md:569 | wrong | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/99#discussion_r5058977437) |  |
| #98 | f1 | important | review/git-guard.sh:102 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/98#discussion_r5058318277) |  |
| #98 | f2 | important | review/git-guard.sh:88 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/98#discussion_r5058386635) |  |
| #98 | f3 | important | review/git-guard.sh:128 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/98#discussion_r5058386687) |  |
| #98 | f4 | important | review/git-guard.sh:160 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/98#discussion_r5058512149) |  |
| #98 | f5 | important | review/git-guard.sh:130 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/98#discussion_r5058512194) |  |
| #98 | f6 | important | review/git-guard.sh:129 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/98#discussion_r5058589426) |  |
| #98 | f7 | important | review/git-guard.sh:132 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/98#discussion_r5058589475) |  |
| #98 | - | pre-existing | review/git-guard.sh:123 | pre-existing | 0 | see the review of 22325943ee98d452aa9c30227c7ed7b2c81bf9be |  |
| #98 | - | pre-existing | review/git-guard.sh:140 | pre-existing | 0 | see the review of 8f849ceead231a76efecb42fb81b999515e93f21 |  |
| #98 | - | pre-existing | review/git-guard.sh:127 | pre-existing | 0 | see the review of a72015e9a620c254038bfd784c0ab26f3ef57759 |  |
| #98 | - | pre-existing | review/git-guard.sh:127 | pre-existing | 0 | see the review of 8f849ceead231a76efecb42fb81b999515e93f21 |  |
| #98 | - | pre-existing | review/git-guard.sh:140 | pre-existing | 0 | see the review of 22325943ee98d452aa9c30227c7ed7b2c81bf9be |  |
| #98 | - | pre-existing | review/git-guard.sh:115 | pre-existing | 0 | see the review of a72015e9a620c254038bfd784c0ab26f3ef57759 |  |
| #98 | - | pre-existing | review/git-guard.sh:117 | pre-existing | 0 | see the review of 3d2bb60b19d4fe83dcd697721dd8703d5130e07a |  |
| #98 | - | pre-existing | review/git-guard.sh:133 | pre-existing | 0 | see the review of 22325943ee98d452aa9c30227c7ed7b2c81bf9be |  |
| #98 | - | pre-existing | review/git-guard.sh:109 | pre-existing | 0 | see the review of 3d2bb60b19d4fe83dcd697721dd8703d5130e07a |  |
| #96 | - | - | - | clean | - | - |  |
| #96 | - | pre-existing | review/agent-repo-setup:543 | pre-existing | 0 | see the review of 270ae87259248c73226488069d3116bebe998254 |  |
| #96 | - | pre-existing | review/agent-repo-setup:802 | pre-existing | 0 | see the review of 270ae87259248c73226488069d3116bebe998254 |  |
| #95 | f1 | important | review/templates/agent-repo/.github/agent-gate/gather:197 | wrong | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/95#discussion_r5055412423) |  |
| #94 | f1 | important | docs/superpowers/plans/2026-12-25-verifier.md:292 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054791940) |  |
| #94 | f2 | important | docs/superpowers/plans/2026-12-25-verifier.md:350 | fixed | 1 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054792053) |  |
| #94 | f3 | important | docs/superpowers/plans/2026-12-25-verifier.md:350 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054792150) |  |
| #94 | f4 | important | docs/superpowers/plans/2026-12-25-verifier.md:201 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054792243) |  |
| #94 | f5 | important | docs/superpowers/plans/2026-12-25-verifier.md:297 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054792355) |  |
| #94 | f6 | important | docs/superpowers/plans/2026-12-25-verifier.md:297 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054792451) |  |
| #94 | f7 | important | docs/superpowers/plans/2026-12-25-verifier.md:355 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054792532) |  |
| #94 | f8 | important | docs/superpowers/plans/2026-12-25-verifier.md:364 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054792635) |  |
| #94 | f9 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:200 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054792749) |  |
| #94 | f10 | important | docs/superpowers/plans/2026-12-25-verifier.md:296 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054792822) |  |
| #94 | f11 | important | docs/superpowers/plans/2026-12-25-verifier.md:294 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054888149) |  |
| #94 | f12 | important | docs/superpowers/plans/2026-12-25-verifier.md:341 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054888251) |  |
| #94 | f13 | important | docs/superpowers/plans/2026-12-25-verifier.md:322 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5054888350) |  |
| #94 | f14 | important | docs/superpowers/plans/2026-12-25-verifier.md:201 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5055010695) |  |
| #94 | f15 | important | docs/superpowers/plans/2026-12-25-verifier.md:305 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5055010844) |  |
| #94 | f16 | important | docs/superpowers/plans/2026-12-25-verifier.md:298 | listed, fixed | 0 | see the review of 281b537349a2e7c0c71ac49f41fc244ce9f3a74a |  |
| #94 | f17 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:84 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/94#discussion_r5055084050) |  |
| #94 | f18 | important | docs/superpowers/plans/2026-12-25-verifier.md:167 | listed | 0 | see the review of 360ee592837d3eee40360e9d7a2718d50486c262 |  |
| #94 | - | pre-existing | review/git-guard.sh:90 | pre-existing | 0 | see the review of 281b537349a2e7c0c71ac49f41fc244ce9f3a74a |  |
| #93 | f1 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:179 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/93#discussion_r5054526099) |  |
| #93 | f2 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:98 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/93#discussion_r5054526170) |  |
| #93 | f3 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:219 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/93#discussion_r5054526239) |  |
| #93 | f4 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:78 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/93#discussion_r5054526316) |  |
| #93 | f5 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:74 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/93#discussion_r5054526377) |  |
| #93 | f6 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:88 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/93#discussion_r5054551041) |  |
| #93 | f7 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:82 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/93#discussion_r5054589507) |  |
| #93 | f8 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:129 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/93#discussion_r5054618941) |  |
| #93 | f9 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:186 | listed, fixed | 0 | see the review of 0c11e6d946aa9fbfd714c5bd14fdd515d340befb |  |
| #93 | f10 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:84 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/93#discussion_r5054619016) |  |
| #93 | f11 | important | docs/superpowers/specs/2026-12-25-verifier-design.md:197 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/93#discussion_r5054619082) |  |
| #91 | f1 | important | docs/claude-code-setup.md:400 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/91#discussion_r5053781534) |  |
| #91 | f2 | important | docs/claude-code-setup.md:421 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/91#discussion_r5053860925) |  |
| #91 | f3 | important | docs/claude-code-setup.md:418 | fixed | 1 | see [its thread](https://github.com/NoYume/agent-forge/pull/91#discussion_r5053894309) |  |
| #91 | - | pre-existing | vendor/lock.json:2 | pre-existing | 0 | see the review of f660f8c30a27c554740ddf470d5c0755eff52148 |  |
| #91 | - | pre-existing | vendor/skills/impeccable/scripts/modern-screenshot.umd.js:1 | pre-existing | 0 | see the review of dbfa1553347acc50ca47a0682f50b713de1a790d |  |
| #90 | - | - | - | clean | - | - |  |
| #90 | - | pre-existing | research/README.md:3 | pre-existing | 0 | see the review of ec072e1a98085ce35d6014744c61390ad8f6319f |  |
| #90 | - | pre-existing | research/README.md:3 | pre-existing | 0 | see the review of d2caf416495ab9d748674979e25340807e188981 |  |
| #89 | f1 | important | review/tests/run-gate-flow.sh:1297 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/89#discussion_r5053212448) |  |
| #89 | f2 | important | review/tests/run-gate-flow.sh:1105 | fixed | 1 | see [its thread](https://github.com/NoYume/agent-forge/pull/89#discussion_r5053212520) |  |
| #89 | f3 | important | review/tests/run-gate-flow.sh:1304 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/89#discussion_r5053398466) |  |
| #88 | f1 | important | evals/reviewer/README.md:92 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/88#discussion_r5053184974) |  |
| #88 | f2 | important | evals/reviewer/replay/scratch-10-settle/about:1 | listed | 0 | see the review of 9dde95d5ba1835ccfeeae453f048f3bb59be425e |  |
| #88 | f3 | important | evals/reviewer/README.md:121 | listed | 0 | see the review of 9dde95d5ba1835ccfeeae453f048f3bb59be425e |  |
| #87 | f1 | important | review/git-guard.sh:797 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5052560682) |  |
| #87 | f2 | important | review/git-guard.sh:795 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5052560727) |  |
| #87 | f3 | important | review/tests/run.sh:163 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5052560807) |  |
| #87 | f4 | important | review/git-guard.sh:853 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5052652861) |  |
| #87 | f5 | important | review/git-guard.sh:810 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5052653027) |  |
| #87 | f6 | important | review/git-guard.sh:988 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5052653106) |  |
| #87 | f7 | important | review/git-guard.sh:796 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5052653185) |  |
| #87 | f8 | important | review/git-guard.sh:799 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5052746333) |  |
| #87 | f9 | important | review/git-guard.sh:814 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5052746419) |  |
| #87 | f10 | important | review/git-guard.sh:815 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5052746488) |  |
| #87 | f11 | important | review/git-guard.sh:795 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/87#discussion_r5053034827) |  |
| #87 | - | pre-existing | review/git-guard.sh:798 | pre-existing | 0 | see the review of 78a7c7a06818f72ff957fcd5a7853bf59c97e4d0 |  |
| #87 | - | pre-existing | review/git-guard.sh:813 | pre-existing | 0 | see the review of 20d290f060cad89f434757abbdba0dd044bfc063 |  |
| #86 | f1 | important | review/agent-repo-setup:706 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/86#discussion_r5051252773) |  |
| #86 | f2 | important | review/agent-repo-setup:703 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/86#discussion_r5051252891) |  |
| #86 | f3 | important | review/agent-repo-setup:691 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/86#discussion_r5051252992) |  |
| #86 | f4 | important | review/agent-repo-setup:695 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/86#discussion_r5051314257) |  |
| #86 | f5 | important | review/agent-repo-setup:744 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/86#discussion_r5051415888) |  |
| #86 | f6 | important | review/agent-repo-setup:789 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/86#discussion_r5051495273) |  |
| #86 | f7 | important | review/agent-repo-setup:716 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/86#discussion_r5051495338) |  |
| #86 | f8 | important | review/agent-repo-setup:686 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/86#discussion_r5051495393) |  |
| #86 | - | pre-existing | review/agent-repo-setup:684 | pre-existing | 0 | see the review of d1ecc406e2db0aafd54e36375910162378e93d7a |  |
| #86 | - | pre-existing | review/agent-repo-setup:729 | pre-existing | 0 | see the review of c58357910016f4ac1c31d1a581f48fb0246838e8 |  |
| #86 | - | pre-existing | review/agent-repo-setup:720 | pre-existing | 0 | see the review of c58357910016f4ac1c31d1a581f48fb0246838e8 |  |
| #86 | - | pre-existing | review/agent-repo-setup:685 | pre-existing | 0 | see the review of 4e82ff751cd5bc020c2b1a505592ebaee5bf77eb |  |
| #86 | - | pre-existing | review/agent-repo-setup:684 | pre-existing | 0 | see the review of c61d05f7edaf717eda88392e20c6c11376c8507d |  |
| #86 | - | pre-existing | review/agent-repo-setup:684 | pre-existing | 0 | see the review of c58357910016f4ac1c31d1a581f48fb0246838e8 |  |
| #126 | f1 | important | review/git-guard.sh:750 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/126#discussion_r5096799896) |  |
| #126 | - | pre-existing | review/git-guard.sh:3077 | pre-existing | 0 | see the review of cbb774822ae90a67ccd151f47eb1d9cf78ee6c7a |  |
| #125 | f1 | important | review/refs-guard:200 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/125#discussion_r5091975973) |  |
| #125 | f1 | important | review/refs-guard:20 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/125#discussion_r5094138112) |  |
| #125 | f2 | important | review/git-guard.sh:3064 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/125#discussion_r5094138225) |  |
| #125 | f3 | important | scripts/link.sh:127 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/125#discussion_r5094138319) |  |
| #125 | f4 | important | review/git-guard.sh:2688 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/125#discussion_r5094138401) |  |
| #125 | f5 | important | review/refs-guard:201 |  | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/125#discussion_r5094138475) |  |
| #125 | f1 | important | scripts/settings.sh:228 | listed | 0 | see the review of 5c6eddaa75470d12d023986913a40cbdb2bafaf1 |  |
| #123 | f1 | important | review/git-guard.sh:1375 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/123#discussion_r5085689236) |  |
| #123 | f2 | important | review/git-guard.sh:2579 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/123#discussion_r5085689369) |  |
| #123 | f3 | important | review/git-guard.sh:783 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/123#discussion_r5087221283) |  |
| #123 | f4 | important | review/git-guard.sh:2506 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/123#discussion_r5087221430) |  |
| #123 | f5 | important | review/git-guard.sh:2503 | listed, fixed | 0 | see the review of 2de85a5784d5806da8e2aea8bb9b8b91cb423dfc |  |
| #123 | f6 | important | review/git-guard.sh:2881 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/123#discussion_r5088655335) |  |
| #123 | f7 | important | review/git-guard.sh:2417 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/123#discussion_r5088655483) |  |
| #123 | f8 | important | review/tests/run.sh:95 | listed, fixed | 0 | see the review of 0b5a6f766591a1f45cbcb87517eeb84113c4c0fa |  |
| #123 | f9 | important | review/git-guard.sh:2558 | intentional | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/123#discussion_r5090649905) |  |
| #123 | - | pre-existing | review/git-guard.sh:3312 | pre-existing | 0 | see the review of 0b5a6f766591a1f45cbcb87517eeb84113c4c0fa |  |
| #121 | f1 | important | review/settings-guard:23 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/121#discussion_r5082844650) |  |
| #120 | - | - | - | clean | - | - |  |
| #120 | - | pre-existing | .github/agent-gate/review.jq:244 | pre-existing | 0 | see the review of aa196ea367792ca4a4bfc3282a50b5342c1bb4f3 |  |
| #119 | f1 | important | skills/to-tickets/SKILL.md:63 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/119#discussion_r5081921097) |  |
| #119 | f2 | important | scripts/link.sh:34 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/119#discussion_r5081921194) |  |
| #116 | f1 | important | scripts/sync.sh:50 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/116#discussion_r5076956653) |  |
| #116 | f2 | important | scripts/link.sh:162 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/116#discussion_r5077655169) |  |
| #116 | f3 | important | scripts/backup.sh:15 | listed, fixed | 0 | see the review of 2b2f8ba57801f5a458f9bfddd615c69c935f21f0 |  |
| #116 | f4 | important | review/tests/run-settings.sh:13 | listed, fixed | 0 | see the review of 1b55c699e0a57ea35d250fc963fba883be125244 |  |
| #116 | f5 | important | scripts/sync.sh:74 | listed, fixed | 0 | see the review of 2e45934c8eb522a708390f25c9920843283aebd7 |  |
| #116 | f6 | important | review/home-guard:37 | listed, fixed | 0 | see the review of 2e45934c8eb522a708390f25c9920843283aebd7 |  |
| #116 | f7 | important | settings/claude.json:70 | listed | 0 | see the review of a76aed02ce53524cffe65f54c75db04080291ab2 |  |
| #115 | f1 | important | .github/agent-gate/review.jq:391 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/115#discussion_r5075232343) |  |
| #115 | f2 | important | .github/agent-gate/review.jq:393 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/115#discussion_r5075232531) |  |
| #115 | f3 | important | .github/agent-gate/review-apply:200 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/115#discussion_r5076717613) |  |
| #115 | f4 | important | .github/agent-gate/review-apply:78 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/115#discussion_r5076717864) |  |
| #115 | f5 | important | review/review-tally:148 | fixed | 0 | see the review of 4e31c75444614f125930d972b5a09c5aedac2b47 |  |
| #113 | f1 | important | evals/lint-loop/README.md:93 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/113#discussion_r5072666590) |  |
| #113 | f2 | important | review/review-tally:119 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/113#discussion_r5073051244) |  |
| #113 | f3 | important | review/review-tally:148 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/113#discussion_r5074106604) |  |
| #113 | f4 | important | review/templates/agent-repo/.github/agent-gate/checks:300 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/113#discussion_r5074106710) |  |
| #113 | f5 | important | evals/lint-loop/README.md:51 | fixed | 0 | see [its thread](https://github.com/NoYume/agent-forge/pull/113#discussion_r5075776394) |  |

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
| #114 | 0 | no | 0 | 0 | no | 1 |
| #111 | 0 | no | 0 | 4 | no | 2 |
| #110 | 0 | no | 0 | 4 | no | 4 |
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
| #126 | 0 | no | 0 | 2 | no | 2 |
| #125 | 0 | no | 0 | 5 | no | 4 |
| #123 | 0 | yes | 0 | 2 | no | 4 |
| #121 | 0 | no | 0 | 3 | no | 2 |
| #120 | 0 | no | 0 | 2 | no | 1 |
| #119 | 0 | no | 0 | 2 | no | 2 |
| #116 | 0 | no | 0 | 4 | no | 6 |
| #115 | 0 | no | 0 | 2 | no | 4 |
| #113 | 0 | no | 0 | 3 | no | 5 |

Totals: 61 PRs. Findings: 197 fixed (0 by reply), 2 wrong, 9 intentional, 0 dismissed by the author, 0 didn't matter, 50 left for the owner, 21 listed (12 fixed later). PRs by the most rounds on a finding: 52 at 0, 6 at 1, 2 at 2, 1 at 3 or more. PRs held: 8. Withdrawn on a reply: 11 (0 agreed). Dismissed by the author: 0 (0 agreed). Signed off with no review: 4. Merged with no review and no sign-off: 0. Findings never posted: 0. Nits and Pre-existing notes: 152. Reverts among the 99 merged PRs read: 0. Later fixes: 3.

No record: #49, #48, #47, #46, #44, #43, #41, #40, #39, #38, #37, #36, #35, #33, #31, #29, #28, #27, #25, #24, #23, #21, #20, #19, #18, #16, #15, #13, #11, #10, #9, #7, #6, #5, #4, #3, #2, #1

Candidates for the eval: #126, #123, #121, #120, #115

Review tally of NoYume/agent-forge: what happened to each finding the review posted or listed on a PR merged into dev, read from the review's records.

## Findings

| PR | finding | severity | where | outcome | rounds | text | yours |
| --- | --- | --- | --- | --- | --- | --- | --- |
| #85 | - | - | - | clean | - | - |  |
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
| #82 | f32 | important | review/git-guard.sh:690 | intentional | 0 | A commit on 'main' gets through after a loop over folders that ends with 'break'. On a feature branch, 'for d in ../main |  |
| #82 | f33 | important | review/git-guard.sh:78 | intentional | 0 | 'gh pr $'merge' 5' gets past the merge rule, and the same spelling gets past the other text rules for 'gh'. Bash and zsh |  |
| #82 | f34 | important | review/git-guard.sh:1389 | fixed | 0 | A push to 'main' that 'dev' refuses now gets through: 'B=main; C='git push origin $B'; eval "true; $C"'. The guard store |  |
| #82 | f35 | important | review/git-guard.sh:706 | fixed | 0 | A '+=' that never reaches the shell's variable can hide a push to 'main', such as 'B=main; (B+=-old; echo "$B"); git pus |  |
| #82 | f36 | important | review/git-guard.sh:1397 | fixed | 0 | 'fill_text' lets a push to 'main' through that 'dev' refuses, because it fills in a line that is only '$A' with the oute |  |
| #82 | f37 | important | review/git-guard.sh:616 |  | 0 | The guard does not read a branch that 'printf' prints through a format string, although the description says it reads wh |  |
| #81 | - | - | - | clean | - | - |  |
| #80 | - | - | - | clean | - | - |  |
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
| #77 | f10 | important | review/git-guard.sh:285 | intentional | 0 | Some spellings of 'env -S' still get through, although the description says the guard refuses it wherever it stands. 'A= |  |
| #77 | f11 | important | review/git-guard.sh:911 | fixed | 1 | 'judge' still allows 'env -S' after a word it can't fill, because it reads that word again with 'sets=0' and clears 'run |  |
| #77 | f12 | important | review/git-guard.sh:247 | fixed | 0 | 'names_one' misses an 'env -S' that a backslash-newline splits, because it deletes the backslash but keeps the newline. |  |
| #77 | f13 | important | review/git-guard.sh:920 | fixed | 0 | 'judge' keeps 'runner' after a backtick word, so it reads the options of the command inside as options of 'env', 'sudo' |  |
| #77 | f14 | important | review/git-guard.sh:943 | fixed | 0 | 'judge' and 'names_one' miss 'env -S' when an empty variable or substitution is glued to the option. With 'X' unset, 'en |  |
| #77 | f15 | important | review/git-guard.sh:936 |  | 2 | 'judge' skips a variable that is the value of an 'env' option without splitting it or allowing for it to be empty, so a |  |
| #77 | f16 | important | review/git-guard.sh:888 | intentional | 0 | 'may_be_split' misses a variable that holds '-S' when it is written with an operator, such as '${A:0}', '${!B}' or '${A/ |  |
| #77 | f17 | important | review/git-guard.sh:884 | fixed | 0 | The 'part' pattern in 'may_be_split' reads '$1S' as one variable name, so it leaves only '-' from '-$1S'. 'env -$1S 'git |  |
| #77 | f18 | important | review/git-guard.sh:372 | fixed | 0 | 'close_it' replaces a '$( )' of 200 characters or more with a bare '$()', so 'may_be_split' can't see an '-S' that it pr |  |
| #77 | f19 | important | review/git-guard.sh:410 | fixed | 0 | The fix for quotes after a variable misses a closing single quote, which doesn't call 'end_name'. On a feature branch, ' |  |
| #77 | f20 | important | review/git-guard.sh:1002 | fixed | 0 | The line-by-line fallback in 'judge_text' never judges a split push whole when it follows a comment that ends in a backs |  |
| #77 | f21 | important | review/git-guard.sh:1002 | fixed | 0 | The fallback in 'judge_text' judges all unjoined lines before the joined ones, although 'cd' and checkout state carries |  |
| #77 | f22 | important | review/git-guard.sh:987 | intentional | 0 | 'judge' forgets the 'env' option before an unknown value behind a program it doesn't know, so it misses a later '-S'. 's |  |
| #77 | f23 | important | review/git-guard.sh:909 | intentional | 0 | 'may_be_split' allows 'env -S' when a substitution or an unknown variable supplies the 'S' itself. In 'env -$(echo S) 'g |  |
| #77 | f24 | important | review/git-guard.sh:438 |  | 0 | A push to 'main' still gets through when '$'...'' or '$"..."' quotes follow a variable. On a feature branch, 'A=ma; git |  |
| #77 | f25 | important | review/git-guard.sh:425 |  | 0 | In a script with an unclosed quote, 'joined' can still miss a split push after a comment that ends in a backslash. A scr |  |
| #76 | f1 | important | review/git-guard.sh:264 |  | 0 | The guard now allows 'env -S git push origin main', which it refused before, because 'takes_value' treats the word after |  |
| #76 | f2 | important | review/git-guard.sh:902 |  | 0 | 'judge' still does not read the options of a bare 'time' from 'takes_value', because the 'time) ;;' arm matches before t |  |
| #76 | f3 | important | review/git-guard.sh:611 |  | 0 | 'touch_folders' does not count a folder as gone with 'mv -ft DIR SRC' or 'mv -vt DIR SRC', because it matches only a lon |  |
| #76 | f4 | important | review/git-guard.sh:264 |  | 0 | The 'env' entry in 'takes_value' lists neither GNU 'env -a NAME' nor '--argv0 NAME', so the guard reads 'NAME' as the co |  |
| #75 | f1 | important | review/git-guard.sh:290 |  | 0 | The guard now allows some pushes of 'main' it used to refuse, because the new list of value-taking options leaves out 'x |  |
| #75 | f2 | important | review/git-guard.sh:290 |  | 0 | The guard still refuses harmless commands after 'sudo -s' and 'caffeinate -s' or '-u', because it reads the next word as |  |
| #75 | f3 | important | review/git-guard.sh:867 |  | 0 | The guard still doesn't count a folder as gone when '/bin/mv', 'command mv' or 'sudo mv' moves it, because it matches on |  |
| #74 | f1 | important | review/git-guard.sh:826 | fixed | 0 | A commit on a new clone's 'main' can still pass after 'mkdir' runs from outside the target's parent folder. In 'git clon |  |
| #74 | f2 | important | review/git-guard.sh:589 | fixed | 0 | With two or more clones, 'look' keys a checkout by the current folder ('clone $1'), so a move back to 'main' from a subf |  |
| #74 | f3 | important | review/git-guard.sh:657 | fixed | 0 | 'judge_checkout' now refuses a valid commit after 'git switch' to a branch or tag with a dot in its name in a new clone. |  |
| #74 | f4 | important | review/git-guard.sh:? | fixed | 0 | 'in_a_clone' trusts a recorded clone folder before it checks 'is_dir', so a clone that fails or is skipped still sets th |  |
| #74 | f5 | important | review/git-guard.sh:? | fixed | 0 | 'judge' now stores an assignment that follows 'sudo', 'timeout', 'nice' and the like, although the shell's own variable |  |
| #74 | f6 | important | review/git-guard.sh:289 |  | 0 | 'read_commands' can now refuse a harmless command when 'sudo', 'xargs' or 'env' takes a flag with no value, because it r |  |
| #74 | f7 | important | review/git-guard.sh:573 |  | 0 | A 'mkdir' can still hide that a commit is on 'main' when the clone's name can't be told and the 'mkdir' runs from outsid |  |
| #74 | f8 | important | review/git-guard.sh:878 |  | 0 | A push of 'main' held in a variable still passes after '/usr/bin/time'. In 'A='git push origin main'; /usr/bin/time $A', |  |
| #74 | f9 | important | review/git-guard.sh:554 |  | 0 | 'new_clone' counts only 'rm' as emptying a folder, so a commit on 'main' in a fresh clone is allowed when the command fi |  |
| #74 | f10 | important | review/git-guard.sh:573 | listed | 0 | 'in_a_clone' guesses that any missing, unrecorded folder is a clone on 'main', even when every clone's name is known, al |  |
| #73 | f1 | important | review/git-guard.sh:834 | fixed | 0 | A 'trap' that starts with '--' is not checked. The new 'trap' case judges only '${words[k+1]}', which is '--' for 'trap |  |
| #73 | f2 | important | review/git-guard.sh:864 | fixed | 0 | Text that can't be read as shell is judged line by line, so a command split over lines is missed. Only lines matching 'g |  |
| #73 | f3 | important | review/git-guard.sh:776 | fixed | 0 | 'clone_branch' is one global shared by all clones in the command and is never reset. 'git clone -b fix/x u r1 && git clo |  |
| #73 | f4 | important | review/git-guard.sh:843 |  | 0 | A variable that names itself behind an ignorable word makes the guard loop forever. The '$VAR' case rebuilds 'words' and |  |
| #73 | f5 | important | review/git-guard.sh:656 |  | 0 | In a new clone, any single name after 'git checkout' or 'switch' counts as a branch. With the new '// $tree == clone', ' |  |
| #73 | f6 | important | review/git-guard.sh:884 |  | 0 | Every clone shares the same 'tree' value, 'clone', so a checkout in one clone moves the branch of every other clone. 'gi |  |
| #73 | f7 | important | review/git-guard.sh:873 |  | 0 | The line-by-line fallback keeps only lines matching 'git.*(commit/push/...)/curl', so a 'cd' or 'git checkout' in the sa |  |
| #73 | f8 | important | review/git-guard.sh:526 |  | 0 | A 'mkdir' inside a clone makes 'is_dir' true for the folder, so it stops being taken for the clone. 'git clone u ../r && |  |
| #71 | - | - | - | clean | - | - |  |
| #70 | f1 | important | review/git-guard.sh:478 | fixed | 0 | 'change_folder' keeps a missing folder as 'here' when '&&' joins the 'cd', so 'look()' finds no repo and the branch is e |  |
| #70 | f2 | important | review/git-guard.sh:761 | fixed | 0 | A nested command that can't be read to its end is allowed instead of refused. 'judge_text' returns 'judge''s status, but |  |
| #70 | f3 | important | review/git-guard.sh:327 | fixed | 0 | Command substitutions in the body of an unquoted heredoc are never judged. 'read_heredocs' skips the body, and 'is_run' |  |
| #70 | f4 | important | review/git-guard.sh:589 | fixed | 0 | The hook-skip check misses short abbreviations of '--no-verify'. Only '--no-veri*' is caught, in 'judge_commit', 'judge_ |  |
| #70 | f5 | important | review/git-guard.sh:499 | fixed | 0 | A 'git init' or 'git worktree add' anywhere in the command turns on 'new_folder' for the whole command, and that stops t |  |
| #70 | f6 | important | review/git-guard.sh:84 | fixed | 0 | The 'gh api' settings check handles a double-quoted method but not a single-quoted one. 'write_method' accepts '[[:space |  |
| #70 | f7 | important | review/git-guard.sh:790 | fixed | 0 | A push of main or a commit on main gets through when the command text is only echoed, piped, assigned or written to a fi |  |
| #70 | f8 | important | review/git-guard.sh:276 | fixed | 0 | A script written by a heredoc and then run is not judged when its file name is followed by another redirect, or when 'te |  |
| #70 | f9 | important | review/git-guard.sh:334 |  | 0 | A hook-skipping 'git commit -n' inside a string handed to another program is no longer refused. 'tmux send-keys 'git com |  |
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

Totals: 29 PRs. Findings: 78 fixed (0 by reply), 0 wrong, 8 intentional, 0 dismissed by the author, 0 didn't matter, 29 left for the owner, 4 listed (2 fixed later). PRs by the most rounds on a finding: 25 at 0, 1 at 1, 2 at 2, 1 at 3 or more. PRs held: 5. Withdrawn on a reply: 8 (0 agreed). Dismissed by the author: 0 (0 agreed). Signed off with no review: 4. Merged with no review and no sign-off: 0. Findings never posted: 0. Nits and Pre-existing notes: 66. Reverts among the 67 merged PRs read: 0. Later fixes: 3.

No record: #49, #48, #47, #46, #44, #43, #41, #40, #39, #38, #37, #36, #35, #33, #31, #29, #28, #27, #25, #24, #23, #21, #20, #19, #18, #16, #15, #13, #11, #10, #9, #7, #6, #5, #4, #3, #2, #1

Candidates for the eval: #83, #82, #81, #80, #77, #76, #75, #74, #73, #70, #67, #65, #58, #52

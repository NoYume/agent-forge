#!/usr/bin/env bash
# PreToolUse(Bash) guard for git and gh. It runs in every permission mode, including
# bypass, so it holds the rules that must never depend on a model's judgement.
#
# Everywhere:
#   - `gh pr merge` only with --auto, never --admin; no merging through the API.
#   - The `approved` label is the user's sign-off: Claude never adds it, and never
#     removes `needs-review` (risk-gate workflows read both). GitHub takes their names in any case.
#   - Through GitHub's API, with `gh api` or `curl`, Claude writes only to the addresses and with the GraphQL mutations that
#     its work needs: `repo_writes`, `other_writes` and `mutations` below. Any other write may change a setting. One is
#     refused too when the guard can't read which labels it changes on an issue or a PR, which variable of the repo it
#     writes, or whether it puts a commit on main or dev.
#   - No ruleset, branch protection or repo settings changes; no switching a workflow on or off, no keys; no skipping git hooks.
#   - The git hook of a session (`review/refs-guard`) comes in variables of git, `GIT_CONFIG_COUNT` and the ones beside it. Claude
#     leaves these and `GIT_EXEC_PATH` as they are, and starts a git without them (`env -i`) only to read, for a setting of git, or to
#     make a repo with `git init` or `git clone`.
#   - A hook is skipped too by a variable of a hook manager (husky, lefthook, pre-commit, overcommit or simple-git-hooks) for a
#     commit, a push or another command that starts hooks (`git merge`, `git rebase`, `git cherry-pick`, `git pull`, `git subtree
#     push`), also in a script that the command writes and runs, and by the manager's `uninstall`. And it is skipped when an `rm`, `mv`,
#     `unlink`, `trash`, `truncate`, `chmod`, `git rm`, `git mv`, or a `find` with `-delete` or with one of these behind `-exec`,
#     takes the hook's file away or lets nobody run it. Such a file may go in a repo that the command itself makes with `git init`, a
#     clone or `mktemp`. A worktree is a part of the repo that it belongs to. A file may also go when nothing in the command sets the
#     start of its path: `rm "$W/.git/hooks/pre-commit"` passes without a W, but not behind a `cd "$W"` or with a `git -C "$W"`.
#   - Reactions on GitHub are the user's marks: Claude reads them, and never adds or removes one.
#   - Claude never deletes a workflow run, its logs or an artifact: they show what a check did, also one that was stopped.
#   - `agent-automerge resume` and changes to the gate's and the review's variables
#     (AGENT_AUTOMERGE, AGENT_GATE_MODEL, AGENT_REVIEW_MODE, AGENT_APP_CLIENT_ID) are the
#     user's; Claude may pause with `agent-automerge pause`.
#   - The review token and the app's key in the Keychain are never read, and the environments
#     and their secrets are never written: only `agent-repo-setup` does either.
#   - Running `signoff-agent-pr` or its Touch ID helper `touchid.swift` is the user's. This and `agent-automerge resume` count
#     also behind another program, through a pipe, or as a copy or a link that the same command makes. A command that names
#     one of them is refused when it is too long to read: more than 4000 bytes, and for `agent-automerge` more than 20000.
#   - No `env -S`: env cuts its string into words by rules of its own, so the guard can't tell what it runs.
#   - Nothing passes when a tool that the guard needs for its answer is missing or fails, or when it gets no command.
# Commits and pushes, in every repo (linked worktrees count as their main repo):
#   - Claude commits on its own branches, never on main, master or dev. The first commit of
#     a brand-new repo is the exception.
#   - Claude never pushes main, master or dev.
#   - main, master and dev take in only what the same branch has on a remote (`git pull`, on dev `git merge --ff-only origin/dev`).
#     Any other merge into one of them is refused, also one of FETCH_HEAD or origin/HEAD, because the guard goes by names. So is a
#     pull of another branch, a `git update-ref` to another commit, a `git symbolic-ref` that ties one of them to another branch,
#     and a `git branch` that renames or copies one to such a name in a repo that has a branch of a remote. Behind an `ssh` to
#     another machine these pass, and so does a git without the variables, because what is checked out here says nothing about the
#     repo there. A script that the `ssh` reads from a heredoc counts as behind it, unless a shell here gets what the `ssh` prints.
#     A commit and a push are judged there too.
#   - Claude opens no PR into main, and moves none there, in a repo whose origin has a dev: the user opens the one from dev. This
#     holds for each such repo, also for somebody else's. A repo that only a run would tell (`$REPO`) counts as the folder's.
#   - A push that doesn't say where a branch goes (`git push`, `git push origin x`) is judged by the settings that git
#     takes for it: `remote.<name>.push`, `remote.<name>.mirror`, and `push.default` with the branch's upstream. A `-c` of
#     the push itself counts as in git. What else the command sets, with `git config` for example, can only refuse more.
#   - The same holds for git's other commands that push or commit (`git send-pack`, `git http-push`, `git subtree push`,
#     `git quiltimport`) and for the program `git-push`. A `git remote-https` or another helper like it reads what to push
#     from its input, so it is refused, and so is a `git fast-import`, which reads the branches it writes to. A `git replay`
#     and a `git history` are refused when they may write to main, master or dev.
#   - `git for-each-repo` runs its git command in repos that only the settings name, so the guard takes them to be on main.
#   - Every commit and push in a command is judged by the folder and the branch the command has reached by
#     then (`cd`, `git -C`, `git checkout`, `git switch`, and `git rebase <upstream> <branch>`, `git symbolic-ref`,
#     `git branch -m`, `git stash branch`, `git bisect reset`, and `git rebase --abort` or `--continue`, which leave HEAD on
#     a branch too). A link to a folder counts as that folder, also one that the command makes. In a new folder
#     (`cd "$(mktemp -d)"`) a commit is allowed, and a push that names one of those branches is not. In any other repo that a
#     `git init` makes, a push that names no branch counts for the one that the repo is on, when the command says which folder it
#     is. So does the `--push` of a `gh repo create`. This isn't seen for a repo that a function makes, or in a folder that only a
#     run would tell. A clone that the
#     command makes, with git, `scalar`, `gh repo` or `git submodule add`, is on main unless it says otherwise.
#   - Text in a command (a heredoc, a here-string, the words of an `echo`) is judged like a
#     command, unless nothing in the command could run it. One that another program changes before a shell
#     reads it (`echo ... | base64 -d | sh`) is refused, because the guard can't tell what it says. A function in a heredoc
#     that the command writes to a file and then sources itself, or in the string in quotes behind an `eval`, counts at each call
#     behind it.
#   - A command in a variable or a setting that a program runs (`GIT_EDITOR=...`, `git -c core.pager=...`, an alias of
#     git) is judged like one that is written out, also in the folder of each `git` behind it. So is one in a flag or a
#     word of a program that starts it (`tar --to-command`, `rsync -e`, `flock -c`, `parallel`, `git grep -O`).
#   - git, gh, curl and the shells count under another name too: a link, a copy, or a function that hands its words on
#     (`g() { git "$@"; }; g push`), which is judged at each call, also when another function starts it (`run g push`).
#   - An expansion whose value only the shell can tell, such as zsh's `${(L)A}`, is refused where it may be a command, a
#     flag or a branch to push or to commit on, unless its start rules those out (`fix/${(L)A}`).
#   - So is an element of an array (`${A[$i]}`), whatever the command puts into that array. Its start rules nothing out when the
#     command also has a `x:main`, or when the element stands without quotes, because it may be several words then. In quotes it
#     passes as the value of a flag of a commit (`-m "${A[$i]}"`), and as a file or a patch behind a `--`. In a call of gh or curl
#     it is refused when the command also has a word that such a call may not have (`--admin`, `DELETE`), and as the address of a
#     curl that writes when the command names GitHub. Where it may be a label or a flag of a PR or an issue, that word is
#     `approved`, and with a `--remove-label` also `needs-review`.
#   - The guard knows the words of an array when a single `A=(...)` of plain words sets it, and its name stands elsewhere only to
#     read it, in a path, in a flag or as a command of git. Then an element counts as the word it stands for when its number is
#     written out (`${A[2]}`). With another number, those words only rule things out: the element is no flag of a commit, no such
#     label, no such part of an address of `gh api`, and no main, master or dev as the branch of a `git rebase <upstream> <branch>`
#     when no word of the array is one. A push or a checkout of the element stays refused.
#   - A folder with an element in it (`cd "${D[$i]}"`, `git -C "${D[$i]}"`) counts as one on main, whatever the array holds and
#     whatever the command checks out there. So a commit, a merge, and a push of HEAD or without a branch are refused in it. A
#     command that only reads passes.
#   - All words of an array together (`"${A[@]}"`) are read as what `A=(...)` and `A+=(...)` put there. They count as an
#     element when the command fills the array in another way (`A[1]=x`, `read -a`, `mapfile`), fills or reads it through a second
#     name (`declare -n`), or when the shell fills it (`match`, `BASH_REMATCH`).
#   - Not seen: an alias of git or gh that was set before, one of the shell, or a subcommand from another package
#     (`git cz`); a script that was already in a file; a file that the command writes for another program than a shell
#     and runs (`x.py`, `x.mjs`, a `Makefile`); a script that it writes and starts behind a program the guard doesn't
#     know (`rtk ./x.sh`); a string or a heredoc handed to another program (`python3 -c`, `python3 -`, `screen`, `tmux
#     send-keys`); a string in a function or an array that doesn't run it with `eval` or `sh -c`; the arguments of a
#     shell (`set -- ...; git commit "$@"`); a command in a variable after a program that isn't known here (`mytool
#     $A`); a word that only a run would tell (`$(cat name.txt)`, a branch that a substitution of 200 characters or
#     more prints, `read b`, `xargs`, `ma?n`, `${!X}`, `pu${X}sh` when nothing in the command sets X); words cut by
#     another `IFS`; zsh's short loops (`for b (main dev) git push origin $b`); a commit in a worktree that the
#     command itself adds on `main`; what `git bisect run` runs; what is set for one program alone or exported for git
#     (`GIT_DIR=../x git commit`, `env B=main bash -c ...`, `X=1 git ${X:-push}`).
#   - Also not seen, for the rules that aren't about commits, pushes or hooks: a word in a variable that the command doesn't
#     set (`gh pr $M 5`). Where a repo has its rulesets, GitHub still refuses the push or holds the PR.
#   - Left to the git hook: what a rebase, a reset, a `git branch -f` or `-D`, or the refspec of a fetch or a pull does to main,
#     master or dev, an `update-ref` in a clone that the command makes, a merge or a pull of a branch of the remote whose name only
#     a run would tell, a merge or a rename in a folder that only a run would tell, and a merge behind a checkout of a branch that is there
#     and may still fail. Behind a `git checkout -`, or a checkout of a commit, of a PR or of a branch that the same command fetches,
#     the merge counts for the branch that was checked out before. A commit or a push in the
#     folder of an `env -C` is left to it too.
#   - Not seen for the base of a PR: what a file says, and whether another repo than the one in the folder has a dev.
#   - Not seen in a call of `gh api` or `curl`: what an address names whose last part, the one behind the repo, comes from a
#     file or another call. Creating something there is allowed, because Claude posts comments and replies this way. PUT,
#     PATCH and DELETE to such an address are refused, and so is a method that only a run would tell (`-X "$M"`).
#   - Not seen for reactions and runs, in a variable that the command doesn't set: `api` (`gh $C`), a flag, and the start of
#     a `curl` address that has no `repos/` after it. Nor a GraphQL query from a file, the names read by `jq` in another way
#     than `.reactions.url`, and other programs (`wget`).
#   - Other forms that aren't seen are kept outside of this repo.
#   - The guard reads a command up to seven times: once working out its loops, patterns, operators and folders, once taking
#     each of those for a word that only a run would tell, twice taking an element of an array for such a word, where the
#     numbers count from 1 as in zsh or from 0 as in bash, and once taking what may be so: the word of a `${X:+word}` or a
#     `${A[0]:-word}` as given, a word that may be empty as no word (`git checkout $F main`), a substitution for what an
#     `echo` in it prints, and a clone into a folder that is there as one that works when something in front of it may have
#     emptied the folder. The sixth takes what a shell may do besides: a `printf -v` that sets its variable, a `"${=A}"` that zsh
#     cuts in spite of the quotes, a `${A[@]}` without quotes that is cut at the blanks of its words, and a write through a second
#     name (`declare -n`). The seventh takes an element of an array for a word that only a run would tell once more, and follows
#     where these put it. A command that takes more than one to see through gets by, such as a `break` that skips a checkout, and
#     then `git $(echo commit)`.
#     A command that goes into a folder behind a link that it makes is also read as if the `ln` worked.
#   - The guard judges up to 100 commands: calls of git and curl, a `cd`, a `mkdir` and the like, but not an `echo` or a
#     `make`. The `$(` or `(` and the `)` around one count too, so 40 lines with `x=$(git log ...)` are too many. A longer
#     command is refused. `too_long` below says when one without a commit, a push, a merge, a hook or a call to GitHub runs after all.
#   - A pattern (`cd ../a*`, `for d in ../*/`) names the folders that are there before the command runs. The guard looks
#     at none for a pattern with more than two levels of `*`.
#   - After `||` and in an `if`, a `cd`, a checkout or an `A=x` is taken to have run, although the shell may skip it. So is
#     an `A=x` that only counts in a shell of its own: in `( )`, in a pipe, in `bash -c` or in a function.
#     A `for` is gone through once for each value, also one that a test in the loop would skip, and a `while` once.
#     After a loop that a `break` may have ended, a folder in its variable is not known, so a `cd` to it counts for nothing.
#   - In ~/.claude/git-repo-overrides (one absolute path per line, # for comments), a path
#     followed by `push-main` lets Claude commit on, push and open a PR into main or master in that repo.
# Behind the guard stands the git hook `review/refs-guard`. git 2.54 and newer starts it in Claude's sessions when a branch is about
# to move and before a push. It refuses that for main, master and dev also where the guard doesn't see it in the command, but not
# in a repo that has fetched nothing from another machine, such as one of a test. In a worktree of a bare repo, a remote on another
# machine is enough. Merges on GitHub, labels, settings and skipped
# hooks are the guard's alone.
# When Claude may commit (after the user's approval, or on its own when autonomous) is
# set by "Agent PR workflow" in ~/agent-forge/global/AGENTS.md; a hook can't tell those apart.

# broken <what is wrong>: refuses with an exit status of 2 and the reason on stderr, which takes no other program. In a process
# whose answer another one takes, where in_reading is a \001, this is its answer instead.
set +o posix   # with POSIXLY_CORRECT in the environment bash takes no function called `exit`
exec 3>&2   # some calls below send stderr away
unset in_reading unchecked json end at_end readings self finished no_program   # one from the environment would be dropped again below
in_reading='' unchecked='The guard could not check this command'
broken() {
  echo 2>/dev/null || exit 2   # a tool also ends with an error when nobody reads what it writes, as after the time is up
  printf '%s, because %s. Run it once more first. If that ends the same way, tell the user to repair the tool in a terminal of their own, where the guard does not run. The hook that starts the guard is in ~/.claude/settings.json.\n%s' "$unchecked" "$1" "$in_reading" >&3
  exit 2
}
# The processes that this one takes an answer from, each by the number of its pipe, and in $! the one that started last. They end
# with it, also when a signal ends it, and it waits for the end of each pipe, so that none of them writes to one that is closed.
# A command passes only with an `exit 0`. Any other end with a status of 0 means that bash went on after an error.
readings=() self='' finished=''   # in bash 3.2, $! is at first the number of such a process itself
exit() { [[ ${1:-} != 0 ]] || finished=1; builtin exit "$@"; }
at_end='ended=$?; [[ $! == "$self" ]] || kill $! 2>/dev/null; kill "${readings[@]}" 2>/dev/null
  for each in "${!readings[@]}"; do read -r -t 1 -d "" -u "$each"; done
  [[ $ended == 2 || $ended$finished == 01 ]] || broken "bash stopped before its end"
  [[ $ended == 2 || -z $in_reading ]] || (printf %s "$in_reading")'
trap "$at_end" EXIT
no_program="bash can't start a program"
json=$'{\n  "hookSpecificOutput"' end=$'\n}\n'   # how a refusal starts and ends. What stands around it is an error of bash.
# take_answer <pipe> [seconds]: takes the answer of the process behind that pipe, and ends with it when it is a refusal. Returns 1
# when it has no \001 at its end. When bash 3.2 can't start a process in a `$( )` or a pipe, it says so and goes on with an empty
# text, so nothing passes behind such an error. A newer bash also says when it tries once more.
take_answer() {
  local answer errors
  IFS= read -r ${2:+-t "$2"} -d $'\001' -u "$1" answer || { printf '%s' "$answer" >&2; return 1; }
  errors=${answer%%"$json"*} errors=${errors%%"$unchecked"*} answer=${answer:${#errors}}
  [[ $answer != \{* ]] || errors+=${answer#*"$end"} answer=${answer%%"$end"*}$'\n}'
  errors=${errors%$'\n'}
  [[ -n $answer || ${errors//: fork: retry: /} != *': fork: '* ]] || broken "$no_program"
  [[ -z $errors ]] || printf '%s\n' "$errors" >&2
  case $answer in
    '') ;;
    \{*)
      if [[ -n ${collects:-} && $answer == *"$could_not_read (limit: "* ]]; then late=$answer; return 0; fi   # too_long answers it
      command cat <<<"$answer" || broken "cat is missing or ended with an error"; exit 0 ;;
    *) printf '%s%s' "$answer" "$in_reading" >&3; exit 2 ;;   # from broken
  esac
}
# The guard itself runs in a process of its own, so that no error in it goes unseen.
guard() {
exec 3>&1 2>&1; in_reading=$'\001' self=$!
trap "$at_end" EXIT; trap 'exit 2' TERM   # without this one, bash 3.2 ends here on a TERM and leaves the readings
# The guard's tools. Without one it would take a forbidden command for a harmless one, so it refuses. In grep a status of 1
# means that nothing matches, and the scripts for awk below end with 3 or 4 when they say so. jq reads ~/.jq by itself, and
# the grep of a Mac takes flags from GREP_OPTIONS, so neither gets those.
unset GREP_OPTIONS
jq() {   # -e, for the input of the hook, ends with 4 or 5 when that holds no command
  HOME=/dev/null command jq "$@" && return
  case $?$1 in 127*) broken "jq is missing" ;; [45]-e*) broken "the input of the hook holds no command" ;; *) broken "jq ended with an error" ;; esac
}
cat() { command cat "$@" || broken "cat is missing or ended with an error"; }
tr() { command tr "$@" || broken "tr is missing or ended with an error"; }
sed() { command sed "$@" || broken "sed is missing or ended with an error"; }
sort() { command sort "$@" || broken "sort is missing or ended with an error"; }
grep() { command grep "$@" || { [[ $? == 1 ]] || broken "grep is missing or ended with an error"; return 1; }; }
readlink() { command readlink "$@" || broken "readlink is missing or ended with an error"; }
# The settings of a repo name programs that git starts by itself: one that fetches a commit which isn't there, one that says
# which files changed, one for each change of a branch, and a pager. The guard only reads, so its git gets none of those
# and no protocol to fetch with. The second variable is for an older git, which doesn't know the first.
export GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL=none
# git ends with 1 for a no, and with 128 also when there is no such folder, no repo, no such branch or none before this one. In a
# folder that is there, a setting or a commit that it can't read is no such answer.
git() {
  # A call may send away what git says, but not that bash can't start it: take_answer looks for that.
  { (exec git --no-pager -c core.fsmonitor= -c core.hooksPath=/dev/null "$@" 2>&9); } 9>&2 2>&3 && return
  local status=$?
  case $status in 1) ;; 128) [[ ( ${3:-} != config && ${!#} != HEAD ) || ! -d ${2:-} ]] ;; *) false ;; esac || broken "git is missing or ended with an error"
  return "$status"
}
awk() { command awk "$@" || { local status=$?; [[ $status == [34] ]] || broken "awk is missing or ended with an error"; return "$status"; }; }

# Everything that the guard sets itself has a name in lower case. A variable of the environment that has such a name too is dropped.
for each in $(compgen -e); do [[ $each != [[:lower:]]* ]] || unset "$each"; done
# bash and the tools read bytes here: in the locale of a Linux a pattern can take minutes for a long word. characters is the
# locale that the shell of the command has.
characters=${LC_ALL:-${LC_CTYPE:-${LANG:-C}}}
export LC_ALL=C
input=$(cat)
: <<<"$input$input$input" || broken "bash can't write a temporary file, maybe because the disk is full"   # for each `<<<` below
# Without its control characters, but for blanks and newlines: the guard puts some of its own between the parts of a text.
# The point in front tells an empty one from none.
cmd=$(jq -er '.tool_input.command | strings | "." + .' <<<"$input" | LC_ALL=C tr '\001-\010\016-\037' '?')
cwd=$(jq -r '"." + (.cwd // "")' <<<"$input")
[[ $cmd == .* && $cwd == .* ]] || broken "$no_program"
cmd=${cmd:1} cwd=${cwd:1}
# letters <text>: puts in long how many letters it has in the locale of the command's shell. The limits for a word count these.
wide=''; [[ $cmd$cwd != *[!$'\001'-$'\177']* ]] || wide=1
letters() { long=${#1}; [[ -z $wide ]] || { local LC_ALL=$characters; long=${#1}; } 2>/dev/null; }
overrides_file=${GIT_GUARD_OVERRIDES:-$HOME/.claude/git-repo-overrides}

deny() {
  jq -n --arg r "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
  exit 0
}
# joined <text>: the text with a line that ends in a backslash joined to the next one, as a shell does. A backslash in a
# comment or in single quotes joins nothing, so after a line with a # or a ' the text comes both ways, and once more
# from each line that may start a command, up to 20 lines on and 1000 times at most. In awk, because bash 3.2 takes
# minutes for this in a text of 20 KB, and the hook is stopped after 10 s.
joined() {
  LC_ALL=C awk '
    function put(from, to,   k) { for (k = from; k <= to; k++) printf "%s", part[k]; print "" }
    function both(   k) { if (ends > 1) put(1, n); for (k = 1; k < ends - 1 && more++ < 1000; k++) put(end[k] + 1, n < end[k] + 20 ? n : end[k] + 20); n = ends = 0 }
    { match($0, /\\*$/); goes_on = RLENGTH % 2; part[++n] = goes_on ? substr($0, 1, length($0) - 1) : $0 }
    goes_on && !/[#\047]/ { next }
    { put(end[ends] + 1, n); end[++ends] = n }
    goes_on { next }
    { both() }
    END { if (n > end[ends]) { put(end[ends] + 1, n); ends++ } both() }' <<<"$1"
}
# words: its input with the quotes taken out, line by line and from left to right as a shell does it. In single quotes a
# backslash is a character like any other. A quoted text with a blank, a quote or a backslash in it becomes a `_`, and so
# does a word that is empty, so that a flag keeps its value. One with an operator or a `$` stays, in double quotes.
words() {
  LC_ALL=C awk '{
    n = split($0, c, ""); no_single = no_double = 0   # 1 when no quote like it closes in the rest of the line
    some = empty = 0                                  # what the word has so far
    for (i = 1; i <= n + 1; i++) {
      open = c[i]
      if (i > n || open ~ /[ \t;&|()<>]/) { if (empty && !some) printf "_"; some = empty = 0; if (i <= n) printf "%s", open; continue }
      if (open == "\\" && i < n) { i++; printf "%s", c[i] ~ /[[:alnum:]_.\/:,=@%+-]/ ? c[i] : "_"; some = 1; continue }
      if (open == "\"" ? no_double : open == "\047" ? no_single : 1) { printf "%s", open; some = 1; continue }
      text = operator = 0
      for (k = i + 1; k <= n && c[k] != open; k++) {
        if (c[k] ~ /[ \t"\047\\]/) text = 1
        if (c[k] ~ /[;&|()<>$`]/) operator = 1
        if (open == "\"" && c[k] == "\\") k++
      }
      if (k > n) { if (open == "\"") no_double = 1; else no_single = 1; printf "%s", open; some = 1; continue }
      if (text) printf "_"
      else { if (operator) printf "\""; for (j = i + 1; j < k; j++) printf "%s", c[j]; if (operator) printf "\"" }
      if (k > i + 1) some = 1; else empty = 1
      i = k
    }
    print "" }'
}
# without_texts: a command of one line without the quoted texts that it only prints, commits or sends to GitHub, since a
# message may name a call. It leaves out a text only when it knows every word of the command: the program, and each flag
# with whether it takes a value. With any other word, a `$` or an operator but `;`, `&&`, `2>&1`, `2>/dev/null` and a pipe
# into `head` or `tail`, the command comes back whole. A text for a file stays when another command stands beside it, which
# could run the file.
without_texts() {
  LC_ALL=C awk '
    # Whether each of the words from first to last, one simple command, is known. Marks in out those that are only a text.
    function known(first, last,   k, p) {
      p = quote[first] ? "" : word[first]
      if (p == "echo" || p == "printf") { for (k = first + 1; k <= last; k++) out[k] = 1; return 1 }
      if (to_file) return 0
      k = first + 1
      if (p == "git" && word[k] == "-C" && !quote[k] && !quote[k + 1]) k += 2
      if (p == "cd" || (p == "git" && word[k] ~ /^(add|push|status|log|diff|show|fetch|switch|checkout)$/)) { for (; k <= last; k++) if (quote[k]) return 0; return 1 }
      if (p == "git" && word[k] == "commit" && !quote[k]) {
        while (++k <= last) {
          if (word[k] ~ /^(-[aqs]*m|--message)$/ && !quote[k]) out[++k] = 1
          else if (word[k] == "--message=" && quote[k]) out[k] = 1
          else if (quote[k] || (word[k] ~ /^-/ && word[k] !~ /^(-[aqs]+|--(all|quiet|amend|no-edit|signoff|allow-empty)?)$/)) return 0
        }
        return 1
      }
      if (p != "gh" || quote[k] || quote[k + 1]) return 0
      if (word[k] == "api") {
        while (++k <= last) {
          if (word[k] ~ /^(-[fF]|--(raw-)?field)$/ && !quote[k]) { k++; if ((word[k] text[k]) ~ /^body=/ || ((word[k] text[k]) ~ /^query=/ && text[k] !~ /utation/)) out[k] = 1 }
          else if (word[k] ~ /^(-[XHq]|--(method|header|jq|input|cache))$/ && !quote[k]) k++
          else if (quote[k] ? word[k] text[k] ~ /^-/ : word[k] ~ /^-/ && word[k] !~ /^(-i|--(include|paginate|silent|slurp))$/) return 0
        }
        return 1
      }
      if ((word[k] " " word[k + 1]) !~ /^(pr (create|new|edit|comment|review|merge)|issue (create|new|edit|comment))$/) return 0
      for (k += 2; k <= last; k++) {
        if (word[k] ~ /^(-[bt]|--(body|title|subject))$/ && !quote[k]) out[++k] = 1
        else if (word[k] ~ /^--(body|title|subject)=$/) out[k] = 1
        else if (word[k] ~ /^(-[RFBHl]|--(repo|body-file|base|head|label|add-label|remove-label|assignee|add-assignee|reviewer|add-reviewer|milestone))$/ && !quote[k]) k++
        else if (quote[k] ? word[k] text[k] ~ /^-/ : word[k] ~ /^-/ && word[k] !~ /^(-d|--(auto|rebase|squash|merge|delete-branch|draft|fill|approve|comment|request-changes|edit-last|remove-milestone|remove-parent|remove-type|(repo|base|head|label|add-label|remove-label)=.*))$/) return 0
      }
      return 1
    }
    {
      whole = $0; n = first = 1; to_file = 0
      if (length(whole) > 20000) { print whole; exit }
      for (rest = whole; rest != ""; ) {
        match(rest, /^[ \t]*/); gap[n] = gap[n] substr(rest, 1, RLENGTH); rest = substr(rest, RLENGTH + 1)
        if (rest == "") break
        if (match(rest, /^(;|&&)/)) {
          ends[++parts] = n - 1; starts[parts] = first; first = n
          gap[n] = gap[n] substr(rest, 1, RLENGTH); rest = substr(rest, RLENGTH + 1); continue
        }
        if (match(rest, /^(2>&1|2>\/dev\/null|\|[ \t]*(head|tail)([ \t]+-[0-9]+)?)([ \t]+|$)/)) { gap[n] = gap[n] substr(rest, 1, RLENGTH); rest = substr(rest, RLENGTH + 1); continue }
        if (match(rest, /^>>?[ \t]*[A-Za-z0-9_.\/~-]+/)) { to_file = 1; gap[n] = gap[n] substr(rest, 1, RLENGTH); rest = substr(rest, RLENGTH + 1); continue }
        match(rest, /^[A-Za-z0-9_.\/:,=@%+~#-]*/); word[n] = substr(rest, 1, RLENGTH); rest = substr(rest, RLENGTH + 1)
        if (word[n] ~ /^#/) { print whole; exit }
        if (match(rest, /^("([^"$`\\]|\\")*"|\047[^\047]*\047)/)) { quote[n] = substr(rest, 1, 1); text[n] = substr(rest, 2, RLENGTH - 2); rest = substr(rest, RLENGTH + 1) }
        if (rest !~ /^([ \t;]|&&|$)/ || (word[n] == "" && !quote[n])) { print whole; exit }
        if (++n > 500) { print whole; exit }   # each word costs a copy of the rest
      }
      ends[++parts] = n - 1; starts[parts] = first
      for (part = 1; part <= parts; part++)
        if (starts[part] <= ends[part] && (!known(starts[part], ends[part]) || (to_file && parts > 1))) { print whole; exit }
      for (k = 1; k < n; k++) printf "%s%s%s", gap[k], word[k], quote[k] (out[k] ? "" : text[k]) quote[k]
      print gap[n]
    }'
}
# The rules up to "Commits, pushes" search the command as typed, once more without the quotes that a word can do without
# (`gh "pr" m'erg'e`), and once more as bare: its words as a shell reads them, also from the lines joined that a backslash
# splits. In the first two, quotes around a blank or an operator stay: "gh pr merge" is a text, and `-d' '` one word. In
# bare such a text is left out, because its words would look like part of the command, and an operator ends a word there.
# A redirection is left out too. One from a file outside /dev needs a blank behind it: `</code>` in a text looks the same.
shown=$cmd
# A call that only prints its help, and that is the whole command. No alias can have one of the names that stand here.
# gh also takes one of two words (`pr x`). When that was set before, the guard doesn't see what it stands for, here or anywhere.
help_call='^[[:blank:]]*(gh[[:blank:]]+(pr|repo|ruleset|run)[[:blank:]]+[a-z][a-z-]*|git[[:blank:]]+(commit|am|cherry-pick|revert|push))[[:blank:]]+(--help|-h)'
help_call+='([[:blank:]]+2>&1)?[[:blank:]]*(\|[[:blank:]]*(cat|less|(head|tail)([[:blank:]]+-(n[[:blank:]]*)?[0-9]+)?)[[:blank:]]*)?$'
[[ ! $cmd =~ $help_call ]] || exit 0
if [[ $cmd == *[\"\']* && $cmd != *$'\n'* && $cmd =~ ^[[:space:]]*(echo|printf|cd|git|gh)[[:space:]] ]]; then
  shown=$(without_texts <<<"$cmd"); [[ -n $shown ]] || shown=$cmd
fi
typed=$shown bare=$shown
if [[ $shown == *[\"\'\\\<\>]* ]]; then
  plain='([^[:space:]"'\''\\;&|<>()$`=][^[:space:]"'\''\\;&|<>()$`]*)?'
  unquote="s/\\\\([[:alnum:]\"'])/\\1/g; s/\"$plain\"/\\1/g; s/'$plain'/\\1/g"
  redirected='[0-9]*((&>>?|>[>&|]?)[[:space:]]*|<&|<[[:space:]]*\/dev\/)[^[:space:];&|()<>]+'
  redirected+='|[0-9]*<{1,3}[[:space:]]*[^[:space:];&|()<>]+([[:space:]]|$)'
  bare=$(set -o pipefail; { printf '%s\n' "$shown"; [[ $shown != *\\$'\n'* ]] || joined "$shown"; } | words | LC_ALL=C sed -E "s/$redirected/ /g") || broken "$no_program"
  typed+=$'\n'$(LC_ALL=C sed -E "$unquote" <<<"$shown")$'\n'$bare || broken "$no_program"
fi
# The command as typed, with its lines joined, and as in typed. What asks for a word anywhere in the command looks here.
anywhere=$cmd
[[ $cmd != *\\$'\n'* ]] || anywhere+=$'\n'$(joined "$cmd")
[[ $typed == "$cmd" ]] || anywhere+=$'\n'$typed
has() { grep -Eq -- "$1" <<<"$typed"; }

w='(^|[^[:alnum:]_-])'                                   # start of a word
# gh takes the flags of a command between its words too: `gh pr -R o/r merge`, `gh secret --env prod set`. It reads a
# long flag without `=`, and a short one of one letter, together with the next word, its value. A joined value
# (`-Ro/r`, `--repo=o/r`) takes none. gap is the blank between two words of a gh command, with any such flags in it.
part="([^[:space:];&|\"']|\\\\.|\"([^\"\\\\]|\\\\.)*\"|'[^']*'|[\$]\\([^()]*\\))"   # a character of a word, also behind a `\`, a quoted text or a $(...)
name="[^=[:space:];&|\"']"
flag="(--$name+=$part*|-[^-[:space:];&|\"']$part+|(--$name+|-[^-=[:space:];&|\"'])[[:space:]]+$part+)"
gap="[[:space:]]+(${flag}[[:space:]]+)*"
gh="${w}gh$gap"                                          # `gh`, up to its first word
# gh takes a method in any case, and --request is curl's name for the flag.
write_method='(-[[:alpha:]]*X|--method|--request)[[:space:]="'\'']*([Pp][Oo][Ss][Tt]|[Pp][Uu][Tt]|[Pp][Aa][Tt][Cc][Hh]|[Dd][Ee][Ll][Ee][Tt][Ee])|(^|[[:space:]])((-f|-F)([[:space:]]|=[^[:space:]])|(--field|--raw-field|--input)[[:space:]=])'
# gh api takes the value of -f and -F joined to the flag too (`-fname=x`), and -i can stand in front (`-if name=x`).
# The flag is its own only up to the next operator outside quotes, so `awk -F=` behind a pipe is none of it.
write_method+="|${gh}api([[:space:]]+$part+)*[[:space:]]+-i*[fF]"
write_method+="|${gh}-i*[fF][^[:space:]]"   # and in front of `api` (`gh -fname=x api`)
api_write="$write_method|(^|[[:space:]])(-d|--data[a-z-]*|--json)([[:space:]=]|$)"
# curl takes the value of -d, -F and -T joined to it too, and each can stand with other short flags (`-sd@f`, `-sT f`).
# Only curl's: `cut -d,` is none.
api_write+="|${w}curl([[:space:]]+$part+)*[[:space:]]+(-[sSfLkgiIvNnjqRZOJ0-9#]*[dFT]|--form(-string)?[[:space:]=]|--upload-file[[:space:]=])"

# --- Rules that hold in every repo ---------------------------------------------------

merge_only_auto="Only 'gh pr merge <n> --auto --rebase' is allowed: GitHub merges once the required checks pass. Merging now, or with --admin, is the user's call. When the command only mentions this, put the text in a file with the Write tool."
# A shell ends a word at an operator too (`gh pr merge;ls`). A quote, a comma, a backtick, a `(` or a `<` after
# it is left to a text. This rule takes an --auto anywhere for one; judge_gh, below, wants one for each merge.
if has "${gh}pr${gap}merge([[:space:]]|$)" || grep -Eq -- "${gh}pr${gap}merge[;&|)>]" <<<"$bare"; then
  if has '--admin' || ! grep -Eq -- '(^|[[:space:]])--auto([[:space:];&|()<>]|$)' <<<"$cmd"; then   # as typed: a quoted text can name it
    deny "$merge_only_auto"
  fi
fi

if has "${gh}api" && has 'pulls/[^[:space:]]+/merge([^[:alnum:]_]|$)|mergePullRequest|enablePullRequestAutoMerge'; then
  deny "Merge PRs only with 'gh pr merge <n> --auto --rebase'."
fi
# A header may give a call another method than the one that the rules read.
if [[ $cmd == *[Xx]-[Hh][Tt][Tt][Pp]-[Mm][Ee][Tt][Hh][Oo][Dd]-* ]] && has "${gh}api|${w}curl[[:space:]].*github"; then
  deny "Say the method of a call to GitHub with -X, so that the guard can check it."
fi

approved_reason="The 'approved' label is the user's sign-off on a flagged PR. Leave it for the user. When the command only mentions this, put the text in a file with the Write tool."
needs_review_reason="Only the user clears 'needs-review'. Leave the label on and tell the user the PR is waiting for them."
label_cmd="${gh}(pr|issue)${gap}(create|new|edit)|${gh}(api|label)|${w}curl[[:space:]]"
if has "$label_cmd"; then
  if has "(--add-label|--label|${w}-[defw]*l|labels|${gh}label)[^;&|]*${w}approved([^[:alnum:]_-]|$)|${w}-[defw]*l[\"']?approved([^[:alnum:]_-]|$)"; then
    deny "$approved_reason"
  fi
  # DELETE counts as an HTTP method or in `gh label delete`, not as a word inside a --jq filter.
  if has 'needs-review' && has "--remove-label|(-[[:alpha:]]*X|--method|--request)[[:space:]=]*[Dd][Ee][Ll][Ee][Tt][Ee]|${gh}label${gap}(delete|edit)|removeLabels|clearLabels"; then
    deny "$needs_review_reason"
  fi
  # These GraphQL mutations take ids, so the command can't be checked for which label it is.
  if has "${gh}api|${w}curl[[:space:]]" && has 'deleteLabel|removeLabelsFrom|clearLabelsFrom'; then
    deny "Deleting or removing labels through GraphQL could drop 'needs-review'. Leave labels alone and tell the user."
  fi
  # The method matches in any case, the flag only as written: `bug-fix deletes` is no -X. PATCH on an issue with a labels field replaces every label too.
  if has "${gh}api|${w}curl[[:space:]]" && has 'labels' \
    && { has '(-[[:alpha:]]*X|--method|--request)[[:space:]=]*([Pp][Uu][Tt]|[Dd][Ee][Ll][Ee][Tt][Ee])' \
         || grep -Eqi -- 'removeLabels|clearLabels' <<<"$typed" \
         || { has '(-[[:alpha:]]*X|--method|--request)[[:space:]=]*[Pp][Aa][Tt][Cc][Hh]' && has 'issues/[0-9]+'; }; }; then
    deny "Replacing or deleting PR labels through the API could drop 'needs-review'. Add labels with 'gh pr edit <n> --add-label <name>'."
  fi
fi

if has "${gh}repo${gap}(edit|delete|rename|archive)|${gh}(ruleset|rs)${gap}(create|edit|delete)"; then
  deny "Repo settings and rulesets are the user's. Give the user the command instead."
fi
# A list behind a repo that one variable or substitution names (`repos/$REPO/issues`) gets a part in front, so that it
# is not taken for a name. `merges`, `hooks` and `keys` are left out: a write to them reaches main or adds a way into the
# repo, so a path that ends in one counts as the repo's and is refused. GitHub has no PATCH, PUT or DELETE for a list, so
# beside a method that isn't written out as GET or POST the path stays: `$REPO` may be the owner of a repo called `actions`.
lists='issues|pulls|releases|labels|comments|dispatches|forks|milestones|deployments|actions|git|contents'
# This awk marks each line that has such a method, outside the quoted text of a field, with \001 in front. So does a flag
# that a variable or a brace is part of, and a line that would take long.
other_method='length($0) > 20000 { print "\001" $0; next }
  { s = " " $0; gsub(/[[:space:]](-[fF]|--field|--raw-field)([[:space:]]+|=)?([][A-Za-z0-9_.-]+=)?("[^"]*"|\047[^\047]*\047)/, " ", s)
  gsub(/(-[A-Za-z]*X|--method|--request)[[:space:]="\047]*([Gg][Ee][Tt]|[Pp][Oo][Ss][Tt])([^A-Za-z0-9_$`{]|$)/, " ", s)
  if (s ~ /[^A-Za-z0-9_-](-[A-Za-z]*X|--method|--request)|[[:space:]"\047]--?[A-Za-z]*[$`{]/) printf "\001"; print }'
flat=$typed
if [[ $typed == *repos/* && $typed == *\$* && $(LC_ALL=C awk "$other_method" <<<"$typed") != *$'\001'* ]]; then
  flat=$(LC_ALL=C sed -E "s#(repos/[\"']?(\\\$\([^()]*\)|\\\$\{?[A-Za-z0-9_]+\}?)[\"']?)/($lists)([[:space:]\"';&|)>?]|\$)#\1/_/\3\4#g" <<<"$typed")
fi
# Without the slash, an operator behind the name is taken for part of it. `<` is left to a <placeholder>.
repo_url='repos/[^/[:space:]]+/[^/[:space:]]+(/?([[:space:]\"'"'"']|$)|/[;&|)>])'
settings_reason="Repo settings, rulesets and branch protection are the user's. Give the user the command instead. When it writes something else, such as a comment, write its address out. When the command only mentions this, put the text in a file with the Write tool."
if has "${gh}api" && has "$write_method" && grep -Eq -- "rulesets|/protection|$repo_url" <<<"$flat"; then deny "$settings_reason"; fi   # curl: judge_curl, below
# The owner, the name or both can come from a variable or a substitution (`repos/$REPO`, `repos/"$(cat repo)"`). A script
# that reads such a path often writes elsewhere, so here the flag that writes has to stand in the same command of gh,
# before the path or behind it. Only a host and slashes may stand in front of `repos/`: `-F
# id="$(gh api "repos/$REPO" --jq .node_id)"` reads a repo for a field.
seg="(\\\$\([^()]*\)|\\\$[^(/[:space:]\"';&|)>]+)"   # a part of the path that only a run would tell
plain_seg="[^/\$[:space:]\"';&|)>]+"   # one that is written out
var_path="[\"']?([^[:space:];&|\"'=]*/)?repos/($seg(/($seg|$plain_seg))?|$plain_seg/$seg)/?"   # the path, with the quote before it
writes="[[:space:]]+((-[[:alpha:]]*X|--method|--request)[[:space:]=\"']*([Pp][Oo][Ss][Tt]|[Pp][Uu][Tt]|[Pp][Aa][Tt][Cc][Hh]|[Dd][Ee][Ll][Ee][Tt][Ee])[\"']?|-i*[fF]|(--field|--raw-field|--input)[[:space:]=]+)"
words="([[:space:]]+$part+)*"
# The gh commands that hold such a path and a flag that writes are cut out first: the patterns for where the two stand
# take Linux most of a minute on one text of 100 KB. A command longer than 2000 characters counts without them.
var_end="([[:space:];&|)>]|[\"']([^/]|$)|$)"   # behind a quote, a slash goes on to a path below the repo
# One more copy is searched, with continued lines joined, each $(...) and backticks made one word, and no quotes around a
# path: the bare copy has no quoted text with a blank, so a path such as "repos/$(cat repo)" is gone from it, and in the
# others a quoted `gh` starts a match that its closing quote ends. It holds the text twice, the first time with a $(...)
# around another one left as it is.
found=''
if [[ $typed == *repos/* ]]; then
  flat+=$'\n'$(joined "$shown" | LC_ALL=C sed -E 's/`[^`]*`/$_/g; s/\$\([^()]*\)/$_/g; p; s/\$\([^()]*\)/$_/g' | words |
    LC_ALL=C sed -E "/repos\//s/\"([^\"[:space:]]*)\"/\1/g")
  found=$(grep -Eo -- "${w}gh$words" <<<"$flat" | grep -E '[[:space:]]api([[:space:]]|$)' |
    LC_ALL=C awk "$other_method" | LC_ALL=C sed -E "/^"$'\001'"/!s#(repos/(\\\$\([^()]*\)|[^/[:space:]]+))/($lists)([[:space:]\"';&|)>]|\$)#\1/_/\3\4#g" | grep -E -- "[[:space:]]$var_path$var_end" | grep -E -- "$writes")
fi
[[ -z $found ]] || found=$(LC_ALL=C awk '/[[:space:]](-X|--method)[[:space:]=]*["\047]?[Gg][Ee][Tt]["\047]?([[:space:]]|$)/ && !/(-X|--method)[[:space:]=]*["\047]?([Pp][OoUuAa]|[Dd][Ee])/ { next } 1' <<<"$found")
if [[ -n $found ]] && { ! LC_ALL=C awk 'length($0) > 2000 { exit 3 }' <<<"$found" ||
     grep -Eq -e "${w}gh$words$writes$part*${words}[[:space:]]+$var_path$var_end" -e "${w}gh${words}[[:space:]]+${var_path}[\"']?$words$writes" <<<"$found"; }; then
  deny "$settings_reason"
fi

# The mutations name no path. judge_api and judge_curl, below, have the rule for the REST calls.
reactions_reason="Reactions on GitHub are the user's marks. Leave them to the user: don't add or remove one. If this command only reads them, run the read on its own and the other call after it."
if has 'addReaction|removeReaction' && has '[Mm]utation' &&
   { { has "${gh}api" && has 'graphql'; } || { has "${w}curl[[:space:]]" && has 'api[.]github|GITHUB_' && has 'graphql|GRAPHQL'; }; }; then
  deny "$reactions_reason"
fi
# A path of the reactions, or of one of them, whose id may be any word. A repo, a branch and a file may be called
# reactions too.
reactions_path='/reactions(/([^/?#]+|[$`].*))?/?([?#].*)?$'
no_reaction='repos/[^/$`]+/reactions(/[^/?#]+)?/?([?#].*)?$|repos/([^/]+/[^/]+|[$][^/]*)/(git|contents)/'
is_reactions() { [[ $1 =~ $reactions_path && ! $1 =~ $no_reaction ]]; }
# Text that names them: a path, or the field that holds one.
names_reactions='/reactions([^[:alnum:]_.-]|$)|reactions(_url|[.]url)'
# A path that ends in a name, or in the number behind one, is no path of reactions, whatever its variables hold.
known_end='/[A-Za-z_-]+(/[0-9]+)?/?([?#].*)?$'
# For a call whose path or method only a run would tell, the whole command says whether it may write to reactions.
reacts=0 may_react=0
if has 'reactions'; then
  reacts=1
  ! { has "$names_reactions" && has "$write_method"; } || may_react=1
fi

# A run that was stopped may have left no other trace, and a report is made from artifacts. Reading, starting and
# stopping a run are fine. judge_api and judge_curl, below, have the rule for the words that a variable holds.
runs_reason="Workflow runs, their logs and their artifacts show what a check did. Leave them: only the user deletes one. When the command deletes something else, run that by itself. When the command only mentions this, put the text in a file with the Write tool."
runs_path='(repos|repositories)/(\$\([^)]*\)|[^[:space:]])*/actions/(runs|artifacts)/[^[:space:]]'
delete_method='(-[[:alpha:]]*X|--method|--request)[[:space:]="'\'']*[Dd][Ee][Ll][Ee][Tt][Ee]'
if has "${gh}run${gap}delete([^[:alnum:]_-]|$)"; then deny "$runs_reason"; fi
if has "$delete_method" &&
   { { has "${gh}api" && has "$runs_path"; } || { has "${w}curl[[:space:]]" && has "github[^/[:space:]]*/$runs_path"; }; }; then
  deny "$runs_reason"
fi
any_run='(^|/)actions/(runs|artifacts)/[^/?#]'
# Only a run's logs can be deleted, so a path that ends in them is a run's, whatever stands in front. Not one that may
# name something `logs`, as a branch.
run_logs='/logs/?([?#].*)?$'
named_logs='(^|[)`])[^()`]*/((git|contents|labels|environments|variables|secrets|teams|packages|starred)/|caches[?])'
# A path in a repo that names something else, such as a comment or a cache, is no run, whatever its id holds.
no_run='^[^$`]*repos/([^/]+/)?[^/]+/(issues|pulls|comments|releases|labels|git|contents|deployments|environments|hooks|keys|actions/(caches|secrets|variables))/'
# A folder called logs is in many commands: only a path that ends in it, beside a flag that can name the method, counts.
ends_in_logs='/logs/?([^[:alnum:]_/-]|$)' method_flag='(^|[^[:alnum:]_-])(-[[:alpha:]]*X|--method)'
# As for reactions: may a call whose path or method only a run would tell delete one?
may_delete=0
if has "(^|[^[:alnum:]_-]|-[[:alpha:]]*X)[Dd][Ee][Ll][Ee][Tt][Ee]([^[:alnum:]_-]|$)" &&
   { has "/(runs|artifacts)([^[:alnum:]_-]|$)|${w}run([^[:alnum:]_-]|$)" || { has "$ends_in_logs" && has "$method_flag"; }; }; then
  reacts=1
  ! { has '/actions/([^[:space:]]*/)?(runs|artifacts)([^[:alnum:]_-]|$)' && has "$delete_method"; } || may_delete=1
fi

# agent-automerge: an agent may pause auto-merge, only the user resumes it. This denies running
# `resume` (after the script's name and any flags, in one simple command), not naming the file.
resume_reason="Only the user resumes auto-merge ('agent-automerge resume'). Pausing is allowed: 'agent-automerge pause'. When the command only mentions this, put the text in a file with the Write tool."
if has "${w}agent-automerge[\"']?([[:space:]]+-[^[:space:];&|]*)*[[:space:]]+[\"']?resume([^[:alnum:]_-]|$)"; then
  deny "$resume_reason"
fi
# reads_signoff, below, finds the runs this rule doesn't, when the text may hold that name: whole, or its end behind something that
# a run fills in (`$A-automerge`, `a{g,b}ent-automerge`, `printf %s-automerge`, `xargs -IX X-automerge`). `run-automerge.sh` is
# another file.
names_automerge=0
part_of_name='agent-automerge|xargs|parallel|(^|[^[:alnum:]_.-])((((a?g)?e)?n)?t)?-automerge|([$%]|\\[xu0-7])[[:alnum:]_.-]*-automerge'
[[ $typed != *-[Aa][Uu][Tt][Oo][Mm][Ee][Rr][Gg][Ee]* ]] || ! grep -Eqi -- "$part_of_name" <<<"$typed" || names_automerge=1
# The sign-off script and its Touch ID helper are the user's: the script adds the `approved` label
# after a fingerprint. The block below runs only when the command text names `signoff-agent-pr` or
# `touchid.swift`, in any case. Inside it, a command that runs one of the files (by its name or through a shell,
# `eval`, `env`, `xargs`, a loop, an `if` or `swift`) is denied, and one that only names them (grep,
# cat, git add) is allowed; quotes and backslashes inside a name are ignored. A command with a `claude`
# run anywhere in it that names `signoff-agent-pr` is denied too. That one is a tripwire: it does not
# see a prompt that comes from a file or is built at run time, and the fingerprint prompt is the check
# that holds. runs_signoff cuts the command into simple commands at ; & | ( ) and backticks outside quotes (and at
# $( and backticks inside double quotes). reads_signoff, further down, takes the words that a shell gets, and also sees
# the script behind a program the guard doesn't know, in a pipe, and as a copy or a link that the command makes. A name
# built at run time or by a glob is not caught. Where the command can't be cut (no awk) or is too long to check in the
# hook's time, it is denied.
# The longest command checked, in bytes (the C locale counts a multibyte character as several, which only errs
# toward denying). Bash 3.2 is quadratic on a backslash-heavy command in a multibyte locale: 8000 took 20 s there.
signoff_max=4000
signoff_too_long() { local LC_ALL=C; (( ${#cmd} > ${1:-signoff_max} )); }   # signoff_too_long [another limit]
# One simple command per line, and a line of \001PIPE where a | was. Each is written as soon as it
# is cut, so a long word costs a pass over it, not a copy per character.
simple_commands() {
  printf '%s' "$cmd" 2>/dev/null | LC_ALL=C awk 'BEGIN { RS = "\001" } {
    s = $0; n = length(s); q = ""; st = 1
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (c == "\\" && q != "\047") { escaped = ++i; continue }
      if (q == "\047") { if (c == "\047") q = ""; continue }
      if (q == "\"") {
        if (c == "\"") q = ""
        else if (substr(s, i, 2) == "$(") { print substr(s, st, i - st); i++; st = i + 1 }
        else if (c == "`") { print substr(s, st, i - st); st = i + 1 }
        continue
      }
      if (c == "\047" || c == "\"") { q = c; continue }
      if (c ~ /[;&|()`]/ && !(c == "&" && substr(s, i - 1, 1) ~ /[<>]/ && escaped != i - 1)) {   # not at the & of `2>&1`
        print substr(s, st, i - st)
        if (c == "|") print "\001PIPE"
        st = i + 1
      }
    }
    print substr(s, st)
  }' 2>/dev/null
}
# The leading option words of a command (those before the first word that is not one), padded with
# spaces. -n and -typecheck count only there. A word starting with + is one too: `bash -n +n` runs.
lead_options() {
  lead=' '
  local w
  for w in "$@"; do
    [[ $w == -* || $w == +* ]] || break
    lead+="$w "
  done
}
# takes_value: a program that starts another one, and an option of it whose value is the next word.
takes_value='^(sudo -([^CDRTUghprtu-]*[CDRTUghprtu]|-(user|other-user|group|host|prompt|chdir|chroot|close-from|command-timeout|role|type))'
takes_value+='|doas -[^aCu-]*[aCu]|env -([^aCPSu-]*[aCPu]|-[auc][a-z0-9]*)|nice -([^n-]*n|-adjustment)|timeout -([^ks-]*[ks]|-(kill-after|signal))'
takes_value+='|xargs -([^EIJLPRSadns-]*[EIJLPRSadns]|-(arg-file|delimiter|max-args|max-procs|max-chars|process-slot-var))'
takes_value+='|stdbuf -([ioe]|-(input|output|error))|caffeinate -[^tw-]*[tw]|xcrun --?(sdk|toolchain)|time -([^fo-]*[fo]|-[fo][a-z]*)|exec -[^a-]*a)$'
signoff_names='(signoff-agent-pr|touchid\.swift)([^[:alnum:]_-]|$)'
# To a Mac's disk, a name is the same in capitals.
small_names() { sed -E 's/[Ss][Ii][Gg][Nn][Oo][Ff][Ff]-[Aa][Gg][Ee][Nn][Tt]-[Pp][Rr]/signoff-agent-pr/g; s/[Tt][Oo][Uu][Cc][Hh][Ii][Dd]\.[Ss][Ww][Ii][Ff][Tt]/touchid.swift/g; s/[Aa][Gg][Ee][Nn][Tt]-[Aa][Uu][Tt][Oo][Mm][Ee][Rr][Gg][Ee]/agent-automerge/g'; }
# Sets i to the place in words of the program that runs, behind the ones that run another. xargs is 1 when `xargs` is one of these.
find_program() {
  local w runner=''
  i=0 xargs=0
  while (( i < ${#words[@]} )); do
    w=${words[i]}
    if [[ -n $runner && "$runner $w" =~ $takes_value ]]; then i=$((i + 2)); continue; fi
    case $w in
      [\$\`]*|'{'?*) break ;;
      env|genv|exec|caffeinate|time|nice|stdbuf|sudo|doas|xargs|timeout|xcrun|*/env|*/genv|*/caffeinate|*/time|*/nice|*/stdbuf|*/sudo|*/doas|*/xargs|*/timeout|*/xcrun)
        runner=${w##*/} runner=${runner/genv/env} i=$((i + 1)); [[ $runner != xargs ]] || xargs=1 ;;
      command) [[ ${words[i + 1]:-} == -[vV] ]] && i=${#words[@]}; i=$((i + 1)) ;;
      '>'|'>>'|'<'|function) i=$((i + 2)) ;;
      *=*|-*|[0-9]*|'>'*|'<'*|'{'|'!'|do|then|else|elif|if|while|until|nohup|setsid|builtin) i=$((i + 1)) ;;
      *)
        # A wrapper by its path (/usr/bin/env) is still a wrapper.
        if [[ $w != *=* ]]; then
          case ${w##*/} in
            nohup|setsid) i=$((i + 1)); continue ;;
          esac
        fi
        break ;;
    esac
  done
}
runs_signoff() {
  local LC_ALL=C   # bytes, as in the awk: bash 3.2 is quadratic on multibyte text, and nothing here needs it
  local segs seg claude_run=0 words i xargs base lead
  segs=$(simple_commands) || return 2
  segs=$(tr -d "\"'\\\\" <<<"$segs" | small_names | sed -E 's/([^[:space:]<>&])([<>])/\1 \2/g')   # `claude<x`
  while IFS= read -r seg; do
    [[ $seg == $'\001PIPE' ]] && continue
    [[ $seg == *[![:space:]]* ]] || continue
    read -ra words <<<"$seg"
    find_program
    if (( i < ${#words[@]} )); then
      base=${words[i]##*/}
      lead_options "${words[@]:i+1}"
      local rest=" ${words[*]:i+1} "
      case $base in
        signoff-agent-pr) return 0 ;;
        swift*) [[ $rest =~ touchid\.swift([^[:alnum:]_-]|$) && $lead != *" -typecheck "* ]] && return 0 ;;
        source|.|eval) [[ $rest =~ $signoff_names ]] && return 0 ;;
        bash|sh|zsh|dash|ksh|fish)
          # -n alone is a syntax check; with -c the string runs, wherever the -n stands, and a + option
          # (+n) turns -n off again.
          if [[ $rest =~ $signoff_names ]]; then
            [[ $lead =~ [[:space:]]-[a-zA-Z]*n[a-zA-Z]*[[:space:]] && ! $lead =~ [[:space:]]-[a-zA-Z]*c[a-zA-Z]*[[:space:]] && $lead != *" +"* ]] || return 0
          fi ;;
        claude) claude_run=1 ;;
      esac
    fi
  done <<<"$segs"
  # A tripwire: any claude run in a command that names the script is denied, wherever the name ends up.
  # It does not see a prompt that comes from a file or is built at run time; the fingerprint prompt is
  # the check that holds.
  if (( claude_run )) && [[ $cmd == *signoff-agent-pr* || $(tr -d "\"'\\\\" <<<"$cmd") == *signoff-agent-pr* ]]; then return 0; fi
  return 1
}
# The same with the words that read_commands gives, for what stands behind an unknown program, in a string, a pipe, a copy, a link or
# a variable. A file that may be a copy of the script, and a variable or a {} that may hold its name, count as `signoff-copy`.
copies=' ' texts=0
# users_own <what stands behind the script's name>: whether this run is the user's. Of agent-automerge only `resume` is, or a word
# that may be it.
users_own() {
  [[ $signoff_names == *automerge* ]] || return 0
  [[ " $* " != *' pause '* && " $* " != *' status '* && $* == *[\$\`{*?[]* || $* == *resume* || " $* " == *' signoff-copy '* ]]
}
# What reads a file or takes a text. Behind any other program, a script's name is taken for what that program starts.
readers='git|gh|curl|wget|echo|printf|cat|bat|less|more|head|tail|sed|[ef]?grep|rg|ag|ls|stat|file|wc|nl|od|xxd|strings|diff|cmp|comm|sort|uniq|cut|tr|tee|cp|mv|ln|rm|touch|chmod|chown'
readers+='|install|rsync|ditto|dd|tar|mkdir|shellcheck|shfmt|gsed|column|delta|openssl|patch|xattr|code|tree|cloc|trash|md5(sum)?|shasum|sha[0-9]+sum|cksum|jq|which|type|whence|command|test|\[\[?|:|true|false|cd|pushd|ps|p?kill|pgrep'
readers+='|for|select|case|in|basename|dirname|realpath|readlink|export|local|declare|typeset|readonly|return|exit|set|read|unset|function|alias|#.*'
linters='(prettier|eslint|biome|markdownlint(-cli2?)?|ruff|black|isort|flake8|pylint|mypy|pyright|yamllint|actionlint|zizmor|codespell|typos)(@.*)?'
# What stands in front of a linter that another program starts: `uv run --with x ruff`, `bunx prettier`.
starts_linter='^(uvx|npx|bunx|(uv|bun|pnpm|yarn|npm|poetry|pipx)( tool)? (run|exec|x|dlx))( (--(with|from|package|python|project|group|extra)|-p) [^ ]+| -[^ ]+)*$'
# A string that begins with a sign of the shell, a variable or a redirection.
starts_command='^[[:space:]]*([!{(]|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]|[0-9&]*[<>]+&?[^<>[:space:]]+[[:space:]])'
languages='python[0-9.]*|ruby|node|bun|deno|php|g?awk|perl|osascript|expect'
starts_signoff() { # starts_signoff <words of a simple command>
  local words=("$@") i xargs base rest w k letters=''
  find_program
  (( i < ${#words[@]} )) || return 1
  base=${words[i]##*/} k=$((i + 1))
  if [[ ${words[i]} == [\$\`{]* && ${words[i]} =~ $signoff_names ]]; then ! users_own "${words[@]:i}" || unsure=1; return 1; fi   # `$(which ...)`, `${S:-...}` or a brace
  # A program in a variable that looks like a shell, and reads the pipe.
  if (( named )) && [[ ${words[i]} =~ ^\$.*SH(ELL)?\}?$ || ( ${words[i]} == \$* && " ${words[*]:k} " == *' -s '* ) ]]; then ! users_own "${words[@]:k}" || unsure=1; return 1; fi
  (( ! xargs )) || words+=(signoff-copy)   # xargs puts the names that it reads behind its command
  rest=" ${words[*]:k} "
  case $base in
    signoff-agent-pr | agent-automerge) users_own "${words[@]:k}" ;;
    signoff-copy) ! users_own "${words[@]:k}" || unsure=1; return 1 ;;
    swift*) [[ $rest != *" -typecheck "* && ( $rest =~ $signoff_names|\ signoff-copy\  || $rest == *' - '* ) ]] ;;
    eval) signoff_text "${words[*]:k}" ;;
    source|.) [[ ${words[k]:-} =~ $signoff_names|^(signoff-copy$|/dev/) ]] && users_own "${words[@]:k+1}" ;;
    bash|sh|zsh|dash|ksh|fish)
      while [[ ${words[k]:-} == [-+]?* ]]; do   # its options, and the value of -o
        [[ ${words[k]} == --* ]] || letters+=${words[k]}
        [[ ${words[k]} != *[oO] && ${words[k]} != --*file ]] || k=$((k + 1))
        k=$((k + 1))
      done
      w=${words[k]:-}
      if [[ $letters == *c* ]]; then
        [[ ! " ${words[*]:k+1} " =~ $signoff_names|\ signoff-copy\  ]] || copies+='$0 $1 $2 $3 $@ $* '   # what stands behind the string
        signoff_text "$w"
      elif [[ $letters == *n* && $letters != *+* ]]; then return 1
      elif [[ $letters == *s* || $w =~ ^(-|/dev/(stdin|fd/[0-9]+))?$ ]]; then (( ! known )) && [[ $rest != *' --version '* ]] && users_own "${words[@]:k}"
      else [[ $w =~ $signoff_names|^signoff-copy$ ]] && users_own "${words[@]:k+1}"; fi ;;
    git|gh)   # an alias, and the program of a setting or an option
      for (( ; k < ${#words[@]}; k++ )); do
        case ${words[k]} in
          -c) w=${words[k+1]:-} w=${w#*=} ;;
          config|alias) w=${words[${#words[@]}-1]} ;;
          bisect) w=${words[*]:k+2} ;;
          foreach|-x|--exec|--extcmd) w=${words[*]:k+1} ;;
          --exec=*|--extcmd=*) w=${words[k]#*=} ;;
          *) continue ;;
        esac
        [[ ! $w =~ $signoff_names ]] || ! signoff_text "${w#!}" || return 0
      done
      return 1 ;;
    vi | vim | nvim) [[ $rest =~ $signoff_names && $rest == *'!'* ]] && users_own "$rest" ;;
    find)
      for (( ; k < ${#words[@]}; k++ )); do
        [[ ! ${words[k]} =~ ^-(exec|ok)(dir)?$ ]] || { starts_signoff "${words[@]:k+1}"; return; }
      done
      return 1 ;;
    *)
      if [[ $base =~ ^($languages)$ ]]; then
        # perl hands a script to the shell of its first line.
        [[ $base == perl && $rest =~ ^(\ -[tTuUwW]+)*\ ([^ ]*/)?signoff-(agent-pr|copy)\  ]] ||
          [[ $rest =~ $signoff_names && $rest =~ (system|popen|spawn|exec|subprocess|script\ |\`) ]] && users_own "$rest"; return
      fi
      [[ ! $base =~ ^($readers|$linters)$ ]] || return 1
      if [[ $base =~ ^fd(find)?$ ]]; then   # with -x, it starts a program for what it finds
        [[ $rest =~ \ -(-exec|[a-zA-Z]*[xX]) ]] || return 1
        [[ $signoff_names == *automerge* || ! $rest =~ $signoff_names ]] || unsure=1
      fi
      [[ ${words[i]} != *failing-calls/check || $rest != *' --script '* ]] || return 1
      for (( ; k < ${#words[@]}; k++ )); do
        w=${words[k]%%[[:space:]]*} w=${w##*/}   # also of a string that it runs, as `watch` does
        [[ ! $w =~ ^$linters$ || ! ${words[*]:i:k-i} =~ $starts_linter ]] || return 1
        if [[ $w =~ ^($signoff_names|signoff-copy)$ ]]; then
          # Most programs that get the name of agent-automerge only read the file.
          [[ $signoff_names == *automerge* && $cmd != *resume* ]] || ! users_own "${words[@]:k}" || unsure=1
          return 1
        fi
        [[ $w =~ ^($readers|$languages|(ba|z|da|k|fi)?sh|swift.*|source|eval|find|xargs|env|time)$ || ${words[k]} =~ $starts_command ]] || continue
        if [[ ${words[k]} == *[[:space:]]* ]]; then signoff_text "${words[k]}"; else starts_signoff "${words[@]:k}"; fi
        return
      done
      return 1 ;;
  esac
}
# Whether a text that a shell runs starts one of the files, or may.
signoff_text() { reads_signoff "$1"; [[ $? != 1 ]]; }
# reads_signoff <text>: 0 when it starts one of the files, 1 when it doesn't, 2 when it can't be read and 3 when an unknown program or
# a substitution may.
reads_signoff() {
  local LC_ALL=C unsure=0 known=0 named=0 seen='' chain='' array='' dollar='$' records line fields words=() w i k target
  (( ++texts <= 100 )) || return 2   # each takes about 15 ms
  [[ $1 != *find* && $1 != *xargs* ]] || copies+='{} '
  records=$(read_commands "$1" 0 0 1) || [[ $? == 4 ]] || return 2   # 4: a shell refuses the text too
  records=$(small_names <<<"$records")
  [[ $'\n'$records == *$'\n'end ]] || return 2
  while IFS= read -r line; do
    IFS=$'\037' read -ra fields <<<"$line"$'\037'
    case ${fields[0]:-} in
      '(')   # behind an array, its words come once more as a command
        w=${words[*]: -1}
        [[ $w =~ ^([A-Za-z_][A-Za-z0-9_]*)\+?=($'\035'|$) && $1 == *"${w%%=*}=("* ]] && array=${BASH_REMATCH[1]}
        continue ;;
      text | text-ssh)
        reads_signoff "$(tr '\033\036' '$\n' <<<"${fields[2]:-}")"
        case $? in 0) return 0 ;; 1) known=1 ;; 2) return 2 ;; esac
        continue ;;
      run) ;;
      *) continue ;;
    esac
    [[ ${fields[1]} == "$chain" ]] || named=0
    [[ $seen != "${fields[1]}".* ]] || named=1   # behind the end of a ( ) that may print the script
    words=() target=''
    for (( k = 4; k < ${#fields[@]}; k++ )); do
      w=${fields[k]#$'\034'}; w=${w//$'\036'/$'\n'}; w=${w//$'\033'/$dollar}
      if [[ $w == '>' ]]; then target+="${fields[k+1]##*/} "; k=$((k + 1)); continue; fi
      if [[ $w == '<' ]]; then k=$((k + 1)); [[ ! ${fields[k]:-} =~ $signoff_names && $copies != *" ${fields[k]##*/} "* ]] || named=1; continue; fi
      # A program that a variable names, and an alias.
      if [[ $w =~ $signoff_names && ( $w =~ ^[A-Za-z0-9_]*(EDITOR|VISUAL|PAGER|BROWSER|SHELL|ENV|ASKPASS|COMMAND|SSH|DIFF|LESSOPEN)= || ${words[0]:-} == alias ) ]]; then
        ! signoff_text "${w#*=}" || return 0
      fi
      line=${w##*[/=]} line=${line/#\$\{/\$}
      [[ $line == '{}' ]] || line=${line%%[\}\[]*}
      if [[ -n $line && $copies == *" $line "* ]]; then
        if [[ $w =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then w=${w%%=*}=signoff-copy; else w=signoff-copy; fi
      fi
      words+=("$w")
    done
    if [[ -n $array ]]; then [[ ! "${words[*]:-} " =~ $signoff_names ]] || copies+="\$$array "; array=''; continue; fi   # the words of an array
    if (( ${#words[@]} )); then ! starts_signoff "${words[@]}" || return 0; fi
    known=0
    [[ ! " ${words[*]:-} " =~ $signoff_names|[\ =]signoff-copy\  ]] || named=1
    [[ -z $seen || ! ${words[0]:-} =~ ^(\}|done|fi|esac)$ ]] || named=1   # the end of a group, which may print the script
    (( ! named )) || seen=${fields[1]}
    # Where the command puts what it reads of the script, itself or through a pipe, and the variables that hold its name.
    if (( named )); then
      copies+=$target
      (( ${#words[@]} )) || words=('')
      w=${words[${#words[@]}-1]##*[/,]}
      # The program that gets the name, also in a group and behind one that starts it.
      for (( i = 0; i < ${#words[@]} - 1; i++ )); do [[ ${words[i]} == command || ! ${words[i]##*/} =~ ^($readers)$ ]] || break; done
      case ${words[i]##*/} in
        cp|ln|mv|install|rsync|ditto) copies+="${w%\}} " ;;
        tee) for w in "${words[@]:i+1}"; do copies+="${w##*/} "; done ;;
        set) copies+='$1 $2 $3 $@ $* ' ;;
        for|select) copies+="\$${words[i+1]:-} " ;;
        read) for w in "${words[@]:i+1}"; do copies+="\$$w "; done ;;
      esac
      for (( k = 0; k < ${#words[@]}; k++ )); do
        w=${words[k]}
        if [[ $w =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*signoff-agent-pr|.*agent-automerge|signoff-copy) ]]; then copies+="\$${BASH_REMATCH[1]} "
        elif [[ $w == of=* ]]; then copies+="${w##*[/=]} "
        elif [[ ${words[i]} == curl && $w =~ ^(-[a-zA-Z]*o|--output)$ ]]; then w=${words[k+1]:-}; copies+="${w##*/} "; fi
      done
    fi
    chain=${fields[1]}; [[ ${fields[2]} != 1 ]] || named=0   # behind `&&`, the next command reads nothing of it
  done <<<"$records"
  return $(( unsure ? 3 : 1 ))
}
signoff_reason="Signing off a PR is the user's: '/signoff-agent-pr' asks for a fingerprint, then adds 'approved'. Leave the PR waiting and tell the user."
signoff_unsure="The guard can't tell whether this starts the sign-off, which is the user's. Read the file with cat, grep or shellcheck. When the command only mentions this, put the text in a file with the Write tool."
names_signoff=0
if grep -Eqi -- "signoff-agent-pr|touchid\.swift" <<<"$({ printf '%s\n' "$cmd"; [[ $cmd != *\\$'\n'* ]] || joined "$cmd"; } | tr -d "\"'\\\\")"; then
  names_signoff=1
  could_not_check="The guard could not check this command for a sign-off run (it is too long, or it could not be parsed). Put long text in a file with the Write tool and pass the file."
  if signoff_too_long; then
    deny "$could_not_check"
  fi
  runs_signoff; rc=$?
  if (( rc == 0 )); then
    deny "$signoff_reason"
  elif (( rc != 1 )); then
    deny "$could_not_check"
  fi
fi
# The gate's and the review's repo variables are the user's to change. Reading them is fine. A
# variable's name is not case-sensitive, so neither is this match.
gate_var='AGENT_(AUTOMERGE|GATE_MODEL|REVIEW_MODE|APP_CLIENT_ID)'
gate_var_reason="AGENT_AUTOMERGE, AGENT_GATE_MODEL, AGENT_REVIEW_MODE and AGENT_APP_CLIENT_ID are the user's to change. Pause with 'agent-automerge pause'; the user resumes."
if grep -Eqi -- "${gh}variable${gap}(set|delete|remove)([[:space:]][^;&|]*)?[[:space:]][\"']?${gate_var}[\"']?([^[:alnum:]_]|\$)" <<<"$typed"; then
  deny "$gate_var_reason"
fi
if has "${gh}api|${w}curl[[:space:]]" && has "$api_write" && grep -Eqi -- "$gate_var" <<<"$typed"; then
  deny "$gate_var_reason"
fi

# The Keychain holds the review token and the app's key. Asking whether an item is there is fine.
# Asking for its value (-w, -g) is not, wherever in the command the item's name and the flag are, and
# neither is dumping the Keychain.
if has "${w}security[[:space:]<>]([^;&|]*[[:space:]])?dump-keychain" ||
   { has "${w}security[[:space:]<>]" && has 'claude-review-oauth|agent-forge-app-key' && has '[[:space:]]-[[:alpha:]]*[wg][[:alpha:]]*([^[:alnum:]_-]|$|claude-review-oauth|agent-forge-app-key)'; }; then
  deny "The Keychain holds the review token and the app's key. Only agent-repo-setup reads them."
fi

# The environments hold those two secrets and say which branch may read them. Listing them is fine.
# --env stands behind the last word, or before it, where it takes the next word or a joined one. Behind it, a quoted
# value may hold an operator (`--body "$(cat key.pem | base64)"`).
environments_reason="Environments and their secrets are set by agent-repo-setup."
env_before="(--env(=|[[:space:]]+)|-e[[:space:]]*)$part+$gap"
if has "${gh}secret${gap}(set|delete|remove)([[:space:]][^;&|]*)?[[:space:]](--env([[:space:]=]|$)|-e)" ||
   has "${gh}secret${gap}(set|delete|remove)([[:space:]]+$part+)*[[:space:]]+(--env([[:space:]=]|$)|-e)" ||
   has "${gh}(secret${gap})?${env_before}(secret${gap})?(set|delete|remove)([^[:alnum:]_-]|$)" ||
   { has "${gh}api|${w}curl[[:space:]]" && has "$api_write" && has '(repos|repositories)/[^[:space:]]*/environments'; }; then
  deny "$environments_reason"
fi

skipped_hooks="Git hooks always run. Fix whatever the hook reports instead of skipping it."
# The git hooks of a session come in variables of its environment. hook_names finds those, and what may stand for them, in a word
# that takes variables away.
session_hooks="The git hooks of this session come with its environment. Leave git's variables there as they are, and don't start git without them. Give git a setting of your own with git -c <key>=<value> or, for a program that starts git itself, with GIT_CONFIG_GLOBAL=<file>."
stays_hooked() { [[ -n $on_host ]] || deny "$session_hooks"; }   # another machine has no hook of this session
hook_names='GIT_(CONFIG_(COUNT|KEY|VALUE|PARAMETERS|[]*?@[{}$])|CONFIG[]*?@[{}$]|EXEC_PATH|[]*?@[{}$ ])|--local-env-vars'
# The command of a hook manager that takes its hooks out of the repo.
! has "${w}(pre[-_]commit|lefthook|husky|overcommit)((@|==)[^[:space:]]*)?([[:space:]]+-[^[:space:]]*([[:space:]]+(auto|on|off))?)*[[:space:]]+(--)?uninstall([^[:alnum:]_-]|$)|${w}overcommit([[:space:]]+[^-;&|[:space:]][^;&|[:space:]]*)?([[:space:]]+-[^[:space:]]*)*[[:space:]]+(-[a-z]*u|--un[a-z]*)([^[:alnum:]_-]|$)" ||
  deny "$skipped_hooks When the command only mentions this, put the text in a file with the Write tool."

# --- Commits, pushes, and calls that change settings, reactions or runs ---------------

# Whether the text $1 has the words of a command that is judged here. `env -S` is one, whatever it runs: its string can
# spell a command in a way that no rule here sees.
names_one() {
  [[ $1 == *[\"\'\\]* || $1 == *git* || $1 == *gh* || $1 == *curl* || $1 == *actions/* || $1 == *env* ]] || near_hooks "$1" || return 1   # each test below needs one of these
  local text=$1 option='(^|[^[:alnum:]_]|\$[[:alnum:]_]+)-([[:alnum:]]*[S$`]|-[a-z-]*[$`]|-s(p[a-z-]*)?([^[:alnum:]-]|$))'
  [[ $text != *\\$'\n'* ]] || text+=$'\n'$(joined "$1")   # both, because a backslash in a comment joins nothing
  [[ $text != *\\[nt]* ]] || text+=$'\n'$(sed 's/\\[nt]/ /g' <<<"$text")   # `printf` makes them a newline and a tab
  text=$(tr -d "\"'\\\\" <<<"$text") || broken "$no_program"
  { [[ $text == *git* ]] && grep -Eq -- '(^|[^[:alnum:]_])(commit|am|citool|quiltimport|cherry-pick|revert|push|send-pack|remote-(https?|ftps?|ext|fd)|fast-import)([^[:alnum:]_-]|$)|(git|[$][^[:space:]]+)([^;&|]|[<>]&)*[[:space:]](replay|history)([^[:alnum:]_-]|$)|--con(t(i(n(ue?)?)?)?)?([^[:alnum:]_-]|$)|git([^;&|]|[<>]&)*[[:space:]]--sk(ip?)?([^[:alnum:]_-]|$)' <<<"$text"; } ||   # --continue and --skip, also cut short
    { [[ $text == *curl* ]] && grep -Eq -- 'rulesets|/protection|repos/|/actions/(runs|artifacts)/' <<<"$text"; } ||
    { { { [[ $text == *actions/* ]] && grep -Eq -- '/(runs|artifacts)([^[:alnum:]_-]|$)' <<<"$text"; } ||
        { [[ $text == *gh* && $text == */logs* ]] && grep -Eq -- "$ends_in_logs" <<<"$text" && grep -Eq -- "$method_flag" <<<"$text"; }; } &&
      grep -Eqi -- '(^|[^[:alnum:]_-]|-[[:alpha:]]*x)delete([^[:alnum:]_-]|$)' <<<"$text"; } ||
    { [[ $text == *reactions* ]] && grep -Eq -- 'curl|(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-]|$)' <<<"$text"; } ||
    { [[ $text == *merge* ]] && grep -Eq -- '(^|[^[:alnum:]_-])merge([^[:alnum:]_-]|$)' <<<"$text" &&   # not mergedAt
      grep -Eq -- '(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-]|$)' <<<"$text"; } ||
    { [[ $text == *git* || $text == *gh* ]] && { [[ $text == *--no-v* ]] || grep -Eqi -- 'core\.hookspath|hook\.(agent-forge-|.*\.enabled)|--exec-path=' <<<"$text"; }; } ||
    [[ $text == *git* && $text =~ $hook_switch ]] ||
    { near_hooks "$text" && grep -Eq -- "$takes_hooks" <<<"$text"; } ||
    { grep -Eq -- '(^|[^[:alnum:]_.-])g?env([^[:alnum:]_.-]|$)' <<<"$text" && grep -Eq -- "$option" <<<"$text"; }   # an -S, or a variable that may spell it
}
hook_switch='(HUSKY|HUSKY_SKIP_HOOKS|LEFTHOOK|LEFTHOOK_EXCLUDE|SKIP_SIMPLE_GIT_HOOKS|OVERCOMMIT_DISABLED?|SKIP_CHECKS|SKIP_HOOKS)[+]?=|SKIP[+]?=([^$0f[:space:];&|)]|0[^[:space:];&|)]|f([^a]|a([^l]|l([^s]|s([^e]|e[^[:space:];&|)]))))|[$]([^(]|[(][^(]))'   # not `SKIP=$((SKIP+1))`, `SKIP=0` and `SKIP=false`
# Whether the text $1 may name the folder of the hooks, also in a pattern (`.git/h*`).
near_hooks() { [[ $1 == *hook* || $1 == *husk* || $1 == *.git/h* ]]; }
takes_hooks='(^|[^[:alnum:]_.-])(cd|pushd|-C|rm|mv|chmod|unlink|trash|truncate|find)([[:space:]]|&>|[<>][&|]?)([^;&|]|[<>][&|]|&>)*(\.git/h|husk|\.git-?hooks|git-path hooks|hooks[Pp]ath\)|-dir\)/hooks|hooks\)?/+(pre|post|commit|prepare|applypatch|reference|sendemail|proc|push-to|fsmonitor|p4)-'
too_long_for="$takes_hooks"')|(^|[^[:alnum:]_.-])(cd|pushd)[[:space:]]+[^[:space:];&|]*\.git/*([[:space:];&|)]|$)'   # behind a limit, where the word hooks alone isn't enough
takes_hooks+='|hooks/*([[:space:];&|)]|$)|hooks?[][*?{},]|hooks\)?/+([^[:space:]/]*[][*?{]|\.))'
# The programs that count under another name too, and the git commands that matter behind such a name or a variable.
stand_in='(git|gh|curl|(ba|z|da|k|fi)?sh)' judged_command='(commit|am|cherry-pick|revert|push|send-pack|rebase|merge|pull)'
takes_command='^(g?tar|bsdtar|rsync|scp|sftp|entr|script|flock|g?sort|g?split|su|runuser|sg|hyperfine)$'   # in one of their words
escapes='\\([xuU][0-9A-Fa-f]|[0-7][0-7])'   # they can spell any of those words
spelled='[a-z]\{[a-z]*(,[a-z]*)+\}|\{[a-z]*(,[a-z]*)+\}[a-z]'   # so can pu{s,}h
spelled+='|[a-z]["'\'']*\$[{A-Za-z_]|\$\{[^{}]*\}["'\'']*[a-z$]|\$[A-Za-z_][A-Za-z0-9_]*["'\'']*(["'\''][a-z]|\$)'   # and pu${X}h, $X"h", $A$B
# Whether the text $1 has those words, or may spell them.
may_name() { names_one "$1" || [[ $1 =~ $escapes || ( $1 == *git* && $1 =~ $spelled ) ]]; }
# Whether the text $1 calls GitHub: with gh, or with a curl that can lead there. A smoke test calls its own server many times.
# A variable stands for that server when the text sets it to an address of this machine and has its name elsewhere only
# behind a `$` or a `${`.
own_server="(^|[[:space:];&|])[A-Za-z_][A-Za-z0-9_]*=[\"']?https?://(localhost|127\.0\.0\.1)(:[0-9]+)?[\"']?([[:space:];&|]|\$)"
calls_github() {
  local text=$1 name
  ! grep -Eq -- "${gh}(api|pr|issue|label|repo|workflow|variable|secret|ruleset|rs|ssh-key|gpg-key)([^[:alnum:]_-]|$)" <<<"$1" || return 0
  grep -Eq -- "${w}curl[[:space:]]" <<<"$1" || return
  name=$(grep -Eo -- "$own_server" <<<"$1" | LC_ALL=C sed -E '2,$d; s/^[^A-Za-z_]//; s/=.*//')
  [[ -z $name ]] || grep -Eq -- "(^|[^\${A-Za-z0-9_])$name([^A-Za-z0-9_]|\$)" <<<"$(LC_ALL=C sed -E "s~$own_server~\\1\\4~g" <<<"$1")" ||
    text=$(LC_ALL=C sed -E "s/[$](${name}|[{]${name}[}])([^A-Za-z0-9_]|\$)/localhost\\2/g" <<<"$1")
  grep -Eqi -- "github|repos/|${w}curl[[:space:]]+([^;&|]*[^:;&|[:space:]][[:space:]]+)?[\"']?[\$\`]" <<<"$text"
}
# Whether the command's text has a call that writes to GitHub.
writes_github() {
  { has "${gh}api" && has "$write_method"; } || { has "${w}curl[[:space:]]" && has "$api_write"; } ||
    has "${gh}(repo|workflow|variable|secret|label|ruleset|rs|ssh-key|gpg-key)${gap}(set|delete|remove|edit|disable|enable|add|sync|rename|archive|unarchive|autolink|deploy-key)([^[:alnum:]_-]|$)"
}
# Whether the text $1 has the pattern $2, with $3 for each newline. With grep, because the bash of a Linux takes seconds for these
# patterns on a long text.
finds() { grep -Eq -- "$2" <<<"$(tr '\n' "$3" <<<"$1")"; }
joins() { [[ $1 == *git* && $1 =~ merge|pull|-ref|branch ]] && finds "$1" "$joins" "$2"; }
cleans_env() { [[ $1 == *env*git* ]] && finds "$1" "$clean_env" "$2"; }
runs_behind_path() { [[ $1 == */* && $1 =~ [[:space:]]$judged_command ]] && finds "$1" "$behind_path" "$2"; }
# needs_reading [text]: whether a command that is too long, or such a text in it, has the words of something that the guard judges.
# It asks for the same as the test in front of the rules, but a variable, a {a,b}, a shell or a curl alone isn't enough. It goes by
# words, so it's no protection against a command that hides them.
needs_reading() {
  local takes_hooks=$too_long_for cmd=${1-$cmd} anywhere=${1-$anywhere} typed=${1-$typed}
  joins "$anywhere" ' ' || cleans_env "$anywhere" ' ' || runs_behind_path "$anywhere" ' ' || may_name "$cmd" || calls_github "$typed" ||
    has "${w}gh([^[:alnum:]_-]|$)" || { has "${w}curl([^[:alnum:]_-]|$)" && grep -Eqi 'github|repos/' <<<"$anywhere"; } ||
    (( names_signoff || names_automerge )) || [[ $anywhere =~ $hook_names || "cd $cwd" =~ $takes_hooks || $anywhere =~ $feeds_shell ]]
}
feeds_shell='[|][[:space:]]*([^[:space:];&|]*/)?(ba|z|da|k|fi)?sh([^[:alnum:]_.-]|$)|(^|[^[:alnum:]_.-])((ba|z|da|k|fi)?sh|source|\.)[[:space:]]*(<\(|<<<)'   # `... | sh`, which may get any words
# For a command with more to judge than the hook's time allows.
# give_up [limit]: too_long takes the limit out of the message and writes it down. `give_up unread` is for a text that it can't read
# for another reason: refused when the command has the words that the guard looks for.
give_up() {
  if [[ ${1:-} == unread ]]; then local takes_hooks=$too_long_for; ! { may_name "$cmd" || calls_github "$typed"; } || deny "$could_not_read"; exit 0; fi
  deny "$could_not_read (limit: ${1:-${FUNCNAME[1]:-}, line ${BASH_LINENO[0]}})"
}
choice='\{[^{}]*,'   # so can a variable or {a,b} inside one: pu${X}h, pu{s,}h
# A shell that gets a text of the command may run words that stand nowhere in it (`echo cHVzaA== | base64 -d | sh`).
gets_text='(^|[^[:alnum:]_.-])((ba|z|da|k|fi)?sh|source|chmod|parallel|\.)([^[:alnum:]_.-]|$)'
behind_path="/[^[:space:]]+[[:space:]](([^;&|]|[<>]&)*[[:space:]])?$judged_command([^[:alnum:]_-]|\$)"   # `./g push`, where ./g may be a link to git
joins='(^|[^[:alnum:]_-])((merge|pull|update-ref|symbolic-ref)([^[:alnum:]_-]|$)|branch[^[:alnum:]_-](([^;&|]|[<>]&)*[^[:alnum:]-])?-([a-zA-Z]*[mMcC]|-mo|-cop))'
clean_env='(^|[^[:alnum:]_.-])g?env[[:space:]<>](([^;&|]|[<>]&)*[[:space:]])?-'   # an `env` with an option
names_one "$cmd" || [[ "cd $cwd" =~ $takes_hooks || $cmd =~ $escapes || $cmd =~ $choice || $cmd == *[\$\`]* || ( $cmd == *[\|\<\>]* && $cmd =~ $gets_text ) || ( $anywhere == *GIT_* && $anywhere =~ $hook_names ) ]] || runs_behind_path "$anywhere" ' ' || cleans_env "$anywhere" ' ' || joins "$anywhere" ' ' ||
  { [[ $typed == *gh* || $typed == *curl* ]] && has "${w}(gh|curl)([^[:alnum:]_-]|$)"; } || (( names_signoff || names_automerge )) || exit 0

# `-n` alone or in a group (`-anm`) at the end of what echo or printf prints: a flag that skips the hooks of commit and am. A
# letter that takes a value has the rest (`-nm x`). Without one, an `-n` in front of other words is the option of echo.
ends_in_n='[[:space:]]["'"'"']?-[aeiopqsvz]*n[aeiopqsvz]*([cCFmStu][^)`;|&}]*)?["'"'"']?[[:space:]]*'
# Reads $1 the way a shell does (quotes, $( ), backticks, heredocs, comments, redirections) and prints, in the
# order they run, the simple commands that matter here. One per line, its fields separated by \037:
#   run <chain> <1|0> <2|1|0> <words>   a command that has a word such as git, cd or bash in it, or that sets a
#                               variable. The first flag is 1 when `&&` follows it. The second is 2 when it is sure to
#                               run (nothing it waits for, no `if`), and 1 when it is sure to run if the
#                               parentheses around it do
#   text <chain> <string>       a heredoc, a here-string or the words of an `echo` or a `printf`, when the command
#                               could run it. It is data when the command runs no text (a shell that reads its input
#                               or a string, `eval`, `trap`, `ssh`, a variable) and no file that it also names
#                               somewhere else: `bash scripts/lint.sh` runs none of the text, `bash x.sh` after
#                               `cat > x.sh` or `cp a x.sh` may. The heredoc of the last `ssh` in front of it is a
#                               text-ssh
#   ( and )                     a subshell or a substitution, one in an unquoted heredoc too: a `cd` in it ends with it
#   done <1|0>                  the end of a `for` or a `select`, whose words came as a `run`; 1 when it has a `break`
#   clones                      printed first: the command clones a repo
#   aside ...                   a line that only the rules about hooks need: a run without its `run`, or another one
#   other                       from here on a program ran that may remove files, printed once
#   or <chain>                  this chain stands behind a `||`, so its first command may be skipped
#   args <words> and back       around the commands of a function's body, which come again where the function is called
#   with <words>                in front of args: what stands before the name of the function, with the switch of a hook manager in it
#   changed                     printed first: a shell gets a text of the command that another program has changed
#   exports <words>             an `export HUSKY`, a * for a `set -a`, and a - for a `set +a`. Nothing else that the line sets counts
#   body and bodied             around the body of a function: what it exports counts only where the function is called
#   aside unread <words>        a call of such a function behind the first 300 lines of this kind
#   unhooks                     a loop, a sum or a builtin such as `printf -v` gives a variable of the hook another value
# read_commands <text> <cautious> <reacts> [1]: the switches are arguments, because a function sees the variables of its callers. With
# the 1, every simple command is a run, and a file that it reads or writes is a `<` or a `>` and the name of the file in it.
# Commands joined by `&&` share a chain: each runs only if the ones before it worked. A chain inside parentheses
# has the outer chain's number in front (2.5 is inside 2).
# Words come without their quotes, with \036 for a newline, with \033 for a `$` in single quotes or after a backslash (a
# `$` like any other in the second reading), and after a \034 when a shell may cut them into several. An array is one
# word, with a \035 in front of its words and behind each of them. A substitution that
# prints a changed text has a \002 behind its bracket, and so has the name of the file that a `<(...)` stands for.
# A `git` inside a string is text, not a command.
# Exits 4 when a quote or a parenthesis never closes (then the text was not read the way the shell reads it), and 3
# when there is more to judge than the hook's time allows: 100 lines, or 5000 words in one command.
read_commands() {
  local hooks=''; ! near_hooks "$anywhere$here" || hooks=1
  printf '%s' "$1" 2>/dev/null | LC_ALL=C other_names="${twins[*]%%=*}" awk -v cautious="$2" -v reacts="$3" -v all="${4:-0}" -v hooks="$hooks" -v takes_value="$takes_value" -v takes_command="$takes_command" -v ends_in_n="$ends_in_n\$" \
    -v stand_in="$stand_in" -v judged_command="$judged_command" -v elements="$elements" -v adds="$(( adds || follows ))" '
  # A word grows in parts, so that a long one is not copied once per character. loose is 1 when it has a variable, a
  # substitution or a brace outside quotes: a shell may cut it into several words, so it is printed after a \034.
  function add(s) { part = part s; has = 1; if (length(part) > 250) { word = word part; part = "" } }
  function end_word(   k, name) {
    if (!has) return
    if (word part == "}" && !quoted && !at && defs[nested] != "" && nested > nests[d]) { word = part = ""; has = 0; end_command(); part = "}" }   # zsh needs no `;`
    word = word part
    if (d && arrays[d] && word ~ /^[$][{][(]/) word = "$"   # a value of an array, which only zsh can tell
    if (word ~ /^([$][({]|`)\002/ && (arrays[d] || (at && line ~ /\037(export|local|declare|readonly|typeset)(\037|$)/))) sub(/\002/, "", word)   # names and values
    if (word == "case" && leads && !redirect && last !~ /^(for|function)$/) { if (d) cased[d]++; if (!quoted) tests[d + 0] = 2 }
    if (d && word == "esac" && (leads || last ~ /^(fi|done|esac|\})$/) && cased[d]) cased[d]--
    if (word ~ /^(esac|\})$/) tests[d + 0] = 0
    idle = elements && (arrays[d] || tests[d + 0])   # no program stands here
    if (redirect ~ /^<>?$/) feed = changed_in(word) ? 2 : written[base(word)] + 0
    else if (redirect ~ /</) feed = changed_in(word) ? 2 : 1
    else if ((redirect || last ~ /^(-o|--?out(put)?)$/ || word ~ /^(--output|of)=/) && word !~ /^\/dev\//) targets = targets "\037" base(word)
    if (redirect ~ /</ && feed && program ~ /^([}]|done|fi|esac)$/) closed = 2   # what the group makes of it
    if (d && began && (redirect ~ /^<([>&]|<<)?$/ || (redirect ~ /^>/ && fd == "2") || (redirect == ">&" && word == "1"))) {
      while (C[began - 1] ~ /[ \t]/) began--
      drop_from[++drops] = began; drop_to[drops] = i
    }
    if (redirect == "<<") { heredoc[++waiting] = word; expands[waiting] = !quoted }
    else if (redirect == "<<<") text(word)
    else if (redirect) { named[base(word)]; if (all && redirect ~ />|<$/) line = line "\037" (redirect ~ />/ ? ">" : "<") "\037" word }
    else {
      if (word ~ /^(-[^aCPSu-]*S|--s|[$`]|-.*[$`])/ && has_env) keep = 1
      if (word == "xargs" && line ~ /\037rtk(\037proxy)?$/) at = 1   # rtk runs it
      value = at && (runner " " last) ~ takes_value; front = at && !value   # `sudo -u <name> <command>`: only the command is in front
      # The word that xargs puts its input in place of: behind -I or -J, or joined to them, to a GNU -i or to --replace=.
      if (at && runner == "xargs") {
        if (value && last ~ /[IJ]$/) swap = word
        else if (!value && word ~ /^(-[^EIJLPRSadnsi-]*[IJi]|--replace=)./) { swap = word; sub(/^(-[^EIJLPRSadnsi-]*[IJi]|--replace=)/, "", swap) }
      }
      if (match(word, /[$][{][A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?:*=/)) { sets = 1; name = substr(word, RSTART + 2, RLENGTH - 3); sub(/(\[.*)?:*$/, "", name); ours[name] }
      if (word ~ /^([^=]*\/)?(git(-[a-z-]+)?|cd|pushd|popd|eval|curl|ssh|watch|parallel)$/ || (program ~ takes_command && word ~ /[ \t\036$`]/) || (front && word ~ /^(trap|([^=]*\/)?(rm|mv|mkdir))$|^[^=]*[$`]/) || ((at || last ~ /^[+]/) && word ~ /GIT_/)) keep = 1
      if (idle) script = 0
      else if (script && word !~ /^[-+]/ && script != 2) { runs_file(word); script = 0 }   # the first word after a shell that is no option
      else if (script == 2) script = 1
      else if (script && word ~ /^-[a-zA-Z]*n/) script = 0     # it only checks
      else if (script && word ~ /^-[a-zA-Z]*[cs]/) { runs_text = 1; script = 0 }
      else if (script && word ~ /[oO]$/) script = 2
      else if (front && word ~ /[$`\/]/ && word !~ /^([A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?=.*|.*\/(ba|z|da|k|fi)?sh)$/) runs_file(word)
      else if (!front || word ~ /=/) named[base(word)]
      if (!idle && (word ~ /^([^=]*\/)?(ba|z|da|k|fi)?sh$/ || (front && base(word) ~ /^(source|[.]|(ba|z|da|k|fi)?sh|[$](BASH|SHELL))$/))) {
        if (front || last !~ /^(-s|--shell)$/) keep = script = 1   # not in `shellcheck -s bash x.sh`, but in `sudo -s bash`
      } else if (!idle && (word ~ /^([^=]*\/)?(ssh|eval|parallel)$/ || (front && word == "trap"))) runs_text = 1
      ends = front && word == "break" ? 1 : ends && word ~ /^[0-9]+$/ ? word : 0   # `break 2` ends the loop around its own one too
      more = ends; for (k = nested; more > 0 && k > 0; k--) if (loops[k] != "{") { breaks[k] = 1; more-- }
      if (front && word ~ /^(echo|printf)$/) { says = length(line word) + 3; printf_ = word == "printf" }
      if (at) {   # no word yet but variables, options and commands that run another one
        if (front && word ~ /^([A-Za-z_][A-Za-z0-9_]*\+?=.*|read|unset|shift)$/) sets = 1
        if (front && word ~ /^(exec|([^=]*\/)?(sudo|doas|g?env|time|nice|stdbuf|timeout|xargs|caffeinate|xcrun))$/) { runner = base(word); sub(/^genv/, "env", runner) }
        if (!value && base(word) !~ /^(git(-[a-z-]+)?|gh|scalar|cd|pushd|popd|echo|printf|test|\[\[?|true|false|:|set|shopt|exit|return|break|continue|sleep|wait|ls|cat|pwd|rm|mv|cp|mkdir|touch|chmod|grep|rg|sed|awk|head|tail|sort|uniq|wc|cut|tr|tee|diff|jq|date|which|type|basename|dirname|mktemp|curl|wget)$/) other = word
        at = (last " " word) !~ /^command -[vV]$/ && (value || last ~ /^(function|for)$/ || word ~ /^([A-Za-z_][A-Za-z0-9_]*\+?=.*|-.*|[0-9.]+[smhd]?|([^=]*\/)?(sudo|doas|g?env|time|nohup|setsid|caffeinate|nice|stdbuf|timeout|xargs|xcrun)|exec|command|builtin|noglob|nocorrect|repeat|coproc|export|local|declare|readonly|typeset|function|for|if|while|until|then|do|else|elif|!|\{)$/)
        if (!at) { program = base(word); if (word ~ /[$`]/) varies = 1 } else other = ""   # it was no command, but a word in front of one
      } else at = word ~ /^-(exec|ok)(dir)?$/   # of find
      if (leads) {   # still among the words a command can start with
        if (word ~ (cautious ? "^(if|for|while|until|case|select|[{])$" : "^(if|while|until|case|select|[{])$")) block++   # the body of a `for` runs
        if ((word ~ /^(fi|esac|\})$/ || (word == "done" && (cautious || loops[nested] != "for"))) && block) block--
        if (word == "{" && def != "") { out[++m] = "body"; free++ }
        if (word ~ /^(for|select|while|until|\{)$/) { loops[++nested] = word; defs[nested] = word == "{" ? def : ""; def_at[nested] = m + 1; feeds[d, nested] = word == "{" ? feed : 0; mosts[d, nested] = mixed[d, nested] = 0; has_do[nested] = breaks[nested] = 0; if (word ~ /^[fs]/) keep = 1 }
        else if (word == "do") has_do[nested] = 1
        else if (word == "done") { while (nested > nests[d] && loops[nested] == "{") nested--; end_loop() }
        else if (word == "}") { if (loops[nested] == "{") end_loop(); if (loops[nested] ~ /^[fs]/ && !has_do[nested]) end_loop() }   # for x in a; { ...; }
        leads = last ~ /^(function|for)$/ || word ~ /^(function|for|if|while|until|then|do|else|elif|time|!|\{)$/ || (last word) == "time-p"
      }
      if (front && word ~ /^[A-Za-z_][A-Za-z0-9_]*=/) {
        k = index(word, "="); name = substr(word, 1, k - 1); delete file_of[name]
        if (changed_in(word)) tainted[name]
        if (is_foreign(substr(word, k + 1))) delete ours[name]; else ours[name]
        if (word !~ /[(`]/) file_of[name] = base(substr(word, k + 1))
      } else ours[word]   # `read A`
      # A program changes a file that is among its words, or prints a text that is: code for an interpreter, or a command.
      if (written[base(word)] > takes) takes = written[base(word)]
      if (word ~ /\/63\002/ || (program ~ ("^" takes_code "$") ? word ~ /^(-[a-zA-Z]*[ceEpr]|--eval|--print)$/ : program == "jq" ? word ~ /^(-[a-zA-Z]*n[a-zA-Z]*|--null-input)$/ : program ~ /awk$/ && word ~ /BEGIN/) || (!says && word ~ ("(git|gh)[^\036]*[ \t]" judged_command))) takes = 2
      last = word; k = (loose && word ~ /[$`]|\{.*,/ ? "\034" : "") word; line = line "\037" k; count++
      if (front) swap_from = length(line)   # xargs leaves its own words and the name of the program as they are
      if (d && fills[d]) items[d] = items[d] k "\035"
      if (word ~ /^(.*\/)?g?env$/) has_env = 1
      if (base(word) in copies) { copied = 1; if (front || word ~ /\//) keep = 1 }
      def = last_word == "function" ? may_be() word : ""; last_word = word
    }
    word = part = redirect = ""; has = joins = quoted = loose = 0
  }
  # Keeps a string that the command may run. Whether it could is clear at the end.
  function text(s) { out[++m] = "text\037" outer chain "\037" s; from[m] = 0; free++ }
  # What `printf` prints of its words: the format, with the other words in it, as often as it takes them all.
  function format(s,   word, words, k, t, round, used, left) {
    words = split(s, word, "\037"); k = word[1] == "--" ? 2 : word[1] == "-v" ? 3 : 1; round = k
    if (word[k] !~ /%/) return s
    if (length(s) > 5000) { lost = 1; return s }
    do {
      for (left = word[round]; match(left, /%[-+ #0-9.]*[a-zA-Z%]/); left = substr(left, RSTART + RLENGTH))
        t = t substr(left, 1, RSTART - 1) (substr(left, RSTART + 1, 1) == "%" ? "%" : word[++k])
      t = t left
    } while (k > round && k < words && ++used < 200)
    if (k > round && k < words) lost = 1
    return t
  }
  function say(s) { gsub(/\037/, printf_ ? "\036" : " ", s); text(s) }   # `printf` may put each word on a line of its own
  function base(path,   parts) {   # ${F} is $F, and the file that the command gave F
    if (path ~ /[$]/) { gsub(/[{}\034]/, "", path); if (path ~ /^[$][A-Za-z0-9_]+$/ && substr(path, 2) in file_of) path = file_of[substr(path, 2)] }
    return parts[split(path, parts, /[\/=]/)]
  }
  # A file that the command runs. One that only a run would tell, or that is its input, may be any text in it.
  function runs_file(path) { if (path ~ /\/63\002/) changed = 1; if (path ~ /^(\/(dev|proc)\/|\$\{[^{}]*\}$)/ || base(path) ~ /[$`*?[{%]/) runs_text = 1; ran[base(path)] }
  # Whether s holds a changed text, itself or in a variable.
  function changed_in(s,   name) {
    if (s ~ /\002/) return 1
    if (s ~ /[$]/) for (name in tainted) if (s ~ ("[$][{]?" name "([^A-Za-z0-9_]|$)")) return 1
    return 0
  }
  # Whether the words s hold nothing but what comes from outside the command, as in `J=$(curl ...); echo "$J"`. foreign has
  # the substitutions that print such a text, and ours the variables that hold another one.
  function is_foreign(s,   name, k) {
    if (s !~ /[$`]/) return 0
    for (name in foreign) while (k = index(s, name)) s = substr(s, 1, k - 1) substr(s, k + length(name))
    while (match(s, /[$][{]?[A-Za-z_][A-Za-z0-9_]*[}]?/)) {
      name = substr(s, RSTART + 1, RLENGTH - 1); gsub(/[{}]/, "", name)
      if (name in ours) return 0
      s = substr(s, 1, RSTART - 1) substr(s, RSTART + RLENGTH)
    }
    gsub(/\037-[neE]+|%[sb]|\\n|[\034\037 ]/, "", s)
    return s == ""
  }
  # Notes what the command that ends here prints: 1 is a text of the command, 2 is one that a program has changed, 1.5 is
  # one among the output of other commands, and 0 is anything else. feed says so of its input, takes of its words, and
  # written of each file. feeds is the input of the group or the loop around it, mosts the most that a command in it
  # prints, mixed whether one prints anything else, and closed what the group that ended here prints.
  function all_of() { return mosts[d, nested] == 1 && mixed[d, nested] ? 1.5 : mosts[d, nested] }
  function pass_on(after,   gives, k, n, part, all, name, xargs, reads) {
    if (line == "" && !closed && targets == "") return
    xargs = line ~ /\037([^\037]*\/)?xargs\037/
    if (says) gives = changed_in(line) || (feed && xargs) ? 2 : is_foreign(substr(line, says)) ? 0 : 1
    else if (line == "" || program ~ /^(\}|done)$/) gives = closed
    else if (program ~ /^(fi|esac)$/) gives = mosts[d, nested]
    else if (place(program) in prints && line !~ /^\037(typeset|declare)\037/) gives = feed || takes ? 2 : prints[place(program)]
    else if (program ~ /^(-[vV]|which|type|ls|basename|dirname|realpath)$/ || (takes < 2 && line ~ ("\037" takes_code "(\037-[^\037]+)*(\037-(\037.*)?)?$"))) gives = 0   # a name, or what the code in its input prints
    else { gives = feed > takes ? feed : takes; if (gives && program !~ /^(cat|tee|cp|mv|ln|install)$/) gives = 2 }
    reads = program !~ /^(e?grep|rg|man|which|type)$/ && (xargs ? line ~ (shell "(\037-[^\037]*)*\037-[a-zA-Z]*c(\037\034?[{%@][^\037]*)?$") : script || program == "parallel" || line ~ (shell "(\037[-+][^\037]*[oO]\037[^\037]*|\037[-+][^\037]*)*\037-[abd-zA-Z]*s") || line ~ ("(" shell "|\037(source|[.]))\037/dev/(stdin|fd/0)"))
    if (reads && feed == 2) changed = 1
    if (reads && waiting) to_shell[waiting] = 1
    # The files that get it stand behind a `>` or an -o, or are the words of a program that copies.
    if ((feed && !(feed == 1.5 && program ~ /^g?(sed|awk)$/)) || says || (gives && (program == "" || program ~ /^(base(32|64)|xxd|rev|tac|openssl|cp|mv|ln|install|[}]|done|fi|esac)$/))) {
      all = program !~ /^(tee|cp|mv|ln|install)$/ || count > 50
      n = split((all ? "" : line) targets, part, "\037")
      for (k = 1; k <= n; k++) { name = base(part[k]); if (all && name != "" && written[name] < gives) written[name] = gives; if (name == program) all = 1 }
    }
    if (gives > mosts[d, nested]) mosts[d, nested] = gives; else if (!gives) mixed[d, nested] = 1
    feed = after == "|" ? gives : feeds[d, nested]; closed = takes = 0; targets = ""
  }
  # A pattern for just this text.
  function literal(s,   k, c, pattern) {
    for (k = 1; k <= length(s); k++) { c = substr(s, k, 1); pattern = pattern (c ~ /[A-Za-z0-9_]/ ? c : c ~ /[\\^]/ ? "\\" c : "[" c "]") }
    return pattern
  }
  # Whether the command that ends here sets a variable of the hook in another way than with a word that judge reads.
  function unhooks(   name) {
    name = "GIT_(CONFIG_(COUNT|KEY|VALUE|PARAMETERS)[A-Z0-9_]*|EXEC_PATH)"
    return line ~ ("[$][{]" name "::=|\037" name "\\[[^\037]*=|^(\037(do|then|else|elif|if|while|until|time|!|[{]))*\037(for|select)\037" name) ||
      (program == "printf" && line ~ ("\037-v\037?" name)) || (program ~ /^(mapfile|readarray|getopts|vared|integer|float)$/ && line ~ ("\037" name)) ||
      ((program == "let" || (kinds[d] == "(" && tests[d] == 1)) && line ~ ("([+][+]|--)[ \t\037]*" name "|(^|[^$A-Za-z0-9_])" name "[ \t\037]*([+][+]|--|([-+*/%^&|]|<<|>>)?=([^=]|$))"))   # in a sum
  }
  # The first and the last words of a long line, and the ones that may name a hook.
  function about_hooks(line,   n, k, word, few) {
    n = split(line, word, "\037")
    for (k = 2; k <= n; k++) if (k < 9 || k > n - 20 || word[k] ~ /hook|husk|[$`]/) few = few "\037" word[k]
    return few
  }
  # The switches of a hook manager that the command which ends here puts into the environment, a * for a `set -a`, and a - for a `set +a`.
  function exports(   n, k, word, names) {
    if (program ~ /^set(opt)?$/) return line ~ /\037(set(\037([-+][A-Za-z]+|[a-z]+))*\037(-[A-Za-z]*a[A-Za-z]*|-o\037allexport)|setopt\037(.*\037)?all_?export)(\037|$)/ ? "\037*" : line ~ /\037set\037(.*\037)?[+]([A-Za-z]*a[A-Za-z]*|o\037allexport)(\037|$)/ ? "\037-" : ""
    if (line !~ /^(\037(do|then|else|elif|if|while|until|time|!|\{|command|builtin|[A-Za-z_][A-Za-z0-9_]*=[^\037]*))*\037(export|(declare|typeset|local)\037(.*\037)?-[A-Za-z]*x[A-Za-z]*)\037/ || line ~ /\037export\037(.*\037)?-[a-z]*n/) return ""
    for (k = split(line, word, "\037"); k > 1; k--) if (word[k] ~ /^\034?(HUSKY|LEFTHOOK|SKIP|OVERCOMMIT)[A-Z_]*([+]?=|$)/) names = "\037" word[k] names
    return names
  }
  # after is "&", "|" or empty: the `&&` or the pipe that follows.
  function end_command(after,   moves, piped, bare, k) {
    end_word(); redirect = ""
    if (line ~ /GIT_(CONFIG|EXEC_PATH)/ && unhooks()) { out[++m] = "unhooks"; free++ }
    # In front of what runs no program: the words of an array, a sum, what follows a && in a [[ ]], and a pattern of a case.
    inert = elements && (arrays[d] || tests[d + 0] == 1 || (tests[d + 0] && line ~ /^\037[^\037]*$/)) ? "\037:" : ""
    if (line ~ /^(\037(if|while|until|then|do|else|elif|time|!|\{))*\037\[\[(\037|$)/) tests[d + 0] = 1
    if (line ~ /\037\]\](\037|$)/) tests[d + 0] = 0
    if (sums) gsub(/\002/, "", line)
    if ((elements || adds) && line ~ /\037(mapfile|readarray|read|printf\037-v[^\037]*|set\037[-+][A-Za-z]*A)(\037|$)|\037[{]?[A-Za-z_][A-Za-z0-9_]*\[[^\037]*\]\+?=/) sets = 2   # it may fill an array
    if (adds && line ~ /\037\034[{]?[A-Za-z_][A-Za-z0-9_]*\[[^\037]*\]\+?=/) sets = 2
    second = adds && line ~ /\037(declare|typeset|local)\037(.*\037)?-[A-Za-z]*n[A-Za-z]*\037/; if (second) sets = 1   # `local -n r=$1`
    if (other != "" && !others++) { out[++m] = "other"; free++ }
    other = ""
    if (script) runs_text = 1   # a shell with no file reads its input
    # A program that another name stands for from here on, and one that a path names, which may be a link.
    if (program ~ /^(ln|cp|mv|install|ditto|rsync|dd|cat|hash)$/ && line targets ~ ("(^|[\037/ =])" stand_in "[)`]?(\037|$)|\037\034?[$]") || (program ~ /^(ln|cp|mv)$/ && copied)) {
      if (program == "cat") line = line targets
      keep = 1; copies[base(program == "cat" ? targets : last)]
    } else if (program == "ln") keep = 1
    else if (line ~ /^\037[^\037=]*\/[^\037]*\037/ && line ~ ("\037" judged_command "(\037|$)")) keep = 1
    pass_on(after)
    if (line ~ /\037(([^\037]*\/)?gh\037repo|([^\037]*\/)?git(\037-[cC]\037[^\037]*|\037-[^\037]*)*)\037clone\037/) clones = keep = 1
    if (line ~ /\037([^\037]*\/)?(scalar\037(.*\037)?clone|gh\037repo\037(fork|(create|new)\037(.*\037)?(--template|-p|--add-readme)))[\037=]/) keep = 1
    if (match(line, /\037\034?([^\037]*\/)?gh\037/)) {
      bare = substr(line, RSTART + RLENGTH - 1)
      if (bare ~ /\037(merge|alias|config)(\037|$)|^\037(pr\037)?\034?[$][{]?[@*]/ || (reacts && bare ~ /\037(api|run)(\037|$)/)) keep = 1
      # Any other call but a plain read, up to 300 without a place among the 100 lines: a script may post many comments.
      else if (!keep && (bare !~ /^\037(api|[a-z]+\037(view|list|status|diff|checks|watch|download))(\037|$)/ || bare ~ /\037\034?(-[A-Za-z]*[XfF]|--(method|field|raw-field|input)|(-[^\037]*)?[$`{])/)) { keep = 1; if (++calls <= 300) free++ }
    }
    if (!keep && line ~ /[$`]/ && line ~ ("\037" judged_command "(\037|$)")) varies = keep = 1   # `mytool $G push`
    if (sets == 2) line = keep ? line : substr(line, 1, 2000)   # the name of the array is enough
    if (sets && !keep) { if (length(line) > 2000 || ++setters > (sets == 2 ? 1000 : 300)) { late = length(line) <= 2000 && line ~ switched; sets = 0 } else free++ }
    if (keep && (varies || program == "ln" || program ~ takes_command) && ++varied <= 300) free++   # a cheap one: most are no command that is judged here
    # Behind a switch of a hook manager, a path may be a script that the command wrote.
    by_path = 0
    if (line ~ /\037\034?(HUSKY|LEFTHOOK|SKIP|OVERCOMMIT)/) a_switch = 1
    else if (a_switch && !keep && !sets && !all && line ~ /^(\037(do|then|else|elif|if|while|until|time|!|\{))*\037\034?[^\037=]*\/[^\037]*(\037|$)/ && ++paths <= 100) by_path = 1
    later = program in soon && !(place(program) in prints); if (later) { keep = 1; free++ }
    # A line that only the rules about hooks need. It takes nothing from a limit: behind it the others are read as without it. It may
    # name no hook, because a `cd` in front of it or the folder of the session does.
    aside = late || by_path || !keep && !sets && !all && hooks && (program ~ /^(chmod|unlink|trash|truncate)$/ || line ~ /\037([^\037]*\/)?find\037(.*\037)?(-delete|([^\037]*\/)?(chmod|unlink|trash|truncate))(\037|$)/)
    if (aside) { free++; if (count > 5000) line = about_hooks(line) }
    if (!keep && !sets && !all && line ~ /\037(export|declare|typeset|local|set|setopt)\037/ && (bare = exports()) != "") { out[++m] = "exports" bare; for_hooks[m]; free++ }
    if (keep || sets || aside || (all && line)) {
      # A `cd` before a pipe moves nothing after it. In the last part of a pipe it does in zsh and not in bash, so
      # there it is a chain of its own that may not run.
      moves = !aside && line ~ /^(\037(do|then|else|elif|if|while|until|time(\037-p)?|!|\{|command|builtin|noglob|nocorrect|repeat\037[^\037]*|[A-Za-z_][A-Za-z0-9_]*=[^\037]*))*\037(cd|pushd|popd)(\037|$)/
      if (moves && after == "|") { out[++m] = "("; free += 2 }
      piped = moves && from_pipe && after != "|" ? "." (++chains) : ""
      out[++m] = (aside ? "aside\037" : "run\037") outer chain piped "\037" (after == "&" && !piped); rest[m] = inert line
      sure[m] = piped || !fresh || block ? 0 : outer == "" ? 2 : 1
      if (keep && (varies || line ~ ("\037\034?([^\037]*\/)?(git|gh|curl|eval)\037|" shell "\037|\037(cd|pushd)\037.*[$]"))) kept[m]
      if ((second || (adds && line ~ /\037printf\037-v/)) && line ~ /[$]/) kept[m]
      if (line ~ switched || (hooks && line ~ /[$]/ && (aside || line ~ /\037([^\037]*\/)?(rm|mv)\037/))) for_hooks[m]
      if (later) { kept[m]; helper[m] = program }
      if (program == "ssh") { split("", by_ssh); if (!(place(program) in prints)) for (k = taken + 1; k <= waiting; k++) by_ssh[k] }
      if (swap != "" && swap != "{}") {   # once more with the {} that xargs has without an -I
        bare = substr(line, swap_from + 1)
        if (gsub(literal(swap), "{}", bare)) { k = m; out[++m] = out[k]; rest[m] = substr(line, 1, swap_from) bare; sure[m] = sure[k]; free++; if (k in kept) kept[m] }
      }
      if (moves && after == "|") out[++m] = ")"
      if (count > 5000 && !aside) exit 3
    }
    if (body[place(program)] != "") { bare = behind(line, program); call(body[place(program)], bare, bare, switches(line, program)) }
    if (line) from_pipe = 0
    if (says) {
      line = substr(line, says); gsub(/\034/, "", line)
      if (printf_) line = format(line)
      if (index(line, "\\")) {   # `echo` in bash and `%s` print a backslash as it is, so then the words are two texts
        bare = line; gsub(/["\047\\]/, "", bare)
        if (bare ~ /git|curl|env|[$`]/) say(line)
        line = unescape(line, !printf_)
      }
      say(line)
      if (d) { gsub(/\037\037/, "\037\"\"\037", line); gsub(/\037/, " ", line); said[d] = said[d] "; echo " line }
    }
    copied = 0; taken = waiting; line = last = last_word = runner = program = swap = ""; keep = has_env = sets = script = count = fresh = says = varies = late = 0; leads = at = 1
  }
  function end_loop() {
    if (nested <= nests[d]) return
    if (defs[nested] != "") { made(defs[nested], def_at[nested], all_of()); out[++m] = "bodied"; free++ }
    if (loops[nested] ~ /^[fs]/) { out[++m] = "done\037" breaks[nested]; free++ }
    closed = all_of(); nested--; if (closed > mosts[d, nested]) mosts[d, nested] = closed
  }
  # A function whose body starts at `from` in out ends here. What it does with its words shows where it is called. One that
  # may not be made, with a ? in front of its name, leaves the body of an older one beside its own.
  function made(name, from, gives,   k, old, older) {
    if (sub(/^[?]/, "", name) && (old = place(name)) in prints) { older = body[old]; if (prints[old] > gives) gives = prints[old] }
    name = name SUBSEP scope[d]; body[name] = older; prints[name] = gives
    for (k = from; k <= m; k++) if (k in kept || k in for_hooks) { body[name] = older from " " m " "; break }
  }
  function may_be() { return fresh && !block && loops[nested] != "for" ? "" : "?" }   # a `for` may have no words
  # The key of a function in prints and body. One that is made in a subshell ends with it, and hides one of the same name
  # from outside.
  function place(name,   k) { for (k = d; k && !((name, scope[k]) in prints); k--); return name SUBSEP scope[k] }
  function behind(line, name) { return substr(line "\037", index(line "\037", "\037" name "\037") + length(name) + 1) }
  function behind_words(line, n) { while (n-- > 0) sub(/^\037[^\037]*/, "", line); return line }
  # The words of a call inside a function: `given` stands in it for each "$@", which holds the words of the call around it.
  function spelled(args, given,   n, k, word, all) {
    n = split(args, word, "\037")
    for (k = 2; k <= n; k++) all = all (word[k] ~ /^[$][{]?[@*](:[1-9])?[}]?$/ ? behind_words(given, word[k] ~ /:/ ? substr(word[k], 5, 1) - 1 : 0) : "\037" word[k])
    return all
  }
  # The words of the line in front of the name, or all of them without one, when a switch of a hook manager is among them. env runs no function.
  function switches(line, name) {
    if (name != "") line = substr(line, 1, index(line "\037", "\037" name "\037") - 1)
    return line ~ switched && line !~ /\037env(\037|$)/ ? line : ""
  }
  # args are the words as the call has them, given the same ones spelled out, and front is from switches.
  # A body that only a switch, an `rm` or the like brings here is there for the rules about hooks alone. So nothing else that it sets
  # reaches the lines behind the call.
  function call(bodies, args, given, front,   k, x, j, n, ends, gone, name, tail, n_th, plain, start, others) {
    n = split(bodies, ends, " "); start = m + 1; bodies = ""
    for (j = 1; j < n; j += 2) {
      x = ends[j] " " ends[j + 1] " "
      for (k = ends[j]; k <= ends[j + 1]; k++) if (k in kept) { bodies = bodies x; x = ""; break }
      others = others x
    }
    plain = bodies != ""
    if (plain && others != "") { call(others, args, given, front); call(bodies, args, given, front); return }
    if (!plain) bodies = others
    n = split(bodies, ends, " ")
    # So that a long script is judged in time.
    if (plain && replayed > 100 && given !~ ("[\037\/:](main|master|dev|" substr(judged_command, 2) "(\037|$)") &&
      tolower(given) !~ /approved|needs-review|graphql|\037(-x|--method|--request|(dis|en)able|repo|label|workflow|variable|secret|ruleset|rs|(ssh|gpg)-key)/) {
      if (front == "" && given !~ /hook|husk/) return
      plain = 0
    }
    if (!plain && asides > 300) { if (given ~ /hook|husk|[$`]/) { gsub(/\034/, "", given); out[++m] = "aside unread" given; free++ }; return }
    if (plain) split("", by_ssh); if (!elements && !adds) gsub(/\034/, "", args); gsub(/\034/, "", given); if (front != "") { out[++m] = "with" front; free++ }; out[++m] = "args" args; free += 2
    for (j = 1; j < n; j += 2) for (k = ends[j]; k <= ends[j + 1]; k++) {
      if (out[k] ~ /^text/) continue
      x = out[k]; if ((!plain || x ~ /^aside/) && ++asides > 1000 && given !~ /hook|husk/) continue
      if (k in sure) sub(/^(run|aside)\037/, "&" outer chain ".", x)
      out[++m] = x; if (x !~ /^(aside|(with|exports)\037|(unhooks|bod(y|ied))$)/ && plain) replayed++; free++
      if (k in sure) { sure[m] = sure[k]; rest[m] = rest[k] }
      if (k in kept && plain) kept[m]; else if (k in kept || k in for_hooks) for_hooks[m]
      # A function that is made below the body which calls it. The limits are for the time.
      if (k in helper) {
        if (body[place(helper[k])] == "") helper[m] = helper[k]
        else if (deep < 9 && (plain ? replayed : asides) < 1000) { deep++; x = behind(rest[k], helper[k]); call(body[place(helper[k])], x, spelled(x, behind_words(given, gone)), switches(rest[k], helper[k])); deep-- }
      }
      x = rest[k]; sub(/^\037function\037[^\037]+/, "", x); sub(/^(\037(do|then|else|\{))+/, "", x); if (x ~ /^\037shift(\037|$)/) gone += x ~ /^\037shift\037[1-9]$/ ? substr(x, 8) : 1
      # The first of the words that a function hands on may be a function too: `run() { "$@"; }; run push main`.
      if (deep < 9 && (plain ? replayed : asides) < 1000 && match(rest[k], /^(\037function\037[^\037]+)?(\037(do|then|else|elif|if|while|until|time|!|\{|[A-Za-z_][A-Za-z0-9_]*=[^\037]*))*\037\034?[$][{]?([*1]|@(:[2-8])?)[}]?(\037|$)/)) {
        x = substr(rest[k], 1, RLENGTH); n_th = match(x, /@:[2-8]/) ? substr(x, RSTART + 2, 1) : 1
        name = substr(behind_words(given, gone + n_th - 1), 2); sub(/\037.*/, "", name)
        if (name != "" && body[place(name)] != "") {
          tail = (x ~ /[$][{]?1[}]?\037?$/ ? "" : "\037${@:" n_th + 1 "}") substr(rest[k], length(x) + (x !~ /\037$/))
          deep++; call(body[place(name)], tail, spelled(tail, behind_words(given, gone)), switches(x)); deep--
        }
      }
    }
    out[++m] = "back"
    if (!plain) for (k = start; k <= m; k++) { if (!sub(/^run\037/, "aside\037", out[k]) && out[k] !~ /^aside/) out[k] = "aside " out[k] }
  }
  # Whether the `((` whose second bracket is at k is a sum: that ends in a `))`.
  function is_sum(k,   c, deep, quote) {
    for (; k <= n; k++) {
      c = C[k]
      if (c == "\\" && quote != "\047") k++
      else if (quote != "") { if (c == quote) quote = "" }
      else if (c ~ /["\047]/) quote = c
      else if (c == "(") deep++
      else if (c == ")" && !--deep) return C[k + 1] == ")"
    }
  }
  function end_chain() { end_command(); chain = ++chains; fresh = 1; from_pipe = 0 }
  # kind is "(" for a subshell, "$" or "`" for a substitution, which is part of the word around it, and "<" for one that
  # stands for a file.
  function open(kind) {
    if (kind == "(" && redirect == "") end_command()
    d++; kinds[d] = kind; starts[d] = i; quotes[d] = q; words[d] = word part; haves[d] = has
    lines[d] = line; keeps[d] = keep; has_envs[d] = has_env; redirects[d] = redirect; outers[d] = outer; inner[d] = chain
    scripts[d] = script; blocks[d] = block; freshes[d] = fresh; leadses[d] = leads; ats[d] = at; setses[d] = sets; lasts[d] = last; runners[d] = runner
    sayses[d] = says; printfs[d] = printf_; firsts[d] = first; from_pipes[d] = from_pipe; counts[d] = count; swaps[d] = swap; swap_froms[d] = swap_from; nests[d] = nested; looses[d] = loose || q == ""
    script = block = sets = says = from_pipe = count = loose = 0; leads = at = fresh = 1; last = runner = swap = ""
    feeds_of[d] = feed; takes_of[d] = takes; targets_of[d] = targets; programs[d] = program
    if (C[i] == ">" && feed && program !~ /^(cat|tee)$/) feed = 2   # `tee >(...)` hands on its own input
    feeds[d, nested] = feed; mosts[d, nested] = mixed[d, nested] = closed = takes = 0; targets = program = ""
    cased[d] = arrays[d] = fills[d] = tests[d] = 0; said[d] = items[d] = ""; scope[d] = kind == "${" ? scope[d - 1] : ++scopes
    owns[d] = kind == "(" && !haves[d] ? def : ""; def = ""; own_at[d] = m + 1   # f() ( ... )
    outer = outer chain "."; chain = ++chains; first = m + 2
    q = word = part = line = redirect = ""; has = keep = has_env = began = 0
    out[++m] = "("
    if (m - free > 100) exit 3
  }
  # Whether a piece of a substitution ends in `-n` or a group with it, behind an echo or a printf of its own.
  function says_n(piece,   part, m) {
    for (m = split(piece, part, /[;|&}]/); m > 0; m--)
      if (part[m] ~ /(echo|printf)[ \t\n]/ && part[m] ~ ends_in_n) return 1
    return 0
  }
  # What a long substitution prints of a flag that skips hooks or of the hooks key, as a command that stands for it. The
  # pieces end at each `)` and backtick: a pattern from each echo to the flag takes minutes on a long text.
  function printed(t,   u, seg, n, k, r, low, at, x, key, short, flag, kept) {
    if (t !~ /echo|printf/ || t !~ /--no-v|-[aeiopqsvz]*n|\.[Hh][Oo][Oo][Kk]/) return ""
    # Also a flag that a variable collects first: `F=--no-...; echo $F`.
    if (t ~ /(^|[ \t\n"\047(`;&|{=])--no-(v|ve|ver|veri|verif|verify)([^a-z-]|$)/) flag = " : && echo --no-verify"
    # And a key that a variable collects first: `k=core.hooksPath=x; echo $k`.
    if (t ~ /\.[Hh][Oo][Oo][Kk]/ && match(tolower(t), /=["\047]?(-c[ \t]+["\047]?)?core\.hookspath/)) {
      x = substr(t, RSTART + 1); sub(/^["\047]/, "", x)
      match(x, /^(-c[ \t]+["\047]?)?[^ \t\n)"\047`;|&]*([ \t]+[^ \t\n)"\047`;|&-][^ \t\n)"\047`;|&]*)?/)
      kept = " : && echo " substr(x, 1, RLENGTH)
    }
    u = t; gsub(/;;|;[ \t\n]*fi/, ")", u); n = split(u, seg, /[)`]/)
    for (k = 1; k <= n; k++) {
      if (k < n && says_n(seg[k])) short = " : && echo -n"
      if (!match(seg[k], /echo|printf/)) continue
      r = substr(seg[k], RSTART)
      low = tolower(r)
      if (key == "" && (at = index(low, "core.hookspath"))) {
        x = substr(r, at)
        match(x, /^[^ \t\n)"\047`;|&]*([ \t]+[^ \t\n)"\047`;|&-][^ \t\n)"\047`;|&]*)?/)
        key = " : && echo " (substr(r, at > 6 ? at - 6 : 1, at > 6 ? 6 : at - 1) ~ /-c[ \t]*["\047]?$/ ? "-c " : "") substr(x, 1, RLENGTH)
      }
    }
    if (key == "") key = kept   # one behind an echo says more
    if (flag != "") short = flag   # it skips the hooks, as `-n` does: no need to say both
    return key (key != "" && short != "" ? ";" : "") short   # the key may be written where the flag is nothing: `git config`
  }
  # The text of a substitution, without the redirections that change nothing of what it prints: `$(echo <x main 2>&1)`. That of
  # one without a command stays: `$(<x)`.
  function printing(start, stop,   k, t, end) {
    end = stop + 1
    for (k = drops; k > 0 && drop_from[k] >= start; k--) { t = substr($0, drop_to[k], end - drop_to[k]) t; end = drop_from[k] }
    t = substr($0, start, end - start) t
    return t ~ /^(`|[$][({]?)[ \t]*[`)}]$/ ? substr($0, start, stop - start + 1) : t
  }
  function close_it(   k, s, option, t, whole, gives) {
    sums = kinds[d] == "(" && C[starts[d] - 1] C[i + 1] == "()"   # `(( ... ))` counts, and runs no word in it
    end_command(); sums = 0; while (nested > nests[d]) end_loop()
    gives = all_of(); closed = kinds[d] == "(" ? gives : 0
    feed = feeds_of[d]; takes = takes_of[d]; targets = targets_of[d]; program = programs[d]
    if (out[m] == "(") m--
    else {   # around asides alone it is one of them, and no limit counts it
      for (k = m; k > own_at[d] && out[k] ~ /^(aside|exports\037|bod(y|ied)$)/; k--) if (out[k] == "aside )") k = own_ends[k]
      out[++m] = ")"
      if (k == own_at[d]) { own_ends[m] = k; free += 2; for (; k <= m; k++) if (out[k] !~ /^aside/) out[k] = "aside " out[k] }
    }
    if (fills[d]) rest[fills[d]] = rest[fills[d]] "\035" (length(items[d]) > 2000 ? "$\035" : items[d])
    q = quotes[d]; word = words[d]; part = ""; has = haves[d]; line = lines[d]; keep = keeps[d]; has_env = has_envs[d]; redirect = redirects[d]
    outer = outers[d]; chain = inner[d]; script = scripts[d]; block = blocks[d]; fresh = freshes[d]; leads = leadses[d]
    at = ats[d]; sets = setses[d]; last = lasts[d]; runner = runners[d]; says = sayses[d]; printf_ = printfs[d]; first = firsts[d]; from_pipe = from_pipes[d]; count = counts[d]; swap = swaps[d]; swap_from = swap_froms[d]; loose = looses[d]
    if (kinds[d] == "<") add("/dev/fd/63" (gives == 2 ? "\002" : ""))
    else if (kinds[d] != "(" || redirect != "") {   # a long one is left out, but for an -S in it: what it runs is printed already
      # One that holds a flag that skips hooks, or the hooks key, is kept whole, up to 2000 characters, so that it gets
      # the answer of a short one. Not beside an --auto, which a merge has to have as its own word.
      t = adds ? printing(starts[d], i) : substr($0, starts[d], i - starts[d] + 1)
      whole = i - starts[d] < 2000 && t !~ /--auto/ && tolower(t) ~ /--no-v|core\.hookspath|[ \t\n"\047=(]-[aeiopqsvz]*n[aeiopqsvz]*[cfmstu \t\n"\047)`;|&}]/
      if (i - starts[d] < 200 || whole) { s = t; gsub(/\n/, "\036", s) }
      else if (has_env && t ~ /[ \t\n"\047]-([0iv]*S|-s(p[a-z-]*)?[= \t\n)`"\047])/) option = " -S"
      else option = (has_env && t ~ /[ \t\n"\047]--s(p[a-z-]*)?[;|&<>]/ ? " -S" : "") printed(t)
      # What an echo among other commands prints comes once more at the end, without its quotes: the rules search that text.
      if (s && said[d] && length(said[d]) < 500 && t ~ /["\047\\]/ && t !~ /^(\$\(|`)[ \t]*(echo|printf)[^;&|\n]*$/) s = substr(s, 1, length(s) - 1) said[d] substr(s, length(s))
      if (!s) s = kinds[d] == "`" ? "`" option "`" : "$(" option ")"
      if (gives == 2) sub(/^(`|\$?[({])/, "&\002", s)
      if (gives) delete foreign[s]; else if (length(s) < 200) foreign[s]
      add(s)
    }
    d--
    if (owns[d + 1] != "") made(owns[d + 1], own_at[d + 1], gives)
  }
  # The heredocs that wait for this newline. One whose last line never comes may be none (1 << 2),
  # so its lines are read as commands too.
  function read_heredocs(   h, k, s, bodies, first, last_of, end, was, depth) {
    for (h = 1; h <= waiting; h++) {
      if (heredoc[h] in absent) continue
      absent[heredoc[h]]; s = ""
      for (k = i + 1; k <= n + 1; k++) {
        if (k <= n && C[k] != "\n") { if (length(s) < 256) s = s C[k]; continue }
        sub(/^\t+/, "", s)
        if (s == heredoc[h]) { delete absent[s]; out[++m] = (h in by_ssh ? "text-ssh\037" : "text\037") outer chain; from[m] = i + 1; to[m] = k - length(s) - 1; strips[m] = expands[h]
          if (expands[h]) { first[++bodies] = from[m]; last_of[bodies] = to[m] - 1; shells[bodies] = to_shell[h] }
          i = k; break
        }
        s = ""
      }
      if (k > n + 1 && expands[h]) { out[++m] = "text\037" outer chain; from[m] = i + 1; to[m] = n + 1; strips[m] = 1 }   # bash runs it with a warning
    }
    waiting = 0; split("", to_shell); split("", by_ssh); end = i; was = joins; depth = d
    for (h = 1; h <= bodies; h++) {   # a shell runs the substitutions in a body whose last line was named without quotes
      scan(first[h], last_of[h], "<")
      if (d != depth) exit 3
      if (shells[h] && word part ~ /\002/) changed = 1
      word = part = q = ""; has = 0
    }
    i = end; joins = was
  }
  # What the escape at the start of s, after its backslash, stands for: `x6d`, `155`, `u6d` and `U0000006d` are an m.
  # used is its length. octal0 is 1 for `echo`, where `0155` is one. other is what comes before a character that needs
  # no escape. The octal pattern has no two `?` in a row, because mawk 1.3.4 then matches too little.
  function escape(s, octal0, other,   k, code, c, digits) {
    used = 1; c = substr(s, 1, 1); code = -1; digits = c == "x" ? 2 : c == "u" ? 4 : c == "U" ? 8 : 0
    if (digits && substr(s, 2, 1) ~ /[0-9A-Fa-f]/) {
      for (code = 0; used <= digits && substr(s, used + 1, 1) ~ /[0-9A-Fa-f]/; used++) code = code * 16 + index("0123456789abcdef", tolower(substr(s, used + 1, 1))) - 1
    } else if (match(s, octal0 ? "^0[0-7]([0-7][0-7]?)?" : "^[0-7]([0-7][0-7]?)?")) {
      used = RLENGTH; code = 0
      for (k = 1; k <= used; k++) code = code * 8 + substr(s, k, 1)
    }
    if (c == "n" || c == "\n" || code == 10) return "\036"
    if (c == "t" || code == 9) return " "
    if (code >= 0) return code < 32 ? "" : code > 126 ? "?" : sprintf("%c", code)
    return (c == "\\" ? "" : other) c
  }
  function unescape(s, octal0,   pieces, piece, k, t) {
    pieces = split(s, piece, "\\"); t = piece[1]
    for (k = 2; k <= pieces; k++) {
      if (piece[k] == "" && k < pieces) { t = t "\\" piece[++k]; continue }   # two in a row
      s = escape(piece[k], octal0, "\\"); t = t s substr(piece[k], used + 1)
    }
    return t
  }
  # A quote or a backslash after `$A` ends the name: `"$A"in` is ${A}in.
  function end_name() {
    if (C[i + 1] ~ /[A-Za-z0-9_\\]/ && match(part, /\$[A-Za-z_][A-Za-z0-9_]*$/)) part = substr(part, 1, RSTART) "{" substr(part, RSTART + 1) "}"
  }
  # Reads the characters from start to stop. in_q is the quote they are in: "<" is a heredoc, where only a
  # backslash and a substitution mean something.
  function scan(start, stop, in_q,   c, k, s, name) {
    q = in_q
    for (i = start; i <= stop; i++) {
      c = C[i]
      if (q == "\047") { if (c == q) { q = ""; end_name() } else add(c == "\n" ? "\036" : c == "$" ? inner_dollar : c); continue }
      if (q == "$") {   # $\047 \047, where a backslash escapes
        if (c == "\\") { s = ""; for (k = 1; k < 10; k++) s = s C[i + k]; add(escape(s, 0, "")); i += used } else if (c == "\047") { q = ""; end_name() } else add(c == "\n" ? "\036" : c)
        continue
      }
      if (c == "\\") {
        end_name(); c = C[++i]; escaped = i
        quoted = 1
        if (c != "\n") add(c == "$" ? inner_dollar : q ~ /["<]/ && c !~ /[`"\\]/ ? "\\" c : c)
        continue
      }
      if (c == "`") { if (d && kinds[d] == "`" && q == "") close_it(); else open("`"); continue }
      if (c == "$" && C[i + 1] == "$") { if (q != "<") { add("$$"); if (q == "") loose = 1 } escaped = ++i; continue }   # the number of the shell
      if (c == "$" && C[i + 1] == "(") { open("$"); i++; continue }
      if (c == "$" && C[i + 1] == "{" && C[i + 2] ~ /[ \t\n|]/) { open("${"); i += C[i + 2] == "|" ? 2 : 1; continue }   # ${ command; }
      if (c == "}" && d && kinds[d] == "${" && q == "" && !has && line == "") { close_it(); continue }
      if (q == "<") continue
      if (i in cut) loose = 1
      if (q == "" && c ~ /[${]/ && (c == "{" || C[i + 1] !~ /["\047]/)) loose = 1
      name = i + 2   # behind the flags of zsh: ${(L)A}
      if (c == "$" && C[i + 1] C[name] == "{(") { while (C[name] ~ /[^)\n]/ && name < i + 40) name++; name = C[name] == ")" ? name + 1 : i + 2 }
      if (c == "$" && C[i + 1] == "{" && C[name] ~ /[A-Za-z0-9_:]/) {   # its operator can hold a blank, or another one: ${A:-x ${B%% *}}
        for (k = name; k < i + 200 && (C[k] ~ /[^{}()"\047`\\\n]/ || C[k] C[k + 1] == "\\/" || (C[k] == "{" && C[k - 1] == "$" && ++inside) || (C[k] == "}" && inside && inside--)); k++);
        inside = 0
        if (C[k] == "}") {   # the second reading cuts at a blank, because the shell may: ${A:- -n}
          for (; i < k; i++) if (cautious && q == "" && C[i] ~ /[ \t]/) end_word(); else add(C[i])
          add("}"); continue
        }
      }
      if (c == "$" && C[i + 1] == "{" && name > i + 2) { for (; i < name; i++) add(C[i]); i--; continue }
      if (q == "\"") { if (c == q) { q = ""; end_name() } else add(c == "\n" ? "\036" : c); continue }
      if (c == "\047" || c == "\"") {
        dollar = C[i - 1] == "$" && escaped != i - 1 && part ~ /\$$/   # it belongs to the quote
        if (dollar) part = substr(part, 1, length(part) - 1)
        end_name(); q = dollar && c == "\047" ? "$" : c; has = quoted = 1
        continue
      }
      if (c == "#" && !has) { while (i < n && C[i + 1] != "\n") i++; continue }
      if (adds && c ~ /[&|<>]/ && d && tests[d] == 1 && (C[i + 1] == "=" || C[i + 1] C[i + 2] == c "=")) { add(c); if (C[++i] != "=") add(C[i++]); add("="); continue }   # in a sum
      if (c ~ /[<>]/ && C[i + 1] == "(" && redirect == "") { open("<"); i++; continue }   # <(...) and >(...) are a word, the name of a file
      if (c ~ /[<>]/ || (c == "&" && C[i + 1] == ">")) {
        fd = ""
        if (word part ~ /^([0-9]+|\{[A-Za-z_][A-Za-z0-9_]*\})$/) { fd = word part; word = part = ""; has = 0 }   # the number of a file, or a variable that gets it
        end_word(); began = i - length(fd)
        for (; C[i] ~ /[<>&|]/; i++) redirect = redirect C[i]
        if (redirect == "<<" && C[i] == "-") i++
        i--; continue
      }
      if (c == "(" && C[i + 1] == ")" && line (has ? "\037" word part : "") ~ /^(\037(function|if|while|until|then|do|else|elif|time|-p|!|\{))*\037[^\037=$`{}]+$/) {   # f() { ...; }
        s = may_be() (has ? word part : last); word = part = line = program = other = ""; has = keep = sets = 0; open("("); def = s; continue
      }
      if (c == "(") {   # the words of an array, `A=(x y)`, are read as a command and go behind its `A=` too
        s = word part ~ /^[A-Za-z_][A-Za-z0-9_]*\+?=$/; k = m; open("("); arrays[d] = s; tests[d] = tests[d - 1] > 0 || (C[i - 1] == "(" && is_sum(i)); if (tests[d - 1] == 2) tests[d - 1] = 0
        if (s && m == k + 2) fills[d] = m - 1
        continue
      }
      if (c == ")") {
        if (d && cased[d] > (word part == "esac")) { end_command(); tests[d] = 0 }   # the `)` of a pattern in a `case`
        else if (d) close_it(); else { end_chain(); tests[0] = 0 }
        continue
      }
      if (c == " " || c == "\t") { end_word(); continue }
      if (c == "\n" && !cautious && leads && (line (has ? "\037" word part : "")) ~ /\037for\037[^\037]+$/) { end_word(); continue }   # `in` may follow
      if (c == "\n") {   # it ends the chain, except right after `&&` or `|`
        end_command(); if (waiting) read_heredocs()
        if (!joins) { end_chain(); first = m + 1 }
        continue
      }
      if (c ~ /[&|]/ && (C[i + 1] == "&" || (c == "|" && C[i + 1] != "|"))) {
        end_command(c); joins = 1
        if (c == "|") from_pipe = 1
        if (C[i + 1] == "&") i++
        continue
      }
      if (c ~ /[;&|]/) {
        end_command()
        if (c == "&") for (k = first; k <= m; k++) if (k in sure) sure[k] = 0   # it ran in the background
        end_chain()
        if (c == "|") { fresh = 0; joins = 1; out[++m] = "or\037" outer chain; free++ } else first = m + 1   # `&` takes what `||` joins with it
        if (C[i + 1] == c) { i++; if (c == ";") tests[d + 0] = 2 }   # the next pattern of a `case`
        continue
      }
      add(c)
    }
  }
  BEGIN { RS = "\001"; switched = "\037\034?(HUSKY|LEFTHOOK|SKIP|OVERCOMMIT)[A-Z_]*[+]?="; takes_code = "(python[0-9.]*|perl|ruby|node|bun|php|osascript)"; shell = "\037(([^\037]*/)?(ba|z|da|k|fi)?sh|\034?[$][{]?(BASH|SHELL)[}]?)"
    for (k = split(ENVIRON["other_names"], links, " "); k > 0; k--) copies[links[k]] }   # from the text around this one
  {
    inner_dollar = cautious ? "$" : "\033"; gsub(/\002/, ""); gsub(/[\033-\037]/, "?")
    # ${=A}, $=A and ${(z)A} are $A, which zsh then cuts into words. It does so in quotes too, unlike bash: cut has the place of each.
    if (adds) gsub(/[$]([{][~^]*(=|\([@A-Za-z]*[fsz])|[~^]*=)/, "\002&")
    gsub(/\$\{([=~^]|\(z\))+/, "${"); gsub(/\$[=~^]+/, "$")
    if (adds) {
      gsub(/\$\{(\([@A-Za-z]*[fsz][^()]*\)[=~^]*)+/, "${\003"); gsub(/\003"/, "(f)\""); gsub(/\003[$]/, "(f)$"); gsub(/\003/, "")   # not in front of a substitution
      n = split($0, pieces, "\002"); at = 1; for (k = 1; k < n; k++) cut[at += length(pieces[k])]; gsub(/\002/, "")
    }
    n = split($0, C, ""); chain = chains = fresh = leads = at = first = 1; free = all * 5000
    # The functions of the text, for a body that calls one which is made below it.
    for (k = split($0, pieces, /[ \t]*\(\)/); k > 1; k--) { name = pieces[k - 1]; sub(/^.*[ \t\n;&|(){}<>"\047$`=]/, "", name); soon[name] }
    for (k = split($0, pieces, /function[ \t]+/); k > 1; k--) { name = pieces[k]; sub(/[ \t\n;&|(){}<>"\047$`=].*$/, "", name); soon[name] }
    delete soon[""]
    scan(1, n, "")
    end_command(); while (nested > nests[d]) end_loop()
    if (m - free > 100) exit 3
    for (k in ran) if (k in named) runs_text = 1
    for (k in ran) if (written[k] == 2) changed = 1
    if (lost && runs_text) exit 3   # `format` left something out
    if (changed) print "changed"
    if (clones) print "clones"
    for (k = 1; k <= m; k++) {
      if (k in sure) print out[k] "\037" sure[k] rest[k]
      else if (out[k] !~ /^text/) print out[k]
      else if (!runs_text) continue
      else if (++texts > 100) exit 3
      else if (!from[k]) print out[k]
      else {
        printf "%s\037", out[k]
        for (i = from[k]; i < to[k]; i++) {
          if (escaped = strips[k] && C[i] == "\\" && C[i + 1] ~ /[$`\\]/) i++   # the shell that reads the text gets no backslash here
          printf "%s", (C[i] == "\n" ? "\036" : C[i] == "$" && (escaped || !strips[k]) ? inner_dollar : C[i])
        }
        print ""
      }
    }
    if (d || q != "") exit 4
  }
  END { print "end" }' 2>/dev/null   # says that nothing is missing
}

if (( names_signoff )); then
  reads_signoff "$cmd"; rc=$?
  case $rc in 1) ;; 2) deny "$could_not_check" ;; 3) deny "$signoff_unsure" ;; *) deny "$signoff_reason" ;; esac
fi
if (( names_automerge )); then
  signoff_names='(agent-automerge)([^[:alnum:]_-]|$)' copies=' ' texts=0 rc=2
  signoff_too_long 20000 || { reads_signoff "$cmd"; rc=$?; }   # reads_signoff takes at most 4 s for that many bytes
  (( rc == 1 )) || deny "$resume_reason"   # one that can't be read may hold a `resume`
fi

shopt -u patsub_replacement 2>/dev/null   # bash 5.2 gives an `&` in the replacement a meaning
# Puts $1 in `filled`, with the folder reached by now for `$(pwd)`, and with the value of each variable that the
# command has set by now. set_variable keeps those, as set_NAME. A word with more than 20 variables, or longer than
# 2000 characters, is left with a `$` in it: one that only a run would tell.
# The command is read twice. The first reading (cautious=0) works out what a loop, a pattern, a brace or an operator
# gives, and where a `cd` leads. A shell may still do something else: the guard does not see every value, and zsh and
# bash differ. So the second (cautious=1) takes each of those for a word that only a run would tell: it fills in what a
# plain `A=x` set, and follows a `cd` that is the first word of a command. What either finds is refused.
# A third (doubting=1) is for what the first can't tell: it takes the word of a `${X:+word}` as given when the command
# doesn't set X, a word that may be none as none where the ones behind it then mean something else (`git checkout $F main`,
# `cd $F ../main`), the bare name of an array as none too, a substitution for what an `echo` in it prints, and a clone
# into a folder that is there as one that works when something in front of it may have emptied the folder (new_clone). It
# also counts the words of an array from 0, and where it can't tell what a `#` cuts off the name of a branch, it takes that for
# the remote in front.
# A fourth, elements=1, takes each element of an array for a word that only a run would tell (hide_elements). The fifth is the same, but
# it counts the words of an array from 0, for a command that has a number written out.
# These five never follow anything more. The shell may skip what a reading follows, a `printf -v` for example. The reading then loses
# the value that stands there, and with it a refusal. So whatever else is to be followed goes into a reading of its own, like these:
# The sixth, adds=1, is the first with what a shell may do besides: a `printf -v` sets its variable, a second name sets the one it
# stands for (refs), a redirection is no part of what an `echo` prints, a `&=` in a sum ends no command, zsh cuts a `"${=A}"` in
# quotes, and bash cuts the words of a `${A[@]}` in front of a command.
# The seventh, follows=1, is the fourth with these. A `printf -v` or a second name counts there only when it hands an element on.
cautious=0 doubting=0 elements=0 from_zero=0 adds=0 follows=0
# Whether $1 can be the name of a variable. bash runs a `$( )` that stands in the brackets of a name, when it looks up the
# variable, sets it or takes it for a number. So each function that gets a name out of the command asks this first.
is_name() { [[ $1 =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; }
lookups=0   # the costly ones so far: past 300 a word stays as it is, or is denied in a loop, so that the hook ends in time
known() {
  local rest whole name op value top is_set count=0 before closed='^("'\''*"|'\''"*'\'')*$' variable='\$(\{([A-Za-z_][A-Za-z0-9_]*|[0-9]+)([^{}]*)\}|([A-Za-z_][A-Za-z0-9_]*))'
  # shellcheck disable=SC2016
  local prints='(echo|printf|which|command -v|type -[pP]) +([^][()`\;|&<>*?%]*)( 2> ?/dev/null)?'
  filled=$1
  [[ $1 == *[\$\`]* ]] || return 0
  (( ! adds )) || prints=${prints/ +/[[:blank:]]+}
  (( ! ${#counts[@]} )) || variable="${variable%))}|[1-9]))"
  (( ! cautious )) || variable='\$(\{([A-Za-z_][A-Za-z0-9_]*)()\}|([A-Za-z_][A-Za-z0-9_]*))'
  (( ! again || lookups < 300 )) || give_up
  # shellcheck disable=SC2016
  rest=${1//'$(pwd)'/$here}
  [[ ! $rest =~ ^(.*)\$([A-Za-z_][A-Za-z0-9_]*):([ehlrtu])$ ]] || rest="${BASH_REMATCH[1]}\${${BASH_REMATCH[2]}:${BASH_REMATCH[3]}}"   # zsh's `$A:t`
  if [[ $doubting == 1 && ( $rest == *[-+=]* || $rest == *echo* || $rest == *printf* ) ]] && letters "$1" && (( long <= 2000 )); then
    take_given "$rest"; rest=$filled
  fi
  while (( ! cautious && count++ < 20 && lookups < 300 )) && [[ $rest == *'$('* || $rest == *\`* ]] && (( ++lookups )) && [[ $rest =~ \$\(\ *$prints\ *\) || $rest =~ \`\ *$prints\ *\` ]]; do
    whole=${BASH_REMATCH[0]} name=${BASH_REMATCH[1]} value=${BASH_REMATCH[2]}
    [[ ${value//[!\"\']/} =~ $closed ]] || break   # a quote is open here, so the bracket is text and the substitution goes on
    value=${value//[\"\']/}
    while [[ $value == -* && $value == *\ * ]]; do value=${value#* }; done   # its options
    [[ $name == echo || $name == printf ]] || value=${value%% *}
    before=${rest%%"$whole"*}; rest=$before$value${rest:${#before}+${#whole}}   # `#` takes seconds on a long word
  done
  count=0
  if [[ $rest =~ \$\(git\ rev-parse\ --show-toplevel(\ 2\>\ ?/dev/null)?\) ]]; then
    top=$(git -C "$here" rev-parse --show-toplevel 2>/dev/null)
    rest=${rest//"${BASH_REMATCH[0]}"/${top:-$here}}
  fi
  filled='' long=0
  while (( count++ < 20 && long < 2000 )) && [[ $rest =~ $variable ]]; do
    whole=${BASH_REMATCH[0]} name=set_${BASH_REMATCH[2]}${BASH_REMATCH[4]} op=${BASH_REMATCH[3]} value='' is_set=1
    if [[ -n ${!name+set} ]]; then value=${!name}
    elif [[ $name == set_HOME ]]; then value=$HOME
    elif [[ $name == set_PWD ]]; then value=$here
    elif [[ $name == set_OLDPWD ]]; then value=$left
    elif [[ $name == set_SHELL || $name == set_BASH ]]; then value=/bin/bash
    elif [[ $adds == 1 && $refs == *" ${name#set_}="* ]] && real_name "${name#set_}" && [[ -n ${!whose+set} ]]; then value=${!whose}
    else is_set=0; fi
    before=${rest%%"$whole"*}; rest=${rest:${#before}+${#whole}}
    [[ $is_set == 0 || ( $value != $'\035'* && $op != '['* ) ]] || of_array "$1"
    # An element without a value stays one, and so does what an operator makes of a whole array.
    [[ $elements$is_set != 10 || ( $value != $'\035'* && ! $op =~ ^\[(-?[0-9]|[@*]\]:\ ?-?[0-9]) ) ]] || whole="\${(element)${whole#??}"
    if ! operate "$is_set" "$op"; then
      # For the third reading, one in the word of another operator stays there without its braces: `${b#${R}/}` is `${b#$R/}`.
      if [[ $doubting == 1 && -z $op && $whole == *\} && $before =~ \$\{[A-Za-z0-9_]+[^{}]*$ ]]; then rest=$before\$${name#set_}$rest; else filled+=$before$whole; fi
    elif [[ $before =~ \$\{[A-Za-z0-9_]+[^{}]*$ && $value != *[{}]* ]]; then rest=$before$value$rest   # it is in the word of another operator
    elif [[ -n $op && $value == *\$* ]]; then filled+=$before rest=$value$rest   # the operator's word names a variable
    else filled+=$before$value; fi
    letters "$filled"
  done
  filled+=$rest
}
# pick <array, as set_variable keeps it> <what stands behind its name>: puts in items its words, or those that a `[1]` or a
# `[@]:1:2` takes, and then takes that off op. zsh counts from 1 and bash from 0: the first reading does the one, and the
# third the other.
pick() {
  local n nth='^\[(-?[1-9][0-9]{0,3}|0)\](.*)$' slice='^(\[[@*]\]): ?(-?[1-9][0-9]{0,3}|0)(:([1-9][0-9]{0,3}|0))?$'
  IFS=$'\035' read -ra items <<<"${1#?}"
  [[ ${#items[@]} != 1 || ${items[0]} != '${(element)'* ]] || { op=''; return; }   # any word of an array that fill_array filled
  if [[ $2 =~ $nth ]]; then
    n=${BASH_REMATCH[1]} index='[0]' op=${BASH_REMATCH[2]}
    (( n <= 0 || from_zero )) || (( n-- ))
  elif [[ $2 =~ $slice ]]; then n=${BASH_REMATCH[2]} index=${BASH_REMATCH[1]} op=''
  else return; fi
  (( n >= 0 )) || (( n += ${#items[@]} ))
  if (( n < 0 )); then items=(); elif [[ $index == '[0]' ]]; then items=("${items[@]:n:1}"); else items=("${items[@]:n:${BASH_REMATCH[4]:-9999}}"); fi
}
# For a variable of `known` that holds an array or has an index, in the word $1: puts in value the words that it gives, with
# a blank between them, and takes the index off op. For `$A` that is each word, as in zsh, in the second reading the first
# one, as in bash, and in the third none, because the shell may skip the `A=(x)` or run it in a shell of its own. Within the
# words of another array, `"${A[@]}"` stays as many.
of_array() {
  local all=1 index='' items=() each
  [[ $doubting == 0 || $op == '['* ]] || { value=''; return; }
  if [[ $value == $'\035'* && $op == '['* && $op != '['[@*]']' ]]; then
    pick "$value" "$op"
    value=$'\035'; for each in "${items[@]}"; do value+=$each$'\035'; done
  fi
  case $op in
    '['[@*0]']'*) index=${op:0:3} op=${op:3} ;;
    '['*) is_set=0; return ;;
  esac
  [[ -z $op || $op == [-+=]* || $op == :[-+=]* ]] || { is_set=0 op=$index$op; return; }
  if [[ $index == '[0]' || ( -z $index && $cautious == 1 ) ]]; then all=0; fi
  [[ $value == $'\035'* ]] || return
  value=${value#?}
  if (( ! all )); then value=${value%%$'\035'*}
  elif [[ $1 == $'\035'* && $index$op == '[@]' ]]; then
    value=${value%?}
    [[ -n $value || $before != *$'\035' ]] || before=${before%?}
    return
  else value=${value%?} value=${value//$'\035'/ }; fi
  value=${value//$loose/}
}
# For the third reading: puts in filled the word $1 with what a part of it may give that only a run would tell. For an
# operator behind a parameter that no `A=x` sets (`${@:+x}`, `${A[0]:-x}`) that is its word, and for a substitution what
# an `echo` or a `printf` in it prints. Of several it takes the first that names a protected branch or a folder on one.
take_given() {
  local rest=$1 count=0 whole before body end each best found=0
  local given_word='\$\{([^A-Za-z0-9_{}:+][^{}:+]*|[A-Za-z_][A-Za-z0-9_]*\[[^]{}]*\]):?[-+=]([^{}]*)\}' ticks='`([^`]*)`' inner='\$\(([^()]*(case .*esac)?[^()]*)\)'
  local prints=$'(^|[^A-Za-z0-9_./-])(echo|printf)[ \t\036]+([^;&|\036]*)(.?)(.*)$'
  while (( count++ < 20 )) && [[ $rest =~ $given_word ]]; do
    whole=${BASH_REMATCH[0]} body=${BASH_REMATCH[2]} before=${rest%%"${BASH_REMATCH[0]}"*}
    rest=$before$body${rest:${#before}+${#whole}}
  done
  filled=$rest
  while (( count++ < 20 )) && [[ ( $rest == *echo* || $rest == *printf* ) && ( $rest =~ $ticks || $rest =~ $inner ) ]]; do
    whole=${BASH_REMATCH[0]} body=${BASH_REMATCH[1]} before=${rest%%"${BASH_REMATCH[0]}"*} best=\$_
    while [[ $body =~ $prints ]]; do
      each=${BASH_REMATCH[3]} end=${BASH_REMATCH[4]} body=${BASH_REMATCH[5]}
      [[ $each != *[\<\>]* && ( $end != '|' || $body == '|'* ) ]] || continue   # another program or a file gets it
      printed_words "$each"
      found=1
      if [[ $best == \$_ ]] || ! names_protected "$best"; then best=$each; fi
    done
    rest=$before$best${rest:${#before}+${#whole}}
  done
  (( ! found )) || filled=$rest
}
printed_words() { # puts in each what `echo` or `printf` prints of the words $1: not their options and not a format
  local word words=() kept=()
  each=${1//[\"\']/}
  read -ra words <<<"${each//\\n/ }"
  for word in "${words[@]}"; do [[ $word == *%* || ( ${#kept[@]} == 0 && $word =~ ^-[neE]+$ ) ]] || kept+=("$word"); done
  (( ${#kept[@]} )) || kept=("${words[@]}")
  each=${kept[*]}
}
names_protected() { # whether a word of the text $1 is a protected branch or a folder on one
  local word words=()
  read -ra words <<<"$1"
  for word in "${words[@]}"; do
    [[ ! $word =~ (^|[:/])(main|master|dev)$ ]] || return 0
    [[ $word == /* ]] || word=$here/$word
    [[ -d $word ]] || continue
    while [[ $word == */* && ! -e $word/.git ]]; do word=${word%/*}; done
    [[ ! -e $word/.git ]] || on_own_branch "$word" || return 0
  done
  return 1
}
# For the third reading: whether the word $1, as `fill` gave it, may be no word at all, because only a run would tell
# every part of it. In quotes that is only an array.
may_be_none() {
  local parts='^(\$[A-Za-z0-9_@*]+|\$\{[^{}]*\}|\$\(.*\)|`.*`)+$' array='^\$(\{[A-Za-z_][A-Za-z0-9_]*\[@\][^{}]*\}|\{?@)'
  [[ $1 == *[\$\`]* ]] || return
  if [[ $1 == "$loose"* ]]; then letters "$1"; (( long <= 2000 )) && [[ ${1:1} =~ $parts ]]; else [[ $1 =~ $array ]]; fi
}
# Whether the word $1, as the reader gave it, may be missing although `fill` put words for it in filled: the word of a `:+`,
# and what an `echo` behind a `&&` prints. Only a protected name is taken as given.
may_be_missing() {
  local missing='^.(\$\{[^{}]*\+|[$`].*&&)'
  [[ $1 == "$loose"* && $1 != *'||'* ]] && may_be_none "$1" && [[ $1 =~ $missing ]] && ! names_protected "${filled#"$loose"}"
}
# operate <1 when the command has set the variable> <operator and its words>: puts in value, which holds the variable's
# value, what `${NAME<operator>}` gives, and sets the variable for `=`. Returns 1 when only a run would tell. `:t`, `:h`,
# `:l` and `:u` are zsh's.
hook_setting='((-c|--config|--config-env)[[:space:]]+)?[^[:space:]]*[Cc][Oo][Rr][Ee]\.[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh](=[^[:space:]]*|[[:space:]]+[^-[:space:]][^[:space:]]*)?'
operate() {
  local op=$2 from length size=${#value} word=${2#:} to='' skips
  word=${word:1}
  case $op in
    '' | :\?* | \?*) (( $1 )); return ;;
    :[-=]* | [-=]*)
      if [[ $1 != 1 || ( -z $value && $op == :* ) ]]; then
        [[ $1$doubting != 01 || -n $word ]] || return 1   # it may have a value from outside the command
        value=$word
        letters "$word"
        if [[ ${op#:} == =* && $long -lt 2000 ]]; then printf -v "$name" %s "$word"; turns+=("$name=$word"); fi
      fi
      return 0 ;;
    # A variable that the command never sets may be unset or not. The third reading takes its word as given. In the
    # others it counts only when it makes the command stricter, with a flag that skips hooks, so it never hides what the
    # command does without it: only the flag is kept, and a key with its value. A word that names a git command may be the
    # command itself, so it stays whole. So does one that takes a key away: with the key alone it would only read.
    :+* | +*)
      if [[ $1$doubting == 01 ]]; then :
      elif [[ $1 != 1 ]]; then
        skips=''
        # Not on a long word, which takes Linux seconds: it stays whole, when it holds one.
        letters "$word"
        if (( long <= 2000 )); then
          [[ ! $word =~ (^|[[:space:]])(-[aeiopqsvz]*n[aeiopqsvz]*)($|[[:space:]]) ]] || skips=${BASH_REMATCH[2]}
          [[ ! $word =~ --no-v[a-z-]* ]] || skips+=" ${BASH_REMATCH[0]}"
          [[ ! $word =~ $hook_setting ]] || skips+=" ${BASH_REMATCH[0]}"
          [[ -z $skips || $word =~ (^|[[:space:]])(commit|am|cherry-pick|revert|merge|rebase|pull|push|config|clone|(--)?unset(-all)?)($|[[:space:]]) ]] || word=${skips# }
          [[ -n $skips ]] || word=''
        else
          [[ $word =~ (^|[[:space:]])-[aeiopqsvz]*n[aeiopqsvz]*($|[[:space:]])|--no-v|[Cc][Oo][Rr][Ee]\.[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh] ]] || word=''
        fi
      elif [[ -z $value && $op == :* ]]; then word=''; fi
      value=$word; return 0 ;;
  esac
  (( $1 )) || return 1
  # A pattern that only a run would tell stays as written, so the value keeps what it may lose. For the third reading, a
  # `#` with one cuts the remote off a branch: `${b#$R/}`. A path keeps its folders.
  if [[ $op == [#%/:]*\$* ]]; then
    local filled; known "$op"
    if [[ $filled != *[\$\`]* ]]; then op=$filled
    elif (( doubting )) && [[ $op == '#'* && $value != [./]* && ! -d $here/$value && $value =~ /(main|master|dev)$ ]]; then value=${BASH_REMATCH[1]}; fi
  fi
  [[ $value != *[!$'\001'-$'\177']* ]] || { local LC_ALL=$characters; size=${#value}; } 2>/dev/null   # it cuts letters, not bytes
  # shellcheck disable=SC2295 # the word after the operator is a pattern
  case $op in
    '##'*) value=${value##${op#??}} ;;
    '#'*) value=${value#${op#?}} ;;
    %%*) value=${value%%${op#??}} ;;
    %*) value=${value%${op#?}} ;;
    /*)
      word=${op#/}; word=${word#/}; word=${word//\\\//$'\035'}; from=${word%%/*}   # `\/` is no end of the pattern
      [[ $word != */* ]] || to=${word#*/}
      from=${from//$'\035'//} to=${to//$'\035'//}
      if [[ $op == //* ]]; then value=${value//$from/$to}; else value=${value/$from/$to}; fi ;;
    :t) value=${value##*/} ;;
    :h) value=${value%/*} ;;
    ,, | :l) (( ++lookups < 300 )) || return 1; value=$(tr '[:upper:]' '[:lower:]' <<<"$value") ;;
    ^^ | :u) (( ++lookups < 300 )) || return 1; value=$(tr '[:lower:]' '[:upper:]' <<<"$value") ;;
    :*)
      [[ ${op// /} =~ ^:(-?)([0-9]{1,4})(:(-?)([0-9]{1,4}))?$ ]] || return 1
      from=$((10#${BASH_REMATCH[2]})) length=${BASH_REMATCH[5]:+$((10#${BASH_REMATCH[5]}))}
      [[ -z ${BASH_REMATCH[1]} ]] || from=$((size - from))
      [[ -z ${BASH_REMATCH[4]} ]] || length=$((size - length - from))
      if (( from < 0 || from > size || ${length:-0} < 0 )); then value=''; else value=${value:from:${length:-size}}; fi ;;
    *) return 1 ;;
  esac
}
# In the second reading a `+=` counts for nothing, because the shell may skip it or run it in a shell of its own.
refs=''   # ` r=A ` for each second name that a `declare -n` gives a variable, in the sixth and the seventh reading: what sets r sets A
# Puts in rest what stands behind the last ` $1=` in refs. In bash, `##*` takes seconds on a long text, and this doesn't.
behind() { rest=${refs%" $1="*}; rest=${refs:${#rest}+${#1}+2}; }
# Puts in whose the variable that the second name $1 stands for, as set_NAME.
real_name() {
  local rest count=0
  whose=$1
  while [[ $refs == *" $whose="* ]] && (( count++ < 9 )); do behind "$whose"; whose=${rest%% *}; done
  is_name "$whose" && whose=set_$whose
}
set_variable() { # set_variable NAME=value, or NAME+=value
  local rest name=${1%%[+=]*} text each targets=() count=0 own=${1%%[+=]*}
  while [[ $refs == *" $name="* ]] && (( count++ < 9 )); do   # a second name may stand for another one
    behind "$name"; text=${1#*=}
    [[ $rest != ' '* ]] || { refs+=" $name=$text "; return 0; }   # `declare -n r; r=A`
    if (( adds )); then set -- "${rest%% *}${1:${#name}}"; elif (( follows )); then targets+=("${rest%% *}"); fi
    name=${rest%% *}
  done
  name=set_${1%%=*} text=${1#*=}
  is_name "${name%+}" || return 0
  (( ! cautious )) || [[ $name != *+ ]] || return 0
  known "$text"
  if [[ $name == *+ ]]; then
    name=${name%+} text=${!name}
    if [[ $text == $'\035'* && $filled == $'\035'* ]]; then filled=${filled#?}
    elif [[ $text == $'\035'* ]]; then filled+=$'\035'   # a word more in zsh
    elif [[ -n $text && $filled == $'\035'* ]]; then text=$'\035'$text; fi
    filled=$text$filled
  fi
  if [[ $filled == $'\035'* ]]; then
    arrays=1; letters "$filled"; (( long < 2000 )) || filled=$'\035$\035'
    [[ $elements != 1 || ! $name =~ ^set_($shell_fills)$ ]] || filled=$'\035${(element)'"${name#set_}"$'[@]}\035'
    # The shell may skip what fills an array, so for the third reading an --auto in one lets no merge pass, but for that of a whole
    # command in one word.
    if (( doubting )); then
      rest=$filled filled=''
      while [[ $rest == *--auto* ]]; do
        filled+=${rest%%--auto*} rest=${rest#*--auto}
        if [[ ${filled##*$'\035'} != *gh\ * && $rest == [=\ $'\035']* ]]; then filled+='$'; else filled+=--auto; fi
      done
      filled+=$rest
    fi
  fi
  letters "$filled"; (( long < 2000 )) || filled='$'
  printf -v "$name" %s "$filled"
  turns+=("$name=$filled")
  [[ ! $filled =~ [(]element[)]([A-Za-z0-9_]+) || ${BASH_REMATCH[1]} == "$own" ]] ||   # an element of another array
    for each in "${targets[@]}"; do ! is_name "$each" || printf -v "set_$each" %s "$filled"; done
}
# Arrays that a shell fills by itself: the ones that a command waits for, and the others.
shell_fills='match|MATCH|reply|MAPFILE|BASH_REMATCH' shell_sets='mbegin|mend|argv|psvar|fignore|watch|(f|cd|man|mail|module_)?path|PIPESTATUS|pipestatus|FUNCNAME|func(file|source)?(stack|trace)|historywords|DIRSTACK|dirstack|GROUPS|BASH_[A-Z]+|COPROC'
# Whether the command sets the array $1 once, as a whole and with plain words, up to 2000 characters, and has its name nowhere else
# but behind that, to read it, or in a path, a flag or a command of git. No array that a shell fills by itself is one. Then an
# element with its number written out stays, and `known` takes the word it stands for.
set_for_good() {
  local names lines plain="(^|[^A-Za-z0-9_])$1=\\(([^][(){}\$\`*?#\"'\\~;&|<>]|\"[^\"\$\`\\()]*\"|'[^'()]*')*\\)"
  # A `${A[1]:=x}`, and an element that stands in front of the array.
  local other="[{]$1\\[[^]]*\\]:*=|[{\$]$1\\[.*$1=\\(" glued="-[A-Za-z]*[aAv]$1([^A-Za-z0-9_]|\$)"   # `read -raB`, `printf -vB[0]`
  [[ ! $1 =~ ^($shell_fills|$shell_sets)$ && ! $anywhere =~ $glued ]] || return
  lines=$(LC_ALL=C grep -F -- "$1" <<<"$cmd")
  names=$(LC_ALL=C sed -E -e "s/([$][{]?[#!]?|git[[:space:]]+|[/-])$1([^A-Za-z0-9_]|\$)/\2/g" -e "s/(^|[^A-Za-z0-9_])$1(\/|\[\])/\1/g" <<<"$lines" | LC_ALL=C grep -Eo "(^|[^A-Za-z0-9_])$1([^A-Za-z0-9_]|\$).?")
  [[ $names =~ ^.?$1=\($ && ! $lines =~ $other && $cmd =~ $plain ]] && letters "$BASH_REMATCH" && (( long < 2000 ))
}
# Puts in hides the sed commands for the arrays that the command names. A `${A[2]}` stays where the array is set_for_good, and with it a
# `${A[@]:1}`, as far as `pick` reads such numbers. stays is 1 when there is such an array.
hides=() stays=0
look_at_arrays() {
  local name n='0|-?[1-9][0-9]{0,3}' any='[A-Za-z_][A-Za-z0-9_]*'
  for name in ${shell_fills//|/ }; do [[ $cmd != *"$name"* ]] || fill_array "$name"; done
  for name in $(grep -Eo "$any\+?=\(" <<<"$cmd" | tr -d '+=(' | sort -u); do hides+=(-e "s/[\$][{]$name(:[[:space:]"$'\036'"0-9\$(-]|:\$)/\${(element)$name\1/g"); done   # `${A:1:1}` in zsh
  name='(declare|typeset|local|export|readonly)([^;&|'$'\n'']|\\'$'\n'')*[[:space:]]-[A-Za-z]*A'
  [[ ! $cmd =~ $name ]] || return 0   # an array with words for keys
  for name in $(grep -Eo "[\$][{]?$any\[" <<<"$cmd" | tr -d '${[' | sort -u); do
    set_for_good "$name" || continue
    stays=1
    hides+=(-e "s/[\$]$name\[($n)\]/\${$name"$'\016\\1\017}/g' -e "s/([\$][{]$name)\[($n)\][}]/\1"$'\016\\2\017}/g')
    hides+=(-e "s/([\$][{]$name)\[([@*])\](:( ?0| ?[1-9][0-9]{0,3}| -[1-9][0-9]{0,3})(:(0|[1-9][0-9]{0,3}))?[}])/\1"$'\016\\2\017\\3/g')
  done
}
# Makes `${A[$i]}` and `$A[2]` in the lines of read_commands a `${(element)A[$i]}`, which `flagged` refuses like zsh's `${(L)A}`, and
# `A=([t]=x)` an `A=(x)`. A \016 and a \017 are the brackets of what stays: that, and all words of an array, also with a word
# behind them for an empty one (`${A[@]:-x}`).
hide_elements() {
  local a='([A-Za-z_][A-Za-z0-9_]*)'
  LC_ALL=C sed -E -e $'s/(\035\034?)\\[[^\035\037]*\\]=/\\1/g' "${hides[@]}" -e "s/([\$][{]$a)\[([@*])\](:?[-=?][^{}]*)?([}]|:?[+])/\1"$'\016\\3\017\\5/g' \
    -e "s/[\$][{][!=~^]*$a\[/\${(element)\1[/g" -e "s/[\$]$a\[/\${(element)\1}[/g" -e $'s/\016/[/g' -e $'s/\017/]/g'
}
# For the fourth reading: an array that the command $@ fills (`read -a A`, `mapfile A`, `A[1]=x`) holds from here on one word that only a
# run would tell. how is the program, or `all` where each name behind it is such an array.
note_filled() {
  local each how='' name kind
  for each; do
    [[ ! $each =~ (\(element\)|^[{])([A-Za-z_][A-Za-z0-9_]*)\[[^]]*\]:*= ]] || fill_array "${BASH_REMATCH[2]}"   # `${A[1]:=x}`, and zsh's `::=`
    [[ $how != none ]] || continue
    [[ $how != printf ]] || each=${each#-v}   # the name may stand right behind it
    [[ $each =~ ^[{]?([A-Za-z_][A-Za-z0-9_]*)(\[.*)?$ ]] && name=${BASH_REMATCH[1]} kind=${BASH_REMATCH[2]:0:1} || name=''
    case $follows$how:$each in   # only for the seventh reading: `read -Ar` and `repeat 2 read -A`
      1read:-*A*) how=all name=reply ;;
      1:nocorrect | 1:repeat | 1:[0-9\$]* | 1:do | 1:\{) continue ;;
    esac
    case $how:$each in
      :mapfile | :readarray) how=all name=MAPFILE ;;
      :read | :set | :unset | :printf) how=$each; continue ;;
      :export | :local | :declare | :readonly | :typeset) how=value; continue ;;
      value:[A-Za-z_]*=\(*) name=${each%%=*} name=${name%+} kind=[ ;;   # `declare -a B='(x)'`
      read:-*a[A-Za-z_]*) how=all name=${each#-*a} name=${name%%[^A-Za-z0-9_]*} ;;   # `read -raA`
      read:-*[aA] | set:[-+]*A) how=all name=reply ;;
      :*=* | :-* | :: | :command | :builtin | :noglob | [a-z]*) ;;
      *) how=none name='' ;;
    esac
    [[ -z $name || ! $how$kind =~ ^all|\[$ ]] || fill_array "$name"
  done
}
fill_array() {
  local rest name; behind "$1"; name=${rest%% *}
  set_variable "$1="$'\035${(element)'"$1"$'[@]}\035'
  [[ $refs != *" $1="* ]] || set_variable "$name="$'\035${(element)'"$name"$'[@]}\035'   # and the array that it is a second name for
}
# Where such a word passes: refuses an element of an array among the words $1 when the command has one of the words $2 anywhere.
no_element() { ! may_be "$@" || deny "$flagged_text"; }
may_be() { [[ $1 == *'${(element)'* ]] && LC_ALL=$characters grep -Eqi -- "(^|[^[:alnum:]_-])($2)([^[:alnum:]_-]|\$)" <<<"$anywhere"; }
# As may_be, for a place where only the element counts: when the command has its array set_for_good, it looks in the words of that.
known_arrays=' ' other_arrays=' '
may_hold() {
  local rest=$1 name each text=$1
  while [[ $rest =~ [$][{]\(element\)([A-Za-z_][A-Za-z0-9_]*)(.*)$ ]]; do
    name=${BASH_REMATCH[1]} rest=${BASH_REMATCH[2]}
    if [[ $known_arrays$other_arrays != *" $name "* ]]; then
      if set_for_good "$name" && [[ " ${turns[*]}" == *" set_$name="* ]]; then known_arrays+="$name "; else other_arrays+="$name "; fi
    fi
    [[ $known_arrays == *" $name "* ]] || { may_be "$@"; return; }
    for each in "${turns[@]}"; do [[ $each != "set_$name="* ]] || text+=$'\n'${each#*=}; done
  done
  [[ $1 == *'${(element)'* ]] && LC_ALL=$characters grep -Eqi -- "(^|[^[:alnum:]_-])($2)([^[:alnum:]_-]|\$)" <<<"$text"
}
turns=()   # each value that a variable got
arrays=0   # 1 once the command fills an array
# Puts in raw the word $1, or for a `"${A[@]}"` or a `"${A[@]:1}"` in it each word of that array, when the command fills it.
spread() {
  local whole before after name k op index items=() all='\$\{([A-Za-z_][A-Za-z0-9_]*)(\[@\](:[-0-9: ]*|:?\+\$\{([A-Za-z_][A-Za-z0-9_]*)\[@\]\})?)\}'
  if [[ $1 != *$'\035'* && $1 =~ $all && ${BASH_REMATCH[4]:-${BASH_REMATCH[1]}} == "${BASH_REMATCH[1]}" ]]; then
    whole=${BASH_REMATCH[0]} name=set_${BASH_REMATCH[1]} op=${BASH_REMATCH[2]}
    if [[ ${!name} == $'\035'* ]]; then
      before=${1%%"$whole"*} before=${before#"$loose"} after=${1#*"$whole"}
      pick "${!name}" "$op"
      (( ${#items[@]} )) || { [[ -z $before$after ]] || raw+=("$before$after"); return; }
      [[ -z $before ]] || items[0]=$before${items[0]#"$loose"}
      items[${#items[@]}-1]+=$after
      for k in "${items[@]}"; do [[ $1 != "$loose"* || $k == "$loose"* ]] || k=$loose$k; raw+=("$k"); done
      return
    fi
  fi
  raw+=("$1")
}
# For a variable whose value the guard no longer knows. The third reading takes an array for an empty one then, as it does
# for the bare name of any array, and the fourth for one that the command fills.
lose() {
  is_name "$1" || return 0
  if [[ $doubting$elements == 00 || ${!1} != $'\035'* ]]; then unset "$1"; elif (( elements )); then fill_array "${1#set_}"; else printf -v "$1" %s $'\035'; fi
}
# forget <n>: for the end of a loop that a `break` may have ended at any turn. A variable that got a value since the
# first n in turns may have any of them: the guard takes main, master or dev when that is one, and else none.
forget() {
  local each name branch='^\+?(.*:)?(refs/heads/|heads/)?(main|master|dev)$'
  for each in "${turns[@]:$1}"; do
    name=${each%%=*} each=${each#*=}
    is_name "$name" || continue
    if [[ $each =~ $branch ]]; then printf -v "$name" %s "$each"
    elif [[ ! ${!name} =~ $branch ]]; then lose "$name"; fi
  done
}
loose=$'\034' blank=$'[[:space:]\036]'
hooked=$'(^|[^A-Za-z0-9_-])(-c|--config|--config-env)([[:space:]\036=]*)["\']?[Cc][Oo][Rr][Ee]\\.[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]'
# What only the rules about hooks and about the first push of a new repo need runs in a process of its own, where aside is 1. So
# nothing that it sets, counts or looks up reaches the commands behind it. Only a refusal comes out, and which switches of a hook
# manager are exported. At a limit it ends with 1.
aside=0 asides=0 first_pushes=0 worked_out=0
only_refuses() { # only_refuses <function> <words>, up to 100 times, and as often for the first push
  local told status
  (( ! aside )) || { "$@"; return; }
  if [[ $1 == judge_first_push ]]; then (( ++first_pushes <= 100 )); else (( ++asides <= 100 )); fi || return
  told=$(aside=1 lookups=0 again=0; give_up() { builtin exit 11; }; "$@"; printf '%s' "$skips_hooks$exported_names"; builtin exit 10); status=$?
  case $status in
    10) exported_names=${told:1}; (( ${told:0:1} != 2 )) || skips_hooks=2 ;;
    11) return 1 ;;
    0 | 2) printf '%s\n' "$told"; exit "$status" ;;   # from deny and from broken
    *) broken "$no_program" ;;
  esac
}
known_aside() { # known, for such a rule, up to 200 times
  filled=$1
  [[ $1 == *[\$\`]* ]] && (( ++worked_out <= 200 )) || return 0
  filled=$(lookups=0 again=0; give_up() { builtin exit; }; known "$1"; printf '%s.' "$filled"); filled=${filled%.}
}
fill() { # known, for a word as read_commands prints it: a \034 in front stays there
  if [[ $1 == "$loose"* ]]; then known "${1:1}"; filled=$loose$filled; else known "$1"; fi
}
# cut_word <word>: adds to given the words that a shell makes of one that `fill` gave. One that may be cut (after a \034)
# is one for each choice in {a,b}, and each of those ends at each blank and is none at all when it is empty.
cut_word() {
  local word=$1 choices='\{.*,.*\}'
  if [[ $word != "$loose"* ]]; then given+=("$word"); return; fi
  word=${word:1}
  if [[ $word == *,* && $word == *\}* ]]; then
    if [[ $word == *'${(element)'* ]]; then given+=("\${${word#*'${'}"); return; fi   # `{x,${A[1]}}`, and zsh's `${A[1,2]}`
    letters "$word"; (( long <= 5000 )) || give_up   # here, because on a long word $choices takes Linux seconds, and a glob for it bash 3.2
    [[ ! $word =~ $choices ]] || while [[ $word =~ \$\{[^{}]*\} ]]; do word=${word/"${BASH_REMATCH[0]}"/\$}; done   # {main,${B}}
  fi
  cut_braces "$word"
}
# An element of an array without quotes may be several words, so behind the one that cut_word gives for the filled word $1 stands
# another that only a run would tell.
more_words() { [[ $1 != "$loose"*'${(element)'* ]] || given+=("\${${1#*'${'}"); }
cuts=0   # the characters gone through
cut_braces() { # the innermost braces first
  local choice choices from to
  (( ${#given[@]} < 5000 )) || give_up
  if [[ $1 == *,* && $1 =~ ^(.*)\{([^{}]*,[^{}]*)\}(.*)$ ]]; then
    letters "$1"; (( (cuts += long + 50) <= 200000 )) || give_up   # `{,}{,}{,}` doubles the work at each pair and adds no word
    from=${BASH_REMATCH[1]} to=${BASH_REMATCH[3]}
    IFS=, read -ra choices <<<"${BASH_REMATCH[2]},"
    for choice in "${choices[@]}"; do cut_braces "$from$choice$to"; done
  elif [[ -n $1 && ! $1 =~ $blank ]]; then given+=("$1")
  else
    # A `-c core.hooksPath` written out in a partly known word goes in front, where git's own flags stand: the words
    # ahead of it may be unknown ones (`G="-C $T -c core.hooksPath=x"; git $G commit`).
    [[ $1 != *[\$\`]* || ! $1 =~ $hooked ]] || given+=(-c core.hooksPath=)
    if [[ $1 == *'$('* || $1 == *'${'* || $1 == *\`* ]]; then cut_blanks "$1"
    else
      read -ra choices <<<"${1//$'\036'/ }"
      given+=("${choices[@]}")
    fi
  fi
}
# cut_blanks <word with a substitution>: as cut_braces, for a word that is only partly known. A shell cuts it at each
# blank of what it holds, but not at one inside a `$( )`, a `${ }` or backticks that stand in the command. A bracket in
# quotes inside one of those counts for nothing. One that never closes was text, so the rest is cut at every blank.
# What the command had in quotes is not in the word, so `"a "$B" -n c"` is cut at its own blanks too.
# A hook flag written out in the word may be what it gives (`$([ -n "$CI" ] && echo --no-...)`), so git gets it as a
# word of its own too, behind the others (`-c core.hooksPath`: cut_braces, above).
cut_blanks() {
  local each words
  letters "$1"; (( (cuts += long + 500) <= 200000 )) || give_up
  # Not `< <( )`: bash 3.2 holds each one open until the function that runs the loop returns, and a Mac has 256.
  words=$(printf '%s' "${1//$'\036'/ }" | LC_ALL=C awk -v ends_in_n="$ends_in_n\$" '
    BEGIN { RS = "\001" }
    {
      n = split($0, piece, /[ \t\n]+/); first = 1; depth = ticks = 0; quote = ""; flags = ""
      for (i = 1; i <= n; i++) {
        if (match(piece[i], /(^|["\047(`;&|{])--no-v[a-z-]*/)) {
          x = substr(piece[i], RSTART, RLENGTH); sub(/^[^-]*/, "", x); flags = flags x "\n"
        }
        m = split(piece[i], c, "")
        for (k = 1; k <= m; k++) {
          x = c[k]
          if (quote != "") { if (x == quote) quote = ""; else if (x == "\\" && quote == "\"") k++ }
          else if (x == "`") ticks = !ticks
          else if (x == "$" && (c[k + 1] == "(" || c[k + 1] == "{")) { depth++; k++ }
          else if (!depth && !ticks) continue
          else if (x == "\\") k++
          else if (x == "\047" || x == "\"") quote = x
          else if (x == "(" || x == "{") depth++
          else if (depth && (x == ")" || x == "}")) depth--
        }
        if (depth || ticks) continue
        # A setting of the hooks written out inside may be what the substitution gives, so it stands in front as a word.
        if (first < i) {
          keys = ""; dash = ""
          for (k = first; k <= i; k++) {
            x = piece[k]; sub(/^["\047(`]+/, "", x); sub(/[)`"\047;]+$/, "", x)
            if (tolower(x) ~ /^core\.hookspath/) keys = keys x "\n"; else if (x == "-c") dash = "-c\n"
          }
          if (keys != "") printf "%s%s", dash, keys
        }
        for (; first < i; first++) if (piece[first] != "") printf "%s ", piece[first]
        if (piece[i] != "") print piece[i]
        first = i + 1
      }
      for (; first <= n; first++) if (piece[first] != "") print piece[first]
      # `-n` skips the hooks of a commit, so it counts where echo or printf has nothing to print behind it.
      t = $0; gsub(/;;|;[ \t\n]*fi/, ")", t); m = split(t, seg, /[)`]/)
      for (i = 1; i < m; i++) {
        for (k = split(seg[i], part, /[;|&}]/); k > 0; k--) {
          x = part[k]
          if (x ~ /(echo|printf)[ \t\n]/ && x ~ ends_in_n) { flags = flags "-n\n"; break }
        }
      }
      printf "%s", flags
    }') || give_up
  [[ -z $words ]] || while IFS= read -r each; do given+=("$each"); done <<<"$words"
  (( ${#given[@]} < 5000 )) || give_up
}
# start_loop <words after `for`, as read_commands prints them>: puts the words of a loop in values, and the loop itself on
# top of the others in loop_at (the line it starts on), loop_name, loop_next and loop_end (its next value and the one past
# its last), loop_from (how many turns has by then) and loop_full (1 when no value is empty). A pattern is one value, the
# one that `name_of` finds, and one that names nothing is also itself. Without words that can be read here the loop has one
# turn, with a `$`: a value that only a run would tell.
loop_hooks=()   # the variable of each loop around a command, with the pattern that names files of hooks
start_loop() {
  local word given=() name=${1:-} all=() last='' missing=0 full=0 of_hooks=''
  [[ ${2:-} != in ]] || all=("${@:3}")
  is_name "$name" || name=''
  if (( ${#all[@]} )); then
    set --   # with thousands of arguments here, each call below takes bash 3.2 a millisecond
    full=1
    for word in "${all[@]}"; do
      [[ $word == "$loose"* || $word != *[\$\`]* ]] || full=0   # in quotes it may be an empty one
      fill "$word"; cut_word "$filled"; more_words "$filled"
      [[ $filled == "$loose"* && $filled =~ $blank ]] || continue
      (( ++judged <= 200 )) || give_up
      ! names_one "$filled" || given+=("${filled:1}")   # zsh cuts no variable
    done
  fi
  (( ${#given[@]} )) || given=(\$)
  loop_at+=("$at") loop_name+=("$name") loop_next+=("${#values[@]}") loop_from+=("${#turns[@]}") loop_full+=("$full")
  for word in "${given[@]}"; do
    if [[ $word == *[*?[]* && $word != *'${('* && ! $word =~ $blank ]]; then
      [[ $word == "$last" ]] || { name_of "$here" "$word"; missing=$? last=$word; }
      (( ! missing )) || values+=("$word")   # one that names nothing stays as it is
      ! near_hooks "$here/$word" || ! names_hook "$here/$word" || of_hooks=$word
      word=${named:-\$}
    fi
    values+=("$word")
  done
  loop_end+=("${#values[@]}") loop_hooks+=("$name=$of_hooks")
}
next_turn() { # the next value for the variable of the innermost loop. Returns 1, and forgets the loop, after the last one
  local top=$(( ${#loop_at[@]} - 1 )) next value name
  (( top >= 0 )) || return
  next=${loop_next[top]}
  if (( next == loop_end[top] )); then unset "loop_at[top]" "loop_name[top]" "loop_next[top]" "loop_end[top]" "loop_from[top]" "loop_full[top]" "loop_hooks[${#loop_hooks[@]}-1]"; return 1; fi
  value=${values[next]} loop_next[top]=$((next + 1))
  letters "$value"; (( long < 2000 )) || value='$'
  is_name "${loop_name[top]}" || return 0
  name=set_${loop_name[top]}
  if [[ $doubting == 1 && ${!name} == $'\035'* ]]; then lose "$name"; return 0; fi   # an array stays an empty one there
  printf -v "$name" %s "$value"
  turns+=("$name=$value")
}
# Whether the word $1, as read_commands prints it, is the variable of a loop around it that has a value in each turn.
of_loop() {
  local k name
  for k in "${!loop_name[@]}"; do
    name=${loop_name[k]}
    is_name "$name" || continue
    [[ ${loop_full[k]} == 1 && ( $1 == "$loose\$$name" || $1 == "$loose\${$name}" ) ]] || continue
    name=set_$name; [[ ${!name} == "${values[loop_next[k]-1]}" ]] && return   # and nothing else set it
  done
  return 1
}

# Is the folder $1 a repo, a worktree or a `.git` on a branch where Claude may commit, or on none? Reads that from the two
# files that git reads for it, HEAD and the branch's own, because asking git takes a hundred times as long and a pattern
# can name hundreds of folders. Anything else is left to `look`.
on_own_branch() {
  local at=$1/.git line='' common='' ref=''
  [[ -e $at ]] || at=$1
  if [[ -f $at ]]; then   # a worktree's names the folder that its HEAD is in
    { read -r line <"$at"; } 2>/dev/null
    at=${line#gitdir: }; [[ $at == /* ]] || at=$1/$at
  fi
  [[ ( ( -d $at/objects && -d $at/refs ) || -f $at/commondir ) && ! -L $at/HEAD ]] || return   # else it is no repo, or its HEAD is a link to a branch
  { read -r line <"$at/HEAD"; } 2>/dev/null
  [[ ! $line =~ ^[0-9a-f]{40,}$ ]] || return 0
  # git writes .invalid when it keeps the branch elsewhere.
  [[ $line == 'ref: refs/heads/'* && ! ${line#ref: refs/heads/} =~ ^(main|master|dev|\.invalid)$ ]] || return
  # The branch can be another name for main (`git symbolic-ref`). Its file then names a branch too, or is a link.
  [[ ! -f $at/commondir ]] || { read -r common <"$at/commondir"; } 2>/dev/null   # a worktree's branches are in its repo
  [[ $common == /* ]] || common=$at/$common
  common+=/${line#ref: }
  [[ ! -e $common ]] || { read -r ref <"$common"; } 2>/dev/null   # there is none when git has packed it
  [[ ! -L $common && $ref != ref:* ]]
}
# Puts in `named` what the pattern $2 names from the folder $1: a folder where Claude may not commit if there is one, else
# a new repo on a protected branch, and else the only name. It is empty when there are more, or when the pattern goes too
# deep to look it up. Returns 1 when there is none.
name_of() {
  local each path base plain hits=() deep='[]*?[].*/.*[]*?[].*/.*[]*?[]'
  local filled reached looked='' spot absent tree on_disk protected branch previous on_record counts_in not_counted dash   # what `look` sets
  local last='' again=0   # what is asked here doesn't count as asked by a loop
  named=''
  [[ $1 != \?* && $2 != *[\$\`]* && ! $2 =~ $deep ]] || return 0
  while IFS= read -r each; do hits+=("$each"); done < <({ cd "$1" && LC_ALL=$characters; } 2>/dev/null && compgen -G "${2/#\~\//$HOME/}" | LC_ALL=C sort)
  (( ${#hits[@]} )) || return
  for each in "${hits[@]}"; do
    path=${each%/}
    if [[ $each != /* ]]; then
      base=$1 plain=$path path=$1/$path
      while [[ $plain == ../* ]]; do base=${base%/*} plain=${plain#../}; done
      [[ ! $base/$plain -ef $path ]] || path=$base/$plain   # as `folder` writes it, and so what the command makes is known by
    fi
    [[ ! -f $path || $path != */.git ]] || path=${path%/*}   # a worktree's
    [[ -d $path ]] && ! is_made "$path" || continue
    if ! in_a_clone "$path"; then   # there the files still show what was there before
      [[ " ${moved_to[*]} " =~ \ (main|master|dev)\  ]] || ! on_own_branch "$path" || continue
      # A plain folder is in the repo around it, like the ones next to it, so git is asked about that one once.
      while [[ $path == */* && $path != */.. && ! -L $path && ! -e $path/.git && ! -e $path/HEAD ]]; do path=${path%/*}; done
    fi
    [[ ${path:-/} != "$last" ]] || continue
    last=${path:-/}; look "$last"
    ! off_limits || { named=$each; return; }
    [[ -n $named || ! $branch =~ ^($protected)$ ]] || named=$each   # a new repo, where a push is refused
  done
  [[ -n $named ]] || (( ${#hits[@]} != 1 )) || named=${hits[0]}
}

# Puts in `reached` the folder that $2, a path in the command, means from the folder $1. One that only a run would
# tell is its text after a `?`, and one that `mktemp -d` makes is `?new`. With a 1 as $3, it's a path that
# git gets: a `..` behind a link leaves the folder that the link names, and not, as with `cd`, the one that the link
# stands in.
folder() {
  local part parts base=$1 unknown='' pattern='[]*?[]'
  known "$2"
  if (( ! cautious )) && [[ $filled =~ $pattern && $filled != \?* && ! -d $filled && ! -d $base/$filled ]]; then
    name_of "$base" "$filled"
    if [[ -n $named ]]; then filled=$named; else unknown=\?; fi
  fi
  case $filled in
    '') reached=$base ;;
    '~') reached=$HOME ;;
    \~/*) reached=$HOME/${filled#??} ;;
    \?*) reached=$filled ;;
    *[\$\`]*)
      reached="?$filled"
      if [[ $filled =~ mktemp[^\)]*[[:space:]](-[a-zA-Z]*d|--directory) ]]; then
        reached='?new' part=${filled##*[\)\`]}
        [[ $part != /* || $part == *\$* || $part/ == */../* ]] || reached+=${part%/}
      fi ;;
    /*) reached=$filled ;;
    *)
      if [[ $base == \?* ]]; then
        while [[ $filled/ == ../* && $base == */* ]]; do base=${base%/*} filled=${filled#..} filled=${filled#/}; done
        [[ $filled/ == ../* ]] && base="?$base"
        [[ $base != \?/* || ${base:1} =~ $pattern || $base == *[\$\`]* ]] || base=${base:1}   # out of the folder that a pattern names
      fi
      reached=$base${filled:+/$filled} ;;
  esac
  if [[ $reached == /*/.* || $reached == *//* ]]; then
    IFS=/ read -ra parts <<<"$reached"
    reached=''
    for part in "${parts[@]}"; do
      case $part in '' | .) ;; ..) [[ -z ${3:-} ]] || go_through; reached=${reached%/*} ;; *) reached+=/$part ;; esac
    done
    reached=${reached:-/}
  fi
  while [[ $reached == ?*/ ]]; do reached=${reached%/}; done   # one name for a folder, with or without the slash
  [[ -z $unknown || $reached == \?* || ! $reached =~ $pattern ]] || reached=\?$reached
}

# What the command does to folders: made is the new repos and worktrees, made_on the branch on which each new repo starts, or
# nothing for a worktree and a folder of `mktemp`, dirs the folders that are there after a `mkdir` or a `git init`, and
# removed those it removes. clones is 1 when it clones a repo, cloned holds the folders of its clones, cloned_on the branch
# that each is on, cloned_in the chain that each counts in, or nothing, and unsure is 1 when only a run would tell one of
# those folders. others is 1 once another program has run that may remove files, and skips is the last chain behind a `||`.
# shared holds the worktrees of a repo that the command doesn't make.
made=('?new') made_on=('') shared=() dirs=() removed=() clones=0 cloned=() cloned_on=() cloned_in=() unsure=0 others=0 skips='-'
is_made() {
  local path
  for path in "${made[@]}"; do [[ $1/ == "$path"/* ]] && return; done
  return 1
}
# Whether the path $1 is in a repo that the command makes, or in a folder of `mktemp`. A worktree of another repo is none: it has the
# hooks of that one.
in_trial() {
  local path own=''
  for path in "${made[@]}"; do [[ $1/ != "$path"/* || ${#path} -lt ${#own} ]] || own=$path; done
  [[ -n $own ]] || { in_new_clone "$1"; return; }
  for path in "${shared[@]}"; do [[ $path != "$own" ]] || return; done
}
# The links that the command makes, and the folder of each. met is 1 once a folder lies behind one. The command is then
# read again with linked=1, as if each `ln` worked, so that a link only adds refusals.
links=() aims=() linked=0 met=0
# Puts in followed the folder $1, without those links in it when linked is 1.
follow() {
  local k count
  followed=$1
  for (( count = 0; count < 10; count++ )); do
    for (( k = ${#links[@]} - 1; k >= 0; k-- )); do
      if [[ $followed/ == "${links[k]}"/* ]]; then
        met=1; (( linked )) || return 0
        followed=${aims[k]}${followed:${#links[k]}}; continue 2
      fi
    done
    return
  done
}
go_through() { # for folder: the folder in reached, when it is a link
  follow "$reached"; reached=$followed
  [[ ! -L $reached ]] || reached=$(cd "$reached" 2>/dev/null && pwd -P)
}
note_link() { # note_link <the words after ln>
  local word given=() flags='' to each reached inside=0
  for word; do
    known "$word"
    if [[ $filled == -* ]]; then flags+=$filled; else given+=("$filled"); fi
  done
  (( ${#given[@]} )) || return
  (( ${#given[@]} > 1 )) || given+=(.)
  word=${given[${#given[@]}-1]}
  folder "$here" "$word"; to=$reached
  [[ $to != '?new' || ${word##*[\)\`]} != *\$* ]] || inside=1   # a name in a new folder that only a run would tell
  for each in "${given[@]:0:${#given[@]}-1}"; do
    each=${each%/}
    if [[ $inside == 1 || " ${removed[*]} " != *" $to "* ]] && is_dir "$to"; then   # the link is made in it
      folder "$to" "$each" 1; links+=("${to%/}/${each##*/}") aims+=("$reached")
      [[ ( -L $to || " ${links[*]} " == *" $to "* ) && $flags == *f* && $flags == *[nhT]* ]] || continue   # else it takes the place of that link
    elif [[ $to == */.git && $each == */.git ]]; then
      folder "${to%/*}" "${each%/.git}" 1; links+=("${to%/.git}") aims+=("$reached")
    fi
    folder "${to%/*}" "$each" 1; links+=("$to") aims+=("$reached")
  done
}
is_dir() { # a folder that is there, or that the command makes with nothing in it
  local path
  if (( ${#links[@]} )); then follow "$1"; set -- "$followed"; fi
  [[ -d $1 || $1 == '?new' ]] && return
  for path in "${dirs[@]}"; do [[ $path/ == "$1"/* ]] && return; done
  return 1
}
# As is_dir, but a `mkdir` may have made a folder in a clone whose name can't be told.
is_there() { if (( unsure )); then [[ -d $1 ]]; else is_dir "$1"; fi; }
new_clone() { # new_clone <folder> <the words after clone>
  local to=$1 on=main in='' given=() k gone=0 files each
  shift
  while (( $# )); do
    case $1 in
      -b | --br | --bra | --bran | --branc | --branch) known "${2:-}"; on=$filled; shift ;;
      --co | --con | --conf | --confi | --config) judge_settings "${2:-}"; shift ;;   # git takes a long flag cut short
      -c) judge_settings "${2:-}"; shift ;;
      -c?*) judge_settings "${1#-c}" ;;
      # `-qc <setting>` too, behind flags that take no value.
      -[qnlsv46]*)
        if [[ $1 =~ ^-[qnlsv46]+c(.*)$ ]]; then
          if [[ -n ${BASH_REMATCH[1]} ]]; then judge_settings "${BASH_REMATCH[1]}"; else judge_settings "${2:-}"; shift; fi
        fi ;;
      --co=* | --con=* | --conf=* | --confi=* | --config=*) judge_settings "${1#*=}" ;;
      --br=* | --bra=* | --bran=* | --branc=* | --branch=*) known "${1#*=}"; on=$filled ;;
      -b?*) known "${1#-b}"; on=$filled ;;
      -o | --origin | --depth | --reference | --reference-if-able | --filter | -j | --jobs | --separate-git-dir | --template | -u | --upload-pack | --upstream-remote-name | --name | --org | --fork-name | --remote-name | --shallow-since | --shallow-exclude | --server-option | --bundle-uri | --ref-format | --revision) shift ;;
      -*) ;;
      *) given+=("$1") ;;
    esac
    (( $# )) && shift
  done
  (( ${#given[@]} )) || return
  [[ -n $on && $on != *[\$\`]* ]] || on=main
  if (( ${#given[@]} == 1 )); then   # the folder is named after the repo
    known "${given[0]}"; filled=${filled%/} filled=${filled%/.git} filled=${filled%.git} given[1]=${filled##*[/:]}
  fi
  folder "$to" "${given[1]}"
  reached=${reached%/}
  # Into a folder that holds something, a clone fails, unless the command removes that first, or each file in it. Another
  # program may do that, and so may an `rm` whose folder only a run would tell, so the third reading takes the clone to work
  # behind either.
  files=''
  [[ ! -d $reached ]] || files=$(ls -A "$reached" 2>/dev/null) || broken "ls is missing or ended with an error"
  if [[ -n $files ]]; then
    files=$'\n'$files$'\n'
    for k in "${removed[@]}"; do
      [[ $reached/ != "$k"/* && ( $doubting == 0 || $k != \?* || $k == '?new'* ) ]] || gone=1
      each=$'\n'${k##*/}$'\n'
      [[ ${k%/*} != "$reached" ]] || files=${files/"$each"/$'\n'}
    done
    [[ $files != $'\n' ]] || gone=1
    if (( ! gone && ! (doubting && others) )); then
      # What `&&` joins to a clone runs only if it worked, unless a `||` may have skipped the clone.
      [[ $joined == 1 && $chain != "$skips" ]] || return
      in=$chain
    fi
  fi
  for k in "${!cloned[@]}"; do [[ ${cloned[k]} != "$reached" || ${cloned_on[k]} == "$on" ]] || on=main; done
  [[ $reached == \?* && $reached != '?new'* ]] && unsure=1
  cloned+=("$reached") cloned_on+=("$on") cloned_in+=("$in")
}
# For the other commands that clone a repo: other_clone <folder> <the words after its name>. On a protected branch the
# folder still counts as part of the repo around it, where the guard refuses more than in a clone.
other_clone() {
  look "$1"
  off_limits || { clones=1; new_clone "$@"; }
}
# Whether the folder $1 is in a clone that the command makes. Sets clone_root, and clone_on to the branch it is on. A
# folder that is neither there nor made by the command is taken for a clone too, because the name of one can be
# something that only a run would tell. Its root is then the first folder in the path that isn't there.
in_a_clone() {
  local k up
  (( clones )) && ! is_made "$1" || return 1
  clone_root='' clone_on=main
  for k in "${!cloned[@]}"; do
    [[ -z ${cloned_in[k]} || $chain. == "${cloned_in[k]}".* ]] || continue
    if [[ $1/ == "${cloned[k]}"/* && ${#cloned[k]} -ge ${#clone_root} ]]; then clone_root=${cloned[k]} clone_on=${cloned_on[k]}; fi
  done
  [[ -z $clone_root ]] || return 0
  is_there "$1" && return 1
  clone_root=$1 up=${1%/*}
  while [[ -n $up && $up != "$clone_root" ]] && ! is_there "$up"; do clone_root=$up up=${up%/*}; done
}
# Whether the file $1 is in a clone that the command makes. in_a_clone looks at folders only, so a file that is there counts as
# missing, and as a clone.
in_new_clone() {
  local each
  in_a_clone "$1" || return
  for each in "${cloned[@]}"; do [[ $each != "$clone_root" ]] || return 0; done
  # Where only a run would tell the folder of a clone, as in a loop, each repo that isn't there yet can be that clone, but not the
  # folder that the command is in, because a `cd` to it may have failed.
  (( unsure )) && [[ $1 == /*/.git/* && ${1%%/.git/*} != "$here" ]] && ! is_there "${1%%/.git/*}"
}
new_repo() { # new_repo <init|add> <folder> <the words after it>
  local kind=$1 to=$2 from=$2 path new=0 on=main named=0
  shift 2
  while (( $# )); do
    case $1 in
      -b | --initial-branch) on=${2:-}; shift ;;
      -B | --template | --separate-git-dir | --object-format | --reason) shift ;;
      -b*) on=${1#-b} ;;
      --i*=*) on=${1#*=} ;;
      --no-i*) on=main ;;
      --*=*) ;;
      # Joined and shortened ones. With a folder that only a run would tell, the value counts for one too.
      -q*b | --i*) on=${2:-}; [[ "${*:2}" == *[\$\`]* ]] || shift ;;
      -q*b*) on=${1#*b} ;;
      --t* | --se* | --o* | --r*) [[ $kind != init || "${*:2}" == *[\$\`]* ]] || shift ;;
      -*) ;;
      *) (( named++ )) || { folder "$to" "$1"; to=$reached; } ;;
    esac
    (( $# )) && shift
  done
  [[ $kind == init ]] && dirs+=("$to")
  # Where a repo is now, neither makes a new one, unless the command removes the old one first.
  [[ -e $to/.git ]] || new=1
  for path in "${removed[@]}"; do [[ $to/ == "$path"/* || $path == "$to/.git" ]] && new=1; done
  [[ $kind == init && $to != \?* ]] || on=''   # git's hook sees a push from a new worktree in a repo that has a branch of a remote, and a `mktemp -d` is for a trial
  [[ $kind == init ]] || in_trial "$from" || shared+=("$to")
  (( new )) && made+=("$to") made_on+=("$on") looked=$'\001'
}

# What an `rm`, `mv` or `mkdir` does to the first ten folders it names: touch_folders <rm|mv|mkdir> <words>.
touch_folders() {
  local kind=$1 given=() count path to_last=1
  shift
  while (( $# )); do
    case $1 in
      -*)
        if [[ $kind == mv && $1 =~ ^(-[^St-]*t|--t[a-z-]*)(.*)$ ]]; then   # `-ft <folder>` and `-t<folder>` too
          to_last=0; [[ -n ${BASH_REMATCH[2]} ]] || shift
        fi ;;
      *) given+=("$1") ;;
    esac
    (( $# )) && shift
  done
  count=${#given[@]}
  [[ $kind == mv ]] && count=$(( count - to_last ))   # the last one is where they go
  [[ $kind == mkdir ]] || (( count > 0 && count <= 10 )) || removed+=(\?)   # `xargs rm`, or more than are looked at
  (( count > 0 )) || return
  for path in "${given[@]:0:count > 10 ? 10 : count}"; do
    [[ $kind == mkdir || $path != *[*?[{]* ]] || removed+=(\?)   # a pattern may name more than the one folder that `folder` finds
    folder "$here" "$path"
    if [[ $kind != mkdir ]]; then removed+=("$reached")
    elif ! in_a_clone "$here" || [[ $reached != "$clone_root"/* ]]; then dirs+=("$reached"); fi   # one in a clone is part of it
  done
}

# A `cd`: change_folder <1 when && follows> <0 when it may not run> <path>. One that may fail or not run counts in
# its own chain (cd_in). After it the command can still be in the old folder (cd_from), which is then the one
# judged when the folder in the `cd` is missing (cd_gone) or when the old one is on main. solid is the last folder
# whose path is known. astray is the other one of the two folders, once the command goes on without waiting for the `cd`.
# Of two steps in one chain either may be the last one that ran, and cd_past is a folder between them that is on main.
change_folder() {
  local to=$left sure=$2 gone=0
  [[ $here == \?* ]] || solid=$here
  [[ $3 != /* ]] || astray=''
  [[ $3 == - ]] || { folder "$here" "$3"; to=$reached; }
  if [[ -n $astray && $3 != - ]]; then   # the step starts in either folder
    folder "$astray" "$3"; astray=$reached
  fi
  if [[ $to/ != '?new'/* ]] && ! is_dir "$to"; then
    sure=0
    if ! is_made "$to" && ! in_a_clone "$to"; then
      gone=1
      if (( ! $1 )); then
        if [[ $to == \?*'${(element)'* ]]; then cd_note=''; elif [[ $to == \?* ]]; then cd_note=$unknown_folder; else cd_note=" The folder $to$not_there"; fi
        astray=${astray:-$to} to=$here
      fi
    fi
  fi
  if (( ! sure )); then
    if [[ -z $cd_in ]]; then cd_in=$chain cd_from=$here
    elif look "$here"; [[ $branch =~ ^($protected)$ ]]; then cd_past=$here; fi
    cd_gone=$gone
  fi
  left=$here here=$to
}

# Sets tree, branch, previous and protected for the folder $1, at the point `chain` of the command. A checkout
# earlier in the command moved the branch of its worktree: moved_trees and moved_to keep those moves. moved_in is
# the chain that a move counts in, for one that can fail and leave the command on main, or empty. counts_in is that of
# the move that led to branch. A move to no branch (`git checkout HEAD~1`) is empty in moved_to. moved_by is the chain that
# only runs when the move worked, or empty for one that can't fail. previous is the branch before this one, a protected one
# if HEAD may have been on it, and on_record is 1 while the one that git has on record may still be it. spot is the folder
# to ask git in: a folder that is not there yet is in the repo around it, unless the command makes a repo there, and one
# that only a run would tell is judged like the last one whose path is known.
# After the first turn of a loop, each question to git and each word judged counts, so that the hook ends in time.
again=0 asked=0 again_words=0 aside_words=0 switch_lines=0 values_read=''
ask() { (( ! again || ++asked <= 100 )) || give_up; }
looked=$'\001' spot='' absent='' moved_trees=() moved_to=() moved_in=() moved_by=() moved_dash=()
look() {
  local common repo line k holds key
  if (( ${#links[@]} )); then follow "$1"; set -- "$followed"; fi
  key=$1
  [[ $1 != \?* ]] || key+=$'\001'$solid
  ! in_a_clone "$1" || key+=$'\001'$clone_root$'\001'$clone_on   # that may change with the chain, or with a `mkdir`
  if [[ $key != "$looked" ]]; then
    [[ $looked == $'\002'"$key" ]] || ask
    looked=$key spot=$1 absent='' tree='' on_disk='' protected='main|master|dev'
    if [[ $1 == *'?each'* ]]; then
      spot=/ tree='clone each' on_disk=main absent=" The guard can't tell the repos of 'git for-each-repo', so it took them to be on main."
    elif [[ $1 == \?*'${(element)'* ]]; then
      spot=/ tree='clone ?' on_disk=main absent=$in_an_array
    elif in_a_clone "$1"; then
      spot=/ tree="clone $clone_root" on_disk=$clone_on absent=$in_clone
    elif ! is_made "$1"; then
      if [[ $1 == \?* ]]; then
        spot=$solid absent=$unknown_folder
        (( ! ${#links[@]} )) || { follow "$spot"; spot=$followed; }   # it may be such a link
        is_made "$spot" || while [[ ! -d $spot && $spot == */* ]]; do spot=${spot%/*}; done   # or no folder yet
        spot=${spot:-/}
      else
        while [[ ! -d $spot && $spot == */* ]]; do spot=${spot%/*}; done
        spot=${spot:-/}
        [[ $spot == "$1" ]] || absent=" The folder $1$not_there"
      fi
      tree=$(git -C "$spot" rev-parse --absolute-git-dir 2>/dev/null)
      case $? in 0 | 128) ;; *) broken "git is missing or ended with an error" ;; esac   # 128: no repo
    else   # a commit is fine in a new repo, on any branch
      for k in "${!made[@]}"; do [[ -z ${made_on[k]} || $1/ != "${made[k]}"/* ]] || tree="new ${made[k]}" on_disk=${made_on[k]}; done
    fi
    if [[ -n $tree && $tree != clone* && $tree != new* ]]; then
      on_disk=$(git -C "$spot" branch --show-current 2>/dev/null) || broken "git can't tell the branch in $spot"
      small on_disk
      common=$(git -C "$spot" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
      repo=$(cd "${common%/.git}" 2>/dev/null && pwd -P)
    fi
    if [[ -n $repo && -f $overrides_file ]]; then
      while IFS= read -r line; do
        line=${line%%#*}
        [[ $line =~ ^[[:space:]]*(.*[^[:space:]])[[:space:]]+push-main[[:space:]]*$ ]] || continue
        line=${BASH_REMATCH[1]#[\"\']}
        folder / "${line%[\"\']}"
        if [[ $(cd "$reached" 2>/dev/null && pwd -P) == "$repo" ]]; then protected='dev'; break; fi
      done < "$overrides_file"
    fi
  fi
  branch=$on_disk previous='' on_record=1 counts_in='' not_counted='' dash=''
  for (( k = 0; k < ${#moved_trees[@]}; k++ )); do
    [[ ${moved_trees[k]} == "$tree" && $tree != 'clone ?' ]] || continue   # which one that was, only a run would tell
    holds=0
    if [[ -z ${moved_by[k]} || $chain. == "${moved_by[k]}".* ]]; then previous=$branch on_record=0 holds=1
    elif [[ ! $previous =~ ^($protected)$ ]]; then previous=$branch; fi
    if [[ -z ${moved_to[k]} ]]; then :
    elif [[ -z ${moved_in[k]} || $chain. == "${moved_in[k]}".* ]]; then
      # Where the checkout may fail on a protected branch, the name of another one instead of the dash is no help.
      [[ $holds == 0 && $branch =~ ^($protected)$ ]] || dash=${moved_dash[k]}
      branch=${moved_to[k]} counts_in=${moved_in[k]}
    else not_counted=" The checkout in this command may fail or not run, so it counts only for what '&&' joins to it."; fi
  done
  [[ $tree != new* || ${2:-} == push ]] || tree='' on_disk='' branch='' previous='' looked=$'\002'$key   # the next look finds it again, and doesn't count
}

# Writes main, master or dev in the variable $1 without capitals: a Mac keeps `MAIN` and `main` in one file, so there git
# takes both for the same branch.
small() {
  case ${!1} in
    [Mm][Aa][Ii][Nn]) printf -v "$1" main ;;
    [Mm][Aa][Ss][Tt][Ee][Rr]) printf -v "$1" master ;;
    [Dd][Ee][Vv]) printf -v "$1" dev ;;
  esac
}
# Puts in place the branch that git takes $1 for: the one before this one for a `-` or `@{-1}`, the upstream for `@{u}`, and
# else the name itself.
# Behind a `cd` that may have failed, the one of either folder counts. dash is what a refusal says when a dash led to the
# protected branch, and moved_dash keeps it with the move.
by_place() {
  local record=''
  place=$1 dash=''
  case $1 in
    - | '@{-1}')
      (( ! on_record )) || record=$(git -C "$spot" check-ref-format --branch '@{-1}' 2>/dev/null)
      if [[ -n $astray && ! $record =~ ^($protected)$ ]]; then
        if [[ -d $astray ]]; then record=$(git -C "$astray" check-ref-format --branch '@{-1}' 2>/dev/null); else record=${protected%%|*}; fi
      fi
      place=${previous:-$record}
      [[ ! $record =~ ^($protected)$ ]] || place=$record
      [[ ! $place =~ ^($protected)$ ]] || dash=" The '$1' may lead to $place here. Write the name of your branch instead." ;;
    '@{-'*) place=${protected%%|*} ;;   # one further back may be any
    *'@{'[uU]*) record=$(git -C "$spot" check-ref-format --branch "$1" 2>/dev/null); place=${record:-$1} ;;   # the upstream, when that is a local branch
  esac
}
# A checkout or switch: judge_checkout <1 when && follows> <2 when sure to run> <checkout|switch> <words>. Moves the
# branch when the words name one.
judge_checkout() {
  local joined=$1 sure=$(( $2 == 2 )) sub=$3 dash='' new='' name='' names=0 track=0 files=0 detaches=0 makes='' in='' by='' flags='' word
  shift 3; ask
  while (( $# )); do
    case $1 in
      --) [[ $sub == switch ]] || { (( $# > 1 )) && names=2; break; } ;;
      # git takes a long flag cut short.
      --or*=* | --cr*=* | --force-*=*) makes=${1%%=*} new=${1#*=}; break ;;
      --or* | --cr* | --force-*) makes=$1 new=${2:-}; shift; break ;;
      -p | --patc | --patch) return ;;
      -d | --detach) leaves_branch; return ;;
      --de*) detaches=1 ;;
      --t | --t=* | --tr*) track=1 ;;
      --c* | --pathspec-fr*)   # --conflict and the list take the next word
        [[ $1 == --c* ]] || files=1
        [[ $1 == *=* ]] || shift
        sure=0 ;;
      --q* | --no-t*) ;;
      --*) sure=0 ;;
      -?*)   # short flags, alone or together. -b, -B, -c and -C take the rest of the word or the next one.
        word=$1
        [[ ! $word =~ ^-[^bBcC]*t(direct|inherit)$ ]] || word=${word%"${BASH_REMATCH[1]}"}
        [[ $word =~ ^-([^bBcC]*)(.?)(.*)$ ]]
        flags+=${BASH_REMATCH[1]}
        [[ ${BASH_REMATCH[1]} != *t* ]] || track=1
        [[ ${BASH_REMATCH[1]} != *p* ]] || files=1
        [[ -n ${BASH_REMATCH[2]} ]] || { shift; continue; }
        makes=-${BASH_REMATCH[2]} new=${BASH_REMATCH[3]}
        [[ -n $new ]] || { new=${2:-}; shift; }
        break ;;
      *) known "$1"; name=$filled names=$((names + 1)) ;;
    esac
    shift
  done
  # A new branch may have a start point, before or after the options, and then it may fail.
  [[ -z $makes ]] || for word in "${@:2}"; do [[ $word =~ ^(-q|--q.*|--no-t.*)$ ]] || sure=0; done
  [[ $names$track == 00 && $sub-$flags =~ ^(checkout-([flq]*|[lmq]*)|switch-([fq]*|[mq]*))$ ]] || sure=0   # git may refuse any other
  [[ -n $tree ]] || return
  if [[ $tree == new* ]]; then
    if [[ -z $new ]]; then
      [[ $names == 1 && ( $files == 0 || $name =~ ^($protected)$ ) ]] || return 0   # with an empty list of files git switches
      by_place "$name"; new=$place
      if (( track )); then new=${new#refs/} new=${new#remotes/} new=${new#*/}
      # What is a path there, the guard can't ask git either. So `a.txt` and `.` count for one, and `release/1.2` for a branch.
      elif [[ $sub == checkout && ! $new =~ ^($protected)$ && ( $new =~ ^(HEAD|@)$|[]:*?[]|/$|[.]([^0-9]|$) || -e $aim/$new ) ]]; then return 0; fi
    fi
    known_aside "$new"
    [[ -z $filled ]] || { moved_trees+=("$tree") moved_to+=("$filled") moved_in+=('') moved_by+=('') moved_dash+=("$dash"); }
    return 0
  fi
  if [[ -n $new ]]; then
    known "$new"; new=$filled
    [[ $new != @* ]] || { by_place "$new"; new=$place sure=0; }
  elif (( names == 1 )); then
    by_place "$name"
    if [[ $place != "$name" ]]; then
      # Behind a `||` it may be skipped, as in `git checkout main || git checkout -`, and leaves no protected branch.
      [[ ! $place =~ ^($protected)$ && $chain == "$skips" ]] || new=$place
    elif (( track )); then name=${name#refs/} name=${name#remotes/} new=${name#*/}
    elif [[ $name =~ ^(HEAD|@)$ ]]; then :   # the branch it is on already
    # A name that is no branch is a path to restore, and so is that of a remote's branch when a file has it too. The guard
    # can't look into a clone: there, a name with a dot in it or a slash at its end is taken for a path, except after `switch`.
    elif [[ $name =~ ^(main|master|dev)$ || $name == "$previous" || ( $tree == clone* && ( $sub == switch || ! $name =~ [.]|/$ ) ) ]] || is_branch "$name" ||
         { [[ $sub == switch || ! -e $aim/$name ]] && git -C "$spot" for-each-ref --format='%(refname:lstrip=3)' "refs/remotes/*/$name" 2>/dev/null | grep -Fxq -- "$name"; }; then new=$name
    fi
  fi
  if [[ -z $new ]]; then
    [[ $detaches == 0 && ( $names != 1 || -e $aim/$name ) ]] || leaves_branch   # any other name may be a commit
    return
  fi
  small new
  # With -p or a list of files, git restores files and stays on the branch. With an empty list it switches.
  [[ $files == 0 || $new =~ ^($protected)$ ]] || return
  # `git checkout -b $B main` with an empty B fails where there is a main, and what `&&` joins to it doesn't run.
  [[ $doubting == 0 || -z $makes || $makes == *[BC] || $makes == --f* ]] || ! is_branch "$new" || new=\?
  # Only a branch made from here, under a name that is free or with -B or -C, can't fail.
  if [[ $sure == 0 || -z $makes ]] || ! can_make "$new" "$makes"; then
    # In a pipe, or without `&&`, nothing that follows waits for the checkout to work.
    by=$chain
    (( joined )) || by=none
  fi
  if [[ $new =~ ^($protected)$ ]]; then :
  elif [[ $branch =~ ^($protected)$ ]]; then in=$by
  else in=$counts_in; fi   # it holds only where the move that led here does
  # Behind a `||` it may be skipped, and git puts a branch without commits on no record.
  [[ $chain != "$skips" && $makes != --or* ]] || by=none
  moved_trees+=("$tree") moved_to+=("$new") moved_in+=("$in") moved_by+=("$by") moved_dash+=("$dash")
}
leaves_branch() { [[ -z $tree ]] || { moved_trees+=("$tree") moved_to+=('') moved_in+=('') moved_by+=(none) moved_dash+=(''); }; }
# For the other git commands that leave HEAD on the branch $1. The one it was on still counts beside one that Claude may
# commit on, because the command may fail, and so does the one on git's record, because not each of them writes there.
leads_to() {
  look "$aim" push
  ! may_hold "${1:-}" 'main|master|dev' || set -- "${protected%%|*}"
  by_place "${1:-}"
  small place
  if [[ $tree != new* && ! $place =~ ^($protected)$ ]]; then leaves_branch
  elif [[ -n $tree ]]; then moved_trees+=("$tree") moved_to+=("$place") moved_in+=('') moved_by+=(none) moved_dash+=("$dash"); fi
}
# leads_back <file>...: the same for the branch on which a bisect or a rebase began that is still under way. git keeps it in one of
# these files.
leads_back() {
  local file began=''
  look "$aim"
  for file; do [[ ! -f $tree/$file ]] || began=$(cat "$tree/$file"); done
  [[ -n $began ]] || return 0
  leads_to "${began#refs/heads/}"
  [[ $place =~ ^($protected)$ ]] || return 0
  began=" A bisect that began on $place is under way here, and this leads back to $place."
  [[ $1 != rebase* ]] || began=" A rebase that began on $place is under way here, and its commits go to $place. 'git rebase --abort' ends it and leaves $place as it was."
  moved_dash[${#moved_dash[@]}-1]=$began
}
# Whether a branch $1 can be made: a valid name that nothing holds, or that -B or -C takes over from no other worktree.
can_make() {
  local name refs parents=() plain='^[A-Za-z0-9][A-Za-z0-9_-]*(/[A-Za-z0-9][A-Za-z0-9_-]*)*$'
  [[ $1 != *[\$\`]* ]] && { [[ $1 != HEAD && $1 =~ $plain ]] || git check-ref-format --branch "$1" >/dev/null 2>&1; } || return
  [[ $tree != clone* ]] || return 0
  # git first wants a merge, a cherry-pick, a revert or a `git am` to end.
  for name in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-apply; do [[ ! -e $tree/$name ]] || return; done
  name=$1
  while [[ $name == */* ]]; do name=${name%/*} parents+=("refs/heads/$name"); done
  refs=$(git -C "$spot" for-each-ref --format='%(refname) %(worktreepath)' "refs/heads/$1" "${parents[@]}" 2>/dev/null) || return
  refs=$'\n'$refs$'\n' name=$1
  # A branch a/b stands in the way of a, and a of a/b.
  [[ $refs != *$'\n'"refs/heads/$1/"* ]] || return
  while [[ $name == */* ]]; do name=${name%/*}; [[ $refs != *$'\n'"refs/heads/$name "* ]] || return; done
  [[ $refs != *$'\n'"refs/heads/$1 "* ]] || { [[ $2 == *[BC] || $2 == --force-c* ]] && [[ $refs == *$'\n'"refs/heads/$1 "$'\n'* ]]; }
}
is_branch() { git -C "$spot" show-ref --verify --quiet "refs/heads/$1" 2>/dev/null; }

# Is what `look` found a protected branch with a commit? The first commit of a brand-new repo has nowhere else to go.
off_limits() { [[ $branch =~ ^($protected)$ ]] && { [[ $tree == clone* ]] || git -C "$spot" rev-parse -q --verify HEAD >/dev/null 2>&1; }; }

prints_n='^(\$\(|`).*(echo|printf)[^)`;|&]*'"${ends_in_n}[)\`;|&}]"
# A word in quotes that is a substitution which prints a flag that skips hooks: git gets it as an option where it reads one.
prints_flag='^(\$\(|`).*(echo|printf)[^)`]*[[:space:]"'"'"']--no-ve?r?i?f?y?([^[:alnum:]-]|$)'
judge_commit() { # judge_commit <subcommand> <words>
  local sub=$1
  shift
  local valued=mFCctSu next=mFCct   # commit's short flags that take a value, and those that take the next word for it
  [[ $sub != am ]] || valued=CpS next=Cp   # am's -c and -m take none
  if [[ $sub == commit || $sub == am ]]; then
    while (( $# )); do
      case $1 in
        --) break ;;
        --no-v | --no-ve | --no-ver | --no-veri*) deny "$skipped_hooks" ;;
        # am has none of these: its --message is --message-id, which takes no value.
        --message | --file | --author | --date | --template | --reuse-message | --reedit-message | --fixup | --squash | --trailer | --cleanup | --pathspec-from-file) [[ $sub == am ]] || shift ;;
        --*) ;;
        # In joined short options, a flag of $valued takes the rest of the word as its value, so an n after it is
        # no option. One of $next takes the next word when nothing is left of this one.
        -*)
          [[ $1 =~ ^-[^${valued}[:space:]]*n ]] && deny "$skipped_hooks"
          [[ $1 =~ ^-[^${valued}[:space:]]*[${next}]$ ]] && shift ;;
        [\$\`]*) [[ ! $1 =~ $prints_flag ]] && { letters "$1"; (( long > 2000 )) || [[ ! $1 =~ $prints_n ]]; } || deny "$skipped_hooks" ;;
      esac
      (( $# )) && shift
    done
  fi
  if off_limits; then
    deny "Commit on your own branch, not on $branch: <type>/<description> when the user is directing you, agent/<type>/<description> in a worktree when you're autonomous. See 'Agent PR workflow' in ~/agent-forge/global/AGENTS.md.$not_counted$dash$cd_note$absent"
  fi
}

# For the commands that write commits to branches which they name or read: judge_rewrite <replay|history|fast-import> <words>.
judge_rewrite() {
  local word each reason="This may write commits to main, master or dev. Commit on your own branch instead, with git commit, rebase or cherry-pick."
  [[ $1 != fast-import || -z $tree ]] || deny "$reason"   # it reads the branches from its input
  no_flags '--onto --update-refs --empty' "${@:2}"
  if [[ $1 == history && -n ${given[1]:-} ]]; then   # it rewrites every branch that holds the commit
    word=${given[1]/#@/HEAD} word=${word/#HEAD/$branch}
    git -C "$spot" rev-parse -q --verify "$word^{commit}" >/dev/null 2>&1 || deny "$reason"
    for each in main master dev; do ! git -C "$spot" merge-base --is-ancestor "$word" "refs/heads/$each" 2>/dev/null || deny "$reason"; done
  fi
  for word in "${@:2}"; do
    [[ $1 != replay || ! $word =~ ^--(al|b|c|gl) ]] || deny "$reason"   # --contained and --branches take every branch in the range
    [[ $word != --?*=* || $word == --o* ]] || given+=("${word#*=}")   # --advance=main
  done
  for word in "${given[@]}"; do   # of a range, the branch at its end
    word=${word##*..} word=${word%%[~^]*} word=${word#refs/}
    [[ -n $word && $word != HEAD && $word != @ ]] || word=$branch
    [[ ! ${word#heads/} =~ ^($protected)$ ]] || deny "$reason"
  done
}

is_remote() { [[ $1 == origin ]] || { ask; git -C "$spot" config --get "remote.$1.url" >/dev/null 2>&1; }; }
every_branch="This pushes every branch, main and dev too. Name your own branch: git push -u origin <branch>."
by_setting="Git's settings say where this push goes: to main, master or dev, or the guard can't tell. Name the branch on both sides: git push origin <branch>:<branch>."
# judge_targets <remote> [branch]...: a push that doesn't say where a branch goes leaves that to git's settings. A `-c` of the push
# itself counts before all others. What else the command has set by now, here or elsewhere, is one more value that may hold beside
# the one of the repo, so it makes no push pass that is refused without it. The branches are those that the push names without a
# target (`git push origin x`). There are none when it names nothing to push, and one in a variable may be none.
settings_of='' repo_settings=()
judge_targets() {
  local remote=$1 each name value ways=() from to part all=()
  shift
  [[ $* != *[\$\`]* ]] || set --
  if [[ $settings_of != "$spot" ]]; then   # no question more than `look` counts already
    settings_of=$spot repo_settings=()
    while IFS= read -r each; do repo_settings+=("$each"); done < <(git -C "$spot" config --get-regexp '^(push\.default|remote\..*\.(push|mirror))$' 2>/dev/null)
  fi
  for each in "${repo_settings[@]}"; do
    name=${each%% *} value=${each#"$name"}
    [[ $name == push.default || -z $remote || $remote == *[\$\`]* || $name == "remote.$remote".* ]] && all+=("${name##*.}=${value# }")
    [[ $name != push.default || " ${settings[*]} " == *' any= '* ]] || ways=()   # git takes the last one
    [[ $name != push.default ]] || ways+=("${value# }")
  done
  for each in "${settings[@]}"; do [[ $each != default=* ]] || ways+=("${each#*=}"); done
  for each in "${own_settings[@]}"; do [[ $each != default=* ]] || ways=("${each#*=}"); done
  for each in "${all[@]}" "${settings[@]}" "${own_settings[@]}"; do
    value=${each#*=}
    [[ $each != include=* && $value != *[\$\`]* ]] || deny "$by_setting"
    case $each in
      mirror=*) (( $# )) || [[ $value =~ ^(false|no|off|0)$ ]] || deny "$every_branch" ;;
      push=?*)
        (( $# )) || judge_push setting origin "$value"
        from=${value%:*} from=${from#+}
        for name; do   # git looks for a branch without a target in the setting
          name=${name#refs/} to=${value##*:} name=refs/heads/${name#heads/}
          # shellcheck disable=SC2053 # a refspec can be a pattern
          [[ $value == *:* && $name == $from ]] || continue
          part=${name#"${from%%\**}"} part=${part%"${from#*\*}"} to=${to/\*/$part}
          [[ ! $to =~ ^(refs/heads/|heads/)?($protected)$ ]] || deny "$by_setting"
        done ;;
    esac
  done
  for each in "${ways[@]}"; do case $each in
    matching) (( $# )) || deny "$every_branch" ;;
    upstream | tracking)   # the command may set the upstream too, so it is refused when it names a protected branch
      # /dev/null and the other files that a command writes to name none. `origin/HEAD` leads to the default branch.
      ! sed -E 's#(^|[^[:alnum:]_./~-])/dev/(null|stdout|stderr|tty|fd/[0-9]+)#\1#g' <<<"$cmd" | grep -Eq "(^|[^[:alnum:]_-])($protected)([^[:alnum:]_-]|$)|(^|[^[:alnum:]_./-])((refs/)?remotes/)?[[:alnum:]_-]+/HEAD([^[:alnum:]_/-]|$)" ||
        deny "$by_setting"
      # The checkout in front of a plain push may fail, and a new branch may take over the upstream of the one before it.
      [[ $# != 0 && $cmd != *inherit* ]] || set -- "${@:-$branch}" "$on_disk"
      for name; do
        name=${name#refs/}
        ask; value=$(git -C "$spot" config "branch.${name#heads/}.merge" 2>/dev/null)
        [[ ! $value =~ ^refs/heads/($protected)$ ]] || deny "$by_setting"
      done ;;
  esac; done
}
unseen_push="This pushes what its input names, so the guard can't tell the branch. Name your own branch: git push -u origin <branch>."
# In a refspec, the last colon stands in front of the target: `${SHA:?}:main`.
judge_push() { # judge_push <push|send-pack|http-push|subtree|setting> <words>
  local sub=$1
  shift
  local names=0 name each first='' current=0 deletes=0 untold=() to_re="^\+?(.*:)?(refs/heads/|heads/)?($protected)$" said="$*"
  while (( $# )); do
    case $1 in
      --al | --all | --b* | --m* | : | +:) deny "$every_branch" ;;   # git takes a long flag cut short
      --std*) deny "$unseen_push" ;;
      --no-v | --no-ve | --no-ver | --no-veri*) deny "$skipped_hooks" ;;
      -d | --delete) deletes=1 ;;
      --*=*) ;;
      --pu* | --rece* | --recu* | --e | --ex | --exe | --exec | --rem* | --rep | --repo) shift ;;
      -* | '') [[ ! $1 =~ ^-[^o-]*o$ ]] || shift ;;   # what follows an -o in the same word is its value
      *)
        name=$1
        [[ ! $name =~ $prints_flag ]] || deny "$skipped_hooks"
        if (( cautious )); then known "$name"; name=$filled; fi
        for each in ${protected//|/ }; do
          # shellcheck disable=SC2053 # a refspec such as refs/heads/* is a pattern
          [[ $name != *\** || refs/heads/$each != ${name##*[:+]} ]] || deny "$every_branch"
        done
        if [[ $name =~ $to_re ]]; then
          deny "Claude pushes only its own branches. Changes reach ${BASH_REMATCH[3]} through a PR: gh pr create --base dev."
        fi
        # The first name is the remote. HEAD, or a name only a run would tell, can be the current branch. A variable
        # before the name of a remote (`git push $FLAGS origin`) may be empty.
        names=$((names + 1))
        if (( names == 1 )); then first=$name
        else
          name=${name#+}
          if [[ $name =~ ^(HEAD|@)$|.:(refs/heads/)?[\$\`] || ( $name == [\$\`]* && ( $cut == 1 || ! $name =~ :[^\$\`:\(\)\{\}]+$ ) ) ]]; then current=1; fi
          each=$name   # without a colon that stands inside of a `${B:?}`
          while letters "$each"; (( long <= 2000 )) && [[ $each =~ \$\{[^{}]*\}|\$\([^()]*\) ]]; do each=${each/"${BASH_REMATCH[0]}"/_}; done
          [[ $each == *:* || $name =~ ^(HEAD|@)$ ]] || untold+=("$name")
          [[ $names != 2 || $first != [\$\`]* ]] || ! is_remote "$name" || names=1 first='' untold=()
        fi ;;
    esac
    (( $# )) && shift
  done
  # What `echo` or `printf` prints in a substitution without quotes are words of the push too: `$(true && echo main)`.
  # The reader cuts such a substitution apart where a `case` pattern ends in it, so all words are read as one text. The
  # substitution has to be the branch's whole name: `sync-$(... echo main)` and `$(echo dev)-tools` are other branches.
  local end=$'[:space:]\036' printed_to
  printed_to="(^|[$end:+])[\"']*(refs/heads/|heads/)?[\"']*(\\\$\(|\`).*(echo|printf)([$end]+[^$end();|&<>\`]+)*[$end]+[\"']?\+?([^$end]*:)?(refs/heads/|heads/)?($protected)[\"']?([$end;|&]|[)\`]([^A-Za-z0-9_./-]|$)|\\\\n|$)"
  if letters "$said"; (( long <= 2000 )) && [[ $said =~ $printed_to ]]; then
    deny "Claude pushes only its own branches. Changes reach ${BASH_REMATCH[8]} through a PR: gh pr create --base dev."
  fi
  # Without a branch, send-pack and http-push take each one that both sides have.
  [[ $sub != *-p* || $said =~ ^-(h|-help)$ ]] || (( names > 1 )) || deny "$every_branch"
  if [[ $sub == push ]] && (( ! deletes && (names < 2 || ${#untold[@]}) )); then judge_targets "$first" "${untold[@]}"; fi
  if [[ $branch =~ ^($protected)$ ]] && (( names < 2 || (current && ! deletes) )); then
    deny "This would push $branch. Push your own branch instead.$not_counted$dash$cd_note$absent"
  fi
}

# The addresses that Claude writes to, below a repo and outside of one. A call that writes to any other is refused: that is a
# setting, a merge, a push by another road, or something GitHub adds later. A part that only a run would tell is a `*`
# here. curl makes several addresses out of a [1-3] and a {a,b}, so a name with one is on no list, and only an id may have a [1-3].
# gh puts the branch it is on in the place of a `:branch`, so no branch here may hold a colon.
# Creating a deployment and updating a PR's branch aren't on it: GitHub then merges the default branch or the base into the
# branch that is named, and the guard can't see whether that one is main or dev.
id='[^{}/]+'
repo_writes="(issues|pulls)(/$id|/comments/$id)?|issues/$id/(comments|assignees|lock|sub_issues?|sub_issues/priority|labels)"
repo_writes+="|pulls/$id/(comments(/$id/replies)?|reviews(/$id(/(comments|events))?)?|requested_reviewers)"
repo_writes+="|labels(/$id)?|milestones(/$id)?|comments/$id|commits/$id/comments|releases(/$id(/assets)?|/assets/$id)?|dispatches|forks|subscription"
repo_writes+="|check-runs(/$id(/rerequest)?)?|check-suites/$id/rerequest|statuses/$id|deployments/$id(/statuses)?"
repo_writes+="|actions/((runs|jobs)/$id/(rerun|rerun-failed-jobs|cancel|force-cancel)|workflows/$id/dispatches|caches(/$id)?|variables(/$id)?)"
repo_writes+="|git/(blobs|trees|commits|refs(/heads/[^][{}:]+)?)|contents/[^][{}]+"
other_writes="repos|markdown(/raw)?|gists(/.+)?|search/.+|user/starred/.+"
# How an address starts.
first_part='(admin|hub|app-manifests|authorizations|reactions|repos|repositories|orgs|organizations|users?|gists|graphql|enterprises?|teams|projects|apps?|applications|installation|notifications|markdown|credentials|scim)'
roots="^([A-Za-z]+:/+[^/]+)?/*(api/v3/+)?$first_part(/|\$)"
mutations='(un)?resolveReviewThread|addPullRequestReview(Thread(Reply)?|Comment)?|submitPullRequestReview|updatePullRequestReview(Comment)?'
mutations+='|addComment|updateIssueComment|markPullRequestReadyForReview|convertPullRequestToDraft'
writes_reason="Through GitHub's API Claude writes comments, reviews, threads, issues, a PR's own fields, labels, check runs, statuses, releases and gists, starts and stops runs, and changes its own branches. This call isn't on that list. For an issue or a PR use 'gh issue', 'gh pr' or the REST address in place of a mutation. Settings, merges, main and dev, the 'approved' label and taking 'needs-review' away are the user's: give the user the command. When the command only mentions this, put the text in a file with the Write tool."
update_reason="This merges the base of a PR into its branch on GitHub, and the guard can't see whether that branch is main or dev. For your own branch, run 'git fetch origin' and 'git rebase origin/<base>', and push it. When the command only mentions this, put the text in a file with the Write tool."
unread_reason="The guard can't read what this call writes to GitHub: a part of its address, its method, the branch, the labels or the query stands in a variable, a file or another command. Write that part out in the command. When the command only mentions this, put the text in a file with the Write tool."
# What only a run would tell: a substitution, a variable, or the placeholder of xargs.
only_run='`[^`]*`|\$\{[^{}]*\}|\$[A-Za-z0-9_]+|\$[@*#?!$-]|\{\}'
# read_address <word>: puts in address the word up to a `?` or a `#`, with a `*` for each part that only a run would tell,
# and with each %xx worked out.
read_address() {
  local count=0 star='*' rest depth
  known "$1"; address=${filled//\\/}
  while letters "$address"; (( ++count < 40 && long <= 2000 )) && [[ $address == *'$('* ]]; do   # up to the bracket that closes it
    rest=${address#*'$('} depth=1
    while (( depth )) && [[ $rest =~ ^[^()]*[()] ]]; do
      [[ $BASH_REMATCH == *'(' ]] && depth=$((depth + 1)) || depth=$((depth - 1))
      rest=${rest:${#BASH_REMATCH}}
    done
    (( ! depth )) || rest=/too/long
    address=${address%%'$('*}$star$rest
  done
  while letters "$address"; (( ++count < 80 && long <= 2000 )) && [[ $address =~ $only_run ]]; do address=${address/"${BASH_REMATCH[0]}"/$star}; done
  letters "$address"; (( long <= 2000 )) || address='too/long'   # on no list
  address=${address%%[?#]*}
  [[ ! $address =~ ^([A-Za-z]+:/+)[^/]*@(.*)$ ]] || address=${BASH_REMATCH[1]}${BASH_REMATCH[2]}   # a name and a token in front of the host
  [[ ! $address =~ ^([A-Za-z]+:/+[^/*]+)(\*.*)$ ]] || address=${BASH_REMATCH[1]}/${BASH_REMATCH[2]}   # a path in a variable right behind the host
  [[ ! $address =~ %[0-9A-Fa-f][0-9A-Fa-f] ]] || printf -v address %b "${address//%/\\x}"
}
# read_fields: puts the fields of a call in fields, those of gh as they are, and those of a body of JSON as `labels.0=bug`. text
# has them all, each behind a \035. A body that jq can't read stays one field, as it is.
read_fields() {
  local each query=1
  text=''
  for each in "${addresses[@]}"; do [[ $each =~ ^([A-Za-z]+:/+)?([^/]*/+)?(api/+)?[Gg][Rr][Aa][Pp][Hh][Qq][Ll]/*([?#].*)?$ ]] || query=0; done
  for each in ${said[@]+"${said[@]}"}; do
    # In a query, a substitution that ends is one word, but for one that holds a mutation. One in single quotes is none: its `$` is
    # a \033 here.
    [[ $each != *'$('* || $query == 0 ]] || each=$(LC_ALL=C awk '
      BEGIN { RS = "\001" }
      {
        n = split($0, c, "")
        for (i = 1; i <= n; i++) {
          if (!stuck && c[i] == "$" && c[i + 1] == "(") {
            depth = 1; text = ""; for (k = i + 2; k <= n && depth; k++) { depth += (c[k] == "(") - (c[k] == ")"); text = text c[k] }
            if (depth) stuck = 1; else if (text !~ /mutation.*[{]/) { printf "$_ "; i = k - 1; continue }
          }
          printf "%s", c[i]
        }
      }' <<<"$each")
    [[ $each != *[$'\033\035\036']* ]] || each=$(tr '\033\035\036' '$ \n' <<<"$each")
    if [[ $each =~ ^[[:space:]]*[][{] ]]; then
      text+=$(HOME=/dev/null command jq -r 'def plain: tostring | split("\u001d") | join(" ");
        [paths((type != "object" and type != "array") or length == 0) as $p | "\u001d" + ($p | map(tostring) | join(".") | plain) + "=" + (getpath($p) | plain)] | add // ""' <<<"$each" 2>/dev/null) &&
        continue
      unread=1
    fi
    text+=$'\035'$each
  done
  IFS=$'\035' read -r -d '' -a fields <<<"${text#$'\035'}"
  (( ! ${#fields[@]} )) || fields[${#fields[@]}-1]=${fields[${#fields[@]}-1]%$'\n'}   # the one that <<< adds
}
# judge_writes <method>: a call that writes to `addresses`, with the fields or the bodies in `said`. unread is 1 when it has
# one that can't be read. A method that only a run would tell may be any, so it counts as one that replaces or removes.
replaces='^(PUT|PATCH|DELETE)$|[$`{]'
may_lead() { # may_lead <address> <words>: as may_hold, but the name of the repo may be one of the words
  local address=$1 anywhere=$anywhere
  if [[ $1 == *'${(element)'* && $1 =~ (^|/)repos(/[A-Za-z0-9_.-]+){2}/ ]]; then
    anywhere=${anywhere//"${BASH_REMATCH[0]}"/ } address=${address/"${BASH_REMATCH[0]}"/ }
  fi
  may_hold "$address" "$2"
}
judge_writes() {
  local method=$1 each address repo rest text allowed fields=() below host='^([A-Za-z]+:/+[^/]+|[^/]*[.][^/]*)/+([^/].*)$' unnamed='^\*[^/]*/+((repos|repositories|(api/)?graphql|gists|user|users|orgs)(/.*)?)$'
  local elsewhere=$'(^|\035)[0-9.]*query=[[:space:]]*[@$`]' behind_two='^(repositories/[^/]+|repos/[^/]+/[^/]+)/(.+)$' behind_one='^(repos/)?\*[^/]*/(.+)$' beside='(^| )(head=|[$`])'
  read_fields
  for each in "${addresses[@]}"; do
    ! may_lead "$each" 'autolinks|merges?|merge-upstream|hooks|keys|rulesets|protection|reactions|environments|pages|transfer|rename|update-branch' || deny "$flagged_text"
    known "$each"; [[ ! $filled =~ ^https?://(localhost|127\.0\.0\.1|\[[0-9a-f:]+\])(:([0-9]+|[\$\`][^/@]*))?(/|$) ]] || continue   # a test's own server
    read_address "$each"
    [[ ! $address =~ $host ]] || address=${BASH_REMATCH[2]}
    while [[ $address == *//* ]]; do address=${address//\/\//\/}; done   # GitHub reads two slashes as one
    address=${address#/} address=${address#api/v3/} address=${address%/}
    [[ ! $address =~ $unnamed ]] || address=${BASH_REMATCH[1]}
    [[ /$address/ != */../* && /$address/ != */./* ]] || deny "$writes_reason"
    if [[ $address =~ ^(api/)?graphql$ && ! $method =~ $replaces ]]; then   # it reads a POST: behind `$X`, another method means a repo
      harmless_query || { [[ $? == 2 ]] && deny "$writes_reason"; deny "$unread_reason"; }
      [[ $unread == 0 && ! $text =~ $elsewhere ]] || harmless_texts || deny "$writes_reason"
      continue
    fi
    # A field `base` opens a PR, or changes one, also where the repo in the address can't be read. Where nothing of the address can,
    # it needs a head beside it.
    repo=''; [[ ! $address =~ ^repos/([^/*{:]+/[^/*{:]+)/ ]] || repo=${BASH_REMATCH[1]}
    for each in ${fields[@]+"${fields[@]}"}; do
      [[ $each != base=?* || ( $address == '*' && ! ${fields[*]} =~ $beside ) ]] || judge_base "${each#*=}" "$repo"
    done
    # Nothing of it can be read, as behind xargs. A call that replaces or removes something there is refused.
    if [[ $address == '*' ]]; then [[ ! $method =~ $replaces ]] || deny "$unread_reason"; continue; fi
    [[ ! $address =~ ^($other_writes)$ ]] || continue
    allowed=0 below=()   # `repos/$REPO` may hold both names of a repo or one, so the rest stands behind one part or behind two
    [[ ! $address =~ $behind_two ]] || below+=("${BASH_REMATCH[2]}")
    [[ ! $address =~ $behind_one ]] || below+=("${BASH_REMATCH[2]}")
    shopt -s nocasematch   # to GitHub, `Approved` is `approved`
    for rest in ${below[@]+"${below[@]}"}; do ! own_address || allowed=1; done
    shopt -u nocasematch
    [[ ! $address =~ /pulls/$id/update-branch$ ]] || deny "$update_reason"
    (( allowed )) || { ! may_be_own || deny "$unread_reason"; deny "$writes_reason"; }
  done
}
# Whether the call that judge_writes refuses may be one of Claude's: only a part of it that can't be read stands in the way.
may_be_own() {
  local users=$'(^|[^[:alnum:]_-])approved([^[:alnum:]_-]|$)|=(refs/)?(heads/)?(main|master|dev)(\035|$)'
  [[ ${rest:-} == *'*'* ]] ||
    [[ ${rest:-} =~ ^($repo_writes)$ && ( $unread == 1 || $text == *[\$\`]* || $text == *'{}'* ) && ! $text =~ $users ]]
}
# Whether a branch is Claude's own, or can only be: no variable or substitution in it may make it main, master or dev.
own_branch() {
  local address name
  read_address "$1"; address=${address#refs/} address=${address#heads/}
  # shellcheck disable=SC2053 # a `*` in the address stands for anything
  for name in main master dev; do [[ $name != $address ]] || return 1; done
}
# Whether Claude may write to rest, an address below a repo, with the method, the fields and the unread of judge_writes.
own_address() {
  local approved='(^|[^[:alnum:]_-])approved([^[:alnum:]_-]|$)' each own=0
  [[ $rest != '*' || $method =~ $replaces ]] || return 0   # as for a whole address, above
  [[ $rest =~ ^($repo_writes)$ ]] || return
  case $rest in
    # A write to labels may add `approved`, and one that replaces, renames or removes some may take `needs-review` away.
    issues/*/labels) [[ $unread == 0 && $method =~ ^(POST|PATCH)$ && ! $text =~ $approved|[\$\`]|\{\} ]] ;;
    labels | labels/*) [[ $unread == 0 && $method =~ ^(POST|PATCH)$ && ! $text =~ $approved && ! $rest =~ ^labels/(approved|needs-review|.*[*[].*)$ ]] ;;
    issues) for each in ${fields[@]+"${fields[@]}"}; do [[ ! $each =~ ^([[:space:]]*[\{\[].*)?labels || ! $each =~ $approved ]] || return; done ;;
    issues/*/*) ;;
    issues/*) [[ $unread == 0 && ! $text =~ (^|$'\035')labels ]] ;;
    git/refs/heads/*) own_branch "${rest#git/refs/heads/}" ;;
    git/refs) [[ $unread == 0 ]] && for each in ${fields[@]+"${fields[@]}"}; do [[ $each != ref=* ]] || own_branch "${each#*=}" || return; done ;;
    contents/*)   # without a branch, it commits on the default one
      for each in ${fields[@]+"${fields[@]}"}; do [[ $each != branch=* ]] || { own=1; [[ ! $each =~ =(null|\[\])?$ ]] && own_branch "${each#*=}" || return; }; done
      [[ $unread == 0 && $own == 1 ]] ;;
    actions/variables*)
      for each in ${fields[@]+"${fields[@]}"}; do [[ ! $each =~ ^name=.*([\$\`]|\{\}) ]] || return; done
      [[ $unread == 0 && $rest != *[*[]* ]] && ! grep -Eqi -- "$gate_var" <<<"$rest $text" ;;
  esac
}
# Whether each mutation in the GraphQL that the fields hold is one of $mutations. A script may send one query many times with
# other values, so last_query and last_answer keep the last one and what came of it.
last_query='' last_answer=0
harmless_query() {
  local each found=''
  for each in ${fields[@]+"${fields[@]}"}; do
    [[ $each =~ ^[A-Za-z0-9_.-]+(\[[^]]*\])*= && ! $each =~ ^[0-9.]*query= ]] || found+=$'\035'$each
  done
  [[ -n $found && $found == "$last_query" ]] || { read_query; last_answer=$? last_query=$found; }
  return "$last_answer"
}
# The same for one that wasn't asked before. All of GitHub's mutations take one argument, `input`.
read_query() {
  local each query='' name names inputs raw printed='(\$\(|`).*mutation.*[{]' head='(^|[^[:alnum:]_])(mutation|query|subscription)( +[[:alnum:]_]+)? *\( *\$'
  for each in ${fields[@]+"${fields[@]}"}; do
    raw=0
    if [[ $each =~ ^[0-9.]*query= ]]; then each=${each#*query=}; [[ ! $each =~ $printed ]] || raw=1
    elif [[ $each =~ ^[A-Za-z0-9_.-]+(\[[^]]*\])*= ]]; then continue
    else raw=1; fi   # a body that jq can't read, or a query that a substitution prints: each string in it may hold one
    [[ $each == @* || ( $each =~ ^\`[^\`]*\`$ && ! $each =~ $printed ) || ( $each != *utation* && ( $raw == 0 || $each != *\\u00* ) ) ]] || query+=$(LC_ALL=C awk -v raw="$raw" '
      # Prints a query without its strings and its comments. In a string of three quotes, a backslash only stands for itself, but
      # in front of three. Where one ends is not clear when it has four at the end, or none.
      function strip(t,   c, i, n) {
        gsub(/[$][{][A-Za-z0-9_]+[}]/, "$_ ", t)
        n = split(t, c, "")
        for (i = 1; i <= n; i++) {
          if (c[i] == "#") while (i < n && c[i + 1] !~ /[\n\r]/) i++
          else if (c[i] c[i + 1] c[i + 2] == "\"\"\"") {
            for (i += 3; i <= n && c[i] c[i + 1] c[i + 2] != "\"\"\""; i++) if (c[i] c[i + 1] c[i + 2] c[i + 3] == "\\\"\"\"") i += 3
            if (i > n || c[i + 3] == "\"") exit 3
            i += 2
          }
          else if (c[i] == "\"") { for (i++; i <= n && c[i] !~ /["\n\r]/; i++) if (c[i] == "\\") i++ }
          else printf "%s", c[i] ~ /[!-+.-~-]/ ? c[i] : " "
        }
        printf " "
      }
      BEGIN { RS = "\001" }
      !raw { strip($0); next }
      {
        # The text between two quotes, inside a string of the JSON or not: a quote in a comment could turn that around.
        n = split($0, c, "")
        for (i = 1; i <= n; i++) {
          if (c[i] == "\"") { strip(t); t = "" }
          else if (c[i] == "\\") { i++; if (c[i] c[i + 1] c[i + 2] == "u00") exit 3; t = t (c[i] ~ /[nrt]/ ? "\n" : c[i]) }
          else t = t c[i]
        }
        strip(t)
      }' <<<"$each") || return 1
  done
  [[ $query =~ (^|[^[:alnum:]_\$])mutation([^[:alnum:]_]|$) ]] || return 0
  # A variable of the shell in place of a field, or of `input`: only the head of a query names variables behind a bracket.
  [[ ! $query =~ [\{\}\)]\ *\$ && ! $(sed -E "s/$head//g" <<<"$query") =~ \(\ *\$ ]] || return 1
  names=$(grep -oE '[^] {}:()[]* *\( *input *:' <<<"$query") || return 1
  inputs=$(grep -oE '(^|[^[:alnum:]_$])input *:' <<<"$query")
  [[ $(grep -c '' <<<"$names") -eq $(grep -c '' <<<"$inputs") ]] || return 1   # one that belongs to no name was read wrongly
  while IFS= read -r name; do [[ $name =~ ^($mutations)\ *\( ]] || return 2; done <<<"$names"
}
texts_ok=''   # what harmless_texts gave, since many calls may ask
# The same for the text of the whole command: a query on stdin, in a file or in a variable may come from there.
harmless_texts() {
  [[ $cmd == *utation* ]] || return 0
  [[ -n $texts_ok ]] || {
    # Once as it is, and once without what may be a comment of the query.
    ! LC_ALL=C awk 'BEGIN { RS = "\001" } {
      gsub(/\\+[nrt]/, "\n"); all = $0; gsub(/#[^\n]*/, ""); $0 = all " ; " $0
      gsub(/[^!-+.-~-]/, " "); print
    }' <<<"$cmd" | grep -oE '[[:alnum:]_}]+ *\( *input *:' | grep -qvE "^($mutations) *\("; texts_ok=$?; }
  return "$texts_ok"
}

# What makes a call a write, for an element of an array that may be a flag, a method or an address.
sends='mutation|approved|(-i*x=?)?(post|put|patch|delete)|--(method|request|input|json|upload-file|(raw-)?field|form|data)[a-z-]*|-[a-z]*[fdt][^[:alnum:]]*[a-z_]+(\[[^]]*\])?=.*'
# judge_api <the words after gh, as read_commands prints them>: a `gh api` call that writes, and `gh run delete`.
judge_api() {
  local from_file='^(labels|name|new_name|branch|ref)(\[[^=]*)?=(@|.*[{:]branch)'   # or the branch that gh is on
  local whole="^$loose(-i*[fF]=?|--(raw-)?field=)?query=.*mutation.*[{]"
  local method='' body=0 path=0 marks=0 runs=0 no_runs=0 unknown=0 flags=0 api=0 word letter given=() all=("$@")
  local addresses=() said=() unread=0
  set --   # as in start_loop
  for word in "${all[@]}"; do
    fill "$word"
    # A variable without quotes may hold flags, and so may "$@" and an array. Any other word in quotes is one word.
    [[ $filled != "$loose"[\$\`]* && $filled != \$@* && $filled != \$\{*@* ]] || flags=1
    # Nor does a shell cut a mutation at the blanks that it has in quotes: `-f query='mutation { ... "'$T'" ... }'`.
    if (( cautious )) || [[ $word =~ $whole ]]; then given+=("${filled#"$loose"}"); else cut_word "$filled"; fi
  done
  set -- "${given[@]}"
  while (( $# )); do
    case $1 in
      --method) method=${2:-}; shift ;;
      --method=*) method=${1#*=} ;;
      --field | --raw-field) body=1 said+=("${2:-}"); [[ $1 == --raw-field || ! ${2:-} =~ $from_file ]] || unread=1; shift ;;
      --field=* | --raw-field=*) body=1 said+=("${1#*=}"); [[ $1 == --raw* || ! ${1#*=} =~ $from_file ]] || unread=1 ;;
      --input) body=1 unread=1; shift ;;
      --input=*) body=1 unread=1 ;;
      --jq | --header | --template | --cache | --hostname | --preview | --repo) shift ;;
      --*) ;;
      -*)
        # -i takes no value. The others take the rest of the word, or the next one.
        if [[ $1 =~ ^-i*([XfFqHtpR])(.*)$ ]]; then
          letter=${BASH_REMATCH[1]} word=${BASH_REMATCH[2]:-${2:-}}
          [[ -n ${BASH_REMATCH[2]} ]] || shift
          case $letter in
            X) method=${word#=} ;;
            [fF]) body=1 said+=("${word#=}"); [[ $letter == f || ! ${word#=} =~ $from_file ]] || unread=1 ;;
          esac
        elif [[ $1 == *[\$\`]* ]]; then unknown=1 flags=1; fi ;;
      '') ;;
      *)
        if (( ! api )); then case $1 in api) api=1 ;; run) api=2 ;; [\$\`]*) ;; *) return 0 ;; esac   # a variable may hold flags
        elif (( api == 2 )); then
          [[ $1 != delete ]] || deny "$runs_reason"
          no_element "$1" delete
          [[ $1 == *[\$\`]* ]] || return 0
        else
          path=1 addresses+=("$1")
          [[ ! $1 =~ $any_run && ( ! $1 =~ $run_logs || $1 =~ $named_logs ) ]] || runs=1
          [[ ! $1 =~ $no_run ]] || no_runs=1
          if is_reactions "$1"; then marks=1
          elif [[ ( $1 == *[\$\`]* || $1 != *[[:alnum:]]* ) && ! $1 =~ $no_reaction && ! $1 =~ $known_end ]]; then unknown=1; fi
        fi ;;
    esac
    (( $# )) && shift
  done
  (( api == 1 )) || return 0
  for word in "${given[@]}"; do [[ $word != '${(element)'* ]] || { no_element "$word" "$sends"; [[ $word != *\} ]] || ! may_be "$word" '-i*f' || body=1; }; done
  method=$(tr '[:lower:]' '[:upper:]' <<<"$method")
  if (( marks )) && [[ $method =~ ^(POST|PUT|PATCH|DELETE)$ || ( -z $method && $body == 1 ) ]]; then deny "$reactions_reason"; fi
  [[ $runs == 0 || $method != DELETE ]] || deny "$runs_reason"
  # A method or a path that only a run would tell, or no path at all, as before the words of an xargs: then the whole
  # command says whether this may be a write. The second reading leaves the variables of loops unknown.
  (( ! cautious )) || return 0
  if [[ -n $method || $body == 1 ]] && [[ ! $method =~ ^(GET|HEAD)$ ]]; then
    for word in ${said[@]+"${said[@]}"}; do [[ ${word%%=*} != *[\$\`]* ]] || unread=1; done   # the name of the field
    (( path )) || addresses=(\$)
    # gh takes one address. The rest of several are pieces of a text that a shell may cut at a variable, or may hold flags.
    if (( ${#addresses[@]} > 1 )); then
      given=("${addresses[@]}") addresses=()
      for word in "${given[@]}"; do [[ ! $word =~ $roots ]] || addresses+=("$word"); done
      (( ${#addresses[@]} )) || for word in "${given[@]}"; do [[ $word != [\$\`]* ]] || addresses+=("$word"); done
    fi
    judge_writes "${method:-POST}"
  fi
  (( from_array )) || {   # for the third reading, a method in an array may be another one when the shell skips what fills it
    (( unknown || ! path )) || [[ $method == *[\$\`]* ]] || return 0
    [[ -n $method ]] || (( body || flags || ! path )) || return 0   # a read. Without a path, xargs may add the method.
    [[ ! $method =~ ^(GET|PATCH|PUT)$ ]] || return 0   # only POST adds one, and only DELETE removes one
  }
  (( ! may_react )) || deny "$reactions_reason"
  [[ $may_delete == 0 || $no_runs == 1 || ( $method != DELETE && $method != *[\$\`]* ) ]] || deny "$runs_reason"
}

posts() { known "$1"; [[ $filled =~ ^([Gg][Ee][Tt]|[Pp][Oo][Ss][Tt])$ ]]; }   # posts <method>: no other method than GET or POST
# The long options of curl that take a value, but for those that judge_curl reads. One that is missing here has its value taken for an address.
curl_valued='^--(user|user-agent|header|output|output-dir|write-out|dump-header|cookie|cookie-jar|referer|range|proxy|proxy-user|proxy-header|noproxy|oauth2-bearer'
curl_valued+='|max-time|max-redirs|max-filesize|connect-timeout|connect-to|resolve|retry|retry-delay|retry-max-time|limit-rate|rate|interface|unix-socket'
curl_valued+='|cacert|capath|cert|cert-type|key|key-type|pass|pinnedpubkey|ciphers|tls-max|proto|netrc-file|etag-save|etag-compare|stderr|trace|trace-ascii|url-query|variable)$'
# add_body <text> [separator]: curl sends the texts of all its -d as one, with a & between them, and those of --json without.
add_body() {
  body=1; known "$1"
  [[ $filled != [@\$\`]* ]] || unread=1
  said=("${said[0]:+${said[0]}${2:-}}$filled")
}
# An /api/v3 counts too, but not with a literal path behind it that is none of GitHub's.
names_github='[Gg][Ii][Tt][Hh][Uu][Bb]|ghe\.com|/api/v3([^/]|$|/+([^/A-Za-z]|$|'$first_part'([^A-Za-z0-9_-]|$)))'
# judge_curl <words>: the calls that write to GitHub; curl reaches other services too. `--next` and `-:` start another call.
judge_curl() {
  local method='' reads=0 body=0 upload=0 other=0 unread=0 expands=0 target='' addresses=() said=() word letter value count
  (( ! elements )) || for word; do known "$word"; word=$filled; [[ $word != '${(element)'* || ! $typed =~ $names_github ]] || { no_element "$word" "$sends"; [[ $word != *\} ]] || ! may_be "$word" '-[a-z]*[dft]' || body=2; }; done
  while (( $# )); do
    [[ $1 != --[a-z]*=* ]] || set -- "${1%%=*}" "${1#*=}" "${@:2}"   # curl takes `--request=PUT` since 8.16
    word=$1
    [[ $word != --expand-* ]] || word=--${word#--expand-} expands=1   # it fills in curl's own variables
    [[ $word != --next ]] || word=-:
    case $word in
      --request) method=${2:-}; shift ;;
      --data*) add_body "${2:-}" '&'; shift ;;
      --json) add_body "${2:-}"; shift ;;
      --form | --form-string) body=1; shift ;;
      --upload-file) upload=1; shift ;;
      --config) other=1; shift ;;
      --request-target) target=${2:-}; shift ;;
      --get | --head) reads=1 ;;
      --no-get | --no-head) reads=0 ;;
      --*) if [[ $word =~ $curl_valued ]]; then shift; elif [[ $word == *[\$\`]* || --request == "$word"* ]]; then other=1; fi ;;
      -?*)
        # Joined short options, up to the first that takes a value: the rest of the word, or the next one.
        word=${word#-} count=0
        while (( ++count <= 50 )) || deny "$unread_reason"; [[ $word =~ ^[sSfLkginNjqRZOJaBlpvM0-9#]*(.)(.*)$ ]]; do
          letter=${BASH_REMATCH[1]} word=${BASH_REMATCH[2]}
          case $letter in
            G | I) reads=1 ;;
            :)   # some versions of curl skip one without an address in front, and what stands before it counts for the next call
              (( ! ${#addresses[@]} )) || { judge_transfer; method='' reads=0 body=0 upload=0 other=0 unread=0 target='' addresses=() said=() expands=0; } ;;
            [\$\`]) other=1; break ;;
            [AbcCdDeEFHKmoPQrtTuUwxXyYz])
              value=$word
              [[ -n $value ]] || { value=${2:-}; shift; }
              case $letter in X) method=$value ;; d) add_body "$value" '&' ;; F) body=1 ;; T) upload=1 ;; K) other=1 ;; esac
              break ;;
          esac
        done ;;
      *) addresses+=("$1") ;;
    esac
    (( $# )) && shift
  done
  judge_transfer
}
# judge_transfer: one call of a curl command, as judge_curl has read it.
judge_transfer() {
  local each short path=0 list=0 marks=0 runs=0 opens=0 guessed=0 address theirs=()
  local github='(github[^/]*|\$[^/]*|/api/v3)/'
  local repo_path="$github"'((repos|repositories|orgs)/.*/(rulesets|branches/.*/protection)|repos/(\$[^/?]+|[^/]+/[^/?]+)/?(\?|$))'
  # A list behind a repo that one word names, as in $flat. It counts as one only when no request can have another method
  # than GET or POST: not with a -T, a file of options, or a word that may hold some.
  local below="$github"'repos/\$[^/?]+/('"$lists"')/?(\?|$)'
  # A path below a repo that is written out, and not in a substitution in front: that one may be what names the repo.
  local named='^[^(`?]*/repos/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/[^?]'
  # The hosts of GitHub's API, and a repo behind an address in a variable. Other programs have an /api/v3 too, so behind a name that
  # isn't GitHub's the path has to start like one of GitHub's, or may do so once curl or the server has worked it out.
  # One with a { } or a [ ] in it or in front of it, which curl works out, counts as one of them, but for a list of whole
  # hosts and one that ends in a domain.
  local braces='^([a-z]+:/*)?[^/]*[{[]' others='^(\{(https?://[a-z0-9.:-]+,?)+\}|https?://[a-z0-9.,{}-]*\}(\.[a-z0-9-]+){2,}(:[0-9]+)?)(/|$)'
  local api='^([a-z]+:/+)?([^/@]*@)?(((api|uploads)\.github\.com\.?|api\.[^/]*\.ghe\.com|[^/]*(github|ghe\.com)[^/]*/api/v3)(:[0-9]+)?(/|$)|\*[^/]*/+(repos|repositories)/|[^/]*/api/v3/+('"$first_part"'(/|$)|[^/]*[*{[]|(.*/)?\.\.?(/|$)))'
  # On another host of GitHub's, GraphQL is the address that ends right there: `graphql` in the name of a repo or a file is none. A
  # variable alone counts as one when its name says both.
  local query='^([a-z]+:/+)?[^/]*/+(api/+)?graphql/*$' into_main='"base"[[:space:]]*:[[:space:]]*"(refs/heads/)?(main|master)"'
  [[ -z $method ]] || posts "$method" || other=1
  (( ! upload )) || other=1 unread=1
  known "$method"; method=$(tr '[:lower:]' '[:upper:]' <<<"$filled")
  if [[ -z $method ]]; then   # what -X says counts before the others
    if (( upload )); then method=PUT; elif (( reads )); then method=GET; elif (( body )); then method=POST guessed=$(( body == 2 )); else method=GET; fi   # 2: an element may be a -d
  fi
  [[ ! $method =~ ^(GET|HEAD)$ ]] || return 0
  for each in ${addresses[@]+"${addresses[@]}"}; do
    # Also with each substitution made one word: a path in it, as in `$(basename "$PWD")`, is no part of this one.
    short=$each
    while [[ $short == *repos/* ]] && letters "$short" && (( long <= 500 )) && [[ $short =~ \$\([^()]*\)|\`[^\`]*\` ]]; do short=${short/"${BASH_REMATCH[0]}"/\$_}; done
    known "$each"
    # An element that holds the host, where an address on GitHub stands elsewhere in the command.
    (( guessed )) || [[ $filled != *'${('* || ${filled%%'${('*} =~ [^:/]/ || ! $typed =~ $names_github ]] || deny "$flagged_text"
    [[ $each != [\$\`]* || ( $filled == */repos/* && $filled != -* ) ]] || other=1
    # The shortened word adds nothing when it is the filled one, when nothing was replaced and every variable is filled,
    # or when the filled one names the repo and goes on: `R=o/r; curl .../repos/$R/$KIND`.
    [[ $short != "$filled" && ( $short != "$each" || $filled == *[\$\`]* ) && ! $filled =~ $named ]] || short=''
    for short in "$filled" ${short:+"$short"}; do [[ ! $short =~ $repo_path ]] || if [[ $short =~ $below ]]; then list=1; else path=1; fi; done
    [[ $filled =~ $github(repos|repositories|orgs|teams)/ ]] && is_reactions "$filled" && marks=1
    [[ $filled =~ $github$runs_path ]] && runs=1
    (( ! cautious )) || continue
    read_address "$each"
    shopt -s nocasematch
    if [[ $address =~ $api || ( $address =~ $braces && ( ! $address =~ $others || $address =~ github|ghe\.com|/api/v3 ) ) ]]; then theirs+=("${target:-$each}")
    elif [[ "${each%%[?#]*} $address" == *github* ]] && [[ $address =~ $query || ( $address == '*' && $each == *graphql* ) ]]; then theirs+=("${target:-graphql}")
    elif [[ $each =~ ^\$\{?[a-z_]*github ]]; then theirs+=("${target:-$each}")
    # A variable may hold any address. A body with a head and the base main opens a PR.
    elif [[ $address == '*'* && ${said[*]-} == *'"head"'* && ${said[*]-} =~ $into_main ]]; then opens=1; fi
    shopt -u nocasematch
  done
  if [[ $method =~ ^POST$|$replaces ]]; then
    (( ! path && ! ( list && other ) )) || deny "$settings_reason"
    (( ! marks )) || deny "$reactions_reason"
    [[ $runs == 0 || $method != DELETE ]] || deny "$runs_reason"
  fi
  (( ! opens )) || judge_base main ''
  (( ${#theirs[@]} )) || return 0
  (( ! expands )) || deny "$unread_reason"
  local addresses=("${theirs[@]}")
  judge_writes "$method"
}

# judge_settings <words>: what `-c`, a clone's --config or `git config` sets, as key=value or as a key and its value. The
# hooks key is refused, also one that a substitution of several commands prints: what it prints is not read. One that says
# where a push goes is kept for judge_targets: in own_settings when it holds for one call of git alone, and else in settings.
settings=() own_settings=() for_call=0
hooks_key=$'(^|\n)([Cc][Oo][Rr][Ee]\\.[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]|[Hh][Oo][Oo][Kk]\\.(agent-forge-|.*\\.[Ee][Nn][Aa][Bb][Ll][Ee][Dd]))'
judge_settings() {
  local word key told=() alone=$(( $# == 1 )) printed='(\$\(|`).*(echo|printf)[^)`]*core\.hookspath'
  shopt -s nocasematch
  for word; do [[ ! $word =~ $printed ]] || deny "$skipped_hooks"; done
  no_element "$*" '(core\.)?hookspath.*|push\.default.*|(remote|alias)\..*'
  shopt -u nocasematch
  for word; do known "$word"; [[ ! $filled =~ $hooks_key ]] || deny "$skipped_hooks"; done
  while (( $# )); do
    known "$1"; key=''
    shopt -s nocasematch
    if [[ $filled =~ ^(push\.default|remote\..+\.(push|mirror)|include(if\..+)?\.path)(=(.*))?$ ]]; then
      case ${BASH_REMATCH[1]} in push.default) key=default ;; include*) key=include ;; *.push) key=push ;; *) key=mirror ;; esac
    fi
    shopt -u nocasematch
    if [[ -z $key ]]; then
      if [[ $filled =~ ^[A-Za-z][A-Za-z0-9-]*\.[^=]*= ]]; then hold_setting "${filled%%=*}" "${filled#*=}"
      elif [[ $filled =~ ^[A-Za-z][A-Za-z0-9-]*\.[^[:space:]]+$ ]] && (( $# > 1 )); then key=$filled; known "$2"; hold_setting "$key" "$filled"; fi
    elif [[ -n ${BASH_REMATCH[4]} ]]; then told+=("$key=${BASH_REMATCH[5]}")
    elif (( alone )); then told+=("$key=true")   # `-c <key>`
    elif (( $# > 1 )); then known "$2"; told+=("$key=$filled"); shift; fi
    shift
  done
  if (( for_call )); then own_settings+=("${told[@]}"); else settings+=("${told[@]}"); fi
}

# The variables that make a hook manager skip its hooks. skips_hooks is 1 for the command that has one in front of it, and 2 behind
# an `export`. exported_names holds the switches that are in the environment, each between blanks, and a * behind a `set -a`.
exported_names='' no_hooks='^(HUSKY[+]?=0|LEFTHOOK[+]?=(0|false)|SKIP_SIMPLE_GIT_HOOKS[+]?=1|OVERCOMMIT_DISABLED?[+]?=0*[^0]|(HUSKY_SKIP_HOOKS|LEFTHOOK_EXCLUDE|SKIP(_CHECKS|_HOOKS)?)[+]?=.)' skips_hooks=0 exported=0
turns_off() { [[ $1 =~ $no_hooks && ! $1 =~ ^SKIP[+]?=(0|false)$ ]]; }   # a script counts what it skipped in a SKIP
is_exported() { [[ $exported_names == *" $1 "* || $exported_names == *' * '* ]]; }
export_name() { # export_name <NAME, NAME=value or a *>
  local name=set_$1
  [[ $exported_names == *" ${1%%[+=]*} "* ]] || exported_names+=" ${1%%[+=]*} "
  if is_name "$1"; then filled=$1=${!name}; else known_aside "$1"; fi
  ! turns_off "$filled" || skips_hooks=2
}
# A file that this shell runs itself. Only there an `export` in a text reaches the commands behind it. `git add . && ...` is none.
sources='(^|[[:space:];&|({\\"'"'"'])(eval[[:space:]][^;&|]*[$`]|(source|\.)[[:space:]]+[^-;&|)>[:space:]])'
# The file of a hook, and the folder that holds them all.
hook_file='((^|[/ ])(\.husky|\.git-?hooks|core\.hooks[Pp]ath)|(\.git(/modules/[^ ]+)?|git-path|-dir\))[/ ]hooks)\)?(/((pre|post|commit|prepare|applypatch|reference)-[a-z*-]+|p4-[a-z*-]+|update|sendemail-validate|proc-receive|push-to-checkout|fsmonitor-watchman|[a-z4_/-]*[{].*|[a-z4-]*[*?[][][a-z4*?!-]*|_|_/[a-z*-]+))?\)?$'
# A project has other folders called hooks. In a plain one only the names that git runs count, also in front of a brace, and as the
# first one in it.
hook_file+='|(^|[/ ])(git-?)?hooks\)?/[{]?((pre|post)-[{]?(commit|push|rebase|merge|merge-commit|checkout|rewrite|applypatch|auto-gc|receive|update|index-change)|(prepare-)?commit-msg|applypatch-msg|reference-transaction|sendemail-validate|proc-receive|push-to-checkout|fsmonitor-watchman|p4-(((prepare|post)-)?changelist|pre-submit))(\*|[{,].*)?\)?$'
# A substitution that prints names.
prints_names='[(`] *(ls|find|fd|echo|printf|git ls-files) '
may_name_hook() { near_hooks "$here/$astray/$1" || [[ $1 == *[\$\`*?[{]* ]]; }
# judge_hooks <program> <words>: an `rm`, `mv`, `chmod` or the like that takes a hook away or lets nobody run it. A repo that the
# command makes, or one in a variable that it doesn't set, may be a trial.
judge_hooks() {
  local kind=$1 word base beside='' to_last=0 wanted=() given=() split=()
  if (( ! aside )); then ! near_hooks "$anywhere$here" || ! may_name_hook "$*" || { (( (aside_words += $#) <= 3000 )) && only_refuses judge_hooks "$@"; } || judge_unread "$@"; return; fi
  shift
  wanted=("$@"); set --   # bash copies these words at each call of a function
  # A loop over `.git/hooks/*` goes through the hooks. This process ends with the rule, so no other one sees that value.
  for word in "${loop_hooks[@]}"; do ! is_name "${word%%=*}" || [[ -z ${word#*=} ]] || printf -v "set_${word%%=*}" %s "${word#*=}"; done
  for word in "${wanted[@]}"; do
    filled=$word; [[ $word != *[\$\`]* ]] || known "$word"; given+=("$filled")
    if [[ $filled =~ $prints_names ]]; then read -ra split <<<"${filled//[()\`]/ }"; for word in "${split[@]}"; do ! near_hooks "$word" || given+=("$word"); done; fi
  done
  if [[ $kind == find ]]; then finds_away "${given[@]}"; else takes_away "$kind" "${given[@]}"; fi || return 0
  wanted=("${given[@]}") given=()
  for word in "${wanted[@]}"; do
    if [[ $word == *\{*,*\}* ]]; then [[ $word != *[\$\`]* ]] || given+=("$word"); cut_word "$loose$word"; else given+=("$word"); fi
  done
  (( ! to_last || ! ${#given[@]} )) || unset "given[${#given[@]}-1]"   # where it goes
  # Where only a run would tell whether a `cd` worked, the other folder counts when it holds hooks.
  [[ -z $astray ]] || ! { [[ ${astray//\`/)} =~ (/\.git|-dir\))$ ]] || names_hook "$astray"; } || beside=$astray
  for word in "${given[@]}"; do for base in "$here" ${beside:+"$beside"}; do
    if near_hooks "$base/$word" && names_hook "$base/${word%/}" && [[ $word != \$[A-Za-z0-9_@*{]* ]]; then
      # The files of a pattern may not be there yet, and a part that only a run would tell ends the path.
      [[ $word == [\$\`]* || $word != *[\$\`]* ]] || word=${word%%[\$\`]*}\*
      if [[ $word == *[*?[]* ]]; then if [[ $word == */* ]]; then word=${word%/*}; else word=.; fi; fi
      folder "$base" "$word"; in_trial "$reached" || deny "$skipped_hooks When the user wants the hook gone, give them the command."
    fi
  done; done
}
# judge_unread <words>: what such a program gets behind the limits for the time. There the name of a hook is enough, and where only a
# run would tell a word, a name anywhere in the text. Behind 5,000 words with a folder called `hooks` in them it refuses each such word,
# because judging 40,000 takes 5 seconds.
judge_unread() {
  local word filled='' long=0 again=0 lookups=0 words=("$@")
  near_hooks "$here/$*" || [[ $* == *[\$\`]* ]] || return 0
  set --
  for word in "${words[@]}"; do
    [[ $word != *[\$\`]* || $word == *=* ]] || (( ++filled_in > 1000 )) || { known "$word"; word=$filled; }   # a `:=` would set its variable
    if [[ $word == *[\$\`]* ]]; then
      [[ -n $names_hooks ]] || { names_hooks=0; ! tr "\"'=;&|<>\n\t" '[ *]' <<<"$anywhere" | grep -Eq -- "${hook_file//\$/(/*( |\$))}" || names_hooks=1; }
      (( ! names_hooks )) || deny "$could_not_read"
    elif near_hooks "$here/$word"; then (( ++looked_at <= 5000 )) && ! names_hook "$here/${word%/}" || deny "$could_not_read"; fi
  done
}
names_hooks='' filled_in=0 looked_at=0
# A mode without the right to run for the one who owns the file, and an entry of a Mac that forbids it.
unrunnable='^=?0*([1-7]?[0246][0-7][0-7]|[0-7][0-7]?)$|^-0*[0-7]?[1357][0-7][0-7]$|[ :]deny[ :].*execute'
unrunnable+='|(^|,)([go]*[ua][ugoa]*)?([-+=][rwxXstugo]*)*(-[rwXst]*[xX][rwxXst]*([-+=,]|$)|-[ugo]([-+=,]|$)|=[rwst]*(,|$))'
# takes_away <program> <words>: puts in given the words that name what such a program takes away, without the values of its options. Sets
# to_last when the last of them only says where the others go. Ends with 1 when the options leave everything in its place.
takes_away() {
  local kind=$1 word ended=0 next=0 off=1
  shift
  given=() to_last=0
  [[ $kind != *mv ]] || to_last=1
  [[ $kind != chmod ]] || off=0
  for word; do
    if (( next )); then next=0; continue; fi   # the value of the option in front of it
    if (( ! ended )); then
      case $kind:$word in
        *:--) ended=1; continue ;;
        mv:-*)   # as touch_folders reads them
          if [[ $word =~ ^(-[^St-]*t|--t[a-z-]*)(.*)$ ]]; then to_last=0; [[ -n ${BASH_REMATCH[2]} ]] || next=1
          elif [[ $word =~ ^(-[^St-]*S|--su[a-z]*)$ ]]; then next=1; fi
          continue ;;
        truncate:-*) [[ ! $word =~ ^(-[co]*[rs]|--[rs][a-z]*)$ ]] || next=1; continue ;;
        chmod:--ref*) off=1; [[ $word == *=* ]] || next=1; continue ;;   # the mode of another file
        git*:-*)   # from the index alone, or only shown. The last one counts.
          case $word in --no-c* | --no-d*) off=1 ;; --c* | --d*) off=0 ;; --pathspec-from*=*) ;; --pathspec-fr*) next=1 ;; --*) ;; *n*) off=0 ;; esac
          continue ;;
      esac
    fi
    [[ $kind != 'git rm' || $word != :\(*\)* || $word == *exclude*\)* ]] || word=${word#*\)}   # `:(top).husky`
    [[ $kind != chmod || ! $word =~ $unrunnable ]] || off=1
    given+=("$word")
  done
  (( off ))
}
# What git runs, and the folders around it. When the name that a find looks for fits none of these, it leaves the hooks alone.
git_runs=({applypatch,commit,prepare-commit}-msg {pre,post}-{applypatch,commit,merge-commit,merge,push,rebase,checkout,rewrite,receive,update,auto-gc,index-change}
  update proc-receive push-to-checkout reference-transaction sendemail-validate fsmonitor-watchman p4-{{,prepare-,post-}changelist,pre-submit} .git hooks .husky _ {.,}git{,-}hooks)
# finds_away <words>: the same for a find that deletes what it finds or hands it to such a program. What it finds is where it looks and
# the name or the path that it looks for.
finds_away() {
  local all=("$@") found=() below=() own=() run=() behind=() k j word value not pruned root='' holds=0 out=0 wide=0 deep=0 narrow=0 acts=0 negates='^(!|-not)$'
  [[ ${1:-} == [!-]* && $1 != [\!\(] ]] || all=(. "$@")   # without a folder it takes this one
  # With an `-o`, and in parentheses, a test doesn't hold for all that is found.
  for (( k = 1; k < ${#all[@]}; k++ )); do
    case ${all[k]} in \() (( deep++ )) ;; \)) (( deep-- )) ;; -o | -or | ,) (( deep )) || [[ ${all[k-1]} == -prune ]] || wide=1 ;; esac
  done
  deep=0
  for (( k = 0; k < ${#all[@]}; k++ )); do
    word=${all[k]} value=${all[k+1]:-}
    case $word in
      -newer* | -[acmB]newer | -D) (( k++ )) ;;
      -o | -or) narrow=0 ;;
      -delete) (( narrow )) || acts=1 ;;
      -exec | -execdir | -ok | -okdir)
        run=()
        for (( k++; k < ${#all[@]}; k++ )); do
          [[ ${all[k]} != ';' && "${all[k-1]} ${all[k]}" != '{} +' ]] || break
          run+=("${all[k]}")
        done
        for (( j = 0; j < ${#run[@]}; j++ )); do [[ ${run[j]} =~ ^([^=]*/)?(command|g?env|sudo|doas|nice|nohup|time|g?timeout)$|^-|^[0-9]|^[A-Za-z_]+= ]] || break; done
        word=${run[j]:-} word=${word##*/}
        [[ $word != git ]] || word="git ${run[++j]:-}"
        [[ $word =~ ^((git )?(rm|mv)|chmod|unlink|trash|truncate)$ ]] && takes_away "$word" "${run[@]:j+1}" || continue
        (( ! to_last || ! ${#given[@]} )) || [[ ${given[${#given[@]}-1]} == *,* ]] || unset "given[${#given[@]}-1]"
        for word in "${given[@]}"; do
          if [[ $word != *'{}'* ]]; then own+=("$word"); elif (( ! narrow )); then acts=1; [[ $word != *'{}'/* ]] || behind+=("${word#*\}}"); fi
        done ;;
      -name | -iname | -path | -ipath | -wholename | -iwholename | -regex | -iregex)
        not=0 pruned=0
        [[ ! ${all[k ? k-1 : 0]} =~ $negates || ( $k -gt 1 && ${all[k-2]} =~ $negates ) ]] || not=1
        [[ ! "${all[k+2]:-} ${all[k+3]:-}" =~ ^-prune\ -or?$ ]] || pruned=1
        (( k++ ))
        # `-not -path <path>`, or `-path <path> -prune -o`: this stays.
        (( wide || deep || not == pruned )) || { [[ ! $value =~ (^|/)\.git(/\*?)?$ ]] || out=1; continue; }
        if [[ $word == -*regex ]]; then value=${value//\\./.} value=${value//.\*/*}; fi
        found+=("$value"); [[ $value != \**h* ]] || found+=(".$value" "${value#?}")   # its `*` matches nothing too, and a dot
        if [[ $word == -name || $word == -iname ]]; then
          [[ -z $root ]] || below+=("$root/$value")
          if [[ $wide$deep == 00 && $value != *[\$\`]* && ( $word == -name || $value != *[A-Z]* ) ]]; then
            not=1; for word in "${git_runs[@]}"; do [[ $word != $value ]] || not=0; done
            (( ! not )) || narrow=1
          fi
        elif [[ -n $root && $value == \** ]]; then below+=("$root${value#?}"); fi ;;
      \)) (( ! deep )) || (( deep-- )) ;;
      \()   # a group that is left out, by a `!` or by a `-prune -o`
        (( deep++ ))
        if [[ ${all[k ? k-1 : 0]} =~ $negates && ! ( $k -gt 1 && ${all[k-2]} =~ $negates ) ]]; then
          for (( j = k + 1; j < ${#all[@]}; j++ )); do [[ ! ${all[j]} =~ ^([\(\)!]|-not|-delete|-(exec|ok)(dir)?)$ ]] || break; done
          if [[ ${all[j]:-} == \) ]]; then [[ "${all[*]:k:j-k} " != *.git[\ /]* ]] || out=1; k=$((j - 1)); continue; fi
        fi
        for (( j = k + 1; j < ${#all[@]}; j++ )); do [[ ! ${all[j]} =~ ^([\(\)!]|-not)$ ]] || break; done
        [[ ! "${all[j]:-} ${all[j+1]:-} ${all[j+2]:-}" =~ ^\)\ -prune\ -or?$ || ${all[k ? k-1 : 0]} =~ $negates ]] || { [[ "${all[*]:k:j-k} " != *.git[\ /]* ]] || out=1; k=$j; (( deep-- )); } ;;
      -*) ;;
      *) found+=("$word"); [[ ! ${word%/} =~ (^|/)\.git$|-dir\)$ ]] || root=${word%/}
        [[ ! -d $here/$word/.git && ( $word != /* || ! -d $word/.git ) ]] || root=${word%/}/.git holds=1 ;;   # the folder of a repo holds its hooks too
    esac
  done
  given=("${own[@]}") to_last=0
  (( ! acts )) || given+=("${found[@]}")
  for value in "${behind[@]}"; do for word in "${found[@]}"; do given+=("$word$value"); done; done   # `rm -rf {}/hooks`
  (( ! acts || ( holds && out ) )) || given+=("${below[@]}")
  (( ${#given[@]} ))
}
# Whether the path $1 is such a file or folder, also with a `.`, a `..` or a second `/` in it, or when a pattern in it can stand for one.
names_hook() {
  local part parts each path='' other='' in_hooks='^(.*(hooks([Pp]ath)?\)?|\.husky)/[a-z_-]*)[$`](.*)$' ending='[])}`[:alnum:]_](\.[[:alnum:]]+)$'
  if [[ $1 == *[\$\`]* ]]; then   # git's answer, also in backticks and without its errors
    each=${1//\`/)} each=${each//2>\/dev\/null/}; each=${each//2> \/dev\/null/}
    while [[ $each == *' )'* ]]; do each=${each// )/)}; done
    set -- "$each"
  fi
  [[ ! $1 =~ $hook_file ]] || return 0
  if [[ $1 =~ $in_hooks ]]; then   # a name there that only a run would tell may be each of them
    path=${BASH_REMATCH[1]}\* each=${BASH_REMATCH[4]}
    [[ ! $each =~ $ending ]] || path+=${BASH_REMATCH[1]}
    set -- "$path"; path=''
    [[ ! $1 =~ $hook_file ]] || return 0
  fi
  [[ $1/ == *//* || $1/ == */./* || $1/ == */../* || $1 == *[*?[]* ]] || return 1
  IFS=/ read -ra parts <<<"$1"
  for part in "${parts[@]}"; do
    case $part in '' | .) continue ;; ..) path=${path%/*} other=${other%/*}; continue ;; esac
    path+=/$part
    if [[ $part == *[*?[]* && $part == *h* ]]; then   # a pattern matches the dot in front only when it has one itself
      for each in .husky .githooks hooks; do [[ $each != $part || ( $each == .* && $part != .* ) ]] || part=$each; done
    fi
    other+=/$part
  done
  [[ $path =~ $hook_file || $other =~ $hook_file ]]
}
# A program runs the text in some variables and settings (`GIT_EDITOR=...`, `core.pager`) the way a shell does. hold judges
# one as a command of this folder, and run_held judges it again in the folder of each git command that follows.
holds_command='^([A-Z_]*(PAGER|EDITOR|ASKPASS|BROWSER)|VISUAL|GIT_(SSH|SSH_COMMAND|EXTERNAL_DIFF|PROXY_COMMAND|CONFIG_(PARAMETERS|COUNT|(KEY|VALUE)_[0-9]+)|EXEC_PATH)|RSYNC_RSH|LESSOPEN|LESSCLOSE|BASH_ENV|ENV|PS4|PROMPT_COMMAND)[+]?='
command_key='(^[Pp]ager\.|([Pp]ager|[Ee]ditor|[Pp]ass|[Cc]md|[Cc]ommand|[Hh]elper|external|textconv|driver|clean|smudge|process|program|[Hh]ook|fsmonitor|[Pp]roxy|[Ff]ilter|pack|browser|update)$)'
held=() aliases=() config_key=() config_value=()
hold() { # hold <text>
  local text=$1
  while [[ $text == [\!\|]* ]]; do text=${text:1}; done   # an alias of a shell command, and a pipe of less
  [[ $text != ext::* ]] || { text=${text#ext::}; text=${text//[%] /\\ }; }   # git runs such an address, where `% ` is a blank in a word
  [[ $text =~ $starts_changed ]] || may_name "$text" || return 0
  held+=("$text"); judge_apart "$text"
}
run_held() { # run_held <folder>
  local here=$1 each runs=("${held[@]}")
  local held=()
  for each in "${runs[@]}"; do judge_apart "$each"; done
}
# An alias is judged where it's set as if in a new folder, because `alias.ci commit` alone commits nothing, and with its
# words where the command uses it.
judge_alias() { # judge_alias <text>
  local here='?new'
  [[ ! $1 =~ ^$changed ]] && ! may_name "$1" && ! calls_github "$1" || judge_apart "$1"
}
use_alias() { # use_alias <folder> <name> <words>
  local here=$1 name=$2 each all=("${aliases[@]}") texts=()
  local aliases=()   # git doesn't look for an alias inside itself
  shopt -s nocasematch   # as git does
  for each in "${all[@]}"; do if [[ ${each%%=*} == "$name" ]]; then texts+=("${each#*=}"); else aliases+=("$each"); fi; done
  shopt -u nocasematch
  for each in "${texts[@]}"; do judge_apart "$each ${*:3}"; done
}
hold_setting() { # hold_setting <key> <value>
  local text=$2 name
  case $1 in
    *.[Dd]escription) ;;
    [Aa][Ll][Ii][Aa][Ss].*)
      name=${1#*.} name=${name%.[Cc]ommand}
      if [[ $text == \!* ]]; then text=${text:1}; else text="git $text"; fi
      aliases+=("$name=$text"); judge_alias "$text" ;;
    *)
      # A changed text is the value of `user.name` or `branch.x.merge` too.
      [[ $text =~ ^$changed && ! $1 =~ $command_key ]] || hold "$text" ;;
  esac
}
hold_variable() { # hold_variable NAME=value, for a NAME that matches holds_command
  [[ $1 =~ $holds_command ]] || return 0
  local name=${1%%=*} k each given=()
  [[ $name != GIT_CONFIG_* && $name != GIT_EXEC_PATH* ]] || stays_hooked
  if [[ $name == *+ ]]; then known "\$${name%+}"; else known "${1#*=}"; fi
  case $name in   # on another machine these say no more than a -c of git
    GIT_CONFIG_PARAMETERS*)   # 'key=value' 'key'='value'
      each=${filled//"'='"/=}
      IFS=$'\036' read -ra given <<<"${each//"' '"/$'\036'}"
      for each in ${given[@]+"${given[@]}"}; do judge_settings "${each//\'/}"; done ;;
    GIT_CONFIG_*_*)
      k=${name##*_} k=${k%+}
      (( ${#k} < 4 )) || return 0   # no list of settings is that long
      k=$((10#$k))
      if [[ $name == *KEY* ]]; then config_key[k]=$filled; else config_value[k]=$filled; fi
      [[ -z ${config_key[k]:-} || ( -z ${config_value[k]+x} && ${config_key[k]} != [Cc]* ) ]] || judge_settings "${config_key[k]}" "${config_value[k]:-}" ;;
    GIT_CONFIG_COUNT* | GIT_EXEC_PATH*) ;;
    *) hold "$filled" ;;
  esac
}

# Whether `git config <words>` only reads: it asks with get, or names a key and no value. A flag that isn't listed here
# may write.
only_reads() {
  local get=0 names=0
  while (( $# )); do
    if (( names )); then names=$((names + 1)); shift; continue; fi   # git reads no option behind the key: that is the value
    case $1 in
      --get | --get-all | --get-regexp | --get-urlmatch) get=1 ;;
      --all | --regexp) (( get )) || return 1 ;;   # flags of `git config get`
      -f | --file | --blob | --type | --default) shift ;;
      --global | --system | --local | --worktree | --includes | --no-includes | --show-origin | --show-scope | --name-only) ;;
      -z | --null | --bool | --int | --path | --file=* | --type=* | --default=*) ;;
      -*) return 1 ;;
      get) get=1 ;;
      *) names=$((names + 1)) ;;
    esac
    (( $# )) && shift
  done
  (( get || names < 2 ))
}

# A merge, a rebase or a pull, where -n is no --no-verify: judge_merge <merge|rebase|pull> <words>. rebase runs the
# command of -x, in the repo that git's own flags name, on the branch of its second name when it has two.
judge_merge() {
  local sub=$1 here=$aim names=() runs=() each new=0 valued=(--strategy --strategy-option)
  case $sub in
    rebase) valued+=(--onto --empty --whitespace --trailer) ;;
    merge) valued+=(--into-name --cleanup) ;;
    pull) valued+=(--cleanup --depth --deepen --shallow-since --shallow-exclude --jobs --upload-pack --server-option --refmap --negotiation-tip) ;;
  esac
  shift
  while (( $# )); do
    [[ ! $1$'\n'${2:-}$'\n' =~ ^(-[a-zA-Z]*s|--str[a-z]*)[=$'\n']?(ours|subtree)$'\n' ]] || new=1   # these two make a commit in any case
    case $1 in
      --) names+=("${@:2}"); break ;;
      '') ;;
      -m | -F | --message | --file) [[ $sub != merge ]] || shift ;;   # for rebase, -m takes no value
      -s | --strategy | -X | --strategy-option | -j | -o) shift ;;
      --no-verify-s*) ;;
      --no-v | --no-ve | --no-ver | --no-veri*) deny "$skipped_hooks" ;;
      --ex | --exe | --exec) [[ $sub != rebase ]] || runs+=("${2:-}"); shift ;;   # git takes a long flag cut short
      --ex=* | --exe=* | --exec=*) runs+=("${1#*=}") ;;
      --ro | --roo | --root) names+=("$1") ;;   # it stands for the upstream
      --no-ff) new=1 ;;
      --*=*) ;;
      -C) shift ;;
      --*) ! takes_next "$1" "${valued[@]}" || shift ;;
      [\$\`]*) [[ ! $1 =~ $prints_flag ]] || deny "$skipped_hooks"; no_element "$1" '--no-v[a-z]*'; names+=("$1") ;;
      -) names+=("$1") ;;
      # -x, also behind rebase's flags that take no value (`-ix`): its command is the rest of the word, or the next one.
      -*x*)
        if [[ $sub == rebase && $1 =~ ^-[qvnfmik]*x(.*)$ ]]; then
          if [[ -n ${BASH_REMATCH[1]} ]]; then runs+=("${BASH_REMATCH[1]}"); else runs+=("${2:-}"); shift; fi
        fi ;;
      # -s, -X and -C at the end of a group of flags that take no value. A merge's -m takes the rest as its message.
      -*) [[ ! $1 =~ ^-[qvnfmik]+[CsX]$ || ( $sub != rebase && $1 == *m* ) ]] || shift ;;
      "$sub") names=() ;;   # zsh's reading has git's own words in front, up to this one
      *) names+=("$1") ;;
    esac
    (( $# )) && shift
  done
  [[ $sub == rebase || $new${#names[@]} == 00 ]] || judge_update "$sub" "$new" ${names[@]+"${names[@]}"}
  # `rebase <upstream> <branch>` checks the branch out first, and stays on it.
  [[ $sub != rebase || ${#names[@]} != 2 ]] || leads_to "${names[1]}"
  for each in ${runs[@]+"${runs[@]}"}; do
    [[ ${#names[@]} != 2 || ! ${names[1]} =~ ^[A-Za-z0-9_./-]+$ ]] || each="git checkout ${names[1]} && $each"
    judge_apart "$each"
  done
}

# set_once <word>: whether the command has the name of each variable in the word only once without a `$` in front. A second place
# may set it again, or for a function or a subshell alone. So may `${name:=x}`, and the shell itself for some names.
set_once() {
  local rest=$1 name
  while [[ $rest =~ \$\{?([A-Za-z_][A-Za-z0-9_]*)(.*)$ ]]; do
    name=${BASH_REMATCH[1]} rest=${BASH_REMATCH[2]}
    [[ ! $name =~ ^(_|REPLY|OPTARG|OPTIND|PWD|OLDPWD|MAPFILE|COPROC)$ ]] || return
    name=$(grep -Eo -- "(^|[^\${A-Za-z0-9_])$name([^A-Za-z0-9_]|\$)|\{$name:?=" <<<"$cmd")
    [[ $name != *$'\n'* ]] || return
  done
}
# judge_update <merge|pull|update-ref> <1 when it makes a commit in any case> <words>: main, master and dev only take in what the
# same branch has on a remote. The git hook judges the rest: a folder or a name behind `origin/` that only a run would tell, a
# checkout of another branch in front that may have failed, and an `update-ref` in a clone that the command makes, because that may
# be a throwaway repo.
judge_update() {
  local sub=$1 new=$2 name from there how own=1 words=() remote='' k=$((${#moved_to[@]} - 1))
  shift 2
  [[ ( $aim != \?* || $aim == *'${(element)'* ) && -z $on_host ]] || return 0
  [[ $aim != \?* || $sub != merge ]] || new=1
  if (( cautious )); then   # with the values that the command sets, but for one that is empty or a flag
    for name; do
      if set_once "$name"; then known "$name"; else filled=$name; fi
      [[ $name == [\$\`]* && ( -z $filled || $filled == -?* ) ]] || words+=("$filled")
    done
    set -- ${words[@]+"${words[@]}"}
  fi
  look "$aim"
  if [[ $sub == update-ref ]]; then
    [[ -n $tree && $tree != clone* ]] || return 0   # no repo, or a new clone
    name=${1#refs/heads/}; small name
    # HEAD is this branch only where the command checks nothing out.
    [[ $name == HEAD || ( $name == "$branch" && " ${moved_trees[*]-} " != *" $tree "* ) ]] || own=0 branch=$name not_counted='' dash=''
    shift
  fi
  [[ -z $not_counted || ${moved_to[k]} =~ ^($protected)$ ]] && off_limits || return 0
  if [[ $sub == pull ]]; then
    while [[ ${1:-} == [\$\`]* ]]; do shift; done   # it may hold flags
    # Another repo, by its folder or its address. Without a branch behind it, git takes the default one of that repo.
    [[ ${1:-} != *[/:]* ]] || is_remote "$1" || { (( $# > 1 )) && git -C "$spot" remote -v 2>/dev/null | grep -Fq -- $'\t'"$1 ("; } || new=1
    (( ! $# )) || { remote=$1; shift; }
  fi
  # The branch is in small letters here, and on the remote it can be Dev.
  case $branch in main) there='[Mm][Aa][Ii][Nn]' ;; master) there='[Mm][Aa][Ss][Tt][Ee][Rr]' ;; dev) there='[Dd][Ee][Vv]' ;; esac
  for name; do
    if [[ $sub == pull ]]; then
      name=${name%%:*} name=${name#+}; name=${name#refs/heads/}
      if [[ $name == HEAD ]]; then name=$(git -C "$spot" symbolic-ref -q "refs/remotes/$remote/HEAD" 2>/dev/null) name=${name#refs/remotes/"$remote"/}; fi   # the default branch there
      [[ $name != $there && $name != *[\$\`]* ]] || continue
    else
      from=${name#refs/} from=${from#remotes/}
      case $from in origin/$there | origin/[\$\`]* | $there | $there@{u} | $there@{upstream}) continue ;; esac
      [[ $own == 0 || ! $from =~ ^(HEAD|@|(HEAD)?@\{u(pstream)?\})$ ]] || continue
      # In origin/feature/dev, origin/feature is no remote.
      [[ $from != */$there ]] || ! is_remote "${from%/*}" || ! git -C "$spot" show-ref --verify --quiet "refs/remotes/$from" || continue
    fi
    new=1
  done
  (( new )) || return 0
  # Here the name of the branch helps in place of a dash, also where the checkout may fail.
  (( k < 0 )) || [[ -n $dash || ${moved_trees[k]} != "$tree" ]] || dash=${moved_dash[k]}
  # An update-ref names a branch that needn't be checked out. There a pull or a merge would move another one.
  how="git pull --ff-only, or git merge --ff-only origin/$branch"; (( own )) || how="git fetch origin $branch:$branch"
  deny "$branch takes in only what it is on GitHub: $how. Everything else reaches it through a PR.${dash:- If this command checks out another branch first, do that in a command of its own.}$cd_note$absent"
}

# The long flags of these commands of gh that take a value. gh reads the word behind any other as a word of its own.
gh_valued='^--((add|remove)-(assignee|blocked-by|blocking|label|project|reviewer|sub-issue)|app|assignee|attach|author-email|base|blocked-by|blocking'
gh_valued+='|body|body-file|branch|color|description|env|env-file|head|label|match-head-commit|milestone|name|org|parent|project|recover|repo|repos'
gh_valued+='|reviewer|source|subject|template|title|type|visibility)$'
# names_label <list> <label>: in any case, as for GitHub. A name that only xargs adds may be any, here as {}.
names_label() { [[ $1 == *'{}'* || ,$(tr -d '"[:space:]' <<<"$1" | tr '[:upper:]' '[:lower:]'), == *,"$2",* ]]; }
clone_reason="'gh label clone --force' writes over the labels that are there, also 'approved' and 'needs-review'. Without --force it adds the ones that are missing, and that is allowed."
file_reason="The names of these variables stand in a file, which the guard doesn't read, and some of the repo's variables are the user's. Set them one by one: gh variable set NAME --body VALUE."
sync_reason="'gh repo sync' with a repo's name writes to that repo on GitHub, and with --force it drops commits. In the clone, 'gh repo sync' without either one is allowed."
# judge_base <base> <repo>: a PR into main is refused where that repo has a dev on GitHub. That is the repo of this folder,
# when origin has a dev here and gh takes origin for it. A repo that only a run would tell may be this one. Without a base, gh
# takes the one in the branch's config, or the default branch, here from origin/HEAD.
base_reason="Your PRs go into dev: --base dev. If this project takes its PRs into main, give the user the command."
judge_base() {
  local base=${1#refs/heads/} repo=$2 key value url='' ours=1
  ! may_hold "$base" 'main|master' || base=main
  [[ -z $base || $base =~ ^(main|master)$ ]] || return 0
  [[ $repo != *[\$\`]* && $repo != *'{}'* ]] || repo=''
  look "$here"
  [[ -n $tree && $tree != clone* && $protected == main* ]] && git -C "$spot" show-ref --verify --quiet refs/remotes/origin/dev || return 0
  while read -r key value; do
    case $key in
      remote.origin.url) url=${value//://} ;;
      remote.origin.gh-resolved) ours=2 ;;   # `gh repo set-default`
      remote.*.gh-resolved | remote.upstream.url | remote.github.url) (( ours == 2 )) || ours=0 ;;   # gh takes these two before origin
    esac
  done < <(git -C "$spot" config --get-regexp '^remote\..*\.(url|gh-resolved)$' 2>/dev/null)
  if [[ -n $repo ]]; then
    repo=/${repo//://} repo=${repo%/} repo=${repo%.git} url=/${url%/} url=${url%.git}
    key=${repo%/*} key=${key##*/}/${repo##*/}   # the owner and the name
    shopt -s nocasematch
    if [[ $url == */"$key" ]]; then ours=1; else ours=0; fi
    shopt -u nocasematch
  fi
  (( ours )) || return 0
  if [[ -z $base ]]; then
    base=$(git -C "$spot" config "branch.$branch.gh-merge-base" 2>/dev/null)
    [[ -n $base ]] || base=$(git -C "$spot" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null)
    base=${base#origin/}
  fi
  [[ -n $base && ! $base =~ ^(main|master)$ ]] || deny "$base_reason"
}
changes='approved|needs-review|--admin|api|merge|update-branch|sync|clone|set|add|edit|delete|remove|rename|archive|unarchive|enable|disable|autolink|deploy-key'
# judge_gh <the words after gh, as read_commands prints them>: a merge without --auto, and what is the user's among the
# labels, variables, environments, workflows and settings. Reading them passes, and so does what an agent's work needs.
judge_gh() {
  local word given=() all=("$@") group='' sub='' switches='' names=() flags=() values=() flag value k on auto=0 off=0 help=0 base='' repo=${set_GH_REPO:-}
  set --   # as in start_loop
  for word in "${all[@]}"; do fill "$word"; cut_word "$filled"; more_words "$filled"; done
  set -- "${given[@]}"
  while (( $# )); do
    flag='' value=''
    case $1 in
      --*=*) flag=${1%%=*} value=${1#*=} ;;
      --) shift; names+=("$@"); break ;;
      # In front of the subcommand, gh takes the next word for the value of each flag without one (`gap`, above), `--auto` too.
      --*) flag=$1; if [[ $1 != --help && ( -z $sub || $1 =~ $gh_valued ) ]]; then value=${2-'{}'}; shift; fi ;;
      -?*)
        # Joined short flags, up to the first that takes a value: the rest of the word, or the next one.
        if [[ -z $sub ]]; then flag=${1:0:2} value=${1:2}
        elif [[ $1 =~ ^-[$switches]*([^$switches])=?(.*)$ ]]; then flag=-${BASH_REMATCH[1]} value=${BASH_REMATCH[2]}
        else [[ $1 != -h ]] || return 0; shift; continue; fi
        [[ -n $value ]] || { value=${2-'{}'}; shift; } ;;
      '') ;;
      *)
        if [[ -z $group ]]; then
          group=$1
          case $group in rs) group=ruleset ;; pr | issue | label | variable | secret | repo | workflow | ruleset | ssh-key | gpg-key) ;; *) no_element "$group" "$changes"; return 0 ;; esac
        elif [[ -z $sub ]]; then
          sub=$1
          case $group/$sub in pr/merge) switches=dmrsh ;; pr/*) switches=defwh ;; issue/*) switches=ewh ;; label/*) switches=fh ;; *) switches=uh ;; esac
        else names+=("$1"); fi ;;
    esac
    (( $# )) && shift
    [[ -z $flag ]] || flags+=("$flag") values+=("$value")
    [[ $flag != --help ]] || case $value in '' | 1 | [tT] | [tT]rue | TRUE) help=1 ;; *) help=0 ;; esac   # the last one counts
  done
  (( ! help )) || return 0
  [[ -n $sub && $sub != *[\$\`]* ]] || { no_element "$sub" "$changes"; return 0; }
  case $group/$sub in
    pr/merge)
      no_element "${given[*]}" '--admin|--disable-auto|--auto=[a-z0]*'
      for (( k = 0; k < ${#flags[@]}; k++ )); do   # the last one of each counts
        case ${values[k]} in '' | 1 | [tT] | [tT]rue | TRUE) on=1 ;; *) on=0 ;; esac
        case ${flags[k]} in --auto) auto=$on ;; --disable-auto) off=$on ;; --admin) deny "$merge_only_auto" ;; esac
      done
      (( auto || off )) || deny "$merge_only_auto" ;;
    pr/update-branch) deny "$update_reason" ;;
    pr/create | pr/new | pr/edit | issue/create | issue/new | issue/edit)
      # An element in a text is no label. Elsewhere it may be one, or a flag, and then the next word is its value.
      word=${names[*]-}
      for (( k = 0; k < ${#flags[@]}; k++ )); do flag=${flags[k]#-}; [[ $flag =~ ^(-(title|body|body-file)|[tbF])$ ]] || word+=" ${flag#-}=${values[k]}"; done
      if may_hold "$word" '-.*'; then
        no_element "$word" approved
        ! may_be "$word" '--remove-label.*' || no_element "$word" needs-review
      else
        ! may_hold "$word" approved || deny "$flagged_text"
        [[ " $word" != *' remove-label='* ]] || ! may_hold "$word" needs-review || deny "$flagged_text"
      fi
      for (( k = 0; k < ${#flags[@]}; k++ )); do
        case ${flags[k]} in
          --label | --add-label | -l) ! names_label "${values[k]}" approved || deny "$approved_reason" ;;
          --remove-label) ! names_label "${values[k]}" needs-review || deny "$needs_review_reason" ;;
          --base | -B) base=${values[k]} ;;
          --repo | -R) repo=${values[k]} ;;
        esac
      done
      ! may_hold "${names[*]:-}" '(--base|-B)[^[:alnum:]]?(main|master)' || base=main
      # Without a base, a word that only a run would tell may hold it.
      [[ $group == issue || ( -z $base && ( $sub == edit || " ${names[*]:-}" == *\ [\$\`]* ) ) ]] || judge_base "$base" "$repo" ;;
    label/create | label/edit | label/delete)
      no_element "${given[*]}" 'approved|needs-review'
      (( ${#names[@]} )) || names=('{}')
      for (( k = 0; k < ${#flags[@]}; k++ )); do case ${flags[k]} in --name | -n) names+=("${values[k]}") ;; esac; done
      for word in ${names[@]+"${names[@]}"}; do
        ! names_label "$word" approved || deny "$approved_reason"
        [[ $sub == create ]] || ! names_label "$word" needs-review || deny "$needs_review_reason"
      done ;;
    label/clone) no_element "${given[*]}" '--force|-h?f'; for word in "${given[@]}"; do [[ ! $word =~ ^(--force|-h?f) ]] || deny "$clone_reason"; done ;;   # it writes over the labels there
    variable/set | variable/delete | variable/remove | secret/set | secret/delete | secret/remove)
      no_element "${given[*]}" "$gate_var|--env[a-z-]*|-[ef]"
      (( ${#names[@]} )) || names=('{}')
      for (( k = 0; k < ${#flags[@]}; k++ )); do
        case $group${flags[k]} in
          *--env | *-e) deny "$environments_reason" ;;
          variable--env-file | variable-f) deny "$file_reason" ;;
        esac
      done
      [[ $group == secret ]] || ! printf '%s\n' "${names[@]}" | grep -Eqix -- "$gate_var|.*[{][}].*" || deny "$gate_var_reason" ;;
    repo/sync)   # without a repo's name it moves the local clone forward
      [[ -z ${names[*]:-} ]] || deny "$sync_reason"
      for flag in ${flags[@]+"${flags[@]}"}; do [[ $flag != --force ]] || deny "$sync_reason"; done ;;
    repo/autolink | repo/deploy-key) case ${names[0]:-} in '' | list | ls | view) ;; *) deny "$settings_reason" ;; esac ;;
    repo/clone | repo/create | repo/new | repo/fork | repo/list | repo/ls | repo/view | repo/set-default | repo/read-* | repo/gitignore | repo/license | repo/credits) ;;
    workflow/list | workflow/ls | workflow/view | workflow/run | ruleset/list | ruleset/ls | ruleset/view | ruleset/check) ;;
    repo/* | workflow/* | ruleset/* | *-key/add | *-key/delete) deny "$settings_reason" ;;
  esac
}

# takes_next <word> <flag>...: whether the word is one of the flags, which take the next word as their value. git takes a long
# flag cut short, and a short one at the end of a group.
takes_next() {
  local word=$1 flag
  shift
  [[ $word == -?* && $word != -- && $word != *=* ]] || return
  for flag; do
    if [[ $flag == --* ]]; then [[ $flag != "$word"* || $word == -? ]] || return 0
    elif [[ $word != --* && $word == *"${flag#-}" ]]; then return 0; fi
  done
  return 1
}
# Puts in given the words of a git command that are no flags: no_flags <its flags that take the next word, in one text> <words>.
no_flags() {
  local valued
  read -ra valued <<<"$1"
  shift; given=()
  while (( $# )); do
    case $1 in
      --) given+=("${@:2}"); break ;;
      -?*) ! takes_next "$1" "${valued[@]}" || shift ;;
      *) given+=("$1") ;;
    esac
    (( $# )) && shift
  done
}
takes_text='^(-[aeinopqsvz]*[mFCct]|--(message|file|author|date|template|reuse-message|reedit-message|trailer|cleanup|fixup|squash))$'
holds_text='^(-[a-zA-Z]*m|--(message|file|author|date|template|reuse-message|reedit-message|trailer|cleanup|fixup|squash)=)'   # the same in one word, for a commit
# Whether the word $1 names a branch that can't be a protected one, because of how it starts.
is_other_branch() {
  local start=${1%%[\$\`]*} rest
  ! may_be "$1" '[^[:space:]]+:\+?(refs/heads/|heads/)?(main|master|dev)' || return 1   # an element may hold a `x:main`,
  [[ $1 != *'${(element)'* || ! "${turns[*]}" =~ :\+?(refs/heads/|heads/)?(main|master|dev)($|[[:space:]$'\035']) ]] || return 1   # also of a variable
  rest=$1; while [[ $rest =~ ^(.*\[[^]]*)[$][{][^{}]*[}](.*)$ ]]; do rest=${BASH_REMATCH[1]}${BASH_REMATCH[2]}; done   # a number that is worked out
  [[ ! $rest =~ \[[@*]\]|\([A-Za-z]*@ ]] || return 1   # of all words of an array, only the first has the start
  rest=${1:${#start}} start=${start##*:}
  while [[ $rest =~ \$\{[^{}]*\} ]]; do rest=${rest/"${BASH_REMATCH[0]}"/}; done
  start=${start#+} start=${start#refs/heads/} start=${start#heads/}
  shopt -s nocasematch   # as in `small`
  [[ -n $start && $start != -* && $rest != *:* && ! " main master dev " == *" $start"* && ! refs/heads/ == "$start"* ]]
  rest=$?; shopt -u nocasematch
  return "$rest"
}
judge_first_push() { # judge_first_push <words>: the push of a `gh repo create --push`
  [[ " $* " =~ \ (--source|-s)[\ =]?([^\ ]+) ]]; folder "$here" "${BASH_REMATCH[2]:-.}"
  (( ! skips_hooks )) || deny "$skipped_hooks"
  look "$reached" push; judge_push push origin HEAD
}
# The git commands that may run without the variables of the session. They move no branch.
no_move='version|help|status|log|diff|show|rev-parse|rev-list|ls-files|ls-tree|ls-remote|cat-file|config|for-each-ref|describe|blame|grep|init|clone|merge-base'
no_move+='|shortlog|diff-index|count-objects|fsck'
only_shows='^(reflog( show( .*)?)?|worktree list( .*)?|branch --show-current|remote( (-v|--verbose))?( (show|get-url)( .*)?)?)$'   # nor do these, unlike others that begin the same
step() { # for the -C of judge_git, which starts in either folder too
  folder "$aim" "$1" 1; aim=$reached
  [[ -z $other ]] || { folder "$other" "$1" 1; other=$reached; }
}
# judge_astray <folder> <the folder it has here> <1 when && follows> <words>: judges a git command as one that starts in
# astray, where it runs in the first folder. A branch that it leaves for one of Claude's counts there only when it can't
# run here.
judge_astray() {
  local here=$astray astray='' dirs=() k=${#moved_to[@]} first   # without the folders that a `mkdir` behind a failed `cd` makes
  is_dir "$1" || [[ $1 == *'${(element)'* ]] || return 0
  look "$2"; first=$tree; look "$1"
  [[ -n $tree && $tree != "$first" ]] || return 0
  judge_git "$3" 0 "${@:4}"
  { [[ -z $first ]] && ! is_made "$2"; } || for (( ; k < ${#moved_to[@]}; k++ )); do [[ ${moved_to[k]} =~ ^(main|master|dev)$ ]] || moved_to[k]='' moved_by[k]=none; done
}
# Whether the last of the words in given is a flag of git itself, in front of the command, that still waits for its value.
# Puts in reached the folder that a -C before it leads to, from $1 or else from here.
waits() {
  local k filled takes_one='^(-C|-c|--git-dir|--config-env|--work-tree|--namespace|--attr-source|--super-prefix|--shallow-file)$'
  reached=${1:-$here}
  for (( k = 0; k < ${#given[@]}; k++ )); do
    if [[ ${given[k]} =~ $takes_one ]]; then
      (( ++k < ${#given[@]} )) || return 0
      [[ ${given[k-1]} != -C ]] || folder "$reached" "${given[k]}" 1
    elif [[ ${given[k]} != [-\$\`]* ]]; then return 1; fi
  done
  return 1
}
# Without its value a flag of git takes the next word. Where that is a flag or a command, the value in missed, which judge_git
# has left out because it may be none, comes back.
comes_back() { # comes_back <the next word>
  local start folder=0
  for start in "$here" "$astray"; do waits "$start"; ! is_dir "$reached/$1" || folder=1; done
  if [[ $1 =~ ^(-|[a-z-]+$) ]] && [[ ${given[${#given[@]}-1]} != -C || $folder == 0 ]]; then given+=("$missed"); fi
  missed=''
}
judge_git() { # judge_git <1 when && follows> <2 when sure to run> <the words after git, as read_commands prints them>
  local joined=$1 sure=$2 aim=$here other=$astray word each last cut=0 k own none=$doubting whole=() given=() split=() all=("${@:3}")
  local missed=''
  local matters='(^| )(-C$|(checkout|switch)( |$))'   # behind these, a missing word changes what the next one means
  local keeps='^(clone|worktree|init|submodule|submodule--helper|config|remote|push|send-pack|http-push|subtree|for-each-repo)$'
  local outer=("${own_settings[@]}") for_call=1
  local own_settings=("${outer[@]}")   # those of the call that starts this one, as for an alias, hold here too
  set --   # as in start_loop
  for word in "${all[@]}"; do
    [[ $word != "$loose"[\$\`]*:* ]] || cut=1   # `$X:feature` may be `HEAD x:feature`
    if (( cautious )); then [[ $word != "$loose"* ]] || word=${word:1}; given+=("$word"); continue; fi
    fill "$word"
    [[ $filled != "${loose}"ext::* && $filled != ext::* ]] || { hold "${filled#"$loose"}"; fill "$word"; }
    if (( none )); then
      if { may_be_none "$filled" && ! of_loop "$word"; } || { may_be_missing "$word" && [[ ${given[*]} =~ $matters ]]; }; then
        ! waits || missed=${filled#"$loose"}
        continue
      fi
      [[ -z $missed || $filled == "$loose"*[[:space:]]* ]] || comes_back "${filled#"$loose"}"
      # Behind these each word stays, so that a folder or a remote in a variable is still seen.
      [[ ! $filled =~ $keeps ]] || none=0
    fi
    k=${#given[@]} own=0
    # A folder or a setting of git itself stays one word, and the value of a flag of its command doesn't (`commit -C ${F[$i]}`).
    if [[ $filled == "$loose"*'${(element)'* ]] && (( k )) && [[ ${given[k-1]} =~ ^(-C|-c|--git-dir)$ ]] && waits; then own=1; fi
    cut_word "$filled"
    (( own )) || more_words "$filled"
    if (( none && ${#given[@]} > k + 1 )); then   # `O="$F main"; git checkout $O`
      split=("${given[@]:k}") given=("${given[@]:0:k}")
      for each in "${split[@]}"; do
        if ! may_be_none "$loose$each"; then [[ -z $missed ]] || comes_back "$each"; given+=("$each")
        elif waits; then missed=$each; fi
      done
    fi
    [[ $filled != "$loose"* ]] || filled=${filled:1}
    whole+=("$filled")
  done
  set -- "${given[@]}"
  while (( $# )); do
    case $1 in
      -C | --git-dir) step "${2:-}"; shift ;;
      --git-dir=*) step "${1#*=}" ;;
      -c) judge_settings "${2:-}"; shift ;;
      --config-env | --config-env=*)   # its value is the name of a variable
        if [[ $1 == *=* ]]; then word=${1#*=}; else word=${2:-}; shift; fi
        judge_settings "${word%=*}=\$${word##*=}" ;;
      --work-tree | --namespace | --attr-source | --super-prefix | --shallow-file) shift ;;
      --exec-path=*) stays_hooked ;;
      [\$\`]*) [[ ! $1 =~ $flagged ]] || deny "$flagged_text" ;;   # a variable may hold options, or nothing
      -* | '') ;;
      *=*) judge_settings "$1" ;;   # the setting of a -c that such a word holds: no command of git has a =
      *) break ;;
    esac
    (( $# )) && shift
  done
  for_call=0
  [[ -z $other || ${1:-} =~ ^(add|status|log|diff|show|rev-parse|fetch|clone|init|worktree|submodule.*)$ ]] || judge_astray "$other" "$aim" "$joined" "${all[@]}"
  [[ $here == \?* ]] || solid=$here
  if (( cleared )) && [[ ! ${1:-} =~ ^($no_move)?$ && ! $* =~ $only_shows ]]; then look "$aim"; [[ -z $tree ]] || stays_hooked; fi
  (( ! ${#held[@]} )) || run_held "$aim"
  (( ! ${#aliases[@]} )) || use_alias "$aim" "$@"
  [[ ! ${1:-} =~ $flagged ]] || deny "$flagged_text"
  # The way out of a stopped step: git leaves a branch alone that has moved since.
  [[ $# != 2 || ! "$1 $2" =~ ^(am|cherry-pick|revert)\ --(abort|quit)$ ]] || return 0
  case ${1:-} in push | send-pack | http-push | subtree | checkout | switch | commit | am)
    last='' each=$flagged_text
    [[ ! $1 =~ ^(commit|am)$ ]] || each+=" Files and patches pass behind a '--'."
    [[ $1 == checkout && " $* " == *' -- '[!\ \$\`]* ]] || for word in "${@:2}"; do   # one with files moves no branch
      [[ $word != -- ]] || { [[ ! $1 =~ ^(checkout|commit|am)$ ]] || break; continue; }   # files follow, and names for the others
      [[ ! $word =~ $flagged || ( $1 == commit && ( $last =~ $takes_text || $word =~ $holds_text ) ) ]] || is_other_branch "$word" ||
        { [[ $1 =~ ^(commit|am)$ && $word == *'${(element)'* ]] && ! may_hold "$word" '-[^[:space:]]*'; } || deny "$each"
      last=$word
    done
  esac
  case ${1:-} in
    # --upload-pack, --receive-pack, --exec, --extcmd or a filter: nothing else here has a command with a blank in it
    fetch | pull | push | clone | ls-remote | archive | fetch-pack | send-pack | difftool | filter-branch) judge_words "$aim" "git $1" "${@:2}" ;;
    grep) for word in "${@:2}"; do [[ ! $word =~ ^(-[a-zA-Z]*O|--op) ]] || judge_words "$aim" "git grep" "$word"; done ;;
  esac
  case ${1:-} in
    commit | am | cherry-pick | revert | merge | rebase | pull | push)
      # Giving a step up starts no hook, and a pull that only moves the branch makes no commit.
      if [[ "$1 ${2:-} $#" =~ ^(merge|rebase)\ --(abort|quit)\ 2$ || ( $1 == pull && " $* " == *' --ff-only '* && ! " $* " =~ \ --(no-ff?|ff)\  ) ]]; then :
      elif (( skips_hooks )); then deny "$skipped_hooks"; fi
      [[ ${may_run:-} != lines ]] || hooked_text=1 ;;
  esac
  case ${1:-} in
    commit | am | citool | quiltimport | cherry-pick | revert) look "$aim"; judge_commit "$@"; (( cautious )) || judge_commit "$1" "${whole[@]}" ;;   # zsh cuts no variable
    merge | rebase | pull)
      [[ $1 != rebase || ! " $* " =~ \ --(con|ab|sk)[a-z]*\  ]] || leads_back rebase-merge/head-name rebase-apply/head-name
      [[ $1 == pull || ! " $* " =~ \ --(con(t(i(n(ue?)?)?)?)?|sk(ip?)?)\  ]] || { look "$aim"; judge_commit "$1"; }
      judge_merge "$@"; (( cautious )) || judge_merge "$1" "${whole[@]}" ;;
    push | send-pack | http-push) look "$aim" push; judge_push "$@" ;;
    rm | mv) here=$aim judge_hooks "git $1" "${@:2}" ;;
    remote-*) deny "$unseen_push" ;;   # the programs behind a push, which read what to push from their input
    subtree)   # its flags may stand in front of `push`
      no_flags '-P -b -m --prefix --branch --message --annotate --onto' "${@:2}"
      set -- "${given[@]}"
      while [[ ${1:-} == [\$\`]* ]]; do shift; done
      [[ $skips_hooks == 0 || ! ${1:-} =~ ^(push|pull|merge|add)$ ]] || deny "$skipped_hooks"
      [[ ${1:-} != push ]] || { look "$aim"; judge_push subtree "${@:2}"; } ;;
    for-each-repo)   # its words are a git command, for repos that only the settings name. This one may be among them.
      [[ $here != '?each' ]] || give_up unread
      while shift; [[ ${1:-} == --?* ]]; do ! takes_next "$1" --config || shift; done
      [[ ${1:-} != -- ]] || shift
      word=$here k=${#moved_to[@]}
      local here='?each'
      judge_git "$joined" "$sure" "$@"
      here=$word
      judge_git "$joined" "$sure" "$@"
      for (( ; k < ${#moved_to[@]}; k++ )); do [[ ${moved_to[k]} =~ ^(main|master|dev)$ ]] || moved_to[k]='' moved_by[k]=none; done ;;   # nothing says it runs here
    remote)
      while [[ ${2:-} == [-\$\`]* ]]; do set -- "$1" "${@:3}"; done
      [[ ${2:-} != add ]] || for word in "${@:3}"; do
        [[ ( $word == --*=* && $word != *=push ) || $word == -- ]] || ! takes_next "${word%%=*}" --mirror || settings+=(mirror=true)
      done ;;
    config)
      only_reads "${@:2}" || judge_settings "${@:2}"
      # What git finds instead of a value that is taken away may stand in another file.
      [[ ! " ${*:2} " =~ \ (--unset(-all)?|unset|(--)?(remove|rename)-section|-e|(--)?edit)\  ]] || settings+=(any=) ;;
    # git has no such command: the `)` of a `case` pattern cut a substitution short, and this is what it prints.
    echo | printf) set -- "${@:2}"; judge_settings "${@#-c }" ;;
    checkout | switch) look "$aim" push; judge_checkout "$joined" "$sure" "$@" ;;
    update-ref) no_flags -m "${@:2}"; (( ${#given[@]} < 2 )) || judge_update update-ref 0 "${given[@]:0:2}" ;;
    symbolic-ref)   # <the ref, which may be HEAD> <the branch>
      no_flags -m "${@:2}"
      # Another name for main: a commit under it is one on main, and main itself moves with the branch that it names.
      if [[ ${given[0]:-} == refs/heads/* && -n ${given[1]:-} ]]; then
        look "$aim"; word=${given[1]#refs/heads/} last=${given[0]#refs/heads/}; small word; small last
        [[ -z $tree || -n $on_host || ! $word$'\n'$last =~ (^|$'\n')($protected)($'\n'|$) ]] || deny "This makes $last another name for $word. Make a branch of your own instead: git switch -c <type>/<description>."
      fi
      [[ ( ${given[0]:-} != HEAD && ${given[0]:-} != [\$\`]* ) || ${given[*]} == HEAD ]] || leads_to "${given[1]#refs/heads/}" ;;   # HEAD alone is read
    replay | history | fast-import) look "$aim"; judge_rewrite "$@" ;;
    bisect | stash)   # the other words of bisect check out a commit, but for those that only print something
      no_flags '' "${@:3}"
      # A new bisect goes back too before it begins, and a variable behind `reset` may be none.
      [[ ! "$1 ${2:-} ${given[0]:-}" =~ ^bisect\ ((start|replay)\ |reset\ ([\$\`]|$)) ]] || leads_back BISECT_START
      if [[ "$1 ${2:-}" =~ ^(bisect\ reset|stash\ branch)$ ]]; then leads_to "${given[0]:-}"; elif [[ $1 == bisect && ! ${2:-} =~ ^(log|view|visualize|terms|help)$ ]]; then leads_to ''; fi ;;
    branch)   # with -m or -c, the names are the old one and the new one, or the new one for this branch
      if [[ " $* " =~ \ (-[acCdDfilmMqrtuv]*[mMcC][acCdDfilmMqrtuv]*(t[a-z]+)?|--mov?e?|--copy?)\  ]]; then
        given=() last=${BASH_REMATCH[1]} word=''
        while (( $# > 1 )); do shift; [[ $1 == -* ]] || { given+=("$1"); word=$1; }; done
        look "$aim"; by_place "$word"; small place
        # git starts no hook for the new name, and a refusal in the middle of a rename would take the old one away. A new project
        # has no branch of a remote yet.
        [[ ! $place =~ ^($protected)$ || $aim == \?* || -z $tree || -n $on_host ]] ||
          { [[ $tree != clone* ]] && [[ -z $(git -C "$spot" for-each-ref --count=1 refs/remotes/ 2>/dev/null) ]]; } ||
          deny "This makes a branch of yours into $place, which takes in only what it is on GitHub. Give your branch a name of its own: <type>/<description>. For the $place of GitHub: git fetch origin && git switch $place.$dash$cd_note$absent"
        [[ $last != *[mM]* ]] || { look "$aim" push; [[ ${#given[@]} == 2 && ${given[0]} != "$branch" && ${given[0]} != [\$\`]* ]]; } || leads_to "$word"
      fi ;;
    init) new_repo init "$aim" "${@:2}" ;;
    clone) clones=1; no_element "$*" '[a-z=-]*(core\.)?hookspath.*'; new_clone "$aim" "${@:2}" ;;
    worktree) if [[ ${2:-} == add ]]; then new_repo add "$aim" "${@:3}"; else others=1; fi ;;
    clean | rm | mv) others=1 ;;   # they remove files too
    submodule | submodule--helper)   # submodule foreach <command>, whose `cd` starts in the submodule
      given=("${@:2}")
      while [[ ${given[0]:-} == [-\$\`]* ]]; do given=("${given[@]:1}"); done
      [[ ${given[0]:-} != add ]] || other_clone "$aim" "${given[@]:1}"
      judge_apart "${*:2}"
      while [[ ${2:-} == -* || ${2:-} == foreach ]]; do set -- "$1" "${@:3}"; done
      judge_apart "${*:2}" ;;
    git) judge_git "$joined" "$sure" "${@:2}" ;;   # sudo -u git git ...
  esac
}

# judge_words <folder> <program> <words>: the command that a word with a blank holds, also right behind its flag:
# `-I<command>`, `--checkpoint-action=exec=<command>`, `-o ProxyCommand=<command>`. The value of a flag in awaits_command is
# a command also without a blank, so a changed text there is refused.
awaits_command='^([^ ]+ (-[a-zA-Z]*c|--command)|(g|bsd)?tar (-[a-zA-Z]*[IF]|--(use-compress-program|to-command|info-script|new-volume-script)|.*exec)'
awaits_command+='|rsync (-[a-zA-Z]*e|--rsh|--rsync-path)|(ssh|scp|sftp) (.*Command|-S)|g?split --filter|g?sort --compress-program|entr -[a-z]*s'
awaits_command+='|hyperfine ([^-].*|-[a-z]*[psc]|--(prepare|setup|cleanup|conclude))?|git difftool -[a-zA-Z]*x|git grep -[a-zA-Z]*O|git clone -[a-z]*u'
awaits_command+='|git [a-z-]+ --(ext|op|up|rec|exe)[a-z-]*|git filter-branch --[a-z-]*filter)=?$'
judge_words() {
  local here=$1 word last='' first n
  for word in "${@:3}"; do
    known "$word"; word=$filled first=$last last=$filled
    if [[ $word =~ ^([^[:space:]\`\$]*)$changed ]]; then
      [[ "$2 ${BASH_REMATCH[1]:-$first}" =~ $awaits_command ]] || continue
      deny "$changed_text"
    fi
    [[ $word =~ $blank ]] && may_name "$word" || continue
    judge_apart "$word"
    first=${word%%$blank*}
    case $first in
      *=*) while [[ $first == *=* ]]; do first=${first#*=} word=${word#*=}; judge_apart "$word"; done ;;   # it may set a variable first
      -[!-]?*) for n in 2 3 4; do judge_apart "${word:n}"; done ;;   # behind one letter or a group of them
    esac
  done
}

# may_be_split <word> [option]: whether env may read the word as its option -S, or find an -S in it when it is the value
# of the option before it. A part that only a run would tell may be empty, or hold the option. Sets bare to the word
# without those parts, or to the option when its value may be empty: then the next word is the value.
may_be_split() {
  local count=0 whole before near holds split='(-[0iv]*S|--s(p[a-z-]*)?([=[:space:])}]|$))'
  local part='\$(\{[^{}]*\}|\([^()]*\)|[A-Za-z_][A-Za-z0-9_]*|[0-9@*!?#$-])|`[^`]*`'
  bare=$1
  if [[ $bare == *[\$\`]* ]]; then
    known "$bare"; bare=$filled
    near="[-+='\"[:space:]]$split" holds="[\$][{(].*[-+='\"[:space:]]$split|\`.*['\"[:space:]]$split"
    if [[ $bare =~ $near ]] && { letters "$bare"; (( long > 5000 )) || [[ $bare =~ $holds ]]; }; then return 0; fi   # $holds takes Linux seconds on a long word
    if [[ -n ${2:-} ]]; then
      [[ ! $bare =~ [[:space:]$'\036']$split ]] || return 0
      if [[ -z $bare || $bare == *[\$\`]* ]]; then bare=$2; else bare=''; fi
      return 1
    fi
    [[ ! $bare =~ ^-([0iv]*|-s?|-sp[a-z-]*)[\$\`] ]] || return 0
    while [[ $bare =~ $part ]]; do   # the innermost first
      (( count++ < 20 )) || give_up
      whole=${BASH_REMATCH[0]} before=${bare%%"$whole"*}
      bare=$before${bare:${#before}+${#whole}}   # `#` and ${bare/$whole/} take seconds on a long word
    done
  fi
  [[ $bare =~ ^$split ]]
}

# Puts the words in given, with the value of the variable for a word, or a line in one, that is only `$A`: a program that
# runs text reads the quotes in it.
fill_text() {
  local word each parts
  given=()
  for word; do
    if [[ $word == *\$* ]] && letters "$word" && (( long <= 2000 )); then
      IFS=$'\036' read -ra parts <<<"$word"
      word=''
      for each in "${parts[@]}"; do
        if [[ $each =~ ^\$(\{[A-Za-z_][A-Za-z0-9_]*\}|[A-Za-z_][A-Za-z0-9_]*)$ ]]; then known "$each"; each=$filled; fi
        word+=${word:+$'\036'}$each
      done
    fi
    given+=("$word")
  done
}

# fill_outer <text>: puts in filled the text with the variables that the outer shell fills in, before a shell reads the text.
# The second reading leaves them for the text itself, which may set them.
fill_outer() { if [[ $1 == *\$* ]] && letters "$1" && (( ! cautious && long <= 2000 )); then known "$1"; else filled=$1; fi; }

# What one of the lines `body`, `bodied` and `exports` in words says about the switches that are exported.
judge_switches() {
  local each=''
  case ${words[0]} in
    body) bodies+=("$skips_hooks$exported_names") ;;
    bodied)
      (( ${#bodies[@]} )) || return 0
      each=${bodies[${#bodies[@]}-1]} skips_hooks=${each:0:1} exported_names=${each:1}; unset "bodies[${#bodies[@]}-1]" ;;
    *) for each in "${words[@]:1}"; do if [[ $each == - ]]; then exported_names=${exported_names//' * '/}; else export_name "${each#"$loose"}"; fi; done ;;
  esac
}
# The line at `at` and those right behind it that only the rules about hooks need. They have limits of their own, behind which the name
# of a hook is enough. Then the line there becomes a `past` with the last of them, so that the next turns of a loop go by.
judge_asides() {
  local from=$at first=$at full=0 was given rest words each
  while :; do
    was='' given=() rest=()
    for (( ; at < ${#lines[@]}; at++ )); do
      [[ ${lines[at]} == aside* ]] || break
      (( aside_words <= 3000 )) || { full=1; may_name_hook "${lines[at]}" || continue; }
      IFS=$'\037' read -ra words <<<"${lines[at]}"$'\037'
      (( aside_words <= 3000 )) || { rest+=("${words[@]:1}"); continue; }
      (( aside_words += ${#words[@]} + 3 )); given+=("${words[@]:1}")
      if [[ ${words[0]} == aside ]]; then was+=run${lines[at]#aside}$'\n'; else was+=${lines[at]#aside }$'\n'; fi
    done
    if [[ -n $was ]] && { [[ $skips_hooks$around != 00 || $was =~ HUSKY|LEFTHOOK|SKIP|OVERCOMMIT|exports ]] || may_name_hook "$was"; }; then
      chain=$within only_refuses judge '' "${was%$'\n'}" || { full=1; rest+=("${given[@]}"); }
    fi
    (( ! ${#rest[@]} )) || judge_unread "${rest[@]}"
    [[ ${lines[at]:-} =~ ^(exports|body|bodied) ]] || break
    IFS=$'\037' read -ra words <<<"${lines[at]}"$'\037'; judge_switches
    (( ++at, ++switch_lines <= 300 )) || full=1
  done
  (( at-- )); (( full )) || return 0
  if (( ${#loop_at[@]} )); then   # a later value of the loop may name a hook
    rest=(); [[ $values_read == "$here ${#values[@]}" ]] || rest=("${values[@]}")
    values_read="$here ${#values[@]}"
    for (( ; from <= at; from++ )); do
      [[ ${lines[from]} == *\$* ]] || continue
      IFS=$'\037' read -ra words <<<"${lines[from]}"$'\037'
      for each in "${words[@]:1}"; do
        [[ $each == *\$* ]] || continue
        (( ${#each} <= 500 )) || each=${each%%\$*}\*
        while [[ $each =~ [$]([A-Za-z0-9_]+|[{][^}]*[}]) ]]; do each=${each/"${BASH_REMATCH[0]}"/*}; done
        rest+=("$each")
      done
    done
    judge_unread "${rest[@]}"
  fi
  lines[first]="past $at"
}
# Every command in the text $1, or in the lines $2 that read_commands gave for one, and in the text it hands to a shell. The commands
# of a loop are judged once for each value of its variable. pushed holds the folders that `popd` goes back to, each after a \035.
judge() {
  local loose_words commands status line words raw split name named out each whole joined sure sets names runner in_env bare was from_array k within=$chain chain=$chain outer=() first handed switched=$skips_hooks with=0
  local around=${cleared:-0} cleared   # 1 where git starts without the variables of the session
  local runs=''   # the script that the last command runs, or a - for its input
  local far=''   # 1 when the last command is an `ssh` to another machine, for the heredoc that it reads
  local lines=() bodies=() at given=() values=() loop_at=() loop_name=() loop_next=() loop_end=() loop_from=() loop_full=()
  local sets_one='\$\{[A-Za-z_][A-Za-z0-9_]*:?='   # `: ${B:=main}`
  if [[ -n ${2:-} ]]; then commands=$2 status=0
  else
    commands=$(read_commands "$1" "$cautious" "$reacts"); status=$?
    (( ! elements )) || [[ $commands != *[\$[]* ]] || commands=$(hide_elements <<<"$commands") || give_up unread
    # 2 is from broken, and any status but these from a bash that couldn't start the awk.
    [[ $status == [23] || ( $status == [04] && $'\n'$commands == *$'\n'end ) ]] || broken "$no_program"
  fi
  while IFS= read -r line; do lines+=("$line"); done <<<"$commands"
  for (( at = 0; at < ${#lines[@]}; at++ )); do
    case ${lines[at]} in aside* | exports* | body | bodied) judge_asides; continue ;; past*) at=${lines[at]#* }; continue ;; esac
    IFS=$'\037' read -ra words <<<"${lines[at]}"$'\037'   # `read` drops an empty last field
    [[ ${words[0]:-} == unhooks || ${words[0]:-} == with ]] || (( ! again || (again_words += ${#words[@]} + 3) <= 12000 )) || give_up
    case ${words[0]:-} in
      '(') outer+=("$here"$'\036'"$left"$'\036'"$pushed"$'\036'"$cd_in"$'\036'"$cd_from"$'\036'"$cd_gone"$'\036'"$cd_past"$'\036'"$astray"$'\036'$skips_hooks$'\036'"$exported_names"); continue ;;
      ')') IFS=$'\036' read -r here left pushed cd_in cd_from cd_gone cd_past astray skips_hooks exported_names <<<"${outer[${#outer[@]}-1]}"; unset "outer[${#outer[@]}-1]"; continue ;;
      run | text | text-ssh) chain=${within:+$within.}${words[1]} ;;
      done) chain=${within:+$within.}- ;;
      clones) clones=1; continue ;;
      other) others=1; continue ;;
      or) skips=${within:+$within.}${words[1]}; continue ;;
      changed) deny "$changed_text" ;;
      unhooks) stays_hooked; continue ;;
      unread) judge_unread "${words[@]:1}"; continue ;;
      with) for each in "${words[@]:1}"; do known_aside "${each#"$loose"}"; ! turns_off "$filled" || with=1; done; continue ;;
      args)   # the words of the function around this call wait in callers, and its switch in switches
        given=()
        for each in "${words[@]:1:${#words[@]}-1}"; do
          if [[ ${each#"$loose"} =~ $all_args ]]; then k=${BASH_REMATCH[4]:-:1} k=${k#:}; given+=("${args[@]:k-1}"); elif [[ -n $each ]]; then
            raw=(); if (( arrays && ! cautious )); then spread "$each"; else raw=("$each"); fi
            for each in "${raw[@]}"; do
              fill "$each"
              if [[ $adds == 1 && $filled == "$loose"*$blank* ]]; then cut_word "$filled"; else given+=("${filled#"$loose"}"); more_words "$filled"; fi
            done
          fi
        done
        callers=("${args[@]}" "${callers[@]}") counts=("${#args[@]}" "${counts[@]}") switches=("$switched" "${switches[@]}")
        (( ! with )) || switched=1
        with=0
        args=("${given[@]}"); name_args 1; continue ;;
      back)
        args=("${callers[@]:0:counts[0]}") callers=("${callers[@]:counts[0]}") counts=("${counts[@]:1}")
        switched=${switches[0]} switches=("${switches[@]:1}")
        (( skips_hooks == 2 )) || skips_hooks=$switched
        name_args "${#counts[@]}"; continue ;;
      *) continue ;;
    esac
    if [[ -n $cd_in && $chain. != "$cd_in".* ]]; then
      look "$cd_from"
      if [[ $cd_gone == 1 || $branch =~ ^($protected)$ ]]; then
        [[ $here == "$cd_from" ]] || cd_note=" The 'cd' in this command may fail or not run, so it counts only for what '&&' joins to it."
        [[ $here == "$cd_from" ]] || astray=$here
        here=$cd_from
      else astray=$cd_from; fi
      astray=${cd_past:-$astray} cd_in='' cd_past=''
    fi
    if [[ ${words[0]} == "done" ]]; then
      (( ${#loop_at[@]} )) || continue   # no loop: the shell would refuse this text
      k=${loop_at[${#loop_at[@]}-1]:-} each=${loop_from[${#loop_at[@]}-1]:-}
      if next_turn; then at=$k again=1
      elif [[ ${words[1]} == 1 && -n $each ]]; then forget "$each"; fi
      continue
    fi
    if [[ ${words[0]} == text* ]]; then
      each=$on_host; [[ ${words[0]} != text-ssh || -z $far ]] || on_host=1
      [[ $skips_hooks == 2 || -n $runs ]] || skips_hooks=$switched   # the switch of a command that reads no text
      judge_apart "${words[2]:-}" lines; on_host=$each
      [[ ${words[0]}$exported != text2 || ! $anywhere =~ $sources ]] || skips_hooks=2
      continue
    fi
    far='' runs='' joined=${words[2]} sure=${words[3]} words=("${words[@]:4}")
    [[ $joined$sure == [01][012] ]] || give_up unread   # bash runs a `$( )` in what it takes for a number, so no text may get there
    [[ -z $within ]] || (( sure = sure && inside ))   # sure to run if the text around it does
    handed=''
    if (( ${#counts[@]} )); then
      given=()
      for each in "${words[@]}"; do
        if [[ ${each#"$loose"} =~ $all_args ]]; then
          k=${BASH_REMATCH[4]:-:1} k=${k#:}
          if [[ -z ${BASH_REMATCH[1]} ]]; then handed=${handed:-${#given[@]}}; given+=("${args[@]:k-1}"); else given+=("${BASH_REMATCH[1]}${args[*]:k-1}"); fi
        else given+=("$each"); fi
      done
      words=("${given[@]}")
    fi
    raw=("${words[@]}") from_array=0 loose_words=$'\037'
    [[ $doubting$arrays != 11 || " ${words[*]}" != *\[[@*]\]* ]] || from_array=1
    if (( arrays && ! cautious )) && [[ " ${words[*]}" == *'[@]'* ]]; then
      raw=()
      for each in "${words[@]}"; do
        k=${#raw[@]}; spread "$each"; (( ${#raw[@]} <= 5000 )) || give_up
        [[ $adds$each != 1"$loose"*'[@]'* ]] || for whole in "${raw[@]:k}"; do [[ ! $whole =~ $blank ]] || loose_words+=$whole$'\037'; done
      done
    fi
    handed=$(( ${#raw[@]} - ${handed:-${#raw[@]}} ))   # how many words the call hands on, with those behind them
    words=()   # without the \034; `#` takes bash 3.2 seconds on a long word
    for each in "${raw[@]}"; do
      [[ $each != "$loose"* ]] || each=${each:1}
      if [[ $each == *=* ]] && letters "$each" && [[ $long -le 2000 && $each =~ $sets_one ]] && (( ++lookups <= 300 )); then
        known "$each"   # it has a value from here on, so a word with it is no `A=x`
        while [[ $each =~ $sets_one ]]; do each=${each/"${BASH_REMATCH[0]}"/${BASH_REMATCH[0]%=}-}; done
      fi
      words+=("$each")
    done
    while (( ! cautious )) || [[ ! ${words[0]:-} =~ ^(function|time|for|select)$ ]]; do
      case ${words[0]:-} in
        do | then | else | elif | if | while | until | ! | \{) k=1 ;;
        function) k=2 ;;
        time) case ${words[1]:-} in -p) k=2 ;; -*) break ;; *) k=1 ;; esac ;;   # with another option it is a program
        for | select)
          start_loop "${raw[@]:1}"; next_turn
          [[ ${words[2]:-} =~ ^(do|\{)$ ]] || continue 2
          k=2 ;;   # `for x do <command>` goes through the arguments of the script
        *) break ;;
      esac
      words=("${words[@]:k}") raw=("${raw[@]:k}")
    done
    (( ! elements )) || note_filled "${words[@]}"
    # sets is 1 where an `A=x` or a `cd` is the shell's own, 2 behind a program that starts the one after it, such as env,
    # and 0 behind a program that isn't known here. first is 0 once a value took the place of a variable.
    sets=1 names=0 runner='' in_env='' bare='' first=1 cleared=$around
    (( skips_hooks == 2 )) || skips_hooks=$switched
    for (( k = 0; k < ${#words[@]}; k++ )); do
      if [[ -n $in_env ]]; then
        (( ! k )) || [[ ! "${words[k-1]}"$'\n'"${words[k]}" =~ (^|$'\n')-([0iv]*u|-u[a-z]*)[=$'\n']?($hook_names) ]] || stays_hooked
        [[ ! ${words[k]} =~ ^-([0v]*i.*|-i[a-z-]*)?$ ]] || cleared=1
      elif [[ $runner == exec && ${words[k]} =~ ^-l?c ]]; then cleared=1; fi
      if (( k )) && [[ -n $runner && "$runner ${words[k-1]}" =~ $takes_value ]]; then
        bare=''
        if [[ $runner == env && ${words[k]} == *[\$\`]* ]] && may_be_split "${words[k]}" "${words[k-1]}"; then deny "$env_string"; fi
        continue
      fi
      # Any other word ends the options of the runner before it. A variable is filled in first. One that can't be, or
      # a substitution, may be empty, so an -S after it may still be an option of env.
      case ${words[k]} in
        \$*=* | \`*) runner='' ;;
        -* | *=*) ;;
        \$*) (( sets )) || runner='' ;;
        *) runner=''; [[ -n $in_env && "env $bare" =~ $takes_value ]] || in_env='' ;;
      esac
      if [[ $loose_words == *$'\037'"${raw[k]}"$'\037'* ]]; then   # a word of `${A[@]}` without quotes
        given=(); cut_blanks "${words[k]}"
        words=("${given[@]}" "${words[@]:k+1}") raw=("${given[@]}" "${raw[@]:k+1}") k=-1 first=0; continue
      fi
      was=$bare bare=''
      if [[ -n $in_env && ${words[k]} == [-\$\`]* ]] && may_be_split "${words[k]}"; then deny "$env_string"; fi
      case ${words[k]} in
        [A-Za-z_]*=*)
          # The value of a variable is no assignment, but for the text of an eval and behind an `export`, and nor is what
          # stands behind it. The same goes for a word that a call hands on.
          (( (first && ${#words[@]} - k > handed) || names || sets != 1 )) || [[ ${may_run:-} == lines || ( ${may_run:-} == eval && $k -lt ${#split[@]} ) ]] || sets=2
          (( sets == 1 )) && [[ ${words[k]%%=*} =~ ^[A-Za-z0-9_]+[+]?$ ]] && set_variable "${words[k]}"
          if [[ ${words[k]} =~ ^(HUSKY|LEFTHOOK|SKIP|OVERCOMMIT) ]]; then
            known_aside "${words[k]}"
            if turns_off "$filled"; then
              skips_hooks=$(( names == 2 || skips_hooks == 2 ? 2 : 1 ))
              [[ ${may_run:-} != lines ]] || switch_texts+=" ${words[k]%%[+=]*}"
            fi
            # With no command behind it, it sets a variable of the shell, which git gets when its name is exported.
            name=${words[k]%%[+=]*}
            if (( sets == 1 )) && is_exported "$name"; then
              for each in "${words[@]:k+1}"; do [[ $each == [A-Za-z_]*=* ]] || name=''; done
              [[ -z $name ]] || export_name "$filled"
            fi
          fi
          { (( ! sets )) && [[ -z $in_env ]]; } || [[ ! ${words[k]} =~ $holds_command ]] || hold_variable "${words[k]}" ;;
        \$*=*[!\}] | \`*=*) (( names || sets != 1 )) || [[ ${may_run:-} == lines ]] || sets=2 ;;   # a `$(true A=)` makes what follows a word
        [!\$]*=* | -* | [0-9]* | builtin | noglob | nocorrect | coproc) ;;
        repeat) k=$((k + 1)) ;;   # how often
        command) [[ ${words[k+1]:-} != -*[vV]* ]] || (( cautious || ! sets )) || break ;;   # it only looks the names up
        export | local | declare | readonly | typeset)   # only names and values follow
          (( sets == 1 && ! cautious )) || { names=1; [[ ${words[k]} != export || ${words[k+1]:-} == -*n* ]] || names=2; continue; }
          named=0 out=0; [[ ${words[k]} != export ]] || out=1
          for each in "${words[@]:k+1}"; do
            [[ ! $each =~ $hook_names || ! " ${words[*]} " =~ \ (-[a-zA-Z]*n[a-zA-Z]*|[+][a-z]*x[a-z]*)\  ]] || stays_hooked
            [[ ${words[k]} == export || ! $each =~ ^-[A-Za-z]*n ]] || named=1
            [[ ! $each =~ ^-[A-Za-z]*x ]] || out=1
            [[ ${words[k]} != export || ! $each =~ ^-[A-Za-z]*n ]] || out=0
            if [[ $follows$adds != 00 && $named == 1 && $each == [A-Za-z_]* ]]; then
              (( adds )) || fill_array "${each%%=*}"
              filled=''; [[ $each != *=* ]] || known "${each#*=}"
              refs+=" ${each%%=*}=${filled%%[*} "
            elif [[ $elements == 1 && $each == [A-Za-z_]*=\(* ]]; then fill_array "${each%%[+=]*}"   # `declare "A=(x y)"`
            elif [[ $each == *=* && ${each%%=*} =~ ^[A-Za-z0-9_]+[+]?$ ]]; then set_variable "$each"; fi
            [[ ! $each =~ $holds_command ]] || hold_variable "$each"
            [[ ! $each =~ ^(HUSKY|LEFTHOOK|SKIP|OVERCOMMIT) ]] || { (( ! out )) && ! is_exported "${each%%[+=]*}"; } || export_name "$each"
          done
          break ;;
        read | unset)
          (( ! cautious )) || sets=0
          (( sets == 1 )) || continue
          for each in "${words[@]:k+1}"; do
            known "$each"; [[ ! $filled =~ $hook_names ]] || stays_hooked
            [[ ! $each =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || lose "set_$each"
          done
          break ;;
        time) (( sets )) && runner='time' ;;   # as a word of the shell, it leaves the variables after it to the shell
        # These start the command that follows, and a variable set after them is not the shell's.
        env | genv | */env | */genv) in_env=1; (( sets )) && sets=2 runner=env ;;   # in_env after a word that isn't known here, too
        exec | sudo | doas | nohup | setsid | caffeinate | nice | stdbuf | timeout | xargs | xcrun | */time | */sudo | */doas | */nohup | */setsid | */caffeinate | */nice | */stdbuf | */timeout | */xargs | */xcrun) (( sets )) && sets=2 runner=${words[k]##*/} ;;
        shift)
          (( sets == 1 && ${#counts[@]} )) || break
          [[ ${words[k+1]:-} =~ ^[1-9]$ ]] || words[k+1]=1
          args=("${args[@]:words[k+1]}"); name_args 1; break ;;
        rm | mv | mkdir | */rm | */mv | */mkdir) (( sets )) && { [[ ${words[k]} != *mv ]] || note_twin "${words[@]:k+1}"; [[ ${words[k]} == *mkdir ]] || judge_hooks "${words[k]##*/}" "${words[@]:k+1}"; touch_folders "${words[k]##*/}" "${words[@]:k+1}"; break; } ;;
        cd | pushd)
          (( sets == 1 && ! (cautious && (k || ! first)) )) || { sets=0; continue; }   # `env cd` moves nothing, nor does `command cd` in zsh
          [[ ${words[k]} == cd ]] || pushed+=$'\035'$here
          for (( k++; k < ${#words[@]}; k++ )); do
            [[ ${words[k]} != -?* ]] || continue
            [[ -n ${words[k+1]:-} && ${words[k]} == *[\$\`]* ]] || break
            fill "${raw[k]}"   # an empty one without quotes is no word
            [[ ${raw[k]} == "$loose"* && -z ${filled//[${loose}[:space:]]/} ]] || { (( doubting )) && { may_be_none "$filled" || may_be_missing "${raw[k]}"; }; } || break
          done
          if (( k < ${#words[@]} )); then known "${words[k]}"; else filled=\~; fi   # no word is the home folder,
          if (( doubting )) && [[ ${raw[k]:-} == "$loose"* && $filled == *[[:space:]]* && $filled == *\$* ]]; then   # `O="$F ../main"; cd $O`
            given=(); cut_blanks "$filled"
            for each in "${given[@]}"; do filled=$each; [[ $each == -?* ]] || may_be_none "$loose$each" || break; done
          fi
          [[ -n $filled || ${raw[k]} != "$loose"* ]] || filled=\~                     # and so is an empty one without quotes
          change_folder "$joined" "$sure" "$filled"; break ;;
        popd)
          (( sets == 1 && ! (cautious && (k || ! first)) )) && [[ -n $pushed ]] || { sets=0; continue; }
          left=${pushed##*$'\035'} pushed=${pushed%$'\035'*}
          change_folder "$joined" "$sure" -; break ;;
        git | */git) judge_git "$joined" "$sure" "${raw[@]:k+1}"; break ;;
        git-* | */git-*)   # a command of git as a program of its own. A word of another program may be the path of one.
          each=${words[k]##*/} each=${each#git-}
          [[ $sets == 0 && ( $k == 0 || ! ${words[k-1]} =~ ^-(exec|ok)(dir)?$ ) ]] || judge_git "$joined" "$sure" "$each" "${raw[@]:k+1}"
          sets=0 ;;
        gh | */gh)
          (( ! ${#aliases[@]} )) || use_alias "$here" "gh ${words[k+1]:-}" "${words[@]:k+2}"
          (( cautious && ! reacts )) || judge_api "${raw[@]:k+1}"
          case "${words[*]:k+1:2}" in
            'repo clone' | 'repo fork' | 'repo create' | 'repo new')
              given=(); for each in "${raw[@]:k+3}"; do fill "$each"; cut_word "$filled"; done
              printf -v each '%s\037' '' ${given[@]+"${given[@]}"}
              if [[ ${words[k+2]} == clone ]]; then new_clone "$here" ${given[@]+"${given[@]}"}
              # A new repo has no commit yet, but for one that starts with some.
              elif [[ " ${given[*]:-} " =~ \ (--clone(=true)?|-c)\  && ( ${words[k+2]} == fork || " ${given[*]} " =~ \ (-p|(--template|--add-readme)[\ =]) ) ]]; then
                other_clone "$here" "${given[@]}"
              elif [[ $each =~ $'\037--push'(=true)?$'\037' ]]; then
                only_refuses judge_first_push "${given[@]}" || deny "$could_not_read"
              fi ;;
            'alias set')
              given=(); for each in "${words[@]:k+3}"; do known "$each"; [[ $filled == -* ]] || given+=("${filled#!}"); done
              for each in "${given[@]:1}"; do
                judge_alias "$each"; judge_alias "gh $each"
                aliases+=("gh ${given[0]}=alias_of_gh() { gh $each \"\$@\"; $each \"\$@\"; }; alias_of_gh")   # gh fills in a $1, as a function does
              done ;;
            'config set') for each in "${words[@]:k+3}"; do known "$each"; hold "$filled"; done ;;
          esac
          (( cautious )) || judge_gh "${raw[@]:k+1}"   # the second reading fills in too little to see an --auto
          sets=0 ;;
        scalar | */scalar)   # its -C and -c take the next word, and its repo is in src
          reached=$here
          while [[ ${words[k+1]:-} == [-\$\`]* ]]; do
            [[ ${words[k+1]} != -C ]] || folder "$here" "${words[k+2]:-}"
            [[ ${words[k+1]} != -[cC] ]] || (( k++ ))
            (( ++k ))
          done
          [[ ${words[k+1]:-} != clone ]] || other_clone "$reached" "${words[@]:k+2}"; break ;;
        curl | */curl)
          given=()   # a variable without quotes may hold several words
          for (( k++; k < ${#words[@]}; k++ )); do
            if [[ ${raw[k]} == "$loose\$"* && ${raw[k]} =~ ^.\$([A-Za-z0-9_]+|\{[A-Za-z0-9_]+[^{}]*\})$ ]]; then fill "${raw[k]}"; cut_word "$filled"
            else given+=("${words[k]}"); fi
          done
          judge_curl "${given[@]}"; break ;;
        eval) [[ ${words[k+1]:-} == -- ]] && (( k++ )); fill_outer "${words[*]:k+1}"; inside=0 judge_text "$filled" eval; break ;;   # its `cd` stays
        trap) (( sets )) && { [[ ${words[k+1]:-} == -- ]] && (( k++ )); fill_outer "${words[k+1]:-}"; judge_inside "$filled"; skips_hooks=$exported; break; } ;;
        printf)   # with -v it sets a variable
          (( sets )) || continue
          if (( (adds || follows) && sets == 1 )) && [[ ${words[k+1]:-} == -v* ]]; then
            given=("${words[@]:k+1}"); [[ ${given[0]} != -v ]] || given=("${given[@]:1}")
            was=$lookups split=(); for each in "${given[@]:1}"; do known "$each"; [[ $each$'\037'${split[*]:-} == $'--\037' ]] || split+=("$filled"); done
            known "${given[0]#-v}"; name=$filled lookups=$was whole='^([^%\]|\\n|%-?[0-9]{0,2}(\.[0-9]{1,2})?[bqs])*$'
            [[ ! $name =~ ^($hook_names) ]] || stays_hooked
            (( adds )) || split[0]=${split[0]//%q/%s}   # with the elements it only follows one of them, and %q would put a backslash in front of its signs
            if [[ ! $name =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then :
            elif [[ ${split[0]:-%} =~ $whole ]] && printf -v each -- "${split[@]}"; then
              (( adds )) || [[ $each == *'${(element)'* ]] || break
              was=set_$name was=${!was:-}
              [[ $was != $'\035'* ]] || each=$'\035'$each$'\035'${was#?*$'\035'}   # the first word of an array
              set_variable "$name=$each"
            elif (( adds )); then lose "set_$name"; fi
          fi
          break ;;
        echo | man | grep | rg | which | type) (( sets )) && break ;;   # a `git` after these is text
        watch | ssh | parallel | */watch | */ssh | */parallel)   # a command can be one of their words, or all of them together
          (( k < 2 )) || ! only_watches "${words[@]:0:k+1}" || continue
          given=() was='' ; local called=0 from=0 host='' there=() outside=$on_host takes='^-[BbcDEeFIiJLlmOopQRSWw]$'
          # For ssh the first word is the host, and for an element the command starts behind it. `-vp 22` is `-v -p 22`.
          [[ ${words[k]} != *ssh ]] || called=-1 takes='^-[1246AaCfGgKkMNnqsTtVvXxYyZ]*[BbcDEeFIiJLlmOoPpQRSWw]$'
          for each in "${words[@]:k+1}"; do
            known "$each"
            [[ $filled != :::* || $called != 0 ]] || continue   # `parallel ::: <command>`
            if [[ $filled =~ ^$changed ]]; then   # in front it is the command
              [[ $called != 0 || ${may_run:-} == lines || $was =~ $takes ]] || deny "$changed_text"
              filled=_
            fi
            [[ $filled == -* || $was =~ $takes || ( $filled == [0-9]* && $called != -1 ) ]] || (( ++called || ! elements )) || { host=$filled was='' from=${#given[@]}; continue; }
            if (( ! ${#there[@]} )) && [[ $filled == -* || $was =~ $takes ]]; then :   # an option of ssh works here
            elif [[ -z $host ]]; then host=$filled
            else there+=("$filled"); fi
            was=$filled given+=("$filled")
          done
          whole=${given[*]:from}
          was=''; if [[ ${words[k]} == *ssh && ! $host =~ $this_machine ]]; then was=1; else there=(); fi
          judge_words "$here" "${words[k]##*/}" "${given[@]:0:${#given[@]}-${#there[@]}}"
          (( ! ${#there[@]} )) || { on_host=1; judge_words "$here" ssh "${there[@]}"; }
          judge_apart "$whole"; on_host=$outside far=$was; break ;;
        sh | bash | zsh | dash | ksh | fish | */sh | */bash | */zsh | */dash | */ksh | */fish)
          given=() runs=-   # the `-c`: the string behind it is the first word that is no option and no value of `-o`
          for (( k++; k < ${#words[@]}; k++ )); do
            if [[ ${words[k]} =~ ^-[a-zA-Z]*c[a-zA-Z]*$ ]]; then given=("${words[k]}") runs=''
            elif (( ${#given[@]} )) && [[ ${words[k]} != [-+]* && ${words[k-1]} != [-+]*[oO] ]]; then fill_outer "${words[k]}"; judge_inside "$filled"; break
            elif [[ $runs == - && ${words[k]} != [-+]* ]]; then runs=${words[k]}; fi
          done
          break ;;
        *[\$\`]*)
          # A command in a variable, or named by a substitution: a shell cuts the value at spaces and reads no quotes in it.
          if (( cautious )) && [[ ${words[k]} != \$* || ${words[k]} == *=* ]]; then [[ ${words[k]} == *=* ]] || sets=0; continue; fi
          known "${words[k]}"
          # Behind a program that isn't known here, a word that is git itself counts as when it's written out.
          if (( ! sets )) && [[ -z $in_env && ! ${words[k ? k-1 : 0]} =~ ^-(exec|ok)(dir)?$ ]]; then
            [[ ! $filled =~ ^(.*/)?git$ ]] || { words[k]=git k=$((k - 1)); }
            continue
          fi
          # Behind env, an element of plain variables is one of them.
          if [[ -n $in_env && $filled == '${(element)'*[}] ]] && only_sets "$filled" "${raw[k]}"; then words[k]=x= k=$((k - 1)); continue; fi
          # Not in a text that may be no script, but for one element alone. With a name behind its folder, it is that program.
          [[ ${words[${#words[@]}-1]} == ']]' || ! $filled =~ $flagged || ( $elements == 1 && $filled =~ /[A-Za-z0-9_.+-]+$ && ( ${raw[k]} != "$loose"* || ! $filled =~ $blank ) ) ||
            ( ${may_run:-} == lines && $cmd != *zsh* && ! $filled =~ ^[$][{][\(]element[^{}]*[}]$ ) ]] || deny "$flagged_text"
          if [[ $filled =~ $changed && ${may_run:-} != lines && ${words[${#words[@]}-1]} != ']]' && ! $filled =~ [\)\`][^\)\`]*/[^\)\`]*$ ]]; then   # not a test, nor a path
            if [[ $runner == timeout && ${raw[k]} != "$loose"* ]]; then runner=''; continue; fi   # how long
            # `./tool-$X` is a tool, unless its start may be that of a name such as git.
            [[ $filled =~ ^([^\(\`]*/)?([^\(\`/\$]+)$changed && ${BASH_REMATCH[2]} != git-* && " $starts " != *" ${BASH_REMATCH[2]}"* ]] || deny "$changed_text"
          fi
          if [[ $filled == [\$\`]*/* ]]; then   # `"$(mktemp -d)/g"`
            each=$filled; stands_for "$each"
            if [[ -n $filled ]]; then words[k]=$filled k=$((k - 1)); continue; fi
            filled=$each
          fi
          if [[ $filled == "${words[k]}" ]]; then   # only a run would tell
            sets=0 runner=''
            # `$VENV/bin/python` is a program, unless VENV has a `=`.
            [[ $bare != [!-]* || $bare == *=* ]] || may_name "${words[*]:k+1}" || in_env=''
            continue
          fi
          (( ++judged <= 200 )) || give_up
          # Not at a blank inside a $( ). Any other value is only cut: a shell works out no {a,b} that a variable holds.
          if [[ $filled == *'$('* || $filled == *'${'* || $filled == *\`* ]]; then given=(); cut_word "$loose$filled"; split=("${given[@]}")
          else read -ra split <<<"${filled//$'\036'/ }"; fi
          words=("${split[@]}" "${words[@]:k+1}") raw=("${split[@]}" "${raw[@]:k+1}") k=-1 first=0 bare=$was   # it may be the value of the option before it
          (( ${#words[@]} <= 5000 )) || give_up
          [[ ${words[0]:-} == \$* ]] && sets=0 ;;
        *)
          if (( sets )) || [[ -n $in_env || ${words[k]} == */* ]]; then
            stands_for "${words[k]}"
            if [[ -n $filled ]]; then words[k]=$filled k=$((k - 1)); continue; fi
          fi
          (( ! sets )) || [[ ! ${words[k]##*/} =~ ^(chmod|unlink|trash|truncate|find)$ ]] || judge_hooks "${words[k]##*/}" "${words[@]:k+1}"
          if (( sets )) && [[ ${words[k]} =~ ^(source|[.]|.*/.*)$ ]]; then
            runs=${words[k]}; [[ $runs == */* ]] || { runs=${words[k+1]:--}; for each in $switch_texts; do ! is_exported "$each" || ! is_written "$runs" || skips_hooks=2; done; }
          fi
          (( ! aside )) || break
          (( ! sets )) || [[ ${words[k]##*/} != ln ]] || note_link "${words[@]:k+1}"
          (( ! sets )) || [[ ! ${words[k]##*/} =~ ^(ln|cp|install|ditto|rsync|dd|cat|hash)$ ]] || note_twin "${words[@]:k+1}"
          (( ! sets )) || [[ ! ${words[k]##*/} =~ $takes_command ]] || judge_words "$here" "${words[k]##*/}" "${words[@]:k+1}"; sets=0 ;;
      esac
    done
    if [[ -n $runs && -n $hooked_text && $skips_hooks$cleared != 00 ]] && is_written "$runs"; then (( skips_hooks )) || stays_hooked; deny "$skipped_hooks"; fi
  done
  return "$status"
}
# Whether a shell that runs $1 may read a text of this command: its input, or a file whose name stands in the command twice. hooked_text is
# 1 once such a text has a command of git that starts hooks, and switch_texts holds the switches that a text sets.
hooked_text='' switch_texts=''
is_written() { [[ $1 == - || $anywhere == *"${1##*/}"*"${1##*/}"* ]]; }
# Whether each word of the array that the element $1 is from sets a variable that starts no program and that git doesn't read.
# Only for an element alone, because `${e[$i]##*=}` leaves another word. When $2, the element as written, stands without quotes,
# each piece between the blanks of a word has to be one.
only_sets() {
  local each words=() name=${1#*\)} alone='^[$][{][(]element[)][A-Za-z0-9_]+[}]?\[[^][]*(\[[^][]*\][^][]*)*\][}]?$'
  name=${name%%[^A-Za-z0-9_]*}
  [[ $1 =~ $alone ]] && ! may_hold "$1" '-.*|git_.*' && [[ $known_arrays == *" $name "* ]] || return
  for each in "${turns[@]}"; do
    [[ $each == "set_$name="* ]] || continue
    each=${each#*=?}; [[ $2 != "$loose"* ]] || each=${each//$blank/$'\035'}
    IFS=$'\035' read -ra words <<<"$each"
    [[ -z $within || $each != *[\;\&\|\(\)\`]* ]] || return   # there a shell reads the word again
    for each in "${words[@]}"; do [[ ( -z $each && $2 == "$loose"* ) || ${each#"$loose"} =~ ^[A-Za-z_][A-Za-z0-9_]*= && ! ${each#"$loose"} =~ $holds_command|^(PATH=|GIT_) ]] || return; done
  done
}
# The words that a function is called with, and those of the functions around it: name_args sets $1 to $9 to them, or, with
# a 0, to nothing that is known.
args=() callers=() counts=() switches=()
# Whether the words $@ end in a `gh run watch`, which only reads.
only_watches() {
  local IFS=$'\037' repo=$'(\037(-R\037?|--repo[\037=])[^\037]+)*'
  [[ $'\037'"$*" =~ $'\037'([^$'\037']*/)?gh$repo$'\037'run$repo$'\037'watch$ ]]
}
all_args='^([A-Za-z_][A-Za-z0-9_]*=)?\$\{?([@*]|argv(\[[@*]\])?)(:[1-9])?\}?$'
name_args() {
  local n
  for n in 1 2 3 4 5 6 7 8 9; do if (( $1 )); then printf -v "set_$n" %s "${args[n-1]:-}"; else unset "set_$n"; fi; done
}
# Notes that the last of the words, a file, is git, gh, curl or a shell under another name, when one of the others is.
twins=()
note_twin() {
  local each name
  (( $# > 1 )) || return 0
  for each in "${@:1:$#-1}"; do
    known "$each"; name=${filled##*[/=]}
    stands_for "$name"
    [[ -z $filled ]] || name=$filled
    [[ ! $name =~ ^$stand_in$ ]] || { known "${!#}"; twins+=("${filled##*[/=]}=$name"); }
  done
}
# Puts in filled which of those programs the word $1 stands for, by a link or a copy that the command makes or by a link
# that is there. Empty when it stands for none.
stands_for() {
  local each reached target=''
  for each in "${twins[@]}"; do [[ ${1##*/} != "${each%%=*}" ]] || target=${each#*=}; done
  if [[ -z $target && $1 == */* ]]; then
    folder "$here" "$1"
    if [[ -L $reached ]]; then target=$(readlink "$reached"); target=${target##*/}; [[ $target =~ ^$stand_in$ ]] || target=''; fi
  fi
  filled=$target
}
judged=0   # texts and variables read: those that name each other have no end
# judge_text <text> [lines|eval]: one that can't be read to its end is denied. With `lines`, one with a quote or a
# parenthesis that never closes is judged line by line instead: it may be no shell script at all, such as Python in a
# heredoc. With `eval`, the value of a variable in it may set another one.
judge_text() {
  local text line status given may_run=${2:-}
  (( ++judged <= 200 )) || give_up
  # The outer shell fills in no \033.
  if (( cautious )); then given=("$1"); else fill_text "$1"; fi
  [[ $may_run == lines || ! ${given[0]} =~ $starts_changed ]] || deny "$changed_text"
  # When the time is up, a `tr` that is still at work would print that nobody reads its text.
  text=$(tr '\033\036' '$\n' <<<"${given[0]}" 2>/dev/null) || broken "$no_program"
  # In a text, `gh pr merge <n>` has a placeholder, which a shell would take for a file to read and one to write.
  [[ ${2:-} != lines || $text != *'merge <'* ]] || text=$(sed -E 's/(merge )<[[:alnum:]_#-]+>/\1N/g' <<<"$text")
  judge "$text"; status=$?
  case $status in 0) return ;; 3) needs_reading "$text" || calls_github "$typed" || return 0 ;; *) names_one "$text" || return 0 ;; esac   # 3: too long
  [[ $status != 3 ]] || give_up 'more than 100 parts, or 5000 words'
  [[ ${2:-} == lines && $status == 4 ]] || give_up unread
  text=$(joined "$text" | LC_ALL=C awk '{ bare = $0; gsub(/["\047\\]/, "", bare) }
    bare ~ /git.*(commit|am|citool|quiltimport|cherry-pick|revert|push|send-pack|remote-(http|ftp|ext|fd)|replay|fast-import|history|--con|--sk|--no-v|core\.[Hh]ooks[Pp]ath)|(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-].*)?[^[:alnum:]_-]merge|curl|(^|[^[:alnum:]_.-])gh([^[:alnum:]_.-].*)?reactions|env.*-(.*[S$`]|-.*s)/')
  while IFS= read -r line; do
    (( ++judged <= 200 )) || give_up
    judge "$line" && continue
    case $? in 4) ;; 3) ! needs_reading "$line" || give_up 'more than 100 parts, or 5000 words' ;; *) ! names_one "$line" || give_up unread ;; esac
  done <<<"$text"
}
# For text that a shell of its own runs: a `cd` and an `export` in it end with it. exported is what skips_hooks is at its end.
judge_inside() {
  local inside=1 here=$here left=$left pushed=$pushed cd_in=$cd_in cd_from=$cd_from cd_gone=$cd_gone cd_past=$cd_past astray=$astray skips_hooks=$skips_hooks exported_names=$exported_names
  judge_text "$@"
  exported=$skips_hooks
}
# For text that runs elsewhere, or may only be written to a file: a checkout in it moves nothing outside it.
judge_apart() {
  local count=${#moved_to[@]}
  judge_inside "$@"
  moved_trees=("${moved_trees[@]:0:count}") moved_to=("${moved_to[@]:0:count}") moved_in=("${moved_in[@]:0:count}") moved_by=("${moved_by[@]:0:count}") moved_dash=("${moved_dash[@]:0:count}")
}

# Set behind an `ssh` to another machine: the repos there aren't the ones here, so what is checked out here says nothing about them.
on_host='' this_machine='^(ssh://)?([^@]*@)?(localhost|127\.0\.0\.1|\[?::1]?)(:[0-9]+)?/?$'
here=$cwd left=$cwd pushed='' inside=1 chain='' cd_in='' cd_from='' cd_gone=0 cd_past='' cd_note='' solid=$cwd astray='' dash=''
not_there=" isn't there yet, so the guard judged the one around or before it. Make it in a command of its own first."
in_clone=" The command clones a repo, so the guard took this folder for the clone, on its default branch. Make your own branch in it first."
in_an_array=" The guard can't tell which folder of an array this is, so it took it to be on main. Write out the path, or loop over the folders themselves: for d in ../a ../b; do git -C \"\$d\" commit -m x; done."
unknown_folder=" The guard can't tell which folder this command means, so it judged the one before it. Write out the folder's path."
# What is left of a variable when only zsh can tell its value: ${(L)A}, ${:-x}, ${${A}:l}, ${A:r}, and bash's
# ${A@L} and ${A,}. Not one that operate works out.
flagged='[$][{]([(:$"]|[A-Za-z_][A-Za-z0-9_]*(@[A-Za-z]|:([a-gi-km-su-zA-Z&]|[hltu][^}])|[,^][^,^]|(,,|\^\^)[^}]))'
element_text="The guard can't tell which word of an array this is, and it stands where a command, a branch, a flag, a label or an address is named. Write that word out, or loop over the words themselves: for b in feature/x feature/y; do git push origin \"\$b\"; done."
flagged_text="The guard can't tell what this expansion gives (a flag or a modifier such as \${(L)A} or \${A:r}), and it stands where a command, a branch or a flag is named. Write that word out."
changed=$'(`|\\$[({])\002'   # a substitution that prints a changed text
starts_changed=$'(^|[;&|({\n\036])[[:space:]]*'$changed   # as the first word of a command
starts='git- gh curl bash zsh dash ksh fish sh source eval exec env sudo'
changed_text="This hands a shell a text that another program changes first, such as base64, rev or sed, so the guard can't tell what runs. Write the commands out."
could_not_read="The guard could not read this command to its end, so it can't tell what it commits, pushes or changes on GitHub. Split a command that holds more than 100 others, where a '\$( )' counts for two, or more than 5000 words, run that part on its own, and put long text in a file with the Write tool."
env_string="The guard doesn't read the string of 'env -S', which env cuts into words by rules of its own. Write the command out without -S."
# Prints the command with each text in the place of the `source` or the `eval` that runs it, when the text has a function in it: a
# heredoc for a file, and a string in quotes. The functions of such a text stay for the commands behind it. A text that lands in a
# string this way may not be readable any more. Then only the command as written counts.
with_functions() {
  LC_ALL=C awk '
    function base(s) { gsub(/["\047]/, "", s); sub(/^.*\//, "", s); return s }
    function defines(s) { return s ~ /(^|[ \t\n;&|({])(function[ \t]+[A-Za-z_][^ \t(]*|[A-Za-z_][^ \t\n;&|()$`"\047]*[ \t]*\([ \t]*\))[ \t\n]*[{(]/ }
    # Adds to t what the line s has of a string that the quote q ends. Gives 1 at that quote, with what stands behind it in rest.
    function unquoted(s,   c) {
      while (match(s, q == "\"" ? "[\"\\\\]" : q)) {
        if (substr(s, RSTART, 1) == q) { t = t substr(s, 1, RSTART - 1); rest = substr(s, RSTART + 1); return 1 }
        c = substr(s, RSTART + 1, 1); t = t substr(s, 1, RSTART - (c ~ /["$`\\]/)) c; s = substr(s, RSTART + 2)
      }
      t = t s "\n"; return 0
    }
    { all = all $0 "\n" }
    END {
      n = split(all, line, "\n"); start = "(^|[;&|({]|(^|[ \t;])(if|then|elif|else|while|until|do|time|!)[ \t])[ \t]*((command|builtin)[ \t]+)*"
      sourced = "(source|[.])[ \t]+(\"[^\"]*\"|\047[^\047]*\047|[$][(][^()]*[)]|[^ \t;&|)\"\047])+"
      for (i = 1; i < n; i++) {
        s = line[i]
        for (read = ""; match(s, start "(" sourced "|eval[ \t]+[\"\047])"); ) {
          front = name = substr(s, RSTART, RLENGTH); before = substr(s, 1, RSTART - 1); s = substr(s, RSTART + RLENGTH); body = ""
          if (front ~ /eval[ \t]+["\047]$/) {   # its string may go over several lines
            q = substr(front, length(front)); t = ""
            for (k = i; !(ends = unquoted(k == i ? s : line[k])) && k + 1 < n; k++);
            if (ends && defines(t)) { body = t; s = rest; i = k }
          } else { sub(/^.*(source|[.])[ \t]+/, "", name); body = text[base(name)] }
          if (body != "") { sub(/(source|[.]|eval)[ \t]+.*$/, "", front); front = front "\n" body "\n:" }
          read = read before front
        }
        print read s
        if (match(line[i], /<<-?[ \t]*["\047\\]?[A-Za-z_][A-Za-z0-9_]*/)) {
          stop = substr(line[i], RSTART, RLENGTH); plain = stop !~ /["\047\\]/; sub(/^<<-?[ \t]*["\047\\]?/, "", stop)
          for (k = i + 1; k < n && !(stop in none); k++) { bare = line[k]; sub(/^\t+/, "", bare); if (bare == stop) break }
          if (k >= n || stop in none) { none[stop]; continue }   # `1<<n` and `<<<word` have no such line
          to = line[i]; behind = substr(to, index(to, "<<")); body = ""; split("", files)
          for (; match(to, /(>[|]?|tee([ \t]+-a)?)[ \t]*[^ \t;&|<>]+/); to = substr(to, RSTART + RLENGTH)) {   # any file of the line may get the text
            file = substr(to, RSTART, RLENGTH); sub(/^(>[|]?|tee([ \t]+-a)?)[ \t]*/, "", file); files[base(file)]
          }
          for (i++; i < n; i++) { print line[i]; bare = line[i]; sub(/^\t+/, "", bare); if (bare == stop) break; body = body line[i] "\n" }
          if (plain) { gsub(/\\[$]/, "$", body); gsub(/\\`/, "`", body) }   # the shell fills in the rest of it
          if (!defines(body)) continue
          for (file in files) text[file] = text[file] body
          for (s = behind; match(s, start sourced); s = substr(s, RSTART + RLENGTH)) {   # `cat >f <<E && . f && p`
            name = substr(s, RSTART, RLENGTH); sub(/^.*(source|[.])[ \t]+/, "", name)
            if (base(name) in files) print body ":" substr(s, RSTART + RLENGTH)
          }
        }
      }
    }'
}
# The hook is stopped after 10 s. The settings then block the command and nobody learns why, so the judging gets 7 s, and
# its readings run at the same time. answer_of prints what one of them says. Each pass is a process group of its own, so
# that a TERM ends all that it started. The limit of 8 s of processor time is for a guard that is killed and can't send one.
# An answer ends with a \001, which is missing when it was too slow or when bash gave up on it. The end of a process can
# interrupt a `printf` of the shell that started it and cut its text off, so each answer is printed by a process of its own.
# later: the sixth and the seventh reading, and the text with the functions of a file in it, let the rest go first where one processor
# has to do for all. The time is a limit like the others.
later() { sh -c 'exec renice -n 10 "$PPID"' >/dev/null; }
answer_of() {
  exec 3>&1 2>/dev/null; in_reading=$'\001'   # bash 3.2 may say that a group can't be made, although it is there
  trap '[[ -n $finished ]] || broken "$no_program"' EXIT
  ulimit -t 8; set -m
  (( ! adds && ! follows )) || later
  trap 'finished=1; kill -9 -$!; exit' TERM
  (( ! elements )) || { flagged_text=$element_text; look_at_arrays; } 2>&1   # what bash says there is a part of the answer, too
  (( ! elements || ! from_zero || stays )) || { printf '\001'; exit 0; }   # no element stays, so it reads what the fourth reads
  for text in "$cmd" "$inlined"; do [[ $text == "$cmd" ]] || (( adds || follows )) || later; for linked in 0 1; do
    (
      exec 2>&1   # an error of bash is a part of the answer, so that it shows only when somebody takes the answer
      trap '[[ $?$finished != 01 ]] || (printf "\001")' EXIT
      judge "$text" || { [[ $? != 3 ]] || give_up 'more than 100 parts, or 5000 words'; [[ $text != "$cmd" ]] || ! { names_one "$cmd" || writes_github; } || deny "$could_not_read"; }   # 3: too long
      (( linked || ! met )) || exit 5
      [[ $text == "$inlined" ]] || exit 6
      exit 0
    ) &
    wait $!; case $? in 5) ;; 6) break ;; *) break 2 ;; esac
  done; done
  finished=1
}
inlined=$cmd starts_text='(^|[[:space:];&|({])(source|\.|eval)[[:space:]]' has_function='(\(\)|function[[:space:]])'
[[ ! $cmd =~ $starts_text || ! $cmd =~ $has_function ]] || ! { near_hooks "$anywhere" || may_name "$cmd" || calls_github "$typed"; } || inlined=$(with_functions <<<"$cmd")
# What the third reading may read in another way: a `:+`, a default behind an array, a `[1]`, an array that the command
# fills, an `echo` further on in a substitution, a `#` with a variable in its pattern, an operator with braces in its word,
# and a word that may be none beside a command that moves HEAD or names a folder.
may_be_empty="[[:space:]]([\$\`]|\"\\\$(@|\\{@|\\{[A-Za-z0-9_]+\\[@))" moves='(checkout|switch|rebase|symbolic-ref|bisect|stash)'
either='\$\{([A-Za-z0-9_]+(#[^{}]*\$|[^{}]*\$\{)|[^{}]*(\+|[]@*#?!$]:?[-=]|\[[1-9][0-9]*\]))|[A-Za-z0-9_]\+?=\(|(\$\(|`)([^()`]|\(([^()]|\([^()]*\))*\))+(echo|printf)[[:space:]<>]'"|$moves.*$may_be_empty|$may_be_empty.*$moves|(-C|cd|pushd|branch)([[:space:]<>]([^;&|]|[<>]&)*)?$may_be_empty"
by_name='(declare|typeset|local)[[:space:]]+([-+][A-Za-z]+[[:space:]]+)*-[A-Za-z]*n[A-Za-z]*[[:space:]]'   # a name for another variable
an_element='\$\{?(\(z\)|[=~^!])*[A-Za-z_][A-Za-z0-9_]*\[([^]@*]|[@*]\]([^}+]|$))'
fills="[\$][{]?($shell_fills)([^A-Za-z0-9_]|\$)|"'(^|[^A-Za-z0-9_])(mapfile|readarray|set[[:space:]]+[-+][A-Za-z]*A|printf[[:space:]]+-v[[:space:]]*["'\'']?[A-Za-z_][A-Za-z0-9_]*\[|(read|unset)[[:space:]<>]'$'([^\n]*[[:space:]])?[$]?["\']?(-[A-Za-z{,]*[aA]|[A-Za-z_][A-Za-z0-9_]*\\[)|["\'][A-Za-z_][A-Za-z0-9_]*\\+?=\\()|=["\']\\(' a_slice='\$\{[A-Za-z0-9_]+:[[:space:]0-9$(-]'
adds_to="$by_name"'|GIT_[^;]*([&|]|<<|>>)=|printf[[:space:]]+-v|(\$\(|`)[^`]*(echo|printf|which|type|command|show-toplevel)([[:blank:]<>][^`]*)?(2>|<|>&|'$'\t'')|(nocorrect|repeat|read)[[:space:]<>].*-[A-Za-z{,]*A|[]][+]?=.*[$`]|[$]([{][~^]*(=|\([@A-Za-z]*[fsz])|[~^]*=)|(^|[^"])[$][{][A-Za-z0-9_]+\[@'
# Each is looked for in the text as typed, and once more as a shell reads it: `re""ad` is a `read`.
for reading in 1 2 3 4 5 6 7; do
  cautious=$(( reading == 2 )) doubting=$(( reading == 3 )) elements=$(( reading == 4 || reading == 5 || reading == 7 )) from_zero=$(( reading == 3 || reading == 5 )) adds=$(( reading == 6 )) follows=$(( reading == 7 ))
  (( ! adds )) || tr '\n' ' ' <<<"$anywhere" | grep -Eq -- "$adds_to" || continue
  # The seventh runs beside the sixth, where the fourth runs or the command has a second name.
  (( ! follows )) || { [[ -n ${readings[9]:-} ]] && { [[ -n ${readings[7]:-} ]] || grep -Eq -- "$by_name" <<<"$anywhere"; }; } || continue
  (( reading != 5 )) || [[ $anywhere =~ [A-Za-z0-9_]\[[1-9] ]] || continue
  (( ! elements || follows )) || [[ $anywhere =~ $fills || ( $anywhere == *'=('* && $anywhere == *break* ) || $anywhere == *']='* || $anywhere == *']+='* || $anywhere =~ $an_element || ( $anywhere == *'=('* && $anywhere =~ $a_slice ) ]] || continue
  (( ! cautious )) || [[ $anywhere == *[\$\`{*?[]* || $anywhere == *for* || $anywhere == *cd* || $anywhere == *pushd* || $anywhere == *popd* ]] || continue   # both read it alike
  (( ! doubting )) || [[ $anywhere == *clone* || $anywhere == *submodule*add* || $anywhere == *repo*fork* ]] ||
    { [[ $cmd == *[\$\`]* ]] && { tr '\n' ' ' <<<"$cmd" | grep -Eq "$either" || { [[ $bare != "$cmd" ]] && tr '\n' ' ' <<<"$bare" | grep -Eq "$either"; }; }; } || continue
  eval "exec $((reading + 3))< <(answer_of)"; readings[reading+3]=$!   # 3 is taken
done
# too_long: what a command gets that is too long for the guard. It is refused first. When the same session comes within half an hour
# with the same command or a shorter one, which counts as a part of it, that is refused once more, and then it runs. A command with
# the words that the guard looks for, such as a commit, a push, a merge, a hook or a call to GitHub, never runs: it may do what only
# the owner may do, and nothing has read it. Each step is a line in the history, in ~/.claude/long-commands for the installed guard.
# It isn't in hooks/, because home-guard starts this hook too and refuses writes there. Without that folder, and when nothing can be
# written there, the command stays refused. This is for a while: review/long-commands shows the cases, and its header says more.
too_long() {
  local folder=${BASH_SOURCE[0]%/*}/../long-commands step named=false limit='7 seconds'
  if [[ $late != 1 ]]; then limit=${late#*(limit: }; limit=${limit%%)*}; elif (( SECONDS < 7 )); then limit='bash stopped reading it'; fi
  [[ -d $folder && -w $folder ]] || deny "$could_not_read"
  ! needs_reading || named=true
  step=$({ jq -c . <<<"$input"; [[ ! -e $folder/history.jsonl ]] || tail -c 2000000 "$folder/history.jsonl"; } | jq -Rnc --argjson named "$named" --arg limit "$limit" '
    (input | fromjson) as $i | $i.tool_input.command as $c
    | [inputs | fromjson? | objects | select(.session == $i.session_id and .agent == $i.agent_id and .at > now - 1800)] as $old
    | ([$old[] | select(.command == $c)] | last) as $same | ([$old[] | select(.answer != "ran" and (.command | length) > ($c | length))] | last) as $longer
    | {answer: (if ($same or $longer | not) then "split" elif $named then "blocked" elif $same and $same.answer != "split" then "ran" else "again" end),
       at: (now | floor), case: (($same // $longer).case // $i.tool_use_id // (now | tostring)), call: $i.tool_use_id, session: $i.session_id, agent: $i.agent_id,
       folder: $i.cwd, limit: $limit, named: $named, command: $c}')
  [[ $step == '{"answer":"'* ]] && (umask 077; printf '%s\n' "$step" >>"$folder/history.jsonl") || deny "$could_not_read"
  case $step in
    '{"answer":"ran"'*) exit 0 ;;
    '{"answer":"again"'*) deny "This is still too long for the guard. Break it down if you can: run each part on its own, and put long text in a file with the Write tool. If that isn't possible, run exactly this command once more: then it runs, and the owner reads about it later." ;;
    '{"answer":"blocked"'*) deny "This is still too long for the guard, and it has words of a commit, a push, a merge, a git hook or a call to GitHub. So it stays blocked, because the guard can't tell whether it does what only the owner may do. Break it down, or put a long text that only mentions this in a file with the Write tool. If neither is possible, give the command to the user." ;;
    *) deny "$could_not_read" ;;
  esac
}
late='' collects=1
for each in "${!readings[@]}"; do   # the first refusal counts, also one behind a reading that is still at work when the time is up
  take_answer "$each" $(( SECONDS < 7 ? 7 - SECONDS : 1 )) || { late=1; kill "${readings[@]}" 2>/dev/null; }
done
[[ -z $late ]] || too_long
exit 0
}
{ # When bash 3.2 can't start a process here, it leaves the whole command around it, which is this brace.
  exec 4< <(guard); readings[4]=$!
  take_answer 4 || broken "bash stopped before its end"
  exit 0
}

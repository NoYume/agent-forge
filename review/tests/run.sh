#!/usr/bin/env bash
# Run every case in cases.tsv against the guard and report the ones that disagree.
# GUARD picks the script under test; the default is the copy in this checkout.
set -euo pipefail
# GitHub's runner ignores this signal. A command that writes to a reader that stopped early then prints an error.
trap '' PIPE

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
guard=${GUARD:-$here/../git-guard.sh}
source "$here/groups.sh"
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap '(( finished )) || { groups_so_far; echo "${0##*/}: stopped before its end" >&2; }; rm -rf "$tmp"; (( finished )) || exit 1' EXIT

g() { git -c user.name=test -c user.email=test@example.com -c init.defaultBranch=main "$@"; }
repo() { # repo <name> <branch> [commit]
  g init -q "$tmp/$1"
  g -C "$tmp/$1" checkout -q -b "$2" 2>/dev/null || true
  [[ ${3:-} == commit ]] && g -C "$tmp/$1" commit -q --allow-empty -m init
  return 0
}
export HOME=$tmp   # `~` and $HOME in a case
mkdir "$tmp/none" "$tmp/plain"
repo empty main
repo main main commit
repo dev dev commit
repo feature feature/x commit
repo override main commit
repo "main two" main commit
repo "override two" main commit
repo "r&d" main commit
# Folders for patterns that name many. In 100 a new repo, 300 plain folders and a repo on main after them; in 300 as many
# repos on a branch and one on main; in 1000 as many files and a repo on main; in mono 300 folders of one repo.
repo 100/a main; repo 100/z main commit; repo 300/z main commit; repo 1000/z main commit
repo mono feature/x commit; repo 300/r110 feature/x commit
for (( i = 100; i < 400; i++ )); do printf '%s\n' "$tmp/100/d$i" "$tmp/mono/p$i" "$tmp/300/r$i/.git/objects" "$tmp/300/r$i/.git/refs"; done | xargs mkdir -p
for (( i = 100; i < 400; i++ )); do echo 'ref: refs/heads/feature/x' >"$tmp/300/r$i/.git/HEAD"; done
for (( i = 1000; i < 2000; i++ )); do : >"$tmp/1000/f$i"; done
# In fresh, a repo without commits, 2000 folders; in odd 120 with a file HEAD, for which the guard has to ask git; in pinned
# 300 repos that are on no branch and one on main, whose HEAD is a link.
repo fresh main; repo pinned/z main commit
for (( i = 1000; i < 3000; i++ )); do echo "$tmp/fresh/data/$i"; done | xargs mkdir -p
for (( i = 100; i < 400; i++ )); do printf '%s\n' "$tmp/odd/o$i" "$tmp/pinned/p$i/.git/objects" "$tmp/pinned/p$i/.git/refs"; done | xargs mkdir -p
for (( i = 100; i < 400; i++ )); do echo 1234567890123456789012345678901234567890 >"$tmp/pinned/p$i/.git/HEAD"; done
for (( i = 100; i < 220; i++ )); do : >"$tmp/odd/o$i/HEAD"; done
ln -sf refs/heads/main "$tmp/pinned/z/.git/HEAD"
# Two worktrees, the one on main with a relative path to its repo, and a link to a folder in a repo on main.
repo tree feature/x commit
mkdir "$tmp/trees" "$tmp/links" "$tmp/1000/z/in"
g -C "$tmp/tree" worktree add -q -b feature/a "$tmp/trees/a"
g -C "$tmp/tree" worktree add -q -b main "$tmp/trees/z"
echo 'gitdir: ../../tree/.git/worktrees/z' >"$tmp/trees/z/.git"
ln -s ../1000/z/in "$tmp/links/in"
# In alias a repo and a worktree on trunk, which is another name for main, and next to them one repo on a real branch.
repo alias/a feature/x commit; repo alias/z main commit; repo alias-of main commit
for each in alias/z alias-of; do g -C "$tmp/$each" symbolic-ref refs/heads/trunk refs/heads/main; done
g -C "$tmp/alias/z" checkout -q trunk; g -C "$tmp/alias-of" checkout -q -b feature/x; g -C "$tmp/alias-of" worktree add -q "$tmp/alias/t" trunk
g -C "$tmp/300/z" branch other
mkdir -p "$tmp/1000/z/a" "$tmp/1000/z/b" "$tmp/1000/z/s1/objects" "$tmp/1000/z/s2/objects"
for each in in s1 s2; do echo 'ref: refs/heads/feature/x' >"$tmp/1000/z/$each/HEAD"; done   # these make no repo
# Two on feature/x whose settings send a plain push elsewhere: upstream to the branch it tracks, dev, and target to main.
repo upstream feature/x commit; repo target feature/x commit
g -C "$tmp/upstream" config push.default upstream; g -C "$tmp/upstream" config branch.feature/x.merge refs/heads/dev
g -C "$tmp/target" config remote.origin.push HEAD:main
# One that tracks its own main.
repo follows feature/x commit; g -C "$tmp/follows" branch main; g -C "$tmp/follows" branch -q -u main
# One as upstream, but its own push.default hides that of another file.
repo hides feature/x commit; g -C "$tmp/hides" config branch.feature/x.merge refs/heads/dev
printf '[push]\ndefault = upstream\n' >"$tmp/hides/.git/more"; g -C "$tmp/hides" config include.path more; g -C "$tmp/hides" config push.default current
# One on feature/x that was on main before, so that a `git checkout -` leads there. Its branch held is in another worktree,
# its remote has a HEAD and a branch src, and its folder src holds one file. In merging a merge on main has stopped, and in
# applying a `git am`.
repo back main commit; g -C "$tmp/back" branch other; g -C "$tmp/back" worktree add -q -b held "$tmp/held"
for each in HEAD src; do g -C "$tmp/back" update-ref "refs/remotes/origin/$each" HEAD; done; g -C "$tmp/back" checkout -q -b feature/x
mkdir "$tmp/back/src"; : >"$tmp/back/src/a"
repo merging main commit; g -C "$tmp/merging" rev-parse HEAD >"$tmp/merging/.git/MERGE_HEAD"
repo applying main commit; mkdir "$tmp/applying/.git/rebase-apply"
repo capitals Main commit; for each in Master Dev; do repo "capitals_$each" "$each" commit; done
# A bisect, a rebase that merges and one that applies patches, each under way since it began on main, and the same since feature/x.
for each in main feature/x; do
  name=${each%/*}
  for state in bisecting rebasing applying; do repo "$state-$name" "$each" commit; for (( i = 0; i < 3; i++ )); do g -C "$tmp/$state-$name" commit -q --allow-empty -m "$i"; done; done
  g -C "$tmp/bisecting-$name" bisect start HEAD HEAD~3 >/dev/null
  g -C "$tmp/rebasing-$name" rebase -q --keep-empty --exec false HEAD~1 >/dev/null 2>&1 || true
  g -C "$tmp/applying-$name" checkout -q --detach; mkdir "$tmp/applying-$name/.git/rebase-apply"; echo "refs/heads/$each" >"$tmp/applying-$name/.git/rebase-apply/head-name"
done
# As back, with a tag main beside the branch.
repo tagged main commit; g -C "$tmp/tagged" checkout -q -b feature/x; g -C "$tmp/tagged" tag main
# These are on feature/x, and their origin has a main and a dev. gh takes the upstream of fork for its repo, origin in chosen, team in
# theirs and github in hub. next has dev as the default branch.
for each in with_dev fork next chosen theirs hub; do
  repo $each feature/x commit; g -C "$tmp/$each" remote add origin git@github.com:o/r.git
  for got in main dev; do g -C "$tmp/$each" update-ref "refs/remotes/origin/$got" HEAD; done
done
for each in fork:upstream chosen:upstream theirs:team hub:github; do g -C "$tmp/${each%:*}" remote add "${each#*:}" https://github.com/them/r.git; done
g -C "$tmp/chosen" config remote.origin.gh-resolved base; g -C "$tmp/theirs" config remote.team.gh-resolved base
g -C "$tmp/next" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/dev
g -C "$tmp/with_dev" config branch.feature/y.gh-merge-base dev; g -C "$tmp/override" update-ref refs/remotes/origin/dev HEAD
g -C "$tmp/main" branch other
g -C "$tmp/main" branch docs/readme
g -C "$tmp/main" remote add upstream https://github.com/them/r.git; g -C "$tmp/main" update-ref refs/remotes/upstream/main HEAD
g -C "$tmp/main" symbolic-ref refs/remotes/upstream/HEAD refs/remotes/upstream/main
g -C "$tmp/dev" remote add team/up https://github.com/team/r.git; for each in dev x/dev; do g -C "$tmp/dev" update-ref "refs/remotes/team/up/$each" HEAD; done
g -C "$tmp/dev" symbolic-ref refs/remotes/team/up/HEAD refs/remotes/team/up/dev
g -C "$tmp/capitals_Dev" remote add team/up https://github.com/team/r.git; g -C "$tmp/capitals_Dev" update-ref refs/remotes/team/up/Dev HEAD
printf '%s  push-main\n' "$tmp/override" "$tmp/override two" > "$tmp/overrides"

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
# The cases of the table run in four groups beside each other: every_fourth <first> takes the one with that number and each
# fourth one behind it. The tests after the table run alone, because some of them check how long the guard takes.
every_fourth() {
  local want state cmd out got status i=0
  while IFS=$'\t' read -r want state cmd; do
    [[ -z $want || $want == \#* ]] && continue
    (( i++ % 4 == $1 )) || continue
    n=$((n + 1))
    cmd=${cmd//\{main\}/$tmp/main}
    cmd=${cmd//\{nl\}/$'\n'}
    status=0
    out=$(jq -n --arg c "$cmd" --arg d "$tmp/$state" '{tool_input: {command: $c}, cwd: $d}' |
      GIT_GUARD_OVERRIDES="$tmp/overrides" "$guard" 2>"$tmp/errors.$1") || status=$?
    got=allow
    # A refusal without a reason counts as none, and so does one that is not a single JSON document.
    [[ $(jq -rs 'select(length == 1)[].hookSpecificOutput | select(.permissionDecisionReason != "").permissionDecision // empty' <<<"$out" 2>/dev/null) == deny ]] && got=deny
    if (( status )); then   # Claude Code reads an answer only when the guard ends with 0
      bad "want $want, and the guard ended with $status  [$state]  $cmd"
    elif [[ $got != "$want" ]]; then
      bad "want $want, got $got  [$state]  $cmd"
    elif [[ -s $tmp/errors.$1 ]]; then   # an error of bash: the verdict was luck
      bad "the guard printed \"$(head -1 "$tmp/errors.$1")\"  [$state]  $cmd"
    fi
  done < "$here/cases.tsv"
}
table_0() { every_fourth 0; }
table_1() { every_fourth 1; }
table_2() { every_fourth 2; }
table_3() { every_fourth 3; }
run_groups table_

# answer <command> [PATH]: what the guard prints in $from or else in feature, or `status` and the number when it doesn't end with 0.
from=''
answer() {
  local out status=0
  out=$(printf '%s' "$1" | jq -Rs --arg d "${from:-$tmp/feature}" '{tool_input: {command: .}, cwd: $d}' |
    PATH=${2:-$PATH} GIT_GUARD_OVERRIDES="$tmp/overrides" "$guard" 2>>"$tmp/later_errors") || status=$?
  if (( status )); then echo "status $status"; else printf '%s\n' "$out"; fi
}
# The sign-off rule's cost and its failure mode. verdict <command> [PATH]: allow or deny.
verdict() {
  local out
  out=$(answer "$@")
  [[ $out != 'status '* ]] || { echo "$out"; return; }
  if [[ $(jq -rs 'select(length == 1)[].hookSpecificOutput.permissionDecision // empty' <<<"$out" 2>/dev/null) == deny ]]; then echo deny; else echo allow; fi
}
expect() { # expect <name> <want> <got>
  n=$((n + 1))
  if [[ $3 != "$2" ]]; then fail=$((fail + 1)); printf 'FAIL  %s: want %s, got %s\n' "$1" "$2" "$3"; fi
}
# A long command that names neither file is not looked at by the sign-off rule: well under a second.
long=$(head -c 200000 /dev/zero | tr '\0' 'a')
start=$(date +%s)
got=$(verdict "echo $long")
elapsed=$(( $(date +%s) - start ))
expect "a 200KB command is allowed" allow "$got"
n=$((n + 1)); (( elapsed <= 1 )) || { fail=$((fail + 1)); printf 'FAIL  a 200KB command took %ss\n' "$elapsed"; }
# One that names the script and is too long to check is denied, not left to the hook's timeout.
start=$(date +%s)
got=$(verdict "echo $long; review/signoff-agent-pr 12")
elapsed=$(( $(date +%s) - start ))
expect "a 200KB command naming the script is denied" deny "$got"
n=$((n + 1)); (( elapsed <= 2 )) || { fail=$((fail + 1)); printf 'FAIL  a 200KB command naming the script took %ss\n' "$elapsed"; }
# When a tool that the guard needs is missing or fails, it refuses with a status of 2 and the reason on stderr, which takes
# no jq. The tools stand alone in a folder, so that one can be left out or have a stand-in that ends with an error.
asks() { # asks <input> [PATH]: the guard's exit status, and what it prints on both outputs
  local status=0 out
  out=$(printf '%s' "$1" | PATH=${2:-$PATH} GIT_GUARD_OVERRIDES="$tmp/overrides" "$guard" 2>&1) || status=$?
  printf '%s|%s' "$status" "$out"
}
says_no() { # says_no <name> <input> <PATH> <text>: refused with a status of 2 and one line that has the text
  local got
  got=$(asks "$2" "$3")
  [[ $got != "2|"*"The guard could not check this command, because $4"* || $got == *"could not check"*"could not check"* ]] || got=yes
  expect "$1" yes "$got"
}
input() { printf '%s' "$1" | jq -Rs --arg d "$tmp/feature" '{tool_input: {command: .}, cwd: $d}'; }
tools='bash jq grep git tr sed awk cat sort readlink ls'
mkdir "$tmp/tools"
for tool in $tools; do ln -s "$(command -v "$tool")" "$tmp/tools/$tool"; done
ln -s git "$tmp/feature/g"
expect "a push through a link to git that is there" deny "$(verdict './g push origin main')"
expect "a push to an own branch through it" allow "$(verdict './g push origin feature/x')"
expect "a commit without hooks through it" deny "$(verdict './g commit --no-verify -m x')"
calls=$(for (( i = 0; i < 200; i++ )); do printf 'p fix/a; '; done)
expect "a function that pushes, called 200 times" allow "$(verdict "p() { git push origin \"\$1\"; }; $calls")"
expect "the same with main in its last call" deny "$(verdict "p() { git push origin \"\$1\"; }; $calls p main")"
all=$(input "for d in ../m*; do ./g -C \$d commit -m 'x'; done")   # it takes each of them to refuse this
got=$(asks "$all" "$tmp/tools")
expect "with every tool there it answers" "0 deny" "${got%%|*} $(grep -o '"deny"' <<<"$got" | tr -d '"')"
for tool in jq grep git tr sed awk cat sort readlink; do
  mkdir "$tmp/no-$tool"
  for each in $tools; do [[ $each == "$tool" ]] || ln -s "$tmp/tools/$each" "$tmp/no-$tool/$each"; done
  cp -R "$tmp/no-$tool" "$tmp/bad-$tool"
  each=1; [[ $tool != grep ]] || each=2   # 1 is its answer when nothing matches
  printf '#!/bin/sh\nexit %s\n' "$each" >"$tmp/bad-$tool/$tool"
  chmod +x "$tmp/bad-$tool/$tool"
  says_no "no $tool" "$all" "$tmp/no-$tool" "$tool"
  says_no "a $tool that fails" "$all" "$tmp/bad-$tool" "$tool"
done
# A git that ends with an error at one question of the guard is no `no`, and neither is an `ls` that does. git's own no is a 1.
mkdir "$tmp/odd-git" "$tmp/odd-ls"
printf '#!/bin/sh\ncase " $* " in *"$AT"*) exit "$WITH" ;; esac\nexec "%s" "$@"\n' "$tmp/tools/git" >"$tmp/odd-git/git"
printf '#!/bin/sh\nexit 2\n' >"$tmp/odd-ls/ls"
chmod +x "$tmp/odd-git/git" "$tmp/odd-ls/ls"
export AT WITH
while IFS='|' read -r AT WITH command; do says_no "a git that ends with $WITH at$AT" "$(input "$command")" "$tmp/odd-git:$PATH" git; done <<'EOF'
 config --get-regexp |3|git push
 config --get-regexp |128|git push
 config branch.feature/x.merge |3|cd ../upstream && git push
 config branch.feature/x.merge |128|cd ../upstream && git push
 config --get remote.fork.url |3|git push $F fork "$B"
 rev-parse -q --verify HEAD |3|cd ../main && git commit -m x
 rev-parse -q --verify HEAD |128|cd ../main && git commit -m x
 rev-parse --show-toplevel |3|git -C "$(git rev-parse --show-toplevel)" commit -m x
 check-ref-format --branch @{-1} |3|git checkout - && git commit -m x
 show-ref |3|git checkout 'v1~2' && git commit -m x
 merge-base --is-ancestor |3|git history reword HEAD
EOF
while IFS='|' read -r AT WITH want command; do expect "a git that ends with $WITH at$AT" "$want" "$(verdict "$command" "$tmp/odd-git:$PATH")"; done <<'EOF'
 config --get-regexp |1|allow|git push
 config --get-regexp |1|deny|cd ../main && git push
 rev-parse -q --verify HEAD |1|allow|cd ../main && git commit -m x
 check-ref-format --branch @{-1} |128|allow|git checkout - && git commit -m x
EOF
unset AT WITH
says_no "an ls that fails" "$(input 'git clone u ../feature; git -C ../feature commit -m x')" "$tmp/odd-ls:$PATH" ls
for tool in jq tr cat; do says_no "no $tool, and a command without git" "$(input ls)" "$tmp/no-$tool" "$tool"; done
expect "no awk: a command that needs none is allowed" "0|" "$(asks "$(input 'git status')" "$tmp/no-awk")"
says_no "no awk: naming the sign-off script is refused" "$(input 'git add review/signoff-agent-pr')" "$tmp/no-awk" awk
# A jq that reads the command and then can't write the answer.
cp -R "$tmp/no-jq" "$tmp/late-jq"
printf '#!/bin/sh\n[ "$1" != -n ] || exit 1\nexec "%s" "$@"\n' "$tmp/tools/jq" >"$tmp/late-jq/jq"; chmod +x "$tmp/late-jq/jq"
says_no "a jq that can't write the answer for a push" "$(input 'git push origin main')" "$tmp/late-jq" jq
says_no "a jq that can't write the answer for a merge" "$(input 'gh pr merge 5')" "$tmp/late-jq" jq
# An error that comes behind the answer goes to stderr, and the answer stays one JSON document.
cp -R "$tmp/no-jq" "$tmp/loud-jq"
printf '#!/bin/sh\n"%s" "$@" || exit\n[ "$1" != -n ] || echo "a note" >&2\n' "$tmp/tools/jq" >"$tmp/loud-jq/jq"; chmod +x "$tmp/loud-jq/jq"
got=$(input 'git push origin main' | PATH=$tmp/loud-jq:$PATH "$guard" 2>"$tmp/loud")
expect "an error behind the answer" "1 a note" "$(jq -s length <<<"$got" 2>/dev/null) $(<"$tmp/loud")"
# What the hook gets is JSON with a command in it. An empty command is one, and so is one with bytes that are no text.
for each in '' 'git push origin main' '{}' '[]' '{"tool_input": "ls"}' '{"tool_input": {}}' '{"tool_input": {"command": null}}' '{"tool_input": {"command": 5}}'; do
  says_no "the input '$each' has no command" "$each" "$PATH" "the input of the hook holds no command"
done
expect "an empty command is allowed" "0|" "$(asks "$(input '')")"
expect "a command of blanks is allowed" "0|" "$(asks "$(input $' \n')")"
# With this variable bash starts in a mode of its own.
expect "a harmless command with POSIXLY_CORRECT is allowed" "0|" "$(export POSIXLY_CORRECT=1; asks "$(input 'git status')")"
expect "POSIXLY_CORRECT hides no push" '0|"deny"' "$(export POSIXLY_CORRECT=1; asks "$(input 'git push origin main')" | tr -d '\n' | sed -E 's/^([0-9]+\|).*("deny").*/\1\2/')"
odd=$'{"tool_input": {"command": "echo \xff\xfe \'\xe9\' $x; '
expect "bytes that are no UTF-8 are allowed" "0|" "$(asks "$odd"'ls"}}')"
expect "bytes that are no UTF-8 hide no push" '0|"deny"' "$(asks "$odd"'git push origin main"}}' | tr -d '\n' | sed -E 's/^([0-9]+\|).*("deny").*/\1\2/')"
# bash writes the text of a `<<<` to a file. A size limit of 0 stands in for a full disk.
input "echo $long; git push origin main" >"$tmp/long"
got=$(trap '' XFSZ; ulimit -f 0; "$guard" 2>&1 <"$tmp/long") && status=0 || status=$?
expect "no room for a temporary file" "2 yes" "$status $([[ $got == *"because bash can't write a temporary file"* ]] && echo yes || echo no)"

# bash runs a `$( )` in the brackets of a name when it looks up the variable, and also where it wants a number. Each of these
# texts leaves a file when the guard lets one of its parts get there. SUB stands for the substitution.
runs_nothing() { # runs_nothing <name> <command>: the guard starts nothing that leaves the file
  rm -f "$tmp/ran"
  input "$2" | "$guard" >/dev/null 2>&1 || true
  expect "$1" no "$([[ -e $tmp/ran ]] && echo yes || echo no)"
}
text="\$(: >$tmp/ran)"
while IFS= read -r each; do
  each=${each//SUB/$text}
  runs_nothing "a text that the guard runs: $each" "${each//\{nl\}/$'\n'}"
done <<'EOF'
for "x[SUB]" in a b; do git checkout ${x[SUB]} main; done
for 'x[SUB]' in a b; do git checkout ${x[SUB]} main; done
for "x[SUB]" in main; do git checkout $x[SUB]; done
select "x[SUB]" in a b; do git checkout ${x[SUB]} main; done
for i in 1 2; do for "x[SUB]" in a b; do git checkout ${x[SUB]} main; done; done
bash -c 'for "x[SUB]" in a b; do git checkout ${x[SUB]} main; done'
bash <<'E'{nl}for "x[SUB]" in a b; do git checkout ${x[SUB]} main; done{nl}E
f() { for "x[SUB]" in "$@"; do git checkout ${x[SUB]} main; done; }; f a b
for "x[SUB]" in a b; do break; done; git checkout ${x[SUB]} main
for x in a b; do "y[SUB]=feature/x"; break; done; git push origin ${y[SUB]}
"x[SUB]=feature/x"; git push origin ${x[SUB]}
x[SUB]=feature/x; git push origin "${x[SUB]}"
x[SUB]+=feature/x; git push origin "${x[SUB]}"
export "x[SUB]=feature/x"; git push origin ${x[SUB]}
declare "x[SUB]=feature/x"; git push origin ${x[SUB]}
declare "x[SUB]=(feature/x)"; git push origin ${x[SUB]}
declare -a "x[SUB]=(feature/x)"; git push origin "${x[@]}"
typeset "x[SUB]+=(feature/x)"; git push origin ${x[SUB]}
f() { local "x[SUB]=feature/x"; git push origin ${x[SUB]}; }; f
readonly "x[SUB]=feature/x"; git push origin ${x[SUB]}
for i in 1 2; do declare "x[SUB]=(feature/x)"; break; done; git push origin ${x[SUB]}
unset "x[SUB]"; git push origin ${x[SUB]}
read "x[SUB]" <<<feature/x; git push origin ${x[SUB]}
printf -v "x[SUB]" feature/x; git push origin ${x[SUB]}
x=(a main); git push origin "${x[SUB]}"
x=(a main); git push origin "${x[@]:SUB:1}"
x=main; git push origin "${x:SUB}"
x=main; git push origin "${x:0:SUB}"
x='y[SUB]'; git push origin "${!x}"
x='y[SUB]'; git push origin "${!x:-feature/x}"
x='y[SUB]'; git push origin $((x))
x='y[SUB]'; for "$x" in a b; do git checkout ${!x} main; done
git push origin ${x[SUB]:=feature/x}; git push origin ${x[SUB]}
f() { shift "x[SUB]"; git push origin "$1"; }; f a main
f() { shift SUB; git push origin "$1"; }; f a main
f() { git push origin "${@:SUB:1}"; }; f a main
repeat "x[SUB]" git push origin main
timeout "x[SUB]" git push origin main
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_SUB=push.default GIT_CONFIG_VALUE_0=x git push
"GIT_CONFIG_KEY_x[SUB]=push.default" git push
git -C "x[SUB]" push
cd "x[SUB]" && git push
if (( x[SUB] )); then git push origin main; fi
if [[ -v x[SUB] ]]; then git push origin main; fi
if [[ 'x[SUB]' -eq 1 ]]; then git push origin main; fi
git rebase HEAD~'x[SUB]' main
gh api repos/o/r/pulls/'x[SUB]'/merge -X PUT
gh pr merge 'x[SUB]' --auto='x[SUB]'
bash review/signoff-agent-pr 'x[SUB]' | 'x[SUB]'
EOF

# The settings of a repo name programs that git starts by itself. This one says that it is a partial clone, so git fetches the
# commit of its branch gone, which isn't there. Its index says that a program knows which files changed.
printf '#!/bin/sh\n: >"%s/ran"\nexit 1\n' "$tmp" >"$tmp/program"; chmod +x "$tmp/program"
repo starts feature/x; : >"$tmp/starts/file"; g -C "$tmp/starts" add file; g -C "$tmp/starts" commit -q -m init; g -C "$tmp/starts" branch main
g -C "$tmp/starts" config core.fsmonitor "$tmp/program"; g -C "$tmp/starts" update-index --fsmonitor 2>/dev/null
echo 1234567890123456789012345678901234567890 >"$tmp/starts/.git/refs/heads/gone"
while read -r name value; do g -C "$tmp/starts" config "$name" "$value"; done <<EOF
core.repositoryFormatVersion 1
extensions.partialClone origin
remote.origin.promisor true
remote.origin.uploadPack $tmp/program
core.sshCommand $tmp/program
core.gitProxy $tmp/program
core.pager $tmp/program
core.hooksPath $tmp/hooks
protocol.allow always
EOF
mkdir "$tmp/hooks"; ln -s ../program "$tmp/hooks/reference-transaction"
g -C "$tmp/dev" bundle create -q "$tmp/bundle" dev
for each in ssh://host/x git://host/x "file://$tmp/dev" "ext::$tmp/program"; do
  g -C "$tmp/starts" config remote.origin.url "$each"
  for command in 'git switch gone && git commit -m x' 'git history reword gone' 'git -C . push origin gone' 'git history reword :file' 'git commit -m x' 'git push'; do
    runs_nothing "a program that git starts for the guard, with $each, at: $command" "cd ../starts && $command"
  done
done
g -C "$tmp/starts" config fetch.bundleURI "file://$tmp/bundle"
runs_nothing "a hook that git runs for the guard" 'cd ../starts && git switch gone && git commit -m x'

# A file in the home folder can put other functions in the place of jq's own, and a Mac's grep takes flags from a variable.
mkdir "$tmp/with-jq"
for each in 'def strings: "true";' 'def split(a): [];' 'no jq {'; do
  echo "$each" >"$tmp/with-jq/.jq"
  for command in 'git push origin main' 'gh api graphql --input - <<<"{\"query\": \"mutation { mergePullRequest(input: {}) }\"}"'; do
    expect "a ~/.jq with $each: $command" '"deny"' "$(input "$command" | HOME=$tmp/with-jq "$guard" 2>&1 | grep -o '"deny"' || true)"
  done
done
expect "flags for grep in the environment" deny "$(GREP_OPTIONS=-v verdict 'review/signoff-agent-pr 12')"

# A tool that ends without an error and says nothing leaves no command to judge, as when the system can't start a process.
for tool in jq tr; do
  cp -R "$tmp/no-$tool" "$tmp/mute-$tool"; printf '#!/bin/sh\nexit 0\n' >"$tmp/mute-$tool/$tool"; chmod +x "$tmp/mute-$tool/$tool"
  says_no "a $tool that prints nothing" "$(input 'git push origin main')" "$tmp/mute-$tool" "bash can't start a program"
done
# So does an awk that ends without an error before it has printed each command: in front of the first one, or behind it.
mkdir "$tmp/cut"
printf '#!/bin/sh\ncase $* in *cautious=*) "%s" "$@" | head -n "$LINES_LEFT"; exit 0 ;; esac\nexec "%s" "$@"\n' "$tmp/tools/awk" "$tmp/tools/awk" >"$tmp/cut/awk"
chmod +x "$tmp/cut/awk"
for each in 0 1; do
  export LINES_LEFT=$each
  says_no "a push with $each commands read" "$(input 'A=main; git push origin $A')" "$tmp/cut:$PATH" "bash can't start a program"
  expect "a resume of the auto-merge with $each commands read" "deny" "$(verdict 'cat review/agent-automerge; review/agent-automerge "$A"' "$tmp/cut:$PATH")"
  says_no "a listing with $each commands read" "$(input 'cd x; ls "$A"')" "$tmp/cut:$PATH" "bash can't start a program"
done
# When bash can't start a process for a `$( )`, or for a pipe in one, it says so and goes on with an empty text. This tool does the
# same at one of its calls. A newer bash also says when it tries once more, and then nothing is missing.
for tool in tr sed awk grep; do
  mkdir "$tmp/unstarted-$tool"
  printf '#!/bin/sh\ncase $* in *"$AT"*) echo "bash: fork: $SAYS" >&2; [ "$SAYS" != "$NONE" ] || exit 0 ;; esac\nexec "%s" "$@"\n' "$tmp/tools/$tool" >"$tmp/unstarted-$tool/$tool"
  chmod +x "$tmp/unstarted-$tool/$tool"
done
export AT SAYS NONE='Resource temporarily unavailable'
while IFS='|' read -r tool AT want command; do
  command=${command//\{nl\}/$'\n'} SAYS=$NONE
  says_no "a $tool that isn't started at '$AT' for: $command" "$(input "$command")" "$tmp/unstarted-$tool:$PATH" "bash can't start a program"
  SAYS="retry: $NONE"; got=$(input "$command" | PATH=$tmp/unstarted-$tool:$PATH "$guard" 2>/dev/null) || got="status $?"
  [[ $got != *'"deny"'* ]] || got=deny
  expect "a $tool that is started on the second try at '$AT' for: $command" "$want" "${got:-allow}"
done <<'END'
tr|-d "'|deny|review/signoff-agent-pr 12
awk|RLENGTH % 2|deny|review/sign\{nl}off-agent-pr 12
tr|-d "'|allow|git status
awk|RLENGTH % 2|allow|git status \{nl} -s
awk|no_double = 0|allow|git status -- "a b"
sed|[nt]/ /g|allow|printf 'a\nb'; git status
awk|gsub(/[[:space:]](-[fF]|allow|gh api repos/$REPO/issues
sed|/repos\//s|allow|gh api repos/$REPO/issues
grep|-Eo|allow|gh api repos/$REPO/issues
tr|[:upper:]|allow|A=X; git push origin "feature/${A,,}"
tr|\n|allow|A=x; git push origin "feature/$A"
tr|+=(|allow|A=(a b); git push origin "fix/${A[$i]}"
tr|${[|allow|A=(a b); git push origin "fix/${A[$i]}"
END
unset AT SAYS NONE

# The guard reads this command three times, and at the same time, so with 3 s for each reading it answers within its 7 s.
# The readings end with the guard, after a signal and after a refusal by the first one. This awk leaves a file after its 3 s.
mkdir "$tmp/slow"
printf '#!/bin/sh\ncase $* in *cautious=$SLOW*) sleep 3; : >"$LEFT" ;; esac\nexec "%s" "$@"\n' "$tmp/tools/awk" >"$tmp/slow/awk"
chmod +x "$tmp/slow/awk"
export SLOW='' LEFT=$tmp/left
three='A=x; git commit -m "${A:+y}"'
expect "three readings of 3 s each" "allow yes" "$(verdict "$three" "$tmp/slow:$PATH") $([[ -e $LEFT ]] && echo yes || echo no)"
rm "$LEFT"
input "$three" >"$tmp/three"
PATH=$tmp/slow:$PATH "$guard" <"$tmp/three" >/dev/null 2>&1 &
sleep 1; kill $!; wait $! 2>/dev/null || true
SLOW=1   # only the second reading
expect "a push to main that the first reading refuses" deny "$(verdict 'A=$B; git push origin main' "$tmp/slow:$PATH")"
sleep 4
expect "no reading goes on when the guard has ended" no "$([[ -e $LEFT ]] && echo yes || echo no)"

# The reason text. A command the rule could not check is told so, and a sign-off run keeps its own message.
reason_of() { # reason_of <command> [PATH]: the guard's denial reason
  local out
  out=$(answer "$@")
  if [[ $out == 'status '* ]]; then echo "$out"; else jq -r '.hookSpecificOutput.permissionDecisionReason // empty' <<<"$out"; fi
}
has_text() { # has_text <name> <reason> <text> <yes|no>
  local got=no; [[ $2 == *"$3"* ]] && got=yes
  [[ $2 != 'status '* ]] || got=$2
  [[ -n $2 ]] || got='no reason'
  expect "$1" "$4" "$got"
}
r=$(reason_of "echo $long; review/signoff-agent-pr 12")
has_text "too long: the reason says it could not check" "$r" "could not check" yes
has_text "too long: the reason suggests a file" "$r" "Write tool" yes
has_text "too long: the reason is not the sign-off message" "$r" "Signing off a PR is the user" no
r=$(asks "$(input 'review/signoff-agent-pr 12')" "$tmp/no-awk")
has_text "no awk: the reason is not the sign-off message" "${r#*|}" "Signing off a PR is the user" no
r=$(reason_of 'review/signoff-agent-pr 12')
has_text "a sign-off run: the sign-off message" "$r" "Signing off a PR is the user" yes
has_text "a sign-off run: not the could-not-check message" "$r" "could not check" no
# A non-ASCII character must not turn a sign-off run into one the guard could not check.
has_text "a rebase that began on main goes on: the reason names the way out" "$(reason_of 'cd ../rebasing-main && git rebase --continue')" "'git rebase --abort' ends it" yes
has_text "a commit behind a bisect that began on main: the reason says so" "$(reason_of 'cd ../bisecting-main && git bisect reset && git commit -m x')" "A bisect that began on main" yes
r=$(reason_of 'review/signoff-agent-pr é')
has_text "non-ASCII sign-off run: the sign-off message" "$r" "Signing off a PR is the user" yes
has_text "non-ASCII sign-off run: not the could-not-check message" "$r" "could not check" no
# A read of a run beside another DELETE is refused too, so the reason says what to do with the other one.
r=$(reason_of 'gh api repos/o/r/actions/runs/5; gh api -X DELETE repos/o/r/git/refs/heads/feature/x')
has_text "a run beside another DELETE: the reason says to run that by itself" "$r" "deletes something else, run that by itself" yes

# Commits and pushes in a long command. One that would take longer to judge than the hook's 10 s is denied, and
# so is one whose quotes or parentheses never close.
fill() { head -c "$2" /dev/zero | tr '\0' "$1"; }                       # fill <character> <count>
times() { local i s=''; for (( i = 0; i < $2; i++ )); do s+=$1; done; printf '%s' "$s"; }   # times <text> <count>
quick() { # quick <name> <want> <command>: what judged says, within 8 s
  local start got elapsed
  start=$(date +%s)
  got=$(judged "$3")
  elapsed=$(( $(date +%s) - start ))
  expect "$1" "$2" "$got"
  n=$((n + 1)); (( elapsed <= 8 )) || { fail=$((fail + 1)); printf 'FAIL  %s: took %ss\n' "$1" "$elapsed"; }
}
# The guard as it is installed, with the folder for the history of the commands that are too long for it. On a Mac home-guard starts
# this hook, so that the guard can write only where the profile lets it.
live=$tmp/owner/.claude wrapped=()
mkdir -p "$live/projects/p/s/subagents" "$live/hooks" "$live/long-commands"; cp "$guard" "$live/hooks/git-guard.sh"
[[ ! -x /usr/bin/sandbox-exec ]] || wrapped=(/usr/bin/sandbox-exec -D "HOME_DIR=$(cd "$tmp/owner" && pwd -P)" -f "$here/../home-guard.sb")
# judged <command>: allow, deny or `again`. Every command behind a limit is refused, so a deny alone would say nothing about what the
# guard makes of its words. `again` stands for one without words that the guard has to read, which runs when it comes again.
judged() {
  local got
  : >"$live/long-commands/history.jsonl"
  got=$(guard=$live/hooks/git-guard.sh verdict "$1")
  [[ $got != deny || $(jq -r .named "$live/long-commands/history.jsonl") != false ]] || got=again
  echo "$got"
}
# A command that is too long for the guard, in a folder that has the history: refused, the part that is still too long once more, and
# then that part runs. Each step is a line in the history, and review/long-commands makes a file of each case. Without the folder
# nothing is written and the command stays refused.
long_commands() {
  local case ask long part named a evals push='Claude pushes only its own branches. Changes reach main through a PR: gh pr create --base dev.'
  ask() { # ask <call> <command> [agent]: what the installed guard says to it, in one word when it is about the length
    a=$(jq -n --arg c "$2" --arg i "$1" --arg a "${3:-}" --arg d "$tmp/feature" '{session_id: "s", tool_use_id: $i, tool_input: {command: $c}, cwd: $d} + if $a == "" then {} else {agent_id: $a} end' |
      ${wrapped[@]+"${wrapped[@]}"} "$live/hooks/git-guard.sh" 2>>"$tmp/later_errors" | jq -r .hookSpecificOutput.permissionDecisionReason)
    case $a in *'run exactly this command once more'*) echo again ;; *'stays blocked'*) echo blocked ;; *'Split a command'*) echo split ;; '') echo runs ;; *) echo "$a" ;; esac
  }
  long="for f in a; do echo \$f; done; $(times 'echo "$(git log -1)"; ' 80)" part=$(times 'echo "$(git log -1)"; ' 70) named="$(times 'echo "$(git log -1)"; ' 65)git merge feature/y"
  expect "a long command" split "$(ask 1 "$long")"
  expect "a part that is short enough" runs "$(ask 3 'for f in a; do echo $f; done')"
  expect "the long command of another agent" split "$(ask 4 "$part" other)"
  expect "a part that is too long" again "$(ask 5 "$part")"
  expect "another part that is too long" again "$(ask 6 "$(times 'echo "$(git log -1)"; ' 60)")"
  expect "the part once more" runs "$(ask 7 "$part")"
  expect "a part that the guard has to read, because it merges" blocked "$(ask 8 "$named")"
  expect "that part once more" blocked "$(ask 9 "$named")"
  expect "a part that the guard can read and refuses" "$push" "$(ask 10 'git push origin main')"
  expect "one command that can't be broken down, for the second time" again "$(ask 11 "$long")"
  expect "the same for the third time" runs "$(ask 12 "$long")"
  expect "the limit in the history" "more than 100 parts, or 5000 words" "$(jq -r .limit "$live/long-commands/history.jsonl" | sort -u)"
  expect "the steps in the history" "split split again again ran blocked blocked again ran" "$(jq -r .answer "$live/long-commands/history.jsonl" | tr '\n' ' ' | sed 's/ $//')"
  expect "the history is for its owner alone" "-rw-------" "$(ls -l "$live/long-commands/history.jsonl" | cut -c1-10)"
  # What the session ran, as Claude Code keeps it.
  jq -nc --arg long "$long" --arg part "$part" 'def call($i; $n; $x): {type: "assistant", message: {content: [{type: "tool_use", id: $i, name: $n, input: $x}]}};
    def result($i; $x): {type: "user", message: {content: [{type: "tool_result", tool_use_id: $i, content: $x}]}};
    call("1"; "Bash"; {command: $long}), result("1"; "refused"), call("2b"; "Write"; {file_path: "/x/steps.sh", content: "echo steps"}), result("2b"; "written"),
    call("3"; "Bash"; {command: "echo a part"}), result("3"; "a part"), call("5"; "Bash"; {command: $part}), result("5"; "refused"),
    call("7"; "Bash"; {command: $part}), result("7"; [{type: "text", text: "the end of it"}]),
    call("12"; "Bash"; {command: $long}), result("12"; "HALF"), call("13"; "Bash"; {command: "echo much later"})' | sed 's/HALF/half \\ud83d, a \\u001b[2J and a \\u202e/' >"$live/projects/p/s.jsonl"
  # Another agent, whose long command stays blocked. Then it runs 14 parts of it.
  ask b1 "$named" blocked >/dev/null; expect "the long command of a third agent" blocked "$(ask b2 "$named" blocked)"
  jq -nc --arg named "$named" 'def call($i; $c): {type: "assistant", message: {content: [{type: "tool_use", id: $i, name: "Bash", input: {command: $c}}]}};
    call("b1"; $named), call("b2"; $named), (range(1; 15) | call("p\(.)"; "echo part \(.) of it"))' >"$live/projects/p/s/subagents/agent-blocked.jsonl"
  # One that only comes again with the same command.
  for a in c1 c2 c3; do ask $a "$part" same >/dev/null; done
  jq -nc --arg part "$part" '("c1", "c2", "c3") | {type: "assistant", message: {content: [{type: "tool_use", id: ., name: "Bash", input: {command: $part}}]}}' >"$live/projects/p/s/subagents/agent-same.jsonl"
  echo '{"answer":"split","at":1,"case":"x","call":[],"session":"s","agent":null,"folder":"/","command":"a line with something else in the place of the call than the guard writes"}' >>"$live/long-commands/history.jsonl"
  CLAUDE_DIR=$live python3 "$here/../long-commands" collect --now || fail=$((fail + 1))
  a=$(cat "$live"/hooks/long-commands/*-b1.md)
  expect "the file of a case that stayed blocked has the parts after it" "yes yes no" "$(for case in "echo part 1 of it" "2 more calls after these" "echo part 13 of it"; do grep -qF "$case" <<<"$a" && echo yes || echo no; done | tr '\n' ' ' | sed 's/ $//')"
  expect "the file of a case without parts says so" yes "$(grep -qF "The agent ran the same command again" "$live"/hooks/long-commands/*-c1.md && echo yes)"
  a=$(CLAUDE_DIR=$live python3 "$here/../long-commands")
  expect "the list of the cases" "ran without block;stayed blocked;ran without block, stayed blocked;broken down or given up;" "$(sed -nE 's/^ +[0-9]+ .*   //p' <<<"$a" | tr '\n' ';')"
  a=$(cat "$live"/hooks/long-commands/*-1.md)
  expect "show prints the file of a case" "$(cat "$(ls -r "$live"/hooks/long-commands/*.md | head -1)")" "$(CLAUDE_DIR=$live python3 "$here/../long-commands" show 1)"
  expect "the file of a case ends with it" no "$(grep -qF "much later" <<<"$a" && echo yes || echo no)"
  for case in "## 1. Long command" "The limit it hit: more than 100 parts" "## 2. Broken down" "Write /x/steps.sh" "echo steps" "echo a part" "## 3. Ran without block" "the end of it" 'half \ud83d, a \x1b[2J and a \u202e'; do
    expect "the file of a case has: $case" yes "$(grep -qF -- "$case" <<<"$a" && echo yes)"
  done
  evals=$(times 'eval :; ' 101)
  # Three times each, by an agent of its own. None of them runs. The first three aren't too long: the guard can't read them for
  # another reason, so they are refused as before and aren't in the history.
  while IFS= read -r case; do
    for a in 1 2 3; do ask "$a" "${case//;;;/$'\n'}" "$case"; done | grep -qx runs && a=runs || a=refused
    expect "never runs: $(tail -c 50 <<<"$case")" refused "$a"
  done <<EOF
bash -c "git log 'x"
git commit -n -m x;;;"
(git commit -n -m x;;;git log
${part}git push origin HEAD:refs/heads/main
${part}git commit -n -m x
${part}git commit -m x
${part}export GIT_CONFIG_COUNT=0; git status
${part}env -S 'git status'
${part}gh repo edit --delete-branch-on-merge
${part}gh repo delete o/r
${part}rm .git/hooks/pre-commit
${part}rm .git/h*/pre-commit
${part}git pu\${X}h origin feature/x
${part}git branch -M main
${part}gh pr merge 5 --auto
${part}gh run delete 5
${part}C=curl; \$C -X DELETE https://api.github.com/repos/o/r
${part}./g push origin feature/x
${part}echo Z2l0 | base64 -d | sh
${evals}X=s; git pu\${X}h origin main
${evals}git pu{s,}h origin main
${evals}git push origin HEAD:refs/heads/main
EOF
  for case in "${evals}echo a\$X" "${evals}git status \"\$X\""; do expect "may run after all: ${case##*:; }" again "$(ask 1 "$case" "$case" >/dev/null; ask 2 "$case" "$case")"; done
  expect "a command that the guard can't read for another reason isn't in the history" 0 "$(jq -r 'select(.command | length < 50).case' "$live/long-commands/history.jsonl" | grep -c .)"
  # A long script inside a command counts like a long command when it has the words.
  while IFS= read -r case; do expect "a long script inside: ${case##*:; }" deny "$(judged "${case//;;;/$'\n'}")"; done <<EOF
bash -c '${evals}a=\$b; git merge feature/y'
bash <<X;;;${evals}a=\$b; git branch -m y z;;;X
bash <<X;;;${evals}a=\$b; gh run delete 5;;;X
EOF
  echo 1 >"$live/long-commands/history.jsonl"; expect "a line that is no object stops nothing" split "$(ask 1 "$long")"
  rm -r "$live/long-commands"
  expect "a long command without a history" split "$(ask 1 "$long")"
  expect "its part without a history" split "$(ask 5 "$part")"
  expect "no history is made" no "$([[ -e $live/long-commands ]] && echo yes || echo no)"
  mkdir "$live/long-commands"
}
long_commands
quick "a commit with a 200KB message is allowed" allow "git commit -m \"$(fill a 200000)\""
quick "a commit before 100KB of other lines is allowed" allow "git commit -m x
$(times "echo a line of text
" 5000)"
quick "the sign-off script's name before 100KB of other lines is denied" deny "cat signoff-agent-pr
$(times "echo a line of text
" 5000)"
quick "a push after a 200KB heredoc is still judged" deny "cat > f <<'EOF'
$(times "it's a line
" 16000)
EOF
git push origin main"
# A command that doesn't name the reactions keeps no `gh api` line to judge, so many of them don't make it too long.
quick "150 calls of gh api before a commit" allow "$(times 'gh api repos/o/r
' 150) git commit -m x"
# GNU grep takes many seconds for these in a locale of many bytes, and the hook is stopped after 10 s.
quick "a long line of gh api words before a push" deny "$(times 'gh api "x" -fa ' 4300)
git push origin main"
quick "such a line that goes on in the next one, before a push" deny "$(times 'gh api "x" -fa ' 4300) \\
end
git push origin main"
quick "a long script with few git commands is allowed" allow "$(times 'echo $(date) (x);' 2000) git commit -m x"
quick "2000 shifts, which are no heredocs" allow "$(times 'x=$((1<<2))
' 2000) git commit -m x"
quick "1800 lines that a backslash joins" allow "cat > f <<'EOF'
$(times 'run this \
' 1800)
EOF"
quick "1800 such lines in a script whose quote stays open" deny "cat > x.sh <<'EOF'
echo \"it's
$(times 'run this \
' 1800)
git push origin main
EOF
bash x.sh"
quick "110 pushes of a feature branch and one joined line, in a script whose quote stays open" allow "cat > x.sh <<'EOF'
echo \"it's
$(times 'git push origin feature/x
' 110)
run this \\
now
EOF
bash x.sh"
quick "200000 open parentheses" deny "git commit -m x $(fill '(' 200000)"
quick "2000 checkouts" deny "$(times 'git checkout -b feature/y && ' 2000) git commit -m x"
quick "60000 variables after a push" deny "git push origin main $(times '$x ' 60000)"
quick "50000 branches in one push" deny "git push origin $(times 'x ' 50000)"
quick "a variable that doubles 24 times" allow "A=ab; $(times 'A=$A$A; ' 24) git push origin \$A"
quick "100 variables of 900 variables each" allow "A=; $(times "A=$(times '$A' 900); " 100) git push origin \$A"
# The guard keeps the first 300 values that a command sets. It judges a folder in a later one as the current folder.
quick "a folder in the 300th variable" allow "cd ../main; $(times 'A=; ' 299) B=../feature; git -C \$B commit -m x"
quick "a folder in the 301st variable" deny "cd ../main; $(times 'A=; ' 300) B=../feature; git -C \$B commit -m x"
for each in 'gh pr update-branch 5' 'gh api -X PUT repos/o/r/pulls/5/update-branch'; do
  has_text "$each: the reason says what works" "$(reason_of "$each")" "git rebase origin/<base>" yes
done
hint="The '-' may lead to main here. Write the name of your branch instead"
r=$(reason_of "cd ../back; git checkout other; git checkout - && git commit -m x")
has_text "a dash behind a checkout that may fail: the reason says what to do" "$r" "$hint" yes
r=$(reason_of "cd ../back; git checkout other; git checkout -; git push")
has_text "the same in front of a push" "$r" "$hint" yes
r=$(reason_of "cd ../main; git checkout other; git checkout - && git commit -m x")
has_text "a dash that leads back to main: the reason says what to do" "$r" "$hint" yes
r=$(reason_of "cd ../main; git checkout other; git checkout - && ls; git commit -m x")
has_text "a commit on main that doesn't wait for the dash: the reason names no dash" "$r" "The '-'" no
r=$(reason_of "cd ../back; git checkout - && git checkout main && git commit -m x")
has_text "a dash in front of a checkout of main: the reason names no dash" "$r" "The '-'" no
r=$(reason_of "cd $tmp/main/gone && git commit -m x")
has_text "a folder that is not there: the reason says so" "$r" "isn't there yet" yes
r=$(reason_of "cd ../main; cd $tmp/gone; git commit -m x")
has_text "a folder that is not there, on its own line: the reason says so" "$r" "isn't there yet" yes
quick "a nested command that is too long to judge" deny "bash -c '$(times 'cd /tmp; ' 120) git push origin main'"
quick "a long script that is written and run, with no git in it" allow "cat > r.sh <<'EOF'
$(times 'cd /tmp
' 120)
EOF
bash r.sh && git commit -m x"
quick "a variable that names itself is not read again" allow "A='$(times '$A;' 90) git status'; \$A; git commit -m x"
quick "2000 lines about git that are no shell script" deny "cat > r.py <<'EOF'
x = \"it's
$(times 'git push origin feature/x
' 2000)
EOF
bash r.py"
quick "a script of 150 commands that moves to main" deny "cat > r.sh <<'EOF'
cd $tmp/main
$(times 'git status
' 150)
git commit -am x
EOF
bash r.sh"
quick "a variable that names itself after an option" deny "A='-a \$A'; \$A; git push origin main"
quick "a long variable that names itself after an option" deny "A='-b \$A $(times '-a ' 600)'; \$A; git push origin main"
quick "a variable that runs itself" deny "A='$(times 'eval "$A";' 90) git status'; eval \"\$A\"; git commit -m x"
quick "40 repos with a link and two commits each, with two settings in every command" allow "tmp=\$(mktemp -d)
g() { git -c user.name=t -c user.email=t@example.com \"\$@\"; }
repo() { g init -q \"\$tmp/\$1\"; g -C \"\$tmp/\$1\" checkout -q -b \"\$2\"; g -C \"\$tmp/\$1\" commit -q --allow-empty -m init; }
$(for (( i = 0; i < 40; i++ )); do printf 'repo r%s feature/x; ln -s "$tmp/r%s" "$tmp/l%s"; g -C "$tmp/l%s" commit --allow-empty -m y\n' "$i" "$i" "$i" "$i"; done)"
helpers="main() { $(for (( i = 0; i < 40; i++ )); do printf 'step%s fix/a; ' "$i"; done) }
$(for (( i = 0; i < 40; i++ )); do printf 'step%s() { git push origin "$1"; }\n' "$i"; done)"
quick "40 functions that are made below the one which calls them" allow "$helpers
main"
quick "the same, and the last one pushes main" deny "$helpers
step39() { git push origin main; }
main"
quick "six functions that each call the next one five times" allow "$(for i in 0 1 2 3 4; do printf 'f%s() { %s}\n' "$i" "$(times "f$(( i + 1 )) main; " 5)"; done)
f5() { echo \"\$1\"; }
f0; git commit -m x"
quick "a loop over 50 folders with 90 pushes in it" deny "for d in main $(for (( i = 1; i < 50; i++ )); do printf '/tmp/%s ' "$i"; done); do $(times 'git -C $d push origin feature/x; ' 90) done"
quick "a commit of 4900 files, each in a variable" allow "git commit -m x $(times '$x ' 4900)"
quick "a commit of 6000 files, each from a command" deny "git commit -m x $(times '$(x) ' 6000)"
quick "a flag that a long substitution prints behind an option of env" deny "env git commit \"\$(true $(times x 2200); y --s; echo --no-verify)\" -m x"
quick "a loop over 4900 files" deny "for f in $(times 'a ' 4900); do git add \$f; git commit -m x; done"
quick "a loop over 50 values with 3000 words in it" deny "for b in $(times 'a ' 50); do git add $(times '\${b%x} ' 3000); done; git commit -m x"
quick "a loop over 4900 values with a blank" deny "A='x y'; for f in $(times '$A ' 4900); do :; done; git push origin main"
quick "a loop over 400 files" allow "for f in $(times 'a ' 400); do git add \$f; done; git commit -m x"
# What only the rules about hooks and new repos read takes nothing from the limits.
quick "a value behind 301 names of an export" deny "$(times 'export A; ' 301) P=xpush; git \${P#x} origin main"
quick "a value behind a chmod of 5001 files" deny "chmod +x $(times 'hooks/a ' 5001); P=xpush; git \${P#x} origin main"
quick "a call behind two of a function with 101 lines about hooks" deny "f() { $(times 'chmod +x hooks/a; ' 101) git push \"\$1\" \"\$2\"; }; B=main; f origin a; f origin b; f origin \$B"
quick "a value from a word behind 150 files of a chmod" deny "chmod +x $(times '.git/hooks/f150 ' 150) \"\${B:=fix/a}\"; git push origin \"\${B:-main}\""
quick "a value from the 14th word of an rm" deny "rm -f hooks/a $(times 'a ' 12) \"\${B:=fix/a}$(times x 2100)\"; git push origin \"\${B:-main}\""
quick "a value that an export behind 301 others hides" deny "B=approved; $(times 'A=x; ' 301) [ \"\$D\" ] && export SKIP B=bug; gh pr edit 5 --add-label \"\$B\""
# Behind the limits for the time the name of a hook is enough.
quick "a hook behind 3100 files of an rm" deny "rm -f $(times 'a ' 3100) .git/hooks/pre-commit"
quick "a hook that only a run would name behind 3100 files" deny "rm -f $(times 'a ' 3100) \"\$(git rev-parse --git-path hooks)/pre-commit\""
quick "a hook behind 5100 files of a chmod" deny "chmod -x $(times 'a ' 5100) .git/hooks/pre-commit"
quick "a value behind 40 times an rm of 1000 files called hooks/a" deny "P=xpush; $(times "rm -f $(times 'hooks/a ' 1000); " 40) git \${P#x} origin main"
quick "a hook at the end of a loop over 120 files" deny "for f in $(times 'a ' 120) .git/hooks/pre-commit; do rm -f \"\$f\"; done"
quick "3100 files of an rm and a folder called hooks" allow "rm -rf $(times 'a ' 3100) src/hooks"
quick "3100 files of an rm and a message about hooks" allow "rm -f $(times 'a ' 3100); git commit -m 'drop old hooks'"
quick "a value of a function behind 120 lines, with a switch in front of the call" deny "g() { git status; git log; }; f() { git status; B=fix/a; }; B=main; $(times 'g; ' 60) [ "\$D" ] && SKIP=x f; git push origin "\$B""
quick "a value of a function behind 120 lines, with the word hooks in the call" deny "g() { git status; git log; }; f() { git status; B=fix/a; }; B=main; $(times 'g; ' 60) [ "\$D" ] && f hooks; git push origin "\$B""
quick "a hook behind 1050 calls of a function with a chmod" deny "f() { chmod -x \"\$1\"; }; $(times 'f a; ' 1050) f .git/hooks/pre-commit"
quick "a function of 59KB in an eval" allow "eval 'f() {
$(times "echo $(fill x 300)
" 196)}'; f; git push origin feature/x"
# Behind 300 values, a switch counts and what stands beside it does not.
quick "a switch behind 300 values" deny "export HUSKY; $(times 'A=x; ' 301) HUSKY=0; git commit -m x"
quick "a value beside a switch behind 300 others" deny "B=main; $(times 'A=x; ' 301) [ "\$D" ] && { B=fix/a HUSKY=1; }; git push origin "\$B""
# What only the rules about hooks need takes nothing from the limits of the others, also when a loop comes back to it.
quick "8 exports in each of 300 turns, and a branch renamed to main" deny "cd ../with_dev && for i in $(times 'a ' 300); do $(times 'export SKIP; ' 8) done; B=main; git branch -M \$B"
quick "a chmod of 1000 files in each of 300 turns, and a branch renamed to main" deny "cd ../with_dev && ls .git/hooks; for i in $(times 'a ' 300); do $(times 'chmod u+x a; ' 1000) done; B=main; git branch -M \$B"
quick "20 scripts in each of 300 turns behind a switch, and a branch renamed to fix/a" allow "cd ../with_dev && export HUSKY=1; for i in $(times 'a ' 300); do $(times './c.sh; ' 20) done; B=fix/a; git branch -M \$B"
quick "60 times a chmod in parentheses, and a branch renamed to main" deny "cd ../with_dev && ls .git/hooks; $(times '(chmod u+x a); ' 60) B=main; git branch -M \$B"
# Behind its own limits a loop goes by, unless one of its values may name a hook.
quick "a hook at the end of a loop with a chmod of 120 files" deny "cd .git/hooks; for f in $(times 'a ' 120) pre-commit; do chmod -x \"\$f\"; done"
quick "a loop with a chmod of 120 files, and a commit of a hook's file" allow "for f in $(times 'a ' 120); do chmod 644 \"\$f\"; done; git add .husky/pre-commit && git commit -m x"
# The first push of a new repo has a limit of its own, and behind it the guard refuses.
repo webhooks feature/x commit
from=$tmp/webhooks quick "a first push behind a loop with an rm of 101 files, in a folder called webhooks" allow "for f in $(times 'a ' 101); do rm -f \"\$f\"; done; gh repo create o/r --source=. --push"
quick "the last of 102 first pushes in a loop, from main" deny "for d in $(times '. ' 101) ../main; do gh repo create o/r --source=\"\$d\" --push; done"
quick "a first push from main behind 101 in a function" deny "f() { gh repo create o/r --source=\"\$1\" --push; }; $(times 'f .; ' 101) f ../main"
# A command that is too long and only names a folder called hooks may run after all, unless it may take a hook away.
quick "40 commits looked up, and a find in a folder called hooks" again "$(times 'x=$(git log -1 --format=%h a); ' 40) find src/hooks -type f"
quick "40 folders with an rm in each, and a cd into one called hooks" again "$(times '(cd p && rm -rf dist); ' 40) cd src/hooks && ls"
quick "40 folders with an rm in each, and a hook removed" deny "$(times '(cd p && rm -rf dist); ' 40) rm .git/hooks/pre-commit"
# Nor does it take much of the time. This copy of the guard writes a line for each word that it looks up, and the count of them is the
# same on a slow machine.
awk '{ print } /^known\(\) \{$/ { print "  echo >>\"$LOOKED_UP\"" }' "$guard" >"$tmp/counting.sh"; chmod +x "$tmp/counting.sh"
export LOOKED_UP=$tmp/looked_up
looks_up() { # looks_up <name> <most> <command>
  local count
  : >"$LOOKED_UP"; guard=$tmp/counting.sh answer "$3" >/dev/null; count=$(wc -l <"$LOOKED_UP")
  expect "$1: $((count)) words looked up, at most $2 wanted" yes "$( (( count > 0 && count <= $2 )) && echo yes || echo no)"
}
looks_up "an rm of 4900 files without a hook" 100 "rm -f $(times 'a ' 4900); git commit -m x # hooks"
looks_up "ten times an rm of 1000 files called hooks/a" 4000 "$(times "rm -f $(times 'hooks/a ' 1000); " 10) git commit -m x"
looks_up "400 times an unlink of three such files" 700 "$(times 'unlink hooks/a hooks/b hooks/c; A=x; ' 400) git commit -m x"
unset LOOKED_UP
quick "a loop that sets a variable from a command 200 times" allow "for f in $(times 'a ' 200); do c=\$(wc -l <\"\$f\"); echo \"\$f \$c\"; done; git commit -m x"
quick "120 looks for folders called hooks" allow "$(times 'find . -name hooks; ' 120) git push origin feature/x"
quick "a loop that makes 60 repos with two commits in each" allow "for i in $(seq 60 | tr '\n' ' '); do git init -q n\$i; git -C n\$i commit -m x; git -C n\$i commit -m y; done"
quick "a loop over 4900 files without git" again "for f in $(times 'a ' 4900); do x=\$f; y=\$x; done"
quick "three loops of 8 in each other" allow "$(for v in a b c; do printf 'for %s in 1 2 3 4 5 6 7 8; do ' $v; done) git push origin \$a/\$b/\$c; done; done; done"
quick "250 lines that start with a variable" allow "$(times $'$x a\n' 250) git commit -m x"
quick "2000 lines that start with a variable" deny "$(times $'$x a\n' 2000) git push origin main"
quick "25 pairs of empty braces" deny "git push origin main $(times '{,}' 25)"
quick "1600 pairs of empty braces" deny "git push origin main $(times '{,}' 1600)"
quick "a loop over 1600 pairs of empty braces" deny "for b in $(times '{,}' 1600); do git push origin main; done"
quick "a loop over 1000 patterns" deny "for d in $(times '../m* ' 1000); do git -C \$d commit -m x; done"
quick "1000 patterns, and a commit after the loop" allow "for d in $(times '../f* ' 1000); do ls \$d; done; git commit -m x"
quick "a pattern four folders deep" allow 'for f in /*/*/*/*; do echo $f; done; git commit -m x'
quick "25 pairs of empty braces after a push spelled with one" deny "git pu{s,}h origin main $(times '{,}' 25)"
quick "300 choices in braces" allow "git add $(times '{a,b,c} ' 100); git commit -m x"
quick "30000 variables in one word after env" deny "env X=1 $(times '${x}y' 30000); git push origin main"
quick "30000 variables in one word" deny "git push origin main $(times '${x}y' 30000)"
# Texts that a pattern can take minutes for in the locale of a Linux.
quick "a path of 100KB" allow "ls $(times 'a/' 50000)"
quick "14000 substitutions in each other" deny "echo $(times '$(echo ' 14000)a$(times ')' 14000); git push origin main"
quick "a text with 10000 words git and env" allow "echo '$(times 'env x git ' 10000)'"
quick "a text with 50000 dollar signs, and a push" allow "echo '$(times '$' 50000)'; git push origin feature/x"
quick "a word of 50000 variables, and a push" allow "echo $(times '$a$b' 25000); git push origin feature/x"
# The guard reads bytes, but cuts a value by letters, as the shell does.
utf8=$(locale -a | awk 'tolower($0) ~ /^(c|en_us)\.utf-?8$/ { name = $0 } END { print name }')
LC_ALL=$utf8 quick "main behind a letter of two bytes" deny "B=ümain; git push origin \"\${B:1}\""
LC_ALL=$utf8 quick "what is behind the first letter of main" allow "B=ümain; git push origin \"\${B:2}\""
# On Linux, grep takes this letter for an s.
LC_ALL=$utf8 quick "a label with a letter like an s in an array" "$(LC_ALL=$utf8 grep -qi s <<<ſ && echo deny || echo allow)" "A=(x needſ-review); gh pr edit 5 --remove-label \"\${A[\$i]}\""
LC_ALL=$utf8 quick "a word of an array behind 1500 letters of two bytes" allow "A=(fix/a $(times ü 1500)); git push origin \"\${A[0]}\""
LC_ALL=$utf8 quick "two files with 3000 letters of two bytes" allow "git commit -m x -- {a,b}$(times ü 3000)"
quick "a line of 6000 words in a script whose quote stays open" deny "cat > x.sh <<'EOF'
echo \"it's
git push origin main $(times 'x ' 6000)
EOF
bash x.sh"
quick "a commit with a 200KB message from variables" allow "X=a; git commit -m \"$(times 'word $X ' 25000)\""
quick "a 200KB word that names a file" allow "cat > \"$(fill / 200000)\"; git commit -m x"
# Judging has 7 s in all, whatever the command holds: a hook that is stopped after its 10 s gives no reason.
quick "a folder in a word of 200KB" deny "cd \"$(times 'mktemp ' 30000)\$x\"; git push origin main"
quick "3000 times eval" deny "$(times 'eval ' 3000)git push origin main"
quick "3000 times eval, with no commit or push" allow "$(times 'eval ' 3000)git status"
# What the guard asks for a clone, or for a word that may be none, doesn't grow with the rest of the command.
quick "50 clones in front of a long message" allow "cd ../alias; $(times 'git clone u a; ' 50)git -C a commit -m '$(times 'word ' 11000)'"
quick "a checkout with 1500 variables" allow "git checkout $(times '$A ' 1500)feature/y && git commit -m x"
quick "2300 times for-each-repo" deny "git $(times 'for-each-repo --config=x ' 2300)push origin feature/x"
# A printf whose words the guard doesn't all put in is refused when a shell gets what it prints.
quick "a printf that prints 300 words and a push" deny "printf '%s ' $(times 'true ' 300) ';' git push origin main | sh"
quick "a printf with a long word behind the push" deny "printf '%s %s %s %s\n' git push origin main $(fill a 5100) | sh"
quick "a printf of 300 words for a file, and a commit" allow "printf '%s ' $(times 'true ' 300) >x; git commit -m x"
# In a loop the guard asks git only so often. What it asked before the loop doesn't count.
quick "a script with 96 commits and a loop that runs it" allow "cat > t.sh <<'EOF'
$(times 'git -C "$work" checkout -q -b y
git -C "$work" commit -qam x
' 48)EOF
for t in t*.sh; do bash \"\$t\"; done; git push origin feature/x"
# No variable of the environment changes how the guard reads, whatever its name.
expect "the guard's own names in the environment" "deny deny deny" "$(export all=1 every=1 cautious=1 reacts=1 may_run=lines set_B=feature/x
  echo "$(verdict 'cd ../main; git push >log')" "$(verdict '$(echo x | rev) push')" "$(verdict 'git push origin "${B:-main}"')")"
# The guard reads a command and runs nothing of it, not even where bash would take a word for a number. It answers each of them.
answers=''
for word in "a[\`touch $tmp/ran\`]" "a[\$(touch $tmp/ran)]"; do
  for command in "tmux '$word' 'p q' git -C ../main checkout other && git push" "ssh h '$word' 'p q' git -C ../main checkout other && git push" \
    "for $word in 1; do git push; done" "export '$word=1'; git push" "'$word=1'; git push" "for i in 1; do break '$word'; done; git push" \
    "A='$word'; git push origin \"\${A:\$A}\"" "A=x; git push origin \"\${A:$word}\"" \
    "gh api graphql -f query='$word'; for i in 1 2; do git push; done"; do answers+="$(verdict "$command") "; done
done
# Nor where text in it looks like a line that the guard's own reader prints, whose fields are split by a \037.
for command in "X=\$'\\@run|1|a[\$(touch $tmp/ran)]|2|cd|nowhere'; git commit -m x" "echo 'x|1|a[\$(touch $tmp/ran)]|2|cd|nowhere' | bash; git push"; do
  command=${command//@/$'\n'}; answers+="$(verdict "${command//|/$'\037'}") "
done
expect "the guard runs no part of a command" "no, 18 allow 2 deny" "$([[ -e $tmp/ran ]] && echo yes || echo no), $(tr ' ' '\n' <<<"${answers% }" | sort | uniq -c | xargs)"
# A refusal says what stands in the way, and what works in its place.
while IFS=$'\t' read -r text command; do
  has_text "the reason for: $command" "$(reason_of "$command")" "$text" yes
done <<'EOF'
only mentions this	grep -rn "gh pr merge --admin" docs
only mentions this	grep -rn "gh pr edit 5 --add-label approved" docs
only mentions this	grep -rn "gh api -X PUT repos/o/r/rulesets/1" docs
only mentions this	grep -rn "gh api -X DELETE repos/o/r/actions/runs/5" docs
only mentions this	open -R x; echo "agent-automerge resume"
only mentions this	open -R review/signoff-agent-pr
only mentions this	echo "gh api -X PUT repos/o/r/topics" | sh
only mentions this	echo 'gh api -X PATCH "$url" -f body=x' | sh
write its address out	R=repos/o/r; gh api -X PATCH "$R/issues/comments/5" -f body=x
use 'gh issue', 'gh pr'	gh api graphql -f query='mutation{createIssue(input:{repositoryId:"x",title:"y"}){issue{id}}}'
use 'gh issue', 'gh pr'	Q='mutation{deleteIssue(input:{issueId:"x"}){clientMutationId}}'; gh api graphql -f query="$Q"
use 'gh issue', 'gh pr'	gh api -X PUT repos/o/r/topics -f 'names[]=x'
use 'gh issue', 'gh pr'	gh api -X PUT repos/o/r/contents/x -f message="$M" -f content=eA== -f branch=main
Write that part out	gh api -X PATCH "$url" -f body=x
Write that part out	gh api -X PUT repos/o/r/contents/x -f message=m -f content=eA== -f branch="$B"
Write that part out	gh api -X DELETE "repos/o/r/git/refs/heads/$B"
Write that part out	gh api -X POST repos/o/r/issues/5/labels -f "labels[]=$L"
Write that part out	gh api -X PATCH repos/o/r/issues/5 -f "$K=$V"
Write that part out	gh api graphql -f query="mutation{ $M(input:{x:1}){clientMutationId}}"
The guard can't tell whether this starts the sign-off	open -R review/signoff-agent-pr
Signing off a PR is the user's	review/signoff-agent-pr 5
Set them one by one	gh variable set -f .env.preview --repo o/r
Without --force it adds	gh label clone o/x --force
In the clone, 'gh repo sync' without either	gh repo sync o/r -b humble
the user's to change	gh variable set AGENT_AUTOMERGE -b on
for a program that starts git itself, with GIT_CONFIG_GLOBAL=<file>	GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*' pytest tests
Give git a setting of your own with git -c	GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.name GIT_CONFIG_VALUE_0=x git commit -m x
main takes in only what it is on GitHub	cd ../main && git merge feature/x
dev takes in only what it is on GitHub	cd ../dev && git pull origin feature/x
on GitHub: git pull --ff-only, or git merge --ff-only origin/main	cd ../main && git update-ref refs/heads/main feature/x
on GitHub: git fetch origin main:main	git update-ref refs/heads/main "$(git rev-parse origin/main)"
If this project takes its PRs into main, give the user the command	cd ../with_dev && gh pr create --base main --fill
The '-' may lead to main here	cd ../main; git checkout other; git checkout -; git merge other
do that in a command of its own	cd ../main && git fetch origin pull/5/head:pr-5 && git switch pr-5 && git merge origin/dev
do that in a command of its own	cd ../main && git fetch origin pull/5/head && git switch --detach FETCH_HEAD && git merge origin/dev
do that in a command of its own	cd ../main && git checkout --detach origin/main && git merge --no-commit --no-ff other
do that in a command of its own	cd ../main && gh pr checkout 5 && git pull origin dev
do that in a command of its own	cd ../back; git checkout -; cd ../main && git merge other
EOF
r=$(reason_of 'git commit -m "x')
has_text "an open quote: the reason says it could not read the command" "$r" "could not read" yes
r=$(reason_of "$(times 'git status; ' 120) gh pr edit 5 --add-label bug")
has_text "120 commands in front of a call of gh: the reason says to split them" "$r" "Split a command that holds more than 100 others" yes
smoke=$(for (( i = 0; i < 40; i++ )); do printf '[ "$(curl -s -H "Authorization: $T" localhost:3000/a%s)" = ok ] || exit 1\n' "$i"; done)
expect "40 smoke tests of a local server may run after all" again "$(judged "$smoke")"
expect "the same in front of a call to GitHub" deny "$(judged "$smoke"$'\n''curl -X DELETE "$API/repos/o/r/git/refs/heads/main"')"
# The address of that server in a variable. It counts only when the rest of the text has the name of that variable behind a `$`.
smoke() { for (( i = 0; i < 40; i++ )); do printf '[ "$(curl -s "%s/a%s")" = ok ] || exit 1\n' "$1" "$i"; done; }
smoke=$(smoke '$BASE')
expect "40 smoke tests with the server in a variable" "again again" "$(judged "BASE=http://localhost:3000"$'\n'"$smoke") $(judged "export BASE='http://127.0.0.1:3000'; $(smoke '${BASE}')")"
for each in 'BASE=$1' 'BASE=http://localhost:$P' 'BASE=http://localhost:3000; read -r BASE <x' 'BASE=http://localhost:3000; BASE=$1' 'BASE=http://localhost.example.com' 'BASE=http://localhost:3000@x.example.com' 'B=http://localhost:3000'; do
  expect "the same behind $each" deny "$(judged "$each"$'\n'"$smoke")"
done
expect "the same in front of another variable" deny "$(verdict "BASE=http://localhost:3000"$'\n'"$smoke"$'\n''curl -X DELETE "$API/x"')"

# The limit is 4000 bytes: a command that names the script is checked up to it and denied just over it. A
# backslash-heavy command at the limit (the slowest to check, bash 3.2 is quadratic on it in a multibyte
# locale) stays well inside the hook's timeout.
pad() { head -c "$1" /dev/zero | tr '\0' 'a'; }
under="echo $(pad 3965); echo review/signoff-agent-pr"   # 4000 characters, names the script, runs nothing
over="echo $(pad 3966); echo review/signoff-agent-pr"     # 4001
expect "the test commands are 4000 and 4001 characters long" "4000 4001" "${#under} ${#over}"
expect "a command of exactly 4000 characters naming the script is checked, and allowed" allow "$(verdict "$under")"
expect "a command of 4001 characters naming the script is denied" deny "$(verdict "$over")"
has_text "just over the limit: the reason says it could not check" "$(reason_of "$over")" "could not check" yes
slow="echo $(head -c 3940 /dev/zero | tr '\0' '\\'); claude -p x; review/signoff-agent-pr"
expect "the slow test command is at most 4000 characters" yes "$([[ ${#slow} -le 4000 ]] && echo yes || echo no)"
# Bytes, not characters: 2100 two-byte characters are over the limit.
bytes="echo $(printf 'é%.0s' $(seq 2100)); echo review/signoff-agent-pr"
expect "a command of under 4000 characters but over 4000 bytes naming the script is denied" deny "$(verdict "$bytes")"
has_text "over the limit in bytes: the reason says it could not check" "$(reason_of "$bytes")" "could not check" yes
# The timer counts whole seconds and CI is slower than this Mac (about 0.5 s here), so the limit is loose: the hook's timeout is 10 s.
start=$(date +%s)
got=$(verdict "$slow")
elapsed=$(( $(date +%s) - start ))
expect "a backslash-heavy command at the limit is denied" deny "$got"
n=$((n + 1)); (( elapsed <= 8 )) || { fail=$((fail + 1)); printf 'FAIL  a backslash-heavy command at the limit took %ss\n' "$elapsed"; }
# A command that names agent-automerge is read up to 20000 bytes. One that can't be read is refused, because it may hold a `resume`.
quick "a resume through xargs behind 5000 characters" deny "echo $(pad 5000); echo resume | xargs agent-automerge"
quick "the same behind 25000 characters" deny "echo $(pad 25000); echo resume | xargs agent-automerge"
quick "the same in the last of 102 texts for a shell" deny "$(times 'echo x | sh; ' 101) echo 'echo resume | xargs agent-automerge' | sh"
quick "a resume in two parts behind 25000 characters" deny "echo $(pad 25000); X=res; agent-automerge \${X}ume"
quick "a status behind 5000 characters" allow "echo $(pad 5000); agent-automerge status | tail -1"
quick "one that takes its words from a file, behind 25000 characters" deny "echo $(pad 25000); xargs agent-automerge <x"
quick "a pause behind 15000 characters" allow "echo $(pad 15000); agent-automerge pause"
quick "a message of 15000 characters that names it" allow "git commit -m \"agent-automerge pause, $(pad 15000)\""
quick "25000 characters and run-automerge.sh" allow "echo $(pad 25000); bash review/tests/run-automerge.sh"
quick "a note of 25000 characters that names it" allow "cat > n.md <<'EOF'
Run \`run-automerge.sh\` and 'run-automerge.sh'. $(pad 25000)
EOF"
while IFS='|' read -r name command; do
  quick "the name $name behind 25000 characters" deny "echo $(pad 25000); $command"
done <<'EOF'
in capitals|AGENT-AUTOMERGE resume
behind a variable|A=agent; $A-automerge resume
in two parts|A=age; "${A}nt-automerge" resume
behind a substitution|$(echo agent)-automerge resume
behind a pattern|review/a?ent-automerge resume
behind a brace|ag{e,x}nt-automerge resume
behind an escape|$'\x61gent-automerge' resume
in a value|A=ent-automerge; ag$A resume
in a printf|printf '%s-automerge resume' agent | sh
behind xargs|echo agent | xargs -IX X-automerge resume
EOF
quick "a word that xargs fills in" deny "echo agent | xargs -IX X-automerge resume"

expect "the guard printed no error in the checks after cases.tsv" "" "$(head -1 "$tmp/later_errors")"

echo "$((n - fail)) of $n guard cases pass"
finished=1
(( fail == 0 ))

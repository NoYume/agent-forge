#!/usr/bin/env bash
# Tests for review/refs-guard, the hook that git starts before a branch moves and before a push, and for what brings it
# into Claude's sessions: scripts/link.sh copies it, scripts/settings.sh tries it and names it in the settings,
# scripts/doctor.sh says when it is off, and scripts/sync.sh updates without it.
# Every command runs for real, in repos below a temporary folder that also holds HOME. GitHub is a folder of bare repos
# there, and a stand-in for ssh leads git to it. The hook comes in as in a session: through the variables in the settings of
# that home.
# git before 2.54 ignores such a hook, and the tests would prove nothing, so the runner fails there.
# REFS_GUARD picks the script under test; the default is the copy in this checkout. With the argument installation only that part runs.
# The installation part starts scripts that write to HOME. So it runs only in a container or on GitHub's Linux, and not on a Mac.
set -uo pipefail
{   # bash reads up to the closing brace before it runs anything. Otherwise an edit during a run changes what still runs.
# GitHub's runner ignores this signal. A command that writes to a reader that stopped early then prints an error.
trap '' PIPE

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
root=$(cd "$here/../.." && pwd -P)
script=${REFS_GUARD:-$root/review/refs-guard}
tmp=$(mktemp -d) && tmp=$(cd "$tmp" && pwd -P) && [[ -n $tmp && $tmp != "${HOME-}" ]] || { echo "run-refs-guard.sh: there is no temporary folder" >&2; exit 1; }
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

read -r _ _ version _ < <(git --version)
IFS=. read -r major minor _ <<<"$version"
if (( major < 2 || (major == 2 && minor < 54) )); then
  echo "run-refs-guard.sh needs git 2.54 or newer, and this is $version" >&2; exit 1
fi
[[ -f $script ]] || { echo "run-refs-guard.sh: $script is missing" >&2; exit 1; }

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || bad "$name"; }
check_not() { local name=$1; shift; n=$((n + 1)); if "$@" >/dev/null 2>&1; then bad "$name"; fi; }

# --- The world. A session that runs this has the hook on already, so its variables go first.
unset $(git rev-parse --local-env-vars)
export HOME=$tmp/home HUB=$tmp/hub GIT_SSH_COMMAND=$tmp/bin/ssh GIT_EDITOR=true GIT_TERMINAL_PROMPT=0 GIT_CONFIG_NOSYSTEM=1
claude=$HOME/.claude installed=$HOME/.claude/hooks/refs-guard
mkdir -p "$tmp/bin" "$claude/hooks" "$HUB/o"
cp "$script" "$installed"
# The hook is on here, also when the repo's settings leave it out. What they say about it has to be this or nothing.
ours=$tmp/claude.json
jq '.env += {GIT_CONFIG_COUNT: "3", GIT_CONFIG_KEY_0: "hook.agent-forge-refs-guard.event", GIT_CONFIG_VALUE_0: "reference-transaction",
  GIT_CONFIG_KEY_1: "hook.agent-forge-refs-guard.event", GIT_CONFIG_VALUE_1: "pre-push",
  GIT_CONFIG_KEY_2: "hook.agent-forge-refs-guard.command", GIT_CONFIG_VALUE_2: "$HOME/.claude/hooks/refs-guard"}' "$root/settings/claude.json" >"$ours"
check "the repo's settings name the hook as this runner does, or not at all" jq -en --slurpfile repo "$root/settings/claude.json" --slurpfile ours "$ours" '
  [$repo[0], $ours[0]] | map(.env // {} | with_entries(select(.key | startswith("GIT_CONFIG_")))) | .[0] == {} or .[0] == .[1]'
jq --arg claude "$claude" '{env: (.env | with_entries(select(.key | startswith("GIT_CONFIG_")) | .value |= sub("^[$]HOME/.claude"; $claude)))}' "$ours" >"$claude/settings.json"
cat >"$tmp/bin/ssh" <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do case $1 in -o | -p) shift 2 ;; -*) shift ;; *) shift; break ;; esac; done
cd "$HUB" && exec sh -c "$(echo "$*" | sed "s#'/#'#")"   # an ssh:// address has a slash in front of the path
EOF
# Stand-ins that end with 137, as a killed program does, for a call that matches $FAIL. The tests of the installation have them on
# the PATH. Only the copy of the hook that `limp` installs looks for them, by a folder that this copy alone names.
mkdir "$tmp/calls"
for p in git jq ps perl; do printf '#!/bin/sh\ncase "$*" in $FAIL) exit 137 ;; esac\nexec "%s" "$@"\n' "$(command -v $p)" >"$tmp/calls/$p"; done
chmod +x "$tmp/bin/ssh" "$tmp/calls"/*
limp() { sed "s#^PATH=#&$tmp/calls:#" "$script" >"$installed"; }
sound() { cp "$script" "$installed"; }
git config --global user.name test; git config --global user.email test@example.com
git config --global init.defaultBranch main; git config --global advice.detachedHead false
git config --global gc.auto 0; git config --global maintenance.auto false

U=git@github.com:o/r.git
commit() { echo "$1" >>"$1"; git add "$1"; git commit -q -m "$1"; }
{
  for r in r fork t; do git init -q --bare "$HUB/o/$r.git"; done
  git clone -q "$U" "$tmp/seed"; cd "$tmp/seed" || exit
  commit one; commit two; git push origin main main:master
  git switch -c dev; commit dev1; commit dev2; git push origin dev
  git switch -c feature/x main; commit x; git push origin feature/x
  git switch -c fork main; commit forked; git push git@github.com:o/fork.git HEAD:main
  mkdir -p "$tmp/start"; cp -R "$HUB/o" "$tmp/start/o"; git clone "$U" "$tmp/start/r"
} >/dev/null 2>&1

# fresh: a clone of o/r on main, and GitHub as it was in the beginning.
fresh() {
  cd "$tmp" || exit
  rm -rf "$tmp/w" "$HUB/o"; mkdir "$tmp/w"
  cp -R "$tmp/start/o" "$HUB/o"; cp -R "$tmp/start/r" "$tmp/w/r"
  cd "$tmp/w/r" || exit; git update-index -q --refresh
}
# github <branch>: somebody merges on GitHub, and the branch there is one commit further.
github() {
  local g=$HUB/o/r.git
  git -C "$g" update-ref "refs/heads/$1" "$(git -C "$g" commit-tree -p "$1" -m "merged on GitHub $RANDOM" "$1^{tree}")"
}
# on: sets the variables of the live settings, as every process of a session has them.
on() {
  local k v
  while IFS=$'\t' read -r k v; do export "$k=$v"; done < <(jq -r '.env // {} | to_entries[] | [.key, .value] | @tsv' "$claude/settings.json")
}
# hooked <command>: runs it in this folder with the hook on. What it printed is in $tmp/out.
hooked() { ( on; bash -c "$1" ) >"$tmp/out" 2>&1 </dev/null; }
tips() { git for-each-ref refs/heads/main refs/heads/master refs/heads/dev; git -C "$HUB/o/r.git" for-each-ref refs/heads/main refs/heads/master refs/heads/dev; }
said() { grep -q 'refs-guard: ' "$tmp/out"; }   # behind the "Rebasing (1/1)" of a rebase, on the same line
last() { tail -n 1 "$tmp/out" | cut -c1-160; }
passes() { # passes <name> <command>
  n=$((n + 1))
  if hooked "$2" && ! said; then return; fi
  bad "$1: want it to pass: $2: $(last)"
}
refused() { # refused <name> <command>: the hook says so, and no protected branch has moved, here or on GitHub
  local before; before=$(tips)
  n=$((n + 1))
  if hooked "$2"; then bad "$1: want it refused: $2"; return; fi
  cp "$tmp/out" "$tmp/said"
  said || bad "$1: it failed, and not because of the hook: $2: $(last)"
  [[ $(tips) == "$before" ]] || bad "$1: a protected branch has moved: $2"
}
# steps <name>: runs each line of stdin in one shell with the hook on, as a session does, so a cd stays. `@ dev` is a merge
# into dev on GitHub. Each step has to pass without a word of the hook.
steps() {
  local step out
  out=$(
    on; k=0
    while IFS= read -r step <&3; do
      k=$((k + 1))
      if [[ $step == '@ '* ]]; then github "${step#@ }"; continue; fi
      eval "$step" >"$tmp/out" 2>&1 </dev/null || { said || echo "FAIL  $1: want it to pass: $step: $(last)"; }
      if said; then echo "FAIL  $1: refused: $step"; fi
    done 3<&0
    echo "$k steps"
  )
  [[ $out == *' steps' ]] || bad "$1: its shell stopped"
  fail=$((fail + $(grep -c '^FAIL' <<<"$out"))); grep '^FAIL' <<<"$out"
  n=$((n + $(sed -n 's/^\([0-9]*\) steps$/\1/p' <<<"$out")))
}

rules() { # all but the installation
# --- The rule, whatever the command looks like.
fresh; refused "commit on main" 'git commit --allow-empty -m x'
git switch -q dev; refused "commit on dev" 'git commit --allow-empty -m x'
git switch -q master; refused "commit on master" 'git commit --allow-empty -m x'
fresh; refused "amend on main" 'git commit --amend --allow-empty -m x'
refused "commit without the repo's hooks" 'git commit --no-verify --allow-empty -m x'
refused "cherry-pick on main" 'git cherry-pick origin/feature/x'
fresh; refused "revert on main" 'git revert --no-edit HEAD'
fresh; refused "a branch merged into main" 'git merge --no-ff --no-edit origin/feature/x'
fresh; refused "main moved on to a branch" 'git merge --no-edit origin/feature/x'
fresh; refused "another branch pulled into main" 'git pull --no-rebase --no-edit origin feature/x'
fresh; git switch -q dev; github main; refused "main pulled into dev" 'git pull --no-rebase --no-edit origin main'
fresh; refused "reset of main to a branch" 'git reset --hard origin/feature/x'
fresh; git commit -q --allow-empty -m own; refused "rebase of main onto dev" 'git rebase origin/dev'
fresh; git worktree add -q ../wt dev; refused "commit in a worktree on dev" 'git -C ../wt commit --allow-empty -m x'
fresh; refused "commit in the folder of env -C" 'cd .. && env -C r git commit --allow-empty -m x'
fresh; git config alias.ci 'commit --allow-empty'; refused "commit by an alias" 'git ci -m x'
printf 'git commit --allow-empty -m x\n' >"$tmp/release.sh"; refused "commit in a script" "bash '$tmp/release.sh'"
refused "commit from another program" "python3 -c 'import subprocess, sys; sys.exit(subprocess.call([\"git\", \"commit\", \"--allow-empty\", \"-m\", \"x\"]))'"
git commit -q --allow-empty -m own
refused "push of main" 'git push origin main'
refused "push to dev under another name" 'git push --force origin HEAD:dev'
refused "forced push" 'git push --force origin origin/feature/x:main'
refused "push that deletes" 'git push origin --delete master'
refused "push of a branch and main together" 'git branch feature/y; git push origin feature/y main'
refused "push to an address" "git push $U HEAD:main"
refused "push by an alias" "git config alias.ship 'push origin HEAD:main'; git ship"
refused "push from another program" "python3 -c 'import subprocess, sys; sys.exit(subprocess.call([\"git\", \"push\", \"origin\", \"HEAD:main\"]))'"
git commit -q --allow-empty -m 'a commit of many words'
refused "push whose source has spaces" "git push origin 'HEAD^{/a commit of many words}:main'"
passes "push of such a source to a branch of its own" "git push origin 'HEAD^{/a commit of many words}:refs/heads/feature/y'"
fresh; git clone -q "$U" ../other; git switch -q -c feature/y; git commit -q --allow-empty -m y
other=$(git -C ../other rev-parse main); refused "push into another folder that has its remote on GitHub" 'git push ../other HEAD:dev'
refused "the same by a file address" "git push 'file://$tmp/w/other' HEAD:dev"
check "push into another folder: nothing moved there" test "$(git -C ../other rev-parse main; git -C ../other for-each-ref refs/heads/dev)" = "$other"
passes "push into another folder: its dev on GitHub, from a source with a space" "git push ../other 'origin/dev^{/dev2|two words}:refs/heads/dev'"; git -C ../other branch -q -D dev
refused "push into the same folder" 'git push . HEAD:main'
refused "push into another folder, from a source with a backslash" "git push ../other 'HEAD^{/y|\\c}:refs/heads/dev'"
git clone -q "$U" '../a\nb'; refused "push into a folder with a backslash in its name" "git push '../a\\nb' HEAD:dev"
check "push into a folder with a backslash in its name: the message has the name" grep -qF 'w/a\nb, ' "$tmp/said"
# into <address> <repo>: a push there is refused, and the message names the repo that git finds.
into() { refused "push to $1" "git push '$1' HEAD:dev"; check "push to $1: the message names the repo" grep -qF "in $2, " "$tmp/said"; }
# git takes ../other.git for ../other when that is no repo, and it knows several ways to write the same address.
mv ../other ../other.git; git -C ../other.git worktree add -q -b wt ../linked
home=$(id -un); home="~$home/../../../../../.."
for there in ../other ../other/ ../other.git "file://$tmp/w/other" "file://localhost$tmp/w/other.git" "file://$tmp/w/oth%65r.git" '~/../w/other' "$home$tmp/w/other"; do into "$there" "$tmp/w/other.git"; done
for there in ../linked ../linked/.git; do into "$there" "$tmp/w/other.git/.git/worktrees/linked"; done
for there in "file://[a]$tmp/w/other" "file://a@[b]$tmp/w/other"; do
  refused "push to $there, which git cuts" "git push '$there' HEAD:dev"
  check "push to $there: the message says that the repo isn't clear" grep -qF "it isn't clear which repo $there is" "$tmp/said"
done
refused "push with a setting that hides GitHub for one command" 'git -c remote.origin.url= -c remote.origin.url=../x push ../other HEAD:dev'
mkdir ../other; into ../other "$tmp/w/other.git"
git init -q --bare '../oth%65r'; passes "push to a throwaway repo with a % in its name" "git push '../oth%65r' HEAD:dev"
rm -r ../other; git clone -q --bare . ../other; passes "push to ../other, a throwaway repo beside the repo other.git" 'git push ../other HEAD:dev'
passes "push to a throwaway repo by a file address" "git push 'file://localhost$tmp/w/oth%65r' HEAD:master"
git clone -q --bare "$U" ../both.git; git -C ../both.git config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'; git -C ../both.git fetch -q; git init -q --bare ../both
refused "push to ../both.git, a bare repo" 'git push ../both.git HEAD:main'; passes "push to ../both, a bare throwaway repo beside the bare repo both.git" 'git push ../both HEAD:dev'
git clone -q "$U" both; refused "push to a folder in this one, with another of that name on the CDPATH" "export CDPATH='$tmp/w'; git push both HEAD:dev"

# git renames a branch in two steps and takes the old name away first. A refusal at the second one would delete the agent's branch.
for main in 'with a local main' 'without a local main'; do
  for rename in '-M main' '-M feature/y main' '-qM feature/y Main' '--move --force main' '-m dev' '-fm dev' '--mov feature/y dev' '-m master' 'main -M'; do
    fresh; git switch -q -c feature/y; git commit -q --allow-empty -m y; tip=$(git rev-parse HEAD)
    [[ $main == with\ * ]] || git branch -q -D main
    [[ $rename != *Main* ]] || git pack-refs --all
    refused "rename $main: git branch $rename" "git branch $rename"
    check "rename $main: git branch $rename: the branch is there with its commit" test "$(git symbolic-ref HEAD) $(git rev-parse -q --verify feature/y)" = "refs/heads/feature/y $tip"
    check "rename $main: git branch $rename: the message says so" grep -qx 'The branch keeps its name.' "$tmp/said"
    check "rename $main: git branch $rename: the message says what was refused" grep -qiE 'refused to rename a branch to (main|master|dev) in' "$tmp/said"
    passes "rename $main: git branch $rename: work goes on" 'git commit --allow-empty -m z && git branch -m feature/y feature/main && git branch -m main-2 && git branch main-3 && git branch -D main-3'
  done
done
fresh; refused "rename of main" 'git branch -m main old'
# ps gives the words of a command without quotes, so a path with a space can bring one that looks like git's subcommand.
for text in 'my push tool' 'a commit log'; do
  fresh; mkdir -p "../$text"; git clone -q "$U" "../$text/r"; cd "../$text/r" || exit; git switch -q -c feature/y; git commit -q --allow-empty -m y; tip=$(git rev-parse HEAD)
  refused "rename in a folder called $text" "git -C '$PWD' branch -M main"; check "rename in a folder called $text: the branch keeps its name" test "$(git rev-parse -q --verify feature/y)" = "$tip"
  git switch -q dev; refused "a reset without --hard in a folder called $text" "git -C '$PWD' reset HEAD~1"
  cd "$tmp/w" && rm -rf "$tmp/w/${text:?}"
done
fresh; git switch -q -c feature/y; refused "rename behind a name with a command in it" "git -c user.name='the push bot' branch -M main"; check "rename behind a name with a command in it: the branch keeps its name" git rev-parse -q --verify feature/y

# A push with --mirror deletes each branch that is there and not here, and git doesn't tell the hook which ones.
fresh; refused "mirror: a push" 'git push --mirror origin'
check "mirror: the message says what goes" grep -qF 'deletes dev on origin' "$tmp/said"
refused "mirror: the flag cut short, and an address" "git push --mir $U"
refused "mirror: an alias" "git config alias.copy 'push --mirror'; git copy origin"
echo 'git push --mirror "$@"' >"$tmp/release.sh"; refused "mirror: a script" "bash '$tmp/release.sh' origin"
refused "mirror: a setting of the remote" "git remote add up $U; git config remote.up.mirror yes; git push up"
git branch -q dev origin/dev; refused "mirror: master is missing" 'git push --mirror origin'
git branch -q master origin/master; git switch -q --detach; git branch -q -D main; refused "mirror: main is missing" 'git push --mirror origin'
git switch -q main; passes "mirror: all three are here" 'git push --mirror origin'
git -C "$HUB/o/r.git" branch x/refs/heads/dev main; git -C "$HUB/o/r.git" update-ref -d refs/heads/dev; git branch -q -D dev
passes "mirror: a branch whose name ends as that of dev" 'git push --mirror origin'
fresh; git branch -q master origin/master; git branch refs/heads/dev; refused "mirror: a branch called refs/heads/dev is no dev" 'git push --mirror origin'
git switch -q -c feature/y; git commit -q --allow-empty -m y; git branch -f refs/heads/dev; refused "a new dev beside a branch called refs/heads/dev" 'git branch dev'
fresh; git clone -q "$U" ../other; git -C ../other branch -q dev origin/dev; refused "mirror: into another folder that has its remote on GitHub" 'git push --mirror ../other'
check "mirror: dev is still in that folder" git -C ../other rev-parse -q --verify refs/heads/dev
git clone -q --bare . ../copy.git; git -C ../copy.git branch dev; passes "mirror: into a throwaway repo with a dev" 'git push --mirror ../copy.git'
fresh; git clone -q --mirror "$U" ../m.git; cd ../m.git || exit
steps "a mirror clone" <<'EOF'
git branch feature/z main && git push && git push --mirror origin
git init -q --bare "$HUB/o/copy.git" && git push --mirror git@github.com:o/copy.git
EOF

git remote add fork git@github.com:o/fork.git; git fetch -q fork; github main; github dev; passes "a mirror clone that has fetched from a second repo" 'git fetch origin'

# --- The refusal names the place and the way out, and what it says to clean up with works.
fresh; hooked 'git commit --allow-empty -m x'
check "message: names the branch and the folder" grep -qF "main in $tmp/w/r" "$tmp/out"
check "message: says how to go on" grep -qF 'branch of your own and open a PR, into dev if there is one' "$tmp/out"
check "message: leaves the step to the user" grep -q 'the user' "$tmp/out"
check_not "message: doesn't say how to switch the hook off" grep -qiE 'GIT_CONFIG|settings|hook\.|enabled|disable|switch(ed)? off|terminal' "$tmp/out"
git commit -q --allow-empty -m own; hooked 'git push origin main'
check "message of a push: names the branch and the remote" grep -qF 'main on origin' "$tmp/out"
check "message of a push: says how to go on" grep -qF 'branch of your own and open a PR, into dev if there is one' "$tmp/out"
# loose: a change that nobody staged, and a file that git doesn't know. work: a new file and a change that are staged as well.
loose() { echo mine >>one; echo mine >untracked; }
work() { echo new >new; echo more >>one; git add new one; loose; }
# state: what a way back has to bring back, with HEAD on the commit $tip. The number counts what git has under way.
state() {
  git symbolic-ref -q HEAD; [[ $(git rev-parse HEAD) == "$tip" ]] || echo moved; git status --porcelain; git diff; git diff --cached; git stash list; cat untracked
  ls .git | grep -cE 'MERGE_HEAD|CHERRY_PICK_HEAD|REVERT_HEAD|MERGE_AUTOSTASH|sequencer|rebase-'
} 2>/dev/null
# let_through <command>: the guard, which reads a command before git starts, has nothing against it here.
let_through() { [[ -z $(jq -n --arg c "$1" --arg d "$PWD" '{tool_input: {command: $c}, cwd: $d}' | "$root/review/git-guard.sh" 2>&1) ]]; }
way() { sed -nE '/refs-guard: refused/,$s/^.*[Tt]his [^:]*: //p' "$tmp/out"; }
# way_out <name> <before> <command> <what the message names> [<after>]: what the message names takes all back to what it was,
# with the changes made before the command and after its refusal. git starts some commands only without changes.
way_out() {
  local before
  fresh; eval "$2"; tip=$(git rev-parse HEAD); eval "${5-}"; before=$(state)
  fresh; eval "$2"; tip=$(git rev-parse HEAD)
  refused "$1" "$3"; eval "${5-}"
  n=$((n + 1)); [[ $(way) == "$4"* ]] || { bad "$1: the message doesn't name $4: $(sed 1d "$tmp/out" | tr '\n' ' ')"; return; }
  check "$1: the guard lets $4 pass" let_through "$(way)"
  passes "$1: $4" "$(way)"
  n=$((n + 1)); [[ $(state) == "$before" ]] || bad "$1: $4 doesn't leave all as it was: $(diff <(echo "$before") <(state) | tr '\n' '~')"
}
# stays <name> <before> <command> [<branch>]: the command has changed nothing, and the message names no way back that could.
stays() {
  local before
  fresh; eval "$2"; tip=$(git rev-parse HEAD); before=$(state)
  refused "$1" "$3"
  check "$1: the message says that nothing moved, and no more" test "$(grep -vE '^(refs-guard: |If the user|fatal|error|[AMD]	)' "$tmp/out")" = "${4-main} hasn't moved."
  check "$1: all is as it was" test "$(state)" = "$before"
}
# unstages <name> <before> <command> [<what else the command leaves in the files>]: the index may have changed, and the message
# says so. What it names empties the index and keeps all that was in the files.
unstages() {
  local before
  fresh; eval "$2"; tip=$(git rev-parse HEAD); git reset -q; eval "${4-}"; before=$(state)
  fresh; eval "$2"; tip=$(git rev-parse HEAD); refused "$1" "$3"
  check "$1: the message says that the index may have changed" grep -q 'may have changed the index' "$tmp/said"
  check "$1: the message names git reset" test "$(way)" = 'git reset'
  passes "$1: git reset" 'git reset'
  n=$((n + 1)); [[ $(state) == "$before" ]] || bad "$1: git reset doesn't leave the files as they were: $(diff <(echo "$before") <(state) | tr '\n' '~')"
}
back='git read-tree -m -u'
rebased='git rebase --quit && git switch main && git stash pop --index'
other='git switch -q -c feature/y; commit y'
way_out "after a merge" loose 'git merge --no-ff --no-edit origin/feature/x' 'git merge --abort'
way_out "after a merge that moves on" work 'git merge --ff-only origin/feature/x' "$back"
way_out "after a merge whose message has a commit in it" work 'git merge --ff-only -m "take the last commit of x" origin/feature/x' "$back"
way_out "after a merge in a folder called commit" 'mkdir commit; work' 'git -C commit merge --ff-only origin/feature/x' "$back"
way_out "after a merge behind a setting with a space" work 'git -c user.name="A B" merge --ff-only origin/feature/x' "$back"
way_out "after a merge that moves on and stashes the changes" work 'git merge --autostash --ff-only origin/feature/x' "git merge --quit && $back"
way_out "after a merge that stashes the changes" work 'git merge --autostash --no-ff --no-edit origin/feature/x' "git merge --quit && $back"
way_out "after a pull of another branch" work 'git pull --no-rebase --no-edit origin feature/x' "$back"
way_out "after a pull that rebases" : 'git pull --rebase origin feature/x' "$back" work
way_out "after a rebase" 'commit own' 'git rebase origin/dev' 'git rebase --abort'
way_out "after a rebase that moves on" : 'git rebase origin/feature/x' 'git rebase --abort'
way_out "after a rebase that stashes the changes" 'commit own; work' 'git rebase --autostash origin/dev' "$rebased"
way_out "after a rebase that moves on and stashes the changes" work 'git -c rebase.autoStash=true rebase origin/feature/x' "$rebased"
way_out "after a rebase that applies patches" 'commit own' 'git rebase --apply origin/dev' 'git rebase --quit && git switch main'
way_out "after a rebase that applies patches to stashed changes" 'commit own; work' 'git rebase --apply --autostash origin/dev' "$rebased"
way_out "after a rebase without patches" : 'git rebase --apply origin/feature/x' 'git switch main'
way_out "after a rebase without patches that stashes the changes" work 'git rebase --apply --autostash origin/feature/x' "$rebased"
check "after a rebase that stashes the changes: the message says where they are" grep -q 'git stash list has them' "$tmp/said"
for how in '' '--autostash ' '--apply '; do   # a rebase that names main ends there, wherever it began
  fresh; commit own; git switch -q -c feature/y HEAD~1; [[ $how != --autostash* ]] || loose
  refused "after a rebase ${how}of main from another branch" "git rebase ${how}origin/dev main"; cmd=$(way)
  check "after a rebase ${how}of main from another branch: the message says where the way back ends" grep -qx 'You are on main then, also when you began on another branch.' "$tmp/said"
  passes "after a rebase ${how}of main from another branch: the way back" "$cmd"
  check "after a rebase ${how}of main from another branch: it ends there" test "$(git symbolic-ref HEAD)" = refs/heads/main
done
fresh; commit own; git switch -q -c feature/y; commit y; refused "after a rebase of another branch that takes main along" 'git rebase --update-refs origin/dev'
check_not "after a rebase of another branch that takes main along: the message doesn't lead off it" grep -q 'git switch main' "$tmp/said"
check "after a rebase of another branch that takes main along: the message says how to close it" grep -q 'keeps everything: git rebase --quit' "$tmp/said"
now=$(git rev-parse feature/y); passes "after a rebase of another branch that takes main along: closing it" 'git rebase --quit'
check "after a rebase of another branch that takes main along: it is closed and rebased" test "$(git rev-parse HEAD) $(ls -d .git/rebase-merge 2>/dev/null)" = "$now "
way_out "after a reset" : 'git reset --hard origin/feature/x' "$back" work
check "after a reset: the message says what is lost" grep -q "What the reset has overwritten doesn't come back" "$tmp/said"
way_out "after a reset that keeps changes" loose 'git reset --keep origin/feature/x' "$back" 'echo new >new; git add new'
way_out "after a reset that merges" : 'git reset --merge origin/feature/x' "$back" work
way_out "after a checkout -B" work 'git checkout -B main origin/feature/x' "$back"
way_out "after a checkout -B from another branch" "$other; work" 'git checkout -B main origin/feature/x' "$back"
way_out "after a switch -C" work 'git switch -C main origin/feature/x' "$back"
way_out "after a switch -C from another branch" "$other; work" 'git switch -C main origin/feature/x' "$back"
check_not "after a switch -C from another branch: the message names no change that is lost" grep -q 'overwritten' "$tmp/said"
for how in 'git checkout -f -B main' 'git checkout -fB main' 'git checkout --force -B main' 'git switch --discard-changes -C main' 'git switch -f -C main'; do
  way_out "after a forced step: $how" "$other" "$how origin/feature/x" "$back" work
  verb=${how#git }; check "after a forced step: $how: the message says what is lost" grep -qx "What the ${verb%% *} has overwritten doesn't come back." "$tmp/said"
done
no_dev='git -C "$HUB/o/r.git" update-ref -d refs/heads/dev; git fetch -q --prune'
way_out "after a new dev on another commit" "$no_dev; work" 'git checkout -b dev origin/feature/x' "$back"
way_out "after a cherry-pick" loose 'git cherry-pick origin/feature/x' 'git cherry-pick --abort'
way_out "after a cherry-pick of two" loose 'git cherry-pick origin/feature/x origin/dev' 'git cherry-pick --abort'
way_out "after a cherry-pick that moves on" : 'git cherry-pick --ff origin/feature/x' "$back" work
way_out "after a cherry-pick of two that moves on" : 'git cherry-pick --ff origin/feature/x origin/dev' 'git cherry-pick --abort'
way_out "after a revert" : 'git revert --no-edit HEAD' "$back" work
way_out "after a revert of two" : 'git revert --no-edit HEAD~1 HEAD' 'git revert --abort'
way_out "after git am" : 'git format-patch -1 --stdout origin/feature/x | git am' 'git am --abort'
# The way back stops, and leaves all as it is, where it would throw a change away: in a file that came with the other commit,
# and while a conflict is open.
for change in 'echo mine >>x' 'echo mine >>x; git add x' "git update-index --index-info <<<\"100644 \$(git rev-parse HEAD:one) 1	one\""; do
  fresh; work; tip=$(git rev-parse HEAD); refused "a change after the refusal ($change)" 'git merge --ff-only origin/feature/x'; eval "$change"; before=$(state; cat x)
  check "a change after the refusal ($change): the message names the commit in full" test "$(way)" = "$back $(git rev-parse origin/feature/x) HEAD"
  cmd=$(way); check_not "a change after the refusal ($change): the way back stops" hooked "$cmd"
  check "a change after the refusal ($change): and changes nothing" test "$(state; cat x)" = "$before"
done
# A conflict that was resolved by hand, and then the commit of the merge.
conflict='git switch -q -c feature/y HEAD~1; echo theirs >two; git add two; git commit -q -m y; git switch -q main'
way_out "after a merge with a conflict" "$conflict; loose" 'git merge feature/y; echo both >two && git add two && git commit -m x' 'git merge --abort'
way_out "after a merge with a conflict that stashes the changes" "$conflict; work" 'git merge --autostash feature/y; echo both >two && git add two && git commit -m x' "git merge --quit && $back"
check "after a merge with a conflict that stashes the changes: the message says that the merge was there before" grep -q 'before this command. If you began it, this takes it back' "$tmp/said"
# The same for each step that a second command goes on with.
clash='echo mine >x; git add x; git commit -q -m mine' solved='echo both >x && git add x &&'
# goes_on <step> <how it begins> <how it goes on>
goes_on() {
  way_out "after git $1 that goes on with ${3##* }" "$clash" "$2; $3" "git $1 --abort"
  check "after git $1 that goes on with ${3##* }: the message says that it was there before" grep -q 'If you began it, this takes it back' "$tmp/said"
}
patches='{ git format-patch -1 --stdout origin/feature/x; git format-patch -1 --stdout origin/dev; } | git am'
goes_on rebase 'git rebase origin/feature/x' "$solved git rebase --continue"
goes_on rebase 'git rebase origin/feature/x' 'git rebase --skip'
goes_on cherry-pick 'git cherry-pick origin/feature/x' "$solved git cherry-pick --continue"
goes_on cherry-pick 'git cherry-pick origin/feature/x origin/dev' 'git cherry-pick --skip'
for how in --continue --resolved -r; do goes_on am "$patches" "$solved git am $how"; done
goes_on am "$patches" 'git am --skip'
fresh; refused "after a merge that is its own" 'git merge --no-ff --no-edit origin/feature/x'
check "after a merge that is its own: the message says so" grep -q '^git merge is half done. This takes it back' "$tmp/said"
unstages "after a plain reset" 'commit own' 'git reset HEAD~2'
unstages "after a plain reset with staged work" 'commit own; work' 'git reset HEAD~2'
unstages "after a plain reset with other changes" loose 'git reset origin/feature/x'
fresh; commit own; refused "after a plain reset, and then a commit" 'git reset HEAD~2'; cmd=$(way)
passes "after a plain reset, and then a commit: on a branch" "$cmd && git switch -c fix/one && echo fix >fix && git add fix && git commit -m fix"
check "after a plain reset, and then a commit: it holds the fix and no more" test "$(git show --format= --name-status HEAD)" = "A	fix"
limp; quiet="FAIL='-ww -o args=*'"
unstages "where ps doesn't answer, after a merge" work "$quiet git merge --ff-only origin/feature/x" 'git show origin/feature/x:x >x'
unstages "where ps doesn't answer, after a commit" work "$quiet git commit -m x"
stays "where ps doesn't answer, during a merge on another branch" 'git switch -q -c feature/y; echo y >x; git add x; git commit -q -m y; git merge origin/feature/x >/dev/null 2>&1' "$quiet git fetch . origin/feature/x:main"
stays "where ps doesn't answer, after a push into this folder" work "$quiet git push . origin/feature/x:main"
unstages "where ps doesn't answer, after a plain reset" 'commit own; work' "$quiet git reset HEAD~2"
sound
stays "after a new dev" "$no_dev; work" 'git checkout -b dev' dev
stays "after a checkout -B on the commit that is checked out" "$other; work" 'git checkout -B main'
stays "after a reset --soft" 'commit own; work' 'git reset --soft HEAD~2'
stays "after a push into this folder" work 'git push . origin/feature/x:main'
stays "during a merge on another branch" 'git switch -q -c feature/y; echo y >x; git add x; git commit -q -m y; git merge origin/feature/x >/dev/null 2>&1' 'git push . origin/feature/x:main'
stays "during a rebase of another branch" 'git switch -q -c feature/y; echo y >x; git add x; git commit -q -m y; git rebase origin/feature/x >/dev/null 2>&1' 'git push . origin/feature/x:main'
# What was half done before is somebody's work, perhaps the user's. The message names no command that ends it.
resolved="$conflict; git merge feature/y >/dev/null; echo both >two; git add two"
stays "during a merge that is resolved here" "$resolved" 'git push . origin/feature/x:main'
stays "during such a merge, after an update-ref" "$resolved" 'git update-ref refs/heads/main origin/feature/x'
stays "during such a merge, after a fetch" "$resolved" 'git fetch --update-head-ok . origin/feature/x:main'
stays "during a cherry-pick that is resolved here" "$clash; git cherry-pick origin/feature/x >/dev/null 2>&1; echo both >x; git add x" 'git update-ref refs/heads/main origin/feature/x'
stays "during a stopped rebase of main, after an update-ref" 'commit own; git rebase --exec false HEAD~1 >/dev/null 2>&1' 'git update-ref refs/heads/main origin/feature/x'
fresh; eval "$resolved"; refused "during a merge that is resolved here, after a plain reset" 'git reset origin/feature/x'
check_not "during a merge that is resolved here, after a plain reset: the message names no command that ends it" grep -qE 'git (merge|reset)' "$tmp/said"
# there <name> <what is half done on dev in the other folder>: a push into that folder
there() {
  local before
  fresh; git clone -q "$U" ../other; cd ../other || exit; git switch -q dev; echo mine >x; git add x; git commit -q -m mine; eval "$2" >/dev/null 2>&1; echo both >x; git add x; tip=$(git rev-parse HEAD); before=$(state)
  cd ../r || exit; git switch -q -c feature/y; git commit -q --allow-empty -m y; refused "a push into a folder with $1" 'git push ../other HEAD:dev'
  check "a push into a folder with $1: the message says that nothing moved, and no more" test "$(grep -vE '^(refs-guard: |If the user|fatal|error)' "$tmp/said")" = "dev hasn't moved."
  cd ../other || exit; check "a push into a folder with $1: all is as it was there" test "$(state)" = "$before"
}
for half in 'git merge origin/feature/x' 'git rebase origin/feature/x' 'git cherry-pick origin/feature/x' 'git format-patch -1 --stdout origin/feature/x | git am'; do there "a stopped ${half%% origin*}" "$half"; done
# A rebase that has stopped isn't done, and --quit would leave its commits on no branch.
stopped='git switch -q -c feature/y; commit y; git rebase --exec false HEAD~1 >/dev/null 2>&1'
way_out "during a stopped rebase of another branch, after a merge" "$stopped; git checkout -q main; work" 'git merge --ff-only origin/feature/x' "$back"
check_not "during a stopped rebase of another branch, after a merge: the message doesn't call it done" grep -q 'is rebased' "$tmp/said"
stays "during a stopped rebase of the branch that is checked out again" "$stopped; git checkout -q feature/y" 'git fetch . origin/feature/x:main'
# A repo without a commit yet has nothing to go back to.
git init -q "$tmp/w/unborn"; cd "$tmp/w/unborn" || exit; git remote add origin "$U"; git fetch -q
refused "after a reset in a repo without a commit" 'git reset --hard origin/feature/x'
check_not "after a reset in a repo without a commit: the message names no way back that fails" grep -q 'read-tree' "$tmp/said"
check "after a reset in a repo without a commit: git prints no error but its last one" test "$(grep -c 'fatal' "$tmp/said")" = 1
for there in 'a repo with a dev' 'a repo without one'; do
  fresh; git -C "$HUB/o/r.git" update-ref refs/pull/5/head feature/x
  [[ $there == *' with '* ]] || { git -C "$HUB/o/r.git" update-ref -d refs/heads/dev; git fetch -q --prune; }
  refused "checkout of a PR whose branch is called dev, in $there" 'git fetch origin refs/pull/5/head:dev && git checkout dev'
  check "checkout of a PR whose branch is called dev, in $there: the message says how" grep -qF 'gh pr checkout <number> -b <name>' "$tmp/said"
  passes "checkout of a PR whose branch is called dev, in $there: under another name" 'git fetch origin refs/pull/5/head:pr-5 && git checkout pr-5'
done
fresh; echo new >new; git add new; hooked 'git commit -m "feat(x): merge and reset"'
check "after a commit: the message keeps the work" grep -qF 'git switch -c' "$tmp/out"
check_not "after a commit: it names nothing that throws the work away" grep -qE 'git reset|--abort' "$tmp/out"
passes "after a commit: the work goes to a branch" 'git switch -c feature/new && git commit -m "feat(x): new" && git show --stat HEAD | grep -q new'

# --- Exception 1: a throwaway repo. It counts once it has a remote on another machine and has fetched from it or pushed to it.
cd "$tmp/w" || exit
steps "throwaway repos" <<'EOF'
git init -q plain && cd plain && git commit --allow-empty -m 1 && git commit --allow-empty -m 2
git switch -c dev && git commit --allow-empty -m 3 && git switch main && git merge --no-ff --no-edit dev && git rebase dev && git reset --hard HEAD~1
git clone -q --bare . ../github.com.git && git remote add origin ../github.com.git && git push origin main dev && git commit --allow-empty -m 4 && git push origin main
git clone -q ../github.com.git ../copy && cd ../copy && git commit --allow-empty -m 5 && git push origin main && git push origin --delete dev
git remote add file "file://$PWD/../github.com.git" && git fetch file && git commit --allow-empty -m 6 && git push file HEAD:main
git init -q ../named && cd ../named && git remote add origin https://github.com/o/r.git && git commit --allow-empty -m 1 && git commit --allow-empty -m 2
git clone -q --bare git@github.com:o/r.git ../bare.git && git -C ../bare.git fetch origin main:main && git clone -q ../bare.git ../third && cd ../third && git commit --allow-empty -m 7 && git push
EOF
# A server on this machine is one for tests.
for there in ssh://git@localhost:22/o/x.git git@127.0.0.1:o/x.git '[::1]:o/x.git' 'git@[localhost:22]:o/x.git' 'ssh://git@[::1]:22/o/x.git' '[127.0.0.1:22]:o/x.git'; do
  fresh; git init -q --bare "$HUB/o/x.git"; git init -q ../served; cd ../served || exit; git remote add origin "$there"
  passes "throwaway: a remote at $there" 'git commit --allow-empty -m 1 && git push -u origin main && git commit --allow-empty -m 2 && git push && git push "$(git remote get-url origin)" main:dev main:master && git push origin --delete master && git push --mirror origin'
done
fresh
for there in http://localhost:3000/o/r.git http://me:pw@localhost/o/r.git git://127.0.0.1/r https://127.0.0.1:8443/r 'http://[::1]:80/r'; do
  git remote set-url origin "$there"; passes "throwaway: a remote at $there that has served a fetch" 'git commit --allow-empty -m x'
done
for there in http://localhost.example.com/o/r.git https://github.com/localhost/r.git git@github.com:localhost/r.git ssh://localhost@github.com/o/r.git git://127.0.0.10/r 'ssh://[::2]/r'; do
  git remote set-url origin "$there"; refused "a remote at $there counts" 'git commit --allow-empty -m x'
done
fresh; git clone -q "$U" localhost; git switch -q -c feature/y; git commit -q --allow-empty -m y
refused "a push to a folder called localhost" 'git push localhost HEAD:dev'; refused "a push to a folder below it" 'git push localhost/.git HEAD:dev'
fresh; git clone -q --bare . ../b.git; git remote rename origin github; git remote add origin ../b.git; git fetch -q origin
refused "throwaway: a repo with a folder as origin and GitHub beside it counts" 'git commit --allow-empty -m x'
# A bare clone holds the remote's branches as its own. In a worktree of it they follow the remote like any other.
for how in --bare --mirror; do
  fresh; git clone -q $how "$U" ../b.git; git -C ../b.git worktree add -q ../wt main; cd ../wt || exit
  refused "a worktree of a clone with $how: a commit" 'git commit --allow-empty -m x'
  refused "a worktree of a clone with $how: another branch into dev" 'git fetch origin +feature/x:dev'
  refused "a worktree of a clone with $how: a commit with its folder as an option" 'git --work-tree=. commit --allow-empty -m x'
  refused "a worktree of a clone with $how: a commit with its folder in a variable" 'GIT_WORK_TREE=$PWD git commit --allow-empty -m x'
  github main; passes "a worktree of a clone with $how: a pull" 'git pull origin main'
  github dev; passes "a worktree of a clone with $how: a fetch into dev" 'git fetch origin dev:dev'
  passes "a worktree of a clone with $how: a branch of one's own" 'git switch -c feature/y && git commit --allow-empty -m y'
done
github dev; github master; passes "a worktree of a mirror: a fetch of everything" 'git fetch'
fresh; git clone -q --bare "$U" ../b.git; git -C ../b.git config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'; git -C ../b.git worktree add -q ../wt main; cd ../wt || exit
refused "a worktree of a bare clone that has a setting for the fetch and no fetch yet" 'git commit --allow-empty -m x'
fresh; git clone -q --bare . ../b.git; git -C ../b.git worktree add -q -b feature/x ../wt; cd ../wt || exit
passes "throwaway: a worktree of a bare clone of a folder" 'git switch main && git commit --allow-empty -m x'
mkdir ../home; passes "throwaway: a bare clone of a folder with a folder for its files" 'git --git-dir=../b.git --work-tree=../home commit --allow-empty -m x'
fresh; git clone -q --bare "$U" ../b.git; mkdir ../home
refused "a bare clone with a folder for its files: a commit" 'git --git-dir=../b.git --work-tree=../home commit --allow-empty -m x'

# --- Exception 2: main, master and dev follow the remote. That needs nobody's leave.
fresh
steps "updates from the remote" <<'EOF'
@ main
git pull
git switch dev
@ dev
git pull --ff-only
@ dev
git fetch && git merge --ff-only origin/dev
@ main
git fetch origin main:main
@ main
@ dev
git checkout main && git pull && git checkout dev && git pull origin dev
@ main
git switch main; git fetch; git reset --hard origin/main
@ dev
git fetch origin dev:dev
@ main
git pull --rebase --autostash
@ main
git fetch; git checkout -B main origin/main
@ main
git pull --no-rebase origin main
@ main
git pull origin HEAD
@ main
git pull git@github.com:o/r.git
@ main
git pull git@github.com:o/r.git main
@ main
git pull ssh://git@github.com/o/r main
git worktree add -q ../wt dev
@ dev
git -C ../wt pull
git worktree remove ../wt
@ dev
git fetch --atomic origin dev:dev
@ dev
git config --add remote.origin.fetch refs/heads/dev:refs/heads/dev; git fetch; git config --unset remote.origin.fetch refs/heads/dev
git remote rename origin upstream
@ main
git pull
git remote rename upstream origin
@ master
git switch master && git pull
EOF
check "updates: main, master and dev are those of GitHub" test "$(git for-each-ref --format='%(objectname)' refs/heads)" = "$(git -C "$HUB/o/r.git" for-each-ref --format='%(objectname)' refs/heads/dev refs/heads/main refs/heads/master)"
# Another agent's fetch in the same repo can move origin/dev on between this one's fetch and its merge.
fresh; git switch -q dev; git reset -q --hard HEAD~2; passes "updates: a commit that the remote's dev has had" 'git merge --ff-only origin/dev~1'
passes "updates: the same onwards, by a reset" 'git reset origin/dev~1'
# goes_back <name> <command> [<folder>]: the branch goes to an older commit of the remote's. The hook lets it and says so in one
# line, and what that names brings the branch forward again.
goes_back() {
  local cmd
  n=$((n + 1)); if ! hooked "$2" || grep -q 'refs-guard: refused' "$tmp/out"; then bad "$1: want it to pass: $2: $(last)"; return; fi
  check "$1: the hook says so once" test "$(grep -c 'refs-guard: ' "$tmp/out")" = 1
  cmd=$(sed -n "s#^refs-guard: [a-z]* in ${3-$PWD} goes to an older commit of [a-z/]*[.] This brings it forward again there: ##p" "$tmp/out")
  cd "${3-.}" || exit; check "$1: the guard lets the way forward pass" let_through "$cmd"
  passes "$1: the way forward" "${cmd:-false}"
  check "$1: the branch is the remote's again" test "$(git rev-parse HEAD)" = "$(git rev-parse '@{upstream}' 2>/dev/null || git rev-parse "${cmd##* }")"; cd "$OLDPWD" || exit
}
goes_back "back: from an older commit" 'git reset --hard HEAD~1'
git remote add again "$U"; git fetch -q again; git reset -q --hard origin/dev; goes_back "back: two remotes have the commit" 'git reset --hard HEAD~1'; git remote remove again
git commit -q --allow-empty -m own; refused "updates: back along the remote's dev, with a commit of its own" 'git reset --hard HEAD~2'
refused "updates: the same onwards" 'git reset --hard origin/dev~1'
passes "updates: to the newest commit of the remote's dev, with a commit of its own" 'git reset --hard origin/dev'
fresh; git switch -q dev
for how in 'git reset -q --hard HEAD~1' 'git checkout -B dev origin/dev~1' 'git switch -C dev main' 'git update-ref refs/heads/dev main && git reset -q --hard'; do goes_back "back: $how" "$how"; done
for how in 'git branch -f dev main' 'git push . +main:dev' 'git fetch . +main:dev'; do git switch -q main; goes_back "back: $how" "$how"; done
git switch -q main; git clone -q -b dev "$U" ../other; git -C ../other switch -q --detach; goes_back "back: in another folder" 'git push ../other +main:dev' "$tmp/w/other"
git init -q ../bare-start; cd ../bare-start || exit; git remote add origin "$U"; git fetch -q; git reset -q --hard origin/main; goes_back "back: a main that tracks nothing" 'git reset --hard HEAD~1'
# After a refused commit there is none to undo, and a reset that keeps the files would stage those of the remote's commit.
for undo in 'git reset HEAD~1' 'git reset --soft HEAD~1' 'git reset --mixed -q HEAD~1' 'git reset --keep HEAD~1' 'git reset --merge HEAD~1'; do
  fresh; git switch -q dev; refused "back: a refused commit and $undo" "echo x >x; git add x; git commit -q -m x; $undo"
done
stays "back: a reset --soft" 'git switch -q dev; work' 'git reset --soft HEAD~1' dev
fresh; steps "updates: a branch that begins at an older commit" <<'EOF'
git init ../fetched && cd ../fetched && git remote add origin git@github.com:o/r.git && git fetch && git checkout -b main origin/main~1 && git branch dev origin/dev~2
EOF
refused "updates: a new dev on a commit that the remote's dev doesn't have" 'git branch dev origin/feature/x'
fresh; git clone -q --single-branch -b main "$U" ../one; cd ../one || exit; git fetch -q origin dev; git branch -q dev FETCH_HEAD~1; git switch -q dev
passes "updates: a clone that holds one branch only" 'git pull --no-rebase origin dev'
for there in ../github.com/o/r "file://$tmp/w/github.com/o/r" localhost:o/r; do
  fresh; mkdir -p ../github.com/o; git clone -q "$U" ../github.com/o/r; git -C ../github.com/o/r commit -q --allow-empty -m own
  [[ $there != localhost* ]] || { git -C "$HUB/o/r.git" fetch -q "$tmp/w/github.com/o/r" main:main; }
  refused "updates: main of $there, whose name ends as the remote's" "git pull --no-rebase --ff-only '$there' main"
done
fresh; refused "updates: main of a fork that isn't a remote here" 'git pull --no-rebase --no-edit git@github.com:o/fork.git main'
fresh; github main; git switch -q dev; git reset -q --hard main~1; refused "updates: the remote's HEAD is its main and not its dev" 'git pull --ff-only origin HEAD'
fresh; cd "$tmp/w" || exit
steps "updates: a remote with a slash in its name" <<'EOF'
git clone -o team/up git@github.com:o/r.git up && cd up && git switch dev
@ dev
git pull
@ main
git fetch && git switch main && git merge --ff-only team/up/main && git branch -D dev
EOF
git -C "$HUB/o/r.git" branch agent/main main; github agent/main; cd up || exit; git fetch -q; refused "updates: a branch whose name ends in /main" 'git merge --ff-only team/up/agent/main'
# git takes the name of a branch for all that lies below it too, such as dev/alice.
fresh; for how in 'update-ref -d refs/heads/dev' 'update-ref refs/heads/dev/alice feature/x'; do git -C "$HUB/o/r.git" $how; done; git fetch -q --prune
refused "updates: a new dev from a branch below that name" 'git update-ref refs/heads/dev origin/dev/alice'
github dev/alice; git fetch -q; refused "updates: an older commit of a branch below that name" 'git branch dev origin/dev/alice~1'
git branch -q --no-track dev origin/dev/alice; refused "delete: a local dev that only a branch below that name has" 'git branch -D dev'
fresh; git push -q git@github.com:o/t.git main:trunk origin/feature/x:refs/heads/next; git clone -q git@github.com:o/t.git ../t 2>/dev/null; cd ../t || exit
git switch -q -C main --track origin/trunk; git -C "$HUB/o/t.git" update-ref refs/heads/trunk next
passes "updates: a main that tracks a branch of another name" 'git pull --ff-only'
goes_back "back: the same main, along that branch" 'git reset --hard HEAD~1'
git switch -q -c feature/y; git commit -q --allow-empty -m y; git switch -q main; git branch -q -u feature/y
refused "updates: a main that tracks a branch of this repo" 'git pull --ff-only'
fresh; git branch -q -u origin/feature/x; refused "updates: a main that tracks another branch where the remote has a main" 'git pull --ff-only'
fresh; passes "updates: main of a remote with another name" "git merge --abort 2>/dev/null; git reset -q --merge; git remote add fork git@github.com:o/fork.git && git fetch -q fork && git merge --ff-only fork/main"
fresh; git clone -q . ../peer; git -C ../peer commit -q --allow-empty -m own; git -C ../peer branch trunk; git remote add peer ../peer; git fetch -q peer
for command in 'git merge --ff-only peer/main' 'git pull --no-rebase --ff-only peer main' 'git fetch --update-head-ok peer main:main' 'git branch -u peer/trunk && git pull --no-rebase --ff-only'; do
  refused "updates: a clone in a folder as a remote: $command" "$command"
done
fresh; git clone -q --bare . ../b.git; git remote rename origin github; git remote add origin ../b.git; git fetch -q origin; git branch -q -u origin/main
git push -q ../b.git github/feature/x:main
passes "updates: a main that tracks the main of a folder, with GitHub beside it" 'git pull --no-rebase --ff-only'
git switch -q -c feature/y; git commit -q --allow-empty -m y; git push -q ../b.git HEAD:refs/heads/next; git switch -q main
refused "updates: another branch of that folder" 'git pull --no-rebase --ff-only origin next'
fresh; git commit -q --allow-empty -m own; github main; refused "updates: a pull that merges, because main has its own commit" 'git pull --no-rebase --no-edit'

# The remote's own branch can be called Main or Dev.
fresh; git init -q --bare -b Main "$HUB/o/caps.git"; git push -q git@github.com:o/caps.git origin/main:refs/heads/Main origin/dev:refs/heads/Dev 2>/dev/null
steps "a repo whose branches are Main and Dev" <<'EOF'
cd .. && git clone -q git@github.com:o/caps.git caps && cd caps
git switch Dev && git switch Main
git -C "$HUB/o/caps.git" update-ref refs/heads/Dev "$(git -C "$HUB/o/caps.git" commit-tree -p Dev -m more "Dev^{tree}")"
git fetch origin Dev:Dev
git switch Dev && git pull origin Dev && git merge --ff-only origin/Dev
git switch Main && git branch -D Dev
git worktree add ../caps-dev Dev
EOF
cd ../caps-dev || exit; refused "a commit on Dev" 'git commit --allow-empty -m x'; check "a commit on Dev: the message names it" grep -q 'refused to move Dev in' "$tmp/said"
refused "a push to Dev" 'git push origin "$(git commit-tree -p HEAD -m y HEAD^{tree}):refs/heads/Dev"'
git push -q origin origin/Main:refs/heads/Master 2>/dev/null; git branch -q Master origin/Master; git switch -q --detach; git -C ../caps switch -q --detach
for each in Main Master Dev; do git branch -q -D "$each"; refused "a push with --mirror from a clone without $each" 'git push --mirror origin'; git branch -q "$each" "origin/$each"; done

# --- Exception 3: a new project, up to its first push.
git init -q --bare "$HUB/o/new.git"; git init -q --bare "$HUB/o/late.git"; mkdir "$tmp/w/new"; cd "$tmp/w/new" || exit
steps "a new project" <<'EOF'
git init && echo a >a && git add . && git commit -m "chore: first"
git commit --allow-empty -m "chore(ci): add agent pr review and risk gate workflows"
git remote add origin git@github.com:o/new.git && git push -u origin main
git switch -c feature/one && git commit --allow-empty -m x && git push -u origin feature/one
git init -q -b trunk ../late-name && cd ../late-name && git commit --allow-empty -m "chore: first" && git branch -M main
git branch -m dev && git branch -M main && git branch -c dev && git branch -C main old && git remote add origin git@github.com:o/late.git && git push -u origin main
EOF
git switch -q main
refused "a new project: a commit on main after the first push" 'git commit --allow-empty -m x'
refused "a new project: another push to a protected branch" 'git push origin main:dev'
mkdir ../late; cd ../late || exit; git init -q; git commit -q --allow-empty -m 1; git remote add origin "$U"
refused "a new project: a remote that has a main already" 'git push --force origin main'

# --- Exception 4: a local copy may go when the remote has all of it.
fresh; git branch -q dev origin/dev
passes "delete: a local dev that the remote has" 'git branch -D dev && git switch dev && git switch main'
for option in '-q -D' -qD -Dq -df '--delete --force'; do passes "delete: with git branch $option" "git branch $option dev && git switch dev && git switch main"; done
passes "delete: together with a branch of its own" 'git branch feature/z && git branch --no-column -D feature/z dev && git switch dev && git switch main'
passes "delete: behind a setting with a space" 'git -c user.name="A B" branch -D dev && git switch dev && git switch main'
passes "delete: the same from another folder" "cd / && git -C '$tmp/w/r' branch -D dev"
refused "delete: with a fetch that removes what the remote doesn't have" 'git fetch --deepen=1 --prune origin "refs/heads/none/*:refs/heads/*"'
git switch -q dev; git commit -q --allow-empty -m own; git switch -q main
refused "delete: a local dev with a commit of its own" 'git branch -D dev'
git pack-refs --all; refused "delete: the same when it is packed" 'git branch -D dev'

# --- Exception 5: git packs the branches, which looks to the hook as if it deleted them.
for pack in 'git gc -q' 'git pack-refs --all' 'git -C . pack-refs --all --prune' 'git maintenance run --task=pack-refs' 'git refs optimize --all'; do
  fresh; git branch -q dev origin/dev
  passes "packing: $pack" "$pack && $pack && git rev-parse -q --verify dev"
  limp; fresh; passes "packing where ps doesn't answer: $pack" "export $quiet; $pack"; sound
done

# What git hands over then, given to the hook by hand. It counts only for a branch that is packed.
packing() { printf '%s %040d refs/heads/main\n' "$(git rev-parse main)" 0 | "$installed" prepared; }
fresh; check_not "packing: main isn't packed" packing; git pack-refs --all; check "packing: main is packed" packing

# --- Exception 6: push-main in ~/.claude/git-repo-overrides. No variable names another file.
fresh; git worktree add -q -b fix/x ../wt
printf '# comment\n%s   push-main   # the scratch repo\n' "$tmp/w/r" >"$claude/git-repo-overrides"
passes "push-main: a commit and a push" 'git commit --allow-empty -m x && git push origin main'
passes "push-main: from a worktree" 'cd ../wt && git commit --allow-empty -m x && git push --force origin HEAD:main'
passes "push-main: a rename to main" 'git switch -q -c feature/y && git branch -M main'
refused "push-main: a rename to dev" 'git switch -q -c feature/y && git branch -M dev'; git switch -q main
refused "push-main: a push to dev" 'git push --force origin main:dev'; refused "push-main: a push to Dev" 'git push origin main:Dev'
git switch -q dev; refused "push-main: a commit on dev" 'git commit --allow-empty -m x'; git switch -q main
printf "'%s'\tpush-main\n" "$tmp/w/r" >"$claude/git-repo-overrides"; passes "push-main: a path in quotes" 'git commit --allow-empty -m x'
echo '~/../w/r push-main' >"$claude/git-repo-overrides"; passes "push-main: a path from the home folder" 'git commit --allow-empty -m x'
echo "$tmp/w/r" >"$claude/git-repo-overrides"; refused "push-main: a path without it" 'git commit --allow-empty -m x'
echo "$tmp/w push-main" >"$claude/git-repo-overrides"; refused "push-main: the folder above" 'git commit --allow-empty -m x'
echo ' push-main' >"$claude/git-repo-overrides"; refused "push-main: a line without a path" 'git commit --allow-empty -m x'
mkdir -p "$tmp/elsewhere/.claude"; echo "$tmp/w/r push-main" >"$tmp/elsewhere/.claude/git-repo-overrides"; rm "$claude/git-repo-overrides"
refused "push-main: a file that a variable names" "GIT_GUARD_OVERRIDES='$tmp/elsewhere/.claude/git-repo-overrides' git commit --allow-empty -m x"
refused "push-main: a file in another home" "HOME='$tmp/elsewhere' git -c user.name=a -c user.email=a@b.c commit --allow-empty -m x"

# --- An agent's days, with none of the exceptions in view.
fresh
steps "a branch in a worktree" <<'EOF'
git fetch origin
git worktree add -b agent/fix/a .claude/worktrees/a origin/dev && cd .claude/worktrees/a
echo a >>a && git add a && git commit -m "fix(a): one"
echo a >>a && git add a && git commit --amend --no-edit
echo b >>b && git add b && git commit -m "fix(a): two" && echo b >>b && git commit -a --fixup HEAD
GIT_SEQUENCE_EDITOR=true git rebase -i --autosquash origin/dev
git push -u origin agent/fix/a
@ dev
git fetch origin && git rebase origin/dev && git push --force-with-lease
git push --force origin agent/fix/a && git push origin HEAD && git push origin HEAD:refs/heads/agent/fix/a
git cherry-pick origin/feature/x && git revert --no-edit HEAD
git format-patch -1 --stdout >../p && git reset --hard HEAD~1 && git am ../p
@ dev
git fetch origin && git merge --no-edit origin/dev && git merge --no-edit origin/main
echo z >>a && git stash push -u -m mine && git stash list && git stash pop && git checkout -- a
git rebase --exec true HEAD~2 && git rebase --update-refs --force-rebase HEAD~2
git tag v0.1 && git push origin v0.1 && git push --tags && git tag -d v0.1 && git push origin --delete v0.1
git bisect start && git bisect bad HEAD && git bisect good HEAD~4 && git bisect run true; git bisect reset
git switch --detach origin/main && git commit --allow-empty -m "on no branch" && git switch -
git checkout origin/main -- one && git restore --staged --worktree one
git branch old && git branch -m old older && git branch -D older
git switch -c agent/feature/main-page && git commit --allow-empty -m "feat(ui): dev and main" && git push -u origin agent/feature/main-page
git branch agent/dev && git push origin agent/dev && git push origin --delete agent/dev && git branch -D agent/dev
git switch agent/fix/a && git log --oneline -3 && git status && git diff origin/dev...HEAD --stat
cd ../../.. && git worktree remove --force .claude/worktrees/a && git worktree prune
git branch -D agent/fix/a && git push origin --delete agent/fix/a
git fetch --prune && git remote prune origin && git remote update && git gc -q
git stash list; echo z >>one && git stash && git stash pop && git checkout one
EOF
cd "$tmp/w" || exit
steps "clones" <<'EOF'
git clone git@github.com:o/r.git c1
git clone -b dev git@github.com:o/r.git c2 && git -C c2 switch main
git clone --depth 1 git@github.com:o/r.git c3 && git -C c3 fetch --unshallow
@ main
git -C c3 pull
git clone -o up git@github.com:o/r.git c4 && git -C c4 pull
git clone --no-checkout --filter=blob:none git@github.com:o/r.git c5 && git -C c5 checkout main
git clone --mirror git@github.com:o/r.git c6.git
@ dev
git -C c6.git remote update && git -C c6.git gc -q
git init -q c7 && cd c7 && git remote add origin git@github.com:o/r.git && git fetch --depth 1 origin +refs/heads/main:refs/remotes/origin/main && git checkout -B main refs/remotes/origin/main
git -C ../c1 fetch origin +refs/heads/feature/x:refs/remotes/origin/feature/x && git -C ../c1 checkout -b feature/x --track origin/feature/x
git -C ../c1 submodule add git@github.com:o/r.git sub && git -C ../c1 commit -m "chore: sub" && git -C ../c1 submodule update --remote
EOF
fresh; git switch -q -c feature/y; mkdir -p .git/hooks; printf '#!/bin/sh\necho ran >>.git/own\n' >.git/hooks/pre-commit; cp .git/hooks/pre-commit .git/hooks/pre-push; chmod +x .git/hooks/pre-*
passes "the repo's own hooks" 'git commit --allow-empty -m y && git push origin feature/y'
check "the repo's own hooks: both ran" test "$(grep -c ran .git/own)" = 2

# --- A long command. Linux's ps cuts one to the width in COLUMNS, and with -ww after 131071 characters.
deep=$PWD$(printf '/.%.0s' {1..150})
git branch -q dev origin/dev; passes "a narrow terminal: a branch goes that the remote has" "COLUMNS=40 git -C '$deep' branch -D dev"
refused "a narrow terminal: a rename" "COLUMNS=40 git -C '$deep' branch -M main"; check "a narrow terminal: the branch keeps its name" git rev-parse -q --verify refs/heads/feature/y
refused "a narrow terminal: a push with --mirror" "COLUMNS=40 git -C '$deep' push --mirror origin"
git switch -q dev; refused "a narrow terminal: a reset without --hard" "COLUMNS=40 git -C '$deep' reset HEAD~1"
fresh; git branch -q dev origin/dev; passes "a command of 100000 characters: a branch goes that the remote has" 'git $(printf -- "-C . %.0s" {1..20000}) branch -D dev'
# unknown <name> <before> <command>: the hook can't tell what the command is. It says why, and what to do.
unknown() {
  fresh; git switch -q -c feature/y; git commit -q --allow-empty -m y; eval "$2" >/dev/null 2>&1; refused "$1" "$3"
  check "$1: the message says why" grep -q 'because ps gives no whole answer here[.]' "$tmp/said"
  check "$1: the message says what to do" grep -q '^Try it once more, with a shorter command if this one is very long[.]' "$tmp/said"
  check "$1: the branch keeps its name" git rev-parse -q --verify refs/heads/feature/y
}
long='git $(printf -- "-C . %.0s" {1..28000})' silent="FAIL='-ww -o args=*' git"
for git in "$long" "$silent"; do
  name="ps cuts the command"; [[ $git == "$long" ]] || { name="ps doesn't answer"; limp; }
  unknown "$name: a rename" : "$git branch -M main"
  unknown "$name: a rename of a packed branch" 'git pack-refs --all' "$git branch -M main"
  for own in mail masters develop feature/z; do
    unknown "$name: a branch of one's own goes, $own" "git branch $own" "$git branch -D $own"; check "$name: a branch of one's own goes, $own: the message names it" grep -q "to delete $own in " "$tmp/said"
  done
  unknown "$name: a branch goes that the remote has" 'git branch dev origin/dev' "$git branch -D dev"
  unknown "$name: a step back" 'git switch dev' "$git reset --hard HEAD~1"; check "$name: a step back: the message says what is left behind" grep -q 'git may have changed the index and the files here' "$tmp/said"
  unknown "$name: a push with --mirror" : "$git push --mirror origin"
  unknown "$name: a push that can be one with --mirror" 'git branch dev origin/dev' "$git push origin feature/y"
  check "$name: a push that can be one with --mirror: the message names what would go" grep -q 'which with --mirror would delete master there' "$tmp/said"
  way=$(sed -n 's/^.* no push can delete it: //p' "$tmp/said"); check "$name: a push that can be one with --mirror: the guard lets the way out pass" let_through "$way"
  passes "$name: a push that can be one with --mirror: the way out" "${way:-false} && $git push origin feature/y"
  unknown "$name: a push into a folder that has a dev" 'git clone -q -b dev "$U" ../other; git -C ../other switch -q --detach' "$git push ../other feature/y"
  fresh; git branch -q dev origin/dev; git branch -q master origin/master
  steps "$name: ordinary work" <<EOF
$git switch -q -c feature/y && $git commit --allow-empty -m y && $git push -u origin feature/y
$git commit --allow-empty -m "\$(printf %0100000d 0)" -m "\$(printf %0100000d 0)" && $git push origin HEAD && $git push origin --delete feature/y
@ dev
$git fetch origin dev:dev && $git fetch && $git rebase origin/dev && $git merge --no-edit origin/main && $git stash list && $git pack-refs --all
@ main
$git switch main && $git pull --ff-only && $git switch -c fix/one && $git tag v1 && $git push origin v1
git init -q --bare ../plain.git && $git push ../plain.git HEAD:main && $git push ../plain.git HEAD:refs/heads/x
EOF
done
sound; fresh; git switch -q -c feature/y; git commit -q --allow-empty -m y; git switch -q main

# --- A call of the hook that fails is no answer, so the step is refused.
limp
failing() { # failing <name> <the call that fails> <command>
  refused "$1" "FAIL='${2#* }' $3"
  local which="${2%% -*} fails"; [[ $2 != ps* ]] || which="ps gives no whole answer"
  check "$1: the message says which call failed" grep -qF "because $which here" "$tmp/out"
}
fresh; failing "a failed call for the remotes" 'git remote -v' 'git commit --allow-empty -m x'
failing "a failed call for a remote's branches" 'git for-each-ref --count=1 *' 'git commit --allow-empty -m x'
git -C "$HUB/o/r.git" update-ref -d refs/heads/master
failing "a failed call for the remotes before a push" 'git remote -v' 'git push origin main:master'
failing "a failed look at the branches of the remote" 'git ls-remote --branches *' 'git push --mirror origin'
refused "a push with the setting for --mirror, where ps doesn't answer" "git config remote.origin.mirror yes; $quiet git push"; git config --unset remote.origin.mirror
git remote add up "$U"; git config remote.up.mirror yes
refused "a failed look at the setting for --mirror" "FAIL='config --type=bool *' git push up"
git branch -q master origin/dev; git branch -q dev origin/dev; passes "a failed look at the setting for --mirror, and the three branches are here" "FAIL='config --type=bool *' git push origin main:refs/heads/feature/up"
git remote remove up; git branch -q -D dev master; git branch -q dev origin/dev; git switch -q dev; git commit -q --allow-empty -m own; git switch -q main
failing "a failed call for a branch that goes" 'git show-ref --verify --quiet refs/heads/dev' 'git branch -D dev'
git clone -q "$U" ../other; git switch -q -c feature/y; git commit -q --allow-empty -m y
failing "a failed call before a push into another folder" 'git rev-parse --local-env-vars' 'git push ../other HEAD:dev'
failing "a failed look for the repo in another folder" 'git rev-parse --resolve-git-dir *' 'git push ../other HEAD:dev'
refused "a failed look into the repo in another folder" "FAIL='rev-parse --absolute-git-dir' git push ../other HEAD:dev"
# From a throwaway repo, so that asking the wrong one of the two shows.
git init -q ../plain; cd ../plain || exit; git commit -q --allow-empty -m 1
failing "a failed call for a file address" 'perl -pe *' "git push 'file://$tmp/w/other' HEAD:dev"
failing "a failed call for the home folder" 'git config --type=path *' "git push '~/../w/other' HEAD:dev"
fresh; git branch -q dev origin/dev
for call in 'ps -ww -o args=*' 'git rev-parse --git-path packed-refs' 'git for-each-ref --format=%(upstream)*' 'git rev-parse -q --verify refs/remotes/*' 'git for-each-ref --format=* --contains *'; do
  failing "a failed call for a branch that the remote has: $call" "$call" 'git branch -D dev'
done
passes "the same without a failed call" 'git branch -D dev'
for call in 'git for-each-ref --format=%(refname) %(objectname)*' 'git for-each-ref --format=* --contains *' 'git merge-base --is-ancestor *' 'ps -ww -o args=*'; do failing "a failed call for an older commit: $call" "$call" 'git reset --hard HEAD~1'; done
# The message says "Try it once more", so it names first what the refused step has left behind.
again() { # again <name> <before> <command> <what the message names>
  way_out "a failed call, $1" "github main; git fetch -q; $2" "FAIL='remote -v' $3" "$4"
  check "a failed call, $1: the message says to try it again" grep -q '^Try it once more' "$tmp/said"
  passes "a failed call, $1: the second time" "$3"
}
again "a merge that moves on" work 'git merge --ff-only origin/main' "$back"
again "a pull" work 'git pull --ff-only' "$back"
again "a rebase" : 'git rebase origin/main' 'git rebase --abort'
again "a pull that rebases" work 'git pull --rebase --autostash' "git merge --quit && $back"
again "a merge that stashes the changes" work 'git merge --ff-only --autostash origin/main' "git merge --quit && $back"
for how in '' '--apply '; do again "a rebase ${how}that stashes the changes" work "git rebase $how--autostash origin/main" "$rebased"; done
sound

# --- The usual case needs no other program: it gets by where the PATH has none, and an error in the rest of the script can't reach it.
bare() { printf "$1" >"$tmp/in"; env -i PATH=/none "$installed" "${@:2}" <"$tmp/in" >"$tmp/out" 2>&1 && [[ ! -s $tmp/out ]]; }
zero=0000000000000000000000000000000000000000
check "alone: a branch of one's own" bare "$zero 1 HEAD\n$zero 1 refs/heads/feature/main\n" prepared
check "alone: a fetch" bare "$zero 1 refs/remotes/origin/main\n$zero 1 refs/tags/main\n" prepared
check "alone: a branch of one's own that goes" bare "1 $zero refs/heads/feature/x\n" prepared
check "alone: a push of one's own branch" bare "refs/heads/main 1 refs/heads/feature/x $zero\n" origin "$U"
check "alone: nothing on stdin" bare '' prepared
for state in preparing committed aborted; do check "alone: main in the state $state" bare "$zero 1 refs/heads/main\n" "$state"; done
# A rebase of 30 commits starts the hook about 640 times, so nothing that starts a program is allowed there. One ps comes with a branch that goes.
mkdir "$tmp/mark"; printf '#!/bin/sh\necho ran >>"%s"\nexec "%s" "$@"\n' "$tmp/ran" "$(command -v ps)" >"$tmp/mark/ps"; chmod +x "$tmp/mark/ps"; sed "s#^PATH=#&$tmp/mark:#" "$script" >"$installed"
fresh; git branch -q feature/z
passes "a commit of one's own, with a ps that leaves a mark" 'git switch -c feature/y && git commit --allow-empty -m y'; check "a branch that moves starts no ps" test ! -e "$tmp/ran"
passes "a branch of one's own goes, with a ps that leaves a mark" 'git branch -D feature/z'; check "a branch that goes starts one" test -e "$tmp/ran"
sound
usual=$(sed -n '1,/^\[ -n "\$hit" \] || exit 0$/p' "$script")
printf '%s\n' "$usual" 'if ( then' >"$tmp/half"; chmod +x "$tmp/half"
check "alone: an error in the rest of the script doesn't matter" bash -c 'echo "0 1 refs/heads/feature/x" | "$1" prepared' _ "$tmp/half"
}

# --- The installation. The checkout has a history of its own, because link.sh copies only what is committed.
installation() { # installation [installation]: with the runner's own argument, because one test in it starts the runner once more
if [[ $OSTYPE == darwin* || ( ! -e /.dockerenv && -z ${GITHUB_ACTIONS-} ) || $HOME != "$tmp/home" ]]; then
  echo "run-refs-guard.sh: the installation part writes to the home folder, so it runs only in a container or on GitHub's Linux, with a home folder of its own" >&2
  finished=1; exit 2
fi
unset FORGE_DIR CLAUDE_DIR
forge=$tmp/forge live=$claude/settings.json; mkdir "$forge" "$HOME/Backups"; : >"$HOME/Backups/claude-1.tar.gz"
(cd "$root" && tar -cf - scripts settings global skills vendor/skills review/*-guard* review/agent-* review/templates) | tar -xf - -C "$forge"
cp "$script" "$forge/review/refs-guard"; cp "$ours" "$forge/settings/claude.json"
git -C "$forge" init -q -b dev; git -C "$forge" add -A; git -C "$forge" commit -qm 1; git -C "$forge" tag first
# merged [<file> <text>]: the checkout is as in the beginning, with one more commit when a file of it has this text.
merged() { git -C "$forge" reset -q --hard first; [[ $# == 0 ]] || { printf '%s\n' "$2" >"$forge/$1"; git -C "$forge" commit -qam "$1"; }; }
with() { jq "$1" "$ours"; }   # settings/claude.json with this change
go() { local s=$1; shift; "$forge/$s" "$@" >"$tmp/out" 2>&1 </dev/null; }
settings() { go scripts/settings.sh "$@"; }
# start: a session start, in which the hook is on when the live settings name it.
start() { ( on; "$forge/scripts/sync.sh" ) >/dev/null 2>"$tmp/out" </dev/null; }
change() { jq "$1" "$live" >"$tmp/s" && cp "$tmp/s" "$live"; }
new_home() { rm -rf "$claude"; mkdir -p "$claude"; echo '{"env": {"MINE": "1"}, "keep": true}' >"$live"; }
hook_keys() { jq -r '.env // {} | keys[] | select(startswith("GIT_CONFIG_"))' "$live"; }
in_hooks() { [[ $(ls -A "$claude/hooks" | tr '\n' ' ') == "git-guard.sh home-guard home-guard.sb $1" ]]; }
# usable: with what the live settings hold, a commit on a branch, a fetch and a pull work.
usable() { fresh; github main; hooked 'git switch -q -c feature/u && git commit -q --allow-empty -m u && git fetch -q origin && git switch -q main && git pull -q --ff-only'; }
guards() { usable && fresh && ! hooked 'git commit --allow-empty -m x' && said; }
unhooked() { usable && [[ -z $(hook_keys) ]]; }
# told: a session start ends with 0 and with nothing on stderr. What it tells the owner is in $tmp/out.
told() { ( on; "$forge/scripts/sync.sh" ) >"$tmp/s" 2>"$tmp/out" </dev/null && [[ ! -s $tmp/out ]] && jq -r '.systemMessage // empty' "$tmp/s" >"$tmp/out"; }
says() { [[ $(cat "$tmp/out") =~ ^$1$ ]]; }   # $tmp/out is this one line, or nothing
# notes <pattern>...: doctor.sh has one line for each, and no other.
notes() { local p; ! go scripts/doctor.sh && [[ $(grep -c '^  - ' "$tmp/out") == "$#" ]] && for p in "$@"; do grep -q "$p" "$tmp/out" || return 1; done; }
quiet() { go scripts/doctor.sh && [[ ! -s $tmp/out ]]; }

new_home; go scripts/link.sh; rc=$?; check "install: link.sh ends with 0 ($(last))" test "$rc" = 0
check "install: it is a copy of agent-forge's file, beside the other three" in_hooks 'refs-guard '
check "install: the copy is whole and no link" test -x "$installed" -a ! -L "$installed" -a "$(cksum <"$installed")" = "$(cksum <"$script")"
check "install: keys that another tool set stay" jq -e '.env.MINE == "1" and .keep' "$live"
check "install: the path in the live settings is absolute" test "$(jq -r '[.env[] | select(endswith("/refs-guard"))] | join(" ")' "$live")" = "$installed"
check "install: the hook's name begins with agent-forge-" jq -e '[.env[] | select(startswith("hook.")) | startswith("hook.agent-forge-")] | length > 0 and all' "$live"
settings status; check "install: the settings are in sync" grep -qx in-sync "$tmp/out"
check "install: work goes on, and a commit on main is refused" guards
check "install: the session start has nothing to say" quiet
cp "$forge/settings/claude.json" "$tmp/s"; settings pull; check "pull gives back the same file" cmp "$tmp/s" "$forge/settings/claude.json"

# --- What git does with an installed file that is damaged, who says so, and that the next start repairs it, and so does link.sh.
# Where the file can't run git refuses every commit and fetch and names it. An empty one lets everything through without a word.
while IFS='|' read -r does damage; do
  for repair in start 'go scripts/link.sh'; do
    eval "$damage"; also=''
    case $does in
      stops) also="git refuses every commit and fetch of a session, because $installed doesn't work"; check_not "$damage: git stops" usable; check "$damage: git names what stopped it ($(last))" grep -q "$installed\|reference-transaction hook" "$tmp/out" ;;
      open) fresh; check "$damage: a commit on main isn't refused" hooked 'git commit --allow-empty -m x' ;;
      guards) check "$damage: the hook works" guards ;;
    esac
    check "$damage: doctor.sh names the file" notes "not the file of agent-forge: $installed" ${also:+"$also"}
    $repair; check "$damage: after $repair the hook works" guards; check "$damage: after $repair doctor.sh is quiet" quiet
  done
done <<'EOF'
stops|rm "$installed"
stops|chmod 644 "$installed"
stops|ln -sf /none "$installed"
stops|printf '#!/bin/dash\nexit 1\n' >"$installed"
open|: >"$installed"
guards|echo '# older' >>"$installed"
EOF
change 'del(.env)'; check "the live settings don't name it: doctor.sh" notes 'run without protection' "refs-guard is off, because $live doesn't name it"
start; check "the live settings don't name it: the next start" guards
change '.env.GIT_CONFIG_VALUE_2 = "$HOME/.claude/hooks/refs-guard"'
check "a path that nobody replaced: doctor.sh" notes "git can refuse every commit and fetch of a session, because $live names refs-guard in another way"; start; check "a path that nobody replaced: the next start" guards; check "a path that nobody replaced: doctor.sh is quiet then" quiet
for text in 9 three; do
  change ".env.GIT_CONFIG_COUNT = \"$text\""; check_not "the count is $text: git stops" usable; start
  check "the count is $text: a start says so, and what to do" grep -q "git can refuse every commit and fetch of a session, because $live names refs-guard in another way.* $forge/scripts/settings.sh push --force" "$tmp/out"
  settings push --force; check "the count is $text: that repairs it" guards
done

# --- A new version is tried first. One that doesn't work isn't copied, the message says what failed, and git goes on working.
broken() { # broken <name> <what it says> <the new file's text> <files in hooks/ besides the other three> [<the verdict>]
  local verdict="doesn't work"; [[ $# == 4 ]] || verdict=$5
  merged review/refs-guard "$3"
  go scripts/link.sh; check_not "$1: link.sh fails" test $? = 0
  check "$1: it says what failed ($(last))" grep -qE "the new refs-guard $verdict: .*$2" "$tmp/out"
  check "$1: nothing else is left in the folder" in_hooks "$4"
}
all_broken() { # all_broken <name> <files in hooks/ besides the other three> <what has to hold after each>
  local text; text=$(cat "$script")
  broken "$1, an error in its text" 'commit on a branch' $'#!/bin/dash\nif' "$2"; check "$1, an error in its text: $3" "$3"
  broken "$1, refuses everything" 'commit on a branch' $'#!/bin/dash\nexit 1' "$2"; check "$1, refuses everything: $3" "$3"
  broken "$1, refuses nothing" 'commit on main' $'#!/bin/dash\nexit 0' "$2"; check "$1, refuses nothing: $3" "$3"
  broken "$1, no such shell" 'commit on a branch' "#!/none/dash${text#*dash}" "$2"; check "$1, no such shell: $3" "$3"
  broken "$1, half of the file" 'commit on' "$(head -c 900 "$script")" "$2"; check "$1, half of the file: $3" "$3"
  broken "$1, empty" 'commit on' '' "$2"; check "$1, empty: $3" "$3"
  broken "$1, refuses an update of main" 'update of main' "${text/follows || refuse/refuse}" "$2"; check "$1, refuses an update of main: $3" "$3"
  broken "$1, refuses a fetch" 'fetch' "${text/hit=1 ;;/hit=1 ;; refs\/remotes\/*) exit 1 ;;}" "$2"; check "$1, refuses a fetch: $3" "$3"
}
all_broken "a broken version over a good one" 'refs-guard ' guards
broken "a broken version that never ends" 'commit on a branch fails with it: it takes longer than 5 seconds' $'#!/bin/dash\nwhile :; do :; done' 'refs-guard ' "couldn't be tried"; check "a broken version that never ends: guards" guards
check "a broken version over a good one: the good one is still there" cmp "$script" "$installed"
merged review/refs-guard "$(cat "$script"; echo '# newer')"; go scripts/link.sh; check "a newer version that works" cmp "$forge/review/refs-guard" "$installed"; check "a newer version that works: guards" guards
merged; PATH=$tmp/calls:$PATH FAIL='commit -q --allow-empty -m 4' settings try "$installed"; check "a commit that fails by itself is no refusal" grep -q '^a commit on main fails, but' "$tmp/out"
new_home; all_broken "a broken version and none installed" '' unhooked
go scripts/link.sh; check_not "a broken version and none installed: no open session has it" grep -q Restart "$tmp/out"
check "a broken version and none installed: the rest of the settings is live" jq -e '.permissions and .env.MINE == "1" and .env.CLAUDE_CODE_SHELL_PREFIX' "$live"
check "a broken version and none installed: doctor.sh" notes 'copies are missing or wrong' 'refs-guard is off, because .* missing'
merged; start; check "a good version after that switches it on" guards
merged review/refs-guard $'#!/bin/dash\nexit 1'; cp "$forge/review/refs-guard" "$installed"; check_not "the live version stops git" usable
check "the live version stops git: doctor.sh" notes "git refuses every commit and fetch of a session, because $installed doesn't work.*link.sh repairs that or says what is in the way"
printf '#!/bin/dash\nif read -r a; then exit 1; fi\n' >"$installed"; settings status; check "a live version that fails only with input: the next start repairs it" grep -qx unpushed "$tmp/out"; cp "$forge/review/refs-guard" "$installed"
start; check "the live version stops git: the next start says why it switches it off" grep -q "refs-guard is off, because $installed doesn't work: a commit on a branch.*Restart the sessions that are still open" "$tmp/out"; check "the live version stops git: git works after the next start" unhooked
merged; start; check "the live version stops git: the start after a repair" guards
merged review/refs-guard $'#!/bin/dash\nexit 1'; cp "$forge/review/refs-guard" "$installed"
settings push; check_not "the live version stops git: push fails" test $? = 0; check "the live version stops git: push says why it switches it off" grep -q "refs-guard is off, because $installed doesn't work: a commit on a branch" "$tmp/out"
check "the live version stops git: git works again" unhooked; check "the live version stops git: the other variables stay" jq -e '.env.MINE == "1" and .env.CLAUDE_CODE_SHELL_PREFIX' "$live"
check "the live version stops git: settings-guard has nothing to say" go review/settings-guard "$live"
settings status; check "the live version stops git: the next start tries again" grep -qx unpushed "$tmp/out"
merged; start; check "the live version is a good one again" guards
merged review/refs-guard $'#!/bin/dash\nexit 1'; cp "$forge/review/refs-guard" "$installed"; change '.theme = "mine"'
go scripts/link.sh; check "it stops git, and the settings were changed by hand: link.sh says what is in the way" grep -q 'changed outside agent-forge: theme.*push with --force' "$tmp/out"
settings push --force; check "it stops git, and the settings were changed by hand: push --force switches it off" unhooked; merged; start; check "it stops git, and the settings were changed by hand: the start after a repair" guards
merged review/refs-guard $'#!/bin/dash\nexit 0'; cp "$forge/review/refs-guard" "$installed"; settings push; check "the live version refuses nothing: push switches it off" unhooked
merged; start; merged review/refs-guard $'#!/bin/dash\nif grep -q refs/remotes; then exit 1; fi'; cp "$forge/review/refs-guard" "$installed"; settings push
check "the live version stops each fetch and no more: push says why it switches it off" grep -q "refs-guard is off, because $installed doesn't work: a fetch fails" "$tmp/out"; check "the live version stops each fetch and no more: git works again" unhooked
merged settings/claude.json "$(with '.env.GIT_CONFIG_COUNT = "9"')"; settings push; check "a wrong count: git works" unhooked
merged settings/claude.json "$(with 'del(.env.GIT_CONFIG_COUNT)')"; settings push; check "no count: git works" unhooked
merged; start; change '.env += {GIT_CONFIG_KEY_3: "hook.agent-forge-other.event", GIT_CONFIG_VALUE_3: "x"}'; start
check "a fourth pair that agent-forge had: the next start takes it out" test "$(jq -r '.env.GIT_CONFIG_KEY_3 // "gone"' "$live")" = gone; check "a fourth pair that agent-forge had: guards" guards; check "a fourth pair that agent-forge had: doctor.sh is quiet" quiet
merged; new_home; PATH=$tmp/calls:$PATH FAIL='*"none"*' settings push; check_not "a failed jq is no answer: push fails" test $? = 0; check "a failed jq is no answer: nothing is written" test -z "$(hook_keys)"
# --- What the try needs beside the file: without it the status is 2, for "couldn't be tried", and never 1.
merged; start; settings try "$installed"; rc=$?; check "try: a file that works" test "$rc $(cat "$tmp/out")" = '0 '
mkdir "$tmp/a b"; cp "$script" "$tmp/a b/refs-guard"; settings try "$tmp/a b/refs-guard"; rc=$?; check "try: a path with a space, and that is no fault of the file ($(last))" test "$rc $(grep -c 'through a shell' "$tmp/out")" = '2 1'
while IFS='|' read -r FAIL says; do
  export FAIL; PATH=$tmp/calls:$PATH settings try "$installed"; rc=$?; unset FAIL; check "try: $says, and that is no fault of the file ($(last))" test "$rc $(grep -c "$says" "$tmp/out") $(grep -c '' "$tmp/out")" = '2 1 1'
done <<'EOF'
-e *|no throwaway repo
init *|no throwaway repo
clone *|no throwaway repo
*to_entries*|claude.json can't be read
EOF
cp "$forge/settings/claude.json" "$tmp/said"; echo '{' >"$forge/settings/claude.json"; settings try "$installed"; rc=$?; cp "$tmp/said" "$forge/settings/claude.json"
check "try: settings/claude.json isn't JSON, and that is no fault of the file ($(last))" test "$rc $(grep -c "claude.json can't be read" "$tmp/out") $(grep -c '' "$tmp/out")" = '2 1 1'
PATH=$tmp/calls:$PATH FAIL='*to_entries*' settings push; check "try: push leaves a hook that is on" guards
merged review/refs-guard "$(cat "$script"; echo '# newer')"; PATH=$tmp/calls:$PATH FAIL='*to_entries*' go scripts/link.sh; check "try: link.sh doesn't call the file broken" grep -q "the new refs-guard couldn't be tried: " "$tmp/out"
sed -i.old 's/^if .*== try && .*/kill -9 $$/' "$forge/scripts/settings.sh"; go scripts/link.sh; check "try: nor when settings.sh is killed" grep -q "the new refs-guard couldn't be tried: " "$tmp/out"; mv "$forge/scripts/settings.sh.old" "$forge/scripts/settings.sh"
merged; start; sed -i.old "s/^  if odd_path .* || old_git; then echo .*/  sh -c 'kill -9 \$PPID'/" "$forge/scripts/settings.sh"; settings push; cp "$tmp/out" "$tmp/said"; mv "$forge/scripts/settings.sh.old" "$forge/scripts/settings.sh"
check "try: push leaves a hook that is on when the try is killed" guards; check "try: and says that it couldn't be tried" grep -q "refs-guard stays on, but it couldn't be tried" "$tmp/said"
merged; new_home

# --- What fails for a while: the copy stays as it was, nobody calls the file broken, and the next start tries again.
merged review/refs-guard "$(cat "$script"; echo '# newer')"; TMPDIR=/none go scripts/link.sh; check_not "no temporary folder: link.sh fails" test $? = 0
check "no temporary folder: it calls nothing broken ($(last))" test "$(grep -c "the new refs-guard couldn't be tried: there is no temporary folder to try it in" "$tmp/out") $(grep -c "doesn't work" "$tmp/out")" = '1 0'
check "no temporary folder: there is still no copy" in_hooks ''; start; check "no temporary folder: the next start has one" cmp "$forge/review/refs-guard" "$installed"; check "no temporary folder: and switches it on" guards
merged; TMPDIR=/none go scripts/link.sh; check "no temporary folder, and an older copy: it stays" test "$(tail -n 1 "$installed")" = '# newer'; check "no temporary folder, and an older copy: guards" guards
change '.env.GIT_CONFIG_COUNT = "9"'; TMPDIR=/none settings push --force; check_not "no temporary folder, and the settings lack the hook: push fails" test $? = 0
check "no temporary folder, and the settings lack the hook: it says so" grep -q "refs-guard is off, because $installed couldn't be tried: there is no temporary folder to try it in. The next session start tries again" "$tmp/out"; check "no temporary folder, and the settings lack the hook: git works" unhooked
for i in off on; do   # a git that fails for a moment is no old one
  merged review/refs-guard "$(cat "$script"; echo "# git fails, $i")"; PATH=$tmp/calls:$PATH FAIL=--version go scripts/link.sh; rc=$?; check_not "git doesn't tell its version, the hook is $i: link.sh fails" test "$rc" = 0
  check "git doesn't tell its version, the hook is $i: it couldn't try the file" grep -q "the new refs-guard couldn't be tried: .*an error at --version" "$tmp/out"
  start; check "git doesn't tell its version, the hook is $i: the next start has the new file" cmp "$forge/review/refs-guard" "$installed"; check "git doesn't tell its version, the hook is $i: and it guards" guards
done

# --- A machine that can't use the hook: its git is too old, or git can't start a file from the path. That is no fault of the file.
mkdir "$tmp/old"; printf '#!/bin/sh\n[ "$1" != --version ] || { echo "git version 2.53.0"; exit; }\nexec "%s" "$@"\n' "$(command -v git)" >"$tmp/old/git"; chmod +x "$tmp/old/git"
# unfit <name> <why> <what a start says>: link.sh installs the rest and says once why the hook is off, and no start asks for more.
unfit() {
  local i rc; merged; new_home
  go scripts/link.sh; rc=$?; check "$1: link.sh ends with 0 ($(last))" test "$rc" = 0
  check "$1: it says in one line why the hook is off, and what would change that" test "$(grep -c refs-guard "$tmp/out") $(grep -c "^settings: refs-guard is off, because $2" "$tmp/out")" = '1 1'
  check "$1: the rest is there" in_hooks ''; check "$1: the settings leave the hook out" jq -e '.permissions and .env.MINE == "1" and (.env.GIT_CONFIG_COUNT | not)' "$live"
  go scripts/link.sh --check; rc=$?; check "$1: --check has nothing to say" test "$rc $(cat "$tmp/out")" = '0 '
  settings status; check "$1: the settings are in sync" says in-sync; settings diff; check "$1: they differ in nothing" says ''
  settings pull; check "$1: a pull leaves the hook in the checkout's settings" git -C "$forge" diff --quiet; check "$1: and says nothing of it" says "pulled into $forge/settings/claude.json"
  for i in 1 2; do told; rc=$?; check "$1: start $i ends with 0 and says no more than that ($(last))" test "$rc" = 0; check "$1: start $i" says "$3"; done
  merged review/refs-guard "$(cat "$script"; echo '# newer')"; told; rc=$?; check "$1: a start with a newer refs-guard ends with 0" test "$rc" = 0; check "$1: and says the same" says "$3"
  merged settings/claude.json "$(with '.theme = "new"')"; told; rc=$?; check "$1: a start with a change ends with 0" test "$rc" = 0; check "$1: the change is live" jq -e '.theme == "new" and (.env.GIT_CONFIG_COUNT | not)' "$live"
  settings push; rc=$?; check "$1: push ends with 0" test "$rc" = 0; check "$1: git works" unhooked
  merged settings/claude.json "$(with 'del(.env.CLAUDE_CODE_SHELL_PREFIX)')"; settings push; settings status; check "$1: with nothing else in env the settings are in sync too" says in-sync
  go scripts/link.sh --unlink; rc=$?; check "$1: --unlink ends with 0 ($(last))" test "$rc" = 0
}
path=$PATH PATH=$tmp/old:$PATH too_old="it needs git 2.54 or newer, and $tmp/old/git gives git version 2.53.0"
unfit "a git that is too old" "$too_old. The first session start with a newer git switches it on.$" "agent-forge: refs-guard is off, because $too_old. The first session start with a newer git switches it on."
merged; new_home; go scripts/link.sh
for text in 'rm "$forge/settings/claude.json"' 'echo "{" >"$forge/settings/claude.json"'; do
  eval "$text"; settings pull; check_not "a git that is too old, and $text: a pull fails" test $? = 0
  check "a git that is too old, and $text: it says so ($(last))" says "settings.sh: nothing was pulled, because $forge/settings/claude.json can't be read"
  check "a git that is too old, and $text: it leaves no file" test -z "$(find "$forge/settings" -name 'claude.json.*')"; git -C "$forge" checkout -q -- settings
done
# Nothing of the hook is written there, so another tool's variables are in nobody's way.
merged; new_home; change '.env += {GIT_CONFIG_COUNT: "1", GIT_CONFIG_KEY_0: "user.name", GIT_CONFIG_VALUE_0: "theirs"}'
go scripts/link.sh; rc=$?; check "a git that is too old, and another tool's variables: link.sh ends with 0 ($(last))" test "$rc" = 0
theirs_stay() { jq -e '.env.GIT_CONFIG_COUNT == "1" and .env.GIT_CONFIG_VALUE_0 == "theirs" and .env.CLAUDE_CODE_SHELL_PREFIX and (.hooks | tostring | contains("git-guard.sh"))' "$live"; }
check "a git that is too old, and another tool's variables: they stay, and the rest is live" theirs_stay
settings pull; rc=$?; check "a git that is too old, and another tool's variables: a pull copies none" test "$rc $(git -C "$forge" status --porcelain)" = '0 '
merged settings/claude.json "$(with '.theme = "new"')"; told; rc=$?; check "a git that is too old, and another tool's variables: a start brings a change" test "$rc $(jq -r .theme "$live")" = '0 new'
check "a git that is too old, and another tool's variables: they stay after a start" theirs_stay; settings status; check "a git that is too old, and another tool's variables: in sync" says in-sync
printf '#!/bin/sh\nexit 1\n' >"$claude/hooks/home-guard"; change 'del(.env.CLAUDE_CODE_SHELL_PREFIX)'; settings push --force
check "a git that is too old, and a home guard that doesn't work: another tool's variables stay" jq -e '.env.GIT_CONFIG_VALUE_0 == "theirs" and .env.CLAUDE_CODE_SHELL_PREFIX == null' "$live"
PATH=$path; start; check "a new git, and another tool's variables: a start says what is in the way" grep -q 'GIT_CONFIG variables of another tool' "$tmp/out"; merged; new_home
PATH=$path; merged; start; check "a new git switches it on" guards; check "a new git switches it on: doctor.sh is quiet" quiet
PATH=$tmp/old:$path
for text in '' '# newer'; do   # the second is a version that waits for a git that can try it
  merged ${text:+review/refs-guard "$(cat "$script"; echo "$text")"}; go scripts/link.sh; rc=$?; check "a git that is too old by now${text:+, and a newer version}: link.sh ends with 0" test "$rc" = 0
  for i in 1 2; do told; rc=$?; check "a git that is too old by now${text:+, and a newer version}: start $i ends with 0" test "$rc" = 0; check "a git that is too old by now${text:+, and a newer version}: start $i ($(last))" says "agent-forge: refs-guard is off in this session, because $too_old."; done
  check "a git that is too old by now${text:+, and a newer version}: the hook stays on for a newer one" cmp "$script" "$installed"; check "a git that is too old by now${text:+, and a newer version}: guards" guards
done
change '.theme = "mine"'; notes 'changed outside agent-forge: theme' "refs-guard is off in this session, because $too_old"; check "a git that is too old by now, and something to repair: doctor.sh" test $? = 0; change '.theme = "dark"'
PATH=$path; start; check "a newer git: the version that waited comes" cmp "$forge/review/refs-guard" "$installed"; check "a newer git: guards" guards; merged; start
PATH=$tmp/calls:$PATH FAIL=--version go scripts/doctor.sh; rc=$?; check "a git that doesn't tell its version: doctor.sh" test "$rc $(grep -c "^agent-forge: refs-guard is off in this session, because .*an error at --version" "$tmp/out")" = '0 1'
home=$claude
for text in "o'brien" 'a home'; do
  claude="$tmp/$text/.claude" live="$tmp/$text/.claude/settings.json"; export CLAUDE_DIR=$claude
  unfit "a home folder called $text" "git starts it through a shell, and $claude has a character in it that a shell takes for something else, such as a space or a quote. Another folder changes that.$" ''
done
for text in "a'b" 'a"b' 'a`b' 'a$b' 'a&b' 'a(b' 'a)b' 'a;b' 'a|b' 'a<b' 'a>b' 'a*b' 'a?b' 'a[b' 'a\b' $'a\tb'; do CLAUDE_DIR="/$text/.claude" settings unfit; check "a home folder called $text can't have the hook" test $? = 0; done
for text in café a#b a~b a.b a-b a_b a@b a+b a,b a=b a%b a:b; do CLAUDE_DIR="/$text/.claude" settings unfit; check "a home folder called $text can have the hook" test $? = 1; done
PATH=$tmp/old:$PATH go scripts/link.sh; check "a home folder with a space, and an old git too: link.sh names the space" grep -q "^settings: refs-guard is off, because git starts it through a shell" "$tmp/out"
merged; go scripts/link.sh; jq --arg file "$claude/hooks/refs-guard" --slurpfile m "$ours" '.env += ($m[0].env | with_entries(select(.key | startswith("GIT_CONFIG_"))) | .GIT_CONFIG_VALUE_2 = $file)' "$live" >"$tmp/s"; cp "$tmp/s" "$live"; cp "$script" "$claude/hooks/refs-guard"
check_not "a home folder with a space, and the hook is on: git is stopped" usable; start; check "a home folder with a space, and the hook is on: the next start takes it out" unhooked
claude=$home live=$home/settings.json; unset CLAUDE_DIR; new_home; start; check "the usual home folder again" guards
# A hook that is on and answers stays when the try itself can't run, also in a start that brings a change. One that stops git goes.
mkdir "$tmp/slow"; printf '#!/bin/sh\ncase "$*" in "fetch -q "*) sleep 7 ;; esac\nexec "%s" "$@"\n' "$(command -v git)" >"$tmp/slow/git"; chmod +x "$tmp/slow/git"
while IFS='|' read -r front FAIL TMPDIR name says; do
  export FAIL; [[ -z $TMPDIR ]] || export TMPDIR
  merged settings/claude.json "$(with '.theme = "new"')"; PATH=$tmp/$front:$PATH start; settings status; check "$name: the start brings the rest" grep -qx in-sync "$tmp/out"
  PATH=$tmp/$front:$PATH settings push; rc=$?; check "$name: push goes through" test "$rc" = 0
  check "$name: it says what is missing, and nothing of a restart" test "$(grep -c "^settings: refs-guard stays on, but it couldn't be tried: $says" "$tmp/out") $(grep -c Restart "$tmp/out")" = '1 0'
  unset FAIL TMPDIR; check "$name: the hook stays on" guards; merged; start
done <<'EOF'
old|||an old git in front|it needs git 2.54 or newer, and .* gives git version 2.53.0.$
.||/none|no temporary folder|there is no temporary folder to try it in.$
calls|clone *||no throwaway repo|no throwaway repo could be made to try it: 
slow|||a step that takes too long|a fetch fails with it: it takes longer than 5 seconds.$
EOF
printf '#!/bin/dash\nexit 1\n' >"$installed"; PATH=$tmp/old:$PATH settings push; check "an old git in front, and the hook stops the others: push says why it goes" grep -q "refs-guard is off, because $installed didn't let a commit through" "$tmp/out"; check "an old git in front, and the hook stops the others: push takes it out" unhooked; start; check "an old git in front, and the hook stops the others: the next start" guards
printf '#!/bin/dash\nexit 1\n' >"$installed"; PATH=$tmp/old:$PATH told
check "an old git in front, and the hook stops the others: a start says that the open sessions need a restart" grep -q "refs-guard is off, because $installed didn't let a commit through.*Restart the sessions that are still open" "$tmp/out"
check "an old git in front, and the hook stops the others: a start takes it out" unhooked; start
mkdir "$tmp/bare"; for i in /bin /usr/bin /usr/local/bin "$(dirname "$(command -v git)")"; do ln -sf "$i"/* "$tmp/bare/"; done; rm "$tmp"/bare/perl*
PATH=$tmp/bare settings hook; rc=$?; check "no perl: the hook isn't called broken ($(last))" test "$rc $(cat "$tmp/out")" = '0 '
PATH=$tmp/bare settings push; check "no perl: push leaves the hook on" test "$(grep -c "refs-guard stays on, but it couldn't be tried" "$tmp/out") $(grep -c 'refs-guard is off' "$tmp/out")" = '1 0'; check "no perl: guards" guards; merged; start
printf '#!/bin/sh\necho "a warning" >&2\nexec "%s" "$@"\n' "$(command -v git)" >"$tmp/slow/git"; PATH=$tmp/slow:$PATH settings unfit; check "a git that warns isn't too old" test $? = 1
git -C "$forge" switch -q -c other; echo '# other' >>"$forge/review/refs-guard"; git -C "$forge" commit -qam other; start; check "a version on another branch of the checkout isn't copied" cmp "$script" "$installed"; git -C "$forge" switch -q dev

# --- Switching it off. A PR takes the variables out, and the next start does the same with the live settings.
change 'del(.env.GIT_CONFIG_COUNT)'; start; check "without a PR the variables come back at the next start" guards
change '.env.GIT_CONFIG_COUNT = "0"'; fresh; check "a count of 0: a commit on main passes" hooked 'git commit --allow-empty -m x'
merged settings/claude.json "$(with '.theme = "new"')"; start
check "a count of 0: each start says so" test "$(grep -c 'changed outside agent-forge: env' "$tmp/out") $(grep -c "refs-guard is off, because $live doesn't name it" "$tmp/out")" = '1 1'
check "a count of 0: it stays, and no other change goes live" jq -e '.env.GIT_CONFIG_COUNT == "0" and .theme != "new"' "$live"
out='.env |= with_entries(select(.key | startswith("GIT_CONFIG_") | not))'
merged settings/claude.json "$(with "$out")"; settings push --force; check "a count of 0: after the PR a push with --force ends it" unhooked; check "a count of 0: then doctor.sh is quiet" quiet
merged; start; check "back on" guards
merged settings/claude.json "$(with "$out")"; start; check "a PR alone: the next start switches it off" unhooked; check "a PR alone: doctor.sh is quiet" quiet
check "a PR alone: the file stays for the sessions that still name it" cmp "$script" "$installed"; check "a PR alone: the other variables stay" jq -e '.env.MINE == "1" and .env.CLAUDE_CODE_SHELL_PREFIX' "$live"
echo '# newer' >>"$forge/review/refs-guard"; git -C "$forge" commit -qam newer; start; check "a PR alone: a new version after that isn't tried" quiet
settings pull; check_not "a pull of the same has nothing to say" grep -q refs-guard "$tmp/out"; merged; settings pull; check "a pull without the variables says so" grep -q "doesn't name refs-guard" "$tmp/out"
merged; start; change '.env.GIT_CONFIG_VALUE_2 = "/none/refs-guard"'; settings pull; check "a pull of another path says so" grep -q "doesn't name refs-guard" "$tmp/out"; merged; settings push --force
# CI runs this file on that PR too, so its tests of the installation have to pass without the variables in the repo.
if [[ ${1-} != installation ]]; then
  merged settings/claude.json "$(with "$out")"; mkdir "$forge/review/tests"; cp "$here/run-refs-guard.sh" "$forge/review/tests/"
  "$forge/review/tests/run-refs-guard.sh" installation >"$tmp/nested" 2>&1; nested=$?
  check "a PR alone: this runner passes ($(grep -m 1 FAIL "$tmp/nested" || tail -n 1 "$tmp/nested"))" test "$nested" = 0
  rm -r "${forge:?}/review/tests"
fi

# --- link.sh --unlink ends with 0 only while git works, because without the checkout nothing could repair the hook.
merged; new_home; go scripts/link.sh; printf '#!/bin/sh\necho "jq: 1 compile error" >&2; exit 3\n' >"$forge/scripts/settings.sh"
go scripts/link.sh --unlink; rc=$?; check "--unlink, settings.sh fails with jq's status 3: it ends with 1 and says so" test "$rc $(grep -c 'compile error' "$tmp/out")" = '1 1'
front=''
while IFS='|' read -r want name says does; do
  merged; new_home; go scripts/link.sh; eval "$does"
  PATH=${front:+$front:}$PATH go scripts/link.sh --unlink; rc=$?; front=''; check "--unlink, $name: it ends with $want ($(last))" test "$rc" = "$want"
  if [[ $want == 0 ]]; then check "--unlink, $name: git works, and a commit on main is refused" guards; continue; fi
  check "--unlink, $name: it says why, once, and what to do" test "$(grep -c "$says" "$tmp/out") $(grep -c "Keep $forge for now" "$tmp/out")" = '1 1'
  check_not "--unlink, $name: git is stopped" usable
done <<'EOF'
0|all is well||:
0|the copy is gone||rm "$installed"
1|the copy is gone, and the checkout's file has a change|git refuses every commit and fetch|rm "$installed"; echo '# mine' >>"$forge/review/refs-guard"
1|the copy and the checkout's file don't work|git refuses every commit and fetch|merged review/refs-guard $'#!/bin/dash\nexit 1'; cp "$forge/review/refs-guard" "$installed"
1|the same with another tool's variables|another tool|merged review/refs-guard $'#!/bin/dash\nexit 1'; cp "$forge/review/refs-guard" "$installed"; change '.env += {GIT_CONFIG_KEY_5: "a.b", GIT_CONFIG_VALUE_5: "c"}'
1|the settings name another folder|git can refuse every commit and fetch|change '.env.GIT_CONFIG_VALUE_2 = "/none/.claude/hooks/refs-guard"'
1|the same with an old git in front|git 2.54 or newer refuses every commit and fetch|merged review/refs-guard $'#!/bin/dash\nexit 1'; cp "$forge/review/refs-guard" "$installed"; front=$tmp/old
EOF

# --- Variables of the same kind that another tool set can hold a password. The script stops, and it neither prints nor copies them.
theirs() { # theirs <name> <what makes them, in jq> [<what it says>]
  local cmd says=${3:-another tool}
  change "$2"; cp "$live" "$tmp/theirs"
  for cmd in status diff wrapper hook pull push 'push --force'; do
    settings $cmd; check_not "$1: $cmd stops" test $? = 0
    check "$1: $cmd says why, without a value" test "$(grep -c "$says" "$tmp/out") $(grep -ci 'made-up\|extraheader' "$tmp/out")" = '1 0'
  done
  check "$1: the live file is as it was" cmp "$tmp/theirs" "$live"
  check "$1: the checkout too" test -z "$(git -C "$forge" status --porcelain)"
  check "$1: doctor.sh says it once" notes "settings check failed.*$says"
}
merged; new_home; go scripts/link.sh; change 'del(.env)'; theirs "another tool's variables alone" '.env += {GIT_CONFIG_COUNT: "1", GIT_CONFIG_KEY_0: "http.extraHeader", GIT_CONFIG_VALUE_0: "Authorization: made-up"}'
new_home; go scripts/link.sh; theirs "another tool's variables beside the hook's" '.env += {GIT_CONFIG_KEY_5: "http.extraHeader", GIT_CONFIG_VALUE_5: "made-up"}'
new_home; go scripts/link.sh; theirs "a value without its key" '.env.GIT_CONFIG_VALUE_7 = "made-up"' 'GIT_CONFIG_VALUE_7 without GIT_CONFIG_KEY_7'
new_home; go scripts/link.sh; theirs "a key of the hook is gone" 'del(.env.GIT_CONFIG_KEY_2)' 'GIT_CONFIG_VALUE_2 without GIT_CONFIG_KEY_2'
change 'del(.env.GIT_CONFIG_VALUE_2)'; start; check "a key of the hook is gone: without the value the next start puts both back" guards
new_home; go scripts/link.sh; change '.env.GIT_CONFIG_NOSYSTEM = "1"'; check "another variable for git is nobody's business" quiet

# --- The update at session start doesn't go through the hook, so a broken one can't keep its own repair away.
merged; git init -q --bare "$HUB/forge.git"; git -C "$forge" remote add origin git@github.com:forge.git; git -C "$forge" push -q -u origin dev 2>/dev/null
git -C "$forge" config forge.autosync true; new_home; start; check "sync: the hook is on" guards
git clone -q -b dev git@github.com:forge.git "$tmp/w/forge" 2>/dev/null; cd "$tmp/w/forge" || exit
echo '# newer' >>review/refs-guard; git commit -q -a -m 2; git push -q origin dev
printf '#!/bin/dash\nexit 1\n' >"$installed"; rm -f "$claude/.forge-sync-stamp"; start
check "sync: the update came although the hook refuses everything" test "$(git -C "$forge" rev-parse HEAD)" = "$(git rev-parse HEAD)"
check "sync: it brought the repaired hook" cmp review/refs-guard "$installed"; check "sync: the hook works" guards
}

[[ ${1-} == installation ]] || rules
if [[ $OSTYPE == darwin* && ${1-} != installation ]]; then
  echo "The installation isn't tested on a Mac. Its scripts write to the home folder, and one mistake here would write to the real one. CI tests it on Linux."
else
  (OSTYPE=darwin27 GITHUB_ACTIONS=; installation) >/dev/null 2>&1; check "the installation part stops on a Mac" test $? = 2
  (HOME=$tmp/w; installation) >/dev/null 2>&1; check "the installation part stops with another home folder" test $? = 2
  installation "$@"
fi
echo "$((n - fail)) of $n refs-guard checks pass"; finished=1; exit "$(( fail > 0 ))"
}

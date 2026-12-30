#!/usr/bin/env bash
# Keep the owner's part of ~/.claude/settings.json in step with settings/claude.json.
# Claude Code and Orca both rewrite that file, so it is merged key by key and never linked.
#   settings.sh status   in-sync (also without refs-guard, on a machine that can't use it) | unpushed (a push goes through, or
#                        leaves out only a home-guard or refs-guard that doesn't work) | drift: <keys> (these changed outside
#                        agent-forge: the live file has neither the value of the last push nor agent-forge's)
#   settings.sh diff     name those keys, and show where the live file differs on the owned ones
#   settings.sh pull     copy the live values into this checkout's settings/claude.json
#   settings.sh push     write agent-forge's values into the live file; stops on drift
#                        unless --force. A home-guard that doesn't work holds back only itself: its variable stays as the
#                        live file has it, the rest is pushed, and the status is 1. A refs-guard that doesn't work goes out of
#                        the live file, because git would refuse every commit and fetch
#   settings.sh wrapper  say in one line why a session's commands run without protection (status 1 when home-guard doesn't work)
#                        or not at all (status 2); nothing when all is well
#   settings.sh unwrap   take the wrapper out of the live file and nothing else, for when it doesn't work. It comes back with the
#                        next push that finds it working
#   settings.sh hook     say in one line why git runs no refs-guard in a session (status 1 when refs-guard doesn't work, 3 when git
#                        is too old for it), or why it refuses every commit and fetch there, or can (status 2); nothing when all is well,
#                        and on a machine that only another folder would help
#   settings.sh unfit    say why this machine can't use refs-guard and what would change that; status 1 when it can
#   settings.sh try <file>  say why this home-guard or refs-guard doesn't work, with status 1; nothing when it does. The status is
#                        2 when a refs-guard couldn't be tried, which says nothing about the file
# Run pull from a worktree, so the change reaches the live checkout through a PR.
set -euo pipefail

FORGE=${FORGE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)}
CLAUDE=${CLAUDE_DIR:-$HOME/.claude}
live="$CLAUDE/settings.json"
mine="$FORGE/settings/claude.json"
base="$CLAUDE/.forge-settings-base.json"   # the owned part as of the last push

# Top-level keys agent-forge owns. Every other key is left alone.
owned='["attribution","autoMode","effortLevel","enabledPlugins","extraKnownMarketplaces","includeGitInstructions","model","modelSettings","permissions","skipDangerousModePermissionPrompt","skipWorkflowUsageWarning","statusLine","theme"]'
# Hooks whose command matches this belong to another tool and stay untouched.
foreign='\.orca/agent-hooks'
# Variables in env that agent-forge owns. Claude Code takes a value as it stands, so the file in the repo has $HOME/.claude in
# front of a path, and the live file the real folder. push refuses a key of settings/claude.json that is in neither list.
# git reads its config from the GIT_CONFIG variables too. They name review/refs-guard as a hook.
ours='["CLAUDE_CODE_SHELL_PREFIX","GIT_CONFIG_COUNT","GIT_CONFIG_KEY_0","GIT_CONFIG_VALUE_0","GIT_CONFIG_KEY_1","GIT_CONFIG_VALUE_1","GIT_CONFIG_KEY_2","GIT_CONFIG_VALUE_2"]'

defs='def swap_folder($from; $to): if type == "string" and startswith($from + "/") then $to + ltrimstr($from) else . end;
      def our_env($from; $to): (.env // {}) | with_entries(select(.key | IN($ours[])) | .value |= swap_folder($from; $to));
      def git_config: with_entries(select(.key | test("^GIT_CONFIG_(COUNT|(KEY|VALUE)_[0-9]+)$")));
      def wrong_config: [(.env // {} | git_config) as $e | $e | keys[] | capture("_(?<n>[0-9]+)$").n | . as $n | $e["GIT_CONFIG_KEY_" + $n]
        | if . == null then "GIT_CONFIG_VALUE_\($n) without GIT_CONFIG_KEY_\($n). Take the value out of the file"
          elif tostring | startswith("hook.agent-forge-") then empty
          else "GIT_CONFIG variables of another tool. Move what they set into ~/.gitconfig" end][0];
      def foreign: any(.hooks[]?; (.command // "") | test($foreign));
      def mixed: any(.hooks[]?; (.command // "") | test($foreign)) and any(.hooks[]?; (.command // "") | test($foreign) | not);'

# The owned keys of the live file, plus the hook groups and variables no other tool owns. git reads one list of GIT_CONFIG
# variables, and a value in it can be a password. With another tool's in it, the script neither shows, copies nor replaces any.
extract() {
  jq --argjson owned "$owned" --arg foreign "$foreign" --argjson ours "$vars" --arg claude "$CLAUDE" "$defs"'
    if any(.hooks[]?[]?; mixed) then error("a hook group mixes agent-forge hooks with another tool'"'"'s")
      elif ($ours | index("GIT_CONFIG_COUNT")) and wrong_config then error("env holds " + wrong_config)
      else . end
    | . as $s
    | reduce $owned[] as $k ({}; if ($s | has($k)) then .[$k] = $s[$k] else . end)
    | .hooks = (($s.hooks // {})
        | with_entries(.value |= map(select(foreign | not)))
        | with_entries(select(.value | length > 0)))
    | .env = ($s | our_env($claude; "$HOME/.claude")) | if .env == {} then del(.env) else . end' "$live"
}
# The wrapper that settings/claude.json names, as the live file has to name it. Empty when it names none.
wrapper() { jq -r --argjson ours "$ours" --arg foreign '' --arg claude "$CLAUDE" "$defs"'our_env("$HOME/.claude"; $claude).CLAUDE_CODE_SHELL_PREFIX // empty' "$mine"; }
# limited <command>: prints what the command says and gives its status. perl reads until all that it started has closed the output.
# After 5 seconds it ends that and says so, and the status is 142.
limited() {
  perl -e '$SIG{ALRM} = sub { kill KILL => -$p; print "\nit takes longer than 5 seconds\n"; exit 142 }; defined($p = open OUT, "-|") or die "$!\n";
    if (!$p) { setpgrp; open STDERR, ">&STDOUT"; exec @ARGV; exit 127 }
    alarm 5; print while <OUT>; close OUT; exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "$@" 2>&1
}
# works <wrapper>: asks through it whether a command can write the live file or hooks/, and on a Mac the answer has to be no. The
# live file alone doesn't tell, because it can be locked. It asks as a hook, and as a Bash call with and without a snapshot of the
# shell. The wrapper tells these apart by the text in front. The answer repeats a word from stdin, because git-guard.sh reads the
# call there and refuses nothing without one. The number before that text is the status with which the command ends. The wrapper
# has to give it back, because a session takes its status for that of the command. When the wrapper doesn't work, why says so.
works() {
  local shell=bash form own rc
  [[ ! -d /System/Library ]] || shell=zsh
  for form in '2 ' "0 source /x/shell-snapshots/snapshot-$shell-x 2>/dev/null || true && " '3 { \builtin shopt -u extglob failglob; } 2>/dev/null || true && '; do
    own=${form%% *} rc=0; why=$(echo heard | limited bash -c '"$@"' _ "$1" "${form#* }read -r word; [ -w $(printf %q "$live") ] || [ -w $(printf %q "$CLAUDE/hooks") ] && echo \"open \$word\" || echo \"shut \$word\"; exit $own") || rc=$?
    case $rc:${why##*$'\n'} in   # the owner's .zshenv can print something first
      "$own:shut heard") continue ;;
      "$own:open heard") [[ -d /System/Library ]] || continue; why="a command can still write $live or $CLAUDE/hooks" ;;
      142:*) why="it doesn't end within 5 seconds" ;;
      0: | "$own:") why="a command that it starts does nothing" ;;
      "$own:shut "* | "$own:open "*) why="a command that it starts doesn't get its stdin" ;;
      *: | *:shut\ * | *:open\ *) why="it ends with status $rc for a command whose own status is $own" ;;
    esac
    return 1
  done
}
# old_git: true when the first git on the PATH starts no hook from its config, as before 2.54. Then why says so.
old_git() {
  local major minor number version
  version=$(git --version 2>/dev/null) || version="an error at --version"
  read -r _ _ number _ <<<"$version"
  IFS=. read -r major minor _ <<<"$number"
  why="it needs git 2.54 or newer, and $(command -v git) gives $version"
  ! [[ $major =~ ^[0-9]+$ && $minor =~ ^[0-9]+$ ]] || (( major < 2 || (major == 2 && minor < 54) ))
}
# odd_path <path>: true when a shell takes a character in it for something else. Then why says so.
odd_path() {
  why="git starts it through a shell, and $1 has a character in it that a shell takes for something else, such as a space or a quote"
  [[ $1 == *[[:space:]\'\"\`\$\&\(\)\;\|\<\>*?[\\]* ]]
}
# unfit: true when this machine can't use refs-guard, whatever is in the file. Then why says so, and what would change it. A git
# that fails doesn't count as an old one, because the next call can go well.
unfit() {
  if odd_path "$CLAUDE"; then why+=". Another folder changes that."
  elif old_git && [[ $why != *' an error at --version' ]]; then why+=". The first session start with a newer git switches it on."
  else return 1; fi
}
# try_hook <refs-guard>: runs git with it in a throwaway repo that seems to come from GitHub, with the variables of
# settings/claude.json. Prints what goes wrong. git takes any error in the hook for a refusal, so a broken one would stop every
# commit and fetch of every session. The status is 2 when what goes wrong says nothing about the hook: this git, the
# path, the temporary folder, jq, perl, the throwaway repo, or a step that takes too long.
try_hook() (
  fails() { echo "$1 with it: $(tail -n 1 <<<"$out")"; [[ $out != *$'\nit takes longer than 5 seconds' ]] || exit 2; exit 1; }
  if old_git; then echo "$why"; exit 2; fi
  if odd_path "$1"; then echo "$why"; exit 2; fi
  if [[ ! -x $1 ]]; then echo "it is missing or can't be started"; exit 1; fi
  dir=$(mktemp -d 2>/dev/null) || { echo "there is no temporary folder to try it in"; exit 2; }
  trap 'rm -rf "$dir"' EXIT
  unset $(git rev-parse --local-env-vars)
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@b.c GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@b.c
  pairs=$(jq -r --arg file "$1" --arg foreign '' "$defs"'
    .env // {} | git_config | to_entries[] | "\(.key)=\(if .value == "$HOME/.claude/hooks/refs-guard" then $file else .value end)"' "$mine" 2>/dev/null) || { echo "$mine can't be read"; exit 2; }
  out=$(exec 2>&1; limited git init -q -b main "$dir/r" && cd "$dir/r" && git commit -q --allow-empty -m 1 && git clone -q --bare . "$dir/b.git" &&
    git remote add origin git@github.com:o/r.git && git update-ref refs/remotes/origin/main "$(git commit-tree -p HEAD -m 2 'HEAD^{tree}')") &&
    cd "$dir/r" || { echo "no throwaway repo could be made to try it: $(tail -n 1 <<<"$out")"; exit 2; }
  while IFS= read -r pair; do [[ -z $pair ]] || export "$pair"; done <<<"$pairs"
  out=$(limited git switch -q -c x && limited git commit -q --allow-empty -m 3) || fails "a commit on a branch fails"
  out=$(limited git fetch -q "$dir/b.git" '+refs/heads/*:refs/remotes/b/*') || fails "a fetch fails"
  out=$(limited git switch -q main && limited git merge -q --ff-only origin/main) || fails "an update of main from the remote fails"
  if out=$(limited git commit -q --allow-empty -m 4); then echo "a commit on main isn't refused with it"; exit 1; fi
  [[ $out == *'refs-guard: refused'* ]] || fails "a commit on main fails, but it isn't refused"
) </dev/null
# about_hook: sets about to what "settings.sh hook" says. False when the hook can't be on now. One that is on stays when it couldn't
# be tried, because it has just answered for a branch x.
about_hook() {
  local at=$CLAUDE/hooks/refs-guard rc=0
  about=''
  if [[ $hook == unfit ]]; then about="refs-guard is off, because $cannot"; return 0; fi
  if [[ ! -e $at ]]; then about="refs-guard is off, because $at is missing. A session start brings it back once it can be copied."; return 1; fi
  why=$(try_hook "$at") || rc=$?
  (( rc < 2 )) || rc=2   # one that was stopped says nothing about the file either
  case $rc:$hook in
    0:on) ;;
    2:on) about="refs-guard stays on, but it couldn't be tried: $why." ;;
    0:*) about="refs-guard is off, because $live doesn't name it as settings/claude.json does. In your own terminal, $FORGE/scripts/link.sh repairs that or says what is in the way." ;;
    2:off) about="refs-guard is off, because $at couldn't be tried: $why. The next session start tries again."; return 1 ;;
    2:stops) about="refs-guard is off, because $at didn't let a commit through. A session start brings it back once it works."; return 1 ;;
    *) about="refs-guard is off, because $at doesn't work: $why. A session start brings it back once it works."; return 1 ;;
  esac
}
way_out="In your own terminal, $FORGE/scripts/link.sh puts agent-forge's files back. If that doesn't help, $FORGE/scripts/settings.sh unwrap switches it off until it works again."
# about_wrapper: sets about to what "settings.sh wrapper" says, and gives its status. Without a wrapper in settings/claude.json it
# looks at the one that the live file still has.
about_wrapper() {
  local at=${prefix:-$CLAUDE/hooks/home-guard} off="the commands of a session run without protection, because"
  about=''
  if [[ -z $prefix && $inlive != "$at" ]]; then return 0; fi
  if works "$at"; then
    [[ $inlive == "$at" ]] || about="$off $live doesn't name $at. In your own terminal, $FORGE/scripts/link.sh repairs that or says what is in the way."
  elif [[ $inlive == "$at" ]]; then about="every command of a session runs through $at, and it doesn't work: $why. $way_out"; return 2
  else about="$off $at doesn't work: $why. A session start brings it back once it works."; return 1; fi
}
writable() {
  [[ ! -w $live ]] || return 0
  if [[ -w $CLAUDE/hooks ]]; then why="It is locked. In your own terminal, chflags nouchg $live && chmod u+w $live undoes that"
  else why="home-guard refuses that to every command of a session, so run this in your own terminal: $FORGE/scripts/settings.sh $*"; fi
  echo "settings.sh: $live can't be written here. $why" >&2
  exit 1
}
# same <JSON> <JSON>: jq writes into variables, because a reader that stops at the first difference can make it complain.
same() { local a b; a=$(jq -S . <<<"$1") && b=$(jq -S . <<<"$2") && [[ $a == "$b" ]]; }

if [[ ${1:-} == try && ${2##*/} == refs-guard ]]; then try_hook "$2"; exit; fi
if [[ ${1:-} == try ]]; then works "$2" || { echo "$why"; exit 1; }; exit 0; fi
if [[ ${1:-} == unfit ]]; then unfit || exit 1; echo "$why"; exit 0; fi
[[ -f $live && ! -L $live ]] || { echo "settings.sh: $live must be a regular file" >&2; exit 1; }
cmd=${1:-status}
# How many of git's settings the live file announces, when the hook is among them. git ends with an error when the number is wrong.
listed=$(jq -r '.env // {} | if any(.[]; tostring | startswith("hook.agent-forge-")) then .GIT_CONFIG_COUNT // 0 else empty end' "$live")
# A machine that can't use refs-guard gets none of its variables, so there another tool's are in nobody's way.
vars=$ours
if [[ -z $listed ]] && unfit; then vars=$(jq -c 'map(select(startswith("GIT_CONFIG_") | not))' <<<"$ours"); fi

if [[ $cmd == pull ]]; then
  before=$(wrapper 2>/dev/null) || before=''
  named() { jq -S --arg foreign '' "$defs"'.env // {} | git_config' "$mine" 2>/dev/null || :; }
  hook=$(named)
  extract > "$mine.tmp" || { rm -f "$mine.tmp"; echo "settings.sh: nothing was pulled" >&2; exit 1; }
  # A machine that can't use refs-guard doesn't name it. That is no wish to switch it off on the others.
  if unfit; then
    jq --arg foreign '' --slurpfile mine "$mine" "$defs"'($mine[0].env // {} | git_config) as $hook
      | if $hook != {} and (.env // {} | git_config) == {} then .env += $hook else . end' "$mine.tmp" > "$mine.new" 2>/dev/null && mv "$mine.new" "$mine.tmp" ||
      { rm -f "$mine.tmp" "$mine.new"; echo "settings.sh: nothing was pulled, because $mine can't be read" >&2; exit 1; }
  fi
  mv "$mine.tmp" "$mine"
  if [[ -n $before && -z $(wrapper) ]]; then echo "settings: the live file doesn't name home-guard, so it is out of $mine too" >&2; fi
  if [[ $(named) != "$hook" ]]; then echo "settings: the live file doesn't name refs-guard as $mine did, so that is changed too" >&2; fi
  echo "pulled into $mine"
  exit 0
fi
if [[ $cmd == unwrap ]]; then
  writable "$@"
  tmp=$(mktemp "$CLAUDE/.settings.XXXXXX")
  jq 'del(.env.CLAUDE_CODE_SHELL_PREFIX)' "$live" > "$tmp" || { rm -f "$tmp"; exit 1; }
  chmod 644 "$tmp"; mv "$tmp" "$live"
  echo "settings: home-guard is switched off. The commands of new sessions run without protection from now on. Restart the open sessions, because they still use it. They will now say that the guard is gone. That is this change, so leave the file as it is and don't put a copy back. The next session start switches it on again if it works then."
  exit 0
fi

[[ -f $mine ]] || { echo "settings.sh: $mine is missing; run pull first" >&2; exit 1; }
now=$(extract)
want=$(cat "$mine")
prefix=$(wrapper)
inlive=$(jq -r '.env.CLAUDE_CODE_SHELL_PREFIX // empty' "$live")   # the wrapper that the live file names
# Whether the live file names refs-guard as settings/claude.json does: on or off, and none when that has no hook for git.
hook=$(jq -r --argjson ours "$ours" --arg foreign '' --arg claude "$CLAUDE" --slurpfile live "$live" "$defs"'
  [our_env("$HOME/.claude"; $claude), $live[0].env // {}] | map(git_config) | if .[0] == {} then "none" elif .[0] == .[1] then "on" else "off" end' "$mine")
# stops: git starts the file for every commit and fetch, and takes its error for a refusal, as it does with an odd path.
# Here the file is asked about a branch x.
if [[ $hook == on ]] && odd_path "$CLAUDE"; then hook=stops
elif [[ $hook == on ]] && command -v perl >/dev/null && ! limited sh -c 'echo "0 0 refs/heads/x" | "$0" prepared' "$CLAUDE/hooks/refs-guard" </dev/null >/dev/null; then hook=stops; fi
# A hook that is on and answers stays, for a session whose git can use it. On a machine that can't, nothing else is wanted than
# settings without it, so no start asks for what a push wouldn't do.
unhook() { jq --arg foreign '' "$defs"'(.env // {} | git_config) as $out | .env |= with_entries(select($out[.key] == null)) | if .env == {} then del(.env) else . end' <<<"$want"; }
if [[ $hook == off ]] && unfit; then hook=unfit cannot=$why want=$(unhook); fi
named=false; if [[ $inlive == "$prefix" && $hook != off && $hook != stops ]]; then named=true; fi
# Without a base that can be read, each key that the live file has counts as changed when agent-forge has another value. Only
# the first push on a machine, when the live file has no hook of agent-forge yet, writes over those. A variable that is gone is
# no such change, so the push after unwrap brings it back.
last=$(jq -c 'select(type == "object")' "$base" 2>/dev/null) || last=''
state=$(jq -nr --argjson named "$named" --slurpfile now <(echo "$now") --slurpfile want <(echo "$want") --slurpfile last <(echo "${last:-null}") '
  $now[0] as $now | $want[0] as $want | ($last[0] // {}) as $base
  | ([$now + $want + $base | keys[] | select(. != "env" and $now[.] != $base[.] and $now[.] != $want[.])]
      + [$now.env // {} | keys[] | select($now.env[.] != $base.env[.] and $now.env[.] != $want.env[.]) | "env"] | unique) as $changed
  | if $now == $want and $now == $base and $named then "in-sync"
    elif $changed == [] or ($last[0] == null and ($now.hooks | tostring | test("git-guard\\.sh|agent-forge/") | not)) then "unpushed"
    else "drift: " + ($changed | join(", ")) end')

case $cmd in
  status)
    echo "$state" ;;
  diff)
    if [[ $state == drift:* ]]; then echo "changed outside agent-forge: ${state#drift: }"; fi
    now=$(jq -S . <<<"$now"); want=$(jq -S . <<<"$want")
    diff -u --label live --label agent-forge <(echo "$now") <(echo "$want") || (( $? == 1 )) ;;
  wrapper)
    rc=0; about_wrapper || rc=$?
    if [[ -n $about ]]; then echo "$about"; fi
    exit "$rc" ;;
  hook)
    # The file is link.sh's, which tried it. So with a git that knows such hooks and the variables in place, it is on.
    rc=0 about=''
    if [[ $hook == stops ]]; then
      rc=2 about="git $(! old_git || echo '2.54 or newer ')refuses every commit and fetch of a session, because $CLAUDE/hooks/refs-guard doesn't work. In your own terminal, $FORGE/scripts/link.sh repairs that or says what is in the way."
    elif [[ ( $hook == off || $hook == unfit ) && ${listed:-0} != 0 ]]; then
      rc=2 about="git can refuse every commit and fetch of a session, because $live names refs-guard in another way than settings/claude.json. In your own terminal, run $FORGE/scripts/settings.sh push --force, and restart the open sessions."
    elif [[ $hook == off ]]; then about_hook || rc=$?
    elif [[ $hook == unfit ]]; then if ! odd_path "$CLAUDE"; then about_hook; rc=3; fi
    elif [[ $hook == on ]] && old_git; then rc=3 about="refs-guard is off in this session, because $why."; fi
    if [[ -n $about ]]; then echo "$about"; fi
    exit "$rc" ;;
  push)
    if [[ $(git -C "$FORGE" rev-parse --git-dir 2>/dev/null) == *"/worktrees/"* ]]; then
      echo "settings.sh: push runs from the live checkout, not a worktree" >&2; exit 1
    fi
    unknown=$(jq -r --argjson owned "$owned" --argjson ours "$ours" '
      [(keys - $owned - ["env", "hooks"])[], ((.env // {} | keys) - $ours | map("env." + .))[]] | join(", ")' "$mine")
    if [[ -n $unknown ]]; then
      echo "settings: nothing was pushed, because $mine has keys that settings.sh doesn't know: $unknown. Name a variable of env in ours and any other key in owned, at the top of settings.sh, or take it out." >&2
      exit 1
    fi
    if [[ $state == drift:* && ${2:-} != --force ]]; then
      echo "settings: nothing was pushed, because $live was changed outside agent-forge: ${state#drift: }. Run 'settings.sh diff', then pull the change into a worktree or push with --force." >&2
      exit 1
    fi
    # Every command of every session runs through the wrapper, so one that doesn't work is never added. One that is live stays,
    # because only the owner switches the protection off.
    rc=0 pushing=$vars done="in sync" said=''
    if [[ -n $prefix ]] && ! about_wrapper; then rc=1 said=$about pushing=$(jq -c '. - ["CLAUDE_CODE_SHELL_PREFIX"]' <<<"$vars"); fi
    # A refs-guard that doesn't work leaves the live file, because git would refuse every commit and fetch.
    if [[ $hook != none ]] && ! about_hook; then
      rc=1 state=unpushed said+=${said:+$'\n'settings: }$about
      if [[ $hook != off ]]; then said+=" Restart the sessions that are still open, because they still use it."; fi
      want=$(unhook)
    elif [[ $hook == on || $hook == unfit ]] && [[ -n $about ]]; then said+=${said:+$'\n'settings: }$about; fi
    if [[ $state != in-sync ]]; then
      writable "$@"
      tmp=$(mktemp "$CLAUDE/.settings.XXXXXX")
      jq --argjson owned "$owned" --arg foreign "$foreign" --argjson ours "$pushing" --arg claude "$CLAUDE" --slurpfile m <(echo "$want") "$defs"'
        $m[0] as $mine | . as $live
        | reduce $owned[] as $k ($live; if ($mine | has($k)) then .[$k] = $mine[$k] else del(.[$k]) end)
        | (($live.hooks // {}) | keys_unsorted) as $le
        | (($mine.hooks // {}) | keys_unsorted) as $me
        | .hooks = (reduce ($le + ($me - $le))[] as $e ({};
            (($mine.hooks[$e] // []) + (($live.hooks[$e] // []) | map(select(foreign)))) as $g
            | if ($g | length) > 0 then .[$e] = $g else . end))
        | .env = ((.env // {}) | with_entries(select(.key | IN($ours[]) or ($ours | index("GIT_CONFIG_COUNT")) and test("^GIT_CONFIG_(KEY|VALUE)_") | not))) + ($mine | our_env("$HOME/.claude"; $claude))
        | if .env == {} then del(.env) else . end' "$live" > "$tmp"
      jq empty "$tmp"
      noted=$(mktemp "$CLAUDE/.settings.XXXXXX")
      live=$tmp extract | jq -S . > "$noted"
      # Every open session reloads the file when it changes, so it is left alone when only the base is behind. settings-guard
      # compares the two at once, so they change together.
      if same "$(cat "$live")" "$(cat "$tmp")"; then rm "$tmp"
      else
        cp -p "$live" "$CLAUDE/.forge-settings-prev.json"
        chmod 644 "$tmp"
        mv "$tmp" "$live"; done="pushed (previous file kept at $CLAUDE/.forge-settings-prev.json)"
      fi
      mv "$noted" "$base"
    fi
    if (( rc == 0 )) || [[ $done != "in sync" ]]; then echo "settings: $done"; fi
    if [[ -n $said ]]; then echo "settings: $said" >&2; fi
    exit "$rc" ;;
  *)
    echo "usage: settings.sh status|diff|pull|push [--force]|wrapper|unwrap|hook|unfit|try <file>" >&2; exit 64 ;;
esac

#!/usr/bin/env bash
# Keep the owner's part of ~/.claude/settings.json in step with settings/claude.json.
# Claude Code and Orca both rewrite that file, so it is merged key by key and never linked.
#   settings.sh status   in-sync | unpushed (a push goes through, or leaves out only a home-guard that doesn't work) |
#                        drift: <keys> (these changed outside agent-forge: the live file has neither the value of the last
#                        push nor agent-forge's)
#   settings.sh diff     name those keys, and show where the live file differs on the owned ones
#   settings.sh pull     copy the live values into this checkout's settings/claude.json
#   settings.sh push     write agent-forge's values into the live file; stops on drift
#                        unless --force. A home-guard that doesn't work holds back only itself: its variable stays as the
#                        live file has it, the rest is pushed, and the status is 1
#   settings.sh wrapper  say in one line why a session's commands run without protection (status 1 when home-guard doesn't work)
#                        or not at all (status 2); nothing when all is well
#   settings.sh unwrap   take the wrapper out of the live file and nothing else, for when it doesn't work. It comes back with the
#                        next push that finds it working
#   settings.sh try <wrapper>  say why this wrapper doesn't work, with status 1; nothing when it does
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
ours='["CLAUDE_CODE_SHELL_PREFIX"]'

defs='def swap_folder($from; $to): if type == "string" and startswith($from + "/") then $to + ltrimstr($from) else . end;
      def our_env($from; $to): (.env // {}) | with_entries(select(.key | IN($ours[])) | .value |= swap_folder($from; $to));
      def foreign: any(.hooks[]?; (.command // "") | test($foreign));
      def mixed: any(.hooks[]?; (.command // "") | test($foreign)) and any(.hooks[]?; (.command // "") | test($foreign) | not);'

# The owned keys of the live file, plus the hook groups and variables no other tool owns.
extract() {
  jq --argjson owned "$owned" --arg foreign "$foreign" --argjson ours "$ours" --arg claude "$CLAUDE" "$defs"'
    if any(.hooks[]?[]?; mixed) then error("a hook group mixes agent-forge hooks with another tool'"'"'s") else . end
    | . as $s
    | reduce $owned[] as $k ({}; if ($s | has($k)) then .[$k] = $s[$k] else . end)
    | .hooks = (($s.hooks // {})
        | with_entries(.value |= map(select(foreign | not)))
        | with_entries(select(.value | length > 0)))
    | .env = ($s | our_env($claude; "$HOME/.claude")) | if .env == {} then del(.env) else . end' "$live"
}
# The wrapper that settings/claude.json names, as the live file has to name it. Empty when it names none.
wrapper() { jq -r --argjson ours "$ours" --arg foreign '' --arg claude "$CLAUDE" "$defs"'our_env("$HOME/.claude"; $claude).CLAUDE_CODE_SHELL_PREFIX // empty' "$mine"; }
# works <wrapper>: asks through it whether a command can write the live file or hooks/, and on a Mac the answer has to be no. The
# live file alone doesn't tell, because it can be locked. It asks as a hook, and as a Bash call with and without a snapshot of the
# shell. The wrapper tells these apart by the text in front. The answer repeats a word from stdin, because git-guard.sh reads the
# call there and refuses nothing without one. The number before that text is the status with which the command ends. The wrapper
# has to give it back, because a session takes its status for that of the command. When the wrapper doesn't work, why says so.
# perl reads until all that it started has closed the output, and after 5 seconds it ends that.
works() {
  local shell=bash form own rc
  [[ ! -d /System/Library ]] || shell=zsh
  for form in '2 ' "0 source /x/shell-snapshots/snapshot-$shell-x 2>/dev/null || true && " '3 { \builtin shopt -u extglob failglob; } 2>/dev/null || true && '; do
    own=${form%% *} rc=0; why=$(echo heard | perl -e '$SIG{ALRM} = sub { kill KILL => -$p; exit 142 }; defined($p = open OUT, "-|") or die "$!\n";
      if (!$p) { setpgrp; open STDERR, ">&STDOUT"; exec qw(bash -c "$@" _), @ARGV }
      alarm 5; print while <OUT>; close OUT; exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "$1" "${form#* }read -r word; [ -w $(printf %q "$live") ] || [ -w $(printf %q "$CLAUDE/hooks") ] && echo \"open \$word\" || echo \"shut \$word\"; exit $own" 2>&1) || rc=$?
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

if [[ ${1:-} == try ]]; then works "$2" || { echo "$why"; exit 1; }; exit 0; fi
[[ -f $live && ! -L $live ]] || { echo "settings.sh: $live must be a regular file" >&2; exit 1; }
cmd=${1:-status}

if [[ $cmd == pull ]]; then
  before=$(wrapper 2>/dev/null) || before=''
  extract > "$mine.tmp" || { rm -f "$mine.tmp"; echo "settings.sh: nothing was pulled" >&2; exit 1; }
  mv "$mine.tmp" "$mine"
  if [[ -n $before && -z $(wrapper) ]]; then echo "settings: the live file doesn't name home-guard, so it is out of $mine too" >&2; fi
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
named=false; if [[ $inlive == "$prefix" ]]; then named=true; fi
# Without a base that can be read, each key that the live file has counts as changed when agent-forge has another value. Only
# the first push on a machine, when the live file has no hook of agent-forge yet, writes over those. A variable that is gone is
# no such change, so the push after unwrap brings it back.
last=$(jq -c 'select(type == "object")' "$base" 2>/dev/null) || last=''
state=$(jq -nr --argjson named "$named" --slurpfile now <(echo "$now") --slurpfile want "$mine" --slurpfile last <(echo "${last:-null}") '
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
    rc=0 pushing=$ours done="in sync"
    if [[ -n $prefix ]] && ! about_wrapper; then rc=1 pushing=$(jq -c '. - ["CLAUDE_CODE_SHELL_PREFIX"]' <<<"$ours"); fi
    if [[ $state != in-sync ]]; then
      writable "$@"
      tmp=$(mktemp "$CLAUDE/.settings.XXXXXX")
      jq --argjson owned "$owned" --arg foreign "$foreign" --argjson ours "$pushing" --arg claude "$CLAUDE" --slurpfile m "$mine" "$defs"'
        $m[0] as $mine | . as $live
        | reduce $owned[] as $k ($live; if ($mine | has($k)) then .[$k] = $mine[$k] else del(.[$k]) end)
        | (($live.hooks // {}) | keys_unsorted) as $le
        | (($mine.hooks // {}) | keys_unsorted) as $me
        | .hooks = (reduce ($le + ($me - $le))[] as $e ({};
            (($mine.hooks[$e] // []) + (($live.hooks[$e] // []) | map(select(foreign)))) as $g
            | if ($g | length) > 0 then .[$e] = $g else . end))
        | .env = ((.env // {}) | with_entries(select(.key | IN($ours[]) | not))) + ($mine | our_env("$HOME/.claude"; $claude))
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
    if (( rc )); then echo "settings: $about" >&2; fi
    exit "$rc" ;;
  *)
    echo "usage: settings.sh status|diff|pull|push [--force]|wrapper|unwrap|try <wrapper>" >&2; exit 64 ;;
esac

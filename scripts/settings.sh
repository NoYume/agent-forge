#!/usr/bin/env bash
# Keep the owner's part of ~/.claude/settings.json in step with settings/claude.json.
# Claude Code and Orca both rewrite that file, so it is merged key by key and never linked.
#   settings.sh status   in-sync | unpushed (agent-forge is ahead) | drift (the live file changed)
#   settings.sh diff     show where the live file differs on the owned keys
#   settings.sh pull     copy the live values into this checkout's settings/claude.json
#   settings.sh push     write agent-forge's values into the live file; stops on drift
#                        unless --force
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
# front of a path, and the live file the real folder.
ours='^CLAUDE_CODE_SHELL_PREFIX$'

defs='def swap_folder($from; $to): if type == "string" and startswith($from + "/") then $to + ltrimstr($from) else . end;
      def our_env($from; $to): (.env // {}) | with_entries(select(.key | test($ours)) | .value |= swap_folder($from; $to));
      def foreign: any(.hooks[]?; (.command // "") | test($foreign));
      def mixed: any(.hooks[]?; (.command // "") | test($foreign)) and any(.hooks[]?; (.command // "") | test($foreign) | not);'

# The owned keys of the live file, plus the hook groups and variables no other tool owns.
extract() {
  jq --argjson owned "$owned" --arg foreign "$foreign" --arg ours "$ours" --arg claude "$CLAUDE" "$defs"'
    if any(.hooks[]?[]?; mixed) then error("a hook group mixes agent-forge hooks with another tool'"'"'s") else . end
    | . as $s
    | reduce $owned[] as $k ({}; if ($s | has($k)) then .[$k] = $s[$k] else . end)
    | .hooks = (($s.hooks // {})
        | with_entries(.value |= map(select(foreign | not)))
        | with_entries(select(.value | length > 0)))
    | .env = ($s | our_env($claude; "$HOME/.claude")) | if .env == {} then del(.env) else . end' "$live"
}
same() { diff -q <(jq -S . <<<"$1") <(jq -S . <<<"$2") >/dev/null; }

[[ -f $live && ! -L $live ]] || { echo "settings.sh: $live must be a regular file" >&2; exit 1; }
cmd=${1:-status}

if [[ $cmd == pull ]]; then
  extract > "$mine.tmp" && mv "$mine.tmp" "$mine"
  echo "pulled into $mine"
  exit 0
fi

[[ -f $mine ]] || { echo "settings.sh: $mine is missing; run pull first" >&2; exit 1; }
now=$(extract)
want=$(cat "$mine")
state=drift
if same "$now" "$want"; then state=in-sync
elif [[ ! -f $base ]] || same "$now" "$(cat "$base")"; then state=unpushed
fi

case $cmd in
  status)
    echo "$state" ;;
  diff)
    diff -u --label live --label agent-forge <(jq -S . <<<"$now") <(jq -S . <<<"$want") || true ;;
  push)
    if [[ $(git -C "$FORGE" rev-parse --git-dir 2>/dev/null) == *"/worktrees/"* ]]; then
      echo "settings.sh: push runs from the live checkout, not a worktree" >&2; exit 1
    fi
    if [[ $state == in-sync ]]; then
      jq -S . <<<"$now" > "$base"
      echo "settings: in sync"
      exit 0
    fi
    if [[ $state == drift && ${2:-} != --force ]]; then
      echo "settings: $live changed since the last push. Run 'settings.sh diff', then pull the change into a worktree or push with --force." >&2
      exit 1
    fi
    if [[ ! -w $live ]]; then
      echo "settings.sh: $live can't be written here. home-guard refuses that to every command of a session, so run this in your own terminal: $FORGE/scripts/settings.sh $*" >&2
      exit 1
    fi
    # Every command of every session runs through the wrapper, so the live file never names one that doesn't work.
    prefix=$(jq -r --arg ours "$ours" --arg foreign '' --arg claude "$CLAUDE" "$defs"'our_env("$HOME/.claude"; $claude).CLAUDE_CODE_SHELL_PREFIX // empty' "$mine")
    if [[ -n $prefix ]] && ! "$prefix" :; then
      echo "settings: nothing was pushed, because $prefix doesn't work" >&2
      exit 1
    fi
    tmp=$(mktemp "$CLAUDE/.settings.XXXXXX")
    jq --argjson owned "$owned" --arg foreign "$foreign" --arg ours "$ours" --arg claude "$CLAUDE" --slurpfile m "$mine" "$defs"'
      $m[0] as $mine | . as $live
      | reduce $owned[] as $k ($live; if ($mine | has($k)) then .[$k] = $mine[$k] else del(.[$k]) end)
      | (($live.hooks // {}) | keys_unsorted) as $le
      | (($mine.hooks // {}) | keys_unsorted) as $me
      | .hooks = (reduce ($le + ($me - $le))[] as $e ({};
          (($mine.hooks[$e] // []) + (($live.hooks[$e] // []) | map(select(foreign)))) as $g
          | if ($g | length) > 0 then .[$e] = $g else . end))
      | .env = ((.env // {}) | with_entries(select(.key | test($ours) | not))) + ($mine | our_env("$HOME/.claude"; $claude))
      | if .env == {} then del(.env) else . end' "$live" > "$tmp"
    jq empty "$tmp"
    cp -p "$live" "$CLAUDE/.forge-settings-prev.json"
    chmod 644 "$tmp"
    mv "$tmp" "$live"
    extract | jq -S . > "$base"
    echo "settings: pushed (previous file kept at $CLAUDE/.forge-settings-prev.json)" ;;
  *)
    echo "usage: settings.sh status|diff|pull|push [--force]" >&2; exit 64 ;;
esac

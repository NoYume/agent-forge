#!/usr/bin/env bash
# Link agent-forge into ~/.claude so Claude Code loads it. Safe to re-run.
#   link.sh                    create or repair every link and the copies in hooks/, then push settings
#   link.sh --check            list links and copies that are missing or wrong; exit 1 if any
#   link.sh --unlink           replace every link with a real copy, so ~/.claude
#                              works without agent-forge
#   --dry-run                  with either of the above: print, change nothing
# A file found where a link belongs is moved to ~/.claude/.forge-displaced/, never deleted. A link into agent-forge and a copy in
# hooks/ are replaced.
set -euo pipefail

FORGE=${FORGE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)}
CLAUDE=${CLAUDE_DIR:-$HOME/.claude}

action=link; dry=0
for arg in "$@"; do
  case $arg in
    --check) action=check ;;
    --unlink) action=unlink ;;
    --dry-run) dry=1 ;;
    *) echo "unknown option: $arg" >&2; exit 64 ;;
  esac
done

# agent-forge path <tab> path under ~/.claude. Every skill folder gets its own link:
# linking the whole skills directory makes Claude Code load each skill twice.
pairs() {
  printf '%s\t%s\n' \
    global/CLAUDE.md CLAUDE.md \
    review/agent-repo-setup bin/agent-repo-setup \
    review/agent-automerge bin/agent-automerge \
    review/templates/agent-repo templates/agent-repo \
    settings/statusline-command.sh statusline-command.sh
  local d
  for d in "$FORGE"/skills/*/ "$FORGE"/vendor/skills/*/; do
    [[ -f $d/SKILL.md ]] || continue   # git leaves the folder of a removed skill when it holds a file that git ignores
    d=${d%/}
    printf '%s\tskills/%s\n' "${d#"$FORGE"/}" "${d##*/}"
  done
}
# global/AGENTS.md carries what this file used to hold, so a leftover copy is moved aside.
retired="CODING.md"

# Links must point at the live checkout. Run from a worktree, this would make an unmerged
# branch the rules of every session.
if [[ $action != check && $dry == 0 && $(git -C "$FORGE" rev-parse --git-dir 2>/dev/null) == *"/worktrees/"* ]]; then
  echo "link.sh: run this from the live checkout, not a worktree" >&2; exit 1
fi

aside="$CLAUDE/.forge-displaced/$(date +%Y%m%d-%H%M%S)"
problems=0
problem() { echo "$1" >&2; problems=$((problems + 1)); }
move_aside() { # <path under ~/.claude>. It says so on stderr, because sync.sh shows the owner only that.
  mkdir -p "$(dirname "$aside/$1")"
  mv "$CLAUDE/$1" "$aside/$1"
  echo "moved aside: $CLAUDE/$1 -> $aside/$1" >&2
}

while IFS=$'\t' read -r src rel; do
  target="$FORGE/$src"; dest="$CLAUDE/$rel"
  linked=0 ours=0
  [[ -L $dest && $(readlink "$dest") == "$target" ]] && linked=1
  [[ -L $dest && $(readlink "$dest") == "$FORGE"/* ]] && ours=1

  if [[ $action == unlink ]]; then
    (( linked )) || continue
    if (( dry )); then echo "would restore: $dest"; continue; fi
    rm "$dest"
    cp -a "$target" "$dest"
    echo "restored: $dest"
    continue
  fi

  if [[ ! -e $target ]]; then
    problem "missing in agent-forge: $src"; continue
  fi
  (( linked )) && continue
  if [[ $action == check ]]; then
    problem "not linked: $dest"; continue
  fi
  if (( dry )); then
    [[ $ours == 0 && ( -e $dest || -L $dest ) ]] && echo "would move aside: $dest"
    echo "would link: $dest -> $target"
    continue
  fi
  mkdir -p "$(dirname "$dest")"
  if (( ours )); then rm "$dest"
  elif [[ -e $dest || -L $dest ]]; then move_aside "$rel"; fi
  ln -s "$target" "$dest"
  echo "linked: $dest"
done < <(pairs)

# These are copies, because review/home-guard keeps commands from writing in hooks/, and a link would lead out of there. The
# guard also stays when something happens to the checkout, so a file with uncommitted changes isn't copied.
# Sessions run these files all the time. The new ones get their names once they are whole. home-guard and its profile only work
# together, and a pair that doesn't work would stop every command of every session, so it has to run one first. A refs-guard that
# doesn't work would stop every commit and fetch, so it has to let some through first.
# git knows each version that the checkout had, so a copy that it doesn't know was changed in hooks/.
# hold <message>: a file in hooks/ stays as it was. That alone doesn't keep the settings from going live.
held=0
hold() { echo "$1" >&2; held=1; }
wrapper=$(jq -r '.env.CLAUDE_CODE_SHELL_PREFIX // empty' "$FORGE/settings/claude.json")
hook=$(jq -r '.env.GIT_CONFIG_COUNT // empty' "$FORGE/settings/claude.json")
for group in 'home-guard.sb home-guard' git-guard.sh refs-guard; do
  if [[ $group == home-guard* && -z $wrapper || $group == refs-guard && -z $hook ]]; then continue; fi   # sessions that are still open keep the copy they have
  # On a machine that can't use refs-guard nobody misses the file. settings.sh says so, at the push below.
  if [[ $group == refs-guard ]] && "$FORGE/scripts/settings.sh" unfit >/dev/null 2>&1; then continue; fi
  behind=''
  for name in $group; do
    src="$FORGE/review/$name"; dest="$CLAUDE/hooks/$name"
    if [[ ! -e $src ]]; then hold "missing in agent-forge: review/$name"; continue 2; fi
    if [[ ! -L $dest && ( -x $dest || ! -x $src ) ]] && cmp -s "$src" "$dest"; then continue; fi
    if [[ $action == check ]]; then hold "not the file of agent-forge: $dest"
    elif (( dry )); then echo "would copy: $src -> $dest"
    else behind+=" $name"; fi
  done
  [[ -n $behind ]] || continue
  edited=$(cd "$FORGE/review" && git diff --name-only --relative HEAD -- $group 2>/dev/null) ||
    { hold "not copied, because git can't tell whether it has uncommitted changes: $FORGE/review/${group// /, }. git -C $FORGE diff HEAD says why."; continue; }
  if [[ -n $edited ]]; then hold "not copied, because it has uncommitted changes: $FORGE/review/${edited//$'\n'/, }"; continue; fi
  mkdir -p "$CLAUDE/hooks"
  find "$CLAUDE/hooks" -maxdepth 1 -type d -name '.new.??????' -mmin +10 -exec rm -rf {} + || :   # an interrupted run left it
  new=$(mktemp -d "$CLAUDE/hooks/.new.XXXXXX") why=''
  for name in $group; do
    cp -p "$FORGE/review/$name" "$new/$name" && cmp -s "$FORGE/review/$name" "$new/$name" || why="could not be copied: $CLAUDE/hooks/$name"
  done
  if [[ -z $why && $group != git-guard.sh ]]; then
    name=${group##* }
    out=$("$FORGE/scripts/settings.sh" try "$new/$name" 2>&1) || case $? in
      1) why="not copied, because the new $name doesn't work: $out. The files in $CLAUDE/hooks stay as they were." ;;
      *) why="not copied, because the new $name couldn't be tried: $out. The files in $CLAUDE/hooks stay as they were, and the next session start tries again." ;;
    esac
  fi
  if [[ -n $why ]]; then hold "$why"; rm -rf "$new"; continue; fi
  for name in $behind; do
    dest="$CLAUDE/hooks/$name" changed=0
    if [[ -f $dest && ! -L $dest ]] && ! { [[ -s $dest ]] && git -C "$FORGE" cat-file -e "$(git hash-object --no-filters "$dest")"; } 2>/dev/null; then changed=1; fi
    mv -f "$new/$name" "$dest" || { hold "could not be copied: $dest"; continue; }
    echo "copied: $dest"
    if (( changed )); then echo "$dest had been changed there, and is agent-forge's file again" >&2; fi
  done
  rm -rf "$new"
done
if [[ $action != check && $dry == 0 && ! -x $CLAUDE/hooks/git-guard.sh ]]; then
  problem "the guard is missing, so the settings stay as they are: $CLAUDE/hooks/git-guard.sh"
fi

if [[ $action == unlink ]]; then
  # The restored CLAUDE.md imports from agent-forge. Point it at copies beside it instead.
  if (( dry )); then
    echo "would restore: $CLAUDE/AGENTS.md, and point CLAUDE.md's imports at ~/.claude"
  elif [[ -f $CLAUDE/CLAUDE.md && ! -L $CLAUDE/CLAUDE.md ]]; then
    cp "$FORGE/global/AGENTS.md" "$CLAUDE/AGENTS.md"
    sed -i.forge-tmp -e 's#^@~/agent-forge/global/#@#' "$CLAUDE/CLAUDE.md" && rm -f "$CLAUDE/CLAUDE.md.forge-tmp"
    echo "restored: $CLAUDE/AGENTS.md"
    echo "Settings were left as they are. Take the hooks that name ~/agent-forge out of $CLAUDE/settings.json by hand before the next session starts. Otherwise that start links everything again."
  fi
  if (( ! dry )); then
    for l in "$CLAUDE"/hooks/*; do
      if [[ -L $l && $(readlink "$l") == "$FORGE"/* ]]; then problem "still a link: $l"; fi
    done
    # Without the checkout there is no settings.sh to switch off a wrapper that stops every command, or a refs-guard that stops
    # every commit and fetch. A git that is too old for that hook (status 3) is stopped by nothing. Any other status but 0 and 1
    # counts, because settings.sh couldn't tell then.
    told=''
    for about in wrapper hook; do
      rc=0; out=$("$FORGE/scripts/settings.sh" "$about" 2>&1) || rc=$?
      if (( rc > 1 )) && [[ $out != "$told" && $rc:$out != '3:refs-guard is off'* ]]; then problem "$out"; told=$out; fi
    done
  fi
  (( problems == 0 )) || { echo "link.sh: not done. Keep $FORGE for now, because without it commands of a session could go on failing. Repair what the lines above name, then run $FORGE/scripts/link.sh --unlink again." >&2; exit 1; }
  exit 0
fi

# A skill or file removed from agent-forge leaves a link behind, and git can leave the skill's folder without its SKILL.md.
for l in "$CLAUDE"/skills/* "$CLAUDE/RTK.md"; do
  [[ -L $l && ! -e $l/SKILL.md && $(readlink "$l") == "$FORGE"/* ]] || continue
  if [[ $action == check ]]; then problem "dangling: $l"
  elif (( dry )); then echo "would remove dangling link: $l"
  else rm "$l"; echo "removed dangling link: $l"; fi
done

for rel in $retired; do
  [[ -e $CLAUDE/$rel && ! -L $CLAUDE/$rel ]] || continue
  if [[ $action == check ]]; then problem "retired file still present: $CLAUDE/$rel"
  elif (( dry )); then echo "would move aside: $CLAUDE/$rel"
  else move_aside "$rel"; fi
done

if [[ $action == check ]]; then
  (( problems + held == 0 )) || exit 1
  exit 0
fi
(( problems == 0 )) || exit 1

if (( dry )); then
  "$FORGE/scripts/settings.sh" status
else
  "$FORGE/scripts/settings.sh" push || held=1
fi
(( held == 0 )) || exit 1

#!/usr/bin/env bash
# Tests for review/settings-guard and for how scripts/ keeps ~/.claude: settings.sh, link.sh, sync.sh, doctor.sh and backup.sh.
# Each test has a home folder of its own below a temporary folder, and a checkout beside it. The scripts write to the home
# folder, and one mistake here would write to the real one. So on a Mac that isn't GitHub's, the runner starts itself again in a
# container that has only this checkout, read-only, and no network. That needs Docker.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
root=$(cd "$here/../.." && pwd -P)
if [[ $OSTYPE == darwin* && -z ${GITHUB_ACTIONS:-} ]]; then
  image=$("$root/.github/verifier/verify-run" image 2>/dev/null) || { echo "${0##*/}: the image can't be built. Is Docker running?" >&2; exit 2; }
  exec docker run --rm --network none --volume "$root:/repo:ro" --entrypoint /bin/bash "$image" /repo/review/tests/run-settings.sh </dev/null
fi
guard=$root/review/settings-guard
tmp=$(mktemp -d); tmp=$(cd "$tmp" && pwd -P)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT
export HOME=$tmp/none GIT_CONFIG_NOSYSTEM=1
unset FORGE_DIR CLAUDE_DIR

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
# is <name> <want> <got>: two whole strings.
is() { n=$((n + 1)); [[ $3 == "$2" ]] || bad "$1: want $2, got ${3:0:400}"; }
has() { n=$((n + 1)); [[ $3 == *"$2"* ]] || bad "$1: no \"$2\" in ${3:0:400}"; }

# A stand-in for the Mac's program that shows a notification.
mkdir "$tmp/bin"
printf '#!/bin/bash\nprintf "%%s\\n" "${@: -1}" >>"$HOME/notified"\n' >"$tmp/bin/osascript"; chmod 755 "$tmp/bin/osascript"
PATH=$tmp/bin:$PATH

# world <name>: a home folder with settings that hold keys of other programs, and a clean checkout on dev beside it. Sets c, live
# and forge.
world() {
  c=$tmp/$1 live=$tmp/$1/home/.claude/settings.json forge=$tmp/$1/forge
  mkdir -p "$c/home/.claude" "$forge"
  jq -n '{theme: "light", voice: true, env: {OTHER: "/x"}, hooks: {Stop: [{hooks: [{type: "command", command: "/x/.orca/agent-hooks/stop"}]}]}}' >"$live"
  (cd "$root" && tar -cf - scripts settings global skills vendor/skills review/*-guard* review/agent-* review/templates) | tar -xf - -C "$forge"
  # On a Mac the wrapper protects the home folder that the system names, and here that has to be the made-up one.
  sed "s|^home=.*|home='$c/home'|" "$root/review/home-guard" >"$forge/review/home-guard"
  # The wrapper is switched on here, also when the repo has it switched off. The hook in git is off, because the image of this
  # runner has an older git. run-refs-guard.sh tests its installation.
  jq '.env = {CLAUDE_CODE_SHELL_PREFIX: "$HOME/.claude/hooks/home-guard"}' "$root/settings/claude.json" >"$forge/settings/claude.json"
  git -C "$forge" init -q -b dev
  git -C "$forge" add -A
  git -C "$forge" -c user.name=t -c user.email=t@example.com commit -qm 1
}
# commit_here <message>: commits what changed in the checkout.
commit_here() { git -C "$forge" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -am "$1"; }
# go <script> <argument>...: runs a script of the checkout in that home folder. Sets rc and out.
go() { local s=$1; shift; rc=0; out=$(HOME=$c/home "$forge/$s" "$@" 2>&1 </dev/null) || rc=$?; }
# start: a session start as Claude Code reads it. After status 2 the owner sees stderr and nothing else, after status 0 the field
# systemMessage. Claude gets additionalContext. Sets rc, and out to what the owner sees. Claude has to get the same.
start() {
  local claude; rc=0
  HOME=$c/home "$forge/scripts/sync.sh" >"$c/stdout" 2>"$c/stderr" </dev/null || rc=$?
  out=$(jq -r '.systemMessage // empty' "$c/stdout" 2>&1) || :
  if [[ $rc != 0 ]]; then is "a start with status $rc says it once" "" "$out"; out=$(cat "$c/stderr"); fi
  claude=$(jq -r '.hookSpecificOutput | select(.hookEventName == "SessionStart").additionalContext' "$c/stdout" 2>&1) || :
  is "Claude hears of a start when the owner does" "${out:+yes}" "${claude:+yes}"; has "Claude gets what the owner sees" "$claude" "$out"
  if [[ -z $out ]]; then is "a start with nothing to say prints nothing" "" "$(cat "$c/stdout")"; fi
}
live_is() { is "$1" "$2" "$(jq -c "$3" "$live")"; }

# --- link.sh puts copies of the guard, the wrapper and its profile into hooks/.
world copies
hooks=$c/home/.claude/hooks displaced=$c/home/.claude/.forge-displaced
# whole <name>: hooks/ has the files of the checkout, as files of its own, and nothing else.
whole() {
  is "$1: hooks/ has the three files" "git-guard.sh home-guard home-guard.sb " "$(ls -A "$hooks" | tr '\n' ' ')"
  is "$1: they are copies" "" "$(find "$hooks" -type l; for f in git-guard.sh home-guard home-guard.sb; do diff "$forge/review/$f" "$hooks/$f"; done)"
  is "$1: the wrapper runs" ran "$("$hooks/home-guard" 'printf ran')"
  is "$1: nothing was moved aside" "" "$(ls "$displaced" 2>/dev/null)"
}
go scripts/link.sh --dry-run; is "a dry run: status" 0 "$rc"; has "a dry run names a copy" "would copy: $forge/review/git-guard.sh" "$out"; is "a dry run makes none" "" "$(ls "$hooks" 2>/dev/null)"
go scripts/link.sh; is "link.sh" 0 "$rc"; whole "a first run"
is "CLAUDE.md is a link" "$forge/global/CLAUDE.md" "$(readlink "$c/home/.claude/CLAUDE.md")"
go scripts/link.sh --check; is "--check after it" "0 " "$rc $out"
for damage in 'echo x >>"$hooks/git-guard.sh"' ': >"$hooks/home-guard"' 'rm "$hooks/home-guard.sb"' 'chmod 644 "$hooks/git-guard.sh"' \
              'ln -sf "$forge/review/git-guard.sh" "$hooks/git-guard.sh"' 'ln -sf "$forge/review/home-guard" "$hooks/home-guard"'; do
  eval "$damage"; name=$(sed 's/.*hooks.\([a-z.-]*\)"$/\1/' <<<"$damage")
  go scripts/link.sh --check; is "$damage: --check" 1 "$rc"; has "$damage: --check names it" "$hooks/$name" "$out"
  go scripts/doctor.sh; has "$damage: doctor.sh names it" "$hooks/$name" "$out"
  go scripts/link.sh; is "$damage: link.sh" 0 "$rc"; whole "$damage"
done

# An interrupted run leaves the folder with the new files. The next one that copies something removes it, but no fresh one, because
# another session can be copying, and nothing that mktemp didn't make.
mkdir "$hooks"/.new.{before,fresh1,ideas}; : >"$hooks/.new.before/home-guard"; : >"$hooks/.new.a-file"
perl -e 'utime(time - 900, time - 900, @ARGV) == 3 or die' "$hooks"/.new.{before,ideas,a-file}
rm "$hooks/git-guard.sh"; go scripts/link.sh; is "after an interrupted run" "0 .new.a-file .new.fresh1 .new.ideas git-guard.sh home-guard home-guard.sb " "$rc $(ls -A "$hooks" | tr '\n' ' ')"
rm -r "${hooks:?}"/.new.*

# What happens to the checkout stays there.
for damage in ': >"$forge/review/git-guard.sh"' 'rm "$forge/review/git-guard.sh"'; do
  cp -p "$forge/review/git-guard.sh" "$c/git-guard.sh"; eval "$damage"
  go scripts/link.sh; is "$damage: link.sh" 1 "$rc"; has "$damage: link.sh names it" "review/git-guard.sh" "$out"
  is "$damage: the guard in hooks/ stays" "" "$(diff "$c/git-guard.sh" "$hooks/git-guard.sh")"
  cp -p "$c/git-guard.sh" "$forge/review/git-guard.sh"
done
# home-guard and its profile are one pair: when one of them has uncommitted changes, the other one stays as well.
cp -p "$forge/review/home-guard.sb" "$c/sb"; cp -p "$forge/review/home-guard" "$c/wrapper"
echo '; new' >>"$forge/review/home-guard.sb"; git -C "$forge" -c user.name=t -c user.email=t@example.com commit -qam 'new profile'; echo '# new' >>"$forge/review/home-guard"
go scripts/link.sh; is "half a pair: link.sh" 1 "$rc"; has "half a pair: the message" "uncommitted changes: $forge/review/home-guard" "$out"
is "half a pair: both stay" "" "$(diff "$c/sb" "$hooks/home-guard.sb"; diff "$c/wrapper" "$hooks/home-guard")"
cp -p "$c/sb" "$forge/review/home-guard.sb"; cp -p "$c/wrapper" "$forge/review/home-guard"; git -C "$forge" -c user.name=t -c user.email=t@example.com commit -qam 'old profile'
# A full disk: cp writes a part of the file, and once it doesn't even say so.
mkdir "$c/bin"; echo x >>"$forge/review/git-guard.sh"; git -C "$forge" -c user.name=t -c user.email=t@example.com commit -qam 2
for status in 1 0; do
  printf '#!/bin/bash\nhead -c 100 "${@: -2:1}" >"${@: -1}"; exit %s\n' "$status" >"$c/bin/cp"; chmod 755 "$c/bin/cp"
  PATH=$c/bin:$PATH go scripts/link.sh; is "half a copy, status $status of cp: link.sh" 1 "$rc"; has "half a copy, status $status of cp: the message" "could not be copied: $hooks/git-guard.sh" "$out"
  is "half a copy, status $status of cp: the old guard stays" "" "$(diff "$c/git-guard.sh" "$hooks/git-guard.sh")"
done
go scripts/link.sh; whole "after the full disk"
# git can't tell whether a file has uncommitted changes, so none is copied.
rm "$c/bin/cp"; printf '#!/bin/bash\n[[ $1 != diff ]] || exit 128\nexec %q "$@"\n' "$(command -v git)" >"$c/bin/git"; chmod 755 "$c/bin/git"
cp -p "$hooks/git-guard.sh" "$c/git-guard.sh"; echo y >>"$forge/review/git-guard.sh"
PATH=$c/bin:$PATH go scripts/link.sh; is "git diff fails: link.sh" 1 "$rc"; has "git diff fails: the message" "not copied, because git can't tell whether it has uncommitted changes: $forge/review/git-guard.sh" "$out"
is "git diff fails: the guard in hooks/ stays" "" "$(diff "$c/git-guard.sh" "$hooks/git-guard.sh")"
# The steps in README.md. Afterwards the settings start nothing that is gone.
jq '.hooks |= map_values(map(select(tostring | contains("~/agent-forge/") | not)))' "$live" >"$c/x"; cp "$c/x" "$live"
go scripts/settings.sh unwrap; is "README's steps: unwrap" 0 "$rc"
# A link that can't be replaced leads into the checkout, and without that the guard would be gone.
ln -sf "$forge/review/git-guard.sh" "$hooks/git-guard.sh"
go scripts/link.sh --unlink; is "a guard that stays a link: --unlink" 1 "$rc"; has "a guard that stays a link: what to do" "Keep $forge" "$out"
git -C "$forge" checkout -q review/git-guard.sh
go scripts/link.sh --unlink; is "--unlink" 0 "$rc"; has "--unlink says what is left to do" "Take the hooks that name ~/agent-forge out of $live by hand before the next session starts" "$out"; mv "$forge" "$c/gone"
is "without agent-forge the wrapper still runs" ran "$("$hooks/home-guard" 'printf ran')"
is "without agent-forge no link is left" "" "$(find "$c/home/.claude" -type l)"
files=$(jq -r '.env.CLAUDE_CODE_SHELL_PREFIX // empty, .statusLine.command, .hooks[][].hooks[].command' "$live" | grep -oE '(~|[$]HOME|/)[^ "]*/\.claude/[^ "]*' | sed "s|^~|$c/home|; s|^[$]HOME|$c/home|")
has "without agent-forge the settings still start the guard" "$hooks/git-guard.sh" "$files"; is "without agent-forge the settings start nothing that is gone" "" "$(while read -r f; do [[ -e $f ]] || echo "$f"; done <<<"$files")"

# --- settings.sh names the wrapper by its real path.
world link
go scripts/link.sh
live_is "the prefix is the real path" "\"$c/home/.claude/hooks/home-guard\"" .env.CLAUDE_CODE_SHELL_PREFIX
live_is "another program's variable and hook stay" '["/x","/x/.orca/agent-hooks/stop",true]' '[.env.OTHER, .hooks.Stop[0].hooks[0].command, .voice]'
go scripts/settings.sh status; is "status after a push" in-sync "$out"
cp "$forge/settings/claude.json" "$c/before"
go scripts/settings.sh pull; is "pull gives back the same file" "" "$(diff "$c/before" "$forge/settings/claude.json")"

# --- The prefix changes outside agent-forge, and it goes when settings/claude.json no longer has it.
jq '.env.CLAUDE_CODE_SHELL_PREFIX = "/y"' "$live" >"$c/x"; cp "$c/x" "$live"
go scripts/settings.sh status; is "another prefix is drift" "drift: env" "$out"
go scripts/settings.sh push; is "push stops on drift" 1 "$rc"
go scripts/settings.sh push --force; live_is "push --force puts it back" "\"$c/home/.claude/hooks/home-guard\"" .env.CLAUDE_CODE_SHELL_PREFIX
jq 'del(.env)' "$c/before" >"$forge/settings/claude.json"
go scripts/settings.sh push; live_is "the prefix is gone and the other variable stays" '{"OTHER":"/x"}' .env
cp "$c/before" "$forge/settings/claude.json"; jq 'del(.env)' "$live" >"$c/x"; cp "$c/x" "$live"
go scripts/settings.sh push; jq 'del(.env)' "$c/before" >"$forge/settings/claude.json"
go scripts/settings.sh push; live_is "no empty env is left" false 'has("env")'

# diff shows no difference that isn't one, and says so when it can't tell.
jq '.theme = "mine"' "$live" >"$c/x"; cp "$c/x" "$live"
go scripts/settings.sh diff; has "diff shows the key" '-  "theme": "mine"' "$out"
mkdir "$c/bin"; printf '#!/bin/bash\n[[ $1 != -S ]] || { echo "jq: broken" >&2; exit 5; }\nexec %q "$@"\n' "$(command -v jq)" >"$c/bin/jq"; chmod 755 "$c/bin/jq"
PATH=$c/bin:$PATH go scripts/settings.sh diff; is "diff, and jq fails: status" 5 "$rc"; is "diff, and jq fails: the last line" "jq: broken" "$(tail -n 1 <<<"$out")"
rm "$c/bin/jq"; printf '#!/bin/bash\necho "diff: broken" >&2; exit 2\n' >"$c/bin/diff"; chmod 755 "$c/bin/diff"
PATH=$c/bin:$PATH go scripts/settings.sh diff; is "diff, and the program diff fails" 1 "$rc"

# A live file that can't be read key by key isn't pulled.
jq '.hooks.Stop[0].hooks += [{type: "command", command: "~/agent-forge/x"}]' "$live" >"$c/x"; cp "$c/x" "$live"; cp "$forge/settings/claude.json" "$c/before"
go scripts/settings.sh pull; is "a pull that fails: status" 1 "$rc"; has "a pull that fails: the message" "nothing was pulled" "$out"
is "a pull that fails: the file stays, and nothing beside it" "claude.json statusline-command.sh " "$(diff "$c/before" "$forge/settings/claude.json"; ls "$forge/settings" | tr '\n' ' ')"

# --- Each key counts by itself. It was changed outside agent-forge when it has neither the value of the last push nor
# agent-forge's.
world keys
go scripts/link.sh
base=$c/home/.claude/.forge-settings-base.json; cp "$live" "$c/live"; cp "$base" "$c/base"; cp "$forge/settings/claude.json" "$c/mine"
# state <live> <base> <agent-forge>: what jq does to each of the three files. A base "gone" is no file.
state() {
  jq "$1" "$c/live" >"$live"; jq "$3" "$c/mine" >"$forge/settings/claude.json"
  if [[ $2 == gone ]]; then rm -f "$base"; else jq "$2" "$c/base" >"$base"; fi
}
seen() { (cd "$c/home/.claude" && find . -type f -exec cksum {} + | LC_ALL=C sort -k3); }
while IFS=';' read -r want now last mine; do
  name="live '$now', base '$last', agent-forge '$mine'"
  state "$now" "$last" "$mine"; before=$(seen)
  go scripts/settings.sh status; is "$name: status" "$want" "$out"
  go scripts/settings.sh diff
  if [[ $want == drift:* ]]; then has "$name: diff" "changed outside agent-forge: ${want#drift: }" "$out"; else is "$name: diff names no key" "" "$(grep 'changed outside' <<<"$out")"; fi
  go scripts/settings.sh push
  if [[ $want == drift:* ]]; then
    is "$name: push" 1 "$rc"; has "$name: push names the keys" "was changed outside agent-forge: ${want#drift: }. Run" "$out"
    is "$name: push writes nothing" "$before" "$(seen)"
  else
    is "$name: push" 0 "$rc"; go scripts/settings.sh status; is "$name: status after it" in-sync "$out"
    is "$name: the base after it" "" "$(diff <(jq -S . "$forge/settings/claude.json") "$base")"
    is "$name: the variable after it" "$(jq -r '.env.CLAUDE_CODE_SHELL_PREFIX // empty' "$forge/settings/claude.json" | sed "s|^[$]HOME|$c/home|")" "$(jq -r '.env.CLAUDE_CODE_SHELL_PREFIX // empty' "$live")"
    live_is "$name: another program's keys stay" '["/x",true,1]' '[.env.OTHER, .voice, (.hooks.Stop | length)]'
    is "$name: no other file is left" "" "$(find "$c/home/.claude" -maxdepth 1 -name '.settings.*')"
  fi
done <<'EOF'
in-sync;.;.;.
unpushed;.;.enabledPlugins = {};.
unpushed;.;.enabledPlugins = {} | del(.env, .hooks.ConfigChange);.
unpushed;.theme = "new" | del(.env.CLAUDE_CODE_SHELL_PREFIX, .hooks.ConfigChange);.theme = "old" | del(.env, .hooks.ConfigChange);.theme = "new"
unpushed;.;.;del(.theme) | .model = "x"
unpushed;del(.theme);.;del(.theme)
unpushed;del(.env.CLAUDE_CODE_SHELL_PREFIX);.;.
unpushed;del(.env.CLAUDE_CODE_SHELL_PREFIX);gone;.
unpushed;.;.;del(.env)
unpushed;.env.CLAUDE_CODE_SHELL_PREFIX = "$HOME/.claude/hooks/home-guard";.;.
drift: theme;del(.env.CLAUDE_CODE_SHELL_PREFIX) | .theme = "mine";.;.
drift: theme;.theme = "mine";.;.
drift: theme;.theme = "mine";.theme = "old";.theme = "new"
drift: theme;.theme = "mine";.enabledPlugins = {};.model = "x"
drift: theme;del(.theme);.;.theme = "new"
drift: model, theme;.theme = "mine" | .model = "mine";.;.
drift: hooks;.hooks.PreToolUse[0].matcher = "Edit";.;.
drift: env;.env.CLAUDE_CODE_SHELL_PREFIX = "/y";.;.
unpushed;.;gone;.
unpushed;del(.theme);gone;.
drift: theme;.theme = "mine";gone;.
drift: hooks, permissions;.;gone;.permissions.deny += ["Read(new)"] | del(.hooks.ConfigChange)
drift: hooks;.hooks = {SessionStart: .hooks.SessionStart};gone;.
EOF
for text in '' '{"theme' '[]' 'null'; do
  state '.theme = "mine"' . .; echo "$text" >"$base"
  go scripts/settings.sh status; is "a changed key and the base '$text'" "drift: theme" "$out"
done
# A new machine: no base, and the live file has no hook of agent-forge.
state '{theme: "mine", voice, hooks: {Stop: .hooks.Stop}}' gone .
go scripts/settings.sh status; is "a new machine" unpushed "$out"
go scripts/link.sh; is "a new machine: link.sh" 0 "$rc"; live_is "a new machine: agent-forge's value" "$(jq .theme "$forge/settings/claude.json")" .theme
is "a new machine: the file before it" '"mine"' "$(jq .theme "$c/home/.claude/.forge-settings-prev.json")"
# pull doesn't take the variable out of the repo without a word.
state 'del(.env.CLAUDE_CODE_SHELL_PREFIX)' . .
go scripts/settings.sh pull; has "a pull without the variable says so" "the live file doesn't name home-guard, so it is out of $forge/settings/claude.json too" "$out"
go scripts/settings.sh pull; is "the next pull has nothing to say" "0 pulled into $forge/settings/claude.json" "$rc $out"

# --- What push refuses. On a Mac a wrapper that protects nothing is refused for that. So these here turn the answer open into
# shut, and each has only its own fault on every system.
world push
cp "$live" "$c/before"
mkdir "$c/home/.claude/hooks"; prefix=$c/home/.claude/hooks/home-guard
while IFS='|' read -r why text; do
  printf "$text" >"$prefix"; chmod 755 "$prefix"
  cp "$c/before" "$live"; rm -f "$c/home/.claude/.forge-settings-base.json"; go scripts/settings.sh push
  is "the wrapper '$text': status" 1 "$rc"; has "the wrapper '$text': message" "run without protection, because $prefix doesn't work: $why" "$out"
  live_is "the wrapper '$text': all but the variable is live" "[$(jq .theme "$forge/settings/claude.json"),true,{\"OTHER\":\"/x\"}]" '[.theme, (.hooks | has("PreToolUse")), .env]'
done <<'EOF'
a command that it starts does nothing|
a command that it starts does nothing|#!/bin/bash\n
it ends with status 1 for a command whose own status is 2|#!/bin/bash\nexit 1\n
it ends with status 0 for a command whose own status is 2|#!/bin/bash\nbash -c "${1//open/shut}"\nexit 0\n
it ends with status 1 for a command whose own status is 2|#!/bin/bash\nbash -c "${1//open/shut}"\nexit 1\n
it ends with status 2 for a command whose own status is 0|#!/bin/bash\nbash -c "${1//open/shut}"\nexit 2\n
it ends with status 1 for a command whose own status is 0|#!/bin/bash\nbash -c "${1//open/shut}"; rc=$?\n(( rc )) && exit $rc\n
it ends with status 2 for a command whose own status is 3|#!/bin/bash\nbash -c "${1//open/shut}" || exit 2\n
it ends with status 143 for a command whose own status is 2|#!/bin/bash\nbash -c "${1//open/shut}"\nkill $$\n
a command that it starts doesn't get its stdin|#!/bin/bash\nbash -c "${1//open/shut}" </dev/null\n
it doesn't end within 5 seconds|#!/bin/bash\nbash -c "${1//open/shut}"\nsleep 7\n
it doesn't end within 5 seconds|#!/bin/bash\nbash -c "${1//open/shut}"\nsleep 7 &\n
broken|#!/bin/bash\necho broken >&2; exit 1\n
EOF
go scripts/settings.sh try "$prefix"; is "try with the last of these" "1 broken" "$rc $out"
printf '#!/bin/bash\nbash -c "$1"\n' >"$prefix"; go scripts/settings.sh push
live_is "a wrapper that lets a command write: only a Mac has another" "$([[ $OSTYPE == darwin* ]] && echo null || echo "\"$prefix\"")" .env.CLAUDE_CODE_SHELL_PREFIX
cp "$c/before" "$live"; rm -f "$prefix" "$c/home/.claude/.forge-settings-base.json"
# A key that settings.sh doesn't know would be left out without a word, and each start would try again.
cp "$forge/settings/claude.json" "$c/mine"
for key in env.NEW new; do
  jq ".$key = \"x\"" "$c/mine" >"$forge/settings/claude.json"
  go scripts/settings.sh push; is "a key that settings.sh doesn't know: status" 1 "$rc"; has "a key that settings.sh doesn't know: message" "keys that settings.sh doesn't know: $key. " "$out"
done
is "a key that settings.sh doesn't know: the live file stays" "" "$(diff "$c/before" "$live")"
cp "$c/mine" "$forge/settings/claude.json"; chmod 444 "$live"
for s in push unwrap; do
  go scripts/settings.sh $s; is "a file that can't be written: status of $s" 1 "$rc"; has "a file that can't be written: message of $s" "chflags nouchg $live && chmod u+w $live undoes that" "$out"
  chmod 555 "$c/home/.claude/hooks"
  go scripts/settings.sh $s; has "as in a session: message of $s" "in your own terminal: $forge/scripts/settings.sh $s" "$out"
  chmod 755 "$c/home/.claude/hooks"
done
is "a file that can't be written stays" "" "$(diff "$c/before" "$live")"

# --- A second variable needs its name in ours and nothing else.
world second
sed "s|^ours='\[|&\"SECOND\", |" "$forge/scripts/settings.sh" >"$c/x"; cat "$c/x" >"$forge/scripts/settings.sh"
jq '.env.SECOND = "$HOME/.claude/second"' "$forge/settings/claude.json" >"$c/x"; cp "$c/x" "$forge/settings/claude.json"
git -C "$forge" -c user.name=t -c user.email=t@example.com commit -qam 'a second variable'
go scripts/link.sh; is "a second variable: link.sh" 0 "$rc"
all="{\"CLAUDE_CODE_SHELL_PREFIX\":\"$c/home/.claude/hooks/home-guard\",\"OTHER\":\"/x\",\"SECOND\":\"$c/home/.claude/second\"}"
is "a second variable: the settings" "$all" "$(jq -cS .env "$live")"; go scripts/settings.sh status; is "a second variable: status" in-sync "$out"
go scripts/settings.sh unwrap; go scripts/settings.sh status; is "a second variable: status after unwrap" unpushed "$out"
go scripts/settings.sh push; is "a second variable: the push after unwrap" "$all" "$(jq -cS .env "$live")"
for change in '.env.SECOND = "/y"' '.env.SECOND = "/y" | del(.env.CLAUDE_CODE_SHELL_PREFIX)'; do
  cp "$live" "$c/live"; jq "$change" "$c/live" >"$live"; go scripts/settings.sh status; is "a second variable: status after $change" "drift: env" "$out"; cp "$c/live" "$live"
done

# --- When the wrapper stops working, the messages lead to a session whose commands run. The checkout has a wrapper that starts a
# stand-in for sandbox-exec on every system. While the file refuse is there, it refuses everything, as after an update of macOS.
world stuck
printf '#!/bin/bash\nif [[ -e %q ]]; then bash -c "echo \\$\\$ >>%q; exec sleep 60"; fi\nif [[ -e %q ]]; then echo "sandbox-exec: sandbox_apply: Operation not permitted" >&2; exit 71; fi\nif [[ -x /usr/bin/sandbox-exec ]]; then exec /usr/bin/sandbox-exec "$@"; fi\nshift 4; exec "$@"\n' "$c/hang" "$c/pids" "$c/refuse" >"$c/sandbox-exec"; chmod 755 "$c/sandbox-exec"
sed "s|-d /System/Library|-d /|; s|/usr/bin/sandbox-exec|$c/sandbox-exec|g" "$forge/review/home-guard" >"$c/x"; cat "$c/x" >"$forge/review/home-guard"
commit_here wrapper
mkdir "$c/home/Backups"; : >"$c/home/Backups/claude-1.tar.gz"
base=$c/home/.claude/.forge-settings-base.json prefix=$c/home/.claude/hooks/home-guard
go scripts/link.sh; is "link.sh with the stand-in" 0 "$rc"
# command_in_session <command>: runs it as a new session does, through the prefix in the settings if there is one.
command_in_session() { local p; p=$(jq -r '.env.CLAUDE_CODE_SHELL_PREFIX // empty' "$live"); rc=0; out=$(${p:-bash -c} "$1" 2>&1 </dev/null) || rc=$?; }
command_in_session 'printf ran'; is "a command of a session" "0 ran" "$rc $out"
: >"$c/refuse"; cp "$live" "$c/live"; cp "$base" "$c/base"
command_in_session 'printf ran'; is "sandbox-exec refuses: a command" "71 sandbox-exec: sandbox_apply: Operation not permitted" "$rc $out"
start; is "sandbox-exec refuses: the start" 2 "$rc"
has "sandbox-exec refuses: the start says so" "every command of a session runs through $prefix, and it doesn't work: sandbox-exec: sandbox_apply: Operation not permitted" "$out"
# The two commands in that message, one after the other.
steps=$(grep -oE "$forge/scripts/[a-z]+\.sh( unwrap)?" <<<"$out")
is "sandbox-exec refuses: the commands to run" "$forge/scripts/link.sh $forge/scripts/settings.sh unwrap " "$(tr '\n' ' ' <<<"$steps")"
go scripts/link.sh; command_in_session 'printf ran'; is "sandbox-exec refuses: link.sh doesn't help" 71 "$rc"
go scripts/settings.sh unwrap; is "unwrap" 0 "$rc"; has "unwrap says what follows" "Restart the open sessions" "$out"
has "unwrap says what settings-guard will do" "They will now say that the guard is gone. That is this change, so leave the file as it is" "$out"
command_in_session 'printf ran'; is "after unwrap a command runs" "0 ran" "$rc $out"
is "unwrap changes nothing else" "" "$(exec 2>&1; diff <(jq -S 'del(.env.CLAUDE_CODE_SHELL_PREFIX)' "$c/live") <(jq -S . "$live"); diff "$c/base" "$base"; find "$c/home/.claude" -name '.settings.*')"
start; command_in_session 'printf ran'; is "the next start leaves it off" "0 ran" "$rc $out"
go review/settings-guard "$live"; is "after that start settings-guard has nothing to say" "0 " "$rc $out"
go scripts/doctor.sh; has "the next start says that protection is off" "the commands of a session run without protection, because $prefix doesn't work: sandbox-exec: sandbox_apply: Operation not permitted. A session start brings it back once it works." "$out"
# A new version can't be put in place either, and the settings stay as they are.
echo '# new' >>"$forge/review/home-guard"; commit_here 'a new wrapper'; cp "$prefix" "$c/old"
start; has "a new wrapper that sandbox-exec refuses" "not everything in the checkout is live: not copied, because the new home-guard doesn't work: sandbox-exec: sandbox_apply: Operation not permitted" "$out"
is "a new wrapper that sandbox-exec refuses isn't copied" "" "$(diff "$c/old" "$prefix")"
rm "$c/refuse"
start; is "it works again: the start" "0 agent-forge: ~/.claude was behind the checkout. It is up to date from this session." "$rc $out"
live_is "it works again: the variable is back" "\"$prefix\"" .env.CLAUDE_CODE_SHELL_PREFIX; command_in_session 'printf ran'; is "it works again: a command" "0 ran" "$rc $out"
is "it works again: the new wrapper" "" "$(diff "$forge/review/home-guard" "$prefix")"
start; is "it works again: the next start" "0 " "$rc $out"
# A wrapper that hangs, the live one and a new version, is ended with all that it started.
: >"$c/hang"; echo '# hangs' >>"$forge/review/home-guard"; commit_here 'a wrapper that hangs'; cp "$prefix" "$c/old"; seconds=$SECONDS
start; has "a new wrapper that hangs" "not copied, because the new home-guard doesn't work: it doesn't end within 5 seconds" "$out"
has "the live wrapper hangs" "every command of a session runs through $prefix, and it doesn't work: it doesn't end within 5 seconds" "$out"
limit=$(jq '.hooks.SessionStart[].hooks[] | select(tostring | contains("sync.sh")).timeout' "$root/settings/claude.json")
is "a wrapper that hangs: the start ends in time, also after 5 seconds without an answer from GitHub" 1 "$(( SECONDS - seconds + 5 < limit ))"
is "a wrapper that hangs: the old one stays, and nothing beside it" "git-guard.sh home-guard home-guard.sb " "$(diff "$c/old" "$prefix"; ls -A "$c/home/.claude/hooks" | tr '\n' ' ')"
is "a wrapper that hangs: it was tried three times, and no process is left" 3 "$(while read -r pid; do kill -0 "$pid" 2>/dev/null || echo gone; done <"$c/pids" | wc -l | tr -d ' ')"
rm "$c/hang"; start; is "it answers again: the start" "0 agent-forge: ~/.claude was behind the checkout. It is up to date from this session." "$rc $out"
# A push while the live file names a wrapper that doesn't work, with something to push and without.
: >"$c/refuse"
for push in "pushed (previous file kept at $c/home/.claude/.forge-settings-prev.json)" ''; do
  if [[ -n $push ]]; then jq '.theme = "new"' "$forge/settings/claude.json" >"$c/x"; cp "$c/x" "$forge/settings/claude.json"; fi
  go scripts/settings.sh push; is "a push then: ${push:-nothing}" 1 "$rc"; is "a push then: ${push:-nothing}: the first line" "settings: ${push:-every command of a session runs through $prefix}" "$(head -n 1 <<<"$out" | sed 's/, and it .*//')"
  has "a push then: ${push:-nothing}: the way out" "$forge/scripts/settings.sh unwrap switches it off until it works again" "$out"; live_is "a push then: ${push:-nothing}: the rest is live" "[\"new\",\"$prefix\"]" '[.theme, .env.CLAUDE_CODE_SHELL_PREFIX]'
done
git -C "$forge" checkout -q settings/claude.json; rm "$c/refuse"
# A macOS without sandbox-exec: the wrapper itself says it.
mv "$c/sandbox-exec" "$c/gone"
command_in_session 'printf ran'; is "no sandbox-exec: a command" 1 "$rc"; has "no sandbox-exec: the message" "scripts/settings.sh unwrap switches home-guard off until it works again" "$out"
mv "$c/gone" "$c/sandbox-exec"
# A profile that is cut off comes with an update.
cp "$prefix.sb" "$c/old"; head -n 5 "$forge/review/home-guard.sb" >"$c/x"; cat "$c/x" >"$forge/review/home-guard.sb"; echo '# newer' >>"$forge/review/home-guard"; commit_here 'half a profile'
start; has "half a profile" "the new home-guard doesn't work: home-guard: " "$out"
is "half a profile: both files stay" "" "$(diff "$c/old" "$prefix.sb"; git -C "$forge" show HEAD^:review/home-guard | diff - "$prefix")"
is "half a profile: nothing is left beside them" "git-guard.sh home-guard home-guard.sb " "$(ls -A "$c/home/.claude/hooks" | tr '\n' ' ')"
command_in_session 'printf ran'; is "half a profile: a command" "0 ran" "$rc $out"

# --- A wrapper that doesn't work holds back only itself. Each line is a state before a session start: whether the repo names the
# wrapper, the wrapper in the repo, the one in hooks/ and whether the live file names it. Behind the arrow comes what a start does:
# its status and what it says, whether the live file names the wrapper then, the one in hooks/, and what settings.sh status says.
# Then the status and the words of the start after that, and the status of link.sh --unlink before the first of them.
# The words: U all is up to date, L not all is live, C the new wrapper isn't copied, E every command fails, P no protection.
world table
prefix=$c/home/.claude/hooks/home-guard
mkdir "$c/home/Backups"; : >"$c/home/Backups/claude-1.tar.gz"
go scripts/link.sh; cp -p "$forge/review/home-guard" "$c/good"; cp -a "$c/home" "$c/home.first"; first=$(git -C "$forge" rev-parse HEAD)
words() {
  local text word=''
  for text in "U:It is up to date from this session" "L:not everything in the checkout is live" "C:not copied, because the new home-guard doesn't work: broken" \
              "E:every command of a session runs through $prefix, and it doesn't work" "P:run without protection, because $prefix doesn't work" "N:$live doesn't name"; do
    if [[ $out == *"${text#*:}"* ]]; then word+=${text%%:*}; fi
  done
  if [[ -n $out && -z $word ]]; then word=$out; fi
  echo "${word:--}"
}
# wrapper_is <good|bad>: commits it, so that a copy of it is no change that somebody made in hooks/.
wrapper_is() {
  if [[ $1 == good ]]; then { cat "$c/good"; echo "# $2"; } else printf '#!/bin/bash\necho broken >&2; exit 1 # %s\n' "$2"; fi >"$forge/review/home-guard"
  commit_here "$1 $2"
}
while read -r named new old before arrow want; do
  name="named $named, new $new, old $old, live $before"
  rm -rf "$c/home"; cp -a "$c/home.first" "$c/home"; git -C "$forge" reset -q --hard "$first"
  if [[ $old == gone ]]; then rm "$prefix" "$prefix.sb"; elif [[ $old != same ]]; then wrapper_is "$old" old; cp -p "$forge/review/home-guard" "$prefix"; fi
  wrapper_is "$new" new; if [[ $old == same ]]; then cp -p "$forge/review/home-guard" "$prefix"; fi
  if [[ $before == no ]]; then jq 'del(.env.CLAUDE_CODE_SHELL_PREFIX)' "$live" >"$c/x"; cp "$c/x" "$live"; fi
  jq '.theme = "new" | .permissions.deny += ["Read(new)"]'"$([[ $named == yes ]] || echo ' | del(.env)')" "$forge/settings/claude.json" >"$c/x"; cp "$c/x" "$forge/settings/claude.json"; commit_here settings
  cp -a "$c/home" "$c/home.row"
  go scripts/link.sh --unlink; unlink=$rc; if (( rc )); then has "$name: --unlink says what to do" "Keep $forge for now" "$out"; fi
  rm -rf "$c/home"; mv "$c/home.row" "$c/home"
  start; got="$rc $(words) $(jq -r 'if .env.CLAUDE_CODE_SHELL_PREFIX then "yes" else "no" end' "$live")"
  live_is "$name: the rest is live" '["new",true]' '[.theme, (.permissions.deny | index("Read(new)") != null)]'
  if [[ ! -e $prefix ]]; then got+=" gone"; elif cmp -s "$prefix" "$forge/review/home-guard"; then got+=" new"; else got+=" old"; fi
  go scripts/settings.sh status; got+=" $out"; file=$(ls -i "$live")
  start; is "$name: the next start leaves the live file alone, because each open session would reload it" "$file" "$(ls -i "$live")"
  is "$name" "$(tr -s ' ' <<<"$want")" "$got $rc $(words) $unlink"
done <<'EOF'
yes good good yes  ->  0 U yes new in-sync     0 -    0
yes good good no   ->  0 U yes new in-sync     0 -    0
yes good bad yes   ->  0 U yes new in-sync     0 -    0
yes good bad no    ->  0 U yes new in-sync     0 -    0
yes good gone yes  ->  0 U yes new in-sync     0 -    0
yes good gone no   ->  0 U yes new in-sync     0 -    0
yes good same yes  ->  0 U yes new in-sync     0 -    0
yes good same no   ->  0 U yes new in-sync     0 -    0
yes bad good yes   ->  2 LC yes old in-sync    2 LC   0
yes bad good no    ->  2 LC yes old in-sync    2 LC   0
yes bad bad yes    ->  2 LCE yes old in-sync   2 LCE  1
yes bad bad no     ->  2 LCP no old unpushed   2 LCP  0
yes bad gone yes   ->  2 LCE yes gone in-sync  2 LCE  1
yes bad gone no    ->  2 LCP no gone unpushed  2 LCP  0
yes bad same yes   ->  2 UE yes new in-sync    2 E    1
yes bad same no    ->  2 LP no new unpushed    2 LP   0
no good good yes   ->  0 U no old in-sync      0 -    0
no good good no    ->  0 U no old in-sync      0 -    0
no good bad yes    ->  0 U no old in-sync      0 -    1
no good bad no     ->  0 U no old in-sync      0 -    0
no good gone yes   ->  0 U no gone in-sync     0 -    1
no good gone no    ->  0 U no gone in-sync     0 -    0
no good same yes   ->  0 U no new in-sync      0 -    0
no good same no    ->  0 U no new in-sync      0 -    0
no bad good yes    ->  0 U no old in-sync      0 -    0
no bad good no     ->  0 U no old in-sync      0 -    0
no bad bad yes     ->  0 U no old in-sync      0 -    1
no bad bad no      ->  0 U no old in-sync      0 -    0
no bad gone yes    ->  0 U no gone in-sync     0 -    1
no bad gone no     ->  0 U no gone in-sync     0 -    0
no bad same yes    ->  0 U no new in-sync      0 -    1
no bad same no     ->  0 U no new in-sync      0 -    0
EOF
# A first install with a wrapper that doesn't work still gets the guard and its hook.
rm -rf "$c/home/.claude"; mkdir "$c/home/.claude"; echo '{}' >"$live"; git -C "$forge" reset -q --hard "$first"; wrapper_is bad new
go scripts/link.sh; is "a first install without a wrapper that works: status and words" "1 CP" "$rc $(words)"
live_is "a first install without a wrapper that works: the hook of the guard is live, the variable isn't" '["~/.claude/hooks/git-guard.sh",null]' '[(.hooks.PreToolUse[0].hooks[0].command), .env]'
is "a first install without a wrapper that works: the guard is there" "" "$(diff "$forge/review/git-guard.sh" "$c/home/.claude/hooks/git-guard.sh")"
# The settings name the guard, so they wait for its file. An older one that is there will do.
git -C "$forge" reset -q --hard "$first"; echo x >>"$forge/review/git-guard.sh"
for old in gone there; do
  rm -rf "$c/home/.claude/hooks" "$c/home/.claude/.forge-settings-base.json"; mkdir "$c/home/.claude/hooks"; echo '{}' >"$live"
  if [[ $old == there ]]; then git -C "$forge" show HEAD:review/git-guard.sh >"$c/home/.claude/hooks/git-guard.sh"; chmod 755 "$c/home/.claude/hooks/git-guard.sh"; fi
  go scripts/link.sh; is "a guard that isn't copied, the old one $old: link.sh" 1 "$rc"; has "a guard that isn't copied, the old one $old: why" "uncommitted changes: $forge/review/git-guard.sh" "$out"
  live_is "a guard that isn't copied, the old one $old: whether the settings are live" "$([[ $old == there ]] && echo true || echo false)" 'has("hooks")'
done
rm -rf "$c/home/.claude/hooks"; mkdir "$c/home/.claude/hooks"; go scripts/link.sh; has "the guard is missing: the message" "the guard is missing, so the settings stay as they are: $c/home/.claude/hooks/git-guard.sh" "$out"

# --- settings-guard. Each line: the status, a part of the reason, and what jq does to good settings.
world guard
go scripts/link.sh
good=$c/good; cp "$live" "$good"
changed=$c/home/.claude/settings.json log=$c/home/.claude/settings-guard.log told=$c/home/notified
# hook <JSON>: starts it as the ConfigChange hook does.
hook() { rc=0; HOME=$c/home FORGE_DIR=$forge "$guard" >"$c/out" 2>"$c/err" <<<"$1" || rc=$?; }
event=$(jq -n --arg file "$changed" '{hook_event_name: "ConfigChange", source: "user_settings", file_path: $file}')
judge() { # judge <status> <reason> <name>
  rm -f "$log" "$told"
  hook "$event"; is "$3: the hook's status" "$1" "$rc"
  rc=0; HOME=$c/home FORGE_DIR=$forge "$guard" "$changed" >"$c/out" 2>"$c/err" || rc=$?
  is "$3: the status for a file" "$(( $1 > 0 ))" "$rc"
  if (( $1 )); then
    has "$3: the reason" "$2" "$(cat "$c/err")"
    has "$3: the log" "$2" "$(cat "$log" 2>&1)"
    has "$3: the notification" "$2" "$(cat "$told" 2>&1)"
  else
    is "$3: no word" "" "$(cat "$c/err" "$log" "$told" 2>/dev/null)"
  fi
}
while IFS='|' read -r want reason filter; do
  jq "$filter" "$good" >"$changed"
  judge "$want" "$reason" "$filter"
done <<'EOF'
0||.
0||.theme = "light" | .permissions.deny += ["Read(x)"] | .permissions.allow = []
0||.hooks.PreToolUse += [{matcher: "Edit", hooks: [{type: "command", command: "x"}]}]
0||.env.OTHER = "/y"
2|the hook of git-guard.sh is missing or changed; the hook of settings-guard is missing or changed; the variable CLAUDE_CODE_SHELL_PREFIX is missing or changed; these deny rules are missing: |{}
2|the hook of settings-guard is missing or changed|del(.hooks.ConfigChange)
2|the hook of settings-guard is missing or changed|del(.hooks.ConfigChange[0].hooks[0].onFailure)
2|the variable CLAUDE_CODE_SHELL_PREFIX is missing or changed|del(.env.CLAUDE_CODE_SHELL_PREFIX)
2|the variable CLAUDE_CODE_SHELL_PREFIX is missing or changed|del(.env)
2|the variable CLAUDE_CODE_SHELL_PREFIX is missing or changed|.env.CLAUDE_CODE_SHELL_PREFIX = ""
2|the variable CLAUDE_CODE_SHELL_PREFIX is missing or changed|.env.CLAUDE_CODE_SHELL_PREFIX = "$HOME/.claude/hooks/home-guard"
2|git-guard.sh is missing or changed|.hooks.PostToolUse = .hooks.PreToolUse | del(.hooks.PreToolUse)
2|git-guard.sh is missing or changed|del(.hooks)
2|git-guard.sh is missing or changed|del(.hooks.PreToolUse)
2|git-guard.sh is missing or changed|.hooks.PreToolUse[0].hooks |= map(select(.command != "~/.claude/hooks/git-guard.sh"))
2|git-guard.sh is missing or changed|.hooks.PreToolUse[0].matcher = "Edit"
2|git-guard.sh is missing or changed|del(.hooks.PreToolUse[0].hooks[0].onFailure)
2|Edit(~/agent-forge/review/**)|.permissions.deny -= ["Edit(~/agent-forge/review/**)"]
2|Edit(~/.claude/hooks/**)|.permissions.deny -= ["Edit(~/.claude/hooks/**)"]
2|these deny rules are missing|del(.permissions)
2|it turns all hooks off|.disableAllHooks = true
2|git-guard.sh is missing or changed|.hooks.PreToolUse |= {"0": .[0], "1": .[1]}
2|git-guard.sh is missing or changed|.hooks.PreToolUse[0].hooks |= {"0": .[0], "1": .[1]}
2|the hook of settings-guard is missing or changed|.hooks.ConfigChange |= {"0": .[0]}
2|the hook of settings-guard is missing or changed|.hooks.ConfigChange[0].hooks |= {"0": .[0]}
2|the hook of settings-guard is missing or changed|.hooks.ConfigChange[0].hooks[0].args |= {"0": .[0], "1": .[1]}
2|git-guard.sh is missing or changed|.hooks |= [.]
2|jq can't read it|.permissions.deny |= (to_entries | map({key: (.key | tostring), value}) | from_entries)
2|jq can't read it|.permissions |= [.]
2|jq can't read it|.env |= [.]
2|not one JSON object|[]
2|jq can't read it|.permissions.deny = "x"
EOF
jq 'del(.env)' "$good" >"$changed"; judge 2 "" "no variables"
is "only what is gone is named" "settings-guard: $changed: the variable CLAUDE_CODE_SHELL_PREFIX is missing or changed" "$(cat "$c/err")"
# What Claude Code can't read. jq takes most of these files.
no="perl can't read it as JSON: "
: >"$changed"; judge 2 "$no" "an empty file"
head -c 300 "$good" >"$changed"; judge 2 "$no" "half a file"
rm "$changed"; judge 2 "${no}No such file or directory" "no file"
cat "$good" "$good" >"$changed"; judge 2 "$no" "two objects"
{ printf '\357\273\277'; cat "$good"; } >"$changed"; judge 2 "$no" "a byte order mark"
# Claude Code reads UTF-8. The parser also takes UTF-16 and UTF-32, and without the NUL bytes the rest is good JSON.
for name in UTF-{16,32}{LE,BE}; do
  for mark in '' $'\357\273\277'; do
    { printf %s "$mark"; cat "$good"; } | perl -MEncode=from_to -e 'local $/; $_ = <STDIN>; from_to($_, "UTF-8", shift); print' $name >"$changed"
    judge 2 "${no}it isn't UTF-8 text" "$name${mark:+ with a mark}"
  done
done
{ cat "$good"; printf '\0'; } >"$changed"; judge 2 "${no}it isn't UTF-8 text" "a NUL byte behind the last brace"
for text in null false 0 '""' '"a secret"' '[]'; do echo "$text" >"$changed"; judge 2 "it is not one JSON object" "only $text"; done
# beside <value>: good settings with this value in front.
beside() { { printf "{\"x\": $1,"; tail -c +2 "$good"; } >"$changed"; }
beside '"a\0b"'; judge 2 "${no}it isn't UTF-8 text" "a NUL byte in a string"
# Half of a surrogate pair, and code points above U+10FFFF. Newer versions of the parser take them, and jq reads them as another
# text than Claude Code. The last value has the characters beside them, which are fine.
for text in '\355\240\200' '\355\277\277' '\364\220\200\200' '\365\200\200\200'; do beside "\"$text\""; judge 2 "$no" "the bytes $text"; done
beside '"\355\237\277 \356\200\200 \357\277\277 \364\217\277\277 \177"'; judge 0 "" "characters at the edges of UTF-8"
beside '[1, -0.5e+3, "\\u00e9\\t"]'; judge 0 "" "a good value"
while IFS= read -r text; do beside "$text"; judge 2 "$no" "the value $text"; done <<'EOF'
NaN
nan
-NaN
Infinity
01
-01
1.
.5
+1
"a\tb"
"a\001b"
EOF
beside 'NaN, "y": "a secret"'; judge 2 "$no" "a secret in the file"; is "a secret in the file: the reason doesn't have it" "" "$(grep secret "$c/err" "$log" "$told")"
# Without perl's parser nothing can be checked. The first stand-in prints the file and fails, the last one says nothing.
cp "$good" "$changed"; mkdir -p "$c/bin" "$c/lib/JSON"; echo 'die "no parser\n";' >"$c/lib/JSON/PP.pm"
export PERL5LIB=$c/lib; judge 2 "${no}no parser" "perl has no parser for JSON"; unset PERL5LIB
for text in 'cat "${@: -1}"; exit 1' 'exit 127' :; do
  printf '#!/bin/bash\n%s\n' "$text" >"$c/bin/perl"; chmod 755 "$c/bin/perl"
  path=$PATH PATH=$c/bin:$PATH; judge 2 "" "the perl '$text'"; PATH=$path
done
# A file that is cut off stops the reload too. Only an empty one and the first line alone don't, and sync.sh and doctor.sh ask
# about those.
echo '{}' >"$changed"
for ((i = 2; i < $(wc -l <"$guard"); i++)); do
  head -n "$i" "$guard" >"$c/cut"; chmod 755 "$c/cut"
  guard=$c/cut hook "$event"; is "the first $i lines of settings-guard: the hook's status" 2 "$rc"
  rc=0; HOME=$c/home FORGE_DIR=$forge "$c/cut" "$changed" >"$c/out" 2>&1 || rc=$?; is "the first $i lines of settings-guard: a file is refused" 1 "$(( rc > 0 ))"
done
rm -f "$log"; echo '{}' >"$c/other.json"; cp "$good" "$changed"
hook "$(jq -n --arg file "$c/other.json" '{file_path: $file}')"; is "the file that the hook names is the one it looks at" 2 "$rc"
echo '{}' >"$changed"
hook '{}'; is "without a name it looks at the user's settings" 2 "$rc"
hook 'x'; is "input that isn't JSON" 2 "$rc"
cp "$good" "$changed"; hook '{}'; is "without a name, and the user's settings are good" 0 "$rc"
is "one line in the log for each time" 3 "$(wc -l <"$log" | tr -d ' ')"

# It compares with what was pushed last. The checkout can be ahead of that, and then the untouched file is no false alarm.
base=$c/home/.claude/.forge-settings-base.json; cp "$base" "$c/base"
jq '.permissions.deny += ["Read(new)"]' "$forge/settings/claude.json" >"$c/x"; cp "$c/x" "$forge/settings/claude.json"
judge 0 "" "a checkout with a new deny rule that isn't pushed"
echo '{}' >"$forge/settings/claude.json"; echo '{}' >"$changed"; judge 2 "git-guard.sh is missing or changed" "an emptied settings/claude.json asks for no less"
cp "$c/x" "$forge/settings/claude.json"; cp "$good" "$changed"
rm "$base"; judge 2 "these deny rules are missing: Read(new)" "without a base it compares with the checkout"
for text in '' '{}'; do echo "$text" >"$base"; judge 2 "agent-forge has no guard to compare it with" "the base '$text'"; done
head -c 300 "$c/base" >"$base"; judge 2 "jq can't read it" "half a base"
rm "$base" "$forge/settings/claude.json"; judge 2 "jq can't read it" "neither a base nor the checkout's settings"

# --- sync.sh keeps copies. Its last line comes from doctor.sh, which misses an archive here.
world sync
go scripts/link.sh
copies=$c/home/Backups/claude-settings
kept() { find "$copies" -name 'settings-*[0-9].json' 2>/dev/null | LC_ALL=C sort; }
count() { kept | wc -l | tr -d ' '; }
start; is "the first start keeps a copy" 1 "$(count)"
is "the copy is whole" "" "$(diff "$(kept)" "$live")"
is "only the owner can read it" "-rw-------" "$(ls -l "$(kept)" | cut -c1-10)"
is "nothing else is left beside it" "$(kept)" "$(find "$copies" -type f)"
echo mine >"$copies/settings-2025-good.json"; echo mine >"$copies/settings-before-upgrade.json"; mine=$(cksum "$copies"/settings-2025* "$copies"/settings-b*)
mv "$(kept)" "$copies/settings-20260101-000000.json"   # a copy's name is the second in which it was made
start; is "the same settings give no second copy" 1 "$(count)"
jq '.voice = false' "$live" >"$c/x"; cp "$c/x" "$live"
mkdir "$c/bin"; printf '#!/bin/bash\nhead -c 100 "${@: -2:1}" >"${@: -1}"; exit 1\n' >"$c/bin/cp"; chmod 755 "$c/bin/cp"; before=$(ls -A "$copies")
PATH=$c/bin:$PATH start; has "half a copy is reported" "settings.json could not be copied" "$out"; is "half a copy leaves no file" "$before" "$(ls -A "$copies")"
start; is "changed settings give a second copy" 2 "$(count)"
is "the newest copy is the changed one" "" "$(diff "$(kept | tail -n 1)" "$live")"
mv "$(kept | tail -n 1)" "$copies/settings-20260102-000000.json"
start; is "the newest copy decides, and not the oldest" 2 "$(count)"
for i in {10..32}; do echo "$i" >"$copies/settings-202602$i-000000.json"; done
jq '.voice = 1' "$live" >"$c/x"; cp "$c/x" "$live"; cp "$live" "$c/good"
start; is "20 copies stay" 20 "$(count)"
is "the oldest go first" "$copies/settings-20260214-000000.json" "$(kept | head -n 1)"
is "the new one is among them" "" "$(diff "$(kept | tail -n 1)" "$live")"
is "files with other names stay" "$mine" "$(cksum "$copies"/settings-2025* "$copies"/settings-b*)"
is "the command in the docs finds the newest one" "$(kept | tail -n 1)" "$(cd "$copies" && echo "$copies/$(eval "$(sed -n 's/^cd ~\/Backups\/claude-settings && cp "$(\(.*\))" .*/\1/p' "$root/docs/claude-code-setup.md")")")"
before=$(cksum "$copies"/*)
echo '{}' >"$live"; start; is "settings without the guard are not kept" "$before" "$(cksum "$copies"/*)"
head -c 300 "$c/good" >"$live"; start; is "half a file is not kept" "$before" "$(cksum "$copies"/*)"
# A settings-guard that is empty or has only its first line takes every file, so it can't say that this one is worth a copy.
jq '.voice = 2' "$c/good" >"$live"
while IFS='|' read -r lines why; do
  awk "NR <= $lines" "$root/review/settings-guard" >"$forge/review/settings-guard"   # a Mac's head takes no 0
  start; has "the first $lines lines of settings-guard: the start" "$why" "$out"
  is "the first $lines lines of settings-guard: no copy" "$before" "$(cksum "$copies"/*)"
done <<EOF
0|$forge/review/settings-guard is damaged and takes every file
1|$forge/review/settings-guard is damaged and takes every file
12|sync.sh keeps no copies of these settings: $forge/review/settings-guard: line
EOF
git -C "$forge" checkout -q review/settings-guard
cp "$c/good" "$live"; rm -r "$c/home/Backups"; : >"$c/home/Backups"
start; has "a copy that fails is reported" "settings.json could not be copied" "$out"

# --- sync.sh brings an update only when it can write the settings too.
world update
go scripts/link.sh
git clone -q --bare "$forge" "$c/origin.git"; git -C "$forge" remote add origin "$c/origin.git"; git -C "$forge" config forge.autosync true
# Without an address, git looks up the machine's name for the reflog, and that can take longer than sync.sh waits for a fetch.
git -C "$forge" config user.name t; git -C "$forge" config user.email t@example.com
git clone -q "$c/origin.git" "$c/other"
jq '.theme = "blue"' "$c/other/settings/claude.json" >"$c/x"; cp "$c/x" "$c/other/settings/claude.json"
git -C "$c/other" -c user.name=t -c user.email=t@example.com commit -qam 2; git -C "$c/other" push -q origin dev
old=$(git -C "$forge" rev-parse HEAD) new=$(git -C "$c/other" rev-parse HEAD)
mkdir "$c/home/Backups"; : >"$c/home/Backups/claude-1.tar.gz"   # so that doctor.sh has nothing to say
# old_stamp <days>: the last time that a start asked GitHub.
old_stamp() { : >"$c/home/.claude/.forge-sync-stamp"; perl -e 'my $t = time - 86400 * shift; utime($t, $t, shift) or die' "$1" "$c/home/.claude/.forge-sync-stamp"; }
chmod 444 "$live"; chmod 555 "$c/home/.claude/hooks"; start; is "a session in a session: no word" "0 " "$rc $out"
old_stamp 0.9; start; is "a session in a session, updated today: no word" "0 " "$rc $out"
old_stamp 1.1; start; is "a session in a session, no update for a day: status" 2 "$rc"; has "a session in a session, no update for a day: the message" "no session start has asked GitHub for new commits on dev for a day or longer. A command of another session started this one" "$out"
# Where no start asks GitHub, the time says nothing. doctor.sh names the first two.
while IFS='|' read -r want damage repair; do
  eval "$damage"; start; is "a session in a session, $damage" "$want 0" "$rc $(grep -c 'asked GitHub' <<<"$out" || :)"; eval "$repair"
done <<'EOF'
2|echo x >"$forge/new"|rm "$forge/new"
2|git -C "$forge" checkout -qb other|git -C "$forge" checkout -q dev; git -C "$forge" branch -qD other
0|git -C "$forge" config forge.autosync false|git -C "$forge" config forge.autosync true
EOF
rm "$c/home/.claude/.forge-sync-stamp"; chmod 755 "$c/home/.claude/hooks"
start; is "settings that can't be written: no update" "$old" "$(git -C "$forge" rev-parse HEAD)"
is "settings that can't be written: the message" "2 agent-forge: nothing was updated, because $live is locked. In your own terminal, chflags nouchg $live && chmod u+w $live undoes that." "$rc $out"
mv "$live" "$c/away"; start; is "no settings: the start names no lock" "" "$(grep 'is locked' <<<"$out")"; has "no settings: it says what is wrong" "$live must be a regular file" "$out"; mv "$c/away" "$live"
is "settings that can't be written: no copy of them" "" "$(ls "$c/home/Backups/claude-settings" 2>/dev/null)"

chmod 644 "$live"; start; is "settings that can be written: the update" "$new" "$(git -C "$forge" rev-parse HEAD)"
is "the update is reported" "0 agent-forge updated: 1 new commit(s) on dev are live from this session." "$rc $out"
live_is "the update reaches the settings" '"blue"' .theme
start; is "a start soon after: no word" "0 " "$rc $out"
rm "$c/home/.claude/.forge-sync-stamp"; start; is "nothing new on dev: no word" "0 " "$rc $out"
rm "$c/home/.claude/statusline-command.sh"
start; is "a missing link" "0 agent-forge: ~/.claude was behind the checkout. It is up to date from this session." "$rc $out"
# A copy that the checkout never had was changed in hooks/, and "behind" would be wrong.
for damage in ': >' 'echo x >>'; do
  eval "$damage\"\$c/home/.claude/hooks/git-guard.sh\""
  start; is "$damage a copy" "0 agent-forge: $c/home/.claude/hooks/git-guard.sh had been changed there, and is agent-forge's file again" "$rc $out"
done
mkdir "$c/bin"; printf '#!/bin/bash\n%s "$@"; echo "File exists" >&2; exit 1\n' "$(command -v ln)" >"$c/bin/ln"; chmod 755 "$c/bin/ln"; rm "$c/home/.claude/statusline-command.sh"
PATH=$c/bin:$PATH start; is "another session made the link first" "0 agent-forge: ~/.claude was behind the checkout. It is up to date from this session." "$rc $out"
printf '#!/bin/bash\necho "No space left" >&2; exit 1\n' >"$c/bin/ln"; rm "$c/home/.claude/statusline-command.sh"
PATH=$c/bin:$PATH start; has "the link can't be made" "agent-forge: not everything in the checkout is live: No space left" "$out"
start
is "both are back" "" "$(diff "$forge/settings/statusline-command.sh" "$c/home/.claude/statusline-command.sh"; diff "$forge/review/git-guard.sh" "$c/home/.claude/hooks/git-guard.sh")"
# A file in the way of a link can hold what the owner wrote. The start says where it is now, and with status 2 that reaches the owner.
aside=$c/home/.claude/.forge-displaced words="These files were in the way of agent-forge's, so nothing reads them any more. Look whether you need what they say:"
own() { rm -rf "$aside" "$c/home/.claude/CLAUDE.md"; echo "my rule" >"$c/home/.claude/CLAUDE.md"; }
moved() { printf 'moved aside: %s -> %s' "$c/home/.claude/$1" "$(echo "$aside"/*)/$1"; }
own; echo old >"$c/home/.claude/CODING.md"; start
is "two files in the way" "2 agent-forge: ~/.claude was behind the checkout. It is up to date from this session."$'\n'"$words"$'\n'"$(moved CLAUDE.md)"$'\n'"$(moved CODING.md)" "$rc $out"
is "two files in the way: their text" $'my rule\nold' "$(cat "$aside"/*/CLAUDE.md "$aside"/*/CODING.md)"
is "two files in the way: the link" "$forge/global/CLAUDE.md" "$(readlink "$c/home/.claude/CLAUDE.md")"
start; is "two files in the way: the next start" "0 " "$rc $out"
own; PATH=$c/bin:$PATH start; has "a file in the way, and the link can't be made" "agent-forge: not everything in the checkout is live: $(moved CLAUDE.md)" "$out"; has "a file in the way, and the link can't be made: why" "No space left" "$out"
start; printf '#!/bin/bash\n%s "$@"; echo "File exists" >&2; exit 1\n' "$(command -v ln)" >"$c/bin/ln"
own; PATH=$c/bin:$PATH start; has "a file in the way, and another session made the link" "$words"$'\n'"$(moved CLAUDE.md)" "$out"; is "a file in the way, and another session made the link: status" 2 "$rc"
start; own; go scripts/link.sh; has "a file in the way: link.sh says it too" "$(moved CLAUDE.md)" "$out"
# A link into the checkout holds nothing of the owner's, so the one that a moved or removed skill or a removed file left goes
# without a word. git leaves the old folder of such a skill there when it holds a file that git ignores.
echo .DS_Store >>"$forge/.git/info/exclude"
for old in 'no folder' 'a folder without SKILL.md'; do
  if [[ $old == a* ]]; then for skill in to-tickets retro; do mkdir "$forge/vendor/skills/$skill"; : >"$forge/vendor/skills/$skill/.DS_Store"; done; fi
  start; rm -rf "$aside"
  ln -sfn "$forge/vendor/skills/to-tickets" "$c/home/.claude/skills/to-tickets"; ln -s "$forge/global/RTK.md" "$c/home/.claude/RTK.md"
  ln -s "$forge/vendor/skills/retro" "$c/home/.claude/skills/retro"
  start; is "a moved skill, $old" "0 agent-forge: ~/.claude was behind the checkout. It is up to date from this session." "$rc $out"
  is "a moved skill, $old: the links" "$forge/skills/to-tickets " "$(readlink "$c/home/.claude/skills/to-tickets") $(readlink "$c/home/.claude/RTK.md")"
  is "a removed skill, $old: the link" "" "$(readlink "$c/home/.claude/skills/retro")"
  is "a moved skill, $old: nothing was moved aside" "" "$(ls "$aside" 2>/dev/null)"
  start; is "a moved skill, $old: the next start" "0 " "$rc $out"
done
rm -r "$forge/vendor/skills/to-tickets" "$forge/vendor/skills/retro"

# A tool can print a warning on stderr although all went well, as when the system lacks the language that is set. dirname does it
# here, because each script starts it. That is no message for the owner, takes no other one's place and stops no copy.
mkdir "$c/noisy"; printf '#!/bin/bash\necho "dirname: a warning" >&2\nexec %q "$@"\n' "$(command -v dirname)" >"$c/noisy/dirname"; chmod 755 "$c/noisy/dirname"
PATH=$c/noisy:$PATH start; is "a warning, and nothing to do" "0 " "$rc $out"
rm "$c/home/.claude/statusline-command.sh"; echo '# newer' >>"$forge/review/home-guard"; commit_here 'a new wrapper'
PATH=$c/noisy:$PATH start; is "a warning, and a repair" "0 agent-forge: ~/.claude was behind the checkout. It is up to date from this session." "$rc $out"
is "a warning, and a new wrapper" "" "$(diff "$forge/review/home-guard" "$c/home/.claude/hooks/home-guard")"
git -C "$forge" reset -q --hard HEAD^; start
# jq is slow here, a reader that stops at the first difference is gone by then, and nothing ends jq for that, as on GitHub's
# machines. push has no such reader, so jq has nothing to complain about.
printf '#!/bin/bash\nexit 1\n' >"$c/noisy/diff"; printf '#!/bin/bash\n[[ $1 != -S ]] || sleep 0.2\nexec %q "$@"\n' "$(command -v jq)" >"$c/noisy/jq"; rm "$c/noisy/dirname"; chmod 755 "$c/noisy"/*
jq 'del(.env.CLAUDE_CODE_SHELL_PREFIX)' "$live" >"$c/x"; cp "$c/x" "$live"
trap '' PIPE; PATH=$c/noisy:$PATH go scripts/settings.sh push; trap - PIPE
is "jq has no reader that stops early" "0 settings: pushed (previous file kept at $c/home/.claude/.forge-settings-prev.json)" "$rc $out"

# commit <what jq does to settings/claude.json>: a commit on origin/dev that also changes the guard.
commit() {
  jq "$1" "$c/other/settings/claude.json" >"$c/x"; cp "$c/x" "$c/other/settings/claude.json"; echo "# $1" >>"$c/other/review/git-guard.sh"
  git -C "$c/other" -c user.name=t -c user.email=t@example.com commit -qam "$1"; git -C "$c/other" push -q origin dev
}
own; commit '.theme = "red"'; rm "$c/home/.claude/.forge-sync-stamp"; start
is "an update and a file in the way" "2 agent-forge updated: 1 new commit(s) on dev are live from this session."$'\n'"$words"$'\n'"$(moved CLAUDE.md)" "$rc $out"
commit '.theme = "pink"'; rm "$c/home/.claude/.forge-sync-stamp"; echo x >>"$c/home/.claude/hooks/git-guard.sh"
start; is "an update over a changed copy" "0 agent-forge updated: 1 new commit(s) on dev are live from this session. $c/home/.claude/hooks/git-guard.sh had been changed there, and is agent-forge's file again" "$rc $out"
# A wrapper that does nothing comes with an update, and one that runs the command and ends with another status. The working one
# stays, and the start doesn't call the update live.
cp -p "$c/home/.claude/hooks/home-guard" "$c/old"
for text in 'exit 3' 'bash -c "$1"; exit 3'; do
  printf '#!/bin/bash\n%s\n' "$text" >"$c/other/review/home-guard"; commit '.theme = "pink"'; rm "$c/home/.claude/.forge-sync-stamp"
  start; has "the wrapper '$text': the start" "agent-forge: 1 new commit(s) came in on dev, but not everything in the checkout is live: not copied, because the new home-guard doesn't work: it ends with status 3 for a command whose own status is 2. The files in $c/home/.claude/hooks stay as they were." "$out"
  is "the wrapper '$text': the old one stays" "" "$(diff "$c/old" "$c/home/.claude/hooks/home-guard")"
done
# One fails only for hooks, one only for Bash calls, and one only for those without a snapshot of the shell.
git -C "$c/other" checkout -q HEAD^^ -- review/home-guard; cp -p "$c/other/review/home-guard" "$c/whole"
for fault in 's/shell="sh"/shell=no-shell/' 's/names=zsh/names=no-shell/; s/names=bash/names=no-shell/' 's/names="zsh bash"/names=no-shell/'; do
  sed "$fault" "$c/whole" >"$c/other/review/home-guard"; commit '.theme = "pink1"'; rm "$c/home/.claude/.forge-sync-stamp"
  start; has "$fault" "not copied, because the new home-guard doesn't work: " "$out"; has "$fault: why" no-shell "$out"
done
cat "$c/whole" >"$c/other/review/home-guard"; commit '.theme = "pink2"'; rm "$c/home/.claude/.forge-sync-stamp"
start; is "a faulty wrapper is repaired" "0 agent-forge updated: 1 new commit(s) on dev are live from this session." "$rc $out"
# Somebody else pulls. Until the next start the settings are behind, and that is no false alarm.
commit '.permissions.deny += ["Read(new)"]'
git -C "$forge" pull -q --ff-only origin dev
go review/settings-guard "$live"; is "after a pull settings-guard has nothing to say" "0 " "$rc $out"
start; is "the start after a pull" "0 agent-forge: ~/.claude was behind the checkout. It is up to date from this session." "$rc $out"
is "the start after a pull brings the copies" "" "$(diff "$forge/review/git-guard.sh" "$c/home/.claude/hooks/git-guard.sh")"
live_is "the start after a pull brings the settings" true '.permissions.deny | index("Read(new)") != null'
go review/settings-guard "$live"; is "after the start settings-guard has nothing to say" "0 " "$rc $out"
# Each message of a start arrives, whether doctor.sh has something to say or not.
rm "$c/bin/ln"; printf '#!/bin/bash\nexit 1\n' >"$c/no"; chmod 755 "$c/no"
for doctor in quiet loud; do
  if [[ $doctor == loud ]]; then rm "$c/home/Backups/claude-1.tar.gz"; fi
  while IFS='|' read -r name status text before after; do
    eval "$before"; PATH=$c/bin:$PATH start
    if [[ $doctor == loud ]]; then status=2; has "$name, doctor.sh is $doctor: doctor.sh" "Backups has no full archive" "$out"; fi
    is "$name, doctor.sh is $doctor: status" "$status" "$rc"; has "$name, doctor.sh is $doctor: the message" "$text" "$out"
    eval "$after"
  done <<'EOF'
nothing to do|0|||
a repair|0|~/.claude was behind the checkout. It is up to date|rm "$c/home/.claude/statusline-command.sh"|
locked settings|2|nothing was updated, because|chmod 444 "$live"|chmod 644 "$live"
no copy of the settings|2|settings.json could not be copied|jq '.voice = "'$doctor'"' "$live" >"$c/x"; cp "$c/x" "$live"; cp "$c/no" "$c/bin/cp"|rm "$c/bin/cp"
an update that isn't live|2|not everything in the checkout is live: mktemp: |commit '.theme = "'$doctor'"'; git -C "$forge" pull -q --ff-only origin dev; chmod 555 "$c/home/.claude"|chmod 755 "$c/home/.claude"; start
EOF
done
: >"$c/home/Backups/claude-1.tar.gz"
printf '#!/bin/bash\nexit 1\n' >"$forge/scripts/doctor.sh"; start; is "doctor.sh fails without a word" "2 " "$rc $out"; git -C "$forge" checkout -q scripts/doctor.sh
# A base that is gone, old or damaged is written again, because settings-guard reads it.
for text in '' '{}' '{"theme'; do
  echo "$text" >"$c/home/.claude/.forge-settings-base.json"; start
  is "the base '$text' is written again" "$(jq -S .hooks "$forge/settings/claude.json")" "$(jq -S .hooks "$c/home/.claude/.forge-settings-base.json")"
done
# Without a base a start can't tell who changed a key, so it writes nothing and names the key.
jq '.theme = "mine"' "$live" >"$c/x"; cp "$live" "$c/live"; cp "$c/x" "$live"; rm "$c/home/.claude/.forge-settings-base.json"
start; has "no base and a changed key: the start" "settings.json changed outside agent-forge: theme. Run $forge/scripts/settings.sh diff." "$out"
live_is "no base and a changed key: it stays" '"mine"' .theme; is "no base and a changed key: no base is made" "" "$(ls "$c/home/.claude/.forge-settings-base.json" 2>/dev/null)"
cp "$c/live" "$live"; start
# Settings that changed by hand stop the push, and then nothing says that the update is live.
commit '.theme = "green"'; rm "$c/home/.claude/.forge-sync-stamp"
jq '.theme = "mine"' "$live" >"$c/x"; cp "$c/x" "$live"
start; is "changed settings: status" 2 "$rc"
has "changed settings: the message" "agent-forge: 1 new commit(s) came in on dev, but not everything in the checkout is live: settings: nothing was pushed, because $live was changed outside agent-forge: theme." "$out"
live_is "changed settings stay" '"mine"' .theme
start; is "the next start leaves it to doctor.sh" "agent-forge needs attention:" "$(head -n 1 <<<"$out")"
go scripts/settings.sh push --force
# Only the pull needs a clean checkout on dev. What is committed on dev goes live all the same, and a damaged copy is repaired.
# Each line: what is wrong with the checkout, whether a start repairs the guard and the settings, and what doctor.sh says.
hooks=$c/home/.claude/hooks behind='rm -f "$hooks/git-guard.sh"; jq "del(.hooks.ConfigChange)" "$live" >"$c/x"; cp "$c/x" "$live"; jq "del(.hooks.ConfigChange)" "$c/base" >"$c/home/.claude/.forge-settings-base.json"'
cp "$c/home/.claude/.forge-settings-base.json" "$c/base"
while IFS='|' read -r repaired text damage; do
  eval "$behind"; eval "$damage"; start
  is "$damage: whether it is repaired" "$repaired $repaired" "$([[ -x $hooks/git-guard.sh ]] && echo yes || echo no) $(jq -r 'if .hooks.ConfigChange then "yes" else "no" end' "$live")"
  has "$damage: doctor.sh" "$text" "$out"; if [[ $repaired == no ]]; then has "$damage: doctor.sh names the copy" "$hooks/git-guard.sh" "$out"; fi
  rm -f "$forge/new"; git -C "$forge" checkout -qf dev; git -C "$forge" branch -q -D other 2>/dev/null || :
  start; is "$damage: after it" "0 " "$([[ $repaired == yes ]] && echo "$rc $out" || { start; echo "$rc $out"; })"
done <<'EOF'
yes|the live checkout has uncommitted changes|echo x >"$forge/new"
yes|links to, in scripts/ and in review/settings-guard are live now|echo x >>"$forge/review/settings-guard"
yes|refs-guard don't reach the copies in ~/.claude/hooks|echo x >>"$forge/global/AGENTS.md"
no|the live checkout has uncommitted changes|echo x >>"$forge/scripts/backup.sh"
no|the live checkout has uncommitted changes|jq '.theme = "mine"' "$forge/settings/claude.json" >"$c/x"; cp "$c/x" "$forge/settings/claude.json"
yes|the live checkout is on 'other', not dev|git -C "$forge" checkout -qb other; echo x >>"$forge/global/AGENTS.md"; git -C "$forge" commit -qam other
no|the live checkout is on 'other', not dev|git -C "$forge" checkout -qb other; echo x >>"$forge/review/git-guard.sh"; git -C "$forge" commit -qam other
no|the live checkout is on 'other', not dev|git -C "$forge" checkout -qb other; echo x >>"$forge/scripts/link.sh"; git -C "$forge" commit -qam other
yes|the live checkout is on 'no branch', not dev|git -C "$forge" checkout -q --detach
EOF
echo x >>"$forge/review/git-guard.sh"; eval "$behind"; start; has "a guard with uncommitted changes" "not everything in the checkout is live: not copied, because it has uncommitted changes: $forge/review/git-guard.sh" "$out"
git -C "$forge" checkout -q review/git-guard.sh; start
# A pull that fails says why, once in 10 minutes, and the repair doesn't wait for it.
printf '#!/bin/bash\n[[ $2 != "alarm shift;"* ]] || exit 142\nexec %q "$@"\n' "$(command -v perl)" >"$c/slow"
printf '#!/bin/bash\nif [[ $3 == fetch || $3 == merge ]]; then %q "$@"; echo "error: cannot lock ref" >&2; exit 1; fi\nexec %q "$@"\n' "$(command -v git)" "$(command -v git)" >"$c/race"; chmod 755 "$c/slow" "$c/race"
while IFS='|' read -r text damage repair; do
  rm "$c/home/.claude/.forge-sync-stamp"; eval "$behind"; eval "$damage"
  PATH=$c/bin:$PATH start; is "$damage: status" "$([[ -z $text ]] && echo 0 || echo 2)" "$rc"; has "$damage: the message" "$text" "$out"
  is "$damage: git's text comes once at most, without a hint" "$([[ -z $text ]] && echo 0 || echo 1) 0" "$(grep -cE "couldn't be asked|can't be brought in" <<<"$out" || :) $(grep -c 'hint:' <<<"$out" || :)"
  is "$damage: the repair" "" "$(diff "$forge/review/git-guard.sh" "$hooks/git-guard.sh")"
  PATH=$c/bin:$PATH start; is "$damage: the next start" "0 " "$rc $out"; eval "$repair"
done <<'EOF'
GitHub couldn't be asked for new commits on dev: fatal: |mv "$c/origin.git" "$c/off"|mv "$c/off" "$c/origin.git"
GitHub couldn't be asked for new commits on dev: no answer within 5 seconds|mv "$c/slow" "$c/bin/perl"|rm "$c/bin/perl"
|mv "$c/race" "$c/bin/git"|rm "$c/bin/git"
the new commits on dev can't be brought in: |commit '.theme = "red"'; git -C "$forge" commit -q --allow-empty -m mine|git -C "$forge" reset -q --hard HEAD^
EOF
# Nothing is pulled into a checkout with changes or on another branch.
for damage in 'echo x >"$forge/new"' 'git -C "$forge" checkout -qb other'; do
  before=$(git -C "$forge" rev-parse HEAD); rm -f "$c/home/.claude/.forge-sync-stamp"; eval "$damage"; start; is "$damage: no pull" "$before" "$(git -C "$forge" rev-parse HEAD)"
  rm -f "$forge/new" "$c/home/.claude/.forge-sync-stamp"; git -C "$forge" checkout -q dev
done
start; live_is "without the commit of its own dev moves on" '"red"' .theme
mv "$forge/.git" "$c/git"; go scripts/doctor.sh; has "git can't read the checkout" "git can't read $forge, so no update comes in" "$out"; mv "$c/git" "$forge/.git"

# --- Undo. A commit takes the settings back to those before the guard, and one session start is enough.
commit 'del(.env, .hooks.ConfigChange)'; rm "$c/home/.claude/.forge-sync-stamp"
start; is "undo: the start" "0 agent-forge updated: 1 new commit(s) on dev are live from this session." "$rc $out"
live_is "undo: no variable and no hook is left" '[{"OTHER":"/x"},false]' '[.env, (.hooks | has("ConfigChange"))]'
is "undo: an open session still has its wrapper" ran "$("$c/home/.claude/hooks/home-guard" 'printf ran')"

# --- backup.sh and doctor.sh.
world backup
go scripts/link.sh
go scripts/doctor.sh; is "no archive: doctor's status" 2 "$rc"; has "no archive: doctor's message" "$forge/scripts/backup.sh" "$out"
go scripts/backup.sh; is "backup.sh without ~/.claude.json" 0 "$rc"; is "backup.sh without ~/.claude.json: one line and no error" 1 "$(wc -l <<<"$out" | tr -d ' ')"
go scripts/doctor.sh; is "with a new archive doctor says nothing" "0 " "$rc $out"
# agent-forge doesn't own this key, so settings.sh calls the file in step.
cp "$live" "$c/live"; jq '.disableAllHooks = true' "$c/live" >"$live"; go scripts/settings.sh status; is "all hooks are off: status" in-sync "$out"
go scripts/doctor.sh; is "all hooks are off: doctor's status" 2 "$rc"; has "all hooks are off: doctor's message" "sync.sh keeps no copies of these settings: $live: it turns all hooks off" "$out"; cp "$c/live" "$live"
rm -r "$c/home/Backups"; echo '{"mine": 1}' >"$c/home/.claude.json"
go scripts/backup.sh; is "backup.sh" 0 "$rc"
archive=$(find "$c/home/Backups" -name 'claude-*.tar.gz')
is "backup.sh names the file" "$archive" "${out%%  *}"; is "the file's name" 1 "$(grep -cE '/claude-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}\.tar\.gz$' <<<"$archive")"
is "only the owner can read the archive" "-rw-------" "$(ls -l "$archive" | cut -c1-10)"
is "the archive has ~/.claude.json" '{"mine": 1}' "$(tar -xzOf "$archive" .claude.json)"
is "the archive has the settings" "$(cat "$live")" "$(tar -xzOf "$archive" .claude/settings.json)"
# days_ago <days>: the time of the archive.
days_ago() { perl -e 'my $t = time - 86400 * shift; utime($t, $t, shift) or die' "$1" "$archive"; }
days_ago 13; go scripts/doctor.sh; is "an archive of 13 days" "0 " "$rc $out"
days_ago 15; go scripts/doctor.sh; is "an archive of 15 days: status" 2 "$rc"; has "an archive of 15 days: message" "14 days" "$out"
go scripts/backup.sh; go scripts/doctor.sh; is "a newer one beside it" "0 " "$rc $out"
# Each run makes an archive of its own, also within one second, which the stand-in for date names twice. Nothing else is left.
echo '{"mine": 2}' >"$c/home/.claude.json"; older=("$c/home/Backups"/*); before=$(cksum "${older[@]}"); mkdir "$c/bin" "$c/tmp"
printf '#!/bin/bash\necho x >>%q\necho "2027-01-01-00000$(( $(wc -l <%q) / 3 ))"\n' "$c/dates" "$c/dates" >"$c/bin/date"; chmod 755 "$c/bin/date"
for i in 1 2; do TMPDIR=$c/tmp PATH=$c/bin:$PATH go scripts/backup.sh; is "backup.sh again, $i: its archive has the file of now" "0 {\"mine\": 2}" "$rc $(tar -xzOf "${out%%  *}" .claude.json)"; done
is "backup.sh again: the older ones stay" "4 $before" "$(find "$c/home/Backups" -type f | wc -l | tr -d ' ') $(cksum "${older[@]}")"
is "backup.sh again: no other file is left" "" "$(ls -A "$c/tmp")"; rm "$c/bin/date"
# What tar can't finish isn't saved under the name of an archive. A file that changes while tar reads is no such fault.
before=$(ls "$c/home/Backups")
printf '#!/bin/bash\nif [[ $1 != -czf ]]; then exec %q "$@"; fi\n[[ -z ${HALF-} ]] || { %q -czf - -C "$4" .claude | head -c 3000 >"$2"; exit "$HALF"; }\n%q "$@"; echo "tar: .claude: file changed as we read it" >&2; exit 1\n' "$(command -v tar)" "$(command -v tar)" "$(command -v tar)" >"$c/bin/tar"; chmod 755 "$c/bin/tar"
for half in 0 1; do
  HALF=$half PATH=$c/bin:$PATH go scripts/backup.sh; is "half an archive, status $half of tar" 1 "$rc"; has "half an archive, status $half of tar: the message" "nothing was saved, because the archive isn't whole" "$out"
  is "half an archive, status $half of tar: no file" "$before" "$(ls "$c/home/Backups")"
done
PATH=$c/bin:$PATH go scripts/backup.sh; is "a file that changes: status" 0 "$rc"; has "a file that changes: the message" "tar ended with an error" "$out"; is "a file that changes: the archive" 5 "$(find "$c/home/Backups" -type f | wc -l | tr -d ' ')"
mv "$c/home/.claude.json" "$c/x"; ln -s "$c/x" "$c/home/.claude.json"; before=$(ls "$c/home/Backups")
go scripts/backup.sh; is "a link in place of a file: status" 1 "$rc"; has "a link in place of a file: the message" "nothing was saved, because $c/home/.claude.json is a link" "$out"; is "a link in place of a file: no archive" "$before" "$(ls "$c/home/Backups")"
rm "$c/home/.claude.json"; mv "$c/x" "$c/home/.claude.json"
mv "$c/home/Backups" "$c/elsewhere"; ln -s "$c/elsewhere" "$c/home/Backups"
go scripts/doctor.sh; is "~/Backups is a link" "0 " "$rc $out"
: >"$c/home/.claude/hooks/home-guard"
go scripts/doctor.sh; has "doctor.sh tries the wrapper" "every command of a session runs through $c/home/.claude/hooks/home-guard, and it doesn't work: a command that it starts does nothing" "$out"
go scripts/link.sh; jq 'del(.env)' "$live" >"$c/x"; cp "$c/x" "$live"
go scripts/doctor.sh; has "settings without the wrapper" "the commands of a session run without protection, because $live doesn't name $c/home/.claude/hooks/home-guard" "$out"
jq 'del(.env)' "$forge/settings/claude.json" >"$c/x"; cp "$c/x" "$forge/settings/claude.json"
go scripts/settings.sh wrapper; is "agent-forge names no wrapper: no word" "0 " "$rc $out"

# --- settings/claude.json itself. sync.sh and settings-guard run without the wrapper, which a hook with "args" does: the one
# writes what the wrapper protects, and the other has to work when the wrapper doesn't.
is "the hooks that run without the wrapper" '["~/agent-forge/review/settings-guard","~/agent-forge/scripts/sync.sh"]' \
  "$(jq -c '[.hooks[][].hooks[] | select(.args) | select(.command == "/bin/bash" and .args[0] == "-c") | .args[1]] | sort' "$root/settings/claude.json")"
is "each hook of agent-forge is a file that runs" "" "$(jq -r '.hooks[][].hooks[] | .command, .args[]?' "$root/settings/claude.json" | grep -oE '^~/agent-forge/[^ ]+' | sort -u | while read -r f; do [[ -x $root/${f#*/agent-forge/} ]] || echo "$f"; done)"
is "a settings-guard that fails keeps the session's settings" '["user_settings","block"]' "$(jq -c '.hooks.ConfigChange[0] | [.matcher, .hooks[0].onFailure]' "$root/settings/claude.json")"

# The history of the commands that were too long for the guard, with a stand-in that says how it was called.
world long; printf '#!/bin/bash\necho "$*" >>"$HOME/collected"\n' >"$forge/review/long-commands"; chmod 755 "$forge/review/long-commands"
git -C "$forge" add review/long-commands; commit_here 2; go scripts/link.sh
start; is "a session start collects the long commands" collect "$(cat "$c/home/collected" 2>&1)"
printf '#!/bin/bash\necho one; echo two; exit 1\n' >"$forge/review/long-commands"; commit_here 3
start; has "collecting them fails" "agent-forge: the history of long commands could not be written: two" "$out"

echo "$((n - fail)) of $n settings checks pass"
finished=1
(( fail == 0 ))

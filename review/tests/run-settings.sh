#!/usr/bin/env bash
# Tests for review/settings-guard and for how scripts/ keeps ~/.claude: settings.sh, link.sh, sync.sh, doctor.sh and backup.sh.
# Each test has a home folder of its own below a temporary folder, and a checkout beside it. The scripts write to the home
# folder, and one mistake here would write to the real one. So on a Mac that isn't GitHub's, the runner starts itself again in a
# container that has only this checkout, read-only, and no network. That needs Docker.
# SETTINGS_GUARD picks the settings-guard under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
root=$(cd "$here/../.." && pwd -P)
if [[ $OSTYPE == darwin* && -z ${GITHUB_ACTIONS:-} ]]; then
  image=$("$root/.github/verifier/verify-run" image 2>/dev/null) || { echo "${0##*/}: the image can't be built. Is Docker running?" >&2; exit 2; }
  exec docker run --rm --network none --volume "$root:/repo:ro" --entrypoint /bin/bash "$image" /repo/review/tests/run-settings.sh </dev/null
fi
guard=${SETTINGS_GUARD:-$root/review/settings-guard}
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
  git -C "$forge" init -q -b dev
  git -C "$forge" add -A
  git -C "$forge" -c user.name=t -c user.email=t@example.com commit -qm 1
}
# go <script> <argument>...: runs a script of the checkout in that home folder. Sets rc and out.
go() { local s=$1; shift; rc=0; out=$(HOME=$c/home "$forge/$s" "$@" 2>&1 </dev/null) || rc=$?; }
live_is() { is "$1" "$2" "$(jq -c "$3" "$live")"; }

# --- link.sh links the wrapper and its profile, and settings.sh names the wrapper by its real path.
world link
go scripts/link.sh; is "link.sh" 0 "$rc"
is "the wrapper runs through its link" ran "$("$c/home/.claude/hooks/home-guard" 'printf ran')"
is "the profile is beside the link" "$forge/review/home-guard.sb" "$(readlink "$c/home/.claude/hooks/home-guard.sb")"
live_is "the prefix is the real path" "\"$c/home/.claude/hooks/home-guard\"" .env.CLAUDE_CODE_SHELL_PREFIX
live_is "another program's variable and hook stay" '["/x","/x/.orca/agent-hooks/stop",true]' '[.env.OTHER, .hooks.Stop[0].hooks[0].command, .voice]'
go scripts/settings.sh status; is "status after a push" in-sync "$out"
cp "$forge/settings/claude.json" "$c/before"
go scripts/settings.sh pull; is "pull gives back the same file" "" "$(diff "$c/before" "$forge/settings/claude.json")"

# --- The prefix changes outside agent-forge, and it goes when settings/claude.json no longer has it.
jq '.env.CLAUDE_CODE_SHELL_PREFIX = "/y"' "$live" >"$c/x"; cp "$c/x" "$live"
go scripts/settings.sh status; is "another prefix is drift" drift "$out"
go scripts/settings.sh push; is "push stops on drift" 1 "$rc"
go scripts/settings.sh push --force; live_is "push --force puts it back" "\"$c/home/.claude/hooks/home-guard\"" .env.CLAUDE_CODE_SHELL_PREFIX
jq 'del(.env)' "$c/before" >"$forge/settings/claude.json"
go scripts/settings.sh push; live_is "the prefix is gone and the other variable stays" '{"OTHER":"/x"}' .env
cp "$c/before" "$forge/settings/claude.json"; jq 'del(.env)' "$live" >"$c/x"; cp "$c/x" "$live"
go scripts/settings.sh push; jq 'del(.env)' "$c/before" >"$forge/settings/claude.json"
go scripts/settings.sh push; live_is "no empty env is left" false 'has("env")'

# --- What push refuses.
world push
cp "$live" "$c/before"
mkdir "$c/home/.claude/hooks"; printf '#!/bin/bash\nexit 1\n' >"$c/home/.claude/hooks/home-guard"; chmod 755 "$c/home/.claude/hooks/home-guard"
go scripts/settings.sh push; is "a wrapper that doesn't work: status" 1 "$rc"; has "a wrapper that doesn't work: message" "$c/home/.claude/hooks/home-guard doesn't work" "$out"
is "a wrapper that doesn't work: the live file stays" "" "$(diff "$c/before" "$live")"
rm "$c/home/.claude/hooks/home-guard"
go scripts/settings.sh push; is "no wrapper: status" 1 "$rc"; is "no wrapper: the live file stays" "" "$(diff "$c/before" "$live")"
chmod 444 "$live"
go scripts/settings.sh push; is "a file that can't be written: status" 1 "$rc"; has "a file that can't be written: message" "in your own terminal: $forge/scripts/settings.sh push" "$out"
is "a file that can't be written stays" "" "$(diff "$c/before" "$live")"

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
2|git-guard.sh is missing or changed|{}
2|git-guard.sh is missing or changed|del(.hooks)
2|git-guard.sh is missing or changed|del(.hooks.PreToolUse)
2|git-guard.sh is missing or changed|.hooks.PreToolUse[0].hooks |= map(select(.command != "~/.claude/hooks/git-guard.sh"))
2|git-guard.sh is missing or changed|.hooks.PreToolUse[0].matcher = "Edit"
2|git-guard.sh is missing or changed|del(.hooks.PreToolUse[0].hooks[1].onFailure)
2|Edit(~/agent-forge/review/**)|.permissions.deny -= ["Edit(~/agent-forge/review/**)"]
2|these deny rules are missing|del(.permissions)
2|it turns all hooks off|.disableAllHooks = true
2|not one JSON object|[]
2|not one JSON object|., .
2|jq can't read it|.permissions.deny = "x"
EOF
: >"$changed"; judge 2 "not one JSON object" "an empty file"
head -c 300 "$good" >"$changed"; judge 2 "jq can't read it" "half a file"
rm "$changed"; judge 2 "jq can't read it" "no file"
rm "$log"; echo '{}' >"$c/other.json"; cp "$good" "$changed"
hook "$(jq -n --arg file "$c/other.json" '{file_path: $file}')"; is "the file that the hook names is the one it looks at" 2 "$rc"
echo '{}' >"$changed"
hook '{}'; is "without a name it looks at the user's settings" 2 "$rc"
hook 'x'; is "input that isn't JSON" 2 "$rc"
cp "$good" "$changed"; hook '{}'; is "without a name, and the user's settings are good" 0 "$rc"
is "one line in the log for each time" 3 "$(wc -l <"$log" | tr -d ' ')"
rm "$forge/settings/claude.json"; cp "$good" "$changed"
hook "$event"; is "without agent-forge's settings it can't say yes" 2 "$rc"

# --- sync.sh keeps copies. Its last line comes from doctor.sh, which misses an archive here.
world sync
go scripts/link.sh
copies=$c/home/Backups/claude-settings
kept() { find "$copies" -name 'settings-*.json' 2>/dev/null | LC_ALL=C sort; }
count() { kept | wc -l | tr -d ' '; }
go scripts/sync.sh; is "the first start keeps a copy" 1 "$(count)"
is "the copy is whole" "" "$(diff "$(kept)" "$live")"
is "only the owner can read it" "-rw-------" "$(ls -l "$(kept)" | cut -c1-10)"
mv "$(kept)" "$copies/settings-20260101-000000.json"   # a copy's name is the second in which it was made
go scripts/sync.sh; is "the same settings give no second copy" 1 "$(count)"
jq '.voice = false' "$live" >"$c/x"; cp "$c/x" "$live"
go scripts/sync.sh; is "changed settings give a second copy" 2 "$(count)"
is "the newest copy is the changed one" "" "$(diff "$(kept | tail -n 1)" "$live")"
mv "$(kept | tail -n 1)" "$copies/settings-20260102-000000.json"
go scripts/sync.sh; is "the newest copy decides, and not the oldest" 2 "$(count)"
for i in {10..32}; do echo "$i" >"$copies/settings-202602$i-000000.json"; done
jq '.voice = 1' "$live" >"$c/x"; cp "$c/x" "$live"; cp "$live" "$c/good"
go scripts/sync.sh; is "20 copies stay" 20 "$(count)"
is "the oldest go first" "$copies/settings-20260214-000000.json" "$(kept | head -n 1)"
is "the new one is among them" "" "$(diff "$(kept | tail -n 1)" "$live")"
before=$(cksum "$copies"/*)
echo '{}' >"$live"; go scripts/sync.sh; is "settings without the guard are not kept" "$before" "$(cksum "$copies"/*)"
head -c 300 "$c/good" >"$live"; go scripts/sync.sh; is "half a file is not kept" "$before" "$(cksum "$copies"/*)"
cp "$c/good" "$live"; rm -r "$c/home/Backups"; : >"$c/home/Backups"
go scripts/sync.sh; has "a copy that fails is reported" "settings.json could not be copied" "$out"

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
chmod 444 "$live"; go scripts/sync.sh; is "settings that can't be written: no update" "$old" "$(git -C "$forge" rev-parse HEAD)"
chmod 644 "$live"; go scripts/sync.sh; is "settings that can be written: the update" "$new" "$(git -C "$forge" rev-parse HEAD)"
live_is "the update reaches the settings" '"blue"' .theme

# --- backup.sh and doctor.sh.
world backup
go scripts/link.sh
go scripts/doctor.sh; is "no archive: doctor's status" 2 "$rc"; has "no archive: doctor's message" "$forge/scripts/backup.sh" "$out"
go scripts/backup.sh; is "backup.sh without ~/.claude.json" 0 "$rc"; is "backup.sh without ~/.claude.json: one line and no error" 1 "$(wc -l <<<"$out" | tr -d ' ')"
go scripts/doctor.sh; is "with a new archive doctor says nothing" "0 " "$rc $out"
rm -r "$c/home/Backups"; echo '{"mine": 1}' >"$c/home/.claude.json"
go scripts/backup.sh; is "backup.sh" 0 "$rc"
archive=$(find "$c/home/Backups" -name 'claude-*.tar.gz')
is "the archive has ~/.claude.json" '{"mine": 1}' "$(tar -xzOf "$archive" .claude.json)"
is "the archive has the settings" "$(cat "$live")" "$(tar -xzOf "$archive" .claude/settings.json)"
# days_ago <days>: the time of the archive.
days_ago() { perl -e 'my $t = time - 86400 * shift; utime($t, $t, shift) or die' "$1" "$archive"; }
days_ago 13; go scripts/doctor.sh; is "an archive of 13 days" "0 " "$rc $out"
days_ago 15; go scripts/doctor.sh; is "an archive of 15 days: status" 2 "$rc"; has "an archive of 15 days: message" "14 days" "$out"
go scripts/backup.sh; go scripts/doctor.sh; is "a newer one beside it" "0 " "$rc $out"
printf '#!/bin/bash\necho broken; exit 1\n' >"$forge/review/home-guard"
go scripts/doctor.sh; has "doctor tries the wrapper" "home-guard doesn't work, and every command of a session runs through it: broken" "$out"

# --- settings/claude.json itself. sync.sh and settings-guard run without the wrapper, which a hook with "args" does: the one
# writes what the wrapper protects, and the other has to work when the wrapper doesn't.
is "the hooks that run without the wrapper" '["~/agent-forge/review/settings-guard","~/agent-forge/scripts/sync.sh"]' \
  "$(jq -c '[.hooks[][].hooks[] | select(.args) | select(.command == "/bin/bash" and .args[0] == "-c") | .args[1]] | sort' "$root/settings/claude.json")"
is "a settings-guard that fails keeps the session's settings" '["user_settings","block"]' "$(jq -c '.hooks.ConfigChange[0] | [.matcher, .hooks[0].onFailure]' "$root/settings/claude.json")"

echo "$((n - fail)) of $n settings checks pass"
finished=1
(( fail == 0 ))

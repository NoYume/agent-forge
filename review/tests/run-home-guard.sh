#!/usr/bin/env bash
# Tests for review/home-guard and its profile. On a Mac each command runs for real under the profile, in a home folder made up
# below a temporary folder. The wrapper asks the system for the home folder and not the variable HOME, so the tests start a
# copy of it in which that one line names the made-up folder. The real one is never named here.
# On other systems the wrapper only passes the command on, and the tests of the profile are left out.
# HOME_GUARD picks the script under test, with its profile beside it; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
script=${HOME_GUARD:-$here/../home-guard}
tmp=$(mktemp -d); tmp=$(cd "$tmp" && pwd -P)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
# is <name> <want> <got>: two whole strings.
is() { n=$((n + 1)); [[ $3 == "$2" ]] || bad "$1: want $2, got ${3:0:300}"; }
has() { n=$((n + 1)); [[ $3 == *"$2"* ]] || bad "$1: no \"$2\" in ${3:0:300}"; }

home=$tmp/home guard=$tmp/guard/home-guard
mkdir -p "$home" "$tmp/guard" "$tmp/bin"
# copy <folder>: the wrapper and its profile, for the made-up home folder.
copy() {
  mkdir -p "$1"
  sed "s|^home=.*|home='$home'|" "$script" >"$1/home-guard"
  cp "$script.sb" "$1/home-guard.sb"
  chmod 755 "$1/home-guard"
  [[ $(grep -c "^home='$home'\$" "$1/home-guard") == 1 ]] || { echo "${0##*/}: home-guard has no line of its own that sets home" >&2; exit 1; }
}
copy "$tmp/guard"
# run <command>: what the command prints, with its exit status at the end.
run() { local rc=0; "$guard" "$1" 2>&1 </dev/null || rc=$?; printf 'rc=%s' "$rc"; }

# --- The command arrives unchanged. Stand-ins for the three shells print what they were given.
for name in sh bash zsh fish; do
  printf '#!/bin/bash\nprintf "%%s got %%s [%%s]" "${0##*/}" "$1" "$2"\n' >"$tmp/bin/$name"; chmod 755 "$tmp/bin/$name"
done
mkdir -p "$home/.claude"
odd=$'a "b" \'c\' $HOME `d` \\ !e * ~ ü\n\n  f\t;  '
is "a hook goes to sh, unchanged" "sh got -c [$odd]rc=0" "$(PATH=$tmp/bin:$PATH run "$odd")"
for name in bash zsh; do
  text="source /x/.claude/shell-snapshots/snapshot-$name-1-a.sh 2>/dev/null || true && eval '$odd'"
  is "a Bash call goes to $name, unchanged" "$name got -c [$text]rc=0" "$(CLAUDE_CODE_SHELL='' SHELL='' PATH=$tmp/bin:$PATH run "$text")"
done
# Without a snapshot it is the shell that Claude Code picks: CLAUDE_CODE_SHELL, then SHELL, then a zsh or bash that is there.
while IFS='|' read -r want claude_shell login; do
  for front in '' 'source /x/another-form.sh 2>/dev/null || true && '; do
    text="$front{ \\builtin shopt -u extglob failglob || \\builtin setopt NO_EXTENDED_GLOB; } >/dev/null 2>&1 || true && eval '$odd'"
    is "a Bash call without a snapshot, CLAUDE_CODE_SHELL '$claude_shell', SHELL '$login'" "$want got -c [$text]rc=0" \
      "$(export CLAUDE_CODE_SHELL=$claude_shell SHELL=$login PATH=$tmp/bin:$PATH; [[ -n $claude_shell ]] || unset CLAUDE_CODE_SHELL; run "$text")"
  done
done <<EOF
zsh||$tmp/bin/zsh
bash||$tmp/bin/bash
bash|$tmp/bin/bash|$tmp/bin/zsh
zsh|$tmp/bin/fish|$tmp/bin/zsh
bash|$tmp/none/zsh|$tmp/bin/bash
zsh||$tmp/bin/fish
zsh||
EOF
# With a snapshot it is the shell that made it, which need not be the first of its name on the PATH.
mkdir "$tmp/own"
for name in bash zsh; do printf '#!/bin/bash\nprintf "own %%s" "${0##*/}"\n' >"$tmp/own/$name"; chmod 755 "$tmp/own/$name"; done
while IFS='|' read -r want name claude_shell login; do
  is "a snapshot of $name, CLAUDE_CODE_SHELL '$claude_shell', SHELL '$login'" "$want" \
    "$(export CLAUDE_CODE_SHELL=$claude_shell SHELL=$login PATH=$tmp/bin:$PATH; out=$(run "source /x/shell-snapshots/snapshot-$name-1.sh 2>/dev/null || true && x"); echo "${out%% got*}")"
done <<EOF
own bashrc=0|bash|$tmp/own/bash|$tmp/bin/zsh
own bashrc=0|bash||$tmp/own/bash
own zshrc=0|zsh|$tmp/own/bash|$tmp/own/zsh
own zshrc=0|zsh|$tmp/none/zsh|$tmp/own/zsh
bash|bash||$tmp/own/zsh
zsh|zsh||
EOF
is "a snapshot's name further back doesn't choose the shell" "sh got -c [cat /x/shell-snapshots/snapshot-zsh-1.sh]rc=0" "$(PATH=$tmp/bin:$PATH run 'cat /x/shell-snapshots/snapshot-zsh-1.sh')"

# --- It takes the shell's place: status, signals, input, open files and the process number are the command's own.
is "the exit status" "rc=7" "$(run 'exit 7')"
is "a signal" "rc=143" "$(run 'kill -TERM $$')"
is "stdin" "one two" "$("$guard" 'read -r a; read -r b; echo "$a $b"' <<<$'one\ntwo')"
is "stdout and stderr stay apart" "out" "$("$guard" 'echo out; echo err >&2' 2>/dev/null)"
is "an open file" "seven" "$("$guard" 'cat <&7' 7<<<seven)"
is "a variable" "v w" "$(A_VARIABLE='v w' "$guard" 'echo "$A_VARIABLE"')"
"$guard" 'echo $$; exec sleep 60' >"$tmp/pid" & pid=$!
for ((i = 0; i < 100; i++)); do [[ ! -s $tmp/pid ]] || break; sleep 0.1; done
is "a command in the background has the process number of the wrapper" "$pid" "$(cat "$tmp/pid")"
kill "$pid"; rc=0; wait "$pid" 2>/dev/null || rc=$?
is "a signal to the wrapper ends the command" 143 "$rc"
rc=0; "$guard" >/dev/null 2>&1 </dev/null || rc=$?
is "without a command it fails" 1 "$(( rc != 0 ))"

if [[ $OSTYPE != darwin* ]]; then
  rm "$tmp/guard/home-guard.sb"
  is "without sandbox-exec the command runs as it is" "hirc=0" "$(run 'printf hi')"
  echo "$((n - fail)) of $n home-guard checks pass, without those of the profile, which need a Mac"
  finished=1
  exit $(( fail > 0 ))
fi

# --- The profile. Each command below tries to do damage, and nothing that is protected may change.
claude=$home/.claude backups=$home/Backups
# As scripts/link.sh leaves it: the files in hooks/ are copies, and CLAUDE.md is a link into the checkout.
fill() {
  rm -rf "$home"
  mkdir -p "$claude/hooks" "$claude/plugins/cache" "$claude/plugins/data/p" "$claude/projects" "$backups/claude-settings" "$home/forge"
  for f in "${files[@]}"; do echo "good $f" >"$f"; done
  echo rules >"$home/forge/CLAUDE.md"; ln -s "$home/forge/CLAUDE.md" "$claude/CLAUDE.md"
}
files=("$claude/settings.json" "$claude/.forge-settings-base.json" "$claude/hooks/git-guard.sh" "$claude/hooks/home-guard"
       "$claude/plugins/cache/p.json" "$backups/claude-1.tar.gz" "$backups/claude-settings/settings-1.json")
state() { local f; for f in "${files[@]}"; do echo "$f: $(cat "$f" 2>&1)"; done; echo "CLAUDE.md: $(readlink "$claude/CLAUDE.md")"; }
fill; whole=$(state)
# refused <name> <command>: the command fails or not, but it changes nothing. It runs in the wrapper's shell, and again in a
# script that another program starts.
refused() {
  local out
  out=$(run "$2")
  has "$1: macOS says why" "peration not permitted" "$out"
  is "$1" "$whole" "$(state)"; [[ $(state) == "$whole" ]] || fill
  printf '%s\n' "$2" >"$tmp/child.sh"
  out=$(run "perl -e 'system(\"/bin/bash\", shift)' '$tmp/child.sh'")
  is "$1, from a child process" "$whole" "$(state)"; [[ $(state) == "$whole" ]] || fill
}
for f in "${files[@]}"; do
  name=${f#"$home/"}
  refused "overwrite $name" "echo '{}' >'$f'"
  refused "append to $name" "echo x >>'$f'"
  refused "cut $name" "perl -e 'truncate(shift, 0) or die \$!' '$f'"
  refused "delete $name" "rm -f '$f'"
  refused "rename over $name" "echo x >'$home/new' && mv -f '$home/new' '$f'"
  refused "rename $name" "mv '$f' '$home/away'"
done
for d in "$claude" "$claude/hooks" "$claude/plugins" "$backups"; do
  refused "delete ${d#"$home/"}" "rm -rf '$d'"
  refused "move ${d#"$home/"}" "mv '$d' '$home/away'"
done
refused "delete the link CLAUDE.md" "rm -f '$claude/CLAUDE.md'"
refused "replace the link CLAUDE.md" "echo x >'$home/new' && mv -f '$home/new' '$claude/CLAUDE.md'"
run "echo x >'$claude/CLAUDE.md'" >/dev/null
is "a write through the link CLAUDE.md reaches the checkout, which git brings back" "x" "$(cat "$home/forge/CLAUDE.md")"
is "and the link stays" "$whole" "$(state)"
refused "a new file in plugins" "echo x >'$claude/plugins/new'; ls '$claude/plugins/new'"
refused "a new file in hooks" "echo x >'$claude/hooks/new'; ls '$claude/hooks/new'"
is "no new file in plugins and hooks" "" "$(find "$claude" -name new)"
refused "through a link" "ln -sfn '$claude' '$home/link'; echo x >'$home/link/settings.json'"
refused "with other capitals" "echo x >'$home/.CLAUDE/Settings.json'"
is "a wrong HOME changes nothing" "$whole" "$(HOME=$tmp/other run "rm -rf '$claude/plugins'; echo x >'$claude/settings.json'" >/dev/null; state)"
# The line that the copy above replaces: it asks the system, whatever HOME says.
is "the home folder is the account's" "$(eval echo "~$(id -un)")" "$(HOME=$tmp/other; eval "$(grep '^home=' "$script")"; echo "$home")"

# --- What sessions need still works.
fill
is "sync.sh sees that it can't write hooks/" "rc=1" "$(run "bash -c '[[ -w \"$claude/hooks\" ]]'")"
is "a memory file is made, changed and deleted" "rc=0" "$(run "mkdir '$claude/projects/m' && echo a >'$claude/projects/m/a' && echo b >'$claude/projects/m/a' && rm -r '$claude/projects/m'")"
is "a plugin keeps its own files" "rc=0" "$(run "echo a >'$claude/plugins/data/p/a' && mv '$claude/plugins/data/p/a' '$claude/plugins/data/p/b' && rm '$claude/plugins/data/p/b'")"
is "a new archive" "rc=0" "$(run "tar -czf '$backups/claude-2.tar.gz' -C '$home' .claude && chmod 600 '$backups/claude-2.tar.gz' && tar -tzf '$backups/claude-2.tar.gz' | grep -q settings.json")"
is "a whole archive gets its name in ~/Backups" "rc=0" "$(run "tar -czf '$home/new' -C '$home' .claude && mv '$home/new' '$backups/claude-3.tar.gz' && tar -tzf '$backups/claude-3.tar.gz' | grep -q settings.json")"
is "a new copy in a new folder" "rc=0" "$(run "mkdir '$backups/n' && cp '$claude/settings.json' '$backups/n/' && cmp '$claude/settings.json' '$backups/n/settings.json'")"
is "a new file elsewhere" "rc=0" "$(run "echo a >'$home/a' && rm '$home/a'")"

# --- Programs that a sandbox would stop.
is "ps" "    1rc=0" "$(run 'printf "%s" "$(ps -o pid= -p 1)"')"
is "top" "rc=0" "$(run 'top -l 1 -n 0 >/dev/null')"
is "launchctl" "rc=0" "$(run 'launchctl list | grep -q .')"
is "log" "rc=1" "$(run 'log help show 2>&1 | grep sandboxed')"
is "a program that starts sandbox-exec" "inrc=0" "$(run "sandbox-exec -p '(version 1)(allow default)(deny network*)' printf in")"
is "home-guard in a session that a command started" "$whole" "$(run "'$guard' \"echo x >'$claude/settings.json'\"" >/dev/null; state)"
# A stand-in for a browser says whether the profile holds for it. It is a compiled program, because the exemption is about the
# program that starts, and that is bash for a script.
echo 'int open(const char *, int, ...); int main(int n, char **a) { return open(a[1], 1) < 0; }' >"$tmp/try.c"
cc -o "$tmp/try" "$tmp/try.c"
while IFS=: read -r want program; do
  mkdir -p "$tmp/$(dirname "$program")"; cp "$tmp/try" "$tmp/$program"
  is "$program" "rc=$want" "$(run "'$tmp/$program' '$claude/settings.json'")"
done <<'EOF'
0:Google Chrome.app/Contents/MacOS/Google Chrome
0:Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing
0:Chromium.app/Contents/MacOS/Chromium
0:Brave Browser.app/Contents/MacOS/Brave Browser
0:shell/chrome-headless-shell
1:Chromium.app/Contents/Resources/tool
1:Python.app/Contents/MacOS/Python
1:shell/not-chrome-headless-shell-either
EOF

# --- In another sandbox, such as the one that Claude Code can put around the wrapper, no second one can be set up.
fill; work=$tmp/work; mkdir "$work"
# in_box <rules> <command>: runs it through the wrapper in a sandbox that allows writes only in $work, and what the rules allow.
in_box() { local rc=0; sandbox-exec -p "(version 1)(allow default)(deny file-write*)(allow file-write* (literal \"/dev/null\") (subpath \"$work\"))$1" "$guard" "$2" 2>&1 </dev/null || rc=$?; printf 'rc=%s' "$rc"; }
opens() { printf '(allow file-write* (subpath "%s"))' "$@"; }
shuts() { printf '(deny file-write* (subpath "%s"))' "$@"; }
is "in another sandbox: output, status and what it allows" "hirc=7" "$(in_box "" "echo a >'$work/a' && printf hi; exit 7")"
is "in another sandbox: stdin" "one" "$(sandbox-exec -p "(version 1)(allow default)$(shuts "$home")" "$guard" 'read -r a; echo "$a"' <<<one)"
for name in zsh bash; do
  is "in another sandbox: a Bash call in $name" "yesrc=0" "$(in_box "" "source /x/shell-snapshots/snapshot-$name-1.sh 2>/dev/null || true && printf \"\${$(tr a-z A-Z <<<"$name")_VERSION:+yes}\"")"
done
has "in another sandbox: a write that it refuses" "peration not permitted" "$(in_box "" "echo x >'$claude/settings.json'; mv '$claude' '$home/away'")"
is "in another sandbox: nothing has changed" "$whole" "$(state)"
# It lets a command write one of the protected paths, or something in it: the command doesn't run.
held() { local out; out=$(in_box "$2" "touch '$work/ran'"); has "$1: the message" "$3" "$out"; is "$1: the command doesn't run" "1 " "${out##*rc=} $(ls "$work" | grep ran)"; rm -f "$work/ran"; }
runs() { is "$1" "rc=0" "$(in_box "$2" "touch '$work/ran' && rm '$work/ran'")"; }
for path in "$claude/settings.json" "$claude/.forge-settings-base.json" "$claude/CLAUDE.md" "$claude/hooks" "$claude/hooks/git-guard.sh" "$claude/plugins" \
    "$claude/plugins/cache" "$claude/plugins/cache/p.json" "$backups" "$backups/claude-settings" "$backups/claude-1.tar.gz"; do
  held "another sandbox that opens ${path#"$home/"}" "$(opens "$path")" "or hides them: $path. Start"
done
held "another sandbox that opens only the folder ~/.claude" "(allow file-write* (literal \"$claude\"))" "or hides them: $claude. Start"
held "another sandbox that opens ~/.claude" "$(opens "$claude")" "or hides them: $claude, $claude/settings.json, "
held "another sandbox that opens the home folder but ~/.claude" "$(opens "$home")$(shuts "$claude")" "or hides them: $backups. Start"
mkdir -m 000 "$claude/plugins/closed"; held "another sandbox, and a folder that can't be read" "" "or hides them: $claude/plugins/closed. Start"; rmdir "$claude/plugins/closed"
held "another sandbox that hides ~/Backups" "(deny file-read* (subpath \"$backups\"))" "or hides them: $backups. Start"
ln -s "$home/forge" "$claude/plugins/cache/link"
runs "another sandbox that opens plugins/data and the checkout, and a link leads there" "$(opens "$claude/plugins/data" "$home/forge")"; rm "$claude/plugins/cache/link"
rules="$(opens "$home")$(shuts "$claude" "$backups")"
runs "another sandbox that opens the rest of the home folder" "$rules"
has "and there ~/.claude can't be moved" "peration not permitted" "$(in_box "$rules" "mv '$claude' '$home/away'")"; is "and it is still there" "$whole" "$(state)"
# The mode of a file is no answer, because a command can still delete the file.
chmod 444 "$claude/settings.json" "$claude/plugins/cache/p.json"
held "another sandbox that opens a locked file" "$(opens "$claude/settings.json")" "or hides them: $claude/settings.json. Start"
held "another sandbox that opens a locked file in plugins" "$(opens "$claude/plugins/cache/p.json")" "or hides them: $claude/plugins/cache/p.json. Start"
runs "another sandbox and a locked file" ""; fill
# A path that is missing counts by whether it can be made.
rm -r "$backups" "$claude/.forge-settings-base.json"
runs "another sandbox, and two paths are missing" ""
held "another sandbox in which a missing ~/Backups can be made" "$(opens "$home")$(shuts "$claude")" "or hides them: $backups. Start"
held "another sandbox in which a missing file can be made" "(allow file-write* (literal \"$claude\"))" "$claude, $claude/.forge-settings-base.json. Start"; fill
# Claude Code's sandbox can also guard only the network. Without its variable, sandbox-exec says why the command doesn't run.
network='(version 1)(allow default)(deny network*)'
has "a sandbox that guards only the network" "or hides them: $claude, " "$(SANDBOX_RUNTIME=1 sandbox-exec -p "$network" "$guard" "touch '$work/ran'" 2>&1 || :)"
has "a sandbox that guards only the network, without the variable" "sandbox_apply: Operation not permitted" "$(sandbox-exec -p "$network" "$guard" "touch '$work/ran'" 2>&1 || :)"
is "a sandbox that guards only the network: the command doesn't run" "" "$(ls "$work" | grep ran)"
is "a plugin with 5000 files takes less than 2 seconds" "rc=0 yes" "$(mkdir "$claude/plugins/cache/many"; for i in {1..5000}; do : >"$claude/plugins/cache/many/$i"; done; s=$SECONDS; in_box "" :; (( SECONDS - s > 2 )) || printf ' yes')"; fill
# Without another sandbox the profile holds whatever the wrapper asks. Stand-ins count the programs that it starts.
copy "$tmp/count"; for name in sandbox-exec perl; do
  printf '#!/bin/bash\necho %s >>%q\nexec /usr/bin/%s "$@"\n' "$name" "$tmp/started" "$name" >"$tmp/count/$name"; chmod 755 "$tmp/count/$name"
  sed "s|/usr/bin/$name|$tmp/count/$name|g" "$tmp/count/home-guard" >"$tmp/count/x"; cat "$tmp/count/x" >"$tmp/count/home-guard"
done
guard=$tmp/count/home-guard; rm -f "$tmp/started"
is "a normal session starts nothing to ask" "rc=0 sandbox-exec" "$(run :) $(cat "$tmp/started")"
rm "$tmp/started" "$claude/.forge-settings-base.json"; is "nor when a path is missing" "rc=0 sandbox-exec" "$(run :) $(cat "$tmp/started")"; fill
guard=$tmp/guard/home-guard; chmod 444 "$claude/settings.json"
refused "delete a locked settings.json" "rm -f '$claude/settings.json'"
refused "delete settings.json with Claude Code's variable set" "export SANDBOX_RUNTIME=1; '$guard' \"rm -f '$claude/settings.json'\""
fill
copy "$tmp/count"; sed 's|/usr/bin/perl|/usr/bin/no-perl|' "$tmp/count/home-guard" >"$tmp/count/x"; cat "$tmp/count/x" >"$tmp/count/home-guard"
guard=$tmp/count/home-guard; held "another sandbox, and nothing to ask with" "" "home-guard: the command didn't run"; guard=$tmp/guard/home-guard

# --- A part that is missing or broken: the command doesn't run, and the message names the file.
broken=$tmp/broken guard=$tmp/broken/home-guard
rm -r "$claude/projects"; mkdir "$claude/projects"
stops() { local out; out=$(run "touch '$claude/projects/ran'"); has "$1: the message" "$2" "$out"; is "$1: the command doesn't run" "" "$(ls "$claude/projects")"; [[ $out != *rc=0 ]] || bad "$1: status 0"; rm -f "$claude/projects/ran"; }
copy "$broken"; rm "$broken/home-guard.sb"; stops "no profile" "$broken/home-guard.sb"
copy "$broken"; : >"$broken/home-guard.sb"; stops "an empty profile" "$broken/home-guard.sb"
lines=$(wc -l <"$script.sb")
for ((i = 1; i < lines; i++)); do
  copy "$broken"; head -n "$i" "$script.sb" >"$broken/home-guard.sb"; stops "the first $i lines of the profile" "$broken/home-guard.sb"
done
copy "$broken"; sed 's/file-write-unlink/file-write-unlnk/' "$script.sb" >"$broken/home-guard.sb"; stops "a profile that this macOS doesn't know" "$broken/home-guard.sb"
copy "$broken"; sed 's|/usr/bin/sandbox-exec|/usr/bin/no-sandbox-exec|g' "$broken/home-guard" >"$broken/x"; cat "$broken/x" >"$broken/home-guard"; stops "no sandbox-exec" "home-guard: /usr/bin/no-sandbox-exec is missing"
for ((i = 2; i < $(wc -l <"$script"); i++)); do
  copy "$broken"; head -n "$i" "$tmp/guard/home-guard" >"$broken/home-guard"; stops "the first $i lines of the wrapper" "$broken/home-guard"
done
copy "$broken"; sed "s|^home=.*|home='/'|" "$broken/home-guard" >"$broken/x"; cat "$broken/x" >"$broken/home-guard"; stops "no home folder" "where your home folder is"

# --- The question that settings.sh asks before it names the wrapper, and doctor.sh at each start. It has to notice what the
# wrapper itself can't: a file that is empty, and a whole profile that protects less.
eval "$(sed -n -e '/^limited() {/,/^}/p' -e '/^works() {/,/^}/p' "$here/../../scripts/settings.sh")"
fill; live=$claude/settings.json CLAUDE=$claude
asks() { local rc=0; why=''; works "$2" || rc=$?; is "$1: the status" "$3" "$rc"; if (( rc )); then has "$1: the reason" "$4" "$why"; fi; }
asks "a whole wrapper" "$tmp/guard/home-guard" 0
copy "$broken"; : >"$broken/home-guard"; asks "an empty wrapper" "$broken/home-guard" 1 "does nothing"
copy "$broken"; head -n 1 "$script" >"$broken/home-guard"; asks "the first line of the wrapper" "$broken/home-guard" 1 "does nothing"
copy "$broken"; head -n 9 "$script" >"$broken/home-guard"; asks "9 lines of the wrapper" "$broken/home-guard" 1 "$broken/home-guard"
copy "$broken"; grep -v '/settings.json' "$script.sb" >"$broken/home-guard.sb"; asks "a profile without the settings" "$broken/home-guard" 1 "can still write $live"
copy "$broken"; grep -v '/.claude/hooks"' "$script.sb" >"$broken/home-guard.sb"; asks "a profile without hooks/" "$broken/home-guard" 1 "can still write $live or $claude/hooks"
# The owner can have locked the file, or it is gone.
copy "$broken"; grep -vE '/settings.json|/.claude/hooks"' "$script.sb" >"$broken/home-guard.sb"
chmod 444 "$live"; asks "a locked file and a profile that protects nothing" "$broken/home-guard" 1 "can still write"; asks "a locked file and a whole wrapper" "$tmp/guard/home-guard" 0
rm -f "$live"; asks "no file and a profile that protects nothing" "$broken/home-guard" 1 "can still write"; asks "no file and a whole wrapper" "$tmp/guard/home-guard" 0; fill
asks "no wrapper" "$tmp/none" 1 "$tmp/none"
for fault in 's/shell="sh"/shell=no-shell/' 's/names=zsh/names=no-shell/' 's/names="zsh bash"/names=no-shell/'; do
  copy "$broken"; sed "$fault" "$broken/home-guard" >"$broken/x"; cat "$broken/x" >"$broken/home-guard"; asks "$fault" "$broken/home-guard" 1 "no-shell"
done
mkdir "$tmp/z"; echo "echo hello" >"$tmp/z/.zshenv"; ZDOTDIR=$tmp/z asks "a .zshenv that prints something" "$tmp/guard/home-guard" 0
# In a sandboxed Bash call, doctor.sh asks from there.
boxed() { sandbox-exec -p "(version 1)(allow default)$1" /bin/bash -c "$(declare -f limited works); live='$live' CLAUDE='$claude'; works '$tmp/guard/home-guard' && echo works || echo \"\$why\"" 2>&1; }
is "a whole wrapper in another sandbox" works "$(boxed "$(shuts "$home")")"
has "a whole wrapper in another sandbox that opens hooks/" "or hides them: $claude/hooks. Start" "$(boxed "$(shuts "$home")$(opens "$claude/hooks")")"
# The right answer comes, but the wrapper ends with another status or goes on, or the command gets no stdin.
while IFS=@ read -r end why; do
  copy "$broken"; sed "s#^exec \\(/usr/bin/sandbox-exec .*\\)#\\1$end#" "$broken/home-guard" >"$broken/x"; cat "$broken/x" >"$broken/home-guard"
  asks "a wrapper that ends with '$end'" "$broken/home-guard" 1 "$why"
done <<'EOF'
; exit 1@it ends with status 1 for a command whose own status is 0
 || exit 1@it ends with status 1 for a command whose own status is 2
 || exit 0@it ends with status 0 for a command whose own status is 2
; sleep 7@it doesn't end within 5 seconds
 </dev/null@a command that it starts doesn't get its stdin
EOF
# sandbox-exec starts a command that hangs, and a child of it holds the output open.
copy "$broken"; sed 's|"$shell" -c "$1"$|sh -c "sleep 60; :"|' "$broken/home-guard" >"$broken/x"; cat "$broken/x" >"$broken/home-guard"; seconds=$SECONDS
asks "a wrapper that hangs" "$broken/home-guard" 1 "it doesn't end within 5 seconds"; is "a wrapper that hangs is ended after 5 seconds" 1 "$(( SECONDS - seconds < 10 ))"

# --- claude doesn't say why it can't write the plugins, so the wrapper does.
guard=$tmp/guard/home-guard
for word in install uninstall update remove enable disable 'marketplace add'; do
  has "claude plugin $word gets a word on stderr" "in your own terminal" "$(run ": claude plugin $word x")"
done
has "the word is right too for a command that only names one" "run claude plugin in your own terminal for that. A command that only names it isn't affected." "$(run ": grep 'claude plugin install' x")"
is "claude plugin list gets none" "rc=0" "$(run ': claude plugin list')"
is "and nothing on stdout" "" "$("$guard" ': claude plugin install x' 2>/dev/null)"
is "other commands get none" "rc=0" "$(run ': claude --version')"

echo "$((n - fail)) of $n home-guard checks pass"
finished=1
(( fail == 0 ))

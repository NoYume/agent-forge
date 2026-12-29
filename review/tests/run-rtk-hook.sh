#!/usr/bin/env bash
# Tests for scripts/rtk-hook.sh and for its hook in settings/claude.json. rtk is a stub that gives the answer of
# each case, so rtk itself isn't needed. The texts are only compared, and none of them runs.
# RTK_HOOK picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
script=${RTK_HOOK:-$here/../../scripts/rtk-hook.sh}
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

mkdir "$tmp/bin"
cat >"$tmp/bin/rtk" <<'EOF'
#!/usr/bin/env bash
echo "$*" >"$STUB_DIR/args"
cat >"$STUB_DIR/seen"
[[ ! -f $STUB_DIR/slow ]] || exec sleep 20
cat "$STUB_DIR/answer"
[[ ! -f $STUB_DIR/noise ]] || cat "$STUB_DIR/noise" >&2
exit "$(cat "$STUB_DIR/status")"
EOF
chmod +x "$tmp/bin/rtk"

fail=0; n=0
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || { fail=$((fail + 1)); printf 'FAIL  %s  [%s]\n' "$name" "$(head -c 300 "$tmp/out" 2>/dev/null)"; }; }

# case_of <old> <new>: what Claude Code sends for the old text, and rtk's answer with the new one.
case_of() {
  rm -f "$tmp/slow" "$tmp/noise"; echo 0 >"$tmp/status"
  printf '%s' "$1" | jq -Rs '{session_id: "s", hook_event_name: "PreToolUse", tool_name: "Bash",
    tool_input: {command: ., description: "It'"'"'s \"a\" \\ test", timeout: 9000}}' >"$tmp/in"
  jq --rawfile new <(printf '%s' "$2") '{hookSpecificOutput: {hookEventName: "PreToolUse",
    permissionDecisionReason: "RTK auto-rewrite", updatedInput: (.tool_input | .command = $new)}}' "$tmp/in" >"$tmp/answer"
}
# change <filter>: changes rtk's answer.
change() { jq "$1" "$tmp/answer" >"$tmp/changed"; mv "${tmp:?}/changed" "${tmp:?}/answer"; }
run() {
  rc=0; SECONDS=0
  PATH="${path:-$tmp/bin:$PATH}" STUB_DIR=$tmp "$script" <"$tmp/in" >"$tmp/out" 2>"$tmp/err" || rc=$?
  took=$SECONDS
}
quiet() { check "$1: exit 0" test "$rc" -eq 0; check "$1: nothing on stderr" test ! -s "$tmp/err"; }
same_json() { [[ -s $1 && $(jq -S . "$1") == "$(jq -S . "$2")" ]]; }
passed() { quiet "$1"; check "$1: rtk's answer" same_json "$tmp/out" "$tmp/answer"; }
dropped() { quiet "$1"; check "$1: no answer" test ! -s "$tmp/out"; }
# keeps, drops <name> <old> <new>
keeps() { case_of "$2" "$3"; run; passed "$1"; }
drops() { case_of "$2" "$3"; run; dropped "$1"; }
# turns <name> <old> <rtk's new text> <the text that is passed on>
turns() { case_of "$2" "$3"; run; case_of "$2" "$4"; passed "$1"; }

nl=$'\n'

# rtk in front of a command, and nothing else.
keeps "one command" 'git log' 'rtk git log'
check "one command: rtk is asked as its hook" test "$(cat "$tmp/args")" = "hook claude"
check "one command: rtk sees what Claude Code sent" same_json "$tmp/seen" "$tmp/in"
keeps "each separator" "ls;ls && ls||ls & a | grep x${nl}  ls" "rtk ls;rtk ls && rtk ls||rtk ls & a | rtk grep x${nl}  rtk ls"
keeps "only one of two" 'cp a b; ls' 'cp a b; rtk ls'
keeps "the path of a program" '/opt/x-1/bin/jq . a; ~/bin/jq . b' 'rtk /opt/x-1/bin/jq . a; rtk ~/bin/jq . b'
keeps "a word that ends the command" 'ls;ls>/dev/null' 'rtk ls;rtk ls>/dev/null'
keeps "an assignment that stays one" 'P=/a/b; ls $P' 'P=/a/b; rtk ls $P'
keeps "quotes in front" "echo 'a; b' \"it's; \\\"x\\\" \$P\"; ls" "echo 'a; b' \"it's; \\\"x\\\" \$P\"; rtk ls"
keeps "a value in quotes" 'echo "${P:-a; b} ${#P} $P"; ls' 'echo "${P:-a; b} ${#P} $P"; rtk ls'
keeps "a comment in front" "# don't${nl}ls # it's${nl}ls;# a#b" "# don't${nl}rtk ls # it's${nl}rtk ls;# a#b"
keeps "a loop" 'for i in 1; do echo; ls; done || ls' 'for i in 1; do echo; rtk ls; done || rtk ls'
keeps "words like function and alias" 'ls functions; ls alias; ls my.alias-1' 'rtk ls functions; rtk ls alias; rtk ls my.alias-1'

# rtk in front of an assignment: the variable stays empty.
drops "an assignment" 'P=/a/task-x; cp -R $P/. .' 'rtk P=/a/task-x; cp -R $P/. .'
drops "an assignment in double quotes" 'P="/a/jq-x" && cp $P/y .' 'rtk P="/a/jq-x" && cp $P/y .'
drops "an assignment in single quotes" "P='/a/jq-x'; ls" "rtk P='/a/jq-x'; rtk ls"
drops "an assignment behind ;" 'ls; P=/a/jq-x; ls' 'rtk ls; rtk P=/a/jq-x; rtk ls'
drops "an assignment behind &&" 'ls && P=/a/jq-x' 'rtk ls && rtk P=/a/jq-x'
drops "an assignment on the next line" "set -e${nl}P=/a/task-x${nl}cp \$P/x ." "set -e${nl}rtk P=/a/task-x${nl}cp \$P/x ."
drops "an assignment behind then" 'if ls; then P=/a/jq-x; fi' 'if ls; then rtk P=/a/jq-x; fi'
drops "an assignment behind (" '(P=/a/jq-x; cp $P/x .)' '(rtk P=/a/jq-x; cp $P/x .)'
drops "rtk in front of (" '(P=/a/jq-x; cp $P/x .)' 'rtk (P=/a/jq-x; cp $P/x .)'
drops "two assignments in a row" 'P=/a/jq-x Q=/b/jq-y; ls' 'rtk P=/a/jq-x Q=/b/jq-y; ls'
drops "the second assignment" 'P=1 Q=/b/jq-y; ls' 'P=1 rtk Q=/b/jq-y; ls'
drops "an assignment behind export" 'export P=/a/jq-x; ls' 'export rtk P=/a/jq-x; ls'
drops "an assignment that appends" 'P+=/a/jq-x; ls' 'rtk P+=/a/jq-x; ls'
drops "an assignment to an element" 'P[1]=/a/jq-x; ls' 'rtk P[1]=/a/jq-x; ls'
drops "an assignment with a variable" 'P=$H/jq-x; ls' 'rtk P=$H/jq-x; ls'
drops "one good word and one bad" 'ls; P=/a/jq-x' 'rtk ls; rtk P=/a/jq-x'

# rtk where no command starts.
drops "a list" 'T=(x git log); ls' 'T=(x rtk git log); ls'
drops "a list over two lines" "T=(x${nl}git log)" "T=(x${nl}rtk git log)"
drops "a default value" 'P=${X:-a; ls b}' 'P=${X:-a; rtk ls b}'
drops "a condition" '[[ $a == x || /y/jq-z == $b ]]' '[[ $a == x || rtk /y/jq-z == $b ]]'
drops "a sum" '(( a || make ))' '(( a || rtk make ))'
drops "a case pattern" 'case x in a) echo;; b/jq) ls;; esac' 'case x in a) echo;; rtk b/jq) ls;; esac'
drops "a function" 'jq () { cat x; }; jq .' 'rtk jq () { cat x; }; jq .'
drops "a heredoc" "cat <<X${nl}ls${nl}X" "cat <<X${nl}rtk ls${nl}X"
drops "single quotes" "echo 'a; ls b'" "echo 'a; rtk ls b'"
drops "double quotes" 'echo "a; ls b"' 'echo "a; rtk ls b"'
drops "double quotes around an escaped one" 'echo "a \"; ls b"' 'echo "a \"; rtk ls b"'
drops "quotes around a command" 'echo "$(echo "a; ls b")"' 'echo "$(echo "a; rtk ls b")"'
drops "quotes around backticks" 'echo "`echo "a; ls b"`"' 'echo "`echo "a; rtk ls b"`"'
drops "backticks" 'echo `a; ls b`' 'echo `a; rtk ls b`'
drops "quotes that know escapes" "echo \$'a\\'; ls b; \\'c'" "echo \$'a\\'; rtk ls b; \\'c'"
drops "a single quote that stays open" "echo 'a${nl}ls b" "echo 'a${nl}rtk ls b"
drops "a double quote that stays open" "echo \"a${nl}ls b" "echo \"a${nl}rtk ls b"
drops "quotes in a value in quotes" 'echo "${x:-"a; ls b"}"' 'echo "${x:-"a; rtk ls b"}"'
drops "quotes behind a value in a value" 'echo "${x:-${y}"a; ls b"}"' 'echo "${x:-${y}"a; rtk ls b"}"'
drops "a quoted bracket in a value in quotes" 'echo "${x:-"}"}" "a; ls b" # "' 'echo "${x:-"}"}" "a; rtk ls b" # "'
drops "an escaped bracket in a value in quotes" 'echo "${x//\}/"a; ls b"}"' 'echo "${x//\}/"a; rtk ls b"}"'
drops "an escaped bracket in a default value in quotes" 'echo "${x:-\}"a; ls b"}"' 'echo "${x:-\}"a; rtk ls b"}"'
drops "quotes around a command in a value" 'echo "${x:-$(echo "a; ls b")}"' 'echo "${x:-$(echo "a; rtk ls b")}"'
drops "an escaped quote outside quotes" "echo \\' \"it's; ls b\"'\"'\\'" "echo \\' \"it's; rtk ls b\"'\"'\\'"
drops "a comment" 'ls # a; ls b' 'rtk ls # a; rtk ls b'
drops "a comment right behind ;" "ls;# don't${nl}echo 'a; ls b' # it's" "ls;# don't${nl}echo 'a; rtk ls b' # it's"
drops "a comment right behind |" "ls |# don't${nl}echo 'a; ls b' # it's" "ls |# don't${nl}echo 'a; rtk ls b' # it's"
drops "a comment right behind &" "ls &# don't${nl}echo 'a; ls b' # it's" "ls &# don't${nl}echo 'a; rtk ls b' # it's"
drops "a # that starts no comment" "echo a#'x${nl}ls b' # it's" "echo a#'x${nl}rtk ls b' # it's"
drops "an argument" 'echo ls' 'echo rtk ls'
drops "an argument behind quotes" "echo 'x' ls" "echo 'x' rtk ls"
drops "a redirect to a file" 'ls >& jq x' 'ls >& rtk jq x'
drops "a redirect from a file" 'ls <& jq x' 'ls <& rtk jq x'
drops "a redirect that overwrites" 'ls >| jq' 'ls >| rtk jq'
drops "a function of the text" 'function ls { cat x; }; ls' 'function ls { cat x; }; rtk ls'
drops "an alias of the text" "alias ls='ls -a'${nl}ls" "alias ls='ls -a'${nl}rtk ls"

# rtk's output is for Claude, so an rtk stays only where nothing else reads it.
keeps "errors that go elsewhere" 'ls 2>&1; ls 2>/dev/null && ls >&2 || ls 1>&2 & ls 2>> /dev/null' 'rtk ls 2>&1; rtk ls 2>/dev/null && rtk ls >&2 || rtk ls 1>&2 & rtk ls 2>> /dev/null'
keeps "output that nobody reads" 'ls >/dev/null 2>&1 && a; ls &>/dev/null; ls>/dev/null' 'rtk ls >/dev/null 2>&1 && a; rtk ls &>/dev/null; rtk ls>/dev/null'
keeps "input from a file" 'jq . <a; jq . <"b;c" <&3' 'rtk jq . <a; rtk jq . <"b;c" <&3'
keeps "separators in quotes" "ls 'a>b' \"c;\\\"|d\"" "rtk ls 'a>b' \"c;\\\"|d\""
keeps "a comment behind the command" "ls 'a' # it's > b | c${nl}ls # d > e" "rtk ls 'a' # it's > b | c${nl}rtk ls # d > e"
keeps "head and cat" 'git log | head -5 | cat; ls 2>&1 | cat -n 2>/dev/null; ls | head -n 5 2>&1 || ls | head -c100 # a' 'rtk git log | head -5 | cat; rtk ls 2>&1 | cat -n 2>/dev/null; rtk ls | head -n 5 2>&1 || rtk ls | head -c100 # a'
keeps "head on the next line" "ls |${nl}  head${nl}ls | cat&" "rtk ls |${nl}  head${nl}rtk ls | cat&"
keeps "tail and a file for another command" 'ls; tail -1 a; ls || tail b; ls & tail c; a >b; a | tail' 'rtk ls; tail -1 a; rtk ls || tail b; rtk ls & tail c; a >b; a | tail'
for to in '>b' '> b' '>>b' '2>b' '1>b' '&>b' '&>>b' '>|b' '>&b' '>&3' '>&2.b' '>/dev/null.b' '>"/dev/null"b' '<>b' '2>&1 >b' \
  '| sort' '| xargs rm' '| tee b' '|& cat' '| cat >b' '| cat - b' '| cat b' '| head -5 >b' '| head -5 | sort' '| head -n -1' '| headx' \
  '| tail' '| tail -1' '|tail -1' '2>&1 | tail -1' "|${nl}  tail -1" '| head -5 | tail -1' '| LC_ALL=C tail -1' '| /usr/bin/tail -1' '| command tail -1' '| { tail -1; }'; do
  drops "ls $to" "ls; ls a $to" "rtk ls; rtk ls a $to"
done
drops "a pipe behind a quoted |" "grep 'a|b' c | sort" "rtk grep 'a|b' c | sort"
drops "a pipe behind a | in double quotes" 'grep "a\"|b" c | sort' 'rtk grep "a\"|b" c | sort'
drops "a pipe behind a # that starts no comment" 'ls a#b | sort' 'rtk ls a#b | sort'
drops "a file behind quotes" "ls 'a' \"b\" >c" "rtk ls 'a' \"b\" >c"

# The same goes for the end of a loop, an if or a group. A case always has a closing bracket.
for to in '>b' '>> b' '&>b' '>&3' '1>b' '2>&1 >b' '| sort' '|& sort' '2>&1 | xargs rm' '>&2 | sort' '&>/dev/null | sort' '<&3 | sort' '<"x;y" | sort' '| head'; do
  drops "done $to" "for d in a; do echo; ls \$d; done $to; c" "for d in a; do echo; rtk ls \$d; done $to; c"
done
drops "a condition that goes to a file" 'if a; then b; ls; fi >c; d <c' 'if a; then b; rtk ls; fi >c; d <c'
drops "a condition in front of a pipe" 'if a; then b; ls; fi 2>/dev/null | sort' 'if a; then b; rtk ls; fi 2>/dev/null | sort'
drops "a group that goes to a file" '{ echo; ls; } >c; d <c' '{ echo; rtk ls; } >c; d <c'
drops "a group in front of a pipe" '{ echo; ls; } | sort' '{ echo; rtk ls; } | sort'
drops "a loop in a loop" 'for a in b; do for c in d; do ls; done done >e' 'for a in b; do for c in d; do rtk ls; done done >e'
drops "a case that goes to a file" 'case a in a) b; ls;; esac >c' 'case a in a) b; rtk ls;; esac >c'
keeps "a block with other redirects" 'while a; do b; ls; done <"x;y" 2>/dev/null; if a; then b; ls; fi 2>&1 && { b; ls; } & ls' 'while a; do b; rtk ls; done <"x;y" 2>/dev/null; if a; then b; rtk ls; fi 2>&1 && { b; rtk ls; } & rtk ls'
keeps "a pipe behind the next command" "{ a; ls; } 2>&1; ls | cat; { a; } & ls | cat; { a; }${nl}ls | cat" "{ a; rtk ls; } 2>&1; rtk ls | cat; { a; } & rtk ls | cat; { a; }${nl}rtk ls | cat"

# exec sends the output of all that follows to a file, and coproc keeps it from Claude.
drops "exec with a file" 'exec >b; ls' 'exec >b; rtk ls'
drops "exec with a file on its line" "exec >> b${nl}ls" "exec >> b${nl}rtk ls"
drops "exec with another stream" 'exec 1>&3; ls' 'exec 1>&3; rtk ls'
keeps "exec for errors, and as an argument" 'exec 2>/dev/null; docker exec a b; ls' 'exec 2>/dev/null; docker exec a b; rtk ls'
drops "coproc" 'coproc { echo; ls; }' 'coproc { echo; rtk ls; }'

# rtk find ends with 0 when the folder is missing, and rtk diff looks for a file with the name -.
keeps "words like find and diff" 'findmnt; ls find; diff a-b c/- --x -u' 'rtk findmnt; rtk ls find; rtk diff a-b c/- --x -u'
keeps "a - for the next command" "diff a b; cat -; diff a b & cat -; diff a b${nl}cat -" "rtk diff a b; cat -; rtk diff a b & cat -; rtk diff a b${nl}cat -"
drops "find" 'find x -name y && ls' 'rtk find x -name y && rtk ls'
drops "diff with a -" 'diff - a; ls' 'rtk diff - a; rtk ls'
drops "diff with a - at the end" "diff 'a;b' -" "rtk diff 'a;b' -"
drops "diff with a - in double quotes" 'diff "-" a' 'rtk diff "-" a'
drops "diff with a - in single quotes" "diff a '-'; ls" "rtk diff a '-'; rtk ls"
drops "diff with a - in front of a redirect" 'diff a -<b' 'rtk diff a -<b'

# Any other change of the text.
drops "a joined line" "ls a\\${nl}b" 'rtk ls a b'
drops "a joined line in quotes" "echo 'x \\${nl}  y'; ls" "echo 'x y'; rtk ls"
drops "a joined comment" "# x \\${nl}ls; ls" '# x ls; rtk ls'
drops "lost blanks" 'ls  -l' 'rtk ls -l'
drops "a lost line end" "ls${nl}" 'rtk ls'
drops "another program" 'yadm status' 'rtk git status'
drops "another program behind npx" 'npx tsc' 'rtk tsc'
drops "other options" 'head -5 a' 'rtk read a --head-lines 5'
drops "rtk alone" 'ls' 'rtk '
drops "an rtk of Claude's that is gone" 'rtk proxy ls; ls' 'proxy ls; rtk ls'
drops "no change" 'rtk ls; ls' 'rtk ls; ls'

# rtk read saves nothing and doesn't know all that cat does, so cat stays cat.
for args in ' a.txt' ' a-1 ~/b $P/c *.d "e f"' ' -n a' ' a -n' ' $file' '' ' *.d' ' 2>/dev/null *.d' ' 2>&1' ' a >b -n' ' a >b' ' a | sort' ' a | tail -1' ' <a'; do
  turns "cat$args" "git log; cat$args; ls" "rtk git log; rtk read$args; rtk ls" "rtk git log; cat$args; rtk ls"
done
turns "cat at both ends" "cat a${nl}ls && cat" "rtk read a${nl}rtk ls && rtk read" "cat a${nl}rtk ls && cat"
turns "cat behind another word" 'time cat a; if b; then cat c; fi; ls' 'time rtk read a; if b; then rtk read c; fi; rtk ls' 'time cat a; if b; then cat c; fi; rtk ls'
turns "cat in a loop" 'for i in a; do b; cat $i; done; ls' 'for i in a; do b; rtk read $i; done; rtk ls' 'for i in a; do b; cat $i; done; rtk ls'
drops "only cat" 'cat a' 'rtk read a'
drops "cat beside a command without an rtk" 'cat a | sort; b' 'rtk read a | sort; b'
drops "cat beside an assignment" 'P=/a/jq-x; cat $P' 'rtk P=/a/jq-x; rtk read $P'
drops "rtk read that Claude wrote" 'rtk read a; ls' 'rtk read a; rtk ls'
keeps "rtk read in quotes" "echo 'a; rtk read b' \"c; rtk read d\"; ls" "echo 'a; rtk read b' \"c; rtk read d\"; rtk ls"
keeps "a program with a name like read" 'readlink a; ls' 'rtk readlink a; rtk ls'
drops "rtk read for another program" 'less a; ls' 'rtk read a; rtk ls'
drops "cat to read without rtk" 'cat a; ls' 'read a; rtk ls'
drops "cat with options of rtk" 'cat a; ls' 'rtk read a --plain; rtk ls'

# What stands beside the text in rtk's answer.
case_of 'git log' 'rtk git log'; change '.hookSpecificOutput.permissionDecision = "allow"'; run
passed "an approval"
case_of 'cat a; ls' 'rtk read a; rtk ls'; change '.hookSpecificOutput.permissionDecision = "allow"'; run
change '.hookSpecificOutput.updatedInput.command = "cat a; rtk ls"'; passed "an approval of a text with cat"
case_of 'P=/a/jq-x; ls' 'rtk P=/a/jq-x; ls'; change '.hookSpecificOutput.permissionDecision = "allow"'; run
dropped "an approval of a text that is dropped"
case_of 'ls' 'rtk ls'; change '.hookSpecificOutput.updatedInput |= {command}'; run
dropped "an answer without the call's other settings"
case_of 'ls' 'rtk ls'; change '.hookSpecificOutput |= (.permissionDecision = "deny" | del(.updatedInput))'; run
dropped "a refusal"
case_of 'ls' 'rtk ls'; echo '[rtk] a note' >"$tmp/noise"; run
passed "a note on stderr"

# Answers that can't be used, and tools that are missing.
for answer in '' ' ' 'not json' '{"hookSpecificOutput":' '[]' 'null' '7' '{}' '{"hookSpecificOutput":{"updatedInput":{"command":7}}}'; do
  case_of 'ls' 'rtk ls'; printf '%s' "$answer" >"$tmp/answer"; run; dropped "the answer '$answer'"
done
case_of 'ls' 'rtk ls'; cat "$tmp/answer" "$tmp/answer" >"$tmp/two"; mv "${tmp:?}/two" "${tmp:?}/answer"; run; dropped "two answers"
for status in 1 2 101; do case_of 'ls' 'rtk ls'; echo "$status" >"$tmp/status"; run; dropped "status $status"; done
for in in '' 'not json' '{}' '{"tool_input":{"command":7}}'; do
  case_of 'ls' 'rtk ls'; printf '%s' "$in" >"$tmp/in"; run; dropped "the input '$in'"
done

case_of 'ls' 'rtk ls'; : >"$tmp/slow"; run; dropped "rtk hangs"
check "rtk hangs: done within seven seconds" test "$took" -le 7

mkdir "$tmp/tools" "$tmp/nojq"
for tool in bash cat perl; do ln -s "$(command -v "$tool")" "$tmp/tools/$tool"; ln -s "$(command -v "$tool")" "$tmp/nojq/$tool"; done
ln -s "$(command -v jq)" "$tmp/tools/jq"; ln -s "$tmp/bin/rtk" "$tmp/nojq/rtk"
case_of 'ls' 'rtk ls'; path=$tmp/tools run; dropped "no rtk"
case_of 'ls' 'rtk ls'; path=$tmp/nojq run; dropped "no jq"

# Quotes and commands in turn, up to the longest text that the script reads and beyond it.
long() { printf "echo \"it's; %0100d\"; $1\n" $(seq "$2"); }
keeps "a long command" "$(long 'ls a' 75)" "$(long 'rtk ls a' 75)"
check "a long command: done within two seconds" test "$took" -le 2
drops "a long command that ends in an assignment" "$(long 'ls a' 75)${nl}P=/a/jq" "$(long 'rtk ls a' 75)${nl}rtk P=/a/jq"
drops "a very long command" "$(long 'ls a' 7500)" "$(long 'rtk ls a' 7500)"
check "a very long command: done within two seconds" test "$took" -le 2

# shellcheck disable=SC2088  # the settings hold the ~ as text
hook='~/agent-forge/scripts/rtk-hook.sh'
settings=$here/../../settings/claude.json
check "settings: the script is the hook of the Bash tool" jq -e --arg c "$hook" \
  '[.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.command == $c and .type == "command")] | length == 1' "$settings"
check "settings: rtk's own hook is gone" jq -e '[.. | .command? | strings | select(test("rtk hook"))] | length == 0' "$settings"
check "settings: the hook's file can run" test -x "$here/../../${hook#*agent-forge/}"

finished=1
printf '%d of %d failed\n' "$fail" "$n"
(( fail == 0 ))

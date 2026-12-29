#!/usr/bin/env bash
# PreToolUse hook for Bash calls. rtk shortens the output of a command and puts itself in front of it for that, so
# `git log` runs as `rtk git log`. Some of its new texts do something else than the old one: `P=/a/task-x; cp -R $P/. .`
# gets an rtk in front too, P stays empty, and cp starts at /. It also joins lines that end in a backslash with a blank.
# So this script asks rtk and passes its answer on only when the new text does the same. Otherwise it prints nothing,
# and the command runs as Claude wrote it.
#
# The new text does the same when the old one is left, letter by letter, after each rtk is taken out that stands at the
# start of a command and in front of a plain word. rtk also turns `cat` into `rtk read`, which saves nothing and doesn't
# know all that cat does, so the script first turns that back.
#
# An answer is passed on for the whole text or not at all. rtk approves a command by the rules for the old text, so an
# approval still holds for the new one. A refusal by rtk is dropped, because rtk is here to save output and not to judge
# commands. For the same reason the script always ends with 0, also when rtk or jq fails or is missing.
#
# rtk's short output is made for Claude. So an rtk may stay only where the output of its command goes to Claude and
# nowhere else. The patterns name what may follow there, and everything else drops the text. `| head` and `| cat` may
# follow, because Claude reads what they print, and rtk adds a note when it cuts a list. This has a limit:
# `git log --reverse | head -1` shows the first of the few commits that rtk kept, and `2>/dev/null` hides the note.
set -uo pipefail

# Quotes that hold no command, and comments, stay as they are.
same='\x27[^\x27]*\x27|"(\\.|[^"\\`$]|\$(\{[^{}"\\]*}|(?![({])))*"|[\s;&|]#.*'
# A text with one of these outside quotes never passes, because they hide where a command starts, what its name means or
# where its output goes.
unclear='["\x27\\`)]|\[\[|<<|\$\{|\b(function|alias|coproc)\s'

# What may follow the name of a command: its arguments, input from a file and redirects that put nothing into a file,
# then `| head` and `| cat` with plain options, then the end of the command.
stop='(?=[\s;&|<>]|$)'
safe="(>&[12]|&?>>?[ \t]*/dev/null)$stop"
rest='(\x27[^\x27]*\x27|"(\\.|[^"\\])*"|<&|[^;&|>\n"\x27]|'"$safe)*"
show='(\|\s*(head([ \t]+-([nc][ \t]*)?\d+)?|cat([ \t]+-\w+)?)'"([ \t]+[12]?$safe)*[ \t]*)*"
end='([ \t]#.*)?(?=[;\n]|(?<!<)&(?!>)|\|\||$)'

# The output of all commands in a loop, an if or a group goes where its end sends it, and `exec` sends all that follows.
block="(\b(done|fi|exec)\b|})(?!$rest$end)"
start='(?<start>(?<![<>])[;&|\n][ \t]*)rtk '
# Two commands never get an rtk. `rtk find` says nothing about a missing folder and ends with 0. `rtk diff` takes a -
# for the name of a file.
word="(?!find\b|diff\b$rest\s[\x22\x27]*-[\x22\x27]*$stop)(?=[\w./~+-]+$stop$rest$show$end)"

in=$(cat)
# jq's time grows with the square of the length. Few commands are that long, and rtk mostly leaves them alone.
(( ${#in} < 10000 )) || exit 0
out=$(perl -e 'alarm shift; exec @ARGV' 5 rtk hook claude <<<"$in" 2>/dev/null) && [[ -n $out ]] || exit 0
# The patterns look for a new line in front of the text and not for ^, which jq 1.6 also finds behind each match.
jq -cn --arg read "(?<same>$same)|\brtk read\b" --arg rtk "(?<same>$same)|$unclear|$block|$start$word" '
  def each($re; f): "\n" + . | gsub($re; .same // f) | .[1:];
  [inputs] | select(length == 2) | .[0].tool_input as $old | .[1]
  | .hookSpecificOutput.updatedInput.command |= each($read; "cat")
  | .hookSpecificOutput.updatedInput as $new
  | select($new != $old and ($new | .command |= each($rtk; .start // "")) == $old)' <<<"$in $out" 2>/dev/null
exit 0

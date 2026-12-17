# What apply, gather and digest share. A program that needs it starts with include "common"; and
# runs jq with -L pointing at this folder.

# Text from a PR is untrusted. tidy puts it on one line, and span puts it in a code span that can't
# be closed from inside: backticks become quotes, and a zero-width space after "@" stops a mention.
# tidy blanks the C0 and C1 controls, the line and paragraph separators, and the bidi controls that can
# reorder text on a screen. It leaves U+200B alone: span adds that one on purpose, after tidy.
def tidy: explode
  | map(if . < 32 or (. >= 127 and . <= 159) or . == 1564 or . == 8206 or . == 8207
           or (. >= 8232 and . <= 8238) or (. >= 8294 and . <= 8297) then 32 else . end)
  | implode;
def span: tidy | gsub("`"; "'") | gsub("@"; "@" + ([8203] | implode))
          | if length > 1000 then .[:1000] + "..." else . end | "`" + . + "`";

# These work on a PR comment. Only the bot's own comments count, newest last.
def first_line: (.body // "") | split("\n")[0] | sub("\r$"; "");
def by_bot: .user.login == "github-actions[bot]";
# The gate's comments start "<!-- agent-gate ". The digest's own comment starts "<!-- agent-gate-digest",
# and is not one of them.
def gate_comments:
  [.[] | select(by_bot and (first_line | startswith("<!-- agent-gate") and (startswith("<!-- agent-gate-digest") | not)))]
  | sort_by(.id);
def digest_comments:
  [.[] | select(by_bot and first_line == "<!-- agent-gate-digest -->")] | sort_by(.id);

# The marker on the first line of a gate comment, or null when it is not one that reads back.
def marker:
  first_line as $line
  | if ($line | startswith("<!-- agent-gate ") and endswith(" -->"))
    then ($line | .[16:-4] | try fromjson catch null) else null end;

# The classifier's answer, as the gate accepts it: an object whose "answer" is yes, no or unsure and
# whose "reason" is a string. It gives {answer, reason}, or nothing for anything else. classify (for the
# local call) and run (for the action's output) both use it, so the two accept the same answers.
def classifier_answer:
  select(type == "object" and (.answer | IN("yes", "no", "unsure")) and (.reason | type) == "string")
  | {answer, reason};

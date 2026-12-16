# What apply, gather and digest share. A program that needs it starts with include "common"; and
# runs jq with -L pointing at this folder.

# Text from a PR is untrusted. tidy puts it on one line, and span puts it in a code span that can't
# be closed from inside: backticks become quotes, and a zero-width space after "@" stops a mention.
def tidy: explode | map(if . < 32 or . == 127 or . == 133 or . == 8232 or . == 8233 then 32 else . end) | implode;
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
# apply starts a report-only comment's text, after the marker and a blank line, with "Report only.".
def report_only_comment: ((.body // "") | split("\n")[2] // "") | startswith("Report only.");

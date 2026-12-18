# The digest comment for a PR into the default branch. No I/O: PRs and commits in, Markdown out.
#
#   jq -r -L <this folder> -f digest.jq --argjson commits <commits> [--argjson max <chars>]
#      [--slurpfile summary <file>] <prs.json>
#
# A long commits list can be passed with --slurpfile instead, so it isn't an argument.
#
# The input is a list of {number, title, url, gate, state}. gate is the marker object of the PR's newest
# gate comment, or null. state is "unreadable" for a comment whose marker can't be read, and absent
# or anything else otherwise. Only a marker whose mode is "enforce" can land under the first two
# headings; any other marker counts as no gate record. commits lists the commits that reached the
# branch with no merged PR, as {sha, subject}. max is the most characters the comment may have,
# 65,536 unless given. Titles, reasons and subjects are PR-controlled, so each goes through span.
# The classifier's reason goes through prose.
# summary's file holds null for no summary section, or the model's raw answer, which goes through
# summary_answer (common.jq) here. "failed", an answer that gives nothing once cleaned, or anything
# else in the file shows the section with a line saying the summary could not be written. So does a
# summary that would leave out a list item the comment has room for without it. With no summary
# argument there is no section.
include "common";

def count($n; $one; $many): "\($n) \(if $n == 1 then $one else $many end)";
# "a", "a and b", "a, b and c", each clause once.
def join_and:
  reduce .[] as $c ([]; if any(.[]; . == $c) then . else . + [$c] end)
  | if length < 2 then (.[0] // "") elif length == 2 then "\(.[0]) and \(.[1])" else "\(.[:-1] | join(", ")) and \(.[-1])" end;
def short: if type == "string" and test("^[0-9A-Fa-f]{4,40}$") then .[:7] else "unknown" end;
def link:
  (.number | tostring | gsub("[^0-9]"; "")) as $n
  | if (.url | type) == "string" and (.url | test("^https://[^\\s()<>\\[\\]`]+$")) then "[#\($n)](\(.url))" else "#\($n)" end;
# A blank title or subject would leave an empty line, so words stand in for it.
def title: .title | if type == "string" and test("\\S") then . else "(no title)" end | span;

def kind:
  if .gate == null then (if .state == "unreadable" then "unreadable" else "none" end)
  elif (.gate | type) != "object" then "unreadable"
  elif .gate.mode != "enforce" then "none"
  elif .gate.tier == "auto" then "auto"
  elif .gate.tier == "owner" and (.gate.signoff | IN("fresh", "stands")) then "signed"
  elif .gate.tier == "owner" then "owner-unsigned"
  elif .gate.tier == "blocked" then "blocked"
  else "unknown" end;

# Why the gate flagged a PR, as clauses joined into one phrase (reason_clause is in common.jq).
def why: [(.gate.reasons // [])[]? | select(type == "object") | reason_clause] | join_and;
def note:
  kind as $k
  | if $k == "auto" then (why | if . == "" then "nothing flagged it, and its proof is in the `## Verification` section of the PR." else "it was flagged because \(.), but the gate did not ask for your sign-off." end)
    elif $k == "signed" then "you signed off at \(.gate.head | short | span)." + (why | if . == "" then "" else " It was flagged because \(.)." end)
    elif $k == "none" then "the gate left no record."
    elif $k == "unreadable" then "the gate's comment can't be read."
    elif $k == "owner-unsigned" then "it needed your sign-off, but none is recorded."
    elif $k == "blocked" then "the gate's last comment blocked it" + (why | if . == "" then "." else " because \(.)." end)
    else "the gate's comment has a result this digest does not know." end;

# The section a PR goes under: 0 merged without you, 1 signed off, 2 no gate record.
def section: kind | if . == "auto" then 0 elif . == "signed" then 1 else 2 end;

["Merged without you", "Signed off by you", "No gate record", "Commits with no PR"] as $heads
# Which section's items are kept first when there is no room for all of them: the commits, then
# merged without you, then no gate record, then signed off.
| [3, 0, 2, 1] as $keep_order
| ($ARGS.named.max // 65536) as $max
| ($ARGS.named.commits // [] | if length == 1 and (.[0] | type) == "array" then .[0] else . end) as $commits
| . as $prs
| ([range(0; $prs | length) as $i | $prs[$i]
    | {sec: section, text: "- \(link) \(title): \(note)"}]
   + [$commits[] | {sec: 3, text: "- \(.sha | short | span) \((.subject // "") | tostring | split("\n") | (.[0] // "") | if test("\\S") then . else "(no message)" end | span)"}]) as $items
| ($ARGS.named | if has("summary") | not then null
                 else .summary | if type == "array" and length == 1 then .[0] else "failed" end
                   | if . == null then null
                     elif type == "object" then summary_answer([$prs[].number]) // "failed"
                     else "failed" end end) as $summary
# A summary item's PRs, as the input's entries, in the order the item gives them.
| def cited: [.prs[] as $n | first($prs[] | select(.number == $n))];
  # A change's links are grouped by section, signed off first, each group followed by its tag.
  def change_bullet:
    .text as $text
    | cited as $ps
    | [[[1, "signed off"], [0, "merged without you"], [2, "no gate record"]][] as [$s, $tag]
       | [$ps[] | select(section == $s) | link] | select(length > 0) | "\(join_and), \($tag)"]
    | "- \($text) (\(join("; ")))";
  def summary_lines($sum):
    if $sum == null then []
    elif ($sum | type) != "object" then ["", "### What this release brings", "", "The summary could not be written."]
    else ["", "### What this release brings", "", "Written from the PR descriptions.", ""]
         + [$sum.changes[] | change_bullet]
         + (if ($sum.before_merge | length) > 0
            then ["", "Before you merge:", ""] + [$sum.before_merge[] | "- \(.text) (\([cited[] | link] | join_and))"]
            else [] end) end;
  def render($sum; $shown; $left):
    ["<!-- agent-gate-digest -->", "## Merged since the last release", "",
     (if ($prs | length) == 0 then "No PR reached this branch since the last release." else "\(count($prs | length; "PR"; "PRs")) reached this branch since the last release." end)
     + (if ($commits | length) == 0 then "" else " \(count($commits | length; "commit"; "commits")) arrived without a PR." end)]
    + summary_lines($sum)
    + ([range(0; 4) as $s
        | ["", "### \($heads[$s])", ""]
          + ([$shown[] | select(.sec == $s) | .text] | if length > 0 then . elif ([$items[] | select(.sec == $s)] | length) > 0 then ["Left out to keep this comment under GitHub's size limit."] else ["None."] end)]
       | add)
    + (if $left > 0 then ["", "\($left) more \(if $left == 1 then "item is" else "items are" end) left out to keep this comment under GitHub's size limit."] else [] end);
  # The lists are fitted with no summary section, so the summary changes no list. The room is what is
  # left for items once everything else but the summary is in. The 100 is slack for the lines that
  # change, and it holds the failure line's section too.
  ($max - (render(null; []; 99999999) | join("\n") | length) - 100) as $room
  | ([range(0; $items | length) as $i | $items[$i] + {i: $i}]
     | sort_by([(.sec as $s | $keep_order | index($s)), .i])
     | reduce .[] as $it ({used: 0, full: false, kept: []};
         if .full or (.used + ($it.text | length) + 1 > $room) then .full = true
         else .used += ($it.text | length) + 1 | .kept += [$it] end)
     | .kept | sort_by(.i)) as $kept
  | (($items | length) - ($kept | length)) as $left
  # A summary that leaves no room for those lists gives way to the failure line. jq -r adds a line feed,
  # so the comment must be shorter than $max.
  | (if ($summary | type) == "object" and (render($summary; $kept; $left) | join("\n") | length) >= $max
     then "failed" else $summary end) as $summary
  | render($summary; $kept; $left)
  | join("\n")

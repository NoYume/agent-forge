# The digest comment for a PR into the default branch. No I/O: PRs and commits in, Markdown out.
#
#   jq -r -L <this folder> -f digest.jq --argjson commits <commits> [--argjson max <chars>] <prs.json>
#
# A long commits list can be passed with --slurpfile instead, so it isn't an argument.
#
# The input is a list of {number, title, url, gate, state}. gate is the marker object of the PR's newest
# gate comment, or null. state is "unreadable" for a comment whose marker can't be read, and absent
# or anything else otherwise. Only a marker whose mode is "enforce" can land under the first two
# headings; "report-only" and a missing mode go under no gate record. commits lists the commits that
# reached the branch with no merged PR, as {sha, subject}. max is the most characters the comment may
# have, 65,536 unless given. Titles, reasons and subjects are PR-controlled, so each goes through span.
include "common";

def count($n; $one; $many): "\($n) \(if $n == 1 then $one else $many end)";
def short: if type == "string" and test("^[0-9A-Fa-f]{4,40}$") then .[:7] else "unknown" end;
def link:
  (.number | tostring | gsub("[^0-9]"; "")) as $n
  | if (.url | type) == "string" and (.url | test("^https://[^\\s()<>\\[\\]`]+$")) then "[#\($n)](\(.url))" else "#\($n)" end;
# A blank title or subject would leave an empty line, so words stand in for it.
def title: .title | if type == "string" and test("\\S") then . else "(no title)" end | span;

def kind:
  if .gate == null then (if .state == "unreadable" then "unreadable" else "none" end)
  elif (.gate | type) != "object" then "unreadable"
  elif .gate.mode == "report-only" then "report-only"
  elif .gate.mode != "enforce" then "no-mode"
  elif .gate.tier == "auto" then "auto"
  elif .gate.tier == "owner" and (.gate.signoff | IN("fresh", "stands")) then "signed"
  elif .gate.tier == "owner" then "owner-unsigned"
  elif .gate.tier == "blocked" then "blocked"
  else "unknown" end;

def why:
  [(.gate.reasons // [])[]? | select(type == "object")
   | (.code // "" | tostring | span) + (if (.detail // "" | tostring) == "" then "" else " (\(.detail | tostring | span))" end)]
  | join(", ");
def note:
  kind as $k
  | if $k == "auto" then (why | if . == "" then "no flags" else "notes: \(.)" end) + "; proof: Verification section of the PR"
    elif $k == "signed" then (why | if . == "" then "flagged" else "flagged for \(.)" end) + "; signed off at \(.gate.head | short | span)"
    elif $k == "none" then "no gate comment"
    elif $k == "unreadable" then "the gate comment can't be read"
    elif $k == "report-only" then
      "the gate was report-only (its rules would have said \(.gate.tier | if IN("auto", "owner", "blocked") then . else "nothing I can read" end))"
    elif $k == "no-mode" then "the gate comment has no mode"
    elif $k == "owner-unsigned" then "needed your sign-off, but none is recorded"
    elif $k == "blocked" then "the gate marked it blocked"
    else "the gate record has a tier I do not know" end;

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
| ($prs | length > 0 and all($prs[]; kind == "report-only")) as $all_report_only
| def render($shown; $left):
    ["<!-- agent-gate-digest -->", "**NEWER GATE**", "", "## Merged since the last release", "",
     "\(count($prs | length; "PR"; "PRs")) and \(count($commits | length; "commit"; "commits")) with no PR."]
    + (if $all_report_only then ["", "The gate was report-only for every PR here, so none has a sign-off record."] else [] end)
    + ([range(0; 4) as $s
        | ["", "### \($heads[$s])", ""]
          + ([$shown[] | select(.sec == $s) | .text] | if length > 0 then . elif ([$items[] | select(.sec == $s)] | length) > 0 then ["Not shown."] else ["None."] end)]
       | add)
    + (if $left > 0 then ["", "\($left) more left out because this comment would be over GitHub's size limit."] else [] end);
  # The room left for items once everything else is in. The 100 is slack for the lines that change.
  ($max - (render([]; 99999999) | join("\n") | length) - 100) as $room
  | ([range(0; $items | length) as $i | $items[$i] + {i: $i}]
     | sort_by([(.sec as $s | $keep_order | index($s)), .i])
     | reduce .[] as $it ({used: 0, full: false, kept: []};
         if .full or (.used + ($it.text | length) + 1 > $room) then .full = true
         else .used += ($it.text | length) + 1 | .kept += [$it] end)
     | .kept | sort_by(.i)) as $kept
  | render($kept; ($items | length) - ($kept | length))
  | join("\n")

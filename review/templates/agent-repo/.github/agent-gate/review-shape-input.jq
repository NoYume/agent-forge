# The second call's input: what follows the prompt.
#
#   jq -r -n -L <this folder> --slurpfile input <input.json> --rawfile report <report.txt> \
#      --rawfile diff <the PR's diff> --rawfile push <push.diff> --arg compared yes|no \
#      --arg plan review|settle -f review-shape-input.jq
#
# input.json is what review-read prepare wrote: {pr, base, head, description, findings}, each finding
# with the replies in its thread. A settle run has no report and is given an empty file.
# push.diff is what changed since the last reviewed commit. With compared "no" there is none, and the
# file given is empty.
# A review is also shown the findings listed without blocking, in a part of their own, and what changed
# since the last review. A settle run is shown neither.
# A signed-off finding blocks again when the gate no longer shows the sign-off, or when the sign-off
# never covered it, so a review is shown them among the open ones. A settle run lists them as closed.
# Every line of text that someone else wrote (the description, a finding, a reply, the report, the
# diff) comes after "> ", so no such line can pass for one of this file's headings. Prose lines go
# through tidy. Diff lines keep their characters, apart from the ones that could end a line.
# The description keeps its first 10,000 characters, a reply its first 2,000 and the report its first
# 60,000. Each of the two diffs, when over 200,000 characters, is cut to the files of the findings
# shown as open or listed, and the push's diff also keeps each file that the report names. When that
# is still too long, a diff is cut to the files of the findings whose state is open, and left out when
# that is too long as well.
include "common";

# Not gsub: its time grows with the square of the number of CRLF line ends.
def lines: split("\r\n") | join("\n") | split("\r") | join("\n") | split("\n");
def quoted: lines | map("> " + tidy | sub(" +$"; "")) | join("\n");
def cut($n): if length > $n then .[:$n] + "\n[cut: \(length - $n) more characters]" else . end;
# The call copies a path from here into its answer, and this input is no comment. So the zero-width
# space that span puts after "@" comes out again.
def where: "\(.path)\(if (.line | type) == "number" then ":\(.line)" else "" end)" | span | gsub("@\u200b"; "@");
def reply: "Reply \(.id):\n" + (.body | cut(2000) | quoted);

# The diff's part for each file, keyed by the path its "diff --git" line ends with. Only a line feed
# starts a line here, so a lone CR inside a line can't start a file. diff_lines splits at the CR later.
def parts:
  [split("\n") | foreach .[] as $l ({n: -1}; if ($l | startswith("diff --git ")) then .n += 1 else . end; {n, l: $l}) | select(.n >= 0)]
  | group_by(.n) | map({head: (.[0].l | rtrimstr("\r")), text: (map(.l) | join("\n"))});
# The paths of the push's diff, whose lines read "diff --git a/<path> b/<path>" with one path twice.
def paths: [parts[].head | .[13:] | .[:(length - 3) / 2]];
def shown($paths; $which):
  200000 as $max
  | if length <= $max then {note: "", text: .}
    else ([parts[] | select(.head as $h | any($paths[]; . as $p | $h | endswith(" b/" + $p))) | .text] | join("\n")) as $some
      | if ($some | length) > 0 and ($some | length) <= $max
        then {note: "Only the files with \($which) are shown. The whole diff is \(length) characters.", text: $some}
        else {note: "The diff is too large to show here: \(length) characters.", text: ""} end
    end;
def diff_lines: lines | map("> " + gsub("[\u000b\u000c\u0085\u2028\u2029]"; " ")) | join("\n");

$input[0] as $in
| def judged: .state == "open" or ($plan == "review" and .state == "overridden");
  [$in.findings[] | select(judged)] as $open
| [$in.findings[] | select($plan == "review" and .state == "listed")] as $listed
| [$in.findings[] | select((judged or .state == "listed") | not)] as $closed
| (if $plan == "review" then "an open or listed finding" else "an open finding" end) as $which
# The diff as it is shown: cut to these paths, and to the open findings' files when that is too long.
| def fitted($paths; $which):
    shown($paths; $which) as $all
    | if $all.note != "" and $all.text == ""
      then shown([$open[] | select(.state == "open") | .path]; "an open finding") else $all end;
  [($open + $listed)[].path] as $paths
| ($diff | fitted($paths; $which)) as $d
| (if $plan == "review"
   then $push | fitted($paths + [paths[] | . as $p | select($report | contains($p))]; $which + ", or that the report names,")
   else null end) as $since
| [ "## The pull request",
    "PR #\($in.pr) into \($in.base | span). The author's description:",
    ($in.description | if test("\\S") then cut(10000) | quoted else "(no description)" end),
    "## Open findings",
    (if ($open | length) == 0 then "None."
     else $open[]
       | "### \(.id)\n\n"
         + "Where: \(where). Category: \(.category). Severity: \(.severity // "important"). Kept open for \(.rounds) rounds so far.\n\n"
         + (if .state == "overridden" then "The owner signed this one off on an earlier commit.\n\n" else "" end)
         + (.text | quoted)
         + (if (.reviewer_reason // "") != "" then "\n\nWhy the reviewer kept it open last time:\n\n" + (.reviewer_reason | quoted) else "" end)
         + ([.replies[] | select(.new | not)] | if length > 0 then "\n\nReplies an earlier run has read:\n\n" + (map(reply) | join("\n\n")) else "" end)
         + ([.replies[] | select(.new)] | if length > 0 then "\n\nNew replies in its thread:\n\n" + (map(reply) | join("\n\n")) else "\n\nNo new reply in its thread." end)
     end),
    (if $plan == "review" then
       "## Listed findings",
       (if ($listed | length) == 0 then "None."
        else $listed[]
          | "### \(.id)\n\nWhere: \(where). Category: \(.category). Severity: \(.severity // "important").\n\n" + (.text | quoted)
        end)
     else empty end),
    "## Closed findings",
    (if ($closed | length) == 0 then "None."
     else $closed[] | "\(.id), \(.state), \(where):\n" + (.text | quoted) end),
    (if $plan == "review" then "## The review's report", ($report | cut(60000) | quoted) else empty end),
    (if $plan == "review" and $compared == "yes" then
       "## What changed since the last review",
       (if $push == "" then "Nothing in these files."
        else (if $since.note != "" then $since.note else empty end),
             (if $since.text != "" then ($since.text | diff_lines) else empty end)
        end)
     else empty end),
    "## The diff",
    (if $d.note != "" then $d.note else empty end),
    (if $d.text != "" then ($d.text | diff_lines) else empty end) ]
| join("\n\n")

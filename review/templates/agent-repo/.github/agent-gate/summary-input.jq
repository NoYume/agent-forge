# The model's input for the release summary: one block per PR, in order, with a blank line between them.
#
#   jq -r -L <this folder> -f summary-input.jq <records.json>
#
# The input is a list of {number, title, body, ...}. A block is a heading line, "### PR #<number>:
# <title>", then the description with "> " in front of each line, so no description line can pass for
# a heading. A description keeps its line breaks, and each line goes through tidy. A null, missing or
# blank description, or one with only zero-width characters, is "(no description)". A description is
# cut at 4,000 characters, or at 120,000 divided by the number of PRs (at least 400) when there are
# more than 30, and " [cut]" is added after a cut. The count is of the cleaned description, before the
# "> " prefixes.
include "common";

(length) as $n
| (if $n <= 30 then 4000 else ([400, (120000 / $n | floor)] | max) end) as $cap
| map(
    "### PR #\(.number | tostring | gsub("[^0-9]"; "")): \(.title | if type == "string" then tidy else "" end)\n"
    + ( (.body | if type == "string" then split("\n") | map(tidy | sub(" +$"; "")) | join("\n") else "" end)
        | if test("[^\\s\u200b\u200c\u200d\u2060\ufeff]")
          then (if length > $cap then .[:$cap] + " [cut]" else . end)
               | split("\n") | map(if . == "" then ">" else "> " + . end) | join("\n")
          else "(no description)" end )
  )
| join("\n\n")

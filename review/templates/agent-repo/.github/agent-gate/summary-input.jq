# The model's input for the release summary: one block per PR, in order, with a blank line between them.
#
#   jq -r -L <this folder> -f summary-input.jq <records.json>
#
# The input is a list of {number, title, body, ...}. A block is a heading line, "### PR #<number>:
# <title>", then the description. A description keeps its line breaks, and each line goes through tidy.
# A null, blank or missing description is "(no description)". A description is cut at 4,000 characters,
# or at 120,000 divided by the number of PRs (at least 400) when there are more than 30, and " [cut]"
# is added after a cut.
include "common";

(length) as $n
| (if $n <= 30 then 4000 else ([400, (120000 / $n | floor)] | max) end) as $cap
| map(
    "### PR #\(.number | tostring | gsub("[^0-9]"; "")): \(.title | if type == "string" then tidy else "" end)\n"
    + ( (.body | if type == "string" then split("\n") | map(tidy | sub(" +$"; "")) | join("\n") else "" end)
        | if test("\\S") then (if length > $cap then .[:$cap] + " [cut]" else . end) else "(no description)" end )
  )
| join("\n\n")

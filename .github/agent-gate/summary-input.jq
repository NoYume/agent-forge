# The model's input for the release summary: one block per PR, in order, with a blank line between them.
#
#   jq -r -L <this folder> -f summary-input.jq <records.json>
#
# The input is a list of {number, title, body, ...}. A block is a heading line, "### PR #<number>:
# <title>", then the description with "> " in front of each line, so no description line can pass for
# a heading. A description keeps its line breaks, and each line goes through tidy. A null, missing or
# blank description, or one with only zero-width characters, is "(no description)". The cap on a
# description is 120,000 divided by the number of PRs, rounded down, and held between 400 and 12,000.
# A longer description keeps its first cap - cap/3 characters and its last cap/3 (rounded down), with
# a line "[cut: <n> characters]" between them for the n characters left out. The count is of the
# cleaned description, before the "> " prefixes.
include "common";

(length) as $n
| ([400, ([12000, (120000 / ([$n, 1] | max) | floor)] | min)] | max) as $cap
| ($cap / 3 | floor) as $tail
| map(
    "### PR #\(.number | tostring | gsub("[^0-9]"; "")): \(.title | if type == "string" then tidy else "" end)\n"
    + ( (.body | if type == "string" then split("\n") | map(tidy | sub(" +$"; "")) | join("\n") else "" end)
        | if test("[^\\s\u200b\u200c\u200d\u2060\ufeff]")
          then (if length > $cap
                then .[:$cap - $tail] + "\n[cut: \(length - $cap) characters]\n" + .[length - $tail:]
                else . end)
               | split("\n") | map(if . == "" then ">" else "> " + . end) | join("\n")
          else "(no description)" end )
  )
| join("\n\n")

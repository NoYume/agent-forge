# What the first model call reads after its prompt: a PR's title and its description. Prints nothing when
# the description says nothing, because a title alone claims nothing.
#
#   jq -r -L <the folder agent-gate> --argjson max <characters> -f claims-input.jq <the PR, asked for with body_html>
#
# The description is read from body_html, GitHub's own rendering. Text that GitHub doesn't show, such as a
# comment, could steer the claims without the maintainer seeing it, and any other reading of the Markdown
# finds that text in slightly different places.
#
# The sections "Verification" and "How to undo" are left out, because they say how the author checked the
# change. Each runs from its <h2> to the next one, or to the end of the element that holds it, such as a
# quote. An <h2> in a deeper element ends it too. That can let some proof text through, but a <details>
# that is never closed would otherwise hide every claim after it.
#
# GitHub writes "<" as "&lt;" everywhere but at the start of a tag. The program counts on that, and fails
# on a tag that has no end. split and join do the work, because with tens of thousands of matches gsub
# takes many seconds.
#
# It runs on jq 1.7, which has no trim, ltrim and rtrim.
include "common";

def swap($from; $to): split($from) | join($to);
def flip: explode | reverse | implode;
def trim_start: sub("\\A\\s+"; "");
# Flipped, because sub("\\s+$"; "") takes many seconds on a long run of spaces.
def trim_end: flip | trim_start | flip;
def quoted: split("\n") | map(tidy | trim_end | if . == "" then ">" else "> " + . end) | join("\n");
# Without Unicode's tag characters, which spell text that no screen shows.
def visible: explode | map(select(. < 917504 or . > 917631)) | implode;
def entities: swap("&lt;"; "<") | swap("&gt;"; ">") | swap("&quot;"; "\"") | swap("&#39;"; "'") | swap("&nbsp;"; " ") | swap("&amp;"; "&");

# Each tag with the text after it: {tag, attributes, text, proof}. The end of an element is a tag such as
# "/p". proof is true for the <h2> of a proof section.
def tags:
  def read: split("<") | {tag: "", attributes: "", text: (.[0] // "")},
    (.[1:][] | capture("^(?<tag>/?[a-z][^ >]*)(?<attributes>(?:[^\"'>]|\"[^\"]*\"|'[^']*')*)>(?<text>(?s:.*))") // error("a tag without an end"));
  split("<h2") | (.[0] // "" | read),
    (.[1:][] | "<h2" + .
      | (split("</h2>")[0] | [read | .text] | join("") | trim_start | trim_end | ascii_downcase | IN("verification", "how to undo")) as $proof
      | read | .proof = (.tag == "h2" and $proof));

# Whether the name is in the list. IN is slower, and this runs for every tag.
def among($names): . as $name | $names | contains(" \($name) ");

# Adds text to what this step gives, after the mark that waits for it.
def put($text): if $text == "" then . else .out += .mark + $text | .mark = "" | .fresh = ($text | endswith("\n")) end;

# The text as a reader sees it. A block starts on a line of its own. The mark of a list item or a heading
# waits for its text, so an empty one leaves nothing. depth counts the open elements. In a proof section,
# proof is the depth at which its heading stands. The section's tags still count, but its text is left out.
def shown:
  [foreach tags as $t ({fresh: true, mark: "", lists: 0, unseen: 0, pre: false, depth: 0, proof: null};
    ($t.tag | ltrimstr("/")) as $name
    | ($t.tag == $name) as $opens
    | (if $opens then 1 else -1 end) as $step
    | .out = ""
    | if $t.tag == "h2" then .proof = (if $t.proof then .depth else null end) else . end
    # The tags in the list have no end tag, and "" is the text before the first tag.
    | if $name == "" or ($name | among(" area br col embed hr img input link meta source track wbr ")) then . else .depth += $step end
    | if .proof != null and .depth < .proof then .proof = null else . end
    | if $name | IN("ul", "ol") then .lists += $step
      # A browser that knows these two doesn't show the text in them.
      elif $name | IN("rp", "video") then .unseen += $step
      elif $name == "pre" then .pre = $opens
      else . end
    | if $name | among(" p br li ul ol tr table pre div h1 h2 h3 h4 h5 h6 hr blockquote details summary section dl dt dd ") then
        .out = (if .fresh then "" else "\n" end)
        | .fresh = true
        | .mark = (if $opens | not then ""
                   elif $name == "li" then "\([range(1; .lists) | "  "] | join(""))- "
                   elif $name | test("^h[1-6]") then "\(.mark)\("######"[:($name[1:] | tonumber)]) "
                   else .mark end)
      else . end
    | if .proof != null or .unseen > 0 then .
      else
        put(if $name == "pre" then "```\n"
            elif .pre then ""
            elif $name == "code" then "`"
            elif $name | IN("del", "s", "strike") then "~~"
            elif $t.tag == "sup" then "^("
            elif $t.tag == "/sup" then ")"
            elif $t.tag | IN("/td", "/th") then " |"
            elif $name == "input" then (if $t.attributes | contains(" checked=") then "[x]" else "[ ]" end)
            else "" end)
        | put(.fresh as $fresh | if .pre then $t.text else $t.text | swap("\n"; " ") | if $fresh then trim_start else . end end)
      end;
    .out)] | join("");

(.title // "" | visible | tidy | quoted) as $title
| .body_html // "" | shown | entities | visible | trim_start | trim_end
# Zero-width characters alone say nothing.
| select(test("[^\\s\u200b\u200c\u200d\u2060\ufeff]"))
| length as $length
| "", "## The title", "", $title, "", "## The description", "", (.[:$max] | quoted),
  (if $length > $max then "[cut: \($length - $max) more characters]" else empty end)

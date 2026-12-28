# What the gate, apply, gather, digest and the review share, and sections, which splits a PR's
# description. A program that needs it starts with include "common"; and runs jq with -L pointing at
# this folder.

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
# prose is for the model's text, shown as plain words rather than in a code span. It gives one line
# that can't open an HTML tag, comment or entity, a link, an autolink, a mention, an issue reference,
# math, a code block, a heading, a quote, a list, a task box or a footnote. The text is cut at $max
# characters, with "..." added, before anything is escaped, so the result can be longer than $max;
# digest.jq sizes the comment from the rendered summary. Code spans stay, untouched, only when the
# backticks pair up the way GitHub pairs them. So every backtick becomes a quote when their count is
# odd, when two or more stand together, or when a backslash comes right before one.
def prose($max):
  ([8203] | implode) as $zw
  # Text outside code spans. A zero-width space after "GH-", "#", "www" or "://" stops a reference or
  # an autolink, and one before "$" stops math.
  | def plain:
      gsub("&"; "&amp;") | gsub("<"; "&lt;")
      | gsub("\\]\\("; "] (")
      | gsub("@"; "@" + $zw)
      | gsub("://"; ":" + $zw + "//") | gsub("(?<w>www)"; "\(.w)" + $zw; "i") | gsub("#(?=[0-9])"; "#" + $zw)
      | gsub("(?<g>gh-)(?=[0-9])"; "\(.g)" + $zw; "i") | gsub("\\$"; $zw + "$")
      | gsub("~~+"; "~");
  # One space for each run of whitespace, trimmed. tidy has made the controls and line separators
  # spaces, and the map does the same for the other characters that "\s" matches. A split stays fast
  # on a long text, where gsub does not.
  tidy | explode | map(if . == 160 or . == 5760 or (. >= 8192 and . <= 8202) or . == 8239 or . == 8287 or . == 12288 then 32 else . end)
  | implode | split(" ") | map(select(. != "")) | join(" ")
  | (length > $max) as $cut
  | .[:$max]
  | if ([scan("`")] | length) % 2 == 1 or test("``") or test("\\\\`") then gsub("`"; "'") else . end
  # The backticks left pair up in order, so the even pieces are plain text and the odd ones code spans.
  | [split("`") | to_entries[] | if .key % 2 == 0 then .value | plain else .value end] | join("`")
  | if $cut then . + "..." else . end
  # A leading "&" is one of the escapes above, which a backslash would show as text, and a leading
  # zero-width space needs nothing. A leading "[" also gets a zero-width space, as GitHub makes a task
  # box of "\[x]".
  | if test("^[0-9]+[.)]") then sub("^(?<d>[0-9]+)(?<p>[.)])"; "\(.d)\\\(.p)")
    elif startswith("[") then "\\[" + $zw + .[1:]
    elif test("^[!-%'-/:-@\\[-_{-~]") then "\\" + .
    else . end;
def prose: prose(300);

# sections takes a description's lines and gives the lines under each "## " heading, by the heading in
# lower case. Headings inside a code fence (``` or ~~~) don't count, and a section runs to the next
# "## " heading. Nothing inside an HTML comment counts. A comment that opens at the start of a line hides
# every line up to its "-->". One opened mid-line also ends at a heading or a fence line, as it does on
# GitHub.
def fence_mark: (capture("^(?<m>`{3,}|~{3,})") | .m) // null;

def sections:
  reduce (.[] | sub("\r$"; "")) as $l ({fence: null, comment: null, cur: null, sec: {}};
    ($l | fence_mark) as $m
    | if .comment == "inline" and ($m != null or ($l | test("^## "))) then .comment = null else . end
    | if .comment != null then
        if $l | test("-->") then .comment = null else . end
      elif .fence != null then
        # A fence closes on a line of the same character, at least as long, and nothing else.
        if $m != null and $m[:1] == .fence[:1] and ($m | length) >= (.fence | length) and ($l | test("^[`~]+\\s*$"))
        then .fence = null
        elif .cur != null then .sec[.cur] += [{text: $l, fenced: true}]
        else . end
      elif $m != null then
        .fence = $m
      elif $l | test("^## ") then
        .cur = ($l | sub("^## +"; "") | sub("\\s+$"; "") | ascii_downcase)
        | .sec[.cur] //= []
      else
        ($l | gsub("<!--.*?-->"; "")) as $t
        | (if $t | test("<!--") then .comment = (if $t | test("^\\s{0,3}<!--") then "block" else "inline" end) else . end)
        | if .cur != null then .sec[.cur] += [{text: ($t | sub("<!--.*"; "")), fenced: false}] else . end
      end)
  | .sec;

# storable takes the text of a check's state and gives it as checks write sends it, so a caller measures
# that against the limit. The note on gh in checks says why the two differ. A run of backslashes before
# an escape says what it is: with an odd count the last one starts a real escape, and with an even count
# the letters after it are text. gh leaves backspace, form feed and 000b as jq writes them, so they stay.
# A text that is not JSON stays as it is.
def storable:
  def safe:
    gsub("(?<b>\\\\+)(?<e>u00(?:0[0-8cCeEfF]|1[0-9a-fA-F]|[89][0-9a-fA-F]))";
      if (.b | length) % 2 == 1 then .b[:-1] + "\uFFFD"
      else .b + "\\u0075" + .e[1:] end)
    | gsub("[\u0080-\u009f]"; "\uFFFD");
  if try (fromjson | true) catch false then safe else . end;

# These work on the review's record. fits says whether it fits in a check's text, which holds 65,535 bytes.
# paid is the record once its answers are posted: without the marks for them (review.jq). Such a mark can hold a
# text of 500 characters, so the record is measured without them. stored is the record as a check can hold it: whole,
# or without the files the last review saw, or also without the answers it owes. Without the files, reviewed keeps its commit
# and base, and has null for them. stored is empty when the record doesn't fit in any of these ways.
def fits: (tojson | storable | utf8bytelength) <= 65535;
def paid: del(.findings[]? | ._reply, ._why);
def stored: first((., ((.reviewed | objects).files = null | ., paid)) | select(fits));

# These work on a PR comment. Only the comments the app wrote count, newest last. $slug is the app's
# slug, and its login is "<slug>[bot]". The gate's comment starts with the line "<!-- agent-gate -->",
# which holds no data: its state is in the app's verdict check. The digest's own comment starts with
# the line "<!-- agent-gate-digest -->".
def first_line: (.body // "") | split("\n")[0] | sub("\r$"; "");
def by_bot($slug): .user.login == "\($slug)[bot]";
def gate_comments($slug):
  [.[] | select(by_bot($slug) and first_line == "<!-- agent-gate -->")] | sort_by(.id);
def digest_comments($slug):
  [.[] | select(by_bot($slug) and first_line == "<!-- agent-gate-digest -->")] | sort_by(.id);

# The names of the two verdict checks. A PR into the default branch has its verdict under that branch's
# name, and any other PR under dev's. The gate fails a pass it finds under the other name on the PR's
# head, so a verdict for one base never stands for the other. In a repo whose default branch is dev the
# two are one name.
def verdict_name($base; $default):
  if $base == $default then "risk-gate verdict (\($default))" else "risk-gate verdict (dev)" end;
def other_verdict_name($base; $default):
  if $base == $default then "risk-gate verdict (dev)" else "risk-gate verdict (\($default))" end;

# Whether the gate asks the owner now for the sign-off a flagged PR needs. A sign-off given while the
# review still runs, or while its author has findings to fix, is dropped by the next push, or lets the
# PR merge without the fixes. So the gate asks once the review of the head has passed, or when what the
# review left open is the owner's to decide: a fork, which gets no review, findings held after three
# rounds, a review that failed on a PR held by needs-review, and any red review that nobody answers
# ($unanswered): the one of a PR that a bot such as Dependabot opened, or that comes from a fork.
# The input is what checks latest prints for the review's check. $pr is the PR its record must name,
# because two PRs can share a commit. A pass that rests on a sign-off doesn't count: the gate asks only
# when no sign-off covers the PR, and then review-rerun runs that review again. $no_rerun says that it
# could not, so that pass is all there will be.
def asks($pr; $needs_review; $no_rerun; $unanswered):
  (.text | (try fromjson catch null) | if type == "object" and .pr == $pr then . else null end) as $record
  | if .done != true then false
    elif .passed == true then $record != null and ($no_rerun or ($record.cause | IN("signed-off", "signed-off-no-review") | not))
    elif $record.cause == "fork" then true
    elif $record.cause | IN("draft", "head-moved") then false
    elif $unanswered then true
    elif $record.cause == "open-findings" then
      $record.held == true or ([$record.findings[]? | select(.state == "open") | .held == true] | length > 0 and all)
    else $needs_review end;

# The classifier's answer, as the gate accepts it: an object whose "answer" (is the change sensitive?)
# and "lasting" (does it make a lasting decision?) are each yes, no or unsure, and whose "reason" is a
# string. It gives {answer, lasting, reason}, or nothing for anything else. classify (for the local
# call) and run (for the action's output) both use it, so the two accept the same answers.
def classifier_answer:
  select(type == "object" and (.answer | IN("yes", "no", "unsure")) and (.lasting | IN("yes", "no", "unsure"))
         and (.reason | type) == "string")
  | {answer, lasting, reason};

# The test of the action's log, the session's messages, read with jq -s. It holds when the log is one
# list with exactly one init message, whose tools hold at most StructuredOutput and whose MCP servers
# are none. run (for the classifier) and digest (for the summary) both apply it before they use an answer.
def ran_without_tools:
  length == 1 and (.[0] | type == "array")
  and ([.[0][] | select(type == "object" and .type == "system" and .subtype == "init")] as $init
       | ($init | length) == 1
         and ($init[0].tools | type == "array" and all(.[]; . == "StructuredOutput"))
         and ($init[0] | (has("mcp_servers") | not) or .mcp_servers == null or .mcp_servers == []));

# The model's release summary, as the digest accepts it: {changes, before_merge}, each a list of
# {text, prs}. text goes through prose, and prs keeps the first 10 numbers that are in $numbers, once
# each. An item with no text or no PR left is dropped, then changes keeps 8 and before_merge 5. It
# gives nothing when the answer has another shape or no change is left.
def summary_answer($numbers):
  def items($n):
    [.[] | select(type == "object" and (.text | type) == "string" and (.prs | type) == "array")
     | {text: (.text | prose),
        prs: (reduce .prs[] as $p ([];
                if length < 10 and any($numbers[]; . == $p) and (any(.[]; . == $p) | not) then . + [$p] else . end))}
     | select(.text != "" and (.prs | length) > 0)][:$n];
  select(type == "object" and (.changes | type) == "array" and (.before_merge | type) == "array")
  | {changes: (.changes | items(8)), before_merge: (.before_merge | items(5))}
  | select(.changes | length > 0);

# The words for a reason from gate.jq: an object {code, detail} and, for the classifier's reasons, the
# classifier's own sentence in "why". Both the gate comment (apply) and the digest use these. A reason
# the wording below doesn't know still gets a sentence with its detail in a code span, never nothing.
# A detail can end in "; sign-off dropped: <cause>" (one per cause), or be a cause alone.
def detail_parts:
  (.detail // "" | tostring) as $d
  | if $d | startswith("sign-off dropped: ") then {base: null, causes: [$d | ltrimstr("sign-off dropped: ")]}
    else ($d | split("; sign-off dropped: ")) as $p | {base: ($p[0] // ""), causes: $p[1:]} end;

# The classifier's text as plain words, cut at $max characters, or "" when there is none. It is run once,
# where the text is shown: prose does not give the same text back when it is run twice. A text that
# gate.jq cut ends in "...". That is set aside while prose cleans the rest, then put back, so the
# result ends in "..." once.
def why_text($max):
  (.why | if type == "string" then
            if endswith("...") then
              (.[:-3] | prose($max)) as $t | if $t == "" or ($t | endswith("...")) then $t else $t + "..." end
            else prose($max) end
          else "" end);

def plain_name:
  tostring | {"path": "protected files", "size": "the size limit", "deleted-tests": "deleted tests",
              "needs-review": "the `needs-review` label", "default-branch": "the default branch",
              "paused": "paused auto-merge", "sensitive": "a sensitive change", "lasting-decision": "a lasting decision", "classifier-failed": "a classifier failure",
              "gate-error": "a gate error", "no-proof": "missing proof", "other-base": "a branch the gate does not pass",
              "shared-head": "a shared head commit"}[.] // span;

# A sentence for a reason the wording has no case for.
def generic_sentence($code; $detail):
  "The gate flagged this PR for \($code | plain_name)" + (if $detail == "" then "." else ": \($detail | span)." end);

# One sentence per problem in the PR description.
def proof_sentence:
  if . == "## Verification is missing or empty" then "The `## Verification` section is missing or empty."
  elif . == "## How to undo is missing or empty" then "The `## How to undo` section is missing or empty."
  elif startswith("## Verification needs a Level: ") then
    "The `## Verification` section needs a `Level:` line that says \(ltrimstr("## Verification needs a Level: "))."
  else "The PR description has a proof problem: \(span)." end;

# Whether the sentence for a reason is the lead of one that shows the classifier's own text.
def shows_why($code; $text):
  ($code | IN("sensitive", "lasting-decision", "classifier-failed")) and ($text | startswith("carried over") | not);

# The sentences for the reason itself, without any cause. $text is the detail to word.
def core_sentences($code; $text):
  def with_why($lead): $lead + ".";
  if $code == "path" and ($text | startswith("touches ")) then
    ["It changes protected files: \($text | ltrimstr("touches ") | span)."]
  elif $code == "path" and ($text | startswith("adds or changes a symlink: ")) then
    ["It adds or changes a symlink: \($text | ltrimstr("adds or changes a symlink: ") | span)."]
  elif $code == "path" and ($text | startswith("changes a submodule pointer: ")) then
    ["It changes a submodule pointer: \($text | ltrimstr("changes a submodule pointer: ") | span)."]
  elif $code == "deleted-tests" and ($text | startswith("deletes ")) then
    ["It deletes test files: \($text | ltrimstr("deletes ") | span)."]
  elif $code == "size" then
    ["It is over the size limit of 100 files or 2,000 changed lines" + (if $text == "" then "." else ": \($text | sub(" without lockfiles$"; ", lockfiles not counted") | span)." end)]
  elif $code == "needs-review" and ($text | startswith("needs-review was taken off")) then
    ["The `needs-review` label was taken off, but the gate did not see you do it. To release the PR, add the label and remove it again."]
  elif $code == "needs-review" then ["It carries the `needs-review` label."]
  elif $code == "default-branch" and ($text | startswith("targets ")) then
    ["It targets the default branch, \($text | ltrimstr("targets ") | span)."]
  elif $code == "paused" then ["Auto-merge is paused."]
  elif $code == "gate-error" then ["The gate could not trust what it read" + (if $text == "" then "." else ": \($text | span)." end)]
  elif $code == "no-proof" then
    [$text | split("; ")[] | select(length > 0) | proof_sentence] | if length > 0 then . else [generic_sentence($code; $text)] end
  elif $code == "other-base" and ($text | startswith("targets ")) then
    ["It targets \($text | ltrimstr("targets ") | span). The gate passes only PRs into `dev` or the default branch."]
  elif $code == "shared-head" and ($text | startswith("same head as ")) then
    ($text | ltrimstr("same head as ")) as $prs
    | " edit this PR's description or push to it, so the gate runs again." as $then
    | if $prs | contains(", ") then ["PRs \($prs | span) have the same head commit. Once only one of them is open," + $then]
      else ["PR \($prs | span) has the same head commit. Once one of the two is closed," + $then] end
  elif $code == "sensitive" then
    if $text | startswith("carried over") then ["The classifier flagged this at your earlier sign-off, and that still applies."]
    elif $text | startswith("the classifier flagged the files changed since sign-off") then
      [with_why("The classifier judged the files changed since your sign-off sensitive")]
    else [with_why("The classifier judged the change sensitive")] end
  elif $code == "lasting-decision" then
    if $text | startswith("carried over") then ["The classifier found a lasting decision at your earlier sign-off, and that still applies."]
    elif $text | startswith("the classifier found a lasting decision in the files changed since sign-off") then
      [with_why("The classifier found a lasting decision in the files changed since your sign-off")]
    else [with_why("The classifier found a lasting decision in the change")] end
  elif $code == "classifier-failed" then
    if $text | startswith("carried over") then
      ["At your earlier sign-off the classifier gave no usable answer, so the gate treated the change as sensitive, and that still applies."]
    elif $text | startswith("no usable classifier answer for the files changed since sign-off") then
      [with_why("The classifier gave no usable answer for the files changed since your sign-off, so the gate treats them as sensitive")]
    else [with_why("The classifier gave no usable answer, so the gate treats the change as sensitive")] end
  else [generic_sentence($code; $text)] end;

# Why a sign-off was dropped, as one sentence. $code is the code of the reason it is on.
def cause_sentence($code):
  def lead: "Your sign-off was dropped because ";
  if . == "the PR has no proof" then lead + "the description has no proof."
  elif . == "the PR targets a branch the gate does not pass" then lead + "the PR targets a branch the gate does not pass."
  elif . == "another open PR has the same head commit" then lead + "another open PR has the same head commit."
  elif . == "the gate's facts can't be trusted" then lead + "the gate could not trust what it read."
  elif startswith("no usable content hash or status for ") then
    lead + "the gate could not read a content hash or status for \(ltrimstr("no usable content hash or status for ") | span)."
  elif . == "the sign-off record is missing from the facts" then lead + "the gate could not find your sign-off record."
  elif . == "the sign-off record is malformed" then lead + "the gate could not read your sign-off record."
  elif endswith(" was not there when you signed off") then lead + "this reason was not there when you signed off."
  elif test(" needs a fresh sign-off after a content change to ") then
    lead + "these files changed after you signed off: \(split(" needs a fresh sign-off after a content change to ")[1] | span)."
  elif startswith("changed since sign-off, ") then
    ltrimstr("changed since sign-off, ") as $r
    | if $code == "path" and ($r | startswith("touches ")) then lead + "protected files changed after you signed off: \($r | ltrimstr("touches ") | span)."
      elif $code == "path" and ($r | startswith("adds or changes a symlink: ")) then lead + "a symlink was added or changed after you signed off: \($r | ltrimstr("adds or changes a symlink: ") | span)."
      elif $code == "path" and ($r | startswith("changes a submodule pointer: ")) then lead + "a submodule pointer changed after you signed off: \($r | ltrimstr("changes a submodule pointer: ") | span)."
      elif $code == "deleted-tests" and ($r | startswith("deletes ")) then lead + "test files were deleted after you signed off: \($r | ltrimstr("deletes ") | span)."
      elif $code == "size" then lead + "the files that changed after you signed off are over the size limit: \($r | sub(" without lockfiles$"; ", lockfiles not counted") | span)."
      elif $code == "gate-error" then lead + "the gate could not trust the files that changed after you signed off: \($r | span)."
      else lead + "of a change after you signed off: \($r | span)." end
  elif endswith(" left the PR after you signed off") then
    lead + "these files left the PR after you signed off: \(rtrimstr(" left the PR after you signed off") | span)."
  elif startswith("the approved label was put on by someone else") then
    lead + "someone else put the `approved` label on."
  elif startswith("signed off before the gate could record it") then
    lead + "the gate could not record the `approved` label as your sign-off."
  elif startswith("the classifier flagged the files changed since sign-off") then
    lead + "the classifier judged the files changed after you signed off sensitive."
  elif startswith("the classifier found a lasting decision in the files changed since sign-off") then
    lead + "the classifier found a lasting decision in the files changed after you signed off."
  elif startswith("no usable classifier answer for the files changed since sign-off") then
    lead + "the classifier gave no usable answer for the files changed after you signed off."
  else lead + "of this: \(span)." end;

# {base, quote, causes}: the sentences for a reason, the classifier's own text to quote under them (or ""),
# and the sentences for why a sign-off was dropped.
def reason_parts:
  (.code // "" | tostring) as $code
  | why_text(600) as $why
  | detail_parts as $p
  | def quote($text): if $why != "" and shows_why($code; $text) then $why else "" end;
    if $p.base == null then
      ($p.causes[0]) as $c
      | if ($code | IN("sensitive", "lasting-decision", "classifier-failed"))
           and ($c | test("^(the classifier flagged|the classifier found a lasting decision in|no usable classifier answer for) the files changed since sign-off"))
        then {base: core_sentences($code; $c), quote: quote($c), causes: []}
        else {base: [$c | cause_sentence($code)], quote: "", causes: []} end
    else {base: core_sentences($code; $p.base), quote: quote($p.base), causes: [$p.causes[] | cause_sentence($code)]} end;

# The bullets of a list of reasons, one per sentence about the reason, with the causes on the last
# bullet of their reason. A cause that was already said on an earlier bullet is not said again. The
# classifier's text comes last in its bullet: after a label, alone on a quoted line indented to the
# bullet's text, so the quote holds that text and nothing the gate wrote. It ends in ".", "!" or "?".
def reason_bullets:
  reduce .[] as $r ({seen: [], out: []};
    . as $acc
    | ($r | reason_parts) as $p
    | ([$p.causes[] | select(. as $s | $acc.seen | any(.[]; . == $s) | not)] | unique) as $fresh
    | (if ($p.base | length) == 0 then ["The gate flagged this PR."] else $p.base end) as $b
    | .seen += $fresh
    | .out += [range(0; $b | length) as $i
               | $b[$i]
                 + (if $i == ($b | length) - 1 and ($fresh | length) > 0 then " " + ($fresh | join(" ")) else "" end)
                 + (if $i == ($b | length) - 1 and $p.quote != ""
                    then " The classifier's reason:\n  > " + $p.quote + (if $p.quote | test("[.!?]$") then "" else "." end)
                    else "" end)])
  | .out;

# A reason as a clause for the digest: "it changes protected files (`a, b`)".
def reason_clause:
  (.code // "" | tostring) as $code
  | why_text(300) as $why
  | (detail_parts.base // "") as $d
  | def item($x): if $x == "" then "" else " (\($x | span))" end;
    def text_item: if $why == "" then "" else " (\($why | if endswith(".") and (endswith("...") | not) then .[:-1] else . end))" end;
    if $code == "path" and ($d | startswith("adds or changes a symlink: ")) then "it adds or changes a symlink" + item($d | ltrimstr("adds or changes a symlink: "))
    elif $code == "path" and ($d | startswith("changes a submodule pointer: ")) then "it changes a submodule pointer" + item($d | ltrimstr("changes a submodule pointer: "))
    elif $code == "path" then "it changes protected files" + item($d | ltrimstr("touches "))
    elif $code == "deleted-tests" then "it deletes test files" + item($d | ltrimstr("deletes "))
    elif $code == "size" then "it is over the size limit" + item($d | sub(" without lockfiles$"; ", lockfiles not counted"))
    elif $code == "needs-review" and ($d | startswith("needs-review was taken off")) then "it carried the `needs-review` label, which the gate did not see you remove"
    elif $code == "needs-review" then "it carries the `needs-review` label"
    elif $code == "default-branch" then "it targets the default branch" + item($d | ltrimstr("targets "))
    elif $code == "paused" then "auto-merge was paused"
    elif $code == "sensitive" then "the classifier judged it sensitive" + text_item
    elif $code == "lasting-decision" then "the classifier found a lasting decision in it" + text_item
    elif $code == "classifier-failed" then "the classifier gave no usable answer" + text_item
    elif $code == "gate-error" then "the gate could not trust what it read" + item($d)
    elif $code == "no-proof" then "its description was missing proof"
    elif $code == "other-base" then "it targets a branch the gate does not pass" + item($d | ltrimstr("targets "))
    elif $code == "shared-head" then "another open PR has the same head commit" + item($d | ltrimstr("same head as "))
    else "the gate raised a flag this digest has no name for" + item($code) end;

# The path and fingerprint rules. The gate and the review both use them, so the two match paths and
# tell a changed file the same way.

# The patterns every repo gets: CI, dependencies, build, deploy and test config, and the files that tell
# git or GitHub how to treat other files (.gitattributes, .gitmodules, CODEOWNERS). Each name matches in
# any folder, after a slash or at the start. .github/ matches only at the root, where GitHub reads it,
# and so does REVIEW.md, the reviewer's rules, which the review reads from the default branch's root.
def common_paths:
  "^\\.github/|^REVIEW\\.md$|(^|/)(\\.claude/|\\.gitattributes$|\\.gitmodules$|CODEOWNERS$|package\\.json$|bun\\.lockb?$|package-lock\\.json$|pnpm-lock\\.yaml$|yarn\\.lock$|pyproject\\.toml$|uv\\.lock$|requirements[^/]*\\.txt$|environment\\.ya?ml$|\\.bun-version$|\\.python-version$|\\.nvmrc$|Dockerfile|docker-compose|wrangler\\.(toml|jsonc?)$|vercel\\.json$|netlify\\.toml$|fly\\.toml$|tsconfig[^/]*\\.json$|playwright\\.config|vitest\\.config|jest\\.config|pytest\\.ini$|conftest\\.py$|lighthouserc)";

# Lines of .github/risk-paths: comments, blank lines and CR are dropped.
def repo_patterns:
  [.risk_paths[] | strings | gsub("\r"; "") | sub("#.*"; "") | select(test("^\\s*$") | not)];

def valid_pattern: . as $p | try ("" | test($p) | true) catch false;

# A file's fingerprint is "<sha> <status> <previous_path or ->", so a status or rename change counts.
# Any mode but a plain file's follows the status, as in "<sha> added:120000 -": the same content turned
# into a symlink, or made executable, is a change too.
def fingerprint:
  "\(.sha) \(.status)\(.mode | if type == "string" and . != "100644" then ":" + . else "" end) "
  + (.previous_path | if type == "string" and length > 0 then . else "-" end);

# The second call's list, for review-read and review.jq. Whether an item with a listed finding's id
# says the report made that finding again.
def repeats: .state == "open" and (.repeated == true or (.line | type) == "number" or .from_push == true);
# Whether an item of the list is a new finding though it carries an id, so that it isn't lost. It is
# open, and one of these holds: its id is a fixed finding's or no finding's; or its file is not the
# finding's, and the finding is closed or listed, or open with another item under its id in a file
# other than this item's. A listed one needs no repeat: an item with no line in another file would
# otherwise be lost. $findings are the record's, each with its id, state and path. $items is the list's
# findings as they came.
def new_despite_id($findings; $items):
  def place: .path | if type == "string" then tidy else . end;
  . as $item
  | place as $here
  | [$findings[] | select(.id == $item.ref)][0] as $old
  | .ref != "new" and .state == "open"
    and ($old == null or $old.state == "fixed"
         or ($here != $old.path
             and if $old.state == "open" then any($items | arrays | .[] | objects; .ref == $item.ref and place != $here)
                 else true end));

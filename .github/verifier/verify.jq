# The verifier's rules. The plan, the record of the runs and the judge's answers in, each claim's
# result out, and the comment on the PR. No I/O. verify-rules runs this with -L pointing at the gate's
# folder, for common.jq, with $what and with $plan, $record, $judge, $counts and $results, each a
# --slurpfile of one file, or of nothing when the run has no use for it, and with $earlier and $about.
#
# Only the recorded exit statuses decide a result. The judge can lower "confirmed" or "held" to
# "unchecked" and put a doubt beside a failure, and nothing else.
#
# A few inputs can't prove a rule, so the report shows "confirmed" as "held for every input tried". The
# word stays in the files, because other scripts read it there.
include "common";

# A whole number is plain digits. jq keeps a spelling such as 1.0, -0 or 1.00000000000000000001, and
# two numbers that look alike once printed must never pass as two ids. (1e0 is read as 1 itself.)
def digits($lo; $hi): . != "" and (test("[^0-9]") | not) and (tonumber | . >= $lo and . <= $hi);
def whole($lo; $hi): type == "number" and (tojson | digits($lo; $hi));
def one_object: length == 1 and (.[0] | type) == "object";
def text_or_null: type == "string" or . == null;
# A model writes some of the texts. An empty or blank one says nothing, so $instead stands for it.
def said($instead): if test("\\S") then . else $instead end;

# --- The shape of each file

# What a probe tries: one to eight texts that say something. Without them "held" would mean nothing.
def inputs: type == "array" and length >= 1 and length <= 8 and all(.[]; type == "string" and test("\\S"));
# Unique ids from 1 to 8 also mean at most eight claims.
def plan_shape:
  (.v | whole(1; 1)) and all(.repo, .old, .new; type == "string") and (.pr | whole(1; 999999999))
  and (.status | IN("ok", "no-claims", "failed", "timeout", "refused"))
  and (.claims | type) == "array" and (.status == "ok" or .claims == [])
  and all(.claims[];
    (.id | whole(1; 8)) and (.kind | IN("new", "kept", "edge")) and all(.text, .expect; type == "string")
    and has("probe") and has("why_not") and all(.probe, .why_not; text_or_null) and (.probe == null) != (.why_not == null)
    and has("tried") and has("untried")
    and (if .probe == null then .tried == null and .untried == null else (.tried | inputs) and (.untried | text_or_null) end))
  and ([.claims[].id] | length == (unique | length));

# A record holds what verify-run writes and no more. Code that broke out of its container can write the
# file, and a long text takes text-check longer than the report job has. So no other key is taken, and an
# output has at most 20,000 characters: verify-run keeps the first 20,000 bytes of one, and a byte makes
# one character at most. The two numbers go together.
def record_shape($ids):
  keys == ["image", "plan_sha", "runs", "v"]
  and (.v | whole(1; 1)) and all(.plan_sha, .image; type == "string") and (.image | length) <= 200 and (.runs | type) == "array"
  and all(.runs[];
    keys == ["claim", "cut", "ms", "output", "side", "status", "timed_out", "try"] and (.output | type == "string" and length <= 20000) and
    (.claim | whole(1; 8) and IN($ids[])) and (.side | IN("old", "new")) and (.try | whole(1; 2)) and (.status | whole(0; 255))
    and all(.timed_out, .cut; type == "boolean") and (.ms | whole(0; 999999999)))
  and ([.runs[] | [.claim, .side, .try]] | length == (unique | length));

def judge_shape:
  (.v | whole(1; 1)) and (.status | type) == "string" and (.answers | type) == "array" and (.status == "ok" or .answers == [])
  and all(.answers[]; (.claim | whole(0; 999999999)) and (.tests_claim | type) == "boolean" and (.reason | type) == "string");

def counts_shape:
  keys == (["claims", "confirmed", "contradicted", "unchecked", "edge_held", "edge_look", "edge_unchecked"] | sort)
  and all(.[]; whole(0; 8))
  and .confirmed + .contradicted + .unchecked == .claims and .claims + .edge_held + .edge_look + .edge_unchecked <= 8;

# The counts that belong to a list of claims with their results.
def tally:
  . as $claims
  | def count(f; $r): [$claims[] | select((.kind | f) and .result == $r)] | length;
    def stated: . != "edge";
    def edge: . == "edge";
    { claims: ([$claims[] | select(.kind | stated)] | length),
      confirmed: count(stated; "confirmed"), contradicted: count(stated; "contradicted"), unchecked: count(stated; "unchecked"),
      edge_held: count(edge; "held"), edge_look: count(edge; "look"), edge_unchecked: count(edge; "unchecked")};

# A full commit id, as git prints it.
def commit: type == "string" and length == 40 and (test("[^0-9a-f]") | not);

# The results of a plan that is ok, as a report takes them.
def results_shape:
  (.v | whole(1; 1)) and (.pr | whole(1; 999999999)) and all(.old, .new; commit) and .status == "ok" and (.claims | type) == "array"
  and all(.claims[];
    (.id | whole(1; 8)) and (.kind | IN("new", "kept", "edge")) and all(.text, .expect; type == "string")
    and (.kind as $kind | .result | IN("unchecked", if $kind == "edge" then "held", "look" else "confirmed", "contradicted" end))
    and has("why") and (.why | type) == (if .result == "unchecked" then "string" else "null" end)
    and has("doubt") and (.doubt == null or ((.doubt | type) == "string" and (.result | IN("contradicted", "look")))))
  and ([.claims[].id] | length == (unique | length))
  and (.counts | type) == "object" and (.counts | counts_shape) and .counts == (.claims | tally);

# --- The results

# What both runs of one version say. Anything short of two runs that ended in time with the same
# verdict is unknown.
def side:
  if length == 2 and all(.[]; .timed_out | not) and .[0].status == .[1].status then
    .[0].status as $s | if $s == 40 then "holds" elif $s == 41 then "fails" elif $s == 42 then "absent" else "unknown" end
  else "unknown" end;

# Why the versions a row needed give no result: the first cause that fits.
def cause:
  if any(.[]; length < 2) then "A run of the probe wasn't recorded."
  elif any(.[][]; .timed_out) then "The probe ran out of time."
  elif any(.[]; .[0].status != .[1].status) then "Two runs of the probe gave different results."
  else "The probe couldn't tell whether the claim holds." end;

def result($r): {result: $r, why: null};
def unchecked($why): {result: "unchecked", why: $why};
def not_found: unchecked("The probe didn't find what the claim is about.");
def gone: . == "fails" or . == "absent";

# The table: the result of one claim from the runs of its probe, $old and $new.
def decide($kind; $old; $new):
  ($old | side) as $o | ($new | side) as $n
  | if $kind == "new" then
      if $n == "fails" then result("contradicted")
      elif $n == "absent" then not_found
      elif $n == "holds" and ($o | gone) then result("confirmed")
      elif $n == "holds" and $o == "holds" then unchecked("The probe passes on the old code too.")
      else unchecked([$old, $new] | cause) end
    elif $kind == "kept" then
      if $o | gone then unchecked("It did not hold before the change either.")
      elif $o == "holds" and $n == "holds" then result("confirmed")
      elif $o == "holds" and $n == "fails" then result("contradicted")
      elif $o == "holds" and $n == "absent" then unchecked("The probe found it in the old code only, so it may have moved or gone.")
      else unchecked([$old, $new] | cause) end
    elif $n == "holds" then result("held")
    elif $n == "fails" then result("look")
    elif $n == "absent" then not_found
    else unchecked([$new] | cause) end;

# The judge on one claim's result. Of several answers about a claim, one that says false wins: $no.
def judged($answers):
  .id as $id | [$answers[] | select(.claim == $id)] as $mine
  | ([$mine[] | select(.tests_claim | not) | .reason | said("The judge gave no reason.")] | .[0]) as $no
  | if .result | IN("confirmed", "held") then
      if $mine == [] then . + unchecked("The judge gave no answer about the probe.")
      elif $no then . + unchecked($no)
      else . end
    elif .result | IN("contradicted", "look") then .doubt = $no
    else . end;

# $judge[0] is missing before the judge has run.
def results($plan; $runs):
  [ $plan.claims[]
    | . as $c
    | def runs_on($s): [$runs[] | select(.claim == $c.id and .side == $s)] | sort_by(.try);
      {id, kind, text, expect}
      + (if $c.probe == null then unchecked($c.why_not | said("The model gave no reason.")) else decide($c.kind; runs_on("old"); runs_on("new")) end)
      + {doubt: null}
    | if $judge == [] then . else judged($judge[0].answers) end ] as $claims
  | $plan | {v: 1, pr, old, new, status, claims: $claims, counts: ($claims | tally)};

# --- The line of the sign-off

def part($n; $words): if $n > 0 then "\($n) \($words)" else empty end;
# The parts between $lead and $end, or nothing when there are none.
def phrase($lead; parts; $end): [parts] | if . == [] then "" else $lead + join(", ") + $end end;
def claim_parts: part(.contradicted; "contradicted"), part(.unchecked; "not checked");
def edge_parts: part(.edge_look; "worth a look"), part(.edge_unchecked; "not checked"), part(.edge_held; "held");
# $earlier is null, or the digits of how many claims an earlier report on the PR named:
# [contradicted, worth a look].
def earlier_parts:
  if $earlier then ($earlier | map(tonumber)) as [$c, $l] | part($c; "contradicted"), part($l; "worth a look") else empty end;
def line:
  phrase(""; "\(.confirmed) of \(.claims) held", claim_parts; "") + phrase("; edge cases: "; edge_parts; "")
  + phrase("; earlier: "; earlier_parts; "");

# --- The report: a comment that the app posts on the PR
#
# A model or the PR's code wrote the texts in it. Each one goes through words, which puts it on one
# line, or through shown and fence, which put it in a code block.

# Whether the files of a report belong together: the results must be those of this plan and this
# record, but for what a judge may change.
def fits($plan; $runs):
  def fixed: {v, pr, old, new, status, claims: [.claims[] | {id, kind, text, expect}]};
  results($plan; $runs) as $before
  | fixed == ($before | fixed)
    and all([.claims, $before.claims] | transpose[];
      (.[0] | [.result, .why]) == (.[1] | [.result, .why]) or (.[0].result == "unchecked" and (.[1].result | IN("confirmed", "held"))));

# Without the characters nobody sees, some of which can spell out hidden text: the ones that Unicode
# lists as drawn as nothing (Default_Ignorable_Code_Point), and the blank braille pattern. An emoji
# loses its variation selector and its joins with these, and stays an emoji.
def visible:
  explode
  | map(select(. < 173 or ((. == 173 or . == 847 or . == 4447 or . == 4448 or . == 6068 or . == 6069 or (. >= 6155 and . <= 6159)
      or (. >= 8203 and . <= 8205) or (. >= 8288 and . <= 8303) or . == 10240 or . == 12644 or (. >= 65024 and . <= 65039)
      or . == 65279 or . == 65440 or (. >= 65520 and . <= 65528) or (. >= 113824 and . <= 113827)
      or (. >= 119155 and . <= 119162) or (. >= 917504 and . <= 921599)) | not)))
  | implode;

# prose leaves bold, italics, strikethrough and emoji codes working. Here they could pass for a label
# of the report, so they are escaped too, except in the code spans that prose lets stand. The "x" keeps
# prose from escaping the first character: these words never start a line. $quoted is for a text that
# the report puts in double quotes. Its own become single ones, and single ones in a row become one, so
# it can't close the report's and go on. In a code span a quote stays, because there it can matter.
def words($quoted):
  "x" + visible | prose(301) | .[1:] | ltrimstr(" ")
  | [split("`") | to_entries[]
     | if .key % 2 == 1 then .value
       else .value
         | if $quoted then gsub("[\"\u201c-\u201f\u2033\u275d\u275e\u301d-\u301f\uff02]"; "'") | gsub("['\u2018-\u201b]{2,}"; "'") else . end
         | gsub(":(?=[A-Za-z0-9_+-]+:)"; ":" + ([8203] | implode)) | gsub("(?<c>[\\\\*_~])"; "\\\(.c)") end]
  | join("`") | if . == "" then "(no text)" else . end;
def stopped: if test("[.!?]$") then . else . + "." end;
def sentence($quoted): words($quoted) | stopped;
def sentence: sentence(false);

# A probe or an output with its lines and tabs, and a space for every other control character.
def shown: [split("\n")[] | [split("\t")[] | tidy] | join("\t")] | join("\n") | visible | rtrimstr("\n");
def blank: test("\\S") | not;
# In a code block with one backtick more than the longest run in the text, and three at least. GitHub's
# parser counts no further than 255, so there a longer run could close any block: a zero-width space
# after each 200 backticks keeps every run short. A split stays fast on a long text, where a regular
# expression does not: each empty piece is one more backtick of the same run.
def fence($language):
  ("`" * 200) as $most
  | split($most) | join($most + ([8203] | implode))
  | ("x\(.)x" | [2, foreach split("`")[] as $piece (1; if $piece == "" then . + 1 else 1 end)] | max + 1) as $n
  | "\("`" * $n)\($language)\n\(.)\n\("`" * $n)";

def failed: IN("contradicted", "look");
def thing: if .kind == "edge" then "edge case" else "claim" end;
# The first line of a claim.
def headed:
  (if .result == "contradicted" then "Contradicted" elif .result == "confirmed" then "Held for every input tried"
   elif .result == "look" then "Edge case worth a look" elif .result == "held" then "Edge case held for every input tried"
   elif .kind == "edge" then "Edge case not checked" else "Not checked" end) as $label
  | "**\($label):** \"\(.text | sentence(true))\"";
def expected: "Expected: " + (.expect | sentence);
def reason: "Reason: " + (.why | sentence);

# The two runs of a claim's probe on one version, with null for a run that wasn't recorded.
def runs_on($runs; $side): .id as $id | [(1, 2) as $try | [$runs[] | select(.claim == $id and .side == $side and .try == $try)][0]];
# What one run gave for a $thing. It is the probe's answer and not the result, which the judge may have
# lowered.
def said_by_run($thing):
  if . == null then "not recorded."
  else (if .timed_out then "the probe ran out of time."
        elif .status == 40 then "the probe answered that every input it tried gave the expected result."
        elif .status == 41 then "the probe answered that an input gave another result."
        elif .status == 42 then "the probe answered that what the \($thing) is about isn't there."
        else "the probe ended with status \(.status), which is no answer." end)
    + (if .cut then " The record has only the start of the output." else "" end) end;

# What the probe of a claim tried and what it left out, as two pieces like those below. $asked is the claim
# in the plan. The list of a failure is dropped when the claim's text names every input on it. An input of
# one or two characters can be in a text by chance, so it doesn't count as named.
def tried($asked; $place):
  def plain: " \(.[:300] | ascii_downcase) " | gsub("[`\"',.;:\\s]+"; " ");
  (.text | plain) as $said | "\n  Tried (\($asked.tried | length)): " as $label
  | (if (.result | failed) and all($asked.tried[]; plain as $input | ($input | length > 4) and ($said | contains($input))) then empty
     else {text: ($label + ($asked.tried | map(words(false)) | join("; ") | stopped)), instead: ($label + "The list was left out."), what: "input list", order: [7, -$place]} end),
    ($asked.untried // empty
     | {text: "\n  Not tried: \(sentence)", instead: "\n  Not tried: The text was left out.", what: "\"Not tried\" text", order: [8, -$place]});

# A claim in the list at the top, in pieces as below. The lines after the first are indented, so they stay
# in the item. One with no probe isn't shown again below, so its expected result is here, for a check by
# hand. What was tried and what wasn't can be left out too, after everything else.
def item($runs; $asked; $place):
  (if .result == "unchecked" then headed + "\n" + reason + (if $asked.probe then "" else "\n" + expected end)
  elif .result | failed then
    runs_on($runs; "new")[0] as $run
    # Blanks at the end would take up the excerpt. The look-behind tries a run of blanks only from its
    # start, which keeps a long one in the middle of an output fast.
    | ($run.output | shown | sub("(?<!\\s)\\s+$"; "")) as $output
    # The line that decides tends to come last. A record that was cut doesn't have the end of the output.
    | ($output | length > 300) as $long
    | [headed, expected,
       (if $output | blank then
          # A probe whose record was cut printed more than the blanks that were recorded.
          (if $run.cut then "What was recorded of the output on the new code is blank." else "The probe printed nothing on the new code." end)
        else
          (if $run.cut then (if $long then "The last 300 characters that were recorded of the" else "What was recorded of the" end)
           else (if $long then "The last 300 characters of the" else "The" end) end) + " output on the new code:",
          ($output[-300:] | fence("")) end),
       (.doubt // empty | "The judge doubts this probe: " + sentence)] | join("\n")
  else headed end
  | {top: true, text: ((if $place == 0 then "" else "\n" end) + "- " + gsub("\n(?=[^\n])"; "\n  "))}),
  (select(.result != "unchecked") | tried($asked; $place) | .top = true);

# A claim with its probe and outputs, in pieces. A piece with an order can be left out, the lowest order
# first, and then instead stands for it. Claims that held go first, then what was not checked and the
# edge cases that held, and the failures last. Each of these loses its outputs and then its probes. The
# claim that is shown last goes first ($place), and the old code's outputs go before the new one's. The
# reasons go after all of these, because the list at the top has them too.
def pieces($place; $probe; $runs):
  (if .result == "confirmed" then 0 elif .result | failed then 4 else 2 end) as $class | thing as $thing | . as $claim
  | {text: headed},
    (if .result == "unchecked" then
       {text: ("\n" + reason), instead: "\nReason: It is in the list above.", order: [6, -$place]}
     else empty end),
    {text: ((if .result | failed then "" else "\n" + expected end) + "\n\n")},
    {text: ("Probe:\n" + ($probe | shown | fence("bash")) + "\n\n"), instead: "The probe was left out.\n\n", what: "probe", order: [$class + 1, -$place]},
    (["Old", "old"], ["New", "new"] | . as [$name, $side]
     | ($claim | runs_on($runs; $side)) as [$one, $two]
     | (if ([$one, $two] | map({status, timed_out, output, cut}) | .[0] == .[1]) then ["both runs", $one, 0] else ["run 1", $one, -1], ["run 2", $two, -2] end)
     | . as [$which, $run, $try]
     | ($run.output // "" | shown) as $output
     | {text: ("\($name) code, \($which): " + ($run | said_by_run($thing)))},
       (if $run == null then {text: "\n\n"}
        elif $output | blank then
          {text: ((if $run.cut then " What was recorded of the output is blank." else " The probe printed nothing." end) + "\n\n")}
        else {text: ("\n" + ($output | fence("")) + "\n\n"), instead: " The output was left out.\n\n", what: "output",
              order: [$class, -$place, (if $side == "old" then 0 else 1 end), $try]} end));

# GitHub's limit is 65,536 characters. It doesn't say of which kind, so a character past U+FFFF counts
# as two, as in UTF-16.
def units: length + ([explode[] | select(. > 65535)] | length);

# The pieces, with enough of them left out to save $over characters.
def leave_out($over):
  (reduce ([to_entries[] | select(.value.order) | {key, order: .value.order, gain: ((.value.text | units) - (.value.instead | units))}]
           | sort_by(.order)[] | select(.gain > 0)) as $cut
     ({over: $over, gone: []}; if .over > 0 then .over -= $cut.gain | .gone += [$cut.key] else . end) | .gone) as $gone
  | [to_entries[] | .key as $key | .value | if any($gone[]; . == $key) then {top, text: .instead, left_out: .what} else . end];

def many($n; $one): "\($n) \($one)\(if $n == 1 then "" else "s" end)";
def earlier_line: phrase("Earlier reports on this PR: "; earlier_parts; ".") | select(. != "");

def report($plan; $record):
  .new as $new | .old as $old | .counts as $counts
  | (.claims | sort_by(.result as $r | ["contradicted", "look", "unchecked", "confirmed", "held"] | index($r))) as $claims
  | [range($claims | length) as $i | $claims[$i]
     | .id as $id | ($plan.claims[] | select(.id == $id)) as $asked
     | item($record.runs; $asked; $i), ($asked.probe // empty | . as $probe | $claims[$i] | pieces($i; $probe; $record.runs))] as $pieces
  | def comment:
      map(.left_out // empty) as $gone
      | (map(select(.top).text) | add) as $list
      | map(select(.top | not))
      | [ "<!-- agent-verify \($new) \($record.plan_sha) -->",
          "**Verifier: \($counts.confirmed) of \(many($counts.claims; "claim")) held for every input tried" + ($counts | phrase(", "; claim_parts; "") + "." + phrase(" Edge cases: "; edge_parts; "."))
            + "** " + (if $record.runs == [] then "No \(if . == [] then "probe ran" else "run was recorded" end) on commit `\($new[:7])`." else "Ran commit `\($new[:7])` against `\($old[:7])`, where its branch left `dev`." end),
          earlier_line,
          ($list // empty),
          (if . == [] then empty else
             (if $gone == [] then "Every probe and its output are below." else "The probes and outputs that fit are below." end)
               + (if $record.runs == [] then "" else " Each probe ran beside the PR's code, so code written to fool a probe could have done it." end)
               + (if $counts.confirmed + $counts.edge_held == 0 then "" else " \"Held\" speaks only for the inputs that were tried, and another one can still fail." end)
               + (if any($pieces[]; .what == "input list") then " The lists of inputs are in the words of the model that wrote the probes." else "" end),
             (if $gone == [] then empty else
                "Left out to keep this comment under GitHub's size limit: "
                + ([("output", "probe", "input list", "\"Not tried\" text") as $what | ([$gone[] | select(. == $what)] | length) as $n | select($n > 0) | many($n; $what)]
                   | (.[:-1] | join(", ")) + (if length > 1 then " and " else "" end) + .[-1])
                + ". The run's record has \(if $gone | length == 1 then "it" else "them" end)." end),
             "<details>\n<summary>Probes and outputs</summary>\n\n\(map(.text) | add)</details>" end),
          "React with 👍 if this matches what you see, and 👎 if it doesn't." ]
      | join("\n\n");
  # 300 characters are kept for the line on what was left out.
  ($pieces | comment) as $whole
  | ($whole | units) as $size
  | if $size <= 65000 then $whole else $pieces | leave_out($size - 64700) | comment end;

# The report on a PR that was not verified. $about is [the cause, the PR's number, the new commit].
def not_verified:
  $about as [$cause, $pr, $new]
  | [ "<!-- agent-verify \($new) -->",
      "**Verifier: commit `\($new[:7])` was not verified.** "
        + { none: "The PR's description claims nothing that a test could show.",
            plan: "The claims or the probes could not be written.",
            run: "The probes could not be run.",
            text: "The report held what looks like a credential, so none of it is shown." }[$cause]
        + " Start the verifier again with `gh workflow run verify.yml -f pr=\($pr)`.",
      earlier_line ] | join("\n\n");
def about_ok:
  (.[0] | IN("none", "plan", "run", "text")) and (.[1] | digits(1; 999999999) and (startswith("0") | not)) and (.[2] | commit);

# --- One run of the program

if $what == "plan shape" then $plan | one_object and (.[0] | plan_shape)
elif $what == "record shape" then $record | one_object and (.[0] | record_shape([$plan[0].claims[].id]))
elif $what == "judge shape" then $judge | one_object and (.[0] | judge_shape)
elif $what == "counts shape" then $counts | one_object and (.[0] | counts_shape)
elif $what == "results shape" then $results | one_object and (.[0] | results_shape)
elif $what == "results" then results($plan[0]; $record[0].runs)
elif $what == "earlier" then $earlier | all(.[]; digits(0; 999))
elif $what == "line" then $counts[0] | line
elif $what == "fits" then $results[0] | fits($plan[0]; $record[0].runs)
elif $what == "report" then $results[0] | report($plan[0]; $record[0])
elif $what == "about" then $about | about_ok
elif $what == "not verified" then not_verified
else error("unknown form") end

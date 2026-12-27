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
include "visible" {search: "./"};

# A whole number is plain digits. jq keeps a spelling such as 1.0, -0 or 1.00000000000000000001, and
# two numbers that look alike once printed must never pass as two ids. (1e0 is read as 1 itself.)
def digits($lo; $hi): . != "" and (test("[^0-9]") | not) and (tonumber | . >= $lo and . <= $hi);
def whole($lo; $hi): type == "number" and (tojson | digits($lo; $hi));
def one_object: length == 1 and (.[0] | type) == "object";
def text($most): type == "string" and length <= $most;
def text_or_null($most): . == null or text($most);
# A model writes some of the texts. An empty or blank one says nothing, so $instead stands for it.
def said($instead): if test("\\S") then . else $instead end;

# --- The shape of each file

# What a probe tries: one to eight texts that say something. Without them "held" would mean nothing.
def inputs: type == "array" and length >= 1 and length <= 8 and all(.[]; text(100) and test("\\S"));
# Unique ids from 1 to 8 also mean at most eight claims. verify-read cuts the texts to the lengths here, and
# with them the report always fits into a comment on GitHub.
def plan_shape:
  (.v | whole(1; 1)) and all(.repo, .old, .new; type == "string") and (.pr | whole(1; 999999999))
  and (.status | IN("ok", "no-claims", "failed", "timeout", "refused"))
  and (.claims | type) == "array" and (.status == "ok" or .claims == [])
  and all(.claims[];
    (.id | whole(1; 8)) and (.kind | IN("new", "kept", "edge")) and all(.text, .expect; text(300))
    and has("probe") and has("why_not") and (.probe | text_or_null(8000)) and (.why_not | text_or_null(300)) and (.probe == null) != (.why_not == null)
    and has("tried") and has("untried")
    and (if .probe == null then .tried == null and .untried == null else (.tried | inputs) and (.untried | text_or_null(200)) end))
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

# Why the versions a row needed give no result: the first cause that fits. $no_tell is for runs that
# agree and give no verdict.
def cause($no_tell):
  if any(.[]; length < 2) then "A run of the probe wasn't recorded."
  elif any(.[][]; .timed_out) then "The probe ran out of time."
  elif any(.[]; .[0].status != .[1].status) then "Two runs of the probe gave different results."
  else $no_tell end;
def cause: cause("The probe couldn't tell whether the claim holds.");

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
      elif $o == "holds" then unchecked([$old, $new] | cause("The probe held on the old code, but couldn't tell on the new one."))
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
# How every line of the sign-off ends, whether or not it has counts.
def ending: phrase("; earlier: "; earlier_parts; "");
def line:
  phrase(""; "\(.confirmed) of \(.claims) held", claim_parts; "") + phrase("; edge cases: "; edge_parts; "") + ending;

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

# An output with its lines and tabs, and a space for every other control character.
def shown: [split("\n")[] | [split("\t")[] | tidy] | join("\t")] | join("\n") | visible | rtrimstr("\n");
def blank: test("\\S") | not;
# In a code block with one backtick more than the longest run in the text, and three at least. GitHub's
# parser counts no further than 255, so there a longer run could close any block: a zero-width space
# after each 200 backticks keeps every run short. A split stays fast on a long text, where a regular
# expression does not: each empty piece is one more backtick of the same run.
def fence:
  ("`" * 200) as $most
  | split($most) | join($most + ([8203] | implode))
  | ("x\(.)x" | [2, foreach split("`")[] as $piece (1; if $piece == "" then . + 1 else 1 end)] | max + 1) as $n
  | "\("`" * $n)\n\(.)\n\("`" * $n)";

def expected: "Expected: " + (.expect | sentence);
# The lines of a list item after its first are indented, so they stay in the item.
def item: "- " + (join("\n") | gsub("\n(?=[^\n])"; "\n  "));

# The end of what the new code gave for a failure, because the line that decides tends to come last: at most
# 300 characters, from the start of a line when that leaves 100 or more. $run is the first of the two runs, which ended
# alike. A record that was cut doesn't have the end of the output.
def shown_output($run):
  # Blanks at the end would take up the excerpt. The look-behind tries a run of blanks only from its start,
  # which keeps a long one in the middle of an output fast.
  ($run.output | shown | sub("(?<!\\s)\\s+$"; "")) as $output
  | ($output | length > 300) as $long
  | if $output | blank then
      # A probe whose record was cut printed more than the blanks that were recorded.
      if $run.cut then "What was recorded of the output on the new code is blank." else "The probe printed nothing on the new code." end
    else
      (if $run.cut then (if $long then "The end of what was recorded of the" else "What was recorded of the" end)
       else (if $long then "The end of the" else "The" end) end) + " output on the new code:",
      ($output | if $long | not then . else .[-301:] | sub("^[^\n]*\n"; "") as $lines | if $lines | length < 100 or length == 301 then .[1:] else $lines end end | fence) end;

# A claim that failed or was not checked. One with no probe has its expected result too, for a check by hand.
def open_item($runs; $asked):
  .id as $id
  | (if .result == "contradicted" then "Contradicted" elif .result == "look" then "Edge case worth a look"
     elif .kind == "edge" then "Edge case not checked" else "Not checked" end) as $label
  | [ "**\($label):** \"\(.text | sentence(true))\"",
      (if .result == "unchecked" then "Reason: " + (.why | sentence), (if $asked.probe then empty else expected end)
       else expected, shown_output([$runs[] | select(.claim == $id and .side == "new" and .try == 1)][0]) end),
      (.doubt // empty | "The judge doubts this failure: " + sentence) ]
  | item;

# A claim that held, with the inputs that its probe tried and those it says it left out.
def held_item($asked):
  [ (if .kind == "edge" then "**Edge case:** " else "" end) + "\"\(.text | sentence(true))\"",
    "Tried (\($asked.tried | length)): " + ($asked.tried | map(words(false)) | join("; ") | stopped),
    ($asked.untried // empty | "Not tried: " + sentence) ]
  | item;

def many($n; $one): "\($n) \($one)\(if $n == 1 then "" else "s" end)";
def earlier_line: phrase("Earlier reports on this PR: "; earlier_parts; ".") | select(. != "");

# The failures and what was not checked stand open, and what held is folded away. The probes and their
# outputs are not in the comment. $about is null or [the address of the run], which keeps them. GitHub takes
# 65,536 characters: eight claims fit with every text as long as plan_shape lets it be.
def report($plan; $record):
  .new as $new | .old as $old | .counts as $counts
  | (.claims | sort_by(.result as $r | ["contradicted", "look", "unchecked", "confirmed", "held"] | index($r))) as $claims
  | def asked: .id as $id | $plan.claims[] | select(.id == $id);
    def holding: .result | IN("confirmed", "held");
    [$claims[] | select(holding) | held_item(asked)] as $held
  | [ "<!-- agent-verify \($new) \($record.plan_sha) -->",
      "**Verifier: \($counts.confirmed) of \(many($counts.claims; "claim")) held for every input tried" + ($counts | phrase(", "; claim_parts; "") + "." + phrase(" Edge cases: "; edge_parts; "."))
        + "** " + (if $record.runs != [] then "Ran commit `\($new[:7])` against `\($old[:7])`."
                   else "No \(if any($plan.claims[]; .probe) then "run was recorded" else "probe ran" end) on commit `\($new[:7])`." end),
      earlier_line,
      ([$claims[] | select(holding | not) | open_item($record.runs; asked)] | select(. != []) | join("\n")),
      (select($held != []) | "<details>\n<summary>What held (\($held | length)), with the inputs that were tried</summary>\n\n\($held | join("\n"))\n\n</details>"),
      (select(any($plan.claims[]; .probe)) | $about // empty | "Every probe and its output are in the [run's artifacts](\(.[0])) for 90 days."),
      "React with 👍 if this report is right about the PR, and 👎 if anything in it is wrong." ]
  | join("\n\n");
def run_ok: length == 1 and (.[0] | test("\\Ahttps://github\\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/actions/runs/[0-9]{1,20}\\z"));

# The report on a PR that was not verified. $about is [the cause, the PR's number, the new commit], and
# behind them the plan's sha when there is one.
def not_verified:
  $about as [$cause, $pr, $new, $plan_sha]
  | [ "<!-- agent-verify \($new)\(if $plan_sha then " failed \($plan_sha)" else "" end) -->",
      "**Verifier: commit `\($new[:7])` was not verified.** "
        + { none: "The PR's description claims nothing that a test could show.",
            plan: "The claims or the probes could not be written.",
            run: "The probes could not be run.",
            text: "The report held what looks like a credential, so none of it is shown." }[$cause]
        + " Start the verifier again with `gh workflow run verify.yml -f pr=\($pr)`.",
      earlier_line ] | join("\n\n");
def about_ok:
  (.[0] | IN("none", "plan", "run", "text")) and (.[1] | digits(1; 999999999) and (startswith("0") | not)) and (.[2] | commit)
  and (length == 3 or (.[3] | length == 64 and (test("[^0-9a-f]") | not)));

# --- One run of the program

if $what == "plan shape" then $plan | one_object and (.[0] | plan_shape)
elif $what == "record shape" then $record | one_object and (.[0] | record_shape([$plan[0].claims[].id]))
elif $what == "judge shape" then $judge | one_object and (.[0] | judge_shape)
elif $what == "counts shape" then $counts | one_object and (.[0] | counts_shape)
elif $what == "results shape" then $results | one_object and (.[0] | results_shape)
elif $what == "results" then results($plan[0]; $record[0].runs)
elif $what == "earlier" then $earlier | all(.[]; digits(0; 999))
elif $what == "line" then $counts[0] | line
elif $what == "ending" then ending
elif $what == "fits" then $results[0] | fits($plan[0]; $record[0].runs)
elif $what == "report" then $results[0] | report($plan[0]; $record[0])
elif $what == "about" then $about | about_ok
elif $what == "run" then $about | run_ok
elif $what == "not verified" then not_verified
else error("unknown form") end

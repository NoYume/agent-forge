# The verifier's rules. The plan, the record of the runs and the judge's answers in, each claim's
# result out. No I/O. verify-rules runs this with $what and with $plan, $record, $judge and $counts,
# each a --slurpfile of one file, or of nothing when the run has no use for it, and with $earlier.
#
# Only the recorded exit statuses decide a result. The judge can lower "confirmed" or "held" to
# "unchecked" and put a doubt beside a failure, and nothing else.

# A whole number is plain digits. jq keeps a spelling such as 1.0, -0 or 1.00000000000000000001, and
# two numbers that look alike once printed must never pass as two ids. (1e0 is read as 1 itself.)
def digits($lo; $hi): . != "" and (test("[^0-9]") | not) and (tonumber | . >= $lo and . <= $hi);
def whole($lo; $hi): type == "number" and (tojson | digits($lo; $hi));
def one_object: length == 1 and (.[0] | type) == "object";
def text_or_null: type == "string" or . == null;
# A model writes some of the texts. An empty or blank one says nothing, so $instead stands for it.
def said($instead): if test("\\S") then . else $instead end;

# --- The shape of each file

# Unique ids from 1 to 8 also mean at most eight claims.
def plan_shape:
  (.v | whole(1; 1)) and all(.repo, .old, .new; type == "string") and (.pr | whole(1; 999999999))
  and (.status | IN("ok", "no-claims", "failed", "timeout", "refused"))
  and (.claims | type) == "array" and (.status == "ok" or .claims == [])
  and all(.claims[];
    (.id | whole(1; 8)) and (.kind | IN("new", "kept", "edge")) and all(.text, .expect; type == "string")
    and has("probe") and has("why_not") and all(.probe, .why_not; text_or_null) and (.probe == null) != (.why_not == null))
  and ([.claims[].id] | length == (unique | length));

def record_shape($ids):
  (.v | whole(1; 1)) and all(.plan_sha, .image; type == "string") and (.runs | type) == "array"
  and all(.runs[];
    (.claim | whole(1; 8) and IN($ids[])) and (.side | IN("old", "new")) and (.try | whole(1; 2)) and (.status | whole(0; 255))
    and all(.timed_out, .cut; type == "boolean") and (.ms | whole(0; 999999999)) and (.output | type) == "string")
  and ([.runs[] | [.claim, .side, .try]] | length == (unique | length));

def judge_shape:
  (.v | whole(1; 1)) and (.status | type) == "string" and (.answers | type) == "array" and (.status == "ok" or .answers == [])
  and all(.answers[]; (.claim | whole(0; 999999999)) and (.tests_claim | type) == "boolean" and (.reason | type) == "string");

def counts_shape:
  keys == (["claims", "confirmed", "contradicted", "unchecked", "edge_held", "edge_look", "edge_unchecked"] | sort)
  and all(.[]; whole(0; 8))
  and .confirmed + .contradicted + .unchecked == .claims and .claims + .edge_held + .edge_look + .edge_unchecked <= 8;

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
  | def count(f; $r): [$claims[] | select((.kind | f) and .result == $r)] | length;
    def stated: . != "edge";
    def edge: . == "edge";
    $plan | {v: 1, pr, old, new, status, claims: $claims, counts: {
      claims: ([$claims[] | select(.kind | stated)] | length),
      confirmed: count(stated; "confirmed"), contradicted: count(stated; "contradicted"), unchecked: count(stated; "unchecked"),
      edge_held: count(edge; "held"), edge_look: count(edge; "look"), edge_unchecked: count(edge; "unchecked")}};

# --- The line of the sign-off

def part($n; $words): if $n > 0 then "\($n) \($words)" else empty end;
# $earlier is null, or the digits of how many claims an earlier report on the PR named:
# [contradicted, worth a look].
def line:
  (["\(.confirmed) of \(.claims) confirmed", part(.contradicted; "contradicted"), part(.unchecked; "not checked")] | join(", "))
  + ([part(.edge_look; "worth a look"), part(.edge_unchecked; "not checked"), part(.edge_held; "held")]
     | if . == [] then "" else "; edge cases: " + join(", ") end)
  + ([if $earlier then ($earlier | map(tonumber)) as [$c, $l] | part($c; "contradicted"), part($l; "worth a look") else empty end]
     | if . == [] then "" else "; earlier: " + join(", ") end);

# --- One run of the program

if $what == "plan" then $plan | one_object and (.[0] | plan_shape)
elif $what == "record" then $record | one_object and (.[0] | record_shape([$plan[0].claims[].id]))
elif $what == "judge" then $judge | one_object and (.[0] | judge_shape)
elif $what == "counts" then $counts | one_object and (.[0] | counts_shape)
elif $what == "results" then results($plan[0]; $record[0].runs)
elif $what == "earlier" then $earlier | all(.[]; digits(0; 999))
elif $what == "line" then $counts[0] | line
else error("unknown form") end

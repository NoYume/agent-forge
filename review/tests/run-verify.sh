#!/usr/bin/env bash
# Tests for the verifier's scripts. So far: verify-rules, which decides each claim's result.
# VERIFY_RULES picks the script under test; the default is the copy in this checkout.
#
# A side of a claim is written as the exit statuses of its runs, the first try first: "40 40" is two
# runs, "40" is one, "-" is none, and T before a status marks a run that ran out of time.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
rules=${VERIFY_RULES:-$here/../../.github/verifier/verify-rules}
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
# is <name> <want> <got>: two whole strings.
is() { n=$((n + 1)); [[ $3 == "$2" ]] || bad "$1: want $2, got ${3:0:400}"; }

sha() { if command -v sha256sum >/dev/null; then sha256sum < "$1"; else shasum -a 256 < "$1"; fi | cut -d' ' -f1; }

# claim <id> <kind> [no-probe]
claim() {
  jq -nc --argjson id "$1" --arg kind "$2" --arg none "${3:-}" '{id: $id, kind: $kind, text: "The text.", expect: "The expected."}
    + if $none == "" then {probe: "#!/bin/bash\nexit 40\n", why_not: null} else {probe: null, why_not: "It needs a network."} end'
}
# plan <claim>...: writes the plan.
plan() {
  printf '%s\n' "$@" | jq -sc '{v: 1, repo: "o/r", pr: 86, old: "a1", new: "b2", status: "ok", claims: .}' > "$tmp/plan.json"
}
# side <claim id> <old|new> <statuses>: prints the runs.
side() {
  local try=0 word timed
  [[ $3 != - ]] || return 0
  for word in $3; do
    try=$((try + 1)); timed=false
    [[ $word != T* ]] || { timed=true; word=${word#T}; }
    jq -nc --argjson c "$1" --arg s "$2" --argjson t "$try" --argjson st "$word" --argjson to "$timed" \
      '{claim: $c, side: $s, try: $t, status: $st, timed_out: $to, ms: 210, output: "out", cut: false}'
  done
}
# record <runs>: writes the record of the plan as it stands.
record() {
  printf '%s' "$1" | jq -sc --arg sha "$(sha "$tmp/plan.json")" '{v: 1, plan_sha: $sha, image: "sha256:0", runs: .}' > "$tmp/record.json"
}
# answer <claim id> <true|false> [reason]
answer() { jq -nc --argjson c "$1" --argjson t "$2" --arg r "${3:-Judged.}" '{claim: $c, tests_claim: $t, reason: $r}'; }
# judge <status> <answer>...: writes the judge's file.
judge() {
  local status=$1; shift
  { (( $# == 0 )) || printf '%s\n' "$@"; } | jq -sc --arg s "$status" '{v: 1, status: $s, answers: .}' > "$tmp/judge.json"
}
# results <judge file or ->: runs the script, leaves rc, out.json and err.
results() {
  rc=0
  "$rules" results "$tmp/plan.json" "$tmp/record.json" "$1" > "$tmp/out.json" 2>"$tmp/err" || rc=$?
}
# got <jq filter>: the filter's value on what was printed, or the exit status and the error.
got() {
  if (( rc == 0 )); then jq -c "$1" "$tmp/out.json" 2>&1 || true
  else printf 'exit %s: %s' "$rc" "$(head -n 1 "$tmp/err")"; fi
}
# gives <name> <judge file or -> <jq filter> <want>
gives() { results "$2"; is "$1" "$4" "$(got "$3")"; }
# one <name> <kind> <old runs> <new runs> <result> [why]: one claim, before the judge.
one() {
  local why=null
  [[ -z ${6:-} ]] || why="\"$6\""
  plan "$(claim 1 "$2")"
  record "$(side 1 old "$3"; side 1 new "$4")"
  gives "$1" - '.claims[0] | [.result, .why, .doubt]' "[\"$5\",$why,null]"
}

not_found="The probe didn't find what the claim is about."
too_old="The probe passes on the old code too."
moved="The probe found it in the old code only, so it may have moved or gone."
not_before="It did not hold before the change either."
no_record="A run of the probe wasn't recorded."
timed_out="The probe ran out of time."
differ="Two runs of the probe gave different results."
no_tell="The probe couldn't tell whether the claim holds."
no_answer="The judge gave no answer about the probe."

# --- The table, a row at a time.
for kind in new kept edge; do
  plan "$(claim 1 "$kind" no-probe)"; record ""
  gives "$kind with no probe" - '.claims[0] | [.result, .why]' '["unchecked","It needs a network."]'
done
for blank in '""' '" \n "'; do
  plan "$(claim 1 new no-probe | jq -c ".why_not = $blank")"; record ""
  gives "a why_not that is $blank" - '.claims[0] | [.result, .why]' '["unchecked","The model gave no reason."]'
done
one "new: fails on the new code" new "40 40" "41 41" contradicted
one "new: fails on the new code, whatever the old says" new - "41 41" contradicted
one "new: absent on the new code" new "41 41" "42 42" unchecked "$not_found"
one "new: fails before, holds now" new "41 41" "40 40" confirmed
one "new: absent before, holds now" new "42 42" "40 40" confirmed
one "new: holds on both" new "40 40" "40 40" unchecked "$too_old"
one "kept: failed before" kept "41 41" "40 40" unchecked "$not_before"
one "kept: absent before" kept "42 42" "40 40" unchecked "$not_before"
one "kept: failed before, whatever the new says" kept "41 41" - unchecked "$not_before"
one "kept: holds on both" kept "40 40" "40 40" confirmed
one "kept: fails now" kept "40 40" "41 41" contradicted
one "kept: absent now" kept "40 40" "42 42" unchecked "$moved"
one "edge: holds" edge - "40 40" held
one "edge: holds, whatever the old says" edge "0 1" "40 40" held
one "edge: fails" edge "40 40" "41 41" look
one "edge: absent" edge "40 40" "42 42" unchecked "$not_found"

# --- A side is only what both of its runs say.
one "one 41 and one 42 are no verdict" new "41 41" "41 42" unchecked "$differ"
one "one 41 and one 42 on the old side" new "41 42" "40 40" unchecked "$differ"
one "one run on the new side" new "41 41" "40" unchecked "$no_record"
one "one run on the old side" new "41" "40 40" unchecked "$no_record"
plan "$(claim 1 kept)"
record "$(side 1 old "40 40"; side 1 new "40 40" | jq -c 'select(.try == 2)')"
gives "only the second run" - '.claims[0] | [.result, .why]' "[\"unchecked\",\"$no_record\"]"
one "a run out of time with status 40" new "41 41" "T40 40" unchecked "$timed_out"
one "both runs out of time with status 40" edge - "T40 T40" unchecked "$timed_out"
one "an old side out of time" kept "40 T40" "40 40" unchecked "$timed_out"
one "two runs that differ" edge - "40 41" unchecked "$differ"
for status in 0 1 2 126 137; do
  for kind in new kept; do
    one "$kind: status $status on the new side" "$kind" "40 40" "$status $status" unchecked "$no_tell"
    one "$kind: status $status on the old side" "$kind" "$status $status" "40 40" unchecked "$no_tell"
  done
  one "edge: status $status" edge - "$status $status" unchecked "$no_tell"
  one "new: one 40 and one $status" new "41 41" "40 $status" unchecked "$differ"
done

# --- Which cause is named: the first that fits, over the runs of the versions the row needed.
one "no record comes before time" new "T40 T40" "40" unchecked "$no_record"
one "time comes before runs that differ" new "40 41" "T40 40" unchecked "$timed_out"
one "runs that differ come before no verdict" new "0 0" "40 41" unchecked "$differ"
one "an edge case's old runs don't count" edge - "0 0" unchecked "$no_tell"

# --- The judge. It can lower confirmed and held, and put a doubt beside the other two.
# judged <name> <kind> <old> <new> <judge status> <want [result, why, doubt]> <answer>...
judged() {
  local name=$1 kind=$2 old=$3 new=$4 status=$5 want=$6; shift 6
  plan "$(claim 1 "$kind")"
  record "$(side 1 old "$old"; side 1 new "$new")"
  judge "$status" "$@"
  gives "$name" "$tmp/judge.json" '.claims[0] | [.result, .why, .doubt]' "$want"
}
yes=$(answer 1 true); no=$(answer 1 false "Tests something else.")
judged "judge: true leaves confirmed" new "41 41" "40 40" ok '["confirmed",null,null]' "$yes"
judged "judge: true leaves contradicted" new "40 40" "41 41" ok '["contradicted",null,null]' "$yes"
judged "judge: false lowers confirmed" new "41 41" "40 40" ok '["unchecked","Tests something else.",null]' "$no"
judged "judge: false lowers held" edge - "40 40" ok '["unchecked","Tests something else.",null]' "$no"
judged "judge: false doubts contradicted" kept "40 40" "41 41" ok '["contradicted",null,"Tests something else."]' "$no"
judged "judge: false doubts look" edge - "41 41" ok '["look",null,"Tests something else."]' "$no"
judged "judge: no answer lowers confirmed" new "41 41" "40 40" ok "[\"unchecked\",\"$no_answer\",null]"
judged "judge: no answer lowers held" edge - "40 40" ok "[\"unchecked\",\"$no_answer\",null]"
judged "judge: no answer leaves contradicted" new "40 40" "41 41" ok '["contradicted",null,null]'
judged "judge: no answer leaves look" edge - "41 41" ok '["look",null,null]'
judged "judge: failed lowers confirmed" new "41 41" "40 40" failed "[\"unchecked\",\"$no_answer\",null]"
judged "judge: failed leaves contradicted" new "40 40" "41 41" failed '["contradicted",null,null]'
judged "judge: an answer can't name a result" edge - "41 41" ok '["look",null,null]' "$(jq -c '. + {result: "held"}' <<<"$yes")"
judged "judge: nor raise a failure" new "40 40" "41 41" ok '["contradicted",null,"Tests something else."]' "$(jq -c '. + {result: "confirmed"}' <<<"$no")"
judged "judge: true doesn't raise unchecked" new "40 40" "40 40" ok "[\"unchecked\",\"$too_old\",null]" "$yes"
judged "judge: false leaves unchecked and its why" new "40 40" "40 40" ok "[\"unchecked\",\"$too_old\",null]" "$no"
judged "judge: an answer about no claim of the plan is ignored" new "41 41" "40 40" ok '["confirmed",null,null]' "$(answer 5 false)" "$yes"
lowered='["unchecked","Tests something else.",null]'
judged "judge: a false after a true wins" new "41 41" "40 40" ok "$lowered" "$yes" "$no"
judged "judge: a false before a true wins" new "41 41" "40 40" ok "$lowered" "$no" "$yes"
judged "judge: a false among two answers doubts a failure" edge - "41 41" ok '["look",null,"Tests something else."]' "$yes" "$no"
judged "judge: of two false, the first reason counts" new "41 41" "40 40" ok "$lowered" "$no" "$(answer 1 false "A second reason.")"
for blank in '""' '"  \n\t"'; do
  silent=$(jq -c ".reason = $blank" <<<"$no")
  judged "judge: false with the reason $blank lowers" new "41 41" "40 40" ok '["unchecked","The judge gave no reason.",null]' "$silent"
  judged "judge: false with the reason $blank doubts" new "40 40" "41 41" ok '["contradicted",null,"The judge gave no reason."]' "$silent"
done

# --- A whole list: what is printed, and the counts.
plan "$(claim 1 new)" "$(claim 2 new)" "$(claim 3 kept)" "$(claim 4 new no-probe)" "$(claim 5 kept)" \
  "$(claim 6 edge)" "$(claim 7 edge)" "$(claim 8 edge)"
record "$(side 1 old "41 41"; side 1 new "40 40"; side 2 old "41 41"; side 2 new "40 40"
  side 3 old "40 40"; side 3 new "41 41"; side 5 old "40 40"; side 5 new "40 40"
  side 6 new "40 40"; side 7 new "41 41")"
gives "the counts of a mixed list" - .counts \
  '{"claims":5,"confirmed":3,"contradicted":1,"unchecked":1,"edge_held":1,"edge_look":1,"edge_unchecked":1}'
is "the results are one line" 1 "$(wc -l < "$tmp/out.json" | tr -d ' ')"
is "the line is compact" "$(jq -c . "$tmp/out.json" 2>/dev/null)" "$(cat "$tmp/out.json")"
gives "the fields around the claims" - 'del(.claims, .counts)' '{"v":1,"pr":86,"old":"a1","new":"b2","status":"ok"}'
gives "the fields of a claim" - '.claims[0]' \
  '{"id":1,"kind":"new","text":"The text.","expect":"The expected.","result":"confirmed","why":null,"doubt":null}'
gives "the claims keep the plan's order" - '[.claims[].id]' '[1,2,3,4,5,6,7,8]'
judge ok "$(answer 1 true)" "$(answer 6 false)"
gives "the counts follow the judge" "$tmp/judge.json" .counts \
  '{"claims":5,"confirmed":1,"contradicted":1,"unchecked":3,"edge_held":0,"edge_look":1,"edge_unchecked":2}'
rc=0; "$rules" results /dev/stdin "$tmp/record.json" - < "$tmp/plan.json" > "$tmp/out.json" 2>"$tmp/err" || rc=$?
is "the plan can come on stdin" 8 "$(got '.claims | length')"

# --- The highest pr.
plan "$(claim 1 new)"
jq -c '.pr = 999999999' "$tmp/plan.json" > "$tmp/p" && mv "$tmp/p" "$tmp/plan.json"
record ""
gives "the highest pr" - .pr 999999999

# --- A plan that is not ok has no claims, and its status is passed on.
for status in no-claims failed timeout refused; do
  plan "$(claim 1 new)"
  jq -c --arg s "$status" '.status = $s | .claims = []' "$tmp/plan.json" > "$tmp/p" && mv "$tmp/p" "$tmp/plan.json"
  record ""
  gives "a plan that ended as $status" - '[.status, .claims, [.counts[]]]' "[\"$status\",[],[0,0,0,0,0,0,0]]"
done

# --- A file with another shape: exit 2, nothing printed, and a message that names the file and
#     quotes nothing from it.
# refused <name> <file under $tmp> <command>...
refused() {
  local name=$1 file=$tmp/$2 rc=0; shift 2
  n=$((n + 1))
  "$@" > "$tmp/out" 2>"$tmp/err" || rc=$?
  if (( rc != 2 )); then bad "$name: exit $rc, want 2"
  elif [[ -s $tmp/out ]]; then bad "$name: something was printed"
  elif ! grep -qF -- "$file" "$tmp/err"; then bad "$name: the message doesn't name the file: $(head -c 200 "$tmp/err")"
  elif grep -q SECRET "$tmp/err"; then bad "$name: the message quotes the file"
  fi
}
good() {
  plan "$(claim 1 new)" "$(claim 2 edge)"
  record "$(side 1 old "41 41"; side 1 new "40 40")"
  judge ok "$(answer 1 true)"
}
all_three() { "$rules" results "$tmp/plan.json" "$tmp/record.json" "$tmp/judge.json"; }
# edit <file under $tmp> <jq filter>
edit() { jq -c "$2" "$tmp/$1" > "$tmp/edited" && mv "$tmp/edited" "$tmp/$1"; }
good; gives "the files the refusals start from are good" "$tmp/judge.json" '.claims[0].result' '"confirmed"'

# wrong <plan|record|judge> <name> <jq filter>. A changed plan gets its sha into the record, so only
# its shape can refuse it.
wrong() {
  good
  edit "$1.json" "$3"
  [[ $1 != plan ]] || edit record.json ".plan_sha = \"$(sha "$tmp/plan.json")\""
  refused "$1: $2" "$1.json" all_three
}
wrong plan "version 2" '.v = 2'
wrong plan "no repo" 'del(.repo)'
wrong plan "a pr that is a text" '.pr = "SECRET"'
wrong plan "pr 0" '.pr = 0'
wrong plan "pr -5" '.pr = -5'
wrong plan "pr 1.5" '.pr = 1.5'
wrong plan "pr 1000000000" '.pr = 1000000000'
wrong plan "pr 1e1000" '.pr = 1e1000'
wrong plan "no old commit" 'del(.old)'
wrong plan "a new commit that is a number" '.new = 1'
wrong plan "an unknown status" '.status = "SECRET" | .claims = []'
wrong plan "claims that are no list" '.claims = {}'
wrong plan "claims under a status that is not ok" '.status = "failed"'
wrong plan "a claim that is a text" '.claims[0] = "SECRET"'
wrong plan "id 0" '.claims[1].id = 0'
wrong plan "id 9" '.claims[1].id = 9'
wrong plan "id 1.5" '.claims[1].id = 1.5'
wrong plan "an id that is a text" '.claims[1].id = "2"'
wrong plan "two claims with one id" '.claims[1].id = 1'
wrong plan "nine claims" '.claims = [range(9) as $i | .claims[0] | .id = $i + 1]'
wrong plan "an unknown kind" '.claims[0].kind = "SECRET"'
wrong plan "no text" 'del(.claims[0].text)'
wrong plan "an expect that is null" '.claims[0].expect = null'
wrong plan "a probe and a why_not" '.claims[0].why_not = "SECRET"'
wrong plan "neither a probe nor a why_not" '.claims[0].probe = null'
wrong plan "no why_not key" 'del(.claims[0].why_not)'
wrong plan "a why_not that is a number" '.claims[0].why_not = 1'
wrong record "version 2" '.v = 2'
wrong record "another plan's sha" '.plan_sha = "SECRET"'
wrong record "no image" 'del(.image)'
wrong record "runs that are no list" '.runs = {}'
wrong record "a run for a claim that isn't in the plan" '.runs[0].claim = 3'
wrong record "side mid" '.runs[0].side = "SECRET"'
wrong record "try 3" '.runs[0].try = 3'
wrong record "status 256" '.runs[0].status = 256'
wrong record "status -1" '.runs[0].status = -1'
wrong record "status 40.5" '.runs[0].status = 40.5'
wrong record "a status that is a text" '.runs[0].status = "40"'
wrong record "timed_out as a text" '.runs[0].timed_out = "false"'
wrong record "no ms" 'del(.runs[0].ms)'
wrong record "an output that is null" '.runs[0].output = null'
wrong record "no cut" 'del(.runs[0].cut)'
wrong record "two runs for one claim, side and try" '.runs += [.runs[0]]'
wrong record "two such runs, one number written 1.0" '.runs += [.runs[0] | .claim = 1.0]'
wrong judge "version 2" '.v = 2'
wrong judge "a status that is null" '.status = null | .answers = []'
wrong judge "no answers" 'del(.answers)'
wrong judge "answers under a status that is not ok" '.status = "failed"'
wrong judge "a claim that is a text" '.answers[0].claim = "SECRET"'
wrong judge "tests_claim as a text" '.answers[0].tests_claim = "true"'
wrong judge "a reason that is null" '.answers[0].reason = null'

# A whole number is plain digits. jq keeps another spelling, and two such ids can look alike.
long=1.00000000000000000001
# spelled <plan|record|judge> <text in the file> <text to put there>
spelled() {
  good
  local text; text=$(cat "$tmp/$1.json")
  [[ $text == *"$2"* ]] || { n=$((n + 1)); bad "$1: $2 isn't in the file"; return; }
  printf '%s' "${text/"$2"/$3}" > "$tmp/$1.json"
  [[ $1 != plan ]] || edit record.json ".plan_sha = \"$(sha "$tmp/plan.json")\""
  refused "$1: $2 written as $3" "$1.json" all_three
}
spelled plan '"v":1,' '"v":1.0,'
spelled plan '"pr":86,' '"pr":86.0,'
spelled plan '"pr":86,' "\"pr\":$long,"
spelled plan '"id":1,' '"id":1.0,'
spelled plan '"id":1,' "\"id\":$long,"
spelled record '"v":1,' '"v":1.0,'
spelled record '"claim":1,' "\"claim\":$long,"
spelled record '"try":1,' "\"try\":$long,"
spelled record '"status":41,' '"status":41.0,'
spelled record '"status":40,' '"status":40.0,'
spelled record '"ms":210,' '"ms":210.0,'
spelled record '"ms":210,' '"ms":-0,'
spelled record '"ms":210,' '"ms":-1,'
spelled judge '"v":1,' '"v":1.0,'
spelled judge '"claim":1,' "\"claim\":$long,"

# Two ids that round to one, with runs that confirm both and an answer for claim 1 only.
# alike <name> <ids>...: a plan with those ids, as written.
alike() {
  local name=$1 id claims= runs=; shift
  for id in "$@"; do
    claims+="{\"id\":$id,\"kind\":\"new\",\"text\":\"t\",\"expect\":\"e\",\"probe\":\"p\",\"why_not\":null},"
    for run in old:1:41 old:2:41 new:1:40 new:2:40; do
      IFS=: read -r on try status <<<"$run"
      runs+="{\"claim\":$id,\"side\":\"$on\",\"try\":$try,\"status\":$status,\"timed_out\":false,\"ms\":1,\"output\":\"\",\"cut\":false},"
    done
  done
  printf '{"v":1,"repo":"o/r","pr":86,"old":"a1","new":"b2","status":"ok","claims":[%s]}' "${claims%,}" > "$tmp/plan.json"
  printf '{"v":1,"plan_sha":"%s","image":"i","runs":[%s]}' "$(sha "$tmp/plan.json")" "${runs%,}" > "$tmp/record.json"
  judge ok "$(answer 1 true)"
  refused "$name" plan.json all_three
}
alike "the ids 1 and $long" 1 "$long"
alike "nine claims, one with an id like another's" 1 2 3 4 5 6 7 8 "$long"

# The plan's sha is of its bytes, so the same plan written another way is another plan.
good; printf '\n' >> "$tmp/plan.json"
refused "a plan changed by a line break" record.json all_three

for file in plan record judge; do
  for how in empty invalid two array missing; do
    good
    case $how in
      empty) : > "$tmp/$file.json" ;;
      invalid) printf '{"v": SECRET' > "$tmp/$file.json" ;;
      two) cat "$tmp/$file.json" "$tmp/$file.json" > "$tmp/edited"; mv "$tmp/edited" "$tmp/$file.json" ;;
      array) printf '["SECRET"]\n' > "$tmp/$file.json" ;;
      missing) rm "$tmp/$file.json" ;;
    esac
    refused "$file that is $how" "$file.json" all_three
  done
done

# --- The line of the sign-off.
# counts <claims> <confirmed> <contradicted> <unchecked> <edge_held> <edge_look> <edge_unchecked>
counts() {
  jq -nc '$ARGS.positional | map(tonumber) | {claims: .[0], confirmed: .[1], contradicted: .[2], unchecked: .[3],
    edge_held: .[4], edge_look: .[5], edge_unchecked: .[6]}' --args "$@" > "$tmp/counts.json"
}
line() { # <want> <the seven counts>
  local want=$1 rc=0; shift
  counts "$@"
  "$rules" line "$tmp/counts.json" > "$tmp/out" 2>"$tmp/err" || rc=$?
  is "line $*" "$want" "$( (( rc == 0 )) && cat "$tmp/out" || echo "exit $rc")"
}
line "3 of 5 confirmed, 1 contradicted, 1 not checked; edge cases: 1 worth a look, 1 not checked, 1 held" 5 3 1 1 1 1 1
line "5 of 5 confirmed" 5 5 0 0 0 0 0
line "0 of 2 confirmed, 2 contradicted" 2 0 2 0 0 0 0
line "0 of 2 confirmed, 2 not checked" 2 0 0 2 0 0 0
line "0 of 0 confirmed" 0 0 0 0 0 0 0
line "1 of 1 confirmed; edge cases: 2 held" 1 1 0 0 2 0 0
line "1 of 1 confirmed; edge cases: 2 worth a look" 1 1 0 0 0 2 0
line "1 of 1 confirmed; edge cases: 2 not checked" 1 1 0 0 0 0 2
line "0 of 0 confirmed; edge cases: 8 held" 0 0 0 0 8 0 0
counts 1 1 0 0 0 0 0
is "counts can come on stdin" "1 of 1 confirmed" "$("$rules" line /dev/stdin < "$tmp/counts.json" 2>&1 || true)"
one_line() { "$rules" line "$tmp/counts.json"; }

# Failures that an earlier report on the PR named end the line.
# earlier <want> <contradicted> <look>
earlier() {
  local rc=0
  counts 3 3 0 0 1 0 0
  "$rules" line "$tmp/counts.json" --earlier "$2" "$3" > "$tmp/out" 2>"$tmp/err" || rc=$?
  is "line --earlier $2 $3" "$1" "$( (( rc == 0 )) && cat "$tmp/out" || echo "exit $rc")"
}
base="3 of 3 confirmed; edge cases: 1 held"
earlier "$base; earlier: 1 contradicted, 1 worth a look" 1 1
earlier "$base; earlier: 1 contradicted" 1 0
earlier "$base; earlier: 2 worth a look" 0 2
earlier "$base" 0 0
earlier "$base; earlier: 999 contradicted, 999 worth a look" 999 999
line "3 of 3 confirmed; edge cases: 1 held" 3 3 0 0 1 0 0
counts 1 1 0 0 0 0 0
for value in 1000 -1 1.5 SECRET '' ' 1' 1e2 40.0 1.00000000000000000001 -0 $'1\n'; do
  refused_value() { "$rules" line "$tmp/counts.json" --earlier "$@"; }
  for pair in first second; do
    rc=0
    if [[ $pair == first ]]; then refused_value "$value" 0; else refused_value 0 "$value"; fi >"$tmp/out" 2>"$tmp/err" || rc=$?
    is "--earlier with '$value' $pair" "2 " "$rc $(cat "$tmp/out")"
    n=$((n + 1)); ! grep -q SECRET "$tmp/err" || bad "--earlier with '$value' $pair: the message quotes it"
  done
done
for filter in 'del(.claims)' '.confirmed = 9' '.contradicted = -1' '.unchecked = 1.5' '.edge_held = "SECRET"' \
  '.edge_look = null' '.more = 1' '[.]' '"SECRET"' \
  '.confirmed = 8' '.confirmed = 0' '.contradicted = 1' '.unchecked = 1' '.edge_held = 8' \
  '.edge_held = 3 | .edge_look = 3 | .edge_unchecked = 2'; do
  counts 1 1 0 0 0 0 0; edit counts.json "$filter"
  refused "counts after $filter" counts.json one_line
done
for key in claims confirmed contradicted unchecked edge_held edge_look edge_unchecked; do
  for how in .0 .00000000000000000000; do
    counts 1 1 0 0 0 0 0
    text=$(cat "$tmp/counts.json")
    printf '%s' "$text" | sed -E "s/(\"$key\":[0-9]+)/\1$how/" > "$tmp/counts.json"
    refused "$key written with $how" counts.json one_line
  done
done
printf '{SECRET' > "$tmp/counts.json"; refused "counts that are no JSON" counts.json one_line
rm "$tmp/counts.json"; refused "counts that are missing" counts.json one_line

# --- A fault of the machine or the program is not blamed on a file.
# blamed <name> <word the message must hold> <command>...
blamed() {
  local name=$1 word=$2 rc=0; shift 2
  n=$((n + 1))
  "$@" > "$tmp/out" 2>"$tmp/err" || rc=$?
  if (( rc != 2 )); then bad "$name: exit $rc, want 2"
  elif [[ -s $tmp/out ]]; then bad "$name: something was printed"
  elif ! grep -qF -- "$word" "$tmp/err" || grep -q 'shape' "$tmp/err"; then bad "$name: $(head -c 200 "$tmp/err")"
  fi
}
good
mkdir "$tmp/broken" "$tmp/bin"
cp "$rules" "$tmp/broken/verify-rules"
echo 'def (' > "$tmp/broken/verify.jq"
blamed "a program that doesn't compile" "doesn't compile" \
  "$tmp/broken/verify-rules" results "$tmp/plan.json" "$tmp/record.json" "$tmp/judge.json"
for tool in bash cat dirname mktemp rm; do ln -s "$(command -v "$tool")" "$tmp/bin/$tool"; done
mkdir "$tmp/alone"
cp "$rules" "$tmp/alone/verify-rules"
blamed "no program" "verify.jq is missing" \
  "$tmp/alone/verify-rules" results "$tmp/plan.json" "$tmp/record.json" "$tmp/judge.json"
blamed "no jq" "jq isn't installed" env PATH="$tmp/bin" "$rules" results "$tmp/plan.json" "$tmp/record.json" "$tmp/judge.json"

finished=1
if (( fail )); then printf '%s of %s verify checks failed\n' "$fail" "$n"; exit 1; fi
printf '%s of %s verify checks pass\n' "$n" "$n"

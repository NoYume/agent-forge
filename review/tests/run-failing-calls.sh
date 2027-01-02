#!/usr/bin/env bash
# Tests for review/checks/failing-calls/. Each case for the wrapper is a script of a few lines that runs once
# without it and once with it. The wrapper has to report the rows that the case names, and its caller has to see
# the same output, status and files both times. gh and claude are the stand-ins in failing-calls-cases/bin.
# The cases for check run it on failing-calls-cases/tree, a small repo that is made up.
# FAILING_CALLS_WRAP picks the wrapper under test; the default is the one in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
wrap=${FAILING_CALLS_WRAP:-$here/../checks/failing-calls/wrap.py}
tmp=$(cd "$(mktemp -d)" && pwd -P)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'chmod -R u+rwx "$tmp"; rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
is() { n=$((n + 1)); [[ $2 == "$3" ]] || bad "$1: want $2, got $3"; }

# The scripts stand in root. all holds the runners' temporary folders, and $STUB_DIR in it is the case's own.
# $OUT is outside, so nothing in it is put back between two runs of a script.
root=$tmp/root all=$tmp/all rep=$tmp/rep
export STUB_DIR=$all/run/case OUT=$tmp/out TMPDIR=$all
mkdir -p "$root/review/tests" "$all"
cp -R "$here/failing-calls-cases/bin" "$root/review/tests/bin"
export PATH=$root/review/tests/bin:$PATH

# world <a>: the folders as a case finds them, with {"a": <a>} in $STUB_DIR/f. extra adds what one case needs.
extra() { :; }
world() {
  [[ ! -e $all/run ]] || chmod -R u+rwx "$all/run"
  rm -rf "$all/run" "$OUT"
  mkdir -p "$STUB_DIR" "$OUT"
  echo "{\"a\": $1}" >"$STUB_DIR/f"
  extra
}
# state: all files, links and folders that a script can leave, each with its mode and what it holds.
state() {
  (cd "$all" && { find . 2>/dev/null || :; } | LC_ALL=C sort | while IFS= read -r p; do
    printf '%s %s ' "$(ls -ld "$p" | cut -c1-10)" "$p"
    if [[ -L $p ]]; then readlink "$p"; elif [[ -f $p && -r $p ]]; then cksum <"$p"; else echo; fi
  done)
}
# see <folder> <command>...: runs the command and keeps what its caller sees in the folder.
input=/dev/null
see() {
  local to=$tmp/$1 rc=0; shift
  rm -rf "$to"; mkdir "$to"
  "$@" >"$to/out" 2>"$to/err" <"$input" || rc=$?
  echo "status $rc" >"$to/end"
  state >>"$to/end"
}
# script <name>: makes a script of the lines on stdin.
script() { { echo '#!/usr/bin/env bash'; cat; } >"$root/$1"; chmod +x "$root/$1"; }
# through <name> [<setting>=<value>]...: puts the command that starts the script through the wrapper into cmd.
args=()
through() {
  local s=$root/$1; shift
  cmd=(env "FAILING_CALLS_REPORT=$rep" "FAILING_CALLS_TMP=$all" "FAILING_CALLS_ROOT=$root" FAILING_CALLS_TRIES=1 "$@"
    /usr/bin/python3 -B "$wrap" "$s" ${args[@]+"${args[@]}"})
}
report() { rm -rf "$rep"; mkdir "$rep"; }
# rows: what the wrapper reported, in the order of the lines: <at>[<<via>] <tool>=<result>.
rows() {
  { cat "$rep"/rows.* 2>/dev/null || :; } | jq -r '"\(.at)\(if .via == "" then "" else "<" + .via end) \(.tool)=\(.result)"' | LC_ALL=C sort | paste -s -d ' ' -
}
# field <jq filter>: the filter's value on the list of all rows.
field() { { cat "$rep"/rows.* 2>/dev/null || :; } | jq -s -c "$1" 2>&1; }
# try <name> <a> <rows> [<setting>=<value>]...: one case, with its script on stdin.
try() {
  local name=$1 a=$2 want=$3; shift 3
  script "$name"
  world "$a"; see plain "$root/$name" ${args[@]+"${args[@]}"}
  through "$name" "$@"
  world "$a"; report; see wrapped "${cmd[@]}"
  is "$name" "$want" "$(rows)"
  is "$name: its caller sees a normal run" "" "$(diff -r "$tmp/plain" "$tmp/wrapped" 2>&1 | head -n 5)"
}

# === The results.
try yes true 'yes:2 jq=wrong' <<'IN'
if jq -e .a "$STUB_DIR/f" >/dev/null; then echo yes; else echo no; fi
IN
is "a row says what differs" '[["yes","yes:2","","jq","-e .a …/f",1,[0,0],["yes"],["no"],""]]' \
  "$(field 'map([.script, .at, .via, .tool, .call, .try, .status, .normal, .failed, .says])')"
# mktemp often gives a path that leads through a link, as /var does on a Mac.
ln -s . "$tmp/link"
through yes "FAILING_CALLS_TMP=$tmp/link/all/" "FAILING_CALLS_ROOT=$tmp/link/root" "STUB_DIR=$tmp/link/all/run/case"
world true; report; see wrapped "${cmd[@]}"
is "folders behind a link are the same folders" '[["wrong","-e .a …/f"]]' "$(field 'map([.result, .call])')"
# The checkout and the temporary folder can also stand in a text without a slash after them, and the home can be in the
# temporary folder.
try private true 'private:2 jq=went-on' MY_TOKEN=tok-secret-1 MY_KEY=tok-secret-1-and-2 MY_SECRET=my-secret-3 SHORT_KEY=e "HOME=$all/me" <<'IN'
x=$(jq --arg t "Bearer ${MY_TOKEN:-} ${MY_KEY:-} ${MY_SECRET:-}" --arg r "${BASH_SOURCE%/*}" --arg h "$HOME/x" .a "$STUB_DIR/f" 2>/dev/null) || {
  x="none at $HOME/y with ${MY_TOKEN:-}"; echo "private: can't read $STUB_DIR/f in ${BASH_SOURCE%/*}, $TMPDIR or $HOME with ${MY_TOKEN:-}" >&2; }
echo "got $x"
IN
is "a row names no folder of this machine and no secret" \
  '["--arg t Bearer *** *** *** --arg r . --arg h ~/x .a …/f",["got none at ~/y with ***"],"private: can'"'"'t read …/f in ., … or ~ with ***"]' \
  "$(field '.[0] | [.call, .failed, .says]')"
# A script may make its folder in /tmp whatever TMPDIR says, and a runner has a checkout of its own.
mkdir -p "$tmp/copy/review/tests"; args=("$tmp/copy/review/tests/f" "/tmp/case.AbCdEf/two/f" "$(cd /tmp && pwd -P)/case.AbCdEf/two/f")
try places true 'places:2 jq=wrong' "FAILING_CALLS_COPY=$tmp/copy" <<'IN'
x=$(jq --arg a "$1" --arg b "$2" --arg c "$3" --arg d "${1%/review*}" .a "$STUB_DIR/f" 2>/dev/null); echo "$x"
IN
args=()
is "a row shows neither /tmp nor the runner's own checkout" '["--arg a review/tests/f --arg b …/f --arg c …/f --arg d . .a …/f"]' \
  "$(field 'map(.call)')"
# The log keeps 1,000 characters of a call. To replace the newlines in all of this argument takes bash 3.2 over 40 seconds of
# processor time, and the script allows 5. Time in which the machine does something else doesn't count.
try long true 'long:5 jq=wrong' <<'IN'
ulimit -t 5
line=$(printf '%039d' 0)$'\n' text=
for i in {1..250}; do text+=$line; done
x=$(jq --arg t "$text" .a "$STUB_DIR/f" 2>/dev/null); echo "$x"
IN
try no false 'no:2 jq=same' <<'IN'
if jq -e .a "$STUB_DIR/f" >/dev/null; then echo yes; else echo no; fi
IN
try says true 'says:2 jq=went-on' <<'IN'
x=$(jq .a "$STUB_DIR/f") || { x=none; echo "says: can't read f" >&2; }; echo "$x"
IN
is "a row holds the message" "[\"says: can't read f\"]" "$(field 'map(.says)')"
try write true 'write:2 gh=lost-write' <<'IN'
gh api -X POST repos/o/r -f x=y >/dev/null 2>&1 || true
IN
try write-error true 'write-error:2 gh=lost-write' <<'IN'
gh api -X POST repos/o/r -f x=y >/dev/null 2>&1 || true
exit 2
IN
# The second attempt delivers the write.
try retries true 'retries:2 gh=same' <<'IN'
for i in 1 2 3; do ! gh api -X POST repos/o/r -f x=y >/dev/null 2>&1 || break; done
IN
# Two writes with the same arguments, and each with a text of its own.
try two-writes true 'two-writes:2 gh=lost-write' <<'IN'
for i in 1 2; do gh api -X POST repos/o/r --input - <<<"$i" >/dev/null 2>&1 || :; done
IN
try answer true 'answer:2 jq=silent-answer' FAILING_CALLS_ANSWERS=3 <<'IN'
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1 || exit 3
IN
try answer-says true 'answer-says:2 jq=went-on' FAILING_CALLS_ANSWERS=1,3 <<'IN'
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1 || { echo "answer-says: can't read f" >&2; exit 3; }
IN
try ends true 'ends:2 jq=silent-end' <<'IN'
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1 || exit 3
IN
try told true 'told:2 jq=told' <<'IN'
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1 || { echo "told: can't read f" >&2; exit 3; }
IN
try stops true 'stops:3 jq=stopped' <<'IN'
set -e
x=$(jq .a "$STUB_DIR/f"); echo "$x"
IN
try again true 'again:2 jq=stopped' <<'IN'
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1 || { echo "the plan is too long" >&2; exit 2; }
echo x >"$STUB_DIR/made"; echo "the image is gone" >&2; exit 2
IN
# Where the script ends with an error anyway, the tool's own message is enough.
try tool-says true 'tool-says:2 jq=stopped' <<'IN'
jq .a "$STUB_DIR/f" >"$STUB_DIR/post"
exit 2
IN
try random true 'random:3 jq=unstable' <<'IN'
echo x >>"$OUT/runs"; grep -c x "$OUT/runs" >"$STUB_DIR/number"
jq -n 1 >>"$STUB_DIR/number" 2>/dev/null
exit 0
IN
try random-status true 'random-status:2 jq=unstable' <<'IN'
jq .a "$STUB_DIR/f" >/dev/null 2>&1
[[ ! -e $OUT/ran ]] || exit 0
: >"$OUT/ran"; exit 3
IN
# The first run in which the call fails prints another line, and the second doesn't.
try flickers true 'flickers:2 jq=unstable' <<'IN'
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || { [[ -e $OUT/failed ]] || echo "none"; : >"$OUT/failed"; }
echo end
IN
# From the fifth run on the clock shows another hour. By then the first call had its second look.
try clock true 'clock:3 jq=wrong clock:4 jq=unstable' <<'IN'
echo x >>"$OUT/runs"; n=$(grep -c x "$OUT/runs")
x=$(jq .a "$STUB_DIR/f" 2>/dev/null); echo "got $x"
jq . "$STUB_DIR/f" >/dev/null 2>&1 || :
if (( n < 5 )); then echo early; else echo late; fi
IN
try loops true 'loops:2 jq=hang' FAILING_CALLS_LIMIT=2 <<'IN'
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || while :; do sleep 0.2; done
echo done
IN
is "a call that never ended keeps no other result" '[["hang",null]]' "$(field 'map([.result, .once])')"
# A machine that is slow for a moment stops the first run in which the call fails, and not the second.
try hangs-once true 'hangs-once:2 jq=wrong' FAILING_CALLS_LIMIT=2 <<'IN'
x=$(jq .a "$STUB_DIR/f" 2>/dev/null) || { [[ -e $OUT/hung ]] || { : >"$OUT/hung"; sleep 60; }; }
echo "got $x"
IN
# The first run in which the call fails is red, and the one that should confirm it doesn't end.
try hangs-later true 'hangs-later:2 jq=hang' FAILING_CALLS_LIMIT=2 <<'IN'
x=$(jq .a "$STUB_DIR/f" 2>/dev/null) || { [[ ! -e $OUT/ended ]] || sleep 60; : >"$OUT/ended"; }
echo "got $x"
IN
is "the row keeps the first result" '[["hang","wrong"]]' "$(field 'map([.result, .once])')"
# It gets a second try too.
try hangs-between true 'hangs-between:2 jq=wrong' FAILING_CALLS_LIMIT=2 <<'IN'
x=$(jq .a "$STUB_DIR/f" 2>/dev/null) || { echo >>"$OUT/ended"; (( $(wc -l <"$OUT/ended") != 2 )) || sleep 60; }
echo "got $x"
IN
try missed true 'missed:2 jq=missed' <<'IN'
[[ -e $OUT/made ]] || jq .a "$STUB_DIR/f" >/dev/null
: >"$OUT/made"
IN

# === Which calls fail, and where they came from.
try helper true 'helper:2<helper:3 jq=wrong helper:2<helper:4 jq=wrong' <<'IN'
ask() { jq -r "$1" "$STUB_DIR/f" 2>/dev/null; }
echo "one $(ask .a)"
echo "two $(ask .a)"
IN
cat >"$root/lib.sh" <<'IN'
# shellcheck shell=bash
ask() {
  jq -r .a "$STUB_DIR/f" 2>/dev/null
}
IN
try loaded true 'lib.sh:3<loaded:3 jq=wrong lib.sh:3<loaded:4 jq=wrong' <<'IN'
. "${BASH_SOURCE%/*}/lib.sh"
x=$(ask); echo "one $x"
x=$(ask); echo "two $x"
IN
# bash joins a list with the first character of IFS, and the lines that led to a call are a list.
try separator true 'separator:2<separator:4 jq=wrong separator:3<separator:4 jq=wrong' <<'IN'
by_line() { local IFS=$'\n'; jq -r .a "$STUB_DIR/f" 2>/dev/null; }
by_nothing() { local IFS=; jq -r .a "$STUB_DIR/f" 2>/dev/null; }
echo "got $(by_line) $(by_nothing)"
IN
script second <<'IN'
echo "second $(jq .a "$STUB_DIR/f" 2>/dev/null)"
IN
try calls-second true 'second:2 jq=wrong' <<'IN'
"${BASH_SOURCE%/*}/second"
IN
# A wrapped script that another one starts only runs.
through second; printf '%q ' "${cmd[@]}" | script inner
try calls-wrapped true 'second:2 jq=wrong' <<'IN'
"${BASH_SOURCE%/*}/inner"
IN
is "the first one reports the call" '["calls-wrapped"]' "$(field 'map(.script)')"
# Neither a call of a test's stand-in nor one of a script outside the checkout fails.
try stand-in true '' <<'IN'
claude
printf '%s\n' '#!/usr/bin/env bash' 'jq .a "$STUB_DIR/f"' >"$STUB_DIR/own"
bash "$STUB_DIR/own"
IN
try already true '' <<'IN'
jq . /nowhere 2>/dev/null || echo "none"
IN
# env -i takes the wrapper's own variables away too.
try bare true '' <<'IN'
env -i PATH="$PATH" STUB_DIR="$STUB_DIR" gh api repos/o/r
IN
# Two calls at once: two different ones in a pipeline, and two equal ones side by side.
for i in 1 2 3 4 5 6 7 8 9 10; do
  try "pipe$i" true "pipe$i:2 jq=wrong pipe$i:2 jq=wrong" <<'IN'
echo 1 | jq -R . | jq -s . >"$STUB_DIR/post" || :; echo end
IN
  try "pair$i" true "pair$i:2<pair$i:3 jq=wrong" <<'IN'
ask() { jq .a "$STUB_DIR/f" >"$STUB_DIR/post.$1" 2>/dev/null; }
for x in 1 2; do ask "$x" & done; wait
exit 0
IN
done

# === What counts as a result.
try passes true 'passes:2 jq=wrong' <<'IN'
x=$(jq .a "$STUB_DIR/f"); echo "got $x"
IN
try posts true 'posts:2 jq=wrong' <<'IN'
jq -c .a "$STUB_DIR/f" >"$STUB_DIR/post" 2>/dev/null || echo '{"status": "failed"}' >"$STUB_DIR/post"
IN
try limit true 'limit:2 jq=wrong' <<'IN'
if (( $(jq .a "$STUB_DIR/f" | wc -c) > 3 )); then echo long; else echo short; fi
IN
try over 9 'over:2 jq=silent-answer' FAILING_CALLS_ANSWERS=3 <<'IN'
if (( $(jq .a "$STUB_DIR/f") > 5 )); then exit 3; fi; echo small
IN
try from2 9 'from2:2 jq=silent-answer' <<'IN'
if (( $(jq .a "$STUB_DIR/f") > 5 )); then exit 2; fi; echo small
IN
try body true 'body:2 gh=wrong' <<'IN'
x=$(gh api repos/o/r --jq .name 2>/dev/null); echo "name $x"
IN
try query true 'query:2 gh=wrong' <<'IN'
x=$(gh api graphql -f 'query=query { x }' 2>/dev/null); echo "answer $x"
IN
try query-unused true 'query-unused:2 gh=same' <<'IN'
gh api graphql -f 'query=query { x }' >/dev/null 2>&1 || :
IN
try rereads true 'rereads:2<rereads:3 gh=same rereads:2<rereads:3 jq=same' <<'IN'
get() { gh api repos/o/r | jq -r .name; }
x=$(get); [[ -n $x ]] || x=$(get)
echo "$x"
IN
try writes-more true 'writes-more:2 jq=wrong' <<'IN'
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1 || gh api -X POST repos/o/r/labels >/dev/null
IN
try deletes true 'deletes:3 jq=wrong' <<'IN'
: >"$STUB_DIR/mark"
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1 || rm "$STUB_DIR/mark"
IN
try creates true 'creates:2 jq=wrong' <<'IN'
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1 || : >"$STUB_DIR/mark"
IN
try calls true 'calls:2 jq=same' <<'IN'
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1 || echo called >>"$STUB_DIR/claude.calls"
echo done
IN
try verdict true 'verdict:2 gh=wrong' <<'IN'
gh api repos/o/r >"$STUB_DIR/verdict" 2>/dev/null || true
echo "stopped early" >&2; exit 2
IN
# A time, a temporary name and a process number differ in each run.
try noise true 'noise:4 jq=same' <<'IN'
echo x >>"$OUT/runs"; i=$(grep -c x "$OUT/runs")
echo "$i" >"$STUB_DIR/watch.pid"; echo "2026-01-01T00:00:0${i}Z 2026-01-0$i /tmp/case.AbCdE$i/f tmp.AbCdEf$i"
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || :
IN

# === What counts as a message.
try bashsays true 'bashsays:2 jq=wrong' <<'IN'
if [ "$(jq -r ".a | tostring | length" "$STUB_DIR/f")" -gt 3 ]; then echo long; else echo short; fi
IN
# "cannot change to" from git and "unexpected EOF" from bash.
try others-say true 'others-say:2 jq=wrong' <<'IN'
x=$(jq -r .a "$STUB_DIR/f" 2>/dev/null) || { git -C /nowhere status; eval 'echo "'; }
echo "got $x"
IN
try tool-named true 'tool-named:2 gh=went-on' <<'IN'
x=$(gh api repos/o/r 2>/dev/null) || echo "gh didn't answer, so the list is incomplete" >&2
echo "got $x"
IN
try numbers true 'numbers:3 jq=wrong' <<'IN'
echo "Findings: 9, 9 that didn't matter"
n=$(jq '[.a] | length' "$STUB_DIR/f" 2>/dev/null) || n=0
echo "Findings: $n, $n that didn't matter"
IN
try counts true 'counts:2 jq=wrong' <<'IN'
n=$(jq '[.a] | length' "$STUB_DIR/f" 2>/dev/null) || n=0
echo "$n of 3 files not read" >&2; echo "$n"
IN
try once-more true 'once-more:3 jq=went-on' <<'IN'
echo "once-more: can't read f" >&2
x=$(jq .a "$STUB_DIR/f" 2>/dev/null) || echo "once-more: can't read f" >&2
echo "got $x"
IN
try asks true 'asks:2 jq=wrong' <<'IN'
x=$(jq -c .a "$STUB_DIR/f" 2>/dev/null)
echo "Answer 42 when you can't tell. $x" >"$STUB_DIR/claude.in"; echo "$x"
IN
try record true 'record:2 jq=wrong' <<'IN'
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1 || echo '{"text": "{\"open\": \"it cannot stop\"}"}' >"$STUB_DIR/post"
IN
try trapped true 'trapped:4 jq=wrong' <<'IN'
set -Eeuo pipefail; trap 'echo "trapped: unexpected failure near line $LINENO" >&2; exit 2' ERR
ran=no
for x in $(jq .a "$STUB_DIR/f"); do ran=yes; done
echo "$ran"
IN
try trapstop true 'trapstop:3 jq=same' <<'IN'
set -Eeuo pipefail; trap 'echo "trapstop: unexpected failure near line $LINENO" >&2; exit 2' ERR
x=$(jq .a "$STUB_DIR/f"); [[ $x != true ]] || { echo "trapstop: a is true" >&2; exit 2; }
IN
script traps <<'IN'
set -e; trap 'echo "traps: unexpected failure near line $LINENO" >&2; exit 2' ERR
jq .a "$STUB_DIR/f" >"$STUB_DIR/post"
IN
try calls-traps true 'traps:3 jq=went-on' <<'IN'
"${BASH_SOURCE%/*}/traps" || :; echo on
IN

# === Every run has the same start, and the caller gets the first one.
try folder true 'folder:3 jq=wrong' <<'IN'
mkdir "$STUB_DIR/new" || { echo "the folder already exists" >&2; exit 2; }
if jq -e .a "$STUB_DIR/f" >/dev/null 2>&1; then echo yes; else echo no; fi
IN
extra() {
  mkdir -m 700 "$STUB_DIR/old"
  echo one >"$STUB_DIR/text"; echo two >"$STUB_DIR/old/gone"; ln -s text "$STUB_DIR/link"
  chmod 640 "$STUB_DIR/text"
}
try start true 'start:5 jq=same' <<'IN'
cd "$STUB_DIR" || exit 1
for p in * old/*; do ls -ld "$p" | cut -c1-10; echo "$p"; [[ -d $p ]] || cat "$p"; done; readlink link
echo more >>text; chmod 600 text; rm old/gone; chmod 755 old; ln -sf f link; mkdir -p new/er; echo x >new/er/one
jq .a f >/dev/null 2>&1 || :
IN
extra() { mkdir "$STUB_DIR/shut"; echo kept >"$STUB_DIR/shut/f"; echo secret >"$STUB_DIR/locked"; chmod 000 "$STUB_DIR/locked" "$STUB_DIR/shut"; }
try unreadable true 'unreadable:2 jq=wrong' <<'IN'
x=$(jq .a "$STUB_DIR/f" 2>/dev/null); echo "got $x"
IN
chmod 700 "$STUB_DIR/shut"
is "a folder that nobody may read keeps its files" kept "$(cat "$STUB_DIR/shut/f" 2>&1)"
extra() { mkdir -p "$STUB_DIR/old"; echo two >"$STUB_DIR/old/gone"; }
try no-write true 'no-write:4 jq=wrong' <<'IN'
cd "$STUB_DIR" || exit 1
mkdir -p new/er && echo x >new/er/one && rm old/gone && chmod 555 new/er new old || exit 1
x=$(jq .a f 2>/dev/null); echo "got $x"
IN

# The runner's own folder is $all/run. In it only what an argument names belongs to the test.
extra() { echo plan >"$all/run/plan"; }
args=("$all/run/plan")
try named true 'named:2 jq=wrong' <<'IN'
cat "$1"; jq .a "$STUB_DIR/f" >"$1" 2>/dev/null || :
IN
extra() { mkdir "$all/run/other"; echo plan >"$all/run/other/plan"; }
args=("$all/run/other/plan")
try in-folder true 'in-folder:2 jq=wrong' <<'IN'
jq .a "$STUB_DIR/f" >"${1%/*}/post" 2>/dev/null || :
IN
extra() { echo plan >"$all/run/plan"; }
script beside <<'IN'
echo x >>"$STUB_DIR/../lines"; echo x >"$STUB_DIR/../counts"
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || rm "$STUB_DIR/../counts"
IN
for arg in "$all/run/plan" "$all/run"; do
  args=("$arg"); through beside; world true; report; see wrapped "${cmd[@]}"
  is "a file of another test is neither put back nor compared, argument ${arg##*/}" "beside:3 jq=same 2 gone" \
    "$(rows) $(grep -c x "$all/run/lines") $([[ -e $all/run/counts ]] || echo gone)"
done
extra() { :; }
args=("$all/run/new")
try makes true 'makes:3 jq=wrong' <<'IN'
mkdir "$1" || exit 2
jq .a "$STUB_DIR/f" >"$1/post" 2>/dev/null || :
IN
args=("$all/run/new/er/post")
try makes-more true 'makes-more:3 jq=wrong' <<'IN'
mkdir "${1%/*/*}" "${1%/*}" || exit 2
jq .a "$STUB_DIR/f" >"$1" 2>/dev/null || :
IN
args=()

# === What the caller has open.
input=$tmp/input; printf '%s\n' "a line" "a second" >"$input"
try stdin true 'stdin:3 jq=same' FAILING_CALLS_STDIN=1 <<'IN'
cat
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || :
IN
args=(/dev/stdin)
try stdin-named true 'stdin-named:3 jq=same' <<'IN'
cat "$1"
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || :
IN
args=()
# Without a word about it only the first run gets the text, so nothing that differs counts.
try stdin-untold true 'stdin-untold:3 jq=unstable' <<'IN'
cat
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || :
IN
script reads-nothing <<'IN'
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || :
echo ran
IN
through reads-nothing; world true; report
round() { while IFS= read -r line; do "${cmd[@]}" >/dev/null; echo "$line"; done | paste -s -d ' ' -; }
is "a loop around a script that reads nothing gets each line of its file" "a line a second" "$(round <"$input")"
is "and each line of its pipe" "one two three" "$(printf '%s\n' one two three | round)"
script reads-one <<'IN'
read -r x; echo "$x" >>"$OUT/read"
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || :
IN
through reads-one; world true; report
is "a script that reads one line takes one" "one three" "$(printf '%s\n' one two three four | round)"
mkfifo "$tmp/open"; exec 8<>"$tmp/open"
through reads-nothing; report; "${cmd[@]}" >"$tmp/open.out" 2>&1 <&8 8>&- &
for i in $(seq 100); do [[ ! -s $tmp/open.out ]] || break; sleep 0.1; done
is "a pipe that stays open doesn't hold a script that reads nothing" "ran reads-nothing:2 jq=same" "$(cat "$tmp/open.out") $(rows)"
kill $! 2>/dev/null || :
wait $! || :
exec 8>&-
script descriptor <<'IN'
read -r x <&7; echo "got $x"
echo told >&9
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || :
IN
through descriptor; world true; report; : >"$tmp/nine"
is "the script gets the caller's other open files" "got a line, told" "$("${cmd[@]}" 7<"$input" 9>"$tmp/nine" 2>&1), $(cat "$tmp/nine")"
input=/dev/null
# Python ignores SIGPIPE, and a script that is only started must not.
script endless <<'IN'
yes 2>/dev/null
IN
through endless; printf '%q ' "${cmd[@]}" | script inner-endless
script pipes <<'IN'
{ "${BASH_SOURCE%/*}/inner-endless"; echo "status $?" >"$STUB_DIR/post"; } | head -n 1
IN
through pipes; world true; report; see wrapped "${cmd[@]}"
is "a wrapped script inside another one ends when nobody reads its output" "status 141" "$(cat "$STUB_DIR/post")"

# A result that is fine costs one run for the call. A red one costs a normal run after it and a second try.
# The folder in the argument is outside FAILING_CALLS_TMP, so it is never put back.
args=("$OUT")
try fine true 'fine:3 jq=same fine:4 jq=stopped' <<'IN'
echo x >>"$1/runs"
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || :
jq .a "$STUB_DIR/f" >/dev/null || exit 2
IN
is "two calls that are fine take three runs" 3 "$(grep -c x "$OUT/runs")"
try red true 'red:3 jq=wrong red:4 jq=wrong' <<'IN'
echo x >>"$1/runs"
x=$(jq .a "$STUB_DIR/f" 2>/dev/null); echo "got $x"
x=$(jq .a "$STUB_DIR/f" 2>/dev/null); echo "got $x"
IN
is "two that are red take seven" 7 "$(grep -c x "$OUT/runs")"
args=()

# A script that takes longer than the limit gets one of its own.
try slow true 'slow:3 jq=wrong' FAILING_CALLS_LIMIT=1 <<'IN'
sleep 1.5
jq .a "$STUB_DIR/f" 2>/dev/null || :
IN
script broken <<'IN'
jq .a "$STUB_DIR/f"
IN
through broken; world true; report; : >"$rep/sites"; see wrapped "${cmd[@]}"
is "a wrapper that fails says so" '["error"]' "$(field 'map(.result)')"
is "and its caller still gets the result" true "$(cat "$tmp/wrapped/out")"

# The first start makes too many files for the wrapper, and the second one finds them.
script crowd <<'IN'
[[ -d $STUB_DIR/many ]] || { mkdir "$STUB_DIR/many"; cd "$STUB_DIR/many" && touch $(seq 5001); }
jq .a "$STUB_DIR/f"
IN
through crowd; world true; report
for i in 1 2; do
  rc=0; got=$("${cmd[@]}" </dev/null) || rc=$?
  is "too many files, start $i: the caller gets the result" "true 0" "$got $rc"
done
is "and each start says so" '["error","error"]' "$(field 'map(.result)')"
is "without a folder of this machine" "[\"RuntimeError('more than 5000 files in …/case')\"]" "$(field 'map(.says) | unique')"

# dies.py starts the wrapper in $DIES_WRAP on a disk that is full when it prepares a run, or when it starts the script.
cat >"$tmp/dies.py" <<'IN'
import errno, os, runpy, subprocess, sys
at, wrap = os.environ['DIES_AT'], os.environ['DIES_WRAP']
def full(path, *_, **__):
    raise OSError(errno.ENOSPC, 'No space left on device', path if at == 'prepare' else None)
class Popen(subprocess.Popen):
    __init__ = full
if at == 'prepare':
    os.mkdir = full
else:
    subprocess.Popen = Popen
sys.path.insert(0, os.path.dirname(wrap))
runpy.run_path(wrap, run_name='__main__')
IN
for at in prepare start; do
  export DIES_AT=$at DIES_WRAP=$wrap
  wrap=$tmp/dies.py; through broken; wrap=$DIES_WRAP; world true; report; see wrapped "${cmd[@]}"
  is "a wrapper that dies when it has to $at says so" '[["broken","error"]]' "$(field 'map([.script, .result])')"
  is "$at: without a folder of this machine" "" "$(field 'map(.says)' | grep "$tmp")"
  is "$at: no folder of the wrapper is left" run "$(ls "$all")"
done

# === Which calls are the same, and how often each one fails.
script tries <<'IN'
x=$(gh api repos/o/r 2>/dev/null); echo "got $x"
IN
through tries FAILING_CALLS_TRIES=2; world true; report
for i in 1 2 3; do see wrapped "${cmd[@]}"; done
is "a call fails in two starts, and in the second one GitHub's error is there as JSON" \
  '[[1,"got "],[2,"got {\"message\":\"Server Error\",\"documentation_url\":\"https://docs.github.com/rest\",\"status\":\"500\"}"]]' \
  "$(field 'map([.try, .failed[0]]) | sort')"
is "both rows name the call as sites/ does" "[\"$(cd "$rep/sites" && basename ./*.1 ..1)\"]" "$(field 'map(.site) | unique')"
# Two tries for each way of starting the script. What isn't an option or a plain word is another value of the same one.
script ways <<'IN'
x=$(jq .a "$STUB_DIR/f" 2>/dev/null) || x=none
[[ ${1:-} != --third ]] || echo "got $x"
IN
through ways FAILING_CALLS_TRIES=2; world true; report
for arg in o/r 7 "$OUT/x" "two words" '' first first first --head=a --head=b --head=c --third; do see wrapped "${cmd[@]}" "$arg"; done
is "each way of starting the script has its own tries" '["same","same","same","same","same","same","wrong"]' "$(field 'map(.result) | sort')"
is "and the call is still one" 1 "$(field 'map(.site) | unique | length')"
script kinds <<'IN'
jq -e .a "$STUB_DIR/f" >/dev/null 2>&1
exit "$1"
IN
report
for start in 'true 0' 'false 0' 'true 2' 'true 2'; do
  world "${start% *}"; args=("${start#* }"); through kinds; see wrapped "${cmd[@]}"
done
args=()
is "another answer or another status of the script makes it another call" '[[1,0],[1,0],[1,2]]' "$(field 'map([.try, .status[0]]) | sort')"
is "and each has a site of its own" 3 "$(field 'map(.site) | unique | length')"
is "a row says which answer it was" 2 "$(field 'map(.answer) | unique | length')"
script shares <<'IN'
jq . "$STUB_DIR/f" >/dev/null 2>&1
jq . "$STUB_DIR/f" >/dev/null 2>&1
jq . "$STUB_DIR/f" >/dev/null 2>&1
jq . "$STUB_DIR/f" >/dev/null 2>&1
jq . "$STUB_DIR/f" >/dev/null 2>&1
jq . "$STUB_DIR/f" >/dev/null 2>&1
exit 0
IN
world true; got=''
for i in 1 2 3; do report; through shares "FAILING_CALLS_SHARE=$i/3"; see wrapped "${cmd[@]}"; got+=$(field 'map(.at)'); done
is "the shares together fail each call once" '["shares:2","shares:3","shares:4","shares:5","shares:6","shares:7"]' "$(jq -s -c 'add | sort' <<<"$got")"

# === Nothing of a script is left behind.
# gone <name>: the processes that the script noted have ended, which can take a moment. One with the state Z has,
# and in a container nobody may collect it.
gone() {
  local p i left=''
  for p in $(cat "$OUT/pids" 2>&1); do
    for i in 1 2 3 4 5 6 7 8 9 10; do [[ $(ps -o stat= -p "$p" 2>&1) == [^Z]* ]] || continue 2; sleep 0.2; done
    left+=" $p"
  done
  is "$1: no process is left" "" "$left"
}
# set -m gives the second sleep a process group of its own, as model-call.sh does for the CLI.
try hangs true 'hangs:2 jq=hang' FAILING_CALLS_LIMIT=2 <<'IN'
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || { sleep 60 & echo $! >>"$OUT/pids"; set -m; sleep 60 & echo $! >>"$OUT/pids"; wait; }
IN
gone hangs
try hang-cleans true 'hang-cleans:3 jq=hang' FAILING_CALLS_LIMIT=2 <<'IN'
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT; trap 'exit 1' TERM
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || sleep 60
IN
is "a script that is stopped can still remove its temporary folder" run "$(ls "$all")"
try stubborn true 'stubborn:2 jq=hang' FAILING_CALLS_LIMIT=1 <<'IN'
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || { trap '' TERM; echo $$ >>"$OUT/pids"; while :; do sleep 0.2; done; }
IN
gone stubborn
# stopped <name> [<wrapper>] [<status>]: starts the script on stdin and sends TERM to the wrapper once a process is noted.
# A wrapper that is named sends it to itself.
stopped() {
  local rc=0 i wrap=${2:-$wrap}
  script "$1"; through "$1"; world true; report
  "${cmd[@]}" >/dev/null 2>&1 </dev/null &
  for i in $(seq 100); do [[ ! -s $OUT/pids ]] || break; sleep 0.1; done
  [[ -n ${2:-} ]] || kill -TERM $! 2>/dev/null || :
  wait $! || rc=$?
  is "$1: the wrapper's status" "${3:-143}" "$rc"
  gone "$1"
  is "$1: the files are back" '{"a": true}' "$(cat "$STUB_DIR/f")"
  is "$1: no folder of the wrapper is left" run "$(ls "$all")"
}
stopped term <<'IN'
sleep 60 & echo $! >>"$OUT/pids"; wait
IN
stopped term-later <<'IN'
jq .a "$STUB_DIR/f" >/dev/null 2>&1 || { echo broken >"$STUB_DIR/f"; sleep 60 & echo $! >>"$OUT/pids"; wait; }
IN
stopped term-cleans <<'IN'
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
sleep 60 & echo $! >>"$OUT/pids"; wait
IN
# The wrapper gets TERM at the worst moments: while it starts the script, and while it looks for what the script left.
cat >"$tmp/term.py" <<'IN'
import os, runpy, signal, subprocess, sys, time
at, wrap, number = os.environ['TERM_AT'], os.environ['TERM_WRAP'], signal.Signals['SIG' + os.environ['TERM_NAME']]
class Popen(subprocess.Popen):
    def __init__(self, what, *more, **named):
        super().__init__(what, *more, **named)
        if what[0].startswith(at):
            if at != '/bin/ps':
                time.sleep(1)   # until the script has noted its process
            os.kill(os.getpid(), number)
subprocess.Popen = Popen
signal.signal(number, signal.SIG_DFL)   # bash starts a job in the background with QUIT ignored
sys.path.insert(0, os.path.dirname(wrap))
runpy.run_path(wrap, run_name='__main__')
IN
export TERM_AT=$root/ TERM_WRAP=$wrap TERM_NAME=TERM
stopped term-at-start "$tmp/term.py" <<'IN'
sleep 60 & echo $! >>"$OUT/pids"; wait
IN
TERM_NAME=QUIT
stopped quit "$tmp/term.py" 131 <<'IN'
sleep 60 & echo $! >>"$OUT/pids"; wait
IN
TERM_NAME=TERM
TERM_AT=/bin/ps
stopped term-at-end "$tmp/term.py" <<'IN'
sleep 60 & echo $! >>"$OUT/pids"
IN
# The run is over, its folder is gone, and nobody reads what the wrapper prints.
script term-prints <<'IN'
echo $$ >"$OUT/pids"; head -c 1000000 /dev/zero
IN
mkfifo "$tmp/unread"; exec 8<>"$tmp/unread"
through term-prints; world true; report; "${cmd[@]}" >&8 2>/dev/null &
for i in $(seq 100); do [[ ! -s $OUT/pids || $(ls "$all") != run ]] || break; sleep 0.1; done
sleep 0.5; kill -TERM $!
for i in $(seq 50); do kill -0 $! 2>/dev/null || break; sleep 0.1; done
kill -KILL $! 2>/dev/null || :
rc=0; wait $! || rc=$?
is "a wrapper whose output nobody reads ends at TERM" 143 "$rc"
exec 8>&-

# === The command, on the made-up repo in failing-calls-cases/tree. Each case changes a copy of its own in $t.
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 FAILING_CALLS_JOBS=2 FAILING_CALLS_MINUTES=2 SIGNED=$tmp/signed
made=$tmp/made t=$tmp/t own=docs/$$.$RANDOM
list=review/checks/failing-calls/scripts.tsv listed=review/checks/failing-calls/listed.tsv
exceptions=review/checks/exceptions.tsv template=review/templates/agent-repo
cp -R "$here/failing-calls-cases/tree" "$made"; : >"$made/$own"
mkdir -p "$made/$template"; cp -R "$made/.github" "$made/$template/"
cp -R "$here/failing-calls-cases/bin" "$made/review/tests/bin"
cp "$here/../checks/exceptions.py" "$made/review/checks/"
cp "$here/../checks/failing-calls/"{check,wrap.py,judge.py} "$made/review/checks/failing-calls/"
cp "$here/groups.sh" "$made/review/tests/"
git -C "$made" init -q; git -C "$made" add .; git -C "$made" commit -qm made
git -C "$made" update-ref refs/remotes/origin/dev HEAD

tree() { rm -rf "$t"; cp -R "$made" "$t"; }
commit() { git -C "$t" add .; git -C "$t" commit -qm change; }
# check <argument>...: runs the command. Its status is in rc, and what it printed in said and err.
check() {
  rc=0; "$t/review/checks/failing-calls/check" "$@" >"$tmp/said" 2>"$tmp/err" <"$input" || rc=$?
  said=$(cat "$tmp/said"); err=$(cat "$tmp/err")
}
# stamp.py gives each file of rows the first line that the command would write for the tree of the case.
cat >"$tmp/stamp.py" <<'IN'
import contextlib, io, json, sys
from pathlib import Path
folder, check = Path(sys.argv[1]), Path(sys.argv[2])
sys.argv, made = [str(check), '--help'], {'__name__': 'check', '__file__': str(check)}
try:
    with contextlib.redirect_stdout(io.StringIO()):
        exec(compile(check.read_text(), str(check), 'exec'), made)
except SystemExit:
    pass
tree, scripts = check.parents[3], made['read_list']()
files = made['fingerprint'](tree, made['files'](tree), scripts)
for path in folder.glob('*.jsonl'):
    rows = [x for x in path.read_text().splitlines() if '"share"' not in x]
    head = made['first_line'](made['unit_of'](path.name), rows, [x for x in scripts if x.runners], files)
    path.write_text('\n'.join([json.dumps(head)] + rows) + '\n')
IN
# join <folder> <argument>...: judges the rows in the folder, which a case may have changed, as if the case's tree gave them.
join() {
  local rows=$tmp/$1; shift
  /usr/bin/python3 -B "$tmp/stamp.py" "$rows" "$t/review/checks/failing-calls/check" 2>/dev/null || :
  check "$@" --join "$rows"
}
# says <name> <status> <text>: the command ended with the status and printed the text.
says() {
  n=$((n + 1)); [[ $rc == "$2" && "$said"$'\n'"$err" == *"$3"* ]] || bad "$1: want $2 and '$3', got $rc and '$said' '$err'"
}
first() { is "$1" "0 failing-calls: $2" "$rc $(head -n 1 "$tmp/said")"; }
last() { is "$1" "$2 failing-calls: $3" "$rc $(tail -n 1 "$tmp/said")"; }
# edit <file> <awk program>: changes a tab-separated file of the case.
edit() { awk -F '\t' -v OFS='\t' "$2" "$t/$1" >"$tmp/file"; cat "$tmp/file" >"$t/$1"; }
# no_folder <name>: the command left no temporary folder.
no_folder() { is "$1: no temporary folder is left" "" "$(ls /var/tmp/*/checkout/"$own" 2>/dev/null)"; }

fine="failing-calls: listed: ready, line 6, went on after \"ready: can't read the title\": jq -r .title …/pr.json
failing-calls: 2 scripts, 7 different calls, 0 red, 1 listed, 0 exceptions"
nothing='failing-calls: nothing it looks at has changed'
tree; mkfifo "$tmp/waits"; exec 8<>"$tmp/waits"
input=$tmp/waits; check --all; input=/dev/null; exec 8>&-
is "all is fine, also with a pipe on stdin that stays open" "0 $fine" "$rc $said"
no_folder "all is fine"

# --- The parts, and what --join makes of them.
for part in run-ready:1/3 run-ready:2/3,run-labels run-ready:3/3; do
  check --all --runners "$part" --out "$tmp/rows"; is "the part $part judges nothing" "0 " "$rc $said"
done
is "each runner has a file" "run-labels.1-1.jsonl run-ready.1-3.jsonl run-ready.2-3.jsonl run-ready.3-3.jsonl" "$(ls "$tmp/rows" | paste -s -d ' ' -)"
is "each call fails in one part" "" "$(for f in "$tmp/rows"/run-ready*; do jq '.site // empty' "$f" | sort -u; done | sort | uniq -d)"
check --all --join "$tmp/rows"; is "the parts together say the same" "0 $fine" "$rc $said"
for gone in run-ready.2-3 run-labels.1-1; do
  cp -R "$tmp/rows" "$tmp/less"; rm "$tmp/less/$gone.jsonl"
  join less --all; rm -r "$tmp/less"
  says "without $gone" 2 "${gone%%.*}"; is "without $gone: nothing is judged" "" "$said"
done
says "a runner that no part ran" 2 "$tmp/less does not hold all of: run-labels. In CI, look first whether one of the failing-calls parts failed. If none did, the runners lines in .github/workflows/ci.yml leave out a runner or one of its shares"
cp -R "$tmp/rows" "$tmp/failed"; echo '{"script": "ready", "result": "error", "status": [0, null], "says": "too many"}' >"$tmp/failed/run-labels.1-1.jsonl"
join failed --all; says "a wrapper that failed" 2 "ready: too many"
echo '{' >"$tmp/failed/run-labels.1-1.jsonl"; join failed --all; says "a file that can't be read" 2 "JSON"
check --runners run-none --out "$tmp/less"; says "a runner that isn't on the list" 2 \
  "scripts.tsv has no runner run-none. In CI the name comes from the runners lines in .github/workflows/ci.yml, so a renamed runner needs its new name there too"
# The first line of a file says whether it's whole and which files the runner ran on. It's public, so it names no folder.
part=$tmp/rows/run-ready.2-3.jsonl
is "a file begins with a line about itself" "[\"run-ready\",\"2/3\",$(($(wc -l <"$part") - 1)),[\"ready\",\"labels\"],true,5]" \
  "$(head -n 1 "$part" | jq -c '[.runner, .share, .rows, .scripts, (.files | test("^[0-9a-f]{40}$")), length]')"
less() { rm -rf "$tmp/less"; cp -R "$tmp/rows" "$tmp/less"; }
all_jobs='In CI, re-run all jobs (gh run rerun <run>, without --failed): a rerun of the failed ones judges the same rows again.'
for share in 1 2 3; do
  less; : >"$tmp/less/run-ready.$share-3.jsonl"; check --all --join "$tmp/less"
  says "share $share is empty" 2 "run-ready.$share-3.jsonl is not whole. Start run-ready again. $all_jobs"
done
less; sed '$d' "$part" >"$tmp/less/run-ready.2-3.jsonl"; check --all --join "$tmp/less"; says "a file that is cut at the end of a line" 2 "is not whole"
less; sed 1d "$part" >"$tmp/less/run-ready.2-3.jsonl"; check --all --join "$tmp/less"; says "a file without its first line" 2 "is not whole"
less; cp "$part" "$tmp/less/run-ready.1-3.jsonl"; check --all --join "$tmp/less"; says "a file with another one's name" 2 "is not whole"
tree; sed 's/ || exit 2/ || :/' "$made/review/labels" >"$t/review/labels"
less; check --all --runners run-ready:1/3 --out "$tmp/less"; check --all --join "$tmp/less"; says "a share of another run" 2 "run on other files"
tree; edit "$list" '$1 ~ /ready$/ { $3 = "-" } 1'; check --all --join "$tmp/rows"; says "the list gives a script other answers" 2 "run on other files"
tree; edit "$listed" '/^#/'; edit "$list" '$1 == "review/labels" { $4 = 3 } 1'; printf '# x\n' >>"$t/$exceptions"
check --all --join "$tmp/rows"; is "what the check compares the rows with can change without a new run" "0 2" "$rc $(grep -c -e "new listed" -e "3 when" "$tmp/said")"
tree; rm -rf "$tmp/less"; check --script labels --runners run-ready,run-labels --out "$tmp/less"
check --all --join "$tmp/less"; says "a run for one script says nothing about the others" 2 "run with --script"
check --script labels --join "$tmp/less"; last "and does for that script" 0 "1 scripts, 2 different calls, 0 red, 0 listed, 0 exceptions"
tree; printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$t/review/tests/run-labels.sh"
less; check --all --runners run-labels --out "$tmp/less"; is "a runner that stops leaves no older file" "2 run-ready.1-3.jsonl run-ready.2-3.jsonl run-ready.3-3.jsonl" \
  "$rc $(ls "$tmp/less" | paste -s -d ' ' -)"
tree

# --- What has changed.
check; is "nothing has changed, without an option" "0 $nothing" "$rc $said"
for file in docs/readme.md review/git-guard.sh review/checks/guard/x review/tests/{run.sh,cases.tsv,run-guard-check.sh,guard-faults.tsv}; do
  tree; mkdir -p "$(dirname "$t/$file")"; echo x >>"$t/$file"; [[ $file != docs/* ]] || commit
  join rows --since origin/dev; is "only $file has changed" "0 $nothing" "$rc $said"
done
for file in .github/agent-gate/ask.sh "$template/.github/agent-gate/x.jq" .github/verifier/x.jq review/labels review/tests/run-labels.sh .github/workflows/ci.yml; do
  tree; mkdir -p "$(dirname "$t/$file")"; echo '# x' >>"$t/$file"
  join rows --since origin/dev; is "$file has changed and isn't committed" "0 $fine" "$rc $said"
  commit
  join rows --since origin/dev; is "$file has changed" "0 $fine" "$rc $said"
done
tree; git -C "$t" mv review/tests/run-labels.sh docs/; git -C "$t" commit -qm moved
join rows --since HEAD^; is "a file has moved to another folder" "0 $fine" "$rc $said"
tree; git -C "$t" checkout -q -b other; echo '# x' >>"$t/review/labels"; commit; git -C "$t" update-ref refs/remotes/origin/dev HEAD
git -C "$t" checkout -q -; check; is "only dev has changed since the branch was made" "0 $nothing" "$rc $said"
check --since none; says "a commit that doesn't exist" 2 "none"

# --- The list against the folders and the numbers.
tree; mkdir "$t/.github/verifier"; echo '# loaded' >"$t/.github/verifier/new.sh"; printf '#!/usr/bin/env bash\n' >"$t/review/new"
printf '#!/usr/bin/env python3\n' >"$t/review/tally"; echo text >"$t/review/notes"; echo '# x' >"$t/.github/other.sh"
join rows --all; says "a script that isn't on the list" 1 "review/new isn't on the list"
says "a file that is only loaded" 1 ".github/verifier/new.sh isn't on the list"
says "a script that isn't for a shell" 1 "review/tally isn't on the list"
is "other files need no line" "" "$(grep -E 'other|notes' "$tmp/said")"
tree; rm "$t/review/labels"; join rows --all; says "a script that no longer exists" 1 "review/labels is on the list and no longer exists"
tree; cp "$t/review/labels" "$t/review/idle"; printf 'review/idle\trun-labels\t-\t-\n' >>"$t/$list"
join rows --all; says "a script that made no call" 1 \
  "idle made no call that could fail. Look whether its tests still start it (run-labels), and whether this machine is too slow for it."
is "a red message without a place stands before the total with its first line" \
  "failing-calls: red, with the messages at the start of this output: idle made no call that could fail. Look whether its tests still start it (run-labels), and whether this machine is too slow for it" \
  "$(tail -n 2 "$tmp/said" | head -n 1)"
tree; edit "$list" '$1 == "review/labels" { $4 = 5 } 1'
join rows --all; says "less than half of its calls" 1 "labels made 2 different calls, less than half of the 5"
is "a command that ends such a message can be copied from there" "review/checks/failing-calls/check --script labels --update" \
  "$(tail -n 2 "$tmp/said" | sed -n '1s/.*, run: //p')"
tree; edit "$list" '$1 == "review/labels" { $4 = 3 } 1'
join rows --all; first "one call fewer" "labels made 2 different calls, and 3 when the list was last updated"
for line in 'review/labels run-ready' 'review/labels - - -' 'review/labels run-ready - 2 because' 'review/labels run-ready - 5O' \
  'review/labels run-ready -  ' 'review/labels run-ready,run-signoff - 2'; do
  tree; tr ' ' '\t' <<<"$line" >>"$t/$list"; join rows --all; says "a line that can't be read: $line" 2 "scripts.tsv, line 6"
done
for line in '=======' 'ready jq' 'ready jq one'; do
  tree; tr ' ' '\t' <<<"$line" >>"$t/$listed"; join rows --all; says "a listed place that can't be read: $line" 2 "listed.tsv, line 3"
  is "and the check says no more about it: $line" 1 "$(wc -l <"$tmp/err" | tr -d ' ')"
done
tree; echo '=======' >>"$t/$listed"; check --runners run-ready --out "$tmp/early"; says "a part says so before it starts a runner" 2 "listed.tsv, line 3"

# --- The listed places.
new='new listed place: ready, line 6: jq -r .title …/pr.json (1 in ready, 0 in listed.tsv)'
tree; edit "$listed" '/^#/'; join rows --all; first "a listed place that isn't in the file" "$new"
tree; edit "$listed" '{ sub(/\.title/, ".name") } 1'; join rows --all; first "also when another one is gone" "$new"
tree; cp -R "$tmp/rows" "$tmp/more"; cat "$tmp/rows"/run-ready* | sed 's/"ready:6"/"ready:12"/' >>"$tmp/more/run-ready.1-3.jsonl"
join more --all
first "a second place with the same call" 'new listed place: ready, line 6 or ready, line 12: jq -r .title …/pr.json (2 in ready, 1 in listed.tsv)'
says "what to do with a new place" 0 "review/checks/failing-calls/check --script ready --update"
# add <jq filter>: makes $tmp/more, the parts with more rows: those of the listed place, changed by the filter.
add() { rm -rf "$tmp/more"; cp -R "$tmp/rows" "$tmp/more"; cat "$tmp/rows"/run-ready* | jq -c "select(.at == \"ready:6\") | $1" >>"$tmp/more/run-ready.1-3.jsonl"; }
add '.call = "-r .t"'; join more --all; is "a place that also has a shorter text isn't new" "0 0" "$rc $(grep -c new "$tmp/said")"
add '.call = "-r  .a\r.b" | .at = "ready:12"'; join more --all --update
join more --all; is "a call with odd spaces is one line of listed.tsv" "0 0" "$rc $(grep -c new "$tmp/said")"
last "and it is listed" 0 "2 scripts, 7 different calls, 0 red, 2 listed, 0 exceptions"
# A commit that a test makes has another hash in each run.
add '.call = "show 0f1b0cb41770812cee0344c916fddcbcddde05bc:x 0f1b0cb41770" | .at = "ready:12"'; join more --all --update
add '.call = "show 262d69617d329c99cf325160c41d73a93f8c436d:x 262d69617d32" | .at = "ready:12"'; join more --all
is "a call with another hash isn't new" "0 0" "$rc $(grep -c new "$tmp/said")"
while IFS=/ read -r result line; do
  add ".result = \"$result\" | .status = [0, 2] | .at = \"ready:12\" | .site = \"other\""; join more --all
  says "the line for $result" 0 "listed: ready, line 12, $line: jq -r .title …/pr.json"
done <<'IN'
silent-end/ended with status 2 and no message
unstable/gives another result in each run
hang/did not end in two tries, so nobody knows what the script does then
missed/did not make this call again
IN
# hung <jq condition>: makes $tmp/more, the parts in which the runs with these calls hang.
hung() {
  rm -rf "$tmp/more"; cp -R "$tmp/rows" "$tmp/more"
  for f in "$tmp/more"/*; do jq -c "if ($1) then .result = \"hang\" | .status[1] = null | .says = \"\" else . end" "$f" >"$tmp/file"; cp "$tmp/file" "$f"; done
}
tree; hung '.at == "ready:6"'; join more --all
first "a run that hangs is named first, also when its text is in listed.tsv" \
  "listed: ready, line 6, did not end in two tries, so nobody knows what the script does then: jq -r .title …/pr.json"
says "and its two different calls don't count" 0 "ready made 3 different calls, and 5 when the list was last updated"
last "as in the last line" 0 "2 scripts, 5 different calls, 0 red, 1 listed, 0 exceptions"
join more --all --update; says "with it there are no new numbers" 2 "ready, line 6"
is "and nothing is judged or written" "" "$said$(diff "$made/$list" "$t/$list"; diff "$made/$listed" "$t/$listed")"
join more --script labels --update; is "another script gets them" 0 "$rc"
# When such a call was red before the runs hung, it has to be red in another row. Two different calls stand on this line.
for f in "$tmp/more"/*; do jq -c 'if .result == "hang" then .once = "wrong" else . end' "$f" >"$tmp/file"; cp "$tmp/file" "$f"; done
once="ready, line 6, was red once, and the run that should confirm it did not end: jq -r .title …/pr.json
Start run-ready again when this machine has less to do. $all_jobs If it comes back, change the script so that it ends when this call fails."
tree; join more --all; says "a red result that no run could confirm" 2 "$once"; is "it judges nothing, unconfirmed" "" "$said"
cat "$tmp/rows"/run-ready* | jq -c 'select(.at == "ready:6") | .result = "wrong" | .status = [0, 0]' >"$tmp/red-rows"
head -n 1 "$tmp/red-rows" >>"$tmp/more/run-ready.1-3.jsonl"; join more --all; says "another call on its line is red" 2 "$once"
cat "$tmp/red-rows" >>"$tmp/more/run-ready.1-3.jsonl"; join more --all
last "the same call is red in another row" 1 "2 scripts, 7 different calls, 1 red, 0 listed, 0 exceptions"
hung '.script == "labels"'; join more --all; says "a script of which every run hangs" 1 "labels made no call that could fail."
add '.result = "missed" | .at = "ready:12" | .site = "other"'; join more --all
last "a call that wasn't made doesn't count" 0 "2 scripts, 7 different calls, 0 red, 2 listed, 0 exceptions"
add '.result = "missed" | .at = "ready:12"'; join more --all
last "a call that failed in another try isn't missed" 0 "2 scripts, 7 different calls, 0 red, 1 listed, 0 exceptions"

# --- Runners that don't get to their end.
tree; printf '%s\n' '#!/usr/bin/env bash' 'echo "3 of 3 other checks pass"' 'echo half' 'exit 1' >"$t/review/tests/run-labels.sh"
check --all; says "a runner that stops before its last line" 2 "run-labels"; is "it judges nothing" "" "$said"
check --all --runners run-labels --out "$tmp/none"; says "also as a part" 2 "run-labels"; is "it has no file" "" "$(ls "$tmp/none")"
for end in 'kill -KILL $$' 'exit 2'; do
  printf '%s\n' '#!/usr/bin/env bash' 'echo "3 of 3 other checks pass"' "$end" 'echo "4 of 4 checks pass"' >"$t/review/tests/run-labels.sh"
  check --all; says "a runner that ends with '$end' after a total" 2 "run-labels"; is "'$end': it judges nothing" "" "$said"
done
# Some runners have their tests in groups, and go on after one that stopped. The groups' file is the real one, because the
# check looks for its words.
cat >"$t/review/tests/run-labels.sh" <<'IN'
#!/usr/bin/env bash
set -euo pipefail
source "${BASH_SOURCE%/*}/groups.sh"
tmp=$(mktemp -d) finished=0 n=0 fail=0
trap '(( finished )) || groups_so_far; rm -rf "$tmp"' EXIT
bad() { fail=$((fail + 1)); echo "FAIL  $1"; }
half_ends() { n=2; bad "one test"; }
half_stops() { n=1; exit 0; }
cut_fails() { n=1; bad "one test"; }
cut_hangs() { until [[ -s $tmp/cut_fails.counts ]]; do sleep 0.1; done; sleep 60 & echo $! >>"$OUT/pids"; wait; }
run_groups "${1:-half_}"
echo "$((n - fail)) of $n checks pass"; finished=1; (( fail == 0 ))
IN
check --all; says "a group of tests that stops halfway" 2 "half_stops stopped before its end"; is "it judges nothing either" "" "$said"
rc=0; got=$("$t/review/tests/run-labels.sh" half_) || rc=$?
is "the runner itself goes on after it" "1 FAIL  one test|FAIL  half_stops stopped before its end|0 of 2 checks pass|" "$rc $(tr '\n' '|' <<<"$got")"
rc=0; got=$("$t/review/tests/run-labels.sh" none_) || rc=$?
is "a runner that finds none of its groups fails" "1 FAIL  no group of tests begins with none_" "$rc $(head -n 1 <<<"$got")"
# GitHub ends a job with INT, and it sends that to the runner alone. In a job in the background INT is ignored without set -m.
for sig in INT TERM; do
  world true; set -m; "$t/review/tests/run-labels.sh" cut_ >"$tmp/said" 2>/dev/null & set +m
  for i in $(seq 100); do [[ ! -s $OUT/pids ]] || break; sleep 0.1; done
  kill -"$sig" $!; rc=0; wait $! 2>/dev/null || rc=$?
  is "a run that $sig cuts off prints what its groups found" "FAIL  one test|cut_hangs did not get to its end|" "$(tr '\n' '|' <"$tmp/said")"
  is "and ends with no success, $sig" no "$( (( rc )) && echo no)"; kill "$(cat "$OUT/pids")"
done
# A test kills the wrapper while a call fails. It removes what that leaves: the script and the wrapper's folder.
printf '%s\n' '#!/usr/bin/env bash' 'jq . /dev/null || [[ -z ${NOTE:-} ]] || { echo $$ >"$OUT/pids"; echo "$FC_BOX" >"$NOTE"; exec sleep 60; }' >"$t/review/labels"
cat >"$t/review/tests/run-labels.sh" <<'IN'
#!/usr/bin/env bash
export NOTE=$OUT/note
"${BASH_SOURCE%/*}/../labels" &
for i in $(seq 300); do [[ ! -s $NOTE ]] || break; sleep 0.1; done
kill -KILL $! "$(cat "$OUT/pids")"; rm -rf "$(cat "$NOTE")"
echo "1 of 1 pass"
IN
world true; check --all; says "a wrapper that is killed" 2 "run-labels let 1 calls fail, and what came of 1 of them is missing. A wrapper was ended while a call failed, by a test or because memory ran out. Start it again."; is "it judges nothing, killed" "" "$said"
gone "a wrapper that is killed"; tree
# A wrapper that failed says why.
cat >"$t/review/tests/run-labels.sh" <<'IN'
#!/usr/bin/env bash
cd "${BASH_SOURCE%/*}/../../../report" && mkdir sites && touch sites/a..1 sites/a..2
echo '{"script": "labels", "result": "error", "status": [null, null], "says": "too many"}' >rows.0.jsonl; echo "1 of 1 pass"
IN
check --all; says "a wrapper that failed after it chose a call" 2 "labels: too many"
check --all --runners run-labels --out "$tmp/none"; says "a part whose wrapper failed" 2 "labels: too many"; is "its rows aren't saved" "" "$(ls "$tmp/none")"
# On a full disk the wrapper can make its file, and nothing gets into it.
printf '%s\n' '#!/usr/bin/env bash' ': >"${BASH_SOURCE%/*}/../../../report/rows.0.jsonl"' 'echo "1 of 1 pass"' >"$t/review/tests/run-labels.sh"
check --all; says "a wrapper that can't write" 2 "run-labels"
rm "$t/review/tests/run-labels.sh"; check --all; says "a runner that doesn't exist" 2 "run-labels"
# A runner whose rows can't be used stops no other one, and what went wrong before it is said too.
for left in 'mkdir sites && : >sites/a..1' ': >rows.0.jsonl'; do
  printf '%s\n' '#!/usr/bin/env bash' 'cd "${BASH_SOURCE%/*}/../../../report"' "$left" 'echo "1 of 1 pass"' >"$tmp/file"
  tree; cat "$tmp/file" >"$t/review/tests/run-labels.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'sleep 2; echo "1 of 1 pass"' >"$t/review/tests/run-ready.sh"
  rm -rf "$tmp/none"; check --all --runners run-ready,run-labels --out "$tmp/none"
  is "'$left' in one runner: the other one's rows are saved" "2 run-ready.1-1.jsonl" "$rc $(ls "$tmp/none")"
  sed 's/^cd /sleep 2; cd /' "$tmp/file" >"$t/review/tests/run-ready.sh"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$t/review/tests/run-labels.sh"
  check --all; says "'$left' after a runner that stopped" 2 "run-labels stopped before its last line"; says "'$left' is said as well" 2 "run-ready"
done
tree; printf '%s\n' '#!/usr/bin/env bash' '"${BASH_SOURCE%/*}/../labels"; echo "1 of 1 pass"' >"$t/review/tests/run-labels.sh"
printf '%s\n' '#!/usr/bin/env bash' 'sleep 60 & echo $! >>"$OUT/pids"; wait' >"$t/review/labels"
world true; FAILING_CALLS_MINUTES=0.1 check --all --runners run-labels --out "$tmp/none"
says "a runner that takes too long" 2 "run-labels"; gone "a runner that takes too long"; no_folder "a runner that takes too long"
world true; "$t/review/checks/failing-calls/check" --all --runners run-labels --out "$tmp/none" >/dev/null 2>&1 </dev/null &
for i in $(seq 100); do [[ ! -s $OUT/pids ]] || break; sleep 0.1; done
kill -TERM $!; rc=0; began=$SECONDS; wait $! || rc=$?
is "TERM ends the command" "143 soon" "$rc $( (( SECONDS - began > 20 )) || echo soon)"; gone "TERM ends the command"; no_folder "TERM ends the command"
# Runners that take too long are stopped together, because one that ignores TERM costs 30 seconds. Each of these two ends when
# both got TERM.
cp -R "$t" "$tmp/overdue"
for name in ready labels; do
  cat >"$tmp/overdue/review/tests/run-$name.sh" <<'IN'
#!/usr/bin/env bash
trap 'touch "$OUT/term.${0##*/}"; for i in $(seq 200); do [[ ! -e $OUT/term.run-ready.sh || ! -e $OUT/term.run-labels.sh ]] || { echo x >>"$OUT/both"; exit 1; }; sleep 0.1; done' TERM
sleep 60 & wait
IN
done
world true; rc=0
FAILING_CALLS_MINUTES=0.05 "$tmp/overdue/review/checks/failing-calls/check" --all --runners run-ready,run-labels --out "$tmp/none" >"$tmp/said" 2>"$tmp/err" </dev/null || rc=$?
is "two runners that take too long get TERM together" "2 2 2" "$rc $(grep -c 'did not end within' "$tmp/err") $(grep -c x "$OUT/both" 2>/dev/null)"
printf '%s\n' '#!/usr/bin/env bash' 'trap "sleep 2; exit 1" TERM; sleep 60 & echo $! >>"$OUT/pids"; wait' >"$t/review/labels"
world true; "$t/review/checks/failing-calls/check" --all --runners run-labels --out "$tmp/none" >/dev/null 2>&1 </dev/null &
for i in $(seq 100); do [[ ! -s $OUT/pids ]] || break; sleep 0.1; done
kill -TERM $!; sleep 1; kill -TERM $!; rc=0; wait $! || rc=$?
is "a second TERM changes nothing" 143 "$rc"; gone "a second TERM"; no_folder "a second TERM"
# Python ends with 1 when something unexpected happens, and here 1 says that something is red.
tree; for bad in FAILING_CALLS_JOBS=x FAILING_CALLS_MINUTES=x; do
  export "${bad?}"; check; is "$bad" "2 " "$rc $said"; export FAILING_CALLS_JOBS=2 FAILING_CALLS_MINUTES=2
done
echo 'x = (' >>"$t/review/checks/failing-calls/judge.py"; check; is "a file of the check that Python can't read" "2 " "$rc $said"
tree; sed 's/"2 labels"/"3 labels"/' "$made/review/tests/run-ready.sh" >"$t/review/tests/run-ready.sh"
check --script labels; last "a test that fails is no error of the check" 0 "1 scripts, 2 different calls, 0 red, 0 listed, 0 exceptions"
tree; edit "$list" '$1 ~ /signoff/ { $2 = "run-labels"; $5 = "" } 1'
printf '%s\n' '#!/usr/bin/env bash' '"${BASH_SOURCE%/*}/../signoff-agent-pr"; echo "1 of 1 pass"' >"$t/review/tests/run-labels.sh"; check --all
says "a runner for the sign-off script" 2 "signoff-agent-pr"
is "the sign-off script never ran" "" "$(ls "$SIGNED" 2>/dev/null)"

# --- What is red. A jq that fails counts as a no, first in the template's folder and then in the copy.
cat >"$tmp/red.txt" <<'IN'
failing-calls: ask.sh, line 5 (called from ready:7): a jq call failed, and the script ended with status 0, which is an answer, and not with 3.
  Call:              jq -e .draft …/pr.json at ask.sh:5 (called from ready:7)
  Normal run:        One is a draft
  With the failure:  One is ready
  Found by:          run-ready
Make the script stop when this call fails. For a yes/no question to jq:
  holds "whether PR #$what comes from this repo" --arg repo "$repo" '.head.repo.full_name == $repo' "$tmp/pr.json" || no "..."
Then run: review/checks/failing-calls/check --script ready
Keep the call and what depends on it. A message followed by the wrong answer is still the fault, and a rerun changes nothing.
A result that is right although the call failed is for the owner to accept: show in the PR why it's right, add the line to review/checks/exceptions.tsv and carry on.
failing-calls: ask.sh, line 5 (called from ready:8): a jq call failed, and the script still ended with status 0 and another result.
  Call:              jq -e .label …/pr.json at ask.sh:5 (called from ready:8)
  Normal run:        One is ready
  With the failure:  One has no label
  Found by:          run-ready
Make the script stop when this call fails. For a yes/no question to jq:
  holds "whether PR #$what comes from this repo" --arg repo "$repo" '.head.repo.full_name == $repo' "$tmp/pr.json" || no "..."
Then run: review/checks/failing-calls/check --script ready
Keep the call and what depends on it. A message followed by the wrong answer is still the fault, and a rerun changes nothing.
A result that is right although the call failed is for the owner to accept: show in the PR why it's right, add the line to review/checks/exceptions.tsv and carry on.
failing-calls: listed: ready, line 6, went on after "ready: can't read the title": jq -r .title …/pr.json
failing-calls: red, with the messages at the start of this output: ask.sh, line 5 (called from ready:7); ask.sh, line 5 (called from ready:8)
failing-calls: 1 scripts, 5 different calls, 2 red, 1 listed, 0 exceptions
IN
for folder in "$template/" ''; do
  tree; sed 's/die .*/rc=1/' "$made/.github/agent-gate/ask.sh" >"$t/${folder}.github/agent-gate/ask.sh"
  check --script ready; is "a fault in ${folder:-the copy}" "1 " "$rc $(diff "$tmp/red.txt" "$tmp/said")"
done
check --all --runners run-ready,run-labels --out "$tmp/red"
cp -R "$tmp/red" "$tmp/both"; grep silent-answer "$tmp/red/run-ready.1-1.jsonl" | jq -c '.result = "wrong" | .status = [3, 3]' >>"$tmp/both/run-ready.1-1.jsonl"
join both --script ready
says "one call with two results" 1 "ask.sh, line 5 (called from ready:7): a jq call failed, and the script still ended with status 3 and another result."
last "it is one message" 1 "1 scripts, 5 different calls, 2 red, 1 listed, 0 exceptions"
says "with each result" 1 "
  In other tests:    the script ended with status 0, which is an answer, and not with 3.
  Call: "
rm -r "$t/review/checks"; commit; mv "$t" "$tmp/older"; tree
check --tree "$tmp/older" --script ready; is "a fault in another checkout, which has no list" "1 " "$rc $(diff "$tmp/red.txt" "$tmp/said")"
sed 's/die .*/rc=0/' "$made/.github/agent-gate/ask.sh" >"$t/.github/agent-gate/ask.sh"; check --script ready
says "a status of the list is an answer" 1 "ask.sh, line 5 (called from ready:7): a jq call failed, and the script ended with status 3, which is an answer, and not with 0."
tree; sed 's/ || exit 2/ || :/' "$made/review/labels" >"$t/review/labels"; check --script labels
says "a count" 1 'labels, line 3: a jq call failed, and the script still ended with status 0 and another result.'
says "its example" 1 $'Make the script stop when this call fails. For example:\n  x=$(jq ...) || die "can\'t read ..."\nThen run: review/checks/failing-calls/check --script labels'
says "a write" 1 "labels, line 4: a gh call that writes to GitHub failed, and the script ended with status 0 without a word about it.
  Call:              gh api -X POST repos/o/r/issues/7/labels --input …/pr.json at labels:4
  Found by:          run-labels, run-ready
Make"
check --script none; says "a script that isn't on the list" 2 "none"
check --script ask.sh; says "a script that isn't checked" 2 "ready loads it"
# On a Mac run-settings starts its tests in a container, so the check says that it leaves them to CI.
mkdir "$tmp/mac"; cat >"$tmp/mac/python3" <<'IN'
#!/bin/bash
exec /usr/bin/python3 -c 'import sys, runpy; sys.platform = "darwin"; del sys.argv[0]; runpy.run_path(sys.argv[0], run_name="__main__")' "$@"
IN
chmod 755 "$tmp/mac/python3"
tree; edit "$list" '$1 == "review/labels" { $2 = "run-settings" } { print }'; mv "$t/review/tests/run-labels.sh" "$t/review/tests/run-settings.sh"
GITHUB_ACTIONS='' PATH=$tmp/mac:$PATH check --script labels; says "a script whose tests run in a container on a Mac" 2 "labels is left out of the check: on a Mac its tests run in a container. CI checks it"
GITHUB_ACTIONS='' PATH=$tmp/mac:$PATH check --all; first "a full check on a Mac says what it leaves out" "labels is left out: on a Mac its tests run in a container. CI checks it"
last "the others are checked on a Mac" 0 "1 scripts, 5 different calls, 0 red, 1 listed, 0 exceptions"
printf 'failing-calls\tlabels\tjq -e .label\twhy\t#1\n' >>"$t/$exceptions"
GITHUB_ACTIONS='' PATH=$tmp/mac:$PATH check --all; last "an exception for a script that is left out isn't called useless" 0 "1 scripts, 5 different calls, 0 red, 1 listed, 0 exceptions"
GITHUB_ACTIONS=true PATH=$tmp/mac:$PATH check --script labels; last "GitHub's Mac has no container" 0 "1 scripts, 2 different calls, 0 red, 0 listed, 0 exceptions"

# In a full check labels starts the real ready, so the calls that ready makes for a PR with no label count for labels.
tree; echo 'echo "{}" >"$1/pr.json"; "${BASH_SOURCE%/*}/../.github/agent-gate/ready" "$1"' >>"$t/review/labels"
check --script ready; last "a named script makes the calls of a full check" 0 "1 scripts, 5 different calls, 0 red, 1 listed, 0 exceptions"

# --- The exceptions.
except() { tree; printf 'failing-calls\t%s\t%s\t%s\t#1\n' "$@" >>"$t/$exceptions"; }
except ask.sh .draft why ask.sh 'jq -e .label' why
join red --all; last "each hit has an exception" 0 "2 scripts, 7 different calls, 0 red, 1 listed, 2 exceptions"
except ask.sh .draft why
join red --all; last "only one has" 1 "2 scripts, 7 different calls, 1 red, 1 listed, 1 exceptions"
join rows --all; says "an exception that fits nothing" 1 "exceptions.tsv, line 2 fits nothing"
join rows --script ready; last "an exception that fits nothing, with --script" 0 "1 scripts, 5 different calls, 0 red, 1 listed, 0 exceptions"
except ask.sh 'jq -e' why
join red --all; says "an exception that fits two calls" 1 "exceptions.tsv, line 2 fits more than one call, so it excuses none: ask.sh, \"jq -e\". Give it a longer part of one of them:
  jq -e .draft …/pr.json at ask.sh:5 (called from ready:7)
  jq -e .label …/pr.json at ask.sh:5 (called from ready:8)"
last "and excuses none" 1 "2 scripts, 7 different calls, 3 red, 1 listed, 0 exceptions"
# One line of a helper can make the same call for two callers, and only the lines tell them apart.
rm -rf "$tmp/same"; cp -R "$tmp/red" "$tmp/same"; sed 's/ \.label / .draft /' "$tmp/red/run-ready.1-1.jsonl" >"$tmp/same/run-ready.1-1.jsonl"
except ask.sh '.draft …/pr.json at ask.sh:5 (called from ready:8)' why
join same --all; last "an exception for one of two callers" 1 "2 scripts, 7 different calls, 1 red, 1 listed, 1 exceptions"
for text in 'at ask.sh:5 (called from ready:7)' ' at ask.sh:5 (called from ready:7)' ready:7; do
  except ask.sh "$text" why; join red --all
  says "an exception for a place, '$text'" 1 "exceptions.tsv, line 2 names only a place, so it would excuse each call there: ask.sh, \"$text\"."
  last "'$text' excuses none" 1 "2 scripts, 7 different calls, 3 red, 1 listed, 0 exceptions"
done
except ready ready:7 why; join red --all; says "a place in another file's exception" 1 'line 2 fits nothing that is red: ready, "ready:7"'
except ask.sh .draft ''; join rows --all; says "an exception with no reason" 2 "reason"

# --- The new numbers.
stale() { edit "$list" '$4 ~ /[0-9]/ { $4 = 9 } 1'; edit "$listed" '/^#/'; printf 'labels\tjq gone\t1\n' >>"$t/$listed"; }
tree; stale; join rows --all --update; is "the new numbers aren't red" "0 0 red" "$rc $(grep -o '[0-9]* red' "$tmp/said")"
is "both files have them" "" "$(diff "$made/$list" "$t/$list"; diff "$made/$listed" "$t/$listed")"
tree; stale; cp "$t/$list" "$tmp/list"; cp "$t/$listed" "$tmp/listed"; join red --all --update
is "while something is red, both files stay as they are" "1 " "$rc $(diff "$tmp/list" "$t/$list"; diff "$tmp/listed" "$t/$listed")"
says "and it says so before what is red and the total" 1 "--update wrote nothing, because something is red. Repair that first.
failing-calls: red, with the messages at the start of this output: ask.sh, line 5 (called from ready:7); ask.sh, line 5 (called from ready:8)
failing-calls: 2 scripts, "
is "what is red comes before a new listed place" "ask.sh, line 5" "$(head -n 1 "$tmp/said" | grep -o 'ask.sh, line 5')"
except ask.sh .draft why ask.sh 'jq -e .label' why; stale; join red --all --update
is "an exception lets it write" "0 " "$rc $(diff "$made/$listed" "$t/$listed")"
tree; stale; join rows --script labels --update
is "only the named script gets new ones" "9 2 1" "$(awk -F '\t' '$4 ~ /[0-9]/ { print $4 }' "$t/$list" "$t/$listed" | paste -s -d ' ' -) $(wc -l <"$t/$listed" | tr -d ' ')"

# --- A script that reads stdin. Without the mark only the normal run gets the text, so the others differ.
for mark in '0 listed reads stdin' '1 listed'; do
  tree; printf '%s\n' '#!/usr/bin/env bash' 'cat; jq . /dev/null 2>/dev/null || :; jq -R . "$1" >/dev/null 2>&1 || :' >"$t/review/hook"
  printf '%s\n' '#!/usr/bin/env bash' 'echo text | "${BASH_SOURCE%/*}/../hook" "$BASH_SOURCE" >/dev/null; echo "1 of 1 pass"' >"$t/review/tests/run-hook.sh"
  chmod +x "$t/review/hook" "$t/review/tests/run-hook.sh"
  printf 'review/hook\trun-hook\t-\t1\t%s\n' "${mark:9}" >>"$t/$list"
  check --script hook --runners run-hook --out "$tmp/hook"
  is "a file beside the runner has no folder in its name" '["-R . review/tests/run-hook.sh"]' "$(jq -s -c 'map(select(.call | tostring | test("-R")) | .call) | unique' "$tmp/hook"/*)"
  check --script hook; last "a script that reads stdin, marked with '${mark:9}'" 0 "1 scripts, 2 different calls, 0 red, ${mark:0:8}, 0 exceptions"
done

finished=1
printf '%s of %s failed\n' "$fail" "$n"
(( fail == 0 ))

#!/usr/bin/env bash
# Tests for review/checks/failing-calls/. Each case is a script of a few lines that runs once without the
# wrapper and once with it. The wrapper has to report the rows that the case names, and its caller has to see
# the same output, status and files both times. gh and claude are the stand-ins in failing-calls-cases/bin.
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

try slow true '' FAILING_CALLS_LIMIT=1 <<'IN'
sleep 1.5
jq .a "$STUB_DIR/f"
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

# === Which calls are the same, and how often each one fails.
script tries <<'IN'
x=$(gh api repos/o/r 2>/dev/null); echo "got $x"
IN
through tries FAILING_CALLS_TRIES=2; world true; report
for i in 1 2 3; do see wrapped "${cmd[@]}"; done
is "a call fails in two starts, and in the second one GitHub's error is there as JSON" \
  '[[1,"got "],[2,"got {\"message\":\"Server Error\",\"documentation_url\":\"https://docs.github.com/rest\",\"status\":\"500\"}"]]' \
  "$(field 'map([.try, .failed[0]]) | sort')"
is "both rows name the call as sites/ does" "[\"$(cd "$rep/sites" && basename ./*.1 .1)\"]" "$(field 'map(.site) | unique')"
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

finished=1
printf '%s of %s failed\n' "$fail" "$n"
(( fail == 0 ))

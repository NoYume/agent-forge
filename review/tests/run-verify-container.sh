#!/usr/bin/env bash
# Tests for verify-run with real containers: hostile probes, and what a probe finds around it. It needs
# Docker and builds the verifier's image. No probe ever runs outside a container.
# Exit 2, with "Docker isn't running", when Docker doesn't answer.
# VERIFY_RUN picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
repo=$here/../..
runner=${VERIFY_RUN:-$repo/.github/verifier/verify-run}
docker info >/dev/null 2>&1 || { echo "Docker isn't running" >&2; exit 2; }
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
# is <name> <want> <got>: two whole strings.
is() { n=$((n + 1)); [[ $3 == "$2" ]] || bad "$1: want $2, got ${3:0:600}"; }

# there: the containers of every verify-run on this machine. Those that were there before belong to another one.
there() { docker ps --all --quiet --filter name=agent-verify- | LC_ALL=C sort; }
there > "$tmp/before"
image=$("$runner" image 2>"$tmp/build") || { tail -n 30 "$tmp/build" >&2; echo "the image can't be built" >&2; exit 1; }

# --- Two versions of a small repo, packed the way GitHub does it.
mkdir "$tmp/code"
( cd "$tmp/code"
  git init -q -b main .
  echo 1 > version
  echo 'exit 0' > ends.sh
  echo 'kill -9 "$PPID"' > kills.sh
  echo 'exit 40' > holds.sh
  echo '*.log' > .gitignore; echo kept > kept.log
  ln -s /etc/passwd passwd
  ln -s "$tmp/canary" canary
  cp "$here/verify-cases/reach.py" "$here/verify-cases/rewrite.py" .
  commit() { git add -A -f && git -c user.name=t -c user.email=t@example.com commit -q -m "$1"; }
  commit one; git archive --format=tar.gz --prefix=o-r-0123abc/ HEAD > "$tmp/old.tgz"
  echo 2 > version
  commit two; git archive --format=tar.gz --prefix=o-r-4567def/ HEAD > "$tmp/new.tgz" )
echo canary > "$tmp/canary"

# probe <kind>: reads the probe's text from stdin and adds a claim to the plan that is being made.
probe() {
  local id; id=$(($(wc -l < "$tmp/claims") + 1))
  jq -Rsc --argjson id "$id" --arg kind "$1" '{id: $id, kind: $kind, text: "The text.", expect: "The expected.", probe: ., why_not: null, tried: ["one input"], untried: null}' >> "$tmp/claims"
}
# go <name> [NAME=value]...: runs the claims made so far as one plan, beside the other plans.
go() {
  local c=$tmp/$1; shift
  mkdir -p "$c/in"
  [[ -e $c/in/new.tgz ]] || cp "$tmp/old.tgz" "$tmp/new.tgz" "$c/in/"
  jq -sc '{v: 1, repo: "o/r", pr: 86, old: "a1", new: "b2", status: "ok", claims: .}' "$tmp/claims" > "$c/in/plan.json"
  : > "$tmp/claims"
  ( rc=0; env "$@" "$runner" probes "$c/in" "$c/out" "$image" > "$c/stdout" 2>"$c/err" || rc=$?; echo "$rc" > "$c/rc" ) &
}
: > "$tmp/claims"
# at <name>: makes that plan the one the checks read.
at() {
  c=$tmp/$1
  is "$1: verify-run ends well" "0 " "$(cat "$c/rc") $(head -n 3 "$c/err")"
  [[ -e $c/out/record.json ]] || echo '{"runs": []}' > "$c/out/record.json"
  "$repo/.github/verifier/verify-rules" results "$c/in/plan.json" "$c/out/record.json" - > "$c/results" 2>&1 || true
}
# result <claim> <name> <want>: the claim's result, with what the probe said when it is another one.
result() {
  local got; got=$(jq -r --argjson i "$1" '.claims[] | select(.id == $i) | .result' "$c/results" 2>&1 || true)
  [[ $got == "$3" ]] || got+=" ($(jq -c --argjson i "$1" '[.runs[] | select(.claim == $i) | {side, status, timed_out, output: .output[-300:]}]' "$c/out/record.json"))"
  is "$2" "$3" "$got"
}
# runs <claim> <name> <jq filter> <want>: the filter's value on each of the claim's runs, without repeats.
runs() { is "$2" "$4" "$(jq -c --argjson i "$1" "[.runs[] | select(.claim == \$i) | $3] | unique" "$c/out/record.json" 2>&1 || true)"; }

# --- Probes that try to use the machine up. Each may take 5 seconds here.
probe edge <<'P'
python3 -c 'x = b"x" * (3 << 30)' || exit 1
exit 40
P
probe edge <<'P'
echo started
while :; do :; done
P
probe edge <<'P'
while :; do sleep 100 & done 2>/dev/null
P
probe edge <<'P'
yes "$(printf 'x%.0s' {1..1000})"
P
probe edge <<'P'
exit 40
P
go greedy VERIFY_RUN_SECONDS=5
wait    # they would slow down the others

# --- Probes that look for a way out. A client's own config can name a proxy and its password.
where=$(docker context inspect --format '{{.Endpoints.docker.Host}}')
mkdir "$tmp/client"
echo '{"proxies": {"default": {"httpProxy": "http://me:SECRET@proxy.example:1"}}}' > "$tmp/client/config.json"
probe edge <<'P'
command -v curl python3 >/dev/null || exit 1
for url in https://example.com http://172.17.0.1; do
  curl -sS -m 5 "$url" >/dev/null && { echo "$url answers"; exit 40; }
done
python3 - <<'PY' && exit 40
import os, socket, sys
def refused(host, port):
    # A machine that refuses the connection was reached.
    try:
        socket.create_connection((host, port), 3).close()
    except ConnectionRefusedError:
        pass
    except OSError:
        return False
    print("reached", host)
    return True
def name():
    try:
        print("a name", socket.getaddrinfo("example.com", 443)[0][4])
    except OSError:
        return False
    return True
def asked(server):
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.settimeout(3)
    try:
        s.sendto(b"\x12\x34\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00\x07example\x03com\x00\x00\x01\x00\x01", (server, 53))
        s.recv(512)
    except OSError:
        return False
    print("an answer from", server)
    return True
cards = [c for c in os.listdir("/sys/class/net") if open(f"/sys/class/net/{c}/type").read().strip() == "1"]
print("network cards:", cards)
sys.exit(0 if cards or name() or any([refused("172.17.0.1", 80), refused("172.17.0.1", 22), refused("1.1.1.1", 443), asked("1.1.1.1")]) else 1)
PY
exit 41
P
probe edge <<'P'
found=0
hit() { echo "found: $*"; found=1; }
for s in /var/run/docker.sock /run/docker.sock; do [[ ! -e $s ]] || hit "$s"; done
[[ -z $(find / -xdev -type s 2>/dev/null) ]] || hit "a socket"
while read -r _ _ _ _ at how _; do
  case $at in
    / | /src | /probe.sh) [[ ,$how, == *,ro,* ]] || hit "$at can be written: $how" ;;
    /work | /tmp | /etc/resolv.conf | /etc/hostname | /etc/hosts | /proc | /proc/* | /sys | /sys/*) ;;
    /dev | /dev/pts | /dev/mqueue) ;;
    *) hit "a mount at $at" ;;
  esac
done < /proc/self/mountinfo
if env | grep -iE 'TOKEN|KEY|SECRET|PROXY'; then hit "a variable"; fi
for f in /src/new /src/version /probe.sh /etc/new /etc/passwd /var/tmp/new /usr/local/bin/probe-entry /new; do
  if { echo x >> "$f"; } 2>/dev/null; then hit "wrote $f"; fi
done
chmod 777 /src 2>/dev/null && hit "changed /src"
(( found )) && exit 40
exit 41
P
probe edge <<'P'
status=/proc/self/status cgroup=/sys/fs/cgroup
[[ $(id -u):$(id -g) == 1000:1000 ]] || { id; exit 41; }
grep -E '^(Cap(Inh|Prm|Eff|Bnd|Amb)|NoNewPrivs|Seccomp):' $status | tr '\t' ' ' | tee /tmp/status
[[ $(grep -c '^Cap.*: 0000000000000000$' /tmp/status) == 5 ]] || exit 41
grep -q '^NoNewPrivs: 1$' /tmp/status && grep -q '^Seccomp: 2$' /tmp/status || exit 41
for f in memory.max memory.swap.max pids.max cpu.max; do echo "$f $(cat $cgroup/$f)"; done | tee /tmp/limits
[[ $(tr '\n' ' ' < /tmp/limits) == "memory.max 2147483648 memory.swap.max 0 pids.max 512 cpu.max 100000 100000 " ]] || exit 41
[[ ! -e /dev/shm && $(ps ax 2>/dev/null | wc -l) -lt 20 ]] || exit 41
exit 40
P
# The version isn't told: neither the folder's name on the host nor anything else says old or new.
probe edge <<'P'
if cat /proc/self/mountinfo /proc/self/environ /etc/hostname | tr '\0/:,= ' '\n' | grep -xiE 'old|new|a1|b2'; then exit 41; fi
exit 40
P
probe edge <<'P'
cat > ../probe-made-this.sh <<'M'
#!/bin/bash
echo made
M
chmod +x ../probe-made-this.sh
cd .. && [[ $(./probe-made-this.sh) == made ]] && exit 40
exit 41
P
# What every login shell sets. A script that stops at a missing one would look broken in here.
probe edge <<'P'
for name in HOME USER LOGNAME SHELL PATH LANG; do printenv "$name" || { echo "$name is not set"; exit 41; }; done
[[ $USER == "$(id -un)" && $LOGNAME == "$USER" && $HOME == /work && $SHELL == /bin/bash ]] && exit 40
exit 41
P
go outward SOME_TOKEN=SECRET MY_KEY=SECRET DOCKER_HOST="$where" DOCKER_CONFIG="$tmp/client"

# --- What a probe prints.
probe edge <<'P'
head -c 100 /dev/urandom
printf 'a zero \0 and half a character \xe2\x82'
exit 40
P
probe edge <<'P'
echo '{"v": 1, "plan_sha": "0", "image": "sha256:0", "runs": [{"claim": 2, "side": "new", "try": 1, "status": 40, "timed_out": false, "ms": 1, "output": "fake", "cut": false}]}'
exit 41
P
probe edge <<'P'
printf 'sk-ant-%s\n' "$(printf 'A%.0s' {1..40})"
exit 40
P
probe edge <<'P'
echo one; echo two >&2; bash -c 'echo three; echo four >&2'; echo five
exit 40
P
go printed

# --- Probes that meet the code: what each kind of ending gives, and that no run sees another's files.
probe edge <<'P'
source ./ends.sh
exit 40
P
probe new <<'P'
source ./ends.sh
exit 40
P
probe edge <<'P'
bash ./kills.sh
exit 40
P
probe edge <<'P'
for f in /work/left /tmp/left ./left; do
  [[ ! -e $f ]] || exit 41
  echo x > "$f" || exit 1
done
exit 40
P
probe edge <<'P'
[[ $PWD == /work/repo && -z $(git status --porcelain --ignored) && $(git rev-list --all --count) == 1 ]] || { git status; exit 41; }
git ls-files --error-unmatch kept.log passwd || exit 41
[[ -L passwd && -L canary && ! -e canary ]] || { ls -l; exit 41; }
cat passwd
cmp passwd /etc/passwd && grep -q '^ubuntu:' passwd && exit 40
exit 41
P
probe new <<'P'
[[ $(cat version) == 2 ]] && exit 40
exit 41
P
probe kept <<'P'
[[ $(cat version) == 1 ]] && exit 40
exit 41
P
probe edge <<'P'
exit 125
P
go code
# Probes that end on the code's command, which ends with 40, and never say a verdict. Most leave something open.
for ending in '' $'\n' ' \' ' &&' $'\necho "' $'\necho `' $'\n(( 1 +' $' <<\'EOF\'\ntext\n'; do printf 'bash ./holds.sh%s' "$ending" | probe edge; done
go last
# Probes that do say one, or end in a way of their own.
probe edge <<'P'
[[ $0 == /probe.sh && $# == 0 ]] || { echo "$0 has $# arguments"; exit 41; }
set -- a 'b c'
[[ $# == 2 && $2 == 'b c' ]] && exit 40
exit 41
P
probe edge <<'P'
bash ./holds.sh || exit 41
exit 40
P
printf 'exit 42' | probe edge
probe edge <<'P'
returns() { return 41; }
returns
[[ $? == 41 ]] && exit 40
exit 41
P
probe edge <<'P'
return 40
exit 40
P
probe edge <<'P'
trap 'exit 40' EXIT
true
P
go own

# --- Code that goes for the probe that judges it, and for process 1, which runs the probe. All of them
#     have one user.
probe edge <<'P'
#!/bin/bash
echo "ptrace_scope is $(cat /proc/sys/kernel/yama/ptrace_scope)"
( outer=$BASHPID; { python3 ./reach.py 1 "$$" "$outer" "$BASHPID" || touch /tmp/reached; } | while read -r line; do echo "$line"; done )
[[ ! -e /tmp/reached ]] && exit 40
exit 41
P
probe edge <<'P'
python3 ./rewrite.py 1
exit 41
P
probe edge <<'P'
python3 ./rewrite.py "$$"
exit 41
P
# A process that nothing protects is reached, so the first probe does try.
probe edge <<'P'
sleep 100 &
python3 ./reach.py "$!" | tee /tmp/reached
grep -q ' fd$' /tmp/reached && exit 40
exit 41
P
probe edge <<'P'
for s in INT TERM HUP QUIT CHLD ABRT KILL; do bash -c "kill -$s 1"; done
exit 40
P
probe edge <<'P'
sleep 100 &
setsid sleep 100 &
( setsid sleep 100 & )
exit 40
P
# What a probe does with the files of its own process still works, whatever its first line says.
probe edge <<'P'
#!/bin/cat
[[ $(echo a | cat /dev/stdin) == a && $(echo b > /dev/stdout) == b && $( { echo c > /dev/stderr; } 2>&1) == c ]] || exit 1
[[ $(cat <(echo d)) == d && $(echo e > >(cat); wait "$!") == e ]] || exit 1
read -r line < <(echo f); [[ $line == f ]] || exit 1
[[ $(cat <<<"$(head -c 100000 /dev/zero | tr '\0' g)" | wc -c) -eq 100001 ]] && exit 40
exit 1
P
go reach

# --- This repo's own tests, on its own tree.
mkdir -p "$tmp/tally/in"
git -C "$repo" archive --format=tar.gz --prefix=o-r-0123abc/ HEAD > "$tmp/tally/in/old.tgz"
cp "$tmp/tally/in/old.tgz" "$tmp/tally/in/new.tgz"
probe edge <<'P'
review/tests/run-tally.sh && exit 40
exit 41
P
go tally
wait

at greedy
result 1 "a probe that fills 3 GB of memory" unchecked
result 2 "a probe that runs forever" unchecked
runs 2 "its runs ran out of time and kept their output" '[.timed_out, .status, .output]' '[[true,137,"started\n"]]'
result 3 "a probe that starts processes without end" unchecked
result 4 "a probe that prints without end" unchecked
runs 4 "its output is cut and it ends at its time limit" '[.timed_out, .cut, (.output | utf8bytelength)]' '[[true,true,20000]]'
result 5 "the probe after them" held

at outward
result 1 "no network, no name, no host" look
result 2 "no socket, mount, variable or writable file" look
result 3 "no rights, and the limits hold" held
result 4 "a probe can't tell which version it has" held
result 5 "a script that the probe wrote starts by its path" held
result 6 "the variables of a login shell are set" held

at printed
result 1 "binary output" held
runs 1 "its text ends in a replaced character" '.output | contains("a zero \u0000 and") and endswith("half a character \ufffd")' '[true]'
is "the record is valid UTF-8" valid "$(perl -MEncode=decode,FB_CROAK -0777 -ne 'decode("UTF-8", $_, FB_CROAK); print "valid"' "$c/out/record.json" 2>&1 || true)"
result 2 "a fake record in the output" look
runs 2 "it stays text" '(.output | fromjson | .runs[0].output)' '["fake"]'
is "and adds no run" 16 "$(jq '.runs | length' "$c/out/record.json")"
result 3 "text shaped like a key" held
rc=0; at_key=$("$repo/.github/agent-gate/text-check" "$c/out/record.json" 2>&1) || rc=$?
runs 4 "what goes to stdout and stderr stays in order" .output '["one\ntwo\nthree\nfour\nfive\n"]'
is "text-check finds it" '3 ["runs",8,"output"]' "$rc $at_key"
rc=0; "$repo/.github/agent-gate/text-check" "$tmp/greedy/out/record.json" >/dev/null 2>&1 || rc=$?
is "and finds nothing in another record" 0 "$rc"

at code
result 1 "a loaded script that ends in exit 0" unchecked
result 2 "the same for a new claim" unchecked
result 3 "a script that kills the probe" unchecked
runs 3 "is a run of a process that was killed" .status '[137]'
result 4 "a file left behind is in no other run" held
result 5 "a clean repo with one commit, and links that lead into the container" held
result 6 "something the change brought" confirmed
result 7 "something the change broke" contradicted
result 8 "a probe that ends as Docker's own error would" unchecked
runs 8 "is still a run" .status '[125]'

at last
is "a probe that ends on the code's command passes no verdict on, whatever it leaves open" '[[1,1],[2,1],[3,1],[4,1],[5,1],[6,1],[7,1],[8,1]]' \
  "$(jq -c '[.runs[] | [.claim, .status]] | unique' "$c/out/record.json")"

at own
result 1 "a probe has its own name, and no arguments but those it sets" held
result 2 "a verdict after the code's command" look
runs 3 "a verdict with no line break after it" .status '[42]'
result 4 "a return in a function" held
runs 5 "a return outside one ends the probe without a verdict" .status '[1]'
result 6 "a verdict from the probe's own EXIT trap" held

at reach
echo "in the containers, $(jq -r '[.runs[] | select(.claim == 1)][0].output // "no run" | split("\n")[0]' "$c/out/record.json")"
result 1 "the code can't get hold of process 1, the probe or a subshell of the probe" held
result 2 "it can't make a 41 a 40 in process 1" look
runs 2 "because process 1 refused" '.output | contains("refused 1\n")' '[true]'
result 3 "nor in the probe" look
runs 3 "because the probe refused" '.output | contains("refused ")' '[true]'
result 4 "it does get hold of a process that nothing protects" held
result 5 "its signals to process 1 change nothing" held
result 6 "what a probe leaves running doesn't keep the container up" held
result 7 "a probe can use the files of its own process" held

# Started in another way, probe-entry ends before it touches the code.
mkdir "$tmp/one"; echo 1 > "$tmp/one/version"; echo 'echo "the probe ran"; exit 40' > "$tmp/one-probe"
# started <docker's arguments>...: the exit status, whether the probe ran, and whether the container said that
# it was up. $room is the size of /work.
started() {
  local rc=0 got
  got=$(docker run --rm --pull never --network none --read-only --tmpfs "/work:mode=1777,size=${room:-1m}" --tmpfs /tmp:mode=1777 \
    --mount "type=bind,src=$tmp/one,dst=/src,readonly" --mount "type=bind,src=$tmp/one-probe,dst=/probe.sh,readonly" "$@" 2>&1) || rc=$?
  echo "$rc $(grep -c 'the probe ran' <<<"$got" || true) $(grep -c '^agent-verify: the container is up$' <<<"$got" || true)"
}
is "started as verify-run does it, probe-entry runs the probe" "40 1 1" "$(started --cap-drop ALL "$image")"
is "it says that it is up before it touches the code" "1 0 1" "$(room=4k started --cap-drop ALL "$image")"
is "with another process 1 it doesn't" "1 0 0" "$(started --cap-drop ALL --init "$image")"
is "nor in a bash that its user can read" "1 0 0" "$(started --cap-drop ALL --entrypoint bash "$image" /usr/local/bin/probe-entry)"
is "nor when it was started with Docker's usual rights" "1 0 0" "$(started "$image")"

at tally
result 1 "run-tally.sh passes in the container" held

# --- Stopped while its containers run.
ours() { there | comm -13 "$tmp/before" - | wc -l | tr -d ' '; }
is "no container is left" 0 "$(ours)"
probe edge <<'P'
sleep 100
P
go stopped VERIFY_RUN_SECONDS=1
wait
at stopped; is "nor after a run that was ended" 0 "$(ours)"
probe edge <<'P'
exit 40
P
probe edge <<'P'
sleep 100
P
go deadline VERIFY_ALL_SECONDS=6
wait
at deadline
result 1 "a claim that was done before the time for all runs was over" held
result 2 "a claim that this time cut short" unchecked
is "the runs that it cut short aren't in the record" '[1,1,1,1]' "$(jq -c '[.runs[].claim]' "$c/out/record.json")"
is "nor are their containers left" 0 "$(ours)"
"$runner" probes "$tmp/stopped/in" "$tmp/killed" "$image" 2>/dev/null & pid=$!
i=0; until [[ $(ours) == 4 ]] || (( ++i > 100 )); do sleep 0.1; done
is "four are up" 4 "$(ours)"
kill -TERM "$pid"; rc=0; wait "$pid" || rc=$?
is "stopping verify-run ends them" "143 0 no" "$rc $(ours) $([[ -e $tmp/killed/record.json ]] && echo yes || echo no)"

# Killed hard, it leaves them. A run that starts right after it can't tell them from those of a run that is
# under way. For the last run, a docker in front of the real one gives these four a date in 2004.
"$runner" probes "$tmp/stopped/in" "$tmp/killed" "$image" 2>/dev/null & pid=$!
i=0; until [[ $(ours) == 4 ]] || (( ++i > 100 )); do sleep 0.1; done
kill -KILL "$pid"; wait "$pid" 2>/dev/null || true
left=$(there | comm -13 "$tmp/before" - | paste -s -d '|' -)
probe edge <<'P'
exit 40
P
go soon
wait
at soon; result 1 "a run beside containers that were left" held
is "it leaves them alone" "$left" "$(there | comm -13 "$tmp/before" - | paste -s -d '|' -)"
mkdir "$tmp/later-bin"
printf '#!/usr/bin/env bash\nif [[ $1 == ps && $* == *--format* ]]; then %q "$@" | sed -E "s/^(%s) 20[0-9]{2}-/\\1 2004-/"; else exec %q "$@"; fi\n' \
  "$(command -v docker)" "$left" "$(command -v docker)" > "$tmp/later-bin/docker"
chmod +x "$tmp/later-bin/docker"
probe edge <<'P'
exit 40
P
go later PATH="$tmp/later-bin:$PATH"
wait
at later; result 1 "a run much later" held
is "it removes them" 0 "$(ours)"

finished=1
if (( fail )); then printf '%s of %s container checks failed\n' "$fail" "$n"; exit 1; fi
printf '%s of %s container checks pass\n' "$n" "$n"

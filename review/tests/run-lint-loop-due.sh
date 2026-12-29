#!/usr/bin/env bash
# Tests for scripts/lint-loop-due.sh and for its hook in settings/claude.json. Nothing here talks to GitHub:
# gh is a stub, and agent-forge is a temp repo with a table of its own and one worktree.
# DUE picks the script under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
scripts=$here/../../scripts
script=${DUE:-$scripts/lint-loop-due.sh}
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT

forge=$tmp/forge
git init -q -b work "$forge"
git -C "$forge" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m one
git -C "$forge" worktree add -q -b other "$tmp/tree"
git init -q "$tmp/elsewhere"
mkdir -p "$forge/evals/lint-loop" "$tmp/bin" "$tmp/plain"
table=$forge/evals/lint-loop/agent-forge.md

cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$STUB_DIR/log"
# gh is a Go program, and SIGALRM doesn't end it.
if [[ -f $STUB_DIR/slow ]]; then trap '' ALRM; sleep 10; fi
if [[ -f $STUB_DIR/fail ]]; then cat "$STUB_DIR/fail" >&2; exit 1; fi
cat "$STUB_DIR/answer"
EOF
chmod +x "$tmp/bin/gh"

fail=0; n=0
check() { local name=$1; shift; n=$((n + 1)); "$@" >/dev/null 2>&1 || { fail=$((fail + 1)); printf 'FAIL  %s  [%s]\n' "$name" "$(head -c 300 "$tmp/out" 2>/dev/null)"; }; }

day() { jq -nr --argjson d "$1" '(now - $d * 86400) | strftime("%Y-%m-%d")'; }
line() { printf '# Table\n\nRead up to PR #%s, merged %s. Last round: %s.\n\n| a |\n' "$1" "$2" "$3" >"$table"; }
# prs <newer>: that many PRs merged after the line's time, the line's own PR and two older ones.
prs() {
  jq -n --argjson n "$1" '[range($n) | {number: (108 + .), mergedAt: "2026-12-27T07:00:00Z"}]
    + [{number: 107, mergedAt: "2026-12-27T06:05:40Z"}, {number: 106, mergedAt: "2026-12-27T06:05:39Z"},
       {number: 90, mergedAt: "2026-12-01T00:00:00Z"}]' >"$tmp/answer"
}
# fresh: a table from today and an answer with no PR to count.
fresh() { rm -f "$tmp/fail" "$tmp/slow"; : >"$tmp/log"; line 107 2026-12-27T06:05:40Z "$(day 0)"; prs 0; }
# run <folder>: the script in a session in that folder.
run() {
  rc=0; SECONDS=0
  (cd "$1" && PATH="$tmp/bin:$PATH" STUB_DIR=$tmp FORGE_DIR=$forge "$script" </dev/null) >"$tmp/out" 2>"$tmp/err" || rc=$?
  took=$SECONDS
}
# says <name> <line>: ends with 0 and prints that line and nothing else. An empty line means no output at all.
says() {
  check "$1: exit 0" test "$rc" -eq 0
  check "$1: nothing on stderr" test ! -s "$tmp/err"
  check "$1: output" test "$(cat "$tmp/out")" = "$2"
}
rest='so the routine is due. Give evals/lint-loop/README.md to a background agent.'
unknown="lint loop: couldn't find out whether the routine is due:"

fresh; prs 9; run "$forge"; says "9 PRs" ""
check "9 PRs: asks for the merged PRs into dev" grep -qxF 'pr list --base dev --state merged --limit 100 --json number,mergedAt' "$tmp/log"

fresh; prs 10; run "$forge"; says "10 PRs" "lint loop: 10 PRs were merged into dev since #107, $rest"
fresh; prs 12; run "$tmp/tree"; says "a worktree" "lint loop: 12 PRs were merged into dev since #107, $rest"
mkdir -p "$forge/evals/deep"
fresh; prs 10; run "$forge/evals/deep"; says "a folder below the top" "lint loop: 10 PRs were merged into dev since #107, $rest"

fresh; line 107 2026-12-27T06:05:40Z "$(day 50)"; run "$forge"; says "50 days" ""
fresh; line 107 2026-12-27T06:05:40Z "$(day 51)"; run "$forge"; says "51 days" "lint loop: the last round was 51 days ago, $rest"
check "51 days: GitHub isn't asked" test ! -s "$tmp/log"

for folder in elsewhere plain; do
  fresh; prs 10; run "$tmp/$folder"; says "a session in $folder" ""
  check "a session in $folder: GitHub isn't asked" test ! -s "$tmp/log"
done

fresh; printf 'error connecting to api.github.com\ncheck your internet connection\n' >"$tmp/fail"; run "$forge"
says "gh fails" "$unknown error connecting to api.github.com"
fresh; : >"$tmp/fail"; run "$forge"; says "gh fails without a word" "$unknown gh pr list ended with status 1"

fresh; : >"$tmp/slow"; run "$forge"; says "gh takes ten seconds" "$unknown GitHub gave no answer within 5 seconds"
check "gh takes ten seconds: done within six" test "$took" -le 6

# Answers that can't be read.
for answer in 'not json' '' '{"message": "Bad credentials"}' '[{"number": 108}]' '[{"number": 108, "mergedAt": "yesterday"}]' '[] []'; do
  fresh; printf '%s' "$answer" >"$tmp/answer"; run "$forge"
  says "the answer '$answer'" "$unknown can't read the list of merged PRs from gh"
done

bad_line="$unknown can't read the line 'Read up to PR #...' in evals/lint-loop/agent-forge.md"
fresh; printf '# Table\n\n| a |\n' >"$table"; run "$forge"; says "a table without the line" "$bad_line"
fresh; line x 2026-12-27T06:05:40Z "$(day 0)"; run "$forge"; says "a PR number that isn't one" "$bad_line"
fresh; line 107 2026-12-27 "$(day 0)"; run "$forge"; says "a merge time without a time" "$bad_line"
fresh; line 107 2026-13-27T06:05:40Z "$(day 0)"; run "$forge"; says "a merge time in month 13" "$bad_line"
fresh; line 107 2026-12-27T06:05:40Z 2026-02-30; run "$forge"; says "a round on 30 February" "$bad_line"
fresh; rm "$table"; run "$forge"; says "no table" "$unknown evals/lint-loop/agent-forge.md is missing"

# A PATH with what the script needs before it reaches jq, and no jq.
mkdir "$tmp/nojq"
for tool in bash git grep; do ln -s "$(command -v "$tool")" "$tmp/nojq/$tool"; done
fresh; rc=0
(cd "$forge" && PATH="$tmp/nojq" FORGE_DIR=$forge "$script" </dev/null) >"$tmp/out" 2>"$tmp/err" || rc=$?
says "no jq" "$unknown jq is missing"

# A PATH with all that the script needs, but no gh.
mkdir "$tmp/nogh"
for tool in bash git grep jq mktemp rm perl head; do ln -s "$(command -v "$tool")" "$tmp/nogh/$tool"; done
nogh() { rc=0; (cd "$forge" && PATH="$tmp/nogh" FORGE_DIR=$forge "$script" </dev/null) >"$tmp/out" 2>"$tmp/err" || rc=$?; }
fresh; nogh; says "no gh" "$unknown gh is missing"
fresh; line 107 2026-12-27T06:05:40Z "$(day 51)"; nogh; says "no gh after 51 days" "lint loop: the last round was 51 days ago, $rest"

# The hook has an entry of its own: a session gets no output from sync.sh's entry when doctor.sh ends with 2.
# shellcheck disable=SC2088  # the settings hold the ~ as text
hook='~/agent-forge/scripts/lint-loop-due.sh'
check "settings: the hook, with a timeout of 10" jq -e --arg c "$hook" \
  '[.hooks.SessionStart[].hooks[] | select(.command == $c and .type == "command" and .timeout == 10)] | length == 1' \
  "$here/../../settings/claude.json"
check "settings: the hook's file can run" test -x "$here/../../${hook#*agent-forge/}"

finished=1
printf '%d of %d failed\n' "$fail" "$n"
(( fail == 0 ))

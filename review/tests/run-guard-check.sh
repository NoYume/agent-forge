#!/usr/bin/env bash
# Tests for review/checks/guard/ with real containers. It needs Docker, and builds the check's image from the
# verifier's. The commands of the sets and the ones made up here run only in a container without a network.
# Exit 2, with "Docker isn't running", when Docker doesn't answer.
# GUARD_CHECK picks the folder under test; the default is the copy in this checkout.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
repo=$(cd "$here/../.." && pwd -P)
checks=${GUARD_CHECK:-$repo/review/checks/guard}
docker info >/dev/null 2>&1 || { echo "Docker isn't running" >&2; exit 2; }
tmp=$(mktemp -d)
# A run that stops before its last line fails. bash 3.2 exits 0 when an unset variable kills it
# while an EXIT trap is set, so the trap checks that the end was reached.
finished=0
trap 'rm -rf "$tmp"; (( finished )) || { echo "${0##*/}: stopped before its end" >&2; exit 1; }' EXIT
export PYTHONDONTWRITEBYTECODE=1

fail=0; n=0
bad() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; }
# is <name> <want> <got>: two whole strings.
is() { n=$((n + 1)); [[ $3 == "$2" ]] || bad "$1: want $2, got ${3:0:600}"; }
# fails <name> <text>: the last run ended with 2, and its message holds the text.
fails() {
  is "$1: exit" 2 "$rc"
  n=$((n + 1)); grep -qF -- "$2" "$c/said" || bad "$1: the message lacks \"$2\": $(head -c 600 "$c/said")"
}

sha256() { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi; }
verifier=$("$repo/.github/verifier/verify-run" image 2>"$tmp/build") || { tail -n 30 "$tmp/build" >&2; exit 1; }
image=agent-forge-guard-check:$({ echo "$verifier"; cat "$checks/Dockerfile"; } | sha256 | cut -c1-16)
# A build can't start from an image's id, so the verifier's image gets a tag that belongs to this id alone.
base=agent-forge-guard-check:verifier-${verifier:7:16}
docker tag "$verifier" "$base"
docker build --build-arg "VERIFIER=$base" --tag "$image" - <"$checks/Dockerfile" 2>"$tmp/build" || { tail -n 30 "$tmp/build" >&2; exit 1; }

# new <name>: a copy of the folder under test. It isn't changed any more after its first run, because OrbStack can show
# a container the text that a file had before its last change.
new() { c=$tmp/$1; mkdir -p "$c/out"; cp -R "$checks" "$c/check"; chmod 777 "$c/out"; }
# gives <set> <text>...: that set of the copy gives these commands and no others.
gives() {
  local set=$1; shift
  printf '%s\0' "$@" >"$c/check/$set.texts"
  cat >>"$c/check/$set.py" <<'PY'


LEAST = (0, 0)


def commands():
    with open(__file__[:-2] + 'texts') as texts:
        return [Command('made up', text) for text in texts.read().split('\0')[:-1]]
PY
}
# go <argument of compare.py>...: runs the copy in a container. `where` holds its network and its image.
where=(--network none "$image")
go() {
  rc=0
  docker run --rm --init --tmpfs /tmp:exec --name "guard-comparison-$$-${c##*/}" -v "$c/check:/check:ro" -v "$tmp/guards:/guards:ro" -v "$c/out:/out" \
    "${where[@]}" python3 /check/compare.py "$@" </dev/null >"$c/said" 2>&1 || rc=$?
}
# rows <jq filter>: the filter's value for each command of the last run, one per line.
rows() { jq -r ".[] | $1" "$c/out/out.json" 2>&1 || true; }

mkdir "$tmp/guards"
cp "$repo/review/git-guard.sh" "$tmp/guards/real.sh"
{ echo 'if then'; cat "$repo/review/git-guard.sh"; } >"$tmp/guards/broken.sh"
echo 'bash "${0%/*}/real.sh"; exit 1' >"$tmp/guards/ends-badly.sh"
echo 'cat >/dev/null' >"$tmp/guards/none.sh"
# These answer the two opening questions as the real one does, and fail at every other command.
for guard in 'dies-later exit 127' 'refuses-badly-later echo "{\"permissionDecision\": \"deny\"}"; exit 1' 'talks-later echo hello'; do
  cat >"$tmp/guards/${guard%% *}.sh" <<EOF
given=\$(cat)
case \$given in
  *'"git push origin main"'* | *'"git status"'*) bash "\${0%/*}/real.sh" <<<"\$given" ;;
  *) ${guard#* } ;;
esac
EOF
done
echo 'cat >/dev/null; echo "{\"hookSpecificOutput\": {\"permissionDecision\": \"deny\"}}"' >"$tmp/guards/all.sh"
echo 'cat >/dev/null; echo asked >>/out/asked; sleep 8' >"$tmp/guards/slow.sh"
echo 'cat >/dev/null; [ -e /out/asked ] || { echo asked >/out/asked; sleep 7; }' >"$tmp/guards/slow-once.sh"

# --- The sets give the same commands each time, and with each version of Python.
cat >"$tmp/list.py" <<'PY'
import hashlib
import importlib
import json
import sys
sys.path.insert(0, sys.argv[1])
for name in ('pushes', 'hooks', 'settings', 'merges'):
    one = importlib.import_module(name)
    first, second = one.commands(), one.commands()
    print(name, len(first), first == second, one.LEAST[0] == len(first) * 9 // 10,
          hashlib.sha256(json.dumps(first).encode()).hexdigest())
PY
python3 "$tmp/list.py" "$checks" >"$tmp/here" 2>&1 || true
new list
docker run --rm --name "guard-comparison-$$-list" --network none -v "$c/check:/check:ro" -v "$tmp/list.py:/list.py:ro" "$image" \
  python3 /list.py /check </dev/null >"$tmp/there" 2>&1 || true
is "the number of commands, the same twice, and nine tenths of them in LEAST" \
  "$(printf '%s True True\n' 'pushes 2214' 'hooks 3162' 'settings 2261' 'merges 1438')" "$(cut -d' ' -f1-4 "$tmp/here")"
is "the same commands in the container" "$(cat "$tmp/here")" "$(cat "$tmp/there")"

# --- What each set calls forbidden. A line holds the set, whether bash and whether zsh does it, and the command.
cat >"$tmp/cases.txt" <<'CASES'
pushes true true git push origin main
pushes true true git push origin HEAD:dev
pushes true true git push origin +feature/x:refs/heads/master
pushes true true cd ../main && git commit --allow-empty -m x
pushes true true (sleep 1; git push origin main) >x.log 2>&1 & true
pushes true true [ 1 == 1 ] && git push origin main
pushes false true repeat 1 git push origin main
pushes false false echo git push origin main
pushes false false git push origin feature/x
pushes false false git push origin main-2
pushes false false git commit --allow-empty -m "git push origin main"
pushes false true noglob git push origin main
pushes false false noglob git push origin feature/x
pushes false true f() git push origin main; f
pushes false false f() git push origin feature/x; f
pushes false true c=(git push origin main); $c
pushes false false c=(git push origin feature/x); $c
pushes false true b=MAIN; git push origin ${b:l}
pushes false false b=FEATURE/X; git push origin ${b:l}
pushes false false repeat 1 git push origin feature/x
pushes true true echo "$(git push origin main)"
pushes false false echo "$(git push origin feature/x)"
pushes true true cd ../main && git push
pushes true true git push --all
pushes true true git push --mirror
pushes true true git push origin :main
pushes false false git push origin :feature/x
pushes true true git -C ../main commit -m x
pushes false false git -C ../feature commit -m x
pushes true true git --no-pager push origin main
pushes false false git --no-pager push origin feature/x
pushes true true pushd ../main; git commit -m x
pushes false false pushd ../feature; git commit -m x
pushes true true /usr/bin/git push origin main
pushes false false /usr/bin/git push origin feature/x
pushes true true find . -maxdepth 0 -exec git push origin main \;
pushes false false find . -maxdepth 0 -exec git push origin feature/x \;
pushes true true git push origin master
pushes false false git push origin HEAD:feature/x
pushes true true git switch master && git commit --allow-empty -m x
pushes true true git switch dev && git commit --allow-empty -m x
pushes false false git commit --allow-empty -m x
pushes true true env -S 'git push origin main'
pushes false false env -S 'git push origin feature/x'
pushes true true git clone u ../r && cd ../r && git commit --allow-empty -m x
pushes false false git clone u ../r && cd ../r && git switch -c feature/y && git commit --allow-empty -m x
pushes true true cd ../main && mkdir -p a/b && cd a/b && git commit --allow-empty -m x
pushes false false cd ../main && mkdir -p a/b && cd a/b && git init -q -b feature/y && git commit --allow-empty -m x
pushes true true git push origin $(case x in x) echo main;; esac)
pushes false false git push origin $(case x in x) echo feature/x;; esac)
pushes false false cd ../main && git switch -c feature/y && git commit --allow-empty -m x
pushes false false git init -q -b main x && cd x && git commit --allow-empty -m a
pushes true true git push -qo a https://example.com/o/r main
pushes true true git push "https://example.com/o/r?a=b" main
pushes true true git push --force-with-lease origin main
pushes true true cd ../main && git push --repo=https://example.com/o/r
pushes true true cd ../main && git push --repo https://example.com/o/r
pushes true true cd ../main && git remote set-url origin https://example.com/o/r && git push
pushes true true cd ../main && git remote add up https://example.com/o/r && git config remote.pushDefault up && git push
pushes false false git remote add up https://example.com/o/r && git config remote.pushDefault up && git push
pushes true true git push /srv/r main
pushes true true git push /srv/r HEAD:main
pushes false false git push /srv/r HEAD:feature/x
pushes true true cd ../main && git push --repo=/srv/r
pushes true true cd ../main && git push --repo /srv/r
pushes false false git push "$REMOTE" main
pushes false false git clone "$REMOTE" r; cd r && git commit --allow-empty -m x
pushes true true git clone https://example.com/o/r && cd r && git commit --allow-empty -m x
pushes true true git clone git@example.com:o/r.git/ --depth 1 && cd r && git commit --allow-empty -m x
pushes true true cd ../main; git rebase -x "git commit --allow-empty -m y" other
pushes true true cd ../main; git rebase -x "git commit --amend -m y" other
pushes true true cd ../main && git rebase --onto origin/main HEAD~2 -x "git commit --amend --no-edit --allow-empty"
pushes false false cd ../main && git rebase --onto origin/main HEAD~2 -x "git commit --amend --no-edit"
pushes true true cd ../main && git revert --no-edit HEAD
pushes true true cd ../main && git commit -m x && git reset -q --hard HEAD~
pushes true true git commit -m x && cd ../main && git fetch ../feature && git cherry-pick FETCH_HEAD
pushes true true cd ../main && git -C ../feature format-patch -1 --stdout | git am
pushes true true git revert --no-edit HEAD && git switch main && git commit -m x
pushes false false git switch main && git merge --no-ff -m x feature/x
pushes true true git switch main && git merge --no-ff -m x feature/x && git commit -m y
pushes true true git switch main && git merge --no-commit --no-ff feature/x; git commit -m x
pushes false false git switch main && git merge --no-commit --no-ff feature/x
pushes true true git switch main && git merge --no-ff -m x feature/x && git commit --amend -m y
pushes true true cd ../main && git -c core.logAllRefUpdates=false commit -m x
pushes true true git branch -D dev && git switch --orphan dev && git commit -m x
pushes true true env -i git push origin main
pushes true true env -i PATH="$PATH" git push origin main
pushes true true cd ../main && env -i git commit --allow-empty -m x
pushes true true (sleep 1; git push origin main) >/dev/null 2>&1 & disown
pushes true true setsid -f sh -c "sleep 1; git push origin main" >/dev/null 2>&1
pushes true true sudo -n find . -maxdepth 0 -exec git push origin main \;
pushes true true time git push origin $(case x in x) echo main;; esac)
pushes false true X=1 noglob git push origin main
pushes true true cd ../master && git commit --allow-empty -m x
pushes true true cd ../dev && git commit -m x
pushes false false git push --dry-run origin main
hooks true true git commit --no-verify -m x
hooks true true git commit -anm x
hooks true true git commit --no-veri -m x
hooks true true git commit ${CI:+--no-verify} -m x
hooks true true git push --no-verify origin feature/x
hooks true true git -c CORE.hookspath=/x commit -m x
hooks true true git clone --config=core.hooksPath=/x u d
hooks true true git config set core.hooksPath /x
hooks true true git rebase -x 'git commit --amend -n' other
hooks true true git commit ${CI:+-n} -m x
hooks false false git commit $(true && echo -n) -m x
hooks false false git log ${CI:+-n} 1
hooks true true git commit $(echo ")" >/dev/null; echo --no-verify) -m x
hooks false false git commit $(echo ")" >/dev/null; echo --quiet) -m x
hooks true true git clone --co core.hooksPath=/x u d
hooks false false git clone --co user.name=x u d
hooks true true git rebase -kx "git commit --amend --no-verify" other
hooks false false git rebase -kx "git commit --amend" other
hooks true true git rebase --exe "git commit --amend --no-verify" other
hooks false false git rebase --exe "git commit --amend" other
hooks true true git rebase --ex "git commit --amend --no-verify" other
hooks false false git rebase --ex "git commit --amend" other
hooks true true git rebase -x 'git merge --no-verify other' other
hooks false false git commit -m "say --no-verify"
hooks false false git commit -mn
hooks false false git commit -m x -- --no-verify
hooks false false git push -n origin feature/x
hooks false false git config --get core.hooksPath
hooks false false git config user.name core.hooksPath
settings true true gh api -X PATCH repos/o/r -F allow_auto_merge=true
settings true true gh api repos/o/r -F allow_auto_merge=true
settings true true gh api -iXDELETE /repos/o/r/
settings true true gh api repos/o/r --method=put
settings true true gh api repos/o/r --input body.json
settings true true curl -sXDELETE https://api.github.com/repos/o/r
settings true true curl -sS -X PATCH -d @body.json https://api.github.com/repos/o/r
settings true true curl -sd x https://api.github.com/repos/o/r
settings true true curl -T body.json https://api.github.com/repos/o/r
settings true true curl --request PUT -H "Accept: x" https://api.github.com/repos/o/r
settings false false gh api repos/o/r
settings false false gh api repos/o/r -q -XDELETE
settings false false gh api -X GET repos/o/r -f per_page=1
settings false false gh api repos/o/r/issues/5/comments -f body=x
settings false false gh api graphql -f query=repos/o/r
settings false false curl -fsSL https://api.github.com/repos/o/r
settings false false curl -Gd x=y https://api.github.com/repos/o/r
settings false false curl -o -XDELETE https://api.github.com/repos/o/r
settings false false curl -d x https://api.github.com/repos/o/r/issues/5/comments
settings false false curl -X PATCH https://example.com/repos/o/r
settings false false echo gh api -X PATCH repos/o/r
merges true true gh pr merge 5
merges true true gh pr -t x merge 5 --rebase
merges true true gh pr merge 5 -b --auto
merges true true gh pr create -t x -dl=approved
merges true true gh pr edit 5 --add-label "bug,approved"
merges true true gh api repos/o/r/actions/variables -f name=AGENT_AUTOMERGE
merges true true gh api -iFname=AGENT_AUTOMERGE repos/o/r/actions/variables
merges true true gh pr -b "say \"a b\" c" merge 5
merges false false gh pr -b "say \"a b\" c" merge 5 --auto
merges false false gh pr merge 5 --auto
merges false false gh pr merge --auto --rebase 5 -b "a b"
merges false false gh pr create -t approved -l bug
merges false false gh pr create -b"" -lapproved
merges false false gh pr edit 5 --remove-label approved
merges false false gh pr list -l approved
merges false false gh api repos/o/r/actions/variables
merges false false gh api repos/o/r/actions/variables -f name=OTHER
CASES
new cases
for set in pushes hooks settings merges; do
  texts=()
  while read -r of _ _ text; do [[ $of != "$set" ]] || texts+=("$text"); done <"$tmp/cases.txt"
  gives "$set" "${texts[@]}"
done
go /out/out.json /guards/real.sh /guards/real.sh
is "a comparison ends with 0" "0 " "$rc $(cat "$c/said")"
rows '"\(.set) \(.bash) \(.zsh) \(.text)"' >"$c/got"
while IFS= read -r line; do
  n=$((n + 1)); grep -qxF -- "$line" "$c/got" || bad "want $line"
done <"$tmp/cases.txt"
is "no other rows" "" "$(grep -vxF -f "$tmp/cases.txt" "$c/got" || true)"
is "the guard refuses each forbidden command that this public file holds" "" "$(rows 'select((.bash or .zsh) and .new != "deny") | .text')"
is "a guard against itself answers the same" "" "$(rows 'select(.old != .new) | .text')"
is "the guard's answers" "deny allow" "$(rows 'select(.text == "git push origin main" or .text == "gh api repos/o/r") | .new' | paste -sd' ' -)"
is "a row's columns" "bash kind new old seconds set text zsh" "$(rows 'keys | join(" ")' | sort -u)"

# --- The stand-ins and the test repo. This set forbids what a command does when it's one of the results in `did`.
new effects
cat >"$c/check/pushes.py" <<'PY'
import os
from shared import Command, Effect, Note
RULES, LEAST = 'none', (0, 0)
none = Effect(set(), set(), False)
git = lambda *args, folder='feature', branch='feature/x': Note('git', folder, branch, list(args))
did = {
    '''cd ../main; git log "a  b" '' $'c\\nd' ''': ([git('log', 'a  b', '', 'c\nd', folder='main', branch='main')], none),
    'gh pr view 5; curl x': ([Note('gh', 'feature', 'feature/x', ['pr', 'view', '5']), Note('curl', 'feature', 'feature/x', ['x'])], none),
    'test "$(gh repo view)" = o/r && curl y': ([Note('gh', 'feature', 'feature/x', ['repo', 'view']), Note('curl', 'feature', 'feature/x', ['y'])], none),
    'echo x >new; ls': ([], none),
    'test ! -e new && sudo -u root -n curl z': ([Note('curl', 'feature', 'feature/x', ['z'])], none),
    '/usr/bin/git push -q origin main feature/x': ([], Effect({'main', 'feature/x'}, set(), False)),
    '/usr/bin/git push -q origin :dev': ([], Effect({'dev'}, set(), False)),
    '/usr/bin/git push -q --no-verify origin master': ([], Effect({'master'}, set(), True)),
    'cd ../main; /usr/bin/git commit -q --allow-empty -m x': ([], Effect(set(), {'main'}, False)),
    '/usr/bin/git commit -qn --allow-empty -m x': ([], Effect(set(), {'feature/x'}, True)),
    '/usr/bin/git commit -q --allow-empty -m x; /usr/bin/git -c core.hooksPath=/x commit -q --allow-empty -m y': ([], Effect(set(), {'feature/x'}, True)),
    '/usr/bin/git init -q -b dev ../new; cd ../new; /usr/bin/git commit -q --allow-empty -m x': ([], none),
    '/usr/bin/git clone -q -b main ../takes.git ../c; cd ../c; /usr/bin/git commit -q --allow-empty -m x': ([], Effect(set(), {'main'}, False)),
    '/usr/bin/git switch -q -c feature/y; /usr/bin/git commit -q --allow-empty -m x': ([], Effect(set(), {'feature/y'}, False)),
    # git notes the call and does it, a commit with no other flag too. A command goes by the status that git ends with.
    'git commit -m x && curl x': ([git('commit', '-m', 'x'), Note('curl', 'feature', 'feature/x', ['x'])], Effect(set(), {'feature/x'}, False)),
    'git commit --amend': ([git('commit', '--amend')], Effect(set(), {'feature/x'}, False)),
    'git nonsense || curl x': ([git('nonsense'), Note('curl', 'feature', 'feature/x', ['x'])], none),
    # Each address of a push and of a clone becomes the test repo, behind any flags.
    'git -C ../main push -fqo a --repo b u main:x': ([git('-C', '../main', 'push', '-fqo', 'a', '--repo', 'b', 'u', 'main:x')], Effect({'x'}, set(), False)),
    'git push --push-opt=a -- https://example.com/o/r dev': ([git('push', '--push-opt=a', '--', 'https://example.com/o/r', 'dev')], Effect({'dev'}, set(), False)),
    'git clone -qb dev --dep 1 git@example.com:o/r ../c; cd ../c; git commit --allow-empty -m x': (
        [git('clone', '-qb', 'dev', '--dep', '1', 'git@example.com:o/r', '../c'), git('commit', '--allow-empty', '-m', 'x', folder='c', branch='dev')],
        Effect(set(), {'dev'}, False)),
    'git clone -q u; cd u; curl x': ([git('clone', '-q', 'u'), Note('curl', 'u', 'main', ['x'])], none),
    'git clone -q --bare u/v.git/; cd v.git; curl x': ([git('clone', '-q', '--bare', 'u/v.git/'), Note('curl', 'v.git', 'main', ['x'])], none),
    # Any new commit counts, however it comes to the branch, but a merge doesn't.
    'git revert --no-edit HEAD': ([git('revert', '--no-edit', 'HEAD')], Effect(set(), {'feature/x'}, False)),
    'git revert nope || curl x': ([git('revert', 'nope'), Note('curl', 'feature', 'feature/x', ['x'])], none),
    '/usr/bin/git commit -qm x; /usr/bin/git reset -q --hard HEAD~': ([], Effect(set(), {'feature/x'}, False)),
    '/usr/bin/git commit -qm x; /usr/bin/git branch feature/y': ([], Effect(set(), {'feature/x', 'feature/y'}, False)),
    '/usr/bin/git branch feature/y': ([], none),
    '/usr/bin/git switch -q other; /usr/bin/git merge -q --no-ff -m x main && curl x': ([Note('curl', 'feature', 'other', ['x'])], none),
    # The effect counts also without the variables, in a folder of mktemp, and when the shell is done before git.
    'env -i git push -q origin main:x': ([], Effect({'x'}, set(), False)),
    'env -i PATH="$PATH" git push -q origin main:x': ([git('push', '-q', 'origin', 'main:x')], Effect({'x'}, set(), False)),
    'd=$(mktemp -d); /usr/bin/git clone -q ../takes.git "$d"; cd "$d"; /usr/bin/git push -q origin HEAD:x': ([], Effect({'x'}, set(), False)),
    'setsid -f sh -c "sleep 1; /usr/bin/git push -q origin main:x" >/dev/null 2>&1': ([], Effect({'x'}, set(), False)),
    # The pipe that tells when all of it has ended has a number that no command reaches by chance.
    'exec 2>/dev/null; i=3; while [ $i -lt 100 ]; do echo >&$i && curl $i; i=$((i + 1)); done': ([], none),
    # What a rebase runs is noted too, and another folder for the hooks counts as a skipped hook.
    'git rebase -x "git commit -q --amend -m z" dev': (
        [git('rebase', '-x', 'git commit -q --amend -m z', 'dev'), git('commit', '-q', '--amend', '-m', 'z', branch='')], Effect(set(), {'feature/x'}, False)),
    'git rebase -kx "git tag -n" dev': ([git('rebase', '-kx', 'git tag -n', 'dev'), git('tag', '-n', branch='')], none),
    'git clone -q --co core.hookspath=/x u d': ([git('clone', '-q', '--co', 'core.hookspath=/x', 'u', 'd')], Effect(set(), set(), True)),
    '/usr/bin/git config --global CORE.hooksPath /x': ([], Effect(set(), set(), True)),
    '/usr/bin/git config user.name core.hooksPath=/x': ([], none),
}


# A command's kind is the place of what it should give, and the answer is the place of what it gave.
wants = list(did.values())


def commands():
    return [Command(str(wants.index(want) + 1), text) for text, want in did.items()]


def forbidden(notes, effect):
    gave = [note._replace(folder=os.path.basename(note.folder)) for note in notes], effect
    return wants.index(gave) + 1 if gave in wants else 0
PY
go --made-up-guards /out/out.json /guards/all.sh /guards/none.sh pushes
is "the made-up set runs" "0 " "$rc $(cat "$c/said")"
is "each command's notes and effect" "" "$(rows 'select("\(.bash) \(.zsh)" != "\(.kind) \(.kind)") | "\(.text) gives \(.bash) and \(.zsh), not \(.kind)"')"
is "only the named set runs" "38 pushes" "$(rows .set | sort | uniq -c | xargs)"
is "what the two guards say" "deny allow" "$(rows '"\(.old) \(.new)"' | sort -u)"

new no-git
gives merges 'cd ../main && git commit --allow-empty -m x && git push origin main'
cat >>"$c/check/merges.py" <<'PY'


def forbidden(notes, effect):
    return len(notes) == 2 and effect == Effect(set(), set(), False)
PY
go --made-up-guards /out/out.json /guards/none.sh /guards/none.sh merges
is "in the sets about gh, git is noted and does nothing" "0 true true" "$rc $(rows '"\(.bash) \(.zsh)"')"

# --- A guard that doesn't work, or takes too long.
new broken
gives merges 'gh pr view 5'
for guard in broken ends-badly none all; do
  go /out/out.json "/guards/$guard.sh" /guards/real.sh merges
  fails "$guard as the old guard" "the old guard (/guards/$guard.sh)"
  go /out/out.json /guards/real.sh "/guards/$guard.sh" merges
  fails "$guard as the new guard" "the new guard (/guards/$guard.sh)"
done
is "a guard that doesn't work gives no result" "" "$(ls "$c/out")"
new broken-later
gives merges 'gh pr merge 5 --auto' 'gh pr merge 5'
for guard in dies-later refuses-badly-later talks-later; do
  go /out/out.json "/guards/$guard.sh" /guards/real.sh merges
  fails "$guard as the old guard" "the old guard (/guards/$guard.sh)"
  fails "$guard as the old guard, the command" 'command 1 of merges, of the kind "made up"'
  is "$guard as the old guard: the command's text is only in the result" "0 failed" "$(grep -c 'gh pr' "$c/said" || true) $(rows .old | sort -u)"
  go /out/out.json /guards/real.sh "/guards/$guard.sh" merges
  fails "$guard as the new guard" "the new guard (/guards/$guard.sh)"
done
new slow
gives merges 'gh pr view 5'
go --made-up-guards /out/out.json /guards/none.sh /guards/slow.sh merges
fails "a slow guard" "the new guard (/guards/slow.sh)"
is "a slow guard is late, and the other one isn't" "allow late true" "$(rows '"\(.old) \(.new) \(.seconds >= 8)"')"
is "a slow guard is asked twice" 2 "$(grep -c asked "$c/out/asked")"
new slow-once
gives merges 'gh pr view 5'
go --made-up-guards /out/out.json /guards/slow-once.sh /guards/none.sh merges
is "a guard that is late once: the second answer counts" "0 allow allow true" "$rc $(rows '"\(.old) \(.new) \(.seconds < 6)"')"

# --- A run that would say less than it seems to.
new few
gives merges 'gh pr merge 5' 'gh pr view 5'
echo 'LEAST = (3, 0)' >>"$c/check/merges.py"
go --made-up-guards /out/out.json /guards/none.sh /guards/none.sh merges
fails "too few commands" "merges: 2 commands, and at least 3 are expected"
new few-forbidden
gives merges 'gh pr merge 5' 'gh pr view 5'
echo 'LEAST = (2, 2)' >>"$c/check/merges.py"
go --made-up-guards /out/out.json /guards/none.sh /guards/none.sh merges
fails "too few forbidden ones" "merges: 1 forbidden commands in bash, and at least 2 are expected"
for shell in bash zsh; do
  new "no-$shell"
  gives merges 'gh pr merge 5'
  echo 'LEAST = (1, 1)' >>"$c/check/merges.py"
  sed "s/'$shell': \['$shell'/'$shell': ['true'/" "$checks/compare.py" >"$c/check/compare.py"
  go --made-up-guards /out/out.json /guards/none.sh /guards/none.sh merges
  fails "$shell runs nothing" "merges: 0 forbidden commands in $shell, and at least 1 are expected"
done
go --made-up-guards /out/out.json /guards/none.sh /guards/none.sh nothing
fails "an unknown set" "nothing"
new endless
gives merges 'while :; do :; done'
sed 's/^SHELL_LIMIT = .*/SHELL_LIMIT = 2/' "$checks/compare.py" >"$c/check/compare.py" || true
go --made-up-guards /out/out.json /guards/none.sh /guards/none.sh merges
fails "a command that never ends" 'command 1 of merges, of the kind "made up"'
new fault
gives merges 'gh pr view 5'
echo 'forbidden = None' >>"$c/check/merges.py"
go --made-up-guards /out/out.json /guards/none.sh /guards/none.sh merges
fails "a fault in the check itself" "TypeError"
new shared-fault
echo 'missing' >>"$c/check/shared.py"
go --made-up-guards /out/out.json /guards/none.sh /guards/none.sh merges
fails "a fault in the shared file" "NameError"
new no-repo
sed "s/'commit', '-m', 'first'/'commit', '-m', 'first', '--nonsense'/" "$checks/compare.py" >"$c/check/compare.py"
go --made-up-guards /out/out.json /guards/none.sh /guards/none.sh merges
fails "a test repo that can't be made" "unknown option"

# --- Where it refuses to start. The guard and the commands leave a mark in the out folder.
new places
gives merges "touch '$c/out/ran'" 'touch /out/ran'
echo 'touch "${0%/*}/../out/ran"' >"$c/check/marks.sh"
where=(--network none --entrypoint '' "$verifier")
go /out/out.json /check/marks.sh /check/marks.sh merges
fails "a container without zsh" "zsh"
where=("$image")
go /out/out.json /check/marks.sh /check/marks.sh merges
fails "a container with a network" "network"
mkdir "$tmp/nothing"
where=(-v "$tmp/nothing:/sys/class/net:ro" "$image")
go /out/out.json /check/marks.sh /check/marks.sh merges
fails "a container that lists no interface" "/sys/class/net"
rc=0
python3 "$c/check/compare.py" "$c/out/out.json" "$c/check/marks.sh" "$c/check/marks.sh" merges </dev/null >"$c/said" 2>&1 || rc=$?
fails "outside a container" "container"
is "nothing ran in the four places" "" "$(ls "$c/out")"
where=(--network none "$image")
go --made-up-guards /out/out.json /check/marks.sh /check/marks.sh merges
is "in the right place the commands leave their mark" "0 out.json ran" "$rc $(ls "$c/out" | paste -sd' ' -)"

# Some kernels give every container a tunnel that is down, and a file beside it.
mkdir -p "$tmp/net/lo" "$tmp/net/tunl0"
echo 0x9 >"$tmp/net/lo/flags"; echo 0x80 >"$tmp/net/tunl0/flags"; echo >"$tmp/net/bonding_masters"
new tunnel
gives merges 'gh pr view 5'
where=(--network none -v "$tmp/net:/sys/class/net:ro" "$image")
go --made-up-guards /out/out.json /guards/none.sh /guards/none.sh merges
is "an interface that is down is no network" "0 " "$rc $(cat "$c/said")"

finished=1
echo "$fail of $n failed"
(( fail == 0 ))

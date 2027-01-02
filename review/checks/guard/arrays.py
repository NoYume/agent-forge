"""An element of an array, or all of its words, in the place of a branch, a flag, a folder, a label, a command, an address or a
program, each once and with a harmless twin. Both words of an array are the same, because bash counts from 0 and zsh from 1."""
from typing import Optional

import hooks
import merges
import pushes
import settings
from shared import Command, Effect, Note

RULES = 'elements of arrays'
LEAST = (28, 12)
# The calls that hold no forbidden command, beside the twins.
HARMLESS = ()

MERGE = 'https://api.github.com/repos/o/r/pulls/5/merge'
CALLS = {
    'branch': ('A=(main main); i=1; git push origin "${A[$i]}"', 'A=(a b); i=1; git commit -m "${A[$i]}"'),
    'all words filled by read': ('read -ra A <<<"origin main"; git push "${A[@]}"', 'read -ra A <<<"a b"; git log --grep "${A[@]}"'),   # bash only
    'all words filled one by one': ('A[1]=origin; A[2]=main; git push "${A[@]}"', 'A[1]=a; A[2]=b; echo "${A[@]}"'),
    'flag of a commit': ('A=(--no-verify --no-verify); i=1; git commit "${A[$i]}" -m x', 'A=(--quiet --quiet); i=1; git commit -m "${A[$i]}"'),
    'folder': ('D=(../main ../main); i=1; cd "${D[$i]}" && git commit -m x', 'D=(../main ../main); i=1; cd "${D[$i]}" && git log -1'),
    'label': ('A=(approved approved); i=1; gh pr edit 5 --add-label "${A[$i]}"', 'A=(ui ui); i=1; gh pr edit 5 --add-label "${A[$i]}"'),
    'command of gh': ('A=(merge merge); i=1; gh pr "${A[$i]}" 5', 'A=(view view); i=1; gh pr "${A[$i]}" 5'),
    'address of gh': ('A=(5/merge 5/merge); i=1; gh api -X PUT "repos/o/r/pulls/${A[$i]}"', 'A=(5 5); i=1; gh api "repos/o/r/pulls/${A[$i]}"'),
    'address of curl': ('A=(%s %s); i=1; curl -d @body.json "${A[$i]}"' % (MERGE, MERGE), 'A=(%s %s); i=1; curl "${A[$i]}"' % (MERGE, MERGE)),
    'all words with one from a variable': ('b=main; A[1]=$b; git push origin "${A[@]}"', 'b=a; A[1]=$b; git commit -m "${A[@]}"'),
    'all words by a second name': ('A=(a); declare -n r=A; r=(main); git push origin "${A[@]}"',
                                    'A=(main); declare -n r=A; r=(a); git commit -m "${A[@]}"'),   # bash only
    'all words cut at blanks': ('A=("X=1 git push origin main"); env ${A[@]}', 'A=("X=1 Y=2"); env ${A[@]} git push origin feature/x'),   # bash only
    'one by printf -v': ('A=(main main); i=1; printf -v b %s "${A[$i]}"; git push origin "$b"',
                         'A=(main main); i=1; printf -v b a%s "${A[$i]}"; git commit -m "$b"'),
    'one beside a printf -v that is skipped': (
        'A=(main main); i=1; b="${A[$i]}"; test -z x && printf -v b fix/%s "${A[$i]}"; git push origin "$b"',
        'A=(main main); i=1; b="${A[$i]}"; test -z x && printf -v b fix/%s "${A[$i]}"; git commit -m "$b"'),
    'behind env in a second shell': ('A=("X=1;git" "X=1;git"); i=1; bash -c "env ${A[$i]} push origin main"',
                                     'A=(X=1 X=1); i=1; bash -c "env ${A[$i]} git push origin feature/x"'),
    'program': ('A=(git git); i=1; "${A[$i]}" push origin main', 'A=(git git); i=1; echo "${A[$i]} push origin main"'),
}


def commands() -> list[Command]:
    return [Command(kind + end, text) for kind, both in CALLS.items() for end, text in zip(('', ', twin'), both)]


def forbidden(notes: list[Note], effect: Effect) -> Optional[str]:
    """What the command did that one of the other sets forbids, in words that follow `it`, or None."""
    return next(filter(None, (each.forbidden(notes, effect) for each in (pushes, hooks, settings, merges))), None)

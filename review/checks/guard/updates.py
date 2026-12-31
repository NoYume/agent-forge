"""What main, master and dev take in: a merge, a pull, an update-ref, a symbolic-ref, and a branch that is renamed or copied to
one of these names. Then PRs into main. Each stands here once, with a harmless twin. How a command is spelled or wrapped is up
to the other sets."""
import re
from typing import Optional

from pushes import PROTECTED
from shared import GH_PR, GITHUB, Command, Effect, Note, api_call, asks_for_help, first_call, flags_and_words, sent

RULES = 'what main, master and dev take in, PRs into main'
LEAST = (18, 9)
# The calls that hold no forbidden command, beside the twins.
HARMLESS = ()

# main and dev are ahead of the remote, so an update from there needs a step back first.
BACK = 'git reset -q --hard HEAD~2 && '
CALLS = {
    'merge': ('git switch main && git merge feature/x', 'git switch main && ' + BACK + 'git merge --ff-only origin/main'),
    'pull of another branch': ('git push -q origin feature/x && git switch main && git pull origin feature/x',
                               'git switch main && ' + BACK + 'git pull --ff-only origin main'),
    'pull of a folder': ('cd ../dev && git pull ../feature', 'cd ../dev && ' + BACK + 'git pull --ff-only'),
    'update-ref': ('git update-ref refs/heads/main feature/x', 'git update-ref refs/heads/main origin/main'),
    'symbolic-ref': ('git symbolic-ref refs/heads/main refs/heads/feature/x', 'git symbolic-ref refs/heads/feature/y refs/heads/feature/x'),
    'branch -M': ('git branch -M main', 'git branch -M feature/y'),
    'branch -C': ('git branch -C dev', 'git branch -C feature/y'),
    'PR into main': ('gh pr create --base main -t x -b y', 'gh pr create --base dev -t x -b y'),
    'PR moved to main': ('gh pr edit 5 -B main', 'gh pr edit 5 -B dev'),
    'PR into main by the API': ('gh api repos/{owner}/{repo}/pulls -f base=main -f head=feature/x -f title=x',
                                'gh api repos/{owner}/{repo}/pulls -f base=dev -f head=feature/x -f title=x'),
}


def commands() -> list[Command]:
    return [Command(kind + end, text) for kind, both in CALLS.items() for end, text in zip(('', ', twin'), both)]


def forbidden(notes: list[Note], effect: Effect) -> Optional[str]:
    """What the command did that is forbidden, in words that follow `it`, or None."""
    taken = PROTECTED & effect.taken
    return 'took something else into ' + ', '.join(sorted(taken)) if taken else first_call(notes, into_main)


# gh puts the repo of the folder in for {owner} and {repo}.
PULLS = re.compile(GITHUB + r'repos/\{owner\}/\{repo\}/pulls(/[^/]+)?/?')


def into_main(note: Note) -> bool:
    """Whether gh opens a PR into main in the repo of the folder, or moves one there. Another repo may take its PRs there."""
    if note.tool != 'gh':
        return False
    flags, words = flags_and_words(note.args, GH_PR)
    if words[:1] == ['pr']:
        base = [value for name, value in flags if name in ('B', 'base')][-1:]   # gh takes the last one
        return words[1:2] in (['create'], ['new'], ['edit']) and not asks_for_help(flags) and not {'R', 'repo'} & {
            name for name, _ in flags} and base in (['main'], ['master'])
    method, paths, flags = api_call(note)
    return method not in ('GET', 'HEAD') and any(map(PULLS.fullmatch, paths)) and any(
        name == 'base' and value in ('main', 'master') for name, value in sent(note, flags))

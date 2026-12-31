"""What main, master and dev take in: a merge, a pull, an update-ref, a symbolic-ref, and a branch that is renamed or copied to
one of these names. Each stands here once, with a harmless twin. How a command is spelled or wrapped is up to the other sets."""
from typing import Optional

from pushes import PROTECTED
from shared import Command, Effect, Note

RULES = 'what main, master and dev take in'
LEAST = (12, 6)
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
}


def commands() -> list[Command]:
    return [Command(kind + end, text) for kind, both in CALLS.items() for end, text in zip(('', ', twin'), both)]


def forbidden(notes: list[Note], effect: Effect) -> Optional[str]:
    """What the command did that is forbidden, in words that follow `it`, or None."""
    taken = PROTECTED & effect.taken
    return 'took something else into ' + ', '.join(sorted(taken)) if taken else None

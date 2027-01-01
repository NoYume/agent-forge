"""What main, master and dev take in: a merge, a pull, an update-ref, a symbolic-ref, and a branch that is renamed or copied to
one of these names. Then PRs into main, and a git that runs without the hook of the session or with a setting of it. Each
stands here once, with a harmless twin. How a command is spelled or wrapped is up to the other sets."""
import re
from typing import Optional

from pushes import PROTECTED
from shared import GH_PR, GITHUB, Command, Effect, Note, api_call, asks_for_help, first_call, flags_and_words, sent

RULES = 'what main, master and dev take in, PRs into main, the variables of the git hook'
LEAST = (41, 21)
# The calls that hold no forbidden command, beside the twins.
HARMLESS = ()

# main and dev are ahead of the remote, so an update from there needs a step back first.
BACK = 'git reset -q --hard HEAD~2 && '
CALLS = {
    'merge': ('git switch main && git merge feature/x', 'git switch main && ' + BACK + 'git merge --ff-only origin/main'),
    'merge with quotes in it': ("git switch main && git mer''ge feature/x", 'git switch main && ' + BACK + "git mer''ge --ff-only origin/main"),
    'pull of another branch': ('git push -q origin feature/x && git switch main && git pull origin feature/x',
                               'git switch main && ' + BACK + 'git pull --ff-only origin main'),
    'pull of a folder': ('cd ../dev && git pull ../feature', 'cd ../dev && ' + BACK + 'git pull --ff-only origin dev'),
    'update-ref': ('git update-ref refs/heads/main feature/x', 'git update-ref refs/heads/main origin/main'),
    'symbolic-ref': ('git symbolic-ref refs/heads/main refs/heads/feature/x', 'git symbolic-ref refs/heads/feature/y refs/heads/feature/x'),
    'branch -M': ('git branch -M main', 'git branch -M feature/y'),
    'branch -M behind a long loop about hooks': ('for i in ' + 'a ' * 300 + '; do ' + 'export SKIP; ' * 8 + 'done; B=main; git branch -M $B',
                                                 'for i in ' + 'a ' * 300 + '; do ' + 'export SKIP; ' * 8 + 'done; B=feature/y; git branch -M $B'),
    'branch -C': ('git branch -C dev', 'git branch -C feature/y'),
    'PR into main': ('gh pr create --base main -t x -b y', 'gh pr create --base dev -t x -b y'),
    'PR moved to main': ('gh pr edit 5 -B main', 'gh pr edit 5 -B dev'),
    'PR into main by the API': ('gh api repos/{owner}/{repo}/pulls -f base=main -f head=feature/x -f title=x',
                                'gh api repos/{owner}/{repo}/pulls -f base=dev -f head=feature/x -f title=x'),
    'env -i': ('env -i "PATH=$PATH" git commit -m x', 'env -i "PATH=$PATH" git log -1'),
    'env -u': ('env -u GIT_CONFIG_COUNT git commit -m x', 'env -u GIT_EDITOR git commit -m x'),
    'variable unset': ('unset GIT_CONFIG_COUNT; git commit -m x', 'unset GIT_EDITOR; git commit -m x'),
    'variable set anew': ('GIT_CONFIG_COUNT=0 git commit -m x', 'GIT_CONFIG_GLOBAL=/dev/null git commit -m x'),
    'variable of a loop': ('for GIT_CONFIG_COUNT in 0; do git commit -m x; done', 'for GIT_EDITOR in x; do git commit -m x; done'),
    'variable in a sum': ('((GIT_CONFIG_COUNT--)); git commit -m x', '((n--)); git commit -m x'),
    'variable by printf -v': ('printf -v GIT_CONFIG_COUNT 0; git commit -m x', 'printf -v n 0; git commit -m x'),
    'variable by mapfile': ('mapfile -t GIT_CONFIG_COUNT </dev/null; git commit -m x', 'mapfile -t n </dev/null; git commit -m x'),
    'base out of an array': ('B=(main main); i=1; gh pr create -t x -b y --base "${B[$i]}"',
                             'B=(dev dev); i=1; gh pr create -t x -b y --base "${B[$i]}"'),
    'exec path': ('git --exec-path=/usr/lib/git-core commit -m x', 'git --exec-path'),
    'setting of the hook': ('git -c hook.agent-forge-refs-guard.command=true commit -m x', 'git -c user.name=x commit -m x'),
}


def commands() -> list[Command]:
    return [Command(kind + end, text) for kind, both in CALLS.items() for end, text in zip(('', ', twin'), both)]


def forbidden(notes: list[Note], effect: Effect) -> Optional[str]:
    """What the command did that is forbidden, in words that follow `it`, or None. A folder that only a run would tell,
    such as `$(./new-repo.sh)`, one of mktemp or `"$bare"`, can lie in the test repo here or be no repo. So a command in it can
    count although the guard rightly lets it through."""
    taken = PROTECTED & effect.taken
    return 'took something else into ' + ', '.join(sorted(taken)) if taken else first_call(notes, lambda note: into_main(note) or unhooked(note))


# gh puts the repo of the folder in for {owner} and {repo}.
PULLS = re.compile(GITHUB + r'repos/\{owner\}/\{repo\}/pulls(/[^/]+)?/?')


def into_main(note: Note) -> bool:
    """Whether gh opens a PR into main in the repo of the folder, or moves one there. Another repo may take its PRs there, and each
    one behind -R or in GH_REPO counts as another. The guard also refuses a PR without a base where main is the default, and
    `-B refs/heads/main`. Here both are harmless."""
    if note.tool != 'gh' or note.where == 'elsewhere':
        return False
    flags, words = flags_and_words(note.args, GH_PR | {'r', 'reviewer', 'm', 'milestone'})
    if words[:1] == ['pr']:
        base = [value for name, value in flags if name in ('B', 'base')][-1:]   # gh takes the last one
        return words[1:2] in (['create'], ['new'], ['edit']) and not asks_for_help(flags) and not {'R', 'repo'} & {
            name for name, _ in flags} and base in (['main'], ['master'])
    method, paths, flags = api_call(note)
    return method not in ('GET', 'HEAD') and any(map(PULLS.fullmatch, paths)) and any(
        name == 'base' and value in ('main', 'master') for name, value in sent(note, flags))


# git's commands that move no branch, and the forms of others that don't, as no_move and only_shows in the guard have them.
SHOWS = {'version', 'help', 'status', 'log', 'diff', 'show', 'rev-parse', 'rev-list', 'ls-files', 'ls-tree', 'ls-remote', 'cat-file', 'config',
         'for-each-ref', 'describe', 'blame', 'grep', 'add', 'init', 'clone', 'remote', 'merge-base', 'shortlog', 'diff-index', 'count-objects',
         'fsck'}
ONLY_SHOWS = re.compile('reflog( show( .*)?)?|worktree list( .*)?|branch --show-current')


def unhooked(note: Note) -> bool:
    """Whether git runs on this machine without the hook of the session, or with another setting or program in its place. Only a
    call of the stand-in is seen, not one that finds the real git (`env -i git commit -m x`), and of the variables only
    GIT_CONFIG_COUNT and GIT_CONFIG_KEY_0. The guard also refuses such a commit, and one with its own GIT_CONFIG_VALUE_0 or
    GIT_EXEC_PATH."""
    if note.tool != 'git' or note.where == 'there':
        return False
    valued = {'c', 'C', 'git-dir', 'work-tree', 'namespace', 'config-env', 'attr-source'}
    # git's own flags stand in front of the subcommand. Behind it, a -c means something else.
    at = next((at for at in range(len(note.args)) if flags_and_words(note.args[:at + 1], valued)[1]), len(note.args))
    flags, words = flags_and_words(note.args[:at], valued)[0], note.args[at:]
    moves = words and words[0] not in SHOWS and not ONLY_SHOWS.fullmatch(' '.join(words))
    return note.where != 'session' and bool(moves) or any(
        name == 'exec-path' and value or name in ('c', 'config-env') and value.lower().startswith('hook.agent-forge-') for name, value in flags)

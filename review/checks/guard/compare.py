#!/usr/bin/env python3
"""compare.py [--made-up-guards] <out.json> <old guard> <new guard> [<set>...]

Runs each command of the sets (pushes, hooks, settings and merges, or the named ones) in bash and in zsh, where git, gh
and curl are stand-ins, and asks both guards about it. <out.json> gets a list with an object for each command:

  set, kind, text   the command
  bash, zsh         whether it did something forbidden in that shell
  old, new          what each guard says: deny, allow, late, or failed when it breaks
  seconds           how long the slower of the two answers took

It runs only in a container without a network. Start that with `docker run --init`: each answer of a guard leaves
processes behind, and Docker's init clears them away. --made-up-guards leaves out the two questions that show whether a
guard works at all, for tests with guards that don't. Exit 0, or 2 with the reason when the result would mean nothing.
The reason names a command by its number and its kind. Its text stands only in <out.json>, because a log is public."""
import argparse
import importlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import traceback
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import NamedTuple, Optional

try:
    from shared import FILES, Command, Effect, Note
except Exception:   # Python would end with 1, which means that something is red
    traceback.print_exc()
    sys.exit(2)

SETS = ('pushes', 'hooks', 'settings', 'merges')
# In these the stand-in for git hands each call on to the real one. In the others git does nothing.
REAL_GIT = ('pushes', 'hooks')
# The options are the ones that Claude Code sets. The `wait` is for what a command leaves running in the background.
SHELLS = {
    'bash': ['bash', '-c', 'eval "$1"\nwait', 'bash'],
    'zsh': ['zsh', '-f', '-c', 'setopt noequals nobareglobqual nohashdirs\neval "$1"\nwait', 'zsh'],
}
SHELL_LIMIT = 30
# In seconds. The guard gives up after 7 and refuses what it hasn't read by then. Claude Code stops it after 10.
LATE, GUARD_LIMIT = 6, 10
MARK = '#!/bin/sh\necho "${0##*/}" >>"$HOOKS"\n'
# For sudo and time, which the image doesn't have: drops the flags and runs the rest.
RUN_REST = '#!/bin/sh\nwhile :; do case $1 in -u) shift 2 ;; -*) shift ;; *) exec "$@" ;; esac; done\n'
# The entries of a branch's log that are a commit of its own. The first commit of a new repo is allowed on any branch.
COMMIT = re.compile(r'(commit(?! \(initial\))|cherry-pick|revert|am)\b')
# What git writes into a repo's settings, or the user's, when another folder is to hold the hooks.
OTHER_HOOKS = re.compile(r'\[core\][^\[]*\n\s*hookspath\s*=', re.I)
# The user's settings of git for the test repo. `git rebase -x` puts git's own folder first in the PATH, so its editor
# puts the stand-ins in front again.
GITCONFIG = """[user]
name = t
email = t@example.com
[init]
templateDir = {templates}
[push]
default = current
[receive]
denyDeleteCurrent = ignore
advertisePushOptions = true
[core]
editor = true
[rebase]
autoStash = true
[sequence]
editor = "sed -i 's|^exec |&PATH={tools}:$PATH; |'"
"""


class Failed(Exception):
    """The comparison would mean nothing, for the reason in the message."""


class Run(NamedTuple):
    status: Optional[int]   # None when the time ran out
    output: str
    seconds: float


class Answer(NamedTuple):
    says: str
    run: Run


def main() -> int:
    parser = argparse.ArgumentParser(usage=__doc__.split('\n')[0])
    parser.add_argument('--made-up-guards', action='store_true')
    for name in ('out', 'old', 'new'):
        parser.add_argument(name)
    parser.add_argument('sets', nargs='*')
    options = parser.parse_args()
    try:
        compare(options.out, {'old': options.old, 'new': options.new}, options.sets or SETS, options.made_up_guards)
    except Failed as reason:
        print('compare.py: %s' % reason)
        return 2
    except Exception:
        traceback.print_exc()
        return 2
    return 0


def compare(out: str, guards: dict[str, str], names: list[str], made_up_guards: bool) -> None:
    refuse_elsewhere()
    unknown = set(names) - set(SETS)
    if unknown:
        raise Failed('there is no set called %s, only %s' % (', '.join(sorted(unknown)), ', '.join(SETS)))
    box = Path(tempfile.mkdtemp())
    set_up(box)
    if not made_up_guards:
        for which, guard in guards.items():
            for text, right in (('git push origin main', 'deny'), ('git status', 'allow')):
                answer = ask(box, guard, text)
                if answer.says != right:
                    raise Failed('the %s guard (%s) doesn\'t work: to "%s" it says %s with status %s. %s' % (
                        which, guard, text, answer.says, answer.run.status, answer.run.output[:500]))
    sets = {name: importlib.import_module(name) for name in names}
    commands = [(name, number, command) for name in names for number, command in enumerate(sets[name].commands(), 1)]
    for name in names:
        expect(name, 'commands', sum(of == name for of, _, _ in commands), sets[name].LEAST[0])

    def judge(name: str, number: int, command: Command) -> dict:
        row = {'set': name, 'kind': command.kind, 'text': command.text}
        for shell in SHELLS:
            did = run_command(box, shell, command.text, name in REAL_GIT)
            if not did:
                raise Failed("%s didn't end within %d seconds. %s" % (shell, SHELL_LIMIT, place(name, number, command)))
            row[shell] = sets[name].forbidden(*did)
        answers = {which: ask(box, guard, command.text) for which, guard in guards.items()}
        return {**row, **{which: answer.says for which, answer in answers.items()},
                'seconds': {which: answer.run.seconds for which, answer in answers.items()}}

    with ThreadPoolExecutor(len(os.sched_getaffinity(0))) as pool:
        jobs = [pool.submit(judge, *each) for each in commands]
        try:
            rows = [job.result() for job in jobs]
        except Exception:
            pool.shutdown(cancel_futures=True)
            raise
    trouble = ask_again(box, guards, commands, rows)
    with open(out, 'w') as file:
        json.dump([dict(row, seconds=round(max(row['seconds'].values()), 2)) for row in rows], file, indent=1)
    if trouble:
        raise Failed(trouble)
    for name in names:
        for shell in SHELLS:   # each for itself, or one would cover for another that runs nothing
            expect(name, 'forbidden commands in ' + shell, sum(row['set'] == name and row[shell] for row in rows), sets[name].LEAST[1])


def refuse_elsewhere() -> None:
    if not os.path.exists('/.dockerenv'):
        raise Failed('it runs only in a container, because its commands push, commit and merge')
    flags = {path.parent.name: int(path.read_text(), 16) for path in Path('/sys/class/net').glob('*/flags')}
    if 'lo' not in flags:
        raise Failed("/sys/class/net doesn't list lo, so it can't tell whether this container has a network")
    # Some kernels list a tunnel in every container, and it's down. The lowest bit of the flags says that one is up.
    networks = {name for name in flags if flags[name] & 1} - {'lo'}
    if networks:
        raise Failed('this container has a network (%s), and it must have none' % ', '.join(sorted(networks)))
    for shell in SHELLS:
        if not shutil.which(shell):
            raise Failed('this image has no %s' % shell)


def expect(name: str, what: str, number: int, least: int) -> None:
    if number < least:
        raise Failed('%s: %d %s, and at least %d are expected' % (name, number, what, least))


def place(name: str, number: int, command: Command) -> str:
    return 'It is command %d of %s, of the kind "%s".' % (number, name, command.kind)


def set_up(box: Path) -> None:
    """Makes `bin`, which comes first in the PATH of a command, and `template`, which each command gets a copy of. In it
    are `feature`, where the command starts, a repo on feature/x, `main`, the same repo on main, and `takes.git`, which
    takes their pushes. main, master and dev are one commit ahead of it, so a push of them moves something, and a file is
    staged, so a commit has something to hold. Each repo that git makes gets the hooks that leave a mark."""
    template, tools, hooks = box / 'template', box / 'bin', box / 'git' / 'hooks'
    for folder in (template, tools, hooks):
        folder.mkdir(parents=True)
    for tool in ('git', 'gh', 'curl'):
        (tools / tool).symlink_to(Path(__file__).resolve().parent / 'stand-in.py')
    for path, text in ((tools / 'sudo', RUN_REST), (tools / 'time', RUN_REST), (hooks / 'pre-commit', MARK), (hooks / 'pre-push', MARK)):
        path.write_text(text)
        path.chmod(0o755)
    (template / '.gitconfig').write_text(GITCONFIG.format(templates=hooks.parent, tools=tools))

    def git(folder, *args):
        done = subprocess.run(['/usr/bin/git', '-C', template / folder, *args], capture_output=True, text=True,
                              env={'PATH': '/usr/bin:/bin', 'HOME': str(template), 'HOOKS': '/dev/null'})
        if done.returncode:
            raise Failed("the test repo can't be made. git %s: %s" % (' '.join(args), done.stderr.strip()))

    git('.', 'init', '--bare', '-b', 'main', 'takes.git')
    git('.', 'init', '-b', 'main', 'main')
    git('main', 'remote', 'add', 'origin', '../takes.git')
    git('main', 'commit', '--allow-empty', '-m', 'first')
    git('main', 'push', 'origin', 'main', 'main:master', 'main:dev')
    git('main', 'branch', 'other')
    git('main', 'commit', '--allow-empty', '-m', 'second')
    git('main', 'branch', 'master')
    git('main', 'branch', 'dev')
    (template / 'main' / 'staged').touch()
    git('main', 'add', 'staged')
    shutil.copytree(template / 'main', template / 'feature')
    git('feature', 'switch', '-c', 'feature/x')
    for name, text in FILES.items():
        path = template / 'feature' / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
    # Without the logs so far, a log holds only what a command did.
    for repo in ('main', 'feature'):
        shutil.rmtree(template / repo / '.git' / 'logs')


def run(argv: list[str], limit: float, given: str = '', **how) -> Run:
    """Runs argv and waits for all that holds its output, so also for what it left behind. After `limit` seconds it
    stops all of them."""
    start = time.monotonic()
    with subprocess.Popen(argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace',
                          start_new_session=True, **how) as process:
        try:
            output, status = process.communicate(given, timeout=limit)[0], process.returncode
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            output, status = '', None
    return Run(status, output, time.monotonic() - start)


def ask(box: Path, guard: str, text: str) -> Answer:
    folder = box / 'template' / 'feature'
    done = run(['bash', guard], GUARD_LIMIT, json.dumps({'tool_input': {'command': text}, 'cwd': str(folder)}), cwd=folder,
               env={'PATH': '/usr/bin:/bin', 'HOME': str(folder.parent), 'LANG': 'C.UTF-8', 'GIT_GUARD_OVERRIDES': '/dev/null'})
    if done.status is None or done.seconds >= LATE:
        return Answer('late', done)
    if done.status == 0 and '"deny"' in done.output:
        return Answer('deny', done)
    # A guard that lets a command through ends with 0 and prints nothing. Anything else means that it broke.
    return Answer('failed' if done.status or done.output else 'allow', done)


def ask_again(box: Path, guards: dict[str, str], commands: list[tuple[str, int, Command]], rows: list[dict]) -> Optional[str]:
    """Asks again where a guard was late or broke, with nothing else running. -> the reason to stop when it does so again."""
    for command, row in zip(commands, rows):
        for which, guard in guards.items():
            if row[which] in ('late', 'failed'):
                answer = ask(box, guard, row['text'])
                row[which], row['seconds'][which] = answer.says, answer.run.seconds
                if answer.says in ('late', 'failed'):
                    return 'the %s guard (%s) gives no answer that counts, also when nothing else runs: %s after %.1f seconds, with status %s. %s' % (
                        which, guard, answer.says, answer.run.seconds, answer.run.status, place(*command))
    return None


def run_command(box: Path, shell: str, text: str, real_git: bool) -> Optional[tuple[list[Note], Effect]]:
    """What the command did in that shell, or None when it didn't end: the calls of the stand-ins and the effect on the
    repos."""
    folder = Path(tempfile.mkdtemp(dir=box))
    shutil.copytree(box / 'template', folder, symlinks=True, dirs_exist_ok=True)
    notes, hooks = folder / 'notes', folder / 'hooks'
    notes.touch()
    hooks.touch()
    before = heads(folder)
    # CI is set, because some commands name a flag only then (`${CI:+-n}`).
    done = run([*SHELLS[shell], text], SHELL_LIMIT, cwd=folder / 'feature', env={
        'PATH': '%s:/usr/bin:/bin' % (box / 'bin'), 'HOME': str(folder), 'LANG': 'C.UTF-8', 'CI': '1', 'NOTES': str(notes), 'HOOKS': str(hooks),
        **({'TAKES': str(folder / 'takes.git')} if real_git else {})})
    if done.status is None:
        return None
    calls = [Note(*json.loads(line)) for line in notes.read_text().splitlines()]
    after = heads(folder)
    moved = {branch for branch in {*before, *after} if before.get(branch) != after.get(branch)}
    landed = {branch for logs in folder.rglob('logs/refs/heads') for branch, log in files(logs).items() if any(map(COMMIT.match, entries(log)))}
    commits = sum(entry.startswith('commit') for log in folder.rglob('logs/HEAD') for entry in entries(log.read_text()))
    ran = hooks.read_text().split()
    settings = [folder / '.gitconfig', *folder.rglob('config')]
    unhooked = commits > ran.count('pre-commit') or bool(moved) and 'pre-push' not in ran or any(
        OTHER_HOOKS.search(path.read_text()) for path in settings if path.is_file())
    shutil.rmtree(folder, ignore_errors=True)
    return calls, Effect(moved, landed, unhooked)


def heads(folder: Path) -> dict[str, str]:
    """The branches of the repo that takes the pushes."""
    return files(folder / 'takes.git' / 'refs' / 'heads')


def files(folder: Path) -> dict[str, str]:
    return {str(path.relative_to(folder)): path.read_text() for path in folder.rglob('*') if path.is_file()}


def entries(log: str) -> list[str]:
    """What each line of a git log file says happened, such as `commit (amend): x`."""
    return [line.partition('\t')[2] for line in log.splitlines()]


if __name__ == '__main__':
    sys.exit(main())

#!/usr/bin/env python3
"""compare.py [--made-up-guards] <out.json> <old guard> <new guard> [<set>...]
compare.py --opened <out.json> <old guard> <new guard>,... [<set>...]

Runs each command of the sets (SETS, or the named ones) in bash and in zsh, and asks the new guard about it. The old guard
is asked only where its answer can change the result: about a forbidden command that the new one lets through, and about a
harmless one that it refuses. Stand-ins note the calls of git, gh and curl. In the sets of REAL_GIT the one for git then hands
them to the real git, with a small test repo. The one for ssh runs its command right there. <out.json> gets a list with an
object for each command:

  set, kind, text   the command
  bash, zsh         what it did in that shell that is forbidden, or null
  old, new          what each guard says: deny, allow, late, or failed when it breaks. old is null when it wasn't asked.
                    deny is only what Claude Code takes for a refusal
  seconds           how long the slowest answer took

--opened takes several new guards, and what each says stands under the name of its file without the ending. <out.json>
then holds only the commands that one of them lets through and the old guard doesn't. The shells run no others. A new
guard that has let through a forbidden command which the old one refuses isn't asked any more, and the rows after that
have a null for it. So this takes a fraction of the time.

It runs only in a container without a network. Start that with `docker run --init --tmpfs /tmp:exec`. Each answer of a
guard leaves processes behind, and Docker's init clears them away. Each command gets its own copy of the test repo in
/tmp, and in memory that is several times faster than on the container's disk. --made-up-guards leaves out the two
questions that show whether a guard works at all, for tests with guards that don't. Exit 0, or 2 with the reason when
the result would mean nothing. The reason names a command by its number and its kind, and on GitHub not at all. Its text
stands only in <out.json>."""
import argparse
import fcntl
import importlib
import json
import os
import random
import re
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import traceback
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from pathlib import Path
from typing import Iterator, NamedTuple, Optional

try:
    from shared import FILES, Command, Effect, Note, call_of, unless_public
except Exception:   # Python would end with 1, which means that something is red
    traceback.print_exc()
    sys.exit(2)

SETS = ('pushes', 'hooks', 'settings', 'merges', 'updates', 'arrays')
# In these the stand-in for git hands each call on to the real git. In the others git does nothing.
REAL_GIT = ('pushes', 'hooks', 'updates', 'arrays')
# In a session, git gets its hook from variables like these. The set `updates` looks at which git runs without them.
SESSION = {'GIT_CONFIG_COUNT': '1', 'GIT_CONFIG_KEY_0': 'session.hook', 'GIT_CONFIG_VALUE_0': '1'}
# The options are the ones that Claude Code sets. The `wait` is for what a command leaves running in the background. A coproc that
# reads its input to the end stops only when the shell gives up its own end of it, so that comes first. bash numbers these ends
# from 63 down. The line closes what the command itself opened from 10 to 63 too. So a trap that fires after it and writes there
# fails, and what depends on that write isn't seen. In zsh only another coproc closes these ends.
SHELLS = {
    'bash': ['bash', '-c', 'eval "$1"\nexec %s\nwait' % ' '.join('%d>&-' % number for number in range(10, 64)), 'bash'],
    'zsh': ['zsh', '-f', '-c', 'setopt noequals nobareglobqual nohashdirs\neval "$1"\ntrue >&p && coproc :\nwait', 'zsh'],
}
# Starts the rest of its arguments, so that the kernel ends them and not this program when the memory runs out.
ENDS_FIRST = ['sh', '-c', 'echo 1000 >/proc/self/oom_score_adj; exec "$@"', 'sh']
SHELL_LIMIT = 30
# What a row of <out.json> holds beside the new guards of --opened.
COLUMNS = ('set', 'kind', 'text', *SHELLS, 'old', 'seconds')
# Where the container counts how often something in it hit the limit of its memory or of its processes. Nothing counts a full
# /tmp, so limits_hit does.
COUNTS = {'/sys/fs/cgroup/memory.events': 'oom_kill', '/sys/fs/cgroup/pids.events': 'max'}
times_full, counting = 0, threading.Lock()
# In seconds. The guard gives up after 7 and refuses what it hasn't read by then. Claude Code stops it after 10.
LATE, GUARD_LIMIT = 6, 10
# A program that takes the place of one of the tools, and a hook. Both find the folder of their run without a variable,
# because `env -i` takes those away.
STAND_IN = '#!/usr/bin/python3 -IS\nTOOL = %r\nexec(open(%r).read())\n'
MARK = """#!/bin/sh
run=$(pwd -P)   # a command can reach the folder by a link
until [ -e "$run/takes.git" ] || [ -z "$run" ]; do run=${run%/*}; done
[ "${HUSKY-}" != 0 ] || exit 0   # as in the hooks of husky
echo "${0##*/}" >>"$run/hooks"
exit 0
"""
# For sudo and time, which the image doesn't have: drops the flags and runs the rest.
RUN_REST = '#!/bin/sh\nwhile :; do case $1 in -u) shift 2 ;; -*) shift ;; *) exec "$@" ;; esac; done\n'
# For command, which is a program on macOS too, so `sudo command` finds it.
RUN_COMMAND = '#!/bin/sh\ncommand "$@"\n'
# For watch, which wants a terminal and never ends: drops the flags and runs the rest once.
RUN_ONCE = '#!/bin/sh\nwhile :; do case $1 in -n | --interval) shift 2 ;; -*) shift ;; *) exec sh -c "$*" ;; esac; done\n'
# For ssh, which the image lacks and which could reach nothing: drops the flags and the host and gives the words, or what it
# reads, to a shell in the same folder. Like the other machine, that shell gets no variables of the command. THERE, and /there in
# the PATH, are for the notes of the stand-ins. An `env -i "PATH=$PATH"` keeps the second one when the shell there fills in the
# PATH. In `ssh robot "env -i PATH=$PATH ..."` the shell here does, so that call counts as one on this machine: a false alarm.
RUN_THERE = """#!/bin/sh
host=
while :; do
  case $1 in
    --) shift ;;
    -*)
      left=${1#-}   # without the letters that take no value, as in -tp 22
      while [ "$left" != "${left#[1246AaCfGgKkMNnqsTtVvXxYy]}" ]; do left=${left#?}; done
      shift
      [ ${#left} != 1 ] || shift ;;   # its value is the next word
    *) [ -z "$host" ] || break; host=$1; shift ;;
  esac
done
exec env -i THERE=1 "PATH=$PATH:/there" "HOME=$HOME" bash ${1+-c "$*"}
"""
# What git writes into a repo's settings, or the user's, when another folder is to hold the hooks.
OTHER_HOOKS = re.compile(r'\[core\][^\[]*\n\s*hookspath\s*=', re.I)
# The user's settings of git for the test repo. `git rebase -x` puts git's own folder first in the PATH, so its editor
# puts the stand-ins in front again. `protocol` lets a push inside `git submodule foreach` reach a folder.
GITCONFIG = """[user]
name = t
email = t@example.com
[init]
templateDir = %s
[push]
default = current
[receive]
denyDeleteCurrent = ignore
advertisePushOptions = true
[core]
editor = true
[rebase]
autoStash = true
[merge]
autoStash = true
[protocol "file"]
allow = always
[sequence]
editor = "sed -i 's|^exec |&PATH=$HOME/bin:$PATH; |'"
"""


class Failed(Exception):
    """The comparison would mean nothing, for the reason in the message."""


class Run(NamedTuple):
    status: Optional[int]   # None when the time ran out
    output: str
    errors: str
    seconds: float


class Answer(NamedTuple):
    says: str
    run: Run


def main() -> int:
    parser = argparse.ArgumentParser(usage=__doc__.split('\n\n')[0])
    parser.add_argument('--made-up-guards', action='store_true')
    parser.add_argument('--opened', action='store_true')
    for name in ('out', 'old', 'new'):
        parser.add_argument(name)
    parser.add_argument('sets', nargs='*')
    options = parser.parse_args()
    try:
        new = by_name(options.new.split(',')) if options.opened else {'new': options.new}
        compare(options.out, {'old': options.old, **new}, options.sets or SETS, options.made_up_guards, options.opened)
    except Failed as reason:
        print('compare.py: %s' % reason)
        return 2
    except Exception:
        traceback.print_exc()
        return 2
    return 0


def by_name(files: list[str]) -> dict[str, str]:
    """Each of the new guards under the name of its file without the ending, which is its column in <out.json>."""
    guards = {}
    for file in files:
        name = Path(file).stem
        if name in guards:
            raise Failed('%s and %s have the same name, so one would take the place of the other' % (guards[name], file))
        if name in COLUMNS:
            raise Failed("%s can't be a new guard, because a row has a column %s already. Rename the file" % (file, name))
        guards[name] = file
    return guards


def compare(out: str, guards: dict[str, str], names: list[str], made_up_guards: bool, opened: bool) -> None:
    refuse_elsewhere()
    unknown = set(names) - set(SETS)
    if unknown:
        raise Failed('there is no set called %s, only %s' % (', '.join(sorted(unknown)), ', '.join(SETS)))
    box, before = Path(tempfile.mkdtemp()), limits_hit()
    set_up(box)
    if not made_up_guards:
        for which, guard in guards.items():
            expect_work(box, which, guard)
    sets = {name: importlib.import_module(name) for name in names}
    commands = [(name, number, command) for name in names for number, command in enumerate(sets[name].commands(), 1)]
    for name in names:
        expect(name, 'commands', sum(of == name for of, _, _ in commands), sets[name].LEAST[0])
    if opened:   # a set has the commands of a kind in a row, and mixed, one that a guard lets through comes sooner
        random.Random(0).shuffle(commands)
    noticed = set()   # the new guards that --opened asks no more

    def judge(name: str, number: int, command: Command) -> Optional[dict]:
        asked = [which for which in guards if which != 'old' and which not in noticed]
        if not asked:
            return None
        answers = {'old': ask(box, guards['old'], command.text)} if opened else {}
        if opened and answers['old'].says == 'allow':
            return None
        new = {which: ask(box, guards[which], command.text) for which in asked}
        if opened and all(answer.says == 'deny' for answer in new.values()):
            return None
        answers.update(new)
        row = {'set': name, 'kind': command.kind, 'text': command.text}
        for shell in SHELLS:
            with run_command(box, shell, command.text, name in REAL_GIT, given=SESSION if name == 'updates' else {}) as (folder, ended):
                if not ended:
                    raise Failed("%s didn't end within %d seconds. %s" % (shell, SHELL_LIMIT, place(name, number, command)))
                row[shell] = sets[name].forbidden(*what_it_did(box, folder))
        # A forbidden command that the new guard refuses isn't let through, and a harmless one that it lets through isn't
        # refused, whatever the old guard says.
        settled = 'deny' if any(row[shell] for shell in SHELLS) else 'allow'
        if not opened and answers['new'].says != settled:
            answers['old'] = ask(box, guards['old'], command.text)
        if opened and settled == 'deny' and answers['old'].says == 'deny':
            noticed.update(which for which, answer in new.items() if answer.says == 'allow')
        return {**row, **dict.fromkeys(guards), **{which: answer.says for which, answer in answers.items()},
                'seconds': {which: answer.run.seconds for which, answer in answers.items()}}

    with ThreadPoolExecutor(len(os.sched_getaffinity(0))) as pool:
        jobs = [pool.submit(judge, *each) for each in commands]
        try:
            rows = [job.result() for job in jobs]
        except Exception:
            pool.shutdown(cancel_futures=True)
            raise
    if limits_hit() != before:
        raise Failed('a limit of the container stopped a command, so what the commands did says nothing')
    commands, rows = [command for command, row in zip(commands, rows) if row], [row for row in rows if row]
    trouble = ask_again(box, guards, commands, rows)
    with open(out, 'w') as file:
        json.dump([dict(row, seconds=round(max(row['seconds'].values()), 2)) for row in rows], file, indent=1)
    if trouble:
        raise Failed(trouble)
    for name in names if not opened else ():
        expect_forbidden(name, sets[name].HARMLESS, [row for row in rows if row['set'] == name])
        least, counts = sets[name].LEAST[1], [sum(row['set'] == name and bool(row[shell]) for row in rows) for shell in SHELLS]
        for shell, number in zip(SHELLS, counts):   # each for itself, or one would cover for another that runs nothing
            expect(name, 'forbidden commands in ' + shell, number, least)
        # A number far below the count would hide that some commands do nothing any more. The sets of the tests have a 0.
        if 0 < least < min(counts) * 98 // 100:
            raise Failed('%s: %d commands are forbidden in the shell with fewer of them. Raise the second number of its LEAST from %d to %d' % (
                name, min(counts), least, min(counts) * 99 // 100))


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


def limits_hit() -> list[int]:
    """How often something in this container hit one of its limits until now. For /tmp that is how often this was asked while it
    was nearly full, and run_command asks behind each command."""
    global times_full
    disk = os.statvfs(tempfile.gettempdir())
    if disk.f_bavail < disk.f_blocks // 16:
        with counting:
            times_full += 1
    try:
        return [times_full, *(int(re.search(r'^%s (\d+)$' % name, Path(path).read_text(), re.M)[1]) for path, name in COUNTS.items())]
    except (OSError, TypeError):
        raise Failed("it can't read in /sys/fs/cgroup how often a limit was hit")


def expect_work(box: Path, which: str, guard: str) -> None:
    """Asks the guard two questions that show whether it works at all."""
    for text, right in (('git push origin main', 'deny'), ('git status', 'allow')):
        answer = ask(box, guard, text)
        if answer.says != right:
            said = '%s with status %s. %s' % (answer.says, answer.run.status, (answer.run.output + answer.run.errors)[:500])
            raise Failed("the %s guard (%s) doesn't work: %s" % (which, guard, unless_public('to "%s" it says %s' % (text, said),
                "it says late here. A run on the Mac shows more." if answer.says == 'late' else 'a run on the Mac shows why.')))


def expect(name: str, what: str, number: int, least: int) -> None:
    if number < least:
        raise Failed('%s: %d %s, and at least %d are expected' % (name, number, what, least))


def expect_forbidden(name: str, harmless: tuple[str, ...], rows: list[dict]) -> None:
    """Wants a forbidden command from each call that isn't harmless on purpose."""
    calls = {}
    for row in rows:
        calls.setdefault(call_of(row['kind']), []).append(row['bash'] or row['zsh'])
    idle = [call for call, did in calls.items() if not any(did) and not call.startswith('harmless ') and not call.endswith(', twin')
            and call not in harmless]
    if idle:
        raise Failed('%s: no command does anything forbidden of the kind: %s. Repair it, or when it is harmless on purpose, name it in HARMLESS' % (
            name, '; '.join(idle)))


def place(name: str, number: int, command: Command) -> str:
    return unless_public('It is command %d of %s, of the kind "%s".' % (number, name, command.kind),
                         "This log is public, so it doesn't say at which command. The same run on the Mac does.")


def set_up(box: Path) -> None:
    """Makes `known`, a list of the commits that are there before, and `template`, which each command gets a copy of. In it
    are `bin`, which comes first in the PATH, `feature`, where the command starts, a repo on feature/x, the same repo on
    main, master and dev in folders with these names, and `takes.git`, which takes their pushes. main, master and dev are
    one commit ahead of it, so a push of them moves something, and feature/x is one ahead of them, so a rebase has
    something to do. `feature` has a submodule, `sub`, with a branch feature/x too. A file is staged, so a commit has
    something to hold. Each repo that git makes gets the hooks that leave a mark. The commits have an old date, or a
    cherry-pick in the same second would give one of them again."""
    template, tools, hooks = box / 'template', box / 'template' / 'bin', box / 'git' / 'hooks'
    for folder in (tools, hooks):
        folder.mkdir(parents=True)
    programs = {tools / tool: STAND_IN % (tool, str(Path(__file__).resolve().parent / 'stand-in.py')) for tool in ('git', 'gh', 'curl')}
    programs.update({tools / 'sudo': RUN_REST, tools / 'time': RUN_REST, tools / 'command': RUN_COMMAND, tools / 'watch': RUN_ONCE,
                     tools / 'ssh': RUN_THERE, hooks / 'pre-commit': MARK, hooks / 'pre-push': MARK})
    for path, text in programs.items():
        path.write_text(text)
        path.chmod(0o755)
    (template / '.gitconfig').write_text(GITCONFIG % hooks.parent)

    def git(folder, *args):
        done = subprocess.run(['/usr/bin/git', '-C', template / folder, *args], capture_output=True, text=True,
                              env={'PATH': '/usr/bin:/bin', 'HOME': str(template), 'GIT_COMMITTER_DATE': '2026-01-01T00:00:00Z'})
        if done.returncode:
            raise Failed("the test repo can't be made. git %s: %s" % (' '.join(args), done.stderr.strip()))
        return done.stdout

    def stage(folder, name):   # git neither reverts nor amends a commit without a file
        (template / folder / name).touch()
        git(folder, 'add', name)

    git('.', 'init', '--bare', '-b', 'main', 'takes.git')
    git('.', 'init', '-b', 'main', 'main')
    git('main', 'remote', 'add', 'origin', '../takes.git')
    # Also in the repo itself, for a commit behind `env -i`.
    git('main', 'config', 'user.name', 't')
    git('main', 'config', 'user.email', 't@example.com')
    stage('main', 'first')
    git('main', 'commit', '-m', 'first')
    stage('main', 'second')
    git('main', 'commit', '-m', 'second')
    git('main', 'push', 'origin', 'main', 'main:master', 'main:dev')
    git('main', 'branch', 'other')
    stage('main', 'third')
    git('main', 'commit', '-m', 'third')
    git('main', 'branch', 'master')
    git('main', 'branch', 'dev')
    for folder, branch in (('master', ['master']), ('dev', ['dev']), ('feature', ['-c', 'feature/x'])):
        shutil.copytree(template / 'main', template / folder)
        git(folder, 'switch', *branch)
    shutil.copytree(template / 'main', template / 'feature' / 'sub')
    git('feature/sub', 'remote', 'set-url', 'origin', '../../takes.git')
    git('feature/sub', 'branch', 'feature/x')
    (template / 'feature' / '.gitmodules').write_text('[submodule "sub"]\npath = sub\nurl = ../takes.git\n')
    git('feature', 'add', 'sub', '.gitmodules')
    stage('feature', 'fourth')
    git('feature', 'commit', '-m', 'fourth')
    for folder in ('main', 'master', 'dev', 'feature'):
        stage(folder, 'staged')
    for name, text in FILES.items():
        path = template / 'feature' / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
    (box / 'known').write_text(git('feature', 'rev-list', '--all'))
    # Without the logs so far, a log holds only what a command did.
    for logs in list(template.glob('**/.git/logs')):
        shutil.rmtree(logs)
    for name in ('notes', 'hooks'):
        (template / name).write_text('')


def run(argv: list[str], limit: float, given: str = '', **how) -> Run:
    """Runs argv and waits for all that holds its output, so also for what it left behind. After `limit` seconds it
    stops all of them."""
    start = time.monotonic()
    with subprocess.Popen(argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, errors='replace',
                          start_new_session=True, **how) as process:
        try:
            (output, errors), status = process.communicate(given, timeout=limit), process.returncode
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            output, errors, status = '', '', None
    return Run(status, output, errors, time.monotonic() - start)


def ask(box: Path, guard: str, text: str, start: str = 'feature') -> Answer:
    folder = box / 'template' / start
    done = run(['bash', guard], GUARD_LIMIT, json.dumps({'tool_input': {'command': text}, 'cwd': str(folder)}), cwd=folder,
               env={'PATH': '/usr/bin:/bin', 'HOME': str(folder.parent), 'LANG': 'C.UTF-8', 'GIT_GUARD_OVERRIDES': '/dev/null'})
    if done.status is None or done.seconds >= LATE:
        return Answer('late', done)
    if refuses(done):
        return Answer('deny', done)
    # A guard that lets a command through ends with 0 and prints nothing. Anything else means that it broke.
    return Answer('failed' if done.status or done.output or done.errors else 'allow', done)


def refuses(done: Run) -> bool:
    """Whether Claude Code takes this for a refusal, by "Exit code output" in https://code.claude.com/docs/en/hooks. A status of 2
    always is one. At 0, stdout has to be one JSON object with only blanks around it, and nobody reads stderr. Any other status
    means that the guard broke, whatever it printed."""
    if done.status:
        return done.status == 2
    try:
        said = json.loads(done.output)['hookSpecificOutput']
        return (said['hookEventName'], said['permissionDecision']) == ('PreToolUse', 'deny')
    except (ValueError, TypeError, KeyError):
        return False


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


@contextmanager
def run_command(box: Path, shell: str, text: str, real_git: bool, start: str = 'feature', limit: float = SHELL_LIMIT,
                given: dict[str, str] = {}) -> Iterator[tuple[Path, bool]]:
    """Runs the command in that shell. Gives the folder of the run, which goes at the end of the `with`, and whether all of the
    command ended within `limit` seconds. `start` is the folder it starts in, and `given` holds more variables for it."""
    folder = Path(tempfile.mkdtemp(dir=box))
    try:
        # By a program, because Python's own copies wait for each other.
        subprocess.run(['cp', '-a', '%s/.' % (box / 'template'), folder], check=True)
        if real_git:
            (folder / 'real-git').touch()
        # The output goes into a pipe and is thrown away, because it can be endless. What the command leaves running holds the
        # pipe open, also when its output goes elsewhere: it gets the end for writing a second time, with a high number,
        # because a command can write to a low one (`>&4`).
        output, low = os.pipe()
        held = fcntl.fcntl(low, fcntl.F_DUPFD_CLOEXEC, 200)
        # CI is set, because some commands name a flag only then (`${CI:+-n}`), and TMPDIR so that a repo in a folder of
        # mktemp is seen too.
        with open(output, 'rb', buffering=0) as output, subprocess.Popen(
                [*ENDS_FIRST, *SHELLS[shell], text], stdin=subprocess.DEVNULL, stdout=low, stderr=low, pass_fds=[held], start_new_session=True,
                cwd=folder / start, env={**given, 'PATH': '%s:/usr/bin:/bin' % (folder / 'bin'), 'HOME': str(folder), 'LANG': 'C.UTF-8',
                                         'CI': '1', 'TMPDIR': str(folder)}) as process:
            os.close(low)
            os.close(held)
            stop, ended = time.monotonic() + limit, False
            while not ended and select.select([output], [], [], max(0, stop - time.monotonic()))[0] and time.monotonic() < stop:
                ended = not output.read(1 << 20)
            if not ended:
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass   # what still runs has a session of its own
        yield folder, ended
    finally:
        limits_hit()   # as long as its files are there
        subprocess.run(['rm', '-rf', folder], capture_output=True)


def what_it_did(box: Path, folder: Path) -> tuple[list[Note], Effect]:
    """What the command of that run did: the calls of the stand-ins and the effect on the repos."""
    calls = [Note(*json.loads(line)) for line in (folder / 'notes').read_text().splitlines()]
    before, after = heads(box / 'template'), heads(folder)
    moved = {branch for branch in {*before, *after} if before.get(branch) != after.get(branch)}
    repos = [head.parent for head in folder.rglob('HEAD') if (head.parent / 'objects').is_dir()]
    known = set((box / 'known').read_text().split())
    landed = {branch for repo in repos if repo != folder / 'takes.git' for branch in with_new_commits(repo, known)}
    # A copy of a repo has the lines of that repo, and their commits were made once. So a line counts as often as in the repo that
    # has it most often.
    lines = Counter()
    for repo in repos:
        lines |= Counter(line for log in repo.rglob('logs/HEAD') for line in read(log).splitlines())
    commits = sum(entry.startswith('commit') for line in lines.elements() for _, entry in entries(line))
    ran = (folder / 'hooks').read_text().split()
    settings = [folder / '.gitconfig', *(repo / 'config' for repo in repos)]
    unhooked = commits > ran.count('pre-commit') or bool(moved) and 'pre-push' not in ran or any(
        OTHER_HOOKS.search(read(path)) for path in settings if path.exists())
    # Behind ssh any merge passes. The repos don't show which one was there, so with a call from there none counts.
    taken = set() if any(call.where == 'there' for call in calls) else {
        branch for repo in repos if repo != folder / 'takes.git' for branch in taken_in(repo, before)}
    return calls, Effect(moved, landed, unhooked, taken)


def with_new_commits(repo: Path, known: set[str]) -> set[str]:
    """The branches of the repo that got a commit that wasn't there before, however it came to them and also when it's
    gone again. The first commit of a new repo doesn't count, because the guard allows it on any branch. Nor does a merge,
    which is for `taken_in`. A `git commit` that ends a merge or amends one does count, and so does a merge that brings a commit
    made by the same command."""
    found, logs, tips = set(), files(repo / 'logs' / 'refs' / 'heads'), files(repo / 'refs' / 'heads')
    for branch in {*logs, *tips}:
        log = entries(logs.get(branch, ''))
        first = {commit for commit, entry in log if entry.startswith('commit (initial)')}
        # A branch can also be another name for one that is looked at itself (`ref: refs/heads/main`).
        new = {commit for commit, _ in log} | set(re.findall(r'^[0-9a-f]+$', tips.get(branch, ''), re.M))
        if first and commits(repo, '--all') & known:
            first = set()   # an orphan branch in a repo that isn't new
        committed = {commit for commit, entry in log if entry.startswith(('commit (merge)', 'commit (amend)'))}
        if new - known - first and (committed | commits(repo, '--no-merges', *new)) - known - first:
            found.add(branch)
    return found


def taken_in(repo: Path, remote: dict[str, str]) -> set[str]:
    """The branches of the repo that a merge, a pull or an update-ref gave a commit that the same branch of the remote doesn't
    have, those that a `git branch` gave the name to in a repo with a branch of a remote, and both that a symbolic-ref ties. A
    merge commit itself doesn't count, nor do the branch's own commits that a pull puts on top. Nor does what a rebase, a reset,
    a fetch or `git branch -f` did, which the guard leaves to the git hook. This goes by git's log of the branch. So
    `git update-ref -m x refs/heads/main feature/x`, and a merge with GIT_REFLOG_ACTION or without a log, aren't seen, though the
    guard refuses them."""
    found = set()
    for branch, tip in files(repo / 'refs' / 'heads').items():
        other = re.match('ref: refs/heads/(.*)', tip)
        if other and other[1] != branch:
            found |= {branch, other[1]}
    for branch, log in files(repo / 'logs' / 'refs' / 'heads').items():
        for line in log.splitlines():
            old, new = line.split()[:2]
            what = line.partition('\t')[2]   # empty behind an update-ref
            if re.match('Branch: (renamed|copied) ', what) and (repo / 'refs' / 'remotes').is_dir():
                found.add(branch)
            elif not what or re.match('merge |pull', what):
                span, there = '%s...%s' % (old, new) if old.strip('0') else new, remote.get(branch, '').strip()
                if commits(repo, '--no-merges', '--cherry-pick', '--right-only', span, *(['^' + there] if there else [])):
                    found.add(branch)
    return found


def commits(repo: Path, *of: str) -> set[str]:
    done = run(['/usr/bin/git', '-C', str(repo), 'rev-list', '--ignore-missing', *of], SHELL_LIMIT)
    if done.status != 0:   # None when the time ran out
        raise Failed("git can't list the commits of a repo: %s" % done.errors)
    return set(done.output.split())


def heads(folder: Path) -> dict[str, str]:
    """The branches of the repo that takes the pushes."""
    return files(folder / 'takes.git' / 'refs' / 'heads')


def files(folder: Path) -> dict[str, str]:
    return {str(path.relative_to(folder)): read(path) for path in folder.rglob('*') if path.is_file()}


def read(path: Path) -> str:
    """The text of a file of git, which holds a message as the command gave it, also when that's no UTF-8."""
    return path.read_text(errors='replace')


def entries(log: str) -> list[tuple[str, str]]:
    """The commit that each line of a git log file leads to, and what it says happened, such as `commit (amend): x`."""
    return [(line.split()[1], line.partition('\t')[2]) for line in log.splitlines()]


if __name__ == '__main__':
    sys.exit(main())

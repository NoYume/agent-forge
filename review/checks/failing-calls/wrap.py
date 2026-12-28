"""wrap.py <script> <args>...: stands in for a script while a test runner runs. It runs the script normally, then once
more for each call to jq, gh, curl, git or ruby with that one call failing, and reports what judge.py says about it.
The caller gets the output, the status and the files of the normal run. Only that run gets the caller's stdin and other
open files. Start it with python3 -B: without it, the Mac's Python writes a cache into $HOME, which can be a test's own.

FAILING_CALLS_REPORT   the folder for the results: a line of JSON for each failed call in rows.<pid>.jsonl, and an empty
                       file for each try in sites/
FAILING_CALLS_TMP      the folder that holds the runners' temporary folders. Nothing outside it is read or put back. A folder
                       directly in it is a runner's own. Of what is in that one, only what an argument names counts
FAILING_CALLS_ROOT     the checkout. Only calls made by a file in it fail, and none made by its tests' stand-ins
FAILING_CALLS_COPY     the checkout that the runner itself stands in, when that is another one. It only shortens the texts
FAILING_CALLS_ANSWERS  the statuses besides 0 that are an answer, such as 3 or 1,3
FAILING_CALLS_TRIES    how often each different call fails, each time in another start of the script (2). Each way of
                       starting it, such as with --session, has as many of its own
FAILING_CALLS_LIMIT    the seconds after which a run is stopped (25), or four times what the normal run took when that is
                       more. A run that is stopped gets a second try
FAILING_CALLS_SHARE    such as 2/3: only the calls whose hash falls into the second third fail (1/1)
FAILING_CALLS_STDIN    1 for a script that reads stdin without the argument /dev/stdin. Every run gets the text then
STUB_DIR               the test's own folder, which the runners give to their stand-ins

What it can't do:
- Where a caller sends stderr to stdout, all of stdout comes first.
- A call in `bash -c`, or in a file that is loaded by a relative path after `cd`, makes no row.
- PIPESTATUS is lost in bash 3.2, because the trap runs before the command that reads it.
- A wrapper that is killed during the normal run, before it chose a call, leaves no trace, and the check can't tell.
"""
import collections
import functools
import hashlib
import json
import os
import re
import shlex
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time

sys.dont_write_bytecode = True   # no __pycache__ in the checkout
from judge import MADE, QUIET, RED, Call, Run, asked, judge, steady

SCRIPT, ARGS, ENV = sys.argv[1], sys.argv[2:], dict(os.environ)
if 'FC_BOX' in ENV:   # the script that is being checked started this one, so it only has to run
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)   # Python ignores it, and the script would too
    os.execv(SCRIPT, [SCRIPT] + ARGS)

NAME = os.path.basename(SCRIPT)
REPORT = ENV['FAILING_CALLS_REPORT']
TMP = os.path.realpath(ENV['FAILING_CALLS_TMP'])
ROOT = os.path.realpath(ENV['FAILING_CALLS_ROOT'])
ANSWERS = {int(x) for x in ENV.get('FAILING_CALLS_ANSWERS', '').split(',') if x}
TRIES = int(ENV.get('FAILING_CALLS_TRIES', '2'))
WAY = ARGS[0].partition('=')[0] if ARGS else ''   # how the script is started: with which option or plain word
WAY = WAY if re.fullmatch(r'-{0,2}[A-Za-z][\w-]*', WAY) else ''
LIMIT = float(ENV.get('FAILING_CALLS_LIMIT', '25'))
PART, PARTS = map(int, ENV.get('FAILING_CALLS_SHARE', '1/1').split('/'))
READS = ENV.get('FAILING_CALLS_STDIN') == '1' or '/dev/stdin' in ARGS
MAX_FILES = 5000
GRACE = 10   # the seconds between TERM and KILL. verify-run took up to 6 to remove its containers on a busy machine

# The status with which each tool fails.
CODES = {'jq': 5, 'gh': 1, 'curl': 22, 'git': 128, 'ruby': 1}

# bash runs this before each command of the script and of what it starts. FC_AT is where the command stands: its line
# and those that led there, then their files. A mark ends each one, because IFS decides what stands between them.
TRAP = r'''set -T; trap 'FC_AT="$LINENO,${BASH_LINENO[*]/%/,}@${BASH_SOURCE[*]/%/|}"' DEBUG
'''
# -p, because bash would load the trap here too, and every call would seem to come from this file.
STAND_IN = r'''#!/bin/bash -p
# The options are part of the id, because two jq in one pipeline stand on one line. A call's text is cut, so that each
# line of the log is written at once and two calls don't mix theirs. The box stands here, because env -i removes FC_BOX.
box=@BOX@
id=${FC_AT//[$'\t\n']/ }$'\t'@TOOL@
for a in "$@"; do [[ $a != -* || $a == *[[:space:]]* ]] || id+=,${a%%=*}; done
# Cut first, because bash 3.2 takes over 40 seconds to replace the newlines in a text of 10,000 characters.
printf -v words ' %s' "$@"; words=${words:1:1000}; words=${words//[$'\t\n']/ }
printf '%s\t%s\t%s\n' "$$" "$id" "$words" >>"$box/log"
if [[ $id == "$FC_FAIL" ]]; then
  # Which one of these calls is it? Its own line in the log says so, also when two run at once.
  n=0
  while IFS= read -r line; do
    [[ ${line#*$'\t'} == "$id"$'\t'* ]] || continue
    n=$((n + 1)); [[ ${line%%$'\t'*} != "$$" ]] || break
  done <"$box/log"
  if [[ $n == "$FC_NTH" ]]; then
    : >"$box/failed"
    [[ -z $FC_BODY ]] || echo '{"message":"Server Error","documentation_url":"https://docs.github.com/rest","status":"500"}'
    echo "@TOOL@: @MADE@" >&2
    exit @CODE@
  fi
fi
export PATH=${PATH/"$box/bin:"/}
unset BASH_ENV
[[ -n $FC_NOTE ]] || exec @REAL@ "$@"
out=$box/out.$$ rc=0 printed=nothing
@REAL@ "$@" >"$out" || rc=$?
[[ ! -s $out ]] || printed=text
printf '%s\t%s %s\n' "$$" "$rc" "$printed" >>"$box/answers"
/bin/cat "$out"; /bin/rm -f "$out"
exit "$rc"
'''

# These files are no result: where the tests put the output of the script, their counters and process numbers.
NO_RESULT = re.compile(r'/(out|err|stdout|stderr|cnt|\w+\.pid)$|\.git/')

Seen = collections.namedtuple('Seen', 'call id nth answer options')   # a call of the normal run: the nth with its id


# --- The files.

def test_places():
    """The folders and files of this test: $STUB_DIR, and for each argument the folder that it names or that its file is
    in. A runner's own folder holds the other tests too, and they may run at the same time. There it is only the file
    that the argument names, or what the script has to make for it."""
    found = set()
    for path in [ENV.get('STUB_DIR', '')] + ARGS:
        if not path.startswith('/'):
            continue
        path = os.path.realpath(path)
        while not os.path.exists(os.path.dirname(path)):
            path = os.path.dirname(path)
        if not os.path.isdir(path) and os.path.dirname(os.path.dirname(path)).startswith(TMP + '/'):
            path = os.path.dirname(path)
        if path.startswith(TMP + '/') and not (os.path.isdir(path) and os.path.dirname(path) == TMP):
            found.add(path)
    return {p for p in found if not any(p.startswith(other + '/') for other in found)}


def look(path):
    """What stands at the path: its kind, what it holds and its mode."""
    s = os.lstat(path)
    mode = stat.S_IMODE(s.st_mode)
    if stat.S_ISLNK(s.st_mode):
        return 'link', os.readlink(path), 0
    if stat.S_ISDIR(s.st_mode):
        return 'folder', b'', mode
    if not stat.S_ISREG(s.st_mode):
        return 'other', b'', mode
    try:
        with open(path, 'rb') as f:
            return 'file', f.read(), mode
    except PermissionError:
        return 'unreadable', b'', mode


def snapshot():
    """All that stands in the test's places, by path."""
    paths = []
    for top in PLACES:
        paths.append(top)
        for folder, folders, files in os.walk(top):
            paths += [os.path.join(folder, x) for x in folders + files]
            if len(paths) > MAX_FILES:
                raise RuntimeError(f'more than {MAX_FILES} files in {top}')
    found = {}
    for path in paths:
        try:
            found[path] = look(path)
        except FileNotFoundError:   # not there yet, or gone since the folder was listed
            pass
    return found


def remove(path):
    if os.path.isdir(path) and not os.path.islink(path):
        shutil.rmtree(path)
    elif os.path.lexists(path):
        os.unlink(path)


def restore(old):
    """Puts the test's places back as they were. What nobody could read stays as it is."""
    unread = tuple(p + '/' for p, (kind, _, mode) in old.items() if kind == 'folder' and mode & 0o500 != 0o500)
    while True:   # opens the folders that the script closed, and then those in them
        now = snapshot()
        closed = [p for p, (kind, _, mode) in now.items() if kind == 'folder' and mode & 0o700 != 0o700]
        if not closed:
            break
        for path in closed:
            os.chmod(path, 0o700)
    for path in sorted(set(now) - set(old)):   # a folder comes before what is in it, and goes with it
        if not path.startswith(unread):
            remove(path)
    for path in sorted(old):
        kind, body, mode = old[path]
        if now.get(path) == old[path] or kind in ('unreadable', 'other'):
            continue
        if kind != 'folder' or now.get(path, ('',))[0] != 'folder':
            remove(path)
        if kind == 'link':
            os.symlink(body, path)
            continue
        if kind == 'folder':
            os.makedirs(path, exist_ok=True)
        else:
            with open(path, 'wb') as f:
                f.write(body)
            os.chmod(path, mode)
    for path in sorted(old, reverse=True):   # at the end, because a folder can be closed again
        kind, _, mode = old[path]
        if kind == 'folder' and stat.S_IMODE(os.stat(path).st_mode) != mode:
            os.chmod(path, mode)


# --- One run of the script.

def in_box(name):
    return os.path.join(BOX, name)


def read(name):
    """A file that the last run left in the box."""
    try:
        with open(in_box(name), 'rb') as f:
            return f.read()
    except FileNotFoundError:
        return b''


def lines(name):
    return [x.split('\t') for x in read(name).decode('utf8', 'replace').split('\n')[:-1]]


def prepare():
    """Fills the box: the stand-ins for the tools, the trap and, for a script that reads it, what stands on stdin."""
    os.mkdir(in_box('bin'))
    for tool, code in CODES.items():
        real = shutil.which(tool, path=ENV.get('PATH'))
        if real:
            text = STAND_IN
            for word, value in (('@TOOL@', tool), ('@CODE@', str(code)), ('@MADE@', MADE), ('@REAL@', shlex.quote(real)),
                                ('@BOX@', shlex.quote(BOX))):
                text = text.replace(word, value)
            with open(in_box('bin/' + tool), 'w') as f:
                f.write(text)
            os.chmod(in_box('bin/' + tool), 0o755)
    with open(in_box('trap'), 'w') as f:
        f.write(TRAP)
    if READS:
        with open(in_box('in'), 'wb') as f:
            if not stat.S_ISCHR(os.fstat(0).st_mode):   # neither a terminal nor /dev/null
                shutil.copyfileobj(sys.stdin.buffer, f)


def let_go():
    """Puts /dev/null in the place of the caller's stdin and other open files, for all runs after the normal one."""
    null = os.open('/dev/null', os.O_RDWR)
    for fd in [0] + OPEN:
        os.dup2(null, fd)
    os.close(null)


def send(number, session):
    """Sends the signal to all of the session, and says whether there was a process. A process group isn't enough:
    `set -m` gives some of a script's processes one of their own."""
    found = False
    for pid in map(int, subprocess.check_output(['/bin/ps', '-A', '-o', 'pid=']).split()):
        try:
            if os.getsid(pid) == session:
                os.kill(pid, number)
                found = True
        except (ProcessLookupError, PermissionError):
            pass
    return found


def end(process):
    """Ends what is left of the script. One that still runs gets TERM first, so that it can remove its temporary files."""
    if process.poll() is None:
        send(signal.SIGTERM, process.pid)
        try:
            process.wait(GRACE)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
    for _ in range(5):   # one that is ended here may have started another in the meantime
        if not send(signal.SIGKILL, process.pid):
            break


def start(limit=None, note=False, fail='', nth=0, body=False):
    """Runs the script once, with the nth call of the id in fail failing, and leaves what it printed in the box. Returns
    its status, or None when it took longer than the limit. note makes the stand-ins say how each call ended, and body
    lets the failing one print GitHub's error as JSON."""
    for name in ('log', 'answers', 'failed'):
        if os.path.exists(in_box(name)):
            os.unlink(in_box(name))
    env = dict(ENV, PATH=in_box('bin') + ':' + ENV.get('PATH', ''), BASH_ENV=in_box('trap'), FC_BOX=BOX,
               FC_AT='', FC_FAIL=fail, FC_NTH=str(nth), FC_BODY='1' if body else '', FC_NOTE='1' if note else '')
    stdin = in_box('in') if READS else os.devnull
    with open(stdin, 'rb') as i, open(in_box('out'), 'wb') as o, open(in_box('err'), 'wb') as e:
        hold(True)
        process = subprocess.Popen([SCRIPT] + ARGS, stdin=i if READS else None, stdout=o, stderr=e, pass_fds=OPEN, env=env,
                                   start_new_session=True)
        try:
            hold(False)
            signal.setitimer(signal.ITIMER_REAL, limit or 0)   # wait(limit) polls, and that costs each run 25 ms
            status = process.wait()
            hold(True)   # here already, because a signal just before the end below would skip it
        except TimeoutError:
            return None
        finally:
            hold(True)
            signal.setitimer(signal.ITIMER_REAL, 0)
            end(process)
            hold(False)
    return status if status >= 0 else 128 - status


def result(status):
    """What the last run gave, as judge() compares it."""
    files = {p: steady(body) for p, (kind, body, _) in snapshot().items() if kind == 'file' and not NO_RESULT.search(p)}
    calls = collections.Counter(asked(what.split(',')[0], words) for _, _, what, words in lines('log'))
    return Run(status, steady(read('out')), steady(read('err')), files, os.path.exists(in_box('failed')), calls)


def run(before, limit, **how):
    """Another run of the script, from the same start as the first."""
    restore(before)
    status = start(limit, **how)
    return None if status is None else result(status)


# --- The calls.

def place(at):
    """The file of a call and the lines that led to it, the nearest first, from FC_AT."""
    numbers, _, files = at.partition('@')
    files = files.split('|')[:-1]
    return (files or [''])[0], [f'{os.path.basename(f)}:{n}' for f, n in zip(files, re.findall(r'\d+', numbers))]


def ours(file):
    file = file and os.path.realpath(file)
    return file.startswith(ROOT + '/') and not file.startswith(ROOT + '/review/tests/')


def private():
    """What a row must not show, as pairs of a pattern and what stands there instead: the values of secrets, the
    checkout's folders, the temporary ones and the home. A script can name /tmp itself, whatever FAILING_CALLS_TMP is.
    Each folder can also stand in a text by a path that leads through a link, or as steady() leaves it."""
    # The longest one comes first in both lists, because one can be in another.
    secrets = [v for k, v in ENV.items() if re.search('TOKEN|KEY|SECRET', k) and len(v) >= 8]
    found, folders = [(re.escape(v), '***') for v in sorted(secrets, key=len, reverse=True)], {}
    root = ENV['FAILING_CALLS_ROOT']
    for folder, mark in ((ENV.get('HOME', '/'), '~'), ('/tmp', '…'), (ENV['FAILING_CALLS_TMP'], '…'), (root, '.'),
                         (ENV.get('FAILING_CALLS_COPY', root), '.')):
        for path in os.path.realpath(folder), os.path.abspath(folder):
            folders[path] = folders[steady(f'{path}/'.encode())[:-1]] = mark
    folders.pop('/', None)
    for path in sorted(folders, key=len, reverse=True):
        mark, path = folders[path], re.escape(path)
        if mark == '.':
            found.append((path + '/', ''))
        if mark == '…':   # without the names that mktemp made
            found.append((path + r'/([^\s"\',:]*/)?', '…/'))
        found.append((path + r'(?![\w-])', mark))
    return [(re.compile(pattern), instead) for pattern, instead in found]


def clean(text):
    """The text as a row shows it: the same on each machine, and with no secret."""
    for pattern, instead in PRIVATE:
        text = pattern.sub(instead, text)
    return steady(text.encode())


def different_calls():
    """The different calls that the normal run made, as far as they may fail."""
    answers = {pid: answer for pid, answer in lines('answers')}
    count, found = collections.Counter(), {}
    for pid, at, what, words in lines('log'):
        id = at + '\t' + what
        count[id] += 1
        tool, _, options = what.partition(',')
        answer = answers.get(pid, 'unfinished')
        file, trail = place(at)
        # A call that fails in the normal run already shows nothing. With 1, jq gives an answer.
        if ours(file) and answer.split(' ')[0] in ('0', 'unfinished', '1' if tool == 'jq' else '0'):
            call = Call(NAME, trail[0], ' '.join(trail[1:]), tool, words)
            found.setdefault((id, answer), Seen(call, id, count[id], answer, options))
    return found.values()


def reserve(seen, status):
    """The call's hash, which is the same in each runner, and the number of its next try over all starts of the script in
    this way. None for the number when it had them all, or when the call belongs to another share."""
    call = seen.call
    key = '\t'.join([call.script, call.at, call.via, call.tool, seen.options, seen.answer, str(status)])
    name = hashlib.sha1(key.encode()).hexdigest()
    if int(name, 16) % PARTS != PART - 1:
        return name, None
    os.makedirs(f'{REPORT}/sites', exist_ok=True)
    for n in range(1, TRIES + 1):
        try:
            open(f'{REPORT}/sites/{name}.{WAY}.{n}', 'x').close()
            return name, n
        except FileExistsError:
            pass
    return name, None


def report(call, answer, site, number, found):
    row = dict(script=call.script, at=call.at, via=call.via, tool=call.tool, call=clean(call.text)[:300], answer=answer)
    row.update({'site': site, 'try': number}, **found)
    for side in 'normal', 'failed':
        row[side] = [clean(x) for x in row[side]]
    row['says'] = clean(row['says'])
    with open(f'{REPORT}/rows.{os.getpid()}.jsonl', 'a') as f:
        f.write(json.dumps(row) + '\n')


def broken(problem):
    """Reports that the wrapper couldn't do its work. Without a row nobody would know that no call failed."""
    found = dict(result='error', status=[None, None], normal=[], failed=[], says=repr(problem))
    report(Call(NAME, '', '', '', ''), '', '', 0, found)


def fail_each(before, normal, limit):
    """Lets the calls of the normal run fail, one in each run, and puts that run's files back at the end."""
    after = again = None
    try:
        for seen in different_calls():
            site, number = reserve(seen, normal.status)
            if number is None:
                continue
            if after is None:
                after = snapshot()
            # In every second try gh prints GitHub's error where the answer would be, as it does for a real one.
            body = number % 2 == 0 and seen.call.tool == 'gh' and seen.call.text.startswith('api ')
            fail = functools.partial(run, before, limit, fail=seen.id, nth=seen.nth, body=body)
            failed = fail()
            found = judge(normal, again or normal, failed, seen.call, ANSWERS)
            # A second look compares two normal runs. For a red result the second one comes after the run with the failed
            # call, because the clock can also be what made the difference. After a run that was stopped it shows whether
            # the machine is only slow, and the call fails once more.
            slow = failed is None
            if slow or found['result'] in RED or found['result'] not in QUIET and again is None:
                again = run(before, 4 * limit)
                if again is None:
                    raise RuntimeError('the second normal run did not end')
                found = judge(normal, again, fail() if slow else failed, seen.call, ANSWERS)
            # A red result has to come back. When the run that should show it doesn't end, nobody knows whether it does, and
            # the row keeps the first result too.
            if found['result'] in RED:
                second = judge(normal, again, fail() or fail(), seen.call, ANSWERS)
                if second['result'] == 'hang':
                    found = dict(second, once=found['result'])
                elif second['result'] != found['result']:
                    found['result'] = 'unstable'
            report(seen.call, seen.answer, site, number, found)
    finally:
        hold(True)
        if after is not None:
            restore(after)
        hold(False)


def check():
    """Runs the script and lets its calls fail. Returns the status and the output of the normal run."""
    problem = None
    try:
        before = snapshot()
    except Exception as e:
        problem = e
    began = time.monotonic()
    status = start(note=True)
    let_go()
    limit, given = max(LIMIT, 4 * (time.monotonic() - began)), (status, read('out'), read('err'))
    if not problem:
        try:
            fail_each(before, result(status), limit)
        except Exception as e:
            problem = e
    if problem:
        broken(problem)
    return given


# --- Signals. One that comes while a run is started or ended, or while the files are put back, waits until that is done.
# Otherwise a process or half of the files would be left.

held, came = False, 0


def hold(on):
    global held
    held = on
    if came and not on:
        leave()


def leave():
    for s in SIGNALS:
        signal.signal(s, signal.SIG_IGN)
    sys.exit(128 + came)   # start ends the script on the way out, and fail_each puts the files back


def stop(number, _):
    global came
    came = number
    if not held:
        leave()


def late(*_):
    if not held:
        raise TimeoutError


def open_files():
    """The files besides stdin, stdout and stderr that the caller has open for the script."""
    found = []
    for fd in map(int, os.listdir('/dev/fd')):
        try:
            if fd > 2 and os.get_inheritable(fd):
                found.append(fd)
        except OSError:   # the one with which the folder was listed
            pass
    return found


SIGNALS = signal.SIGHUP, signal.SIGINT, signal.SIGQUIT, signal.SIGTERM
SIGNALS = [s for s in SIGNALS if signal.getsignal(s) != signal.SIG_IGN]
for s in SIGNALS:
    signal.signal(s, stop)
signal.signal(signal.SIGALRM, late)
PRIVATE, BOX = private(), ''
try:
    OPEN, PLACES = open_files(), test_places()
    BOX = tempfile.mkdtemp(prefix='failing-calls.', dir=TMP)   # beside the runners' folders and in none of them
    prepare()
    status, out, err = check()
except Exception as e:
    broken(e)
    raise
finally:
    hold(True)
    shutil.rmtree(BOX, ignore_errors=True)
    hold(False)
signal.signal(signal.SIGPIPE, signal.SIG_DFL)   # as the script itself when nobody reads its output
sys.stdout.buffer.write(out)
sys.stdout.flush()
sys.stderr.buffer.write(err)
sys.stderr.flush()
os._exit(status)

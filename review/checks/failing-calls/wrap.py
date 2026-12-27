"""wrap.py <script> <args>...: stands in for a script while a test runner runs. It runs the script normally, then once
more for each call to jq, gh, curl, git or ruby with that one call failing, and reports what judge.py says about it.
The caller gets the output, the status and the files of the normal run.

FAILING_CALLS_REPORT   the folder for the results: a line of JSON for each failed call in rows.<pid>.jsonl, and an empty
                       file for each try in sites/
FAILING_CALLS_TMP      the folder that holds the runners' temporary folders. Nothing outside it is read or put back
FAILING_CALLS_ROOT     the checkout. Only calls made by a file in it fail, and none made by its tests' stand-ins
FAILING_CALLS_ANSWERS  the statuses besides 0 that are an answer, such as 3 or 1,3
FAILING_CALLS_TRIES    how often each different call fails, each time in another start of the script (2)
FAILING_CALLS_LIMIT    the seconds after which a run is stopped (25). No call fails when the normal run takes longer
FAILING_CALLS_SHARE    such as 2/3: only the calls whose hash falls into the second third fail (1/1)
STUB_DIR               the test's own folder, which the runners give to their stand-ins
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
from judge import MADE, QUIET, RED, Call, Run, judge, steady

SCRIPT, ARGS, ENV = sys.argv[1], sys.argv[2:], dict(os.environ)
if 'FC_BOX' in ENV:   # the script that is being checked started this one, so it only has to run
    os.execv(SCRIPT, [SCRIPT] + ARGS)

NAME = os.path.basename(SCRIPT)
REPORT = ENV['FAILING_CALLS_REPORT']
TMP = os.path.realpath(ENV['FAILING_CALLS_TMP'])
ROOT = os.path.realpath(ENV['FAILING_CALLS_ROOT'])
ANSWERS = {int(x) for x in ENV.get('FAILING_CALLS_ANSWERS', '').split(',') if x}
TRIES = int(ENV.get('FAILING_CALLS_TRIES', '2'))
LIMIT = float(ENV.get('FAILING_CALLS_LIMIT', '25'))
PART, PARTS = map(int, ENV.get('FAILING_CALLS_SHARE', '1/1').split('/'))
MAX_FILES = 5000

# The status with which each tool fails.
CODES = {'jq': 5, 'gh': 1, 'curl': 22, 'git': 128, 'ruby': 1}

# bash runs this before each command of the script and of what it starts. FC_AT is where the command stands: its line
# and those that led there, then their files. A mark ends each one, because IFS decides what stands between them.
TRAP = r'''set -T; trap 'FC_AT="$LINENO,${BASH_LINENO[*]/%/,}@${BASH_SOURCE[*]/%/|}"' DEBUG
'''
# -p, because bash would load the trap here too, and every call would seem to come from this file.
STAND_IN = r'''#!/bin/bash -p
# The options are part of the id, because two jq in one pipeline stand on one line. A call's text is cut, so that each
# line of the log is written at once and two calls don't mix theirs.
id=${FC_AT//[$'\t\n']/ }$'\t'@TOOL@
for a in "$@"; do [[ $a != -* || $a == *[[:space:]]* ]] || id+=,${a%%=*}; done
printf -v words ' %s' "$@"; words=${words//[$'\t\n']/ }
printf '%s\t%s\t%s\n' "$$" "$id" "${words:1:1000}" >>"$FC_BOX/log"
if [[ $id == "$FC_FAIL" ]]; then
  # Which one of these calls is it? Its own line in the log says so, also when two run at once.
  n=0
  while IFS= read -r line; do
    [[ ${line#*$'\t'} == "$id"$'\t'* ]] || continue
    n=$((n + 1)); [[ ${line%%$'\t'*} != "$$" ]] || break
  done <"$FC_BOX/log"
  if [[ $n == "$FC_NTH" ]]; then
    : >"$FC_BOX/failed"
    [[ -z $FC_BODY ]] || echo '{"message":"Server Error","documentation_url":"https://docs.github.com/rest","status":"500"}'
    echo "@TOOL@: @MADE@" >&2
    exit @CODE@
  fi
fi
export PATH=$FC_PATH
unset BASH_ENV
[[ -n $FC_NOTE ]] || exec @REAL@ "$@"
out=$FC_BOX/out.$$ rc=0 printed=nothing
@REAL@ "$@" >"$out" || rc=$?
[[ ! -s $out ]] || printed=text
printf '%s\t%s %s\n' "$$" "$rc" "$printed" >>"$FC_BOX/answers"
/bin/cat "$out"; /bin/rm -f "$out"
exit "$rc"
'''

# These files are no result: where the tests put the output of the script, their counters and process numbers.
NO_RESULT = re.compile(r'/(out|err|stdout|stderr|cnt|\w+\.pid)$|\.git/')

Seen = collections.namedtuple('Seen', 'call id nth answer options')   # a call of the normal run: the nth with its id


# --- The files.

def test_folders():
    """The folders of this test: $STUB_DIR and those that the arguments name. One directly under FAILING_CALLS_TMP is the
    runner's own and holds all its tests, so in that one only the files count. Returns both kinds."""
    whole, flat = set(), set()
    for path in [ENV.get('STUB_DIR', '')] + ARGS:
        if path.startswith('/'):
            folder = os.path.realpath(path if os.path.isdir(path) else os.path.dirname(path))
            if folder.startswith(TMP + '/') and os.path.isdir(folder):
                (flat if os.path.dirname(folder) == TMP else whole).add(folder)
    return {f for f in whole if not any(f.startswith(other + '/') for other in whole)}, flat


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
    """All that stands in the test's folders, by path."""
    whole, flat = FOLDERS
    paths = [os.path.join(f, x) for f in flat for x in os.listdir(f) if os.path.isfile(os.path.join(f, x))]
    for top in whole:
        for folder, folders, files in os.walk(top):
            paths += [os.path.join(folder, x) for x in folders + files]
            if len(paths) > MAX_FILES:
                raise RuntimeError(f'more than {MAX_FILES} files in {top}')
    found = {}
    for path in paths:
        try:
            found[path] = look(path)
        except FileNotFoundError:   # another test's, gone since the folder was listed
            pass
    return found


def remove(path):
    if os.path.isdir(path) and not os.path.islink(path):
        os.chmod(path, 0o700)
        shutil.rmtree(path)
    elif os.path.lexists(path):
        os.unlink(path)


def restore(old):
    """Puts the test's folders back as they were. A file that nobody may read stays as it is."""
    now = snapshot()
    for path in sorted(set(now) - set(old)):   # a folder comes before what is in it, and goes with it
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
    """Fills the box: the stand-ins for the tools, the trap and what the caller sends on stdin."""
    os.mkdir(in_box('bin'))
    for tool, code in CODES.items():
        real = shutil.which(tool, path=ENV.get('PATH'))
        if real:
            text = STAND_IN
            for word, value in (('@TOOL@', tool), ('@CODE@', str(code)), ('@MADE@', MADE), ('@REAL@', shlex.quote(real))):
                text = text.replace(word, value)
            with open(in_box('bin/' + tool), 'w') as f:
                f.write(text)
            os.chmod(in_box('bin/' + tool), 0o755)
    with open(in_box('trap'), 'w') as f:
        f.write(TRAP)
    with open(in_box('in'), 'wb') as f:
        if not stat.S_ISCHR(os.fstat(0).st_mode):   # neither a terminal nor /dev/null
            shutil.copyfileobj(sys.stdin.buffer, f)


def end(process):
    """Ends what is left of the script. `set -m` gives some of its processes a group of their own, so its session counts."""
    process.kill()
    process.wait()
    for _ in range(5):   # one that is ended here may have started another in the meantime
        left = []
        for pid in map(int, subprocess.check_output(['/bin/ps', '-A', '-o', 'pid=']).split()):
            try:
                if os.getsid(pid) == process.pid:
                    os.kill(pid, signal.SIGKILL)
                    left.append(pid)
            except (ProcessLookupError, PermissionError):
                pass
        if not left:
            break


def start(limit=None, note=False, fail='', nth=0, body=False):
    """Runs the script once, with the nth call of the id in fail failing, and leaves what it printed in the box. Returns
    its status, or None when it took longer than the limit. note makes the stand-ins say how each call ended, and body
    lets the failing one print GitHub's error as JSON."""
    for name in ('log', 'answers', 'failed'):
        if os.path.exists(in_box(name)):
            os.unlink(in_box(name))
    env = dict(ENV, PATH=in_box('bin') + ':' + ENV.get('PATH', ''), BASH_ENV=in_box('trap'), FC_BOX=BOX, FC_PATH=ENV.get('PATH', ''),
               FC_AT='', FC_FAIL=fail, FC_NTH=str(nth), FC_BODY='1' if body else '', FC_NOTE='1' if note else '')
    with open(in_box('in'), 'rb') as i, open(in_box('out'), 'wb') as o, open(in_box('err'), 'wb') as e:
        process = subprocess.Popen([SCRIPT] + ARGS, stdin=i, stdout=o, stderr=e, env=env, start_new_session=True)
        try:
            signal.setitimer(signal.ITIMER_REAL, limit or 0)   # wait(limit) polls, and that costs each run 25 ms
            status = process.wait()
        except TimeoutError:
            return None
        finally:
            signal.setitimer(signal.ITIMER_REAL, 0)
            end(process)
    return status if status >= 0 else 128 - status


def result(status):
    """What the last run gave, as judge() compares it."""
    files = {p: steady(body) for p, (kind, body, _) in snapshot().items() if kind == 'file' and not NO_RESULT.search(p)}
    return Run(status, steady(read('out')), steady(read('err')), files, os.path.exists(in_box('failed')))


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


def shown(text):
    """A call's arguments as the results show them, the same on each machine: without the checkout's folder and with …
    for a temporary one. Both can also stand there by a path that leads through a link."""
    for folder in (ROOT, os.path.abspath(ENV['FAILING_CALLS_ROOT'])):
        text = text.replace(folder + '/', '')
    for folder in (TMP, os.path.abspath(ENV['FAILING_CALLS_TMP'])):
        text = re.sub(re.escape(folder) + r'/(\S*/)?', '…/', text)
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
    """The number of the next try for this call, over all starts of the script. None when it had them all, or when the
    call belongs to another share."""
    call = seen.call
    key = '\t'.join([call.script, call.at, call.via, call.tool, seen.options, seen.answer, str(status)])
    name = hashlib.sha1(key.encode()).hexdigest()
    if int(name, 16) % PARTS != PART - 1:
        return None
    os.makedirs(f'{REPORT}/sites', exist_ok=True)
    for n in range(1, TRIES + 1):
        try:
            open(f'{REPORT}/sites/{name}.{n}', 'x').close()
            return n
        except FileExistsError:
            pass
    return None


def report(call, answer, number, found):
    row = dict(script=call.script, at=call.at, via=call.via, tool=call.tool, call=shown(call.text)[:300], answer=answer)
    row.update({'try': number}, **found)
    with open(f'{REPORT}/rows.{os.getpid()}.jsonl', 'a') as f:
        f.write(json.dumps(row) + '\n')


def fail_each(before, normal):
    """Lets the calls of the normal run fail, one in each run, and puts that run's files back at the end."""
    after = again = None
    try:
        for seen in different_calls():
            number = reserve(seen, normal.status)
            if number is None:
                continue
            if after is None:
                after = snapshot()
            # In every second try gh prints GitHub's error where the answer would be, as it does for a real one.
            body = number % 2 == 0 and seen.call.tool == 'gh' and seen.call.text.startswith('api ')
            fail = functools.partial(run, before, LIMIT, fail=seen.id, nth=seen.nth, body=body)
            failed = fail()
            found = judge(normal, again or normal, failed, seen.call, ANSWERS)
            if found['result'] not in QUIET and again is None:
                again = run(before, 4 * LIMIT)
                if again is None:
                    raise RuntimeError('the second normal run did not end')
                found = judge(normal, again, failed, seen.call, ANSWERS)
            # A red result has to come back.
            if found['result'] in RED and judge(normal, again, fail(), seen.call, ANSWERS)['result'] != found['result']:
                found['result'] = 'unstable'
            report(seen.call, seen.answer, number, found)
    finally:
        if after is not None:
            restore(after)


def check():
    """Runs the script and lets its calls fail. Returns the status and the output of the normal run."""
    problem = None
    try:
        before = snapshot()
    except Exception as e:
        problem = e
    began = time.monotonic()
    status = start(note=True)
    slow, given = time.monotonic() - began > LIMIT, (status, read('out'), read('err'))
    if not problem and not slow:
        try:
            fail_each(before, result(status))
        except Exception as e:
            problem = e
    if problem:
        report(Call(NAME, '', '', '', ''), '', 0, dict(result='error', status=[status, None], normal=[], failed=[], says=repr(problem)))
    return given


def late(*_):
    raise TimeoutError


def stop(number, _):
    for s in SIGNALS:
        signal.signal(s, signal.SIG_IGN)
    sys.exit(128 + number)   # start ends the script on the way out, and fail_each puts the files back


SIGNALS = [s for s in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM) if signal.getsignal(s) != signal.SIG_IGN]
for s in SIGNALS:
    signal.signal(s, stop)
signal.signal(signal.SIGALRM, late)
FOLDERS = test_folders()
BOX = tempfile.mkdtemp(prefix='failing-calls.', dir=TMP)   # beside the runners' folders and in none of them
try:
    prepare()
    status, out, err = check()
finally:
    shutil.rmtree(BOX, ignore_errors=True)
signal.signal(signal.SIGPIPE, signal.SIG_DFL)   # as the script itself when nobody reads its output
sys.stdout.buffer.write(out)
sys.stdout.flush()
sys.stderr.buffer.write(err)
sys.stderr.flush()
os._exit(status)

"""Says what one failed call did to a script: compares the run in which the call failed with a normal run.

judge() gives one of these results:
  wrong          the same status and another result, and no message
  lost-write     the call was a write to GitHub, no other attempt followed, nothing else differs, and no message
  silent-answer  another status that is an answer, and no message
  went-on        as wrong or silent-answer, but with a message
  silent-end     another status that means an error, and no new text at all
  unstable       two normal runs differ in the same place
  hang           the run was stopped after the time limit
  missed         the call wasn't made in this run
  stopped        a status that means an error, the normal one or another, with some new text
  told           another status that means an error, with a message
  same           the same result

An answer that the script prints only on stderr isn't compared: the scripts answer on stdout, in files and with their status.
"""
import functools
import os
import re
from collections import Counter
from typing import Dict, List, NamedTuple, Optional, Set, Tuple

RED = {'wrong', 'lost-write', 'silent-answer'}
QUIET = {'same', 'told', 'stopped', 'missed', 'hang'}   # nothing to hold against the script, so no second look

TOOLS = 'jq|gh|curl|git|ruby'
MADE = 'failing-calls made this call fail'   # what a failing call prints as the tool's error

# The files in which the tests' stand-ins note each call. Only a write in them counts as a result.
LOGS = {'log', 'tokens', 'argv', 'calls'}
# What the model was asked, and how often. That is no result, and a text for the model is no message.
MODEL = re.compile(r'claude\.[a-z]+$|prompt\.txt$')
WRITE = re.compile(r'(^|\s)(POST|PATCH|PUT|DELETE)\b|\s(-f|-F|--field|--raw-field|--input|-d|--data\S*)\b'
                   r'|\b(edit|create|comment|merge|close|delete)\b')

# The words that make a line a message. "fail" and the like are part of the answer in a verdict or in a posted
# record, so they count on stderr only.
WORDS = (r"can't|cannot|couldn't|could not|wouldn't|would not|didn't|did not|not read|unread|not checked|not verified"
         r"|no review|incomplete|no usable|see the error")
MESSAGE = re.compile(WORDS, re.I)
MESSAGE_ON_STDERR = re.compile(WORDS + r"|fail|unexpected|refuse|isn't|not a |not in the shape|unknown|stopped", re.I)
FOREIGN = re.compile(rf': line \d+: |^({TOOLS}|fatal|parse error):')   # an error of bash or of a tool


class Call(NamedTuple):
    script: str
    at: str     # the line that made the call, such as checks:134
    via: str    # the lines that led there, the nearest first
    tool: str
    text: str   # the call's arguments


class Run(NamedTuple):
    status: int
    out: str                # out, err and the files' texts are as steady() gives them
    err: str
    files: Dict[str, str]
    reached: bool           # whether the call that should fail was made
    calls: Dict[str, int]   # how often the script made each call, by asked()


@functools.lru_cache(maxsize=4096)
def steady(raw: bytes) -> str:
    """The text without what differs in each run: dates, times and temporary names."""
    text = re.sub(r'\d{4}-\d\d-\d\d([T ]\d\d:\d\d:\d\dZ?)?', 'T', raw.decode('utf8', 'replace'))
    return re.sub(r'\b[a-z-]*\.[A-Za-z0-9_]{6,10}\b(?=/)|(failing-calls|tmp)\.[A-Za-z0-9_]+', 'X', text)


def asked(tool: str, text: str) -> str:
    """A call as it is the same in each run."""
    return steady(f'{tool} {text}'.encode())


def writes(text: str) -> bool:
    """Whether a call to gh or curl changes something on GitHub."""
    if re.search(r'(-X|--method) GET\b', text) or re.search(r'\bgraphql\b', text) and 'mutation' not in text:
        return False
    return bool(WRITE.search(text))


def blind(line: str) -> str:
    """The line with each number as 0."""
    return re.sub(r'\d+', '0', line)


def more(a: str, b: str, key=str) -> List[str]:
    """The lines that b has and a doesn't, or has more often. Lines with the same key count as equal."""
    left, extra = Counter(map(key, a.split('\n'))), []
    for line in b.split('\n'):
        if left[key(line)]:
            left[key(line)] -= 1
        else:
            extra.append(line)
    return extra


def changes(normal: Run, failed: Run, write: bool) -> Dict[str, Tuple[List[str], List[str]]]:
    """Where the two results differ: a file's path, or '' for stdout, with the lines that only the normal run has and
    those that only the failed one has. The order of a file's lines doesn't count, because two processes may write it."""
    found = {}
    if normal.out != failed.out:
        found[''] = more(failed.out, normal.out), more(normal.out, failed.out)
    for path in sorted(set(normal.files) | set(failed.files)):
        name, a, b = os.path.basename(path), normal.files.get(path), failed.files.get(path)
        if a == b or MODEL.match(name):
            continue
        gone, new = more(b or '', a or ''), more(a or '', b or '')
        if name in LOGS:
            gone, new = [x for x in gone if writes(x)], [x for x in new if writes(x)]
            if write and len(gone) == 1:   # the failed call itself, which never reached the stand-in
                gone = []
        elif None in (a, b) and not gone and not new:   # an empty file
            (new if a is None else gone).append('(the file)')
        if gone or new:
            found[path] = gone, new
    return found


def own(line: str) -> str:
    """The script's own part of a line. The failed tool's error isn't, and neither is a line from bash or another tool."""
    line = re.sub(rf'({TOOLS}): {MADE}', '', line).strip()
    return '' if FOREIGN.search(line) else line


def message(normal: Run, failed: Run, printed: List[str], script: str) -> str:
    """The first line that says something could not be done, or ''. printed holds the new lines outside stderr."""
    # The error trap stops the script where it works. In a $( ) it only prints this, and the script goes on.
    trap = script + ': unexpected failure near line'
    for line in map(own, more(normal.err, failed.err, blind)):
        if MESSAGE_ON_STDERR.search(line) and not line.startswith(trap):
            return line
    # An escaped quote is in JSON inside JSON: a posted record, or a text for the model.
    found = [x for x in map(own, printed) if MESSAGE.search(x) and '\\"' not in x]
    if found:
        known = {blind(x.strip()) for text in (normal.out, normal.err, *normal.files.values()) for x in text.split('\n')}
        for line in found:
            if known.isdisjoint((blind(line), blind(re.sub(r'^[\w.-]+: ', '', line)))):
                return line
    return ''


def judge(normal: Run, again: Run, failed: Optional[Run], call: Call, answers: Set[int]) -> dict:
    """The result of a failed call, with what differs. again is a second normal run, or normal as long as there is none.
    failed is None when that run was stopped. answers are the statuses besides 0 that are an answer."""
    if failed is None or not failed.reached:
        result, status = ('hang', None) if failed is None else ('missed', failed.status)
        return dict(result=result, status=[normal.status, status], normal=[], failed=[], says='')

    write, what = call.tool in ('gh', 'curl') and writes(call.text), asked(call.tool, call.text)
    # Another attempt delivers a write. One that the normal run makes twice too is no other attempt: each may send a
    # text of its own.
    repeated = failed.calls.get(what, 0) > normal.calls.get(what, 0)
    found = changes(normal, failed, write)
    firm = [p for p in found if (again.files.get(p) == normal.files.get(p) if p else again.out == normal.out)]
    printed = found[''][1] if '' in found else []
    says = message(normal, failed, printed + [x for p in firm if p for x in found[p][1]], call.script)
    complaint = any(x.strip() for x in more(normal.err, failed.err))   # any will do, the tool's own too
    answer = failed.status == 0 or failed.status in answers

    if failed.status != normal.status:
        if again.status != normal.status:
            result = 'unstable'
        elif answer:
            result = 'went-on' if says else 'silent-answer'
        elif says:
            result = 'told'
        else:
            result = 'stopped' if complaint or any(x.strip() for x in printed) else 'silent-end'
    elif firm:
        if complaint and not answer:
            result = 'stopped'
        else:
            result = 'went-on' if says else 'wrong'
    elif write and not says and not repeated:
        result = 'lost-write'
    else:
        result = 'unstable' if found else 'same'

    def first(side):
        return [f'{os.path.basename(p)}: {x}' if p else x for p in found for x in found[p][side]][:3]
    return dict(result=result, status=[normal.status, failed.status], normal=first(0), failed=first(1), says=says)

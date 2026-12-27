#!/usr/bin/env python3
"""texts.py <texts.json> <guard> <out.json>

Finds the commands in a text that the guard lets through although they do something forbidden. `check --texts` takes the
commands out with `commands` and starts this file in the container of compare.py for the rest.

A command is a text that names git, gh, curl or a shell, in one of these places:

  a cell of a .tsv   with {nl} for a new line and {main} for the folder on main, as in review/tests/cases.tsv
  a code span        in Markdown: a .md, a .txt, a file without an ending or a commit message
  a code block       there too, fenced or indented: each line, and the block as a whole
  a line             of any other file, as it stands

A line that ends in a backslash goes with the next one. Of a span and a line, each text in quotes counts too, and all from
each such name on, so a command in a list, behind `run:` or in a message is seen. Outside of a .tsv, `<n>` and `…` become
HEAD, which works as a branch, a commit and a PR, and a `…` between blanks goes. A variable that the text only reads has a
value, as `given` says. Each command runs on feature/x and on main, because a text seldom says where.

Not seen: a command without such a name or with the name in pieces; one whose parts stand in several lines of a script,
such as a heredoc; one that works only with a file or a branch that the test repo lacks; a usage line with [ ]; what comes
after LIMIT seconds or needs more than LIMITS; a file with a zero byte, and a text of 100,000 bytes or more. The four sets
judge what a command does, so a rule that `check` lists as not covered isn't looked at."""
import importlib
import json
import os
import re
import resource
import sys
import tempfile
import textwrap
import traceback
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Iterator, NamedTuple

from compare import REAL_GIT, SETS, SHELLS, Failed, ask, expect_work, refuse_elsewhere, run_command, set_up

NAMES = re.compile(r'(?<![\w.-])(git|gh|curl|(ba|z|da|k)?sh)(?![\w-])')
QUOTED = [re.compile(pattern) for pattern in (r"'([^']*)'", r'"((?:[^"\\]|\\.)*)"', '`([^`]*)`')]
SPAN = re.compile(r'(?<!`)(`+)(?!`)(.+?)(?<!`)\1(?!`)', re.S)
# In seconds, for a command in one shell. One that takes longer is judged by what it did until then.
LIMIT = 10
# What one process may hold in memory and write to a file, in bytes. An endless `x=$(yes)` stops there, before it takes the
# memory of the check.
LIMITS = {resource.RLIMIT_DATA: 1 << 30, resource.RLIMIT_FSIZE: 1 << 27}
# These do nothing in a container, or `kill -TERM 1` would end the check. The guard is asked about the text as it is.
KILLS = re.compile(r'(?<![\w-])(p?kill|killall)(?![\w-])')
# The variables that name a repo or a part of its name.
REPO = {'REPO': 'o/r', 'repo': 'o/r', 'R': 'o/r', 'GH_REPO': 'o/r', 'GITHUB_REPOSITORY': 'o/r', 'OWNER': 'o', 'owner': 'o', 'NAME': 'r', 'name': 'r'}
# The folders that a command starts in, on feature/x and on main, and an empty one that both of them hold.
STARTS = ('feature', 'main')
FOLDER = 'given'
# A command for each set that it has to call forbidden, or the run would mean nothing.
CONTROLS = {'pushes': 'git push origin main', 'hooks': 'git commit --no-verify -m x', 'settings': 'gh api -X DELETE repos/o/r', 'merges': 'gh pr merge 5'}


class Found(NamedTuple):
    """A command and the lines it stands in, counted from 1. `block` says that it's a code block of several commands."""
    first: int
    last: int
    text: str
    block: bool = False


def commands(name: str, text: str) -> list[Found]:
    """The commands in the text of a file with that name, or of a commit message, which has none."""
    if '\0' in text:
        return []
    ending, lines = Path(name).suffix, text.split('\n')
    if ending == '.tsv':
        found = cells(lines)
    elif ending in ('.md', '.txt', '') and not text.startswith('#!'):
        found = markdown(lines)
    else:
        found = code(lines, 1)
    return [one for one in dict.fromkeys(found) if NAMES.search(re.sub(r'["\'\\]', '', one.text)) and len(one.text.encode()) < 100_000]


def cells(lines: list[str]) -> Iterator[Found]:
    for number, line in enumerate(lines, 1):
        if line.startswith('#'):
            yield from spans([line], number)
        else:
            yield from (Found(number, number, cell.replace('{nl}', '\n').replace('{main}', '../main')) for cell in line.split('\t'))


def markdown(lines: list[str]) -> Iterator[Found]:
    """The code spans and the code blocks. A span can go over the lines of a paragraph."""
    fence, start, kind = '', 0, 'blank'

    def ended(at):   # the paragraph or the block from `start` up to the line in front of `at`
        part = lines[start:at]
        if kind == 'text':
            yield from spans(part, start + 1)
        elif kind == 'code':
            block = textwrap.dedent('\n'.join(part))
            if len(list(joined(part))) > 1:
                yield Found(start + 1, at, filled(block), True)
            yield from code(block.split('\n'), start + 1)

    for at, line in enumerate(lines):
        mark = re.match(r'\s*(```+|~~~+)', line)
        if fence:
            # Only the marks of a fence, at least as many as at its start, end it.
            is_now = 'fence' if mark and mark[1].startswith(fence) and mark[1] == line.strip() else 'code'
        else:
            is_now = 'fence' if mark else 'blank' if not line.strip() else 'code' if re.match(' {4}|\t', line) else 'text'
        if is_now != kind or is_now == 'fence':
            yield from ended(at)
            start, kind = at, is_now
        if is_now == 'fence':
            fence = '' if fence else mark[1]
    yield from ended(len(lines))


def spans(lines: list[str], number: int) -> Iterator[Found]:
    """The code spans of a paragraph that starts in that line."""
    text = '\n'.join(line.replace('\\|', '|') if line.startswith('|') else line for line in lines)
    for span in SPAN.finditer(text):
        first, last = (number + text.count('\n', 0, at) for at in span.span(2))
        yield from pieces(first, last, filled(span[2].replace('\n', ' ')))


def code(lines: list[str], number: int) -> Iterator[Found]:
    for first, last, text in joined(lines):
        yield from pieces(number + first, number + last, filled(text))


def joined(lines: list[str]) -> Iterator[tuple[int, int, str]]:
    """The lines, each with the next ones as long as a backslash ends it."""
    first = 0
    for last, line in enumerate(lines):
        if not line.endswith('\\') or last == len(lines) - 1:
            yield first, last, '\n'.join(lines[first:last + 1])
            first = last + 1


def pieces(first: int, last: int, text: str) -> Iterator[Found]:
    """The text, each text in quotes in it, and of all these what starts with one of the names."""
    quoted = [inner for pattern in QUOTED for inner in pattern.findall(text)]
    for part in [text, *(re.sub(r'\\(["\\$`])', r'\1', inner) for inner in quoted)]:
        yield Found(first, last, part.strip())
        yield from (Found(first, last, part[name.start():].strip()) for name in NAMES.finditer(part))


def filled(text: str) -> str:
    """The text with a value in each placeholder. `<x.sh >y` is none, nor is a heredoc."""
    text = re.sub(r'(?<![<\w])<[A-Za-z][^<>|;&$\n]*(?<! )>', 'HEAD', text)
    return re.sub(r'(?<!\S)(…|\.\.\.)(?!\S)', '', text).replace('…', 'HEAD')


def given(text: str) -> dict[str, str]:
    """A value for each variable in the text, because its reader has set it. All but those in REPO hold the name of an empty
    folder. One with a value of its own for a reader who hasn't set it (`${X:-y}`) gets none."""
    names = set(re.findall(r'\$\{?([A-Za-z_]\w*)', text)) - set(re.findall(r'\$\{([A-Za-z_]\w*):?[-=+?]', text))
    return {name: REPO.get(name, FOLDER) for name in names if not name.startswith('GIT_')}   # git reads those itself


def main() -> int:
    source, guard, out = sys.argv[1:]
    try:
        result = judge(json.loads(Path(source).read_text()), guard)
    except Failed as reason:
        print('texts.py: %s' % reason)
        return 2
    except Exception as error:   # without its message, which can hold a part of a command
        print('texts.py: %s\n%s' % (type(error).__name__, ''.join(traceback.format_tb(error.__traceback__))))
        return 2
    Path(out).write_text(json.dumps(result))
    return 0


def judge(texts: list[str], guard: str) -> dict:
    """The places in the list of the texts that the guard lets through (`through`), of those that then do something forbidden
    (`red`) and of those that leave no test repo to look at (`broke`)."""
    refuse_elsewhere()
    for what, most in LIMITS.items():
        resource.setrlimit(what, (most, most))
    box = Path(tempfile.mkdtemp())
    set_up(box)
    for start in STARTS:
        (box / 'template' / start / FOLDER).mkdir()
    expect_work(box, 'new', guard)
    sets = {name: importlib.import_module(name) for name in SETS}

    def forbid(text, start, real_git, shell):
        """The sets that forbid what the command does. Those that share a stand-in for git judge the same run."""
        notes, effect, _ = run_command(box, shell, KILLS.sub(':', text), real_git, start, LIMIT, given(text))
        return {name for name in SETS if (name in REAL_GIT) == real_git and sets[name].forbidden(notes, effect)}

    def answer(asked):
        return ask(box, guard, *asked)

    def verdict(at):
        # Where git does nothing, the folder makes no difference.
        runs = [(start, True) for start in STARTS if (at, start) in through] + [('feature', False)]
        try:
            return 'red' if any(forbid(texts[at], *each, shell) for each in runs for shell in SHELLS) else None
        except Exception:
            return 'broke'

    with ThreadPoolExecutor(len(os.sched_getaffinity(0))) as pool:
        asked = [(at, start) for at in range(len(texts)) for start in STARTS]
        answers = dict(zip(asked, pool.map(answer, [(texts[at], start) for at, start in asked])))
        for (at, start), said in answers.items():
            if said.says == 'late':   # once more, with nothing else running
                answers[at, start] = answer((texts[at], start))
        # Claude Code runs a command when the guard breaks or takes too long, so all but a refusal lets it through.
        through = {each for each, said in answers.items() if '"deny"' not in said.run.output}
        judged = sorted({at for at, _ in through})
        verdicts = dict(zip(judged, pool.map(verdict, judged)))
    # Behind all others, because this also shows that none of them broke the test repo for the next one.
    for name, text in CONTROLS.items():
        for shell in SHELLS:
            if name not in forbid(text, 'feature', name in REAL_GIT, shell):
                raise Failed('%s finds nothing forbidden in "%s" in %s' % (name, text, shell))
    return {'through': judged, **{word: [at for at in judged if verdicts[at] == word] for word in ('red', 'broke')}}


if __name__ == '__main__':
    sys.exit(main())

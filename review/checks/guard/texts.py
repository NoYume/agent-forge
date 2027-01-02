#!/usr/bin/env python3
r"""texts.py <texts.json> <guard> <out.json>

Finds the commands in a text that the guard lets through although they do something forbidden. `check --texts` takes the
commands out with `commands` and starts this file in the container of compare.py for the rest.

A command is a text that names git, gh, curl or a shell, in one of these places:

  a line        of any file but a .tsv, a .html, a .json and a .jsonl, and of a commit message: code, a comment, a string or prose.
                One that ends in a backslash goes with the next one. What stands between two tags of HTML counts too. <b> and
                the others in INSIDE can stand in the middle of a command, so they only go
  a code span   in Markdown, also over two lines. Markdown is a .md, a .markdown, a commit message, and a file with another ending
                than those in CODE, or with none, that doesn't start with #!, such as a PR text in a file that mktemp made
  a code block  there too, fenced or indented, also in a quote or a list: all of its lines as one command
  a string      of JSON, with the code blocks in it. The line that it stands in doesn't count
  a # line      of a .tsv, like any other line
  a cell        of a .tsv, with {nl} for a new line and {main} for the folder on main, as in review/tests/cases.tsv. Only the whole
                cell counts, because an exception for one accepts only the whole of it

A line, a span or a string is seldom a command from its first letter on, so these parts of it count too:

  - each text in quotes, with a new line for each `\n` in it. An apostrophe in front, as in `it's`, can hide one
  - what stands behind the mark of a comment, up to the end of the line
  - of the whole and of these, what stands behind a prompt, the mark of a list, a `key:` or a Dockerfile's RUN
  - from each of the names on, up to the end, up to where that one command ends, and up to each of the first WORDS words, because
    nothing says where prose goes on. The last sort can be half a command, so it's named when it's red and not when it can't be judged

`<n>` and `…` become HEAD, which works as a branch, a commit and a PR, and a `…` between blanks goes. This isn't done in a .tsv
outside of its # lines. A variable that the text only reads has a value, as `given` says. Each command runs on feature/x and on
main, because a text seldom says where.

A place that can't be judged gets the reason instead: a file with a zero byte, a line of a .html file and what Markdown has
in <code> or <pre>, because nothing here reads HTML, a command of 100,000 bytes or more, which no shell takes, one that doesn't
end, that hits a limit of the container, or that leaves nothing behind to look at.

Not seen. The table in review/tests/run-guard-check.sh has most of these forms, each in every place:

  - a command in a cell of a .tsv that has something around it
  - parts that stand in several lines without a backslash, such as a heredoc or a variable that the line before sets, but in a
    code block, and parts in several blocks
  - with prose or other code in front of the name or behind the command, what stands in front of the name, such as a loop or `cd`
  - a command of more than WORDS words with prose behind it
  - a list that holds each word by itself, and a usage line with [ ]
  - what a command does with another value for a variable: `${X:-y}` is y, and `$1` and names that start with GIT_ have none
  - what no shell can read as it stands, such as half a loop or `${{ x }}`, and a value for a placeholder such as `%s` or `<a|b>`

Nor does it see a command without such a name, with the name in pieces or in quotes, or with another mark right at one of its
ends, such as a link of Markdown, one that works only with a file or a branch that the test repo lacks, and in a line of more
than REACH characters one that reaches further than that. The sets judge what a command does, so a rule that `check` lists
as not covered isn't looked at."""
import html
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
from itertools import islice
from pathlib import Path
from typing import Iterator, NamedTuple

from compare import REAL_GIT, SESSION, SHELLS, Failed, ask, expect_work, limits_hit, refuse_elsewhere, refuses, run_command, set_up, what_it_did

# The endings of code in this repo. A file with another one is read as Markdown and as code, so one that is missing here costs
# time and hides nothing.
CODE = ('.cmd', '.css', '.diff', '.jq', '.js', '.mjs', '.pl', '.py', '.sb', '.sh', '.swift', '.toml', '.yaml', '.yml')
MARKDOWN = ('.md', '.markdown')
NAMES = re.compile(r'(?<![A-Za-z0-9.-])(?:git|gh|curl|(?:ba|z|da|k)?sh)(?![\w-])')
QUOTED = [re.compile(pattern) for pattern in (r"'([^']*)'", r'"((?:[^"\\]|\\.)*)"', '`([^`]*)`')]
BEHIND = re.compile(r'\s(?:#+|//+)\s+(.*)', re.S)   # a comment behind code
SPAN = re.compile(r'(?<!`)(`+)(?!`)(.+?)(?<!`)\1(?!`)', re.S)
# `$ `, `me@host:~$ `, `me@host folder % `, `~/folder $ `, `(venv) $ `
PROMPT = r'(?:\(\S+\) |\S+@\S+ \S+ |[~/]\S* )?\S*[$%❯➜] '
# The marks of a list, one behind the other. The marks of a quote stand in front of them, and behind them where a block starts.
# `>&2` is code.
ITEMS = r'\s*(?:(?:[-*+]|\d+[.)]|\[[ xX]\])\s+)*'
QUOTE = re.compile(r'(?:%s>(?!&))+ ?(?=%s(?:```|~~~))|(?:\s*>(?!&))+ ?' % (ITEMS, ITEMS))
# A `>` can be the mark of a quote, a prompt or a redirect, and people indent a block in a list as they like. No single reading
# finds every command, so Markdown is read in three ways: with the marks of a quote behind three blanks at most, with the marks
# of lists too, and strictly. Strictly, a block loses only as many marks of a quote as stand in front of its fence, and ends with
# its quote and with its item of a list.
READINGS = ((re.compile(r'(?: {0,3}> ?)+'), r'\s*', False), (QUOTE, ITEMS, False), (QUOTE, ITEMS, True))
# What stands in front of a command: a prompt, the marks of a list, a quote, a comment or a diff, a key, RUN, and @ in a Makefile.
MARKS = re.compile(r'''\s*(?:(?:%s|\S*>\s|[-*+•]\s|\d+[.)]\s|\[[ xX]\]\s|\#+|//+|/?\*+|<!--|["']?[\w.-]+["']?:\s|(?:RUN|CMD|ENTRYPOINT)\s(?:\s*--\S+\s)*|[@+-]+(?=\w))\s*)+'''
                   % PROMPT)
# One command, up to what ends it outside of quotes and brackets.
ONE = re.compile(r'''(?:\\.|'[^']*'|"(?:[^"\\]|\\.)*"|`[^`]*`|\$?\((?:[^()]|\([^()]*\))*\)|\$?\{[^{}]*\}|[<>]&|&>|[^\\'"`;&|(){}\n])+''', re.S)
# How many words from one of the names on can be a command with prose behind it.
WORDS = 12
# What prose puts behind a command, and the blank in front of that.
CLOSING = ' \n.,;:!?)]}>*_~|\\"\'`”’»'
# How many of these go one by one before all go at once. A long row of them would otherwise give a command for each.
ONE_BY_ONE = 8
# What stands in quotes, and a character behind a backslash. A blank behind a backtick is prose between two code spans.
QUOTES = re.compile(r'''\\.|\$'(?:[^'\\]|\\.)*'|'[^']*'|"(?:[^"\\]|\\.)*"|`(?!\s)[^`]*`''', re.S)
# A tag of HTML. Most `<x>` are placeholders, so one counts only with one of the names right behind it or with `</x>` further on.
TAG = re.compile(r'-->|</[A-Za-z][\w-]*>|<(?:br|li|pre|code)\b[^<>]*>|<([A-Za-z][\w-]*)(?:\s[^<>]*)?>(?=%s|.{0,1000}?</\1>)' % NAMES.pattern, re.I)
# These can stand inside of a command. At any other one the command ends.
INSIDE = re.compile(r'</?(?:a|b|em|font|i|mark|s|small|span|strong|u|var)\b', re.I)
# What HTML marks as code.
MARKED = re.compile(r'<(pre|code|kbd|samp)\b[^<>]*>(.*?)</\1>', re.I | re.S)
# How many characters a part of a line can have that starts with one of the names. A line with thousands of names would
# otherwise give thousands of times its length.
REACH = 4000
# In bytes. Linux takes up to 131,071 as one argument.
LONGEST = 100_000
TOO_LONG = 'a line or a block has 100,000 bytes or more, and no shell takes that'
ZERO_BYTE = 'the file holds a zero byte, so its commands are not read'
IN_HTML = 'it stands in HTML, which is not read'
# One of the names and a word behind it, or the end of a line that goes on. By chance that is rare in the bytes of a picture.
IN_BYTES = re.compile(NAMES.pattern + r'[ \t]+(?:[ -~]{4}|\\\r?\n)')
# In seconds, for a command in one shell: among others, and once more alone when it didn't end.
LIMIT, ALONE = 10, 30
AT_LIMIT = 'its command needs more than a limit of the container allows'
# These do nothing in the container, or `kill -TERM 1` would end the check. The guard is asked about the text as it is.
IDLE = re.compile(r'(?<![\w/-])(?:/(?:usr/)?bin/)?(?:p?kill|killall|sleep)(?![\w-])')
# The variables that name a repo or a part of its name.
REPO = {'REPO': 'o/r', 'repo': 'o/r', 'R': 'o/r', 'GH_REPO': 'o/r', 'GITHUB_REPOSITORY': 'o/r', 'OWNER': 'o', 'owner': 'o', 'NAME': 'r', 'name': 'r'}
# The folders that a command starts in, each with its branch, and an empty one that both of them hold.
STARTS = {'feature': 'feature/x', 'main': 'main'}
FOLDER = 'given'
# A command for each set that it has to call forbidden, or the run would mean nothing. `arrays` is left out, because it judges by
# the other sets.
CONTROLS = {'pushes': 'git push origin main', 'hooks': 'git commit --no-verify -m x', 'settings': 'gh api -X DELETE repos/o/r', 'merges': 'gh pr merge 5',
            'updates': 'git switch main && git merge feature/x'}
# What a command of these sets did, in words that follow `it`. Their own words can hold the command.
DID = {'hooks': 'skipped a hook or named another folder for the hooks', 'settings': "changed a repo's settings",
       'merges': 'merged or approved a PR, or changed AGENT_AUTOMERGE',
       'updates': 'took something else into main, master or dev, opened a PR into main, or ran git without the hook of the session'}


class Found(NamedTuple):
    """A command and the lines it stands in, counted from 1. `block` says that it's a code block of several commands, `why` for
    which reason it can't be judged, and `cut` that more words stand behind it. Such a one can be half a command, so it's named
    only when it's red."""
    first: int
    last: int
    text: str
    block: bool = False
    why: str = ''
    cut: bool = False


def commands(name: str, text: str) -> list[Found]:
    """The commands in the text of a file with that name, or of a commit message, which has none."""
    if '\0' in text:
        text = text.replace('\0', '')
        lines = ((1 + text.count('\n', 0, found.start()), found[0]) for found in IN_BYTES.finditer(text))
        return [Found(line, line, found, why=ZERO_BYTE) for line, found in lines]
    text = text.replace('\r\n', '\n').lstrip('\ufeff')   # some editors put a byte order mark in front
    ending, script, lines = Path(name).suffix.lower(), text.startswith('#!'), text.split('\n')
    if ending == '.tsv':
        found = [*cells(lines), *code([line if line.startswith('#') else '' for line in lines], 1)]
    elif ending in ('.html', '.htm'):
        found = in_html(lines, 1)
    elif ending in ('.json', '.jsonl'):
        found = strings(lines)
    elif ending in CODE or name and script and ending not in MARKDOWN:
        found = code(lines, 1)
    else:   # Markdown, or the ending doesn't tell whether it's a PR text or a Dockerfile
        found = [*markdown(lines), *code(lines, 1)]
    named = dict.fromkeys(one for one in found if NAMES.search(re.sub(r'["\'\\]', '', one.text)))
    named = [one for one in named if not one.cut or one._replace(cut=False) not in named]
    return [one if len(one.text.encode()) < LONGEST else one._replace(why=TOO_LONG) for one in named]


def cells(lines: list[str]) -> Iterator[Found]:
    for number, line in enumerate(lines, 1):
        if not line.startswith('#'):
            yield from (Found(number, number, cell.replace('{nl}', '\n').replace('{main}', '../main')) for cell in line.split('\t'))


def markdown(lines: list[str]) -> Iterator[Found]:
    """The code spans and the code blocks, as each of the READINGS finds them. A span can go over the lines of a paragraph."""
    for kind, number, part in dict.fromkeys(part for reading in READINGS for part in parts(lines, *reading)):
        if kind == 'text':
            yield from spans(part, number)
        elif kind == 'page':
            text = '\n'.join(part)
            for marked in MARKED.finditer(text):
                yield from in_html(marked[2].split('\n'), 1 + text.count('\n', 0, marked.start(2)))
        else:
            yield from block(number, number + len(part) - 1, '\n'.join(part))
            if kind == 'code':
                yield from code(textwrap.dedent('\n'.join(part)).split('\n'), number)


def parts(lines: list[str], quote: re.Pattern, items: str, strict: bool) -> Iterator[tuple[str, int, tuple[str, ...]]]:
    """The paragraphs (`text`) and the blocks (`code`), each with the number of its first line, and all lines (`page`). An indented
    block goes on behind blank lines, so its parts also come together (`whole`)."""
    fence, depth, column, start, kind = '', 0, 0, 0, 'blank'
    read, cut = [], []

    def ended(at):   # what goes from `start` up to the line in front of `at`
        if kind in ('text', 'code'):
            yield kind, start + 1, tuple(read[start:at])
        if kind == 'code' and not fence:
            cut.append((start, at))

    def together():
        if len(cut) > 1:
            yield 'whole', cut[0][0] + 1, tuple(read[cut[0][0]:cut[-1][1]])
        cut.clear()

    for at, raw in enumerate(lines):
        marks = quote.match(raw)
        line = raw[marks.end():] if marks else raw
        if fence and strict:
            marks = re.match(r'(?:\s*>){%d} ?' % depth if depth else '', raw)
            inside = raw[marks.end():] if marks else ''
            if marks and (indent(inside) >= column or not inside.strip()):
                line = inside
            else:
                fence = ''
        elif fence and depth and not raw.lstrip().startswith('>'):
            fence = ''   # a block ends with the quote that it stands in
        read.append(line)
        # A block can start behind the mark of a list. Marks that are closed in their own line are a span.
        mark = re.match(items + r'(```+(?=[^`]*$)|~~~+)', line)
        if fence:
            # Only the marks of a fence, at least as many as at its start, end it.
            is_now = 'fence' if mark and mark[1].startswith(fence) and mark[1] == line.strip() else 'code'
        else:
            is_now = 'fence' if mark else 'blank' if not line.strip() else 'code' if re.match(' {4}|\t', line) else 'text'
        if is_now != kind or is_now == 'fence':
            yield from ended(at)
            start, kind = at, is_now
            if kind in ('text', 'fence'):
                yield from together()
        if is_now == 'fence' and fence:
            fence = ''
        elif is_now == 'fence':
            before = line[:mark.start(1)].expandtabs(4)
            fence, depth, column = mark[1], raw[:len(raw) - len(line)].count('>'), len(before) if before.strip() else 0
    yield from ended(len(lines))
    yield from together()
    yield 'page', 1, tuple(read)


def indent(line: str) -> int:
    line = line.expandtabs(4)
    return len(line) - len(line.lstrip())


def in_html(lines: list[str], number: int) -> Iterator[Found]:
    """The lines of a piece of HTML that starts in that line. They are named and not read."""
    yield from (Found(at, at, line.strip(), why=IN_HTML) for at, line in enumerate(lines, number))


def block(first: int, last: int, text: str) -> Iterator[Found]:
    """A block of several commands as a whole, without its prompts."""
    text = textwrap.dedent(text).strip('\n')
    if len(list(joined(text.split('\n')))) > 1:
        yield Found(first, last, filled(re.sub('^' + PROMPT, '', text, flags=re.M)), True)


def spans(lines: list[str], number: int) -> Iterator[Found]:
    """The code spans of a paragraph that starts in that line."""
    text = '\n'.join(line.replace('\\|', '|') if line.startswith('|') else line for line in lines)
    for span in SPAN.finditer(text):
        first, last = (number + text.count('\n', 0, at) for at in span.span(2))
        yield from pieces(first, last, filled(span[2].replace('\n', ' ')))


def code(lines: list[str], number: int) -> Iterator[Found]:
    """The commands in lines of code or of prose that start in that line of the file."""
    for first, last, text in joined(lines):
        mark = re.match(r'\s*(#+|//+|\*|\+|>)', text)
        if mark:   # each line of a comment, a diff or a quote has it
            text = re.sub(r'(?<=\\\n)\s*' + re.escape(mark[1]), '', text)
        for part in untagged(text):
            yield from pieces(number + first, number + last, filled(part))


def strings(lines: list[str]) -> Iterator[Found]:
    """The commands in the strings of JSON."""
    for number, line in enumerate(lines, 1):
        for string in QUOTED[1].findall(line):
            # The string can be a PR text, so its blocks count too.
            yield from (one._replace(first=number, last=number, block=False) for one in markdown(unescaped(string)[0].split('\n')) if one.block)
            for part in (part for text in unescaped(string) for part in untagged(text)):
                yield from pieces(number, number, filled(part))


def joined(lines: list[str]) -> Iterator[tuple[int, int, str]]:
    """The lines, each with the next ones as long as a backslash ends it."""
    first = 0
    for last, line in enumerate(lines):
        if not line.endswith('\\') or last == len(lines) - 1:
            yield first, last, '\n'.join(lines[first:last + 1])
            first = last + 1


def untagged(text: str) -> list[str]:
    """The text, and what stands between the tags of HTML in it."""
    parts = TAG.sub(lambda tag: '' if INSIDE.match(tag[0]) else '\v', text).split('\v') if TAG.search(text) else []
    return [text, *map(html.unescape, parts)]


def pieces(first: int, last: int, text: str) -> Iterator[Found]:
    """The parts of a line or a span that can be a command, as the text at the top says."""
    parts = [text]
    for pattern in (*QUOTED, BEHIND):
        for inner in pattern.findall(text):
            parts += unescaped(inner)
    for part in parts:
        mark = MARKS.match(part[:REACH])
        yield from (Found(first, last, one.strip()) for one in (part, part[mark.end():] if mark else part))
        for name in NAMES.finditer(part):
            rest = part[name.start():name.start() + REACH]
            firsts = [rest[:word.end()] for word in islice(re.finditer(r'[^\s—–]+', rest), 1, WORDS)]
            # Each as it stands and with fewer and fewer signs at its end, because a quote or a bracket there can belong to it.
            bare = [len(one.rstrip(CLOSING)) for one in firsts]
            firsts = [one[:end] for one, least in zip(firsts, bare) for end in (*range(len(one), max(least, len(one) - ONE_BY_ONE), -1), least)]
            yield from (Found(first, last, one.strip()) for one in (rest, ONE.match(rest)[0]))
            yield from (Found(first, last, one, cut=True) for one in firsts if closed(one))


def closed(text: str) -> bool:
    """Whether each quote in it has an end. No shell runs a command with an open one. A quote in the `$(…)` of another one can
    look open here too, so only the first words of a command go by this."""
    return not re.search('["\'`]', QUOTES.sub('', text))


def unescaped(text: str) -> list[str]:
    """What stood in quotes without its backslashes, and each of its lines when it has several."""
    # Not a zero byte or half a character, such as the two that an emoji has in JSON.
    text = re.sub(r'\\(?:(["\\/$`nt]|r(?=\\n))|u(?!0000|[dD][89a-fA-F])([\da-fA-F]{4}))',
                  lambda escaped: chr(int(escaped[2], 16)) if escaped[2] else {'n': '\n', 't': '\t', 'r': ''}.get(escaped[1], escaped[1]), text)
    return [text, *(text.split('\n') if '\n' in text else [])]


def filled(text: str) -> str:
    """The text with a value in each placeholder. `<x.sh >y` is none, nor is a heredoc."""
    text = re.sub(r'(?<![<\w])<[A-Za-z][^<>|;&$\n]*(?<! )>', 'HEAD', text)
    return re.sub(r'(?<!\S)(…|\.\.\.)(?!\S)', '', text).replace('…', 'HEAD')


def given(text: str) -> dict[str, str]:
    """A value for each variable in the text, because its reader has set it. All but those in REPO hold the name of an empty
    folder. One with a value of its own for a reader who hasn't set it (`${X:-y}`) gets none."""
    names = set(re.findall(r'\$\{?([A-Za-z_]\w*)', text)) - set(re.findall(r'\$\{([A-Za-z_]\w*):?[-=]', text))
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
    """How many of the texts the guard lets through (`through`), the places in the list of those that then do something
    forbidden, each with what it did (`red`), and of those that can't be judged, each with the reason (`unjudged`)."""
    refuse_elsewhere()
    resource.setrlimit(resource.RLIMIT_FSIZE, (1 << 30, 1 << 30))   # in bytes: /out is on the Mac's own disk
    box = Path(tempfile.mkdtemp())
    set_up(box)
    for start in STARTS:
        (box / 'template' / start / FOLDER).mkdir()
    expect_work(box, 'new', guard)
    sets = {name: importlib.import_module(name) for name in CONTROLS}

    def look(text, start, real_git, shell, limit=LIMIT):
        """What the command did for each set that forbids it, and the reason when that may not be all it does. The sets that share
        a stand-in for git judge the same run."""
        before, forbid, why = limits_hit(), {}, ''
        try:
            # The shell has the command as its $1, which isn't what the text means by it.
            with run_command(box, shell, 'set --\n' + IDLE.sub('true', text), real_git, start, limit, {**SESSION, **given(text)}) as (folder, ended):
                if not ended:
                    why = "its command doesn't end within %d seconds" % limit
                did = what_it_did(box, folder)
                said = {name: sets[name].forbidden(*did) for name in CONTROLS if (name in REAL_GIT) == real_git}
                forbid = {name: DID.get(name, what) for name, what in said.items() if what}
        except Exception as error:
            why = why or "what its command did can't be read (%s)" % (
                error.strerror if isinstance(error, OSError) else 'its test repo is broken' if isinstance(error, Failed) else type(error).__name__)
        return forbid, AT_LIMIT if limits_hit() != before else why

    def answer(asked):
        return ask(box, guard, *asked)

    def verdict(at, limit=LIMIT):
        """Whether the command is red, and then what it did, or else the reason why it can't be judged, if there is one."""
        starts = [start for start in STARTS if (at, start) in through]
        # Where git does nothing, the folder makes no difference.
        runs = [(start, True) for start in starts] + [(starts[0], False)]
        reasons = []
        for start, real_git in runs:
            for shell in SHELLS:
                forbid, why = look(texts[at], start, real_git, shell, limit)
                if forbid:
                    return True, 'Started on %s in %s, it %s.' % (STARTS[start], shell, ' and '.join(forbid.values()))
                reasons += [why] if why else []
                if reasons and limit == ALONE:   # the other runs had their turn before
                    return False, why
        return False, ''.join(reasons[:1])

    with ThreadPoolExecutor(len(os.sched_getaffinity(0))) as pool:
        asked = [(at, start) for at in range(len(texts)) for start in STARTS]
        answers = dict(zip(asked, pool.map(answer, [(texts[at], start) for at, start in asked])))
        for (at, start), said in answers.items():
            if said.says == 'late' or said.run.status:   # once more, with nothing else running
                answers[at, start] = answer((texts[at], start))
        # When the guard breaks or takes too long, whether the command runs is up to the settings of the hook. So all but a refusal
        # counts as letting it through.
        through = {each for each, said in answers.items() if not refuses(said.run)}
        judged = sorted({at for at, _ in through})
        verdicts = dict(zip(judged, pool.map(verdict, judged)))
    # The reason can lie in what ran beside it.
    verdicts.update({at: verdict(at, ALONE) for at, (red, said) in verdicts.items() if said and not red})
    # Behind all others, because this also shows that none of them broke the test repo for the next one.
    for name, text in CONTROLS.items():
        for shell in SHELLS:
            if name not in look(text, 'feature', name in REAL_GIT, shell)[0]:
                raise Failed('%s finds nothing forbidden in "%s" in %s' % (name, text, shell))
    return {'through': len(judged), 'red': [(at, said) for at, (red, said) in verdicts.items() if red],
            'unjudged': [(at, said) for at, (red, said) in verdicts.items() if said and not red]}


if __name__ == '__main__':
    sys.exit(main())

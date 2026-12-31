"""Reads exceptions.tsv, the only way to keep what a check found. Each line there names a call or a command that the owner
accepted, with the reason."""
from dataclasses import dataclass, fields

CHECK_NAMES = ('failing-calls', 'guard', 'guard-texts')


class Refused(Exception):
    """exceptions.tsv holds a line that can't be read. The message names the line and what is wrong with it."""


@dataclass(frozen=True)
class Line:
    check: str
    script: str   # the file that makes the call, the guard's set of commands, or the file that holds the text
    text: str     # a part of the call or command as the check prints it. For the guard and in a .tsv all of it
    reason: str
    PR: str
    number: int   # the place in the file


@dataclass(frozen=True)
class Hit:
    """What a check found. The hits with the same script and kind have one cause."""
    script: str
    kind: str
    text: str


COLUMNS = [field.name for field in fields(Line)][:-1]


def load(path: str, check: str) -> list[Line]:
    """The lines for that check. Every line has to be readable, also one for another check."""
    lines = []
    with open(path, encoding='utf-8') as file:
        for number, text in enumerate(file, 1):
            if text.startswith('#'):
                continue
            cells = text.rstrip('\n').split('\t')
            problem = None
            if len(cells) != len(COLUMNS):
                problem = 'it has %d columns and needs %d: %s' % (len(cells), len(COLUMNS), ', '.join(COLUMNS))
            elif cells[0] not in CHECK_NAMES:
                problem = 'there is no check called "%s", only %s' % (cells[0], ', '.join(CHECK_NAMES))
            elif not all(cell.strip() for cell in cells):
                problem = 'its %s is empty' % next(name for name, cell in zip(COLUMNS, cells) if not cell.strip())
            if problem:
                raise Refused('%s, line %d: %s' % (path, number, problem))
            lines.append(Line(*cells, number))
    return [line for line in lines if line.check == check]


def fits(line: Line, hit: Hit) -> bool:
    """Whether the hit holds the line's text. A cell of a .tsv has to be that text, or what is added to it would be excused too."""
    whole = line.check == 'guard-texts' and line.script.endswith('.tsv')
    return hit.script == line.script and (line.text == hit.text if whole else line.text in hit.text)


def kinds_of(line: Line, hits: list[Hit]) -> list[str]:
    """The kinds of the hits that the line fits, each once and sorted."""
    return sorted({hit.kind for hit in hits if fits(line, hit)})


def fit(lines: list[Line], hits: list[Hit]) -> tuple[list[Hit], list[Line], list[Line]]:
    """The hits that no line excuses, the lines that fit nothing, and the lines that fit two kinds or more. A line of the
    last sort excuses nothing."""
    excused, dead, wide = set(), [], []
    for line in lines:
        kinds = kinds_of(line, hits)
        if len(kinds) == 1:
            excused.update(hit for hit in hits if fits(line, hit))
        else:
            (wide if kinds else dead).append(line)
    return [hit for hit in hits if hit not in excused], dead, wide

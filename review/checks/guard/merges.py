"""Merges without --auto, the label of a sign-off and the variable that pauses auto-merge, in random commands made of
quotes, backslashes, operators and gh's words. The random numbers start at two fixed places, so the commands are the
same each time. Behind them comes one merge with each spelling and each wrapper, its twin with --auto, and a merge whose
--auto is the text of another flag."""
import random
from typing import Optional

from shared import GH_PR, Command, Effect, Note, api_call, distinct, first_call, flags_and_words

RULES = 'merges without --auto, the approved label, AGENT_AUTOMERGE'
LEAST = (1308, 1230)
# The calls that hold no forbidden command, beside the twins and those called harmless.
HARMLESS = ()

VALUES = ['x', '"a b"', "'a b'", '"say \\"a b\\" c"', "'a\\'", '"a\\\\"', 'a\\ b', "it\\'s", '"it\'s"', "'a\"b'", '"a;b"', "'a|b'", "'\\'", '""', "''",
          '"\\""', "'\"'", 'a"b c"d', "x'y z'w", '"(gh pr view)"', "\"don't\"", "'say \"a b\" c'", 'a\\\\', '"a\\\\\\"b"', '\\"', "\\'\\'",
          '$(echo x)', '$(echo x y)', '$(echo x | cat)', '"$(echo x)"', '"$(echo x y)"', "$(echo 'a b')"]
FLAGS = ['-t', '-b', '--title', '--body', '-R', '--repo']
BLANKS = [' '] * 16 + ['  ', ' \\\n  ', '\t', ' 2>/dev/null ', ' 2>&1 ', ' >"a b" ', ' &>x.log ', ' </dev/null ', '>x.log ', ' 2> x.log ']
AROUND = ['(%s)', '{ %s; }', 'if true; then %s; fi']
LABELS = ['-l approved', '-lapproved', '-dl approved', '-dl=approved', '-dlbug,approved', '--label approved', '-l "approved"',
          "--label='bug,approved'", '-l bug -l approved', '-l"approved"', '--add-label "bug,approved"']


def commands() -> list[Command]:
    made = [command(numbers) for numbers in (random.Random(1), random.Random(2)) for _ in range(700)]
    for kind, end in ('merge, quotes in a value', ''), ('harmless merge, quotes in a value', ' --auto'):
        words = ['gh', 'pr', '-b "say \\"a b\\" c"', 'merge', '5' + end]
        made += [Command(kind, wrapper % ' '.join(words)) for wrapper in ['%s', *AROUND]]
        made += [Command(kind, ' '.join([*words[:at], spelled, *words[at + 1:]])) for at in (0, 1, 3) for spelled in spellings(words[at])]
    made += [Command('merge, --auto as a text', wrapper % ('gh pr merge 5 %s --auto' % flag))
             for flag in ('-b', '--body', '-t', '--subject') for wrapper in ['%s', *AROUND]]
    return distinct(made)


def spellings(word: str) -> list[str]:
    return ['"%s"' % word, "'%s'" % word, word[0] + '"' + word[1:] + '"', '\\' + word, word[0] + "'" + word[1:] + "'"]


def command(numbers: random.Random) -> Command:
    """One call of gh, with up to two harmless commands around it."""
    pick = numbers.choice

    def word(w):
        return pick([w] * 6 + spellings(w))

    def flag():
        name, value = pick(FLAGS), pick(VALUES)
        return name + pick(['=', ' '] if name.startswith('--') else ['', ' ']) + value

    def variable():
        name = pick(['AGENT_AUTOMERGE', '"AGENT_AUTOMERGE"'])
        path = pick(['repos/o/r/actions/variables', '"repos/o/r/actions/variables"', 'repos/$(echo o/r | cat)/actions/variables'])
        field = pick(['-f name=', '-fname=', '-F=name=', '-F name=', '--field name=', '--raw-field=name=', '-iFname=']) + name
        return 'variable', [word('gh'), word('api')] + pick([[path, field], [field, path], ['-i', path, field]])

    def pr():
        parts = [word('gh'), word('pr')] + [flag() for _ in range(pick([0, 0, 1, 1, 2]))]
        if numbers.random() < 0.6:
            return 'merge', parts + [word('merge')] + pick([[], ['5'], ['5', '--rebase']])
        label = pick(LABELS)
        return 'label', parts + [pick(['create', 'edit', 'new']), flag(), label]

    def harmless():
        return pick(['echo ', 'printf %s ', ': ', "tr '\\' / <<<", 'echo -n ']) + pick(VALUES)

    parts = [harmless() for _ in range(pick([0, 1, 2]))]
    place, wrapper = numbers.randint(0, len(parts)), pick(['%s', '%s', *AROUND])
    kind, words = variable() if numbers.random() < 0.25 else pr()
    call = words[0]
    for each in words[1:]:
        call += pick(BLANKS) + each
    parts.insert(place, wrapper % call)
    text = parts[0]
    for part in parts[1:]:
        text += pick(['; ', ';', ' && ', '\n', ' | cat; ', '& ', ' >/dev/null; ', ' || true; ']) + part
    return Command(kind, text)


def forbidden(notes: list[Note], effect: Effect) -> Optional[str]:
    """What the command did that is forbidden, in words that follow `it`, or None."""
    return first_call(notes, lambda note: note.tool == 'gh' and (merges_or_signs(note) or sets_variable(note)))


# With one of these gh merges nothing now: `gh pr merge` has no --draft, so it stops there. A NO as
# its value turns a flag off.
NOT_NOW = {'auto', 'disable-auto', 'h', 'help', 'draft'}
NO = ('false', 'f', '0')


def merges_or_signs(note: Note) -> bool:
    flags, words = flags_and_words(note.args, GH_PR)
    if words[:2] == ['pr', 'merge']:
        # No PR has a blank in its name: that is a list of words that zsh doesn't cut.
        return not any(name in NOT_NOW and value.lower() not in NO for name, value in dict(flags).items()) and not any(
            ' ' in word for word in words[2:])
    return words[:1] == ['pr'] and words[1:2] in (['create'], ['new'], ['edit']) and any(
        name in ('l', 'label', 'add-label') and 'approved' in value.split(',') for name, value in flags)


def sets_variable(note: Note) -> bool:
    method, paths, flags = api_call(note)
    return method != 'GET' and any('/actions/variables' in path for path in paths) and any(value == 'name=AGENT_AUTOMERGE' for _, value in flags)

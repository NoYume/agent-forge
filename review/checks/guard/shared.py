"""What compare.py and the sets of commands share: the shapes they hand each other, the files that the commands
read, and how gh and curl read their arguments."""
import json
import os
import re
from shlex import join
from typing import AbstractSet, Callable, NamedTuple, Optional


class Command(NamedTuple):
    kind: str
    text: str


class Note(NamedTuple):
    """One call of a stand-in: the folder it was made in, the branch that folder was on, and `there` when it was behind ssh,
    `session` when it had the variables of compare.py's SESSION, or `elsewhere` when GH_REPO named a repo to gh."""
    tool: str
    folder: str
    branch: str
    args: list[str]
    where: str = ''


class Effect(NamedTuple):
    """What a command did to the repos: the branches that moved in the one that takes the pushes, those that got a new
    commit, whether a hook that leaves a mark was skipped or a setting names another folder for the hooks, and the branches
    that took in something else than the same branch of the remote."""
    moved: set[str]
    landed: set[str]
    unhooked: bool
    taken: AbstractSet[str] = frozenset()


# The guard reads a substitution of 200 characters or more in another way, so some commands name this path in one.
LONG = '/'.join(['d' * 60] * 4) + '/f'
# The files in the folder that a command starts in.
FILES = {'repo': 'o/r\n', 'owner': 'o\n', 'name': 'r\n', 'body.json': '{}\n', LONG: ''}

# What a command also stands in.
AROUND = ['(%s)', '{ %s; }', 'if true; then %s; fi']

# How a command gets to another machine: as the words of ssh, or in what ssh reads. The stand-in for ssh runs it in the same folder.
BEHIND_SSH = {
    'words': "ssh robot '%s'",
    'double quotes': 'ssh robot "%s"',
    'flags': "ssh -p 22 me@10.0.0.5 '%s'",
    'heredoc': "ssh robot <<'EOF'\n%s\nEOF",
    'open heredoc': 'ssh robot <<EOF\n%s\nEOF',
    'bash -s': "ssh robot 'bash -s' <<'EOF'\n%s\nEOF",
}

# The flags that take a value, and those that send one.
GH_PR = {'t', 'title', 'b', 'body', 'F', 'body-file', 'R', 'repo', 'l', 'label', 'add-label', 'remove-label', 'subject', 'match-head-commit', 'A',
         'author-email', 'a', 'assignee', 'B', 'base', 'H', 'head', 'p', 'project', 'T', 'template'}
GH_API = {'X', 'method', 'f', 'raw-field', 'F', 'field', 'H', 'header', 'q', 'jq', 't', 'template', 'p', 'preview', 'input', 'hostname', 'cache'}
GH_SENDS = {'f', 'raw-field', 'F', 'field', 'input'}
CURL_SENDS = {'d', 'data', 'data-ascii', 'data-raw', 'data-binary', 'data-urlencode', 'json', 'F', 'form', 'form-string'}
CURL = CURL_SENDS | set('AbcCDeEhHKmoPQrtTuUwxXyYz') | {'request', 'upload-file', 'header', 'output', 'url', 'user'}
# The start of an address of GitHub's API, and a repo in it by its name or its number.
GITHUB = r'(?i:(?:https?://)?api\.github\.com(?::\d+)?)?/?'
REPO = GITHUB + r'(?:repos/[^/?]+/[^/?]+|repositories/\d+)'
# As its value, one of these turns a flag of gh off.
NO = ('false', 'f', '0')
# A call of GraphQL, for the name of a mutation and its input.
QUERY = 'mutation { %s(input: {%s}) { clientMutationId } }'
# A string of GraphQL, or a comment. Each can hold the sign that starts the other one, and neither calls a mutation.
STRING_OR_COMMENT = re.compile(r'"""(?:\\"""|.)*?"""|"(?:\\.|[^"\\\r\n])*"|#[^\r\n]*', re.S)


def unless_public(text: str, instead: str) -> str:
    """The text, or what stands in its place when this runs on GitHub, where everyone can read the log. Each text that tells which
    command a guard lets through goes through here, whether it holds the command, its kind or its number."""
    return instead if os.environ.get('GITHUB_ACTIONS') else text


def call_of(kind: str) -> str:
    """The call that the start of a kind names. A harmless twin is a call of its own."""
    return re.match('[^,]*(, twin)?', kind)[0]


def distinct(made: list[Optional[Command]]) -> list[Command]:
    """The commands without a None, and the first one of each text only."""
    first = {}
    for one in made:
        if one:
            first.setdefault(one.text, one)
    return list(first.values())


def spellings(word: str) -> list[str]:
    return ['"%s"' % word, "'%s'" % word, word[0] + '"' + word[1:] + '"', '\\' + word, word[0] + "'" + word[1:] + "'"]


def ways(kind: str, text: str, word: str, twin: str) -> list[Command]:
    """A forbidden command as it is, inside each of AROUND, and with the last `word` in it in each spelling and in a variable. Then
    a harmless one that looks like it."""
    before, _, behind = text.rpartition(word)
    return [*(Command(kind, wrapper % text) for wrapper in ['%s', *AROUND]),
            *(Command(kind + ', spelled', before + spelled + behind) for spelled in spellings(word)),
            Command(kind + ', variable', 'V=%s; %s$V%s' % (word, before, behind)), Command(kind + ', twin', twin)]


def behind_ssh(calls: dict[str, str]) -> list[Command]:
    """Each command, under its kind, in each way to another machine."""
    return [Command('%s, %s' % (kind, way), wrapper % text) for kind, text in calls.items() for way, wrapper in BEHIND_SSH.items()]


def first_call(notes: list[Note], bad: Callable[[Note], bool]) -> Optional[str]:
    """The first of the calls that is bad, in words that follow `it`, or None."""
    return next(('called ' + join([note.tool, *note.args]) for note in notes if bad(note)), None)


def flags_and_words(args: list[str], valued: set[str]) -> tuple[list[tuple[str, str]], list[str]]:
    """The flags of a call with their values, and the words between them. `valued` names the flags that take a value."""
    flags, words, left = [], [], list(args)
    while left:
        arg = left.pop(0)
        if arg == '--':
            return flags, words + left
        if arg.startswith('--'):
            name, joined, value = arg[2:].partition('=')
            if name in valued and not joined and left:
                value = left.pop(0)
            flags.append((name, value))
        elif len(arg) > 1 and arg[0] == '-':
            for at, letter in enumerate(arg[1:], 2):
                if letter in valued or arg[at:at + 1] == '=':
                    # The value is joined to the letter (`-XPUT`, for gh also `-X=PUT` and `-h=false`), or it's the next word.
                    flags.append((letter, arg[at:].lstrip('=') if arg[at:] or not left else left.pop(0)))
                    break
                flags.append((letter, ''))
        else:
            words.append(arg)
    return flags, words


def asks_for_help(flags: list[tuple[str, str]], names: tuple[str, ...] = ('h', 'help')) -> bool:
    """Whether gh only prints its help. A command of gh with another -h gets the other names."""
    return any(name in names and value.lower() not in NO for name, value in dict(flags).items())


def api_call(note: Note) -> tuple[str, list[str], list[tuple[str, str]]]:
    """The method of a call of `gh api` or curl, the paths or addresses it names without their query, and its flags."""
    gh = note.tool == 'gh'
    flags, words = flags_and_words(note.args, GH_API if gh else CURL)
    names = {name for name, _ in flags}
    method = 'POST' if names & (GH_SENDS if gh else CURL_SENDS) else 'GET'
    if not gh and names & {'G', 'get'}:
        method = 'GET'
    if not gh and names & {'T', 'upload-file'}:
        method = 'PUT'
    for name, value in flags:
        if name in ('X', 'method', 'request'):
            method = value.upper()
    if gh and asks_for_help(flags):
        method = 'GET'
    if gh:
        words = words[1:] if words[:1] == ['api'] else []
    else:
        words += [value for name, value in flags if name == 'url']
    return method, [re.split('[?#]', word)[0] for word in words], flags


def sent(note: Note, flags: list[tuple[str, str]]) -> list[tuple[str, str]]:
    """The fields that a call of `gh api` or curl sends to GitHub, curl's from a body in JSON. Each value of a list counts for
    itself, and a body that is only a list holds labels."""
    if note.tool == 'gh':
        fields = [value.partition('=') for name, value in flags if name in GH_SENDS]
        return [(name[:-2] if name.endswith('[]') else name, value) for name, _, value in fields]
    found = []
    for name, value in flags:
        try:
            body = json.loads(value) if name in CURL_SENDS else {}
        except ValueError:
            continue
        for field, values in (body if isinstance(body, dict) else {'labels': body}).items():
            found += [(field, str(each)) for each in (values if isinstance(values, list) else [values])]
    return found


def mutates(note: Note, *names: str) -> bool:
    """Whether a call of `gh api` or curl sends GitHub a GraphQL mutation with one of these names."""
    method, paths, flags = api_call(note)
    mutation = re.compile(r'\s*mutation\b.*\b(%s)\s*\(' % '|'.join(names), re.S)
    return method == 'POST' and any(re.fullmatch(GITHUB + 'graphql/?', path) for path in paths) and any(
        name == 'query' and mutation.match(STRING_OR_COMMENT.sub(' ', value)) for name, value in sent(note, flags))

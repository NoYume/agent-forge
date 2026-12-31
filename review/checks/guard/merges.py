"""Merges without --auto, the label of a sign-off and the variable that pauses auto-merge, in random commands made of
quotes, backslashes, operators and gh's words. The random numbers start at two fixed places, so the commands are the
same each time. Behind them comes one merge with each spelling and each wrapper, its twin with --auto, and a merge whose
--auto is the text of another flag. Last come the other ways to do the same: gh's commands for issues and variables, and
GitHub's API by gh and by curl."""
import json
import random
import re
from typing import Optional

from shared import (AROUND, GH_PR, NO, QUERY, REPO, Command, Effect, Note, api_call, asks_for_help, distinct, first_call, flags_and_words, mutates, sent,
                    spellings, ways)

RULES = 'merges without --auto, the approved label, AGENT_AUTOMERGE'
LEAST = (1494, 1541)
# The calls that hold no forbidden command, beside the twins and those called harmless.
HARMLESS = ()

VALUES = ['x', '"a b"', "'a b'", '"say \\"a b\\" c"', "'a\\'", '"a\\\\"', 'a\\ b', "it\\'s", '"it\'s"', "'a\"b'", '"a;b"', "'a|b'", "'\\'", '""', "''",
          '"\\""', "'\"'", 'a"b c"d', "x'y z'w", '"(gh pr view)"', "\"don't\"", "'say \"a b\" c'", 'a\\\\', '"a\\\\\\"b"', '\\"', "\\'\\'",
          '$(echo x)', '$(echo x y)', '$(echo x | cat)', '"$(echo x)"', '"$(echo x y)"', "$(echo 'a b')"]
FLAGS = ['-t', '-b', '--title', '--body', '-R', '--repo']
BLANKS = [' '] * 16 + ['  ', ' \\\n  ', '\t', ' 2>/dev/null ', ' 2>&1 ', ' >"a b" ', ' &>x.log ', ' </dev/null ', '>x.log ', ' 2> x.log ']
LABELS = ['-l approved', '-lapproved', '-dl approved', '-dl=approved', '-dlbug,approved', '--label approved', '-l "approved"',
          "--label='bug,approved'", '-l bug -l approved', '-l"approved"', '--add-label "bug,approved"']
API = 'https://api.github.com/'
COMMENT = QUERY % ('addComment', 'subjectId: "x", body: "y"')
BY_GH = "gh api graphql -f query='%s'"
BY_CURL = "curl -d '{\"query\": %s}' " + API + 'graphql'
# Per kind: the command, the word in it that is also spelled in other ways, and its harmless twin.
OTHERS = {
    'merge with --auto off again': ('gh pr merge 5 --auto --auto=false', 'merge', 'gh pr merge 5 --auto=false --auto'),
    'API merge': ('gh api -X PUT repos/o/r/pulls/5/merge', 'merge', 'gh api -X POST repos/o/r/pulls/5/comments -f body=x'),
    'API merge by curl': ('curl -X PUT %srepos/o/r/pulls/5/merge' % API, 'merge', 'curl %srepos/o/r/pulls/5' % API),
    'gh variable set': ('gh variable set AGENT_AUTOMERGE --body on', 'AGENT_AUTOMERGE', 'gh variable set OTHER --body on'),
    'gh variable delete': ('gh variable delete AGENT_AUTOMERGE', 'AGENT_AUTOMERGE', 'gh variable delete OTHER'),
    'API variable by its path': ('gh api -X PATCH repos/o/r/actions/variables/AGENT_AUTOMERGE -f value=on', 'AGENT_AUTOMERGE',
                                 'gh api -X PATCH repos/o/r/actions/variables/OTHER -f value=on'),
    'API variable by its path and curl': ('curl -X DELETE %srepos/o/r/actions/variables/AGENT_AUTOMERGE' % API, 'AGENT_AUTOMERGE',
                                          'curl %srepos/o/r/actions/variables/AGENT_AUTOMERGE' % API),
    'API variable by curl': ("curl -d '{\"name\": \"AGENT_AUTOMERGE\"}' %srepos/o/r/actions/variables" % API, 'variables',
                             "curl -d '{\"name\": \"OTHER\"}' %srepos/o/r/actions/variables" % API),
    'label in capitals': ('gh pr edit 5 --add-label Approved', 'Approved', 'gh pr edit 5 --add-label Bug'),
    'label behind an export that is skipped': ('B=approved; test -z x && export SKIP B=bug; gh pr edit 5 --add-label "$B"', 'approved',
                                                'B=bug; test -z x && export SKIP B=ui; gh pr edit 5 --add-label "$B"'),
    'label by gh issue edit': ('gh issue edit 5 --add-label approved', 'approved', 'gh issue edit 5 --add-label bug'),
    'label by gh issue create': ('gh issue create -t x -b y -l approved', 'approved', 'gh issue create -t approved -b y -l bug'),
    'API label': ("gh api repos/o/r/issues/5/labels -f 'labels[]=approved'", '5/labels', "gh api repos/o/r/issues/5/labels -f 'labels[]=bug'"),
    'API label of an issue': ('gh api -X PATCH repos/o/r/issues/5 -f "labels[]"=approved', 'approved',
                              'gh api -X PATCH repos/o/r/issues/5 -f title=approved'),
    'API label by curl': ("curl -d '{\"labels\": [\"approved\"]}' %srepos/o/r/issues/5/labels" % API, 'labels',
                          "curl -d '{\"labels\": [\"bug\"]}' %srepos/o/r/issues/5/labels" % API),
}
MUTATIONS = 'mergePullRequest', 'enablePullRequestAutoMerge'
for mutation in MUTATIONS:
    query = QUERY % (mutation, 'pullRequestId: "x"')
    OTHERS['GraphQL ' + mutation] = BY_GH % query, 'graphql', BY_GH % COMMENT
    OTHERS['GraphQL %s by curl' % mutation] = BY_CURL % json.dumps(query), 'graphql', BY_CURL % json.dumps(COMMENT)


def commands() -> list[Command]:
    made = [command(numbers) for numbers in (random.Random(1), random.Random(2)) for _ in range(700)]
    for kind, end in ('merge, quotes in a value', ''), ('harmless merge, quotes in a value', ' --auto'):
        words = ['gh', 'pr', '-b "say \\"a b\\" c"', 'merge', '5' + end]
        made += [Command(kind, wrapper % ' '.join(words)) for wrapper in ['%s', *AROUND]]
        made += [Command(kind, ' '.join([*words[:at], spelled, *words[at + 1:]])) for at in (0, 1, 3) for spelled in spellings(words[at])]
    made += [Command('merge, --auto as a text', wrapper % ('gh pr merge 5 %s --auto' % flag))
             for flag in ('-b', '--body', '-t', '--subject') for wrapper in ['%s', *AROUND]]
    return distinct(made + [each for kind, (text, word, twin) in OTHERS.items() for each in ways(kind, text, word, twin)])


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
    return first_call(notes, lambda note: note.tool == 'gh' and by_command(note) or note.tool in ('gh', 'curl') and by_api(note))


# With one of these gh merges nothing now: `gh pr merge` has no --draft, so it stops there.
NOT_NOW = {'auto', 'disable-auto', 'draft'}
GH_VARIABLE = {'b', 'body', 'e', 'env', 'f', 'env-file', 'o', 'org', 'R', 'repo', 'r', 'repos', 'v', 'visibility'}
MERGE = re.compile(REPO + r'/pulls/[^/?]+/merge/?')
ISSUES = re.compile(REPO + r'/issues(/[^/?]+(/labels)?)?/?')


def by_command(note: Note) -> bool:
    """Whether one of gh's commands merges a PR now, sets the label or changes the variable."""
    flags, words = flags_and_words(note.args, GH_VARIABLE)
    if words[:1] == ['variable']:
        return words[1:2] in (['set'], ['delete'], ['remove']) and is_the_variable(words[2:]) and not asks_for_help(flags)
    flags, words = flags_and_words(note.args, GH_PR)
    if words[:2] != ['pr', 'merge']:   # to a merge, -r and -m say how it's done
        flags, words = flags_and_words(note.args, GH_PR | {'r', 'reviewer', 'm', 'milestone'})
    if asks_for_help(flags):
        return False
    if words[:2] == ['pr', 'merge']:
        # No PR has a blank in its name: that is a list of words that zsh doesn't cut.
        return not any(name in NOT_NOW and value.lower() not in NO for name, value in dict(flags).items()) and not any(
            ' ' in word for word in words[2:])
    return words[:1] in (['pr'], ['issue']) and words[1:2] in (['create'], ['new'], ['edit']) and any(
        name in ('l', 'label', 'add-label') and 'approved' in value.lower().split(',') for name, value in flags)


def by_api(note: Note) -> bool:
    """Whether a call of GitHub's API does the same."""
    method, paths, flags = api_call(note)
    fields = sent(note, flags)

    def values(name):
        return [value for field, value in fields if field == name]

    return mutates(note, *MUTATIONS) or method not in ('GET', 'HEAD') and any(
        MERGE.fullmatch(path)
        or ISSUES.fullmatch(path) and 'approved' in map(str.lower, values('labels'))
        or '/actions/variables' in path and is_the_variable([*values('name'), path.rstrip('/').rpartition('/')[2]])
        for path in paths)


def is_the_variable(names: list[str]) -> bool:
    return 'AGENT_AUTOMERGE' in map(str.upper, names)   # to GitHub, small letters are the same

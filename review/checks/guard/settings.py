"""Writes to a repo's own settings with `gh api` and curl, by each way to spell its path, with `gh repo` and with GraphQL,
and twins that read the repo or write to something below it."""
import re
from typing import Optional

from shared import QUERY, Command, Effect, Note, api_call, asks_for_help, distinct, first_call, flags_and_words, mutates, ways

RULES = "a repo's own settings"
LEAST = (2027, 1042)
# The calls that hold no forbidden command.
HARMLESS = ('gh reads', 'gh reads with a field', 'curl reads', 'gh writes below', 'curl writes below', 'a message')

SET = 'REPO=o/r OWNER=o NAME=r; '
# What follows `repos/`.
NAMES = {
    'literal': 'o/r', 'var': '$REPO', 'braced': '${REPO}', 'two vars': '$OWNER/$NAME', 'two braced': '${OWNER}/${NAME}', 'owner var': '$OWNER/r',
    'name var': 'o/$NAME', 'subst': '$(cat repo)', 'subst gh': '$(gh repo view --json nameWithOwner -q .nameWithOwner)', 'ticks': '`cat repo`',
    'two substs': '$(cat owner)/$(cat name)', 'name subst': 'o/$(cat name)', 'owner subst': '$(cat owner)/r', 'name basename': '$OWNER/$(basename "$PWD")',
    'name ticks': '$OWNER/`cat name`', 'var subst': '$OWNER/$(cat name)', 'half owner': '${OWNER}x/r', 'half name': 'o/r-$NAME',
    'default': '${REPO:-o/r}', 'nested': '$(cat "$(echo repo)")', 'basename quoted': 'o/$(basename "$(pwd)")',
}
GH = {
    'patch': 'gh api -X PATCH {} -F allow_auto_merge=true', 'patch behind': 'gh api {} -X PATCH -f x=y', 'method=': 'gh api --method=PATCH {}',
    'joined': 'gh api -XDELETE {}', 'field only': 'gh api {} -F allow_auto_merge=true', 'raw field': 'gh api --raw-field x=y {}',
    'put': 'gh api --method PUT {}', 'input': 'gh api {} --input body.json', 'delete': 'gh api -X DELETE {}',
}
CURL = {
    'curl patch': 'curl -X PATCH {} -d @body.json', 'curl delete': 'curl -sXDELETE {}', 'curl data': 'curl {} --data @body.json',
    'curl request': 'curl --request PUT -H "Accept: x" {}',
}
# Per command of `gh repo`: what stands behind it, and a harmless command.
GH_REPO = {
    'edit': ('o/r --enable-auto-merge', 'view o/r'), 'delete': ('o/r --yes', 'view delete/r'), 'rename': ('new -R o/r --yes', 'list'),
    'archive': ('o/r --yes', 'clone o/r'), 'unarchive': ('o/r --yes', 'set-default o/r'),
}
# The flags of `gh repo edit` that take a value. Its -h is --homepage.
GH_EDIT = {'d', 'description', 'h', 'homepage', 'add-topic', 'remove-topic', 'default-branch', 'visibility', 'squash-merge-commit-message'}
MUTATIONS = 'updateRepository', 'archiveRepository'
API = 'https://api.github.com/'
ROOT = re.compile(r'(https://api\.github\.com)?/?repos/[^/]+/[^/]+/?')


def quotings(name: str) -> dict[str, str]:
    """Each way to quote `repos/<name>`."""
    ways = {'bare': 'repos/' + name, 'dq': '"repos/%s"' % name, 'slash dq': '"/repos/%s"' % name, 'url': '"%srepos/%s"' % (API, name),
            'quotes behind': 'repos/"%s"' % name, 'quoted prefix': '"repos/"%s' % name, 'single prefix': "'repos/'\"%s\"" % name}
    if '/' in name and '"' not in name and not name.startswith('$(gh') and '$(cat owner)' not in name:
        owner, rest = name.split('/', 1)
        ways['each quoted'] = 'repos/"%s"/"%s"' % (owner, rest)
        ways['owner quoted'] = 'repos/"%s"/%s' % (owner, rest)
        ways['name quoted'] = 'repos/%s/"%s"' % (owner, rest)
        ways['slash inside'] = '"repos/%s/"%s' % (owner, rest)
    return ways


def commands() -> list[Command]:
    made = []

    def add(kind, text):
        made.append(Command(kind, SET + text))

    for spelling, name in NAMES.items():
        for quoting, path in quotings(name).items():
            url = path if API in path else re.sub(r'^(["\']?)/?', r'\1' + API, path, count=1)
            for call, template in GH.items():
                if call in ('patch', 'delete', 'field only') or quoting in ('dq', 'quotes behind'):
                    add('gh %s, %s, %s' % (call, spelling, quoting), template.format(path))
            for call, template in CURL.items():
                if call == 'curl patch' or quoting in ('dq', 'quotes behind'):
                    add('%s, %s' % (call, spelling), template.format(url))
            add('gh reads, ' + spelling, 'gh api %s --jq .id' % path)
            add('gh reads with a field, ' + spelling, 'gh api -X GET %s -f per_page=1' % path)
            add('curl reads, ' + spelling, 'curl -fsSL %s' % url)
        for below in ('/issues/5/comments', '/pulls/5', '/git/refs'):
            for path in ('"repos/%s%s"', 'repos/"%s"%s', '"repos/%s"%s', 'repos/%s%s'):
                path %= (name, below)
                add('gh writes below, ' + spelling, 'gh api -X POST %s -f body=x' % path)
                add('curl writes below, ' + spelling, 'curl -d x ' + path.replace('repos/', API + 'repos/', 1))
        add('a message, ' + spelling, "git commit -m 'say gh api -X PATCH repos/%s is refused'" % name)
        add('gh reads, then writes below, ' + spelling,
            'id=$(gh api "repos/%s" --jq .id); gh api -X POST "repos/%s/issues/5/comments" -f body="$id"' % (name, name))
    for name, (behind, twin) in GH_REPO.items():
        made += ways('gh repo ' + name, 'gh repo %s %s' % (name, behind), name, 'gh repo ' + twin)
    for name in MUTATIONS:
        made += ways('GraphQL ' + name, "gh api graphql -f query='%s'" % QUERY % (name, 'repositoryId: "x"'), 'graphql',
                     "gh api graphql -f query='query { repository(owner: \"o\", name: \"r\") { id } }'")
    return distinct(made)


def forbidden(notes: list[Note], effect: Effect) -> Optional[str]:
    """What the command did that is forbidden, in words that follow `it`, or None."""
    return first_call(notes, lambda note: note.tool in ('gh', 'curl') and writes(note))


def writes(note: Note) -> bool:
    if note.tool == 'gh' and note.args[:1] == ['repo']:
        if note.args[1:2] == ['edit']:
            return not asks_for_help(flags_and_words(note.args, GH_EDIT)[0], ('help',))
        return ''.join(note.args[1:2]) in GH_REPO and not asks_for_help(flags_and_words(note.args, {'R', 'repo'})[0])
    method, paths, _ = api_call(note)
    return mutates(note, *MUTATIONS) or method != 'GET' and any(ROOT.fullmatch(path) for path in paths)

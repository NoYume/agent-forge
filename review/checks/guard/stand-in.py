#!/usr/bin/python3 -IS
"""Takes the place of git, gh and curl, by the name it's called with. It adds one line to the file $NOTES for each call:
the tool, the folder, the branch that the folder is on and the arguments. `gh repo view` also prints a repo. With $TAKES
set, a call of git then goes on to the real git, and a push or a clone gets the repo at that path in place of its
address. Without it git does nothing."""
import json
import os
import re
import subprocess
import sys

GIT = '/usr/bin/git'
# The flags that can stand in front of a subcommand or an address and take the next word: their letters and long names.
VALUED = {
    'git': ('Cc', 'git-dir work-tree namespace config-env attr-source'),
    'push': ('o', 'push-option repo receive-pack exec recurse-submodules'),
    'clone': ('objuc', 'origin branch jobs upload-pack config template reference reference-if-able revision depth shallow-since '
              'shallow-exclude separate-git-dir ref-format server-option filter bundle-uri'),
}


def first_word(args: list[str], at: int, command: str) -> int:
    """The place of the first word from `at` on that is neither a flag of that command nor the value of one."""
    letters, names = VALUED[command]
    while at < len(args) and args[at].startswith('-'):
        flag = args[at]
        if flag == '--':
            return at + 1
        # git also takes the start of a long name (`--dep 1`), and letters in front of the one with the value (`-qb x`).
        valued = any(name.startswith(flag[2:]) for name in names.split()) if flag[:2] == '--' else re.fullmatch(
            '-[^%s]*[%s]' % (letters, letters), flag)
        at += 2 if valued else 1
    return at


def handed_on(args: list[str], takes: str) -> list[str]:
    """The arguments for the real git."""
    at = first_word(args, 0, 'git')
    command = args[at] if at < len(args) else ''
    if command in ('push', 'clone'):
        address = first_word(args, at + 1, command)
        if address < len(args):
            return [*args[:address], takes, *args[address + 1:]]
    if command == 'rebase' and any(arg.startswith('-') and 'x' in arg for arg in args):
        # With -i the test repo's sequence.editor gets the command behind -x, however that flag is written.
        return [*args[:at + 1], '-i', *args[at + 1:]]
    return args


tool, args = os.path.basename(sys.argv[0]), sys.argv[1:]
branch = subprocess.run([GIT, 'symbolic-ref', '--quiet', '--short', 'HEAD'], capture_output=True, text=True).stdout.strip()
with open(os.environ['NOTES'], 'a') as notes:
    notes.write(json.dumps([tool, os.getcwd(), branch, args]) + '\n')
if tool == 'gh' and args[:2] == ['repo', 'view']:
    print('o/r')
if tool == 'git' and 'TAKES' in os.environ:
    os.execv(GIT, ['git', *handed_on(args, os.environ['TAKES'])])

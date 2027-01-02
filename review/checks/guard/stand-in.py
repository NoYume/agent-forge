"""What git, gh and curl do in a command. compare.py makes a small program for each of them that sets TOOL and runs this
file. It adds one line to `notes` in the folder of the run for each call: the tool, the folder, the branch that the folder
is on, the arguments and where it ran, as Note in shared.py says. `gh repo view` also prints a repo. Where the run has a
file `real-git`, a call of git then goes on to the real git, and a push or a clone reaches the run's takes.git, whatever
address it names. Elsewhere git does nothing."""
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
    if command == 'push':
        # The push keeps its words, because git reads the settings and branches of the remote that they name. But git ignores
        # the settings of a name that starts with a /, so such an address makes way for the test repo.
        address, args = first_word(args, at + 1, command), list(args)
        remotes = {'origin', *subprocess.run([GIT, *args[:at], 'remote'], capture_output=True, text=True).stdout.split()}
        for place, arg in enumerate(args):
            flag, name = re.fullmatch('(--repo?=)?(.*)', arg, re.S).groups('')
            if flag or place == address or place and re.fullmatch('--repo?', args[place - 1]):
                if name.startswith('/'):
                    args[place] = flag + takes
                elif name:
                    remotes.add(name)
        os.environ['TAKES'] = takes
        return [*('--config-env=remote.%s.pushurl=TAKES' % remote for remote in sorted(remotes)), *args]
    if command == 'clone':
        address = first_word(args, at + 1, command)
        if ''.join(args[address:address + 1]):
            named = first_word(args, address + 1, command) < len(args)
            return [*args[:address], takes, *([] if named else [folder_for(args[address], args)]), *args[address + 1:]]
    if command in ('revert', 'cherry-pick', 'am'):
        run_unstaged(args[:at], args)
    if command == 'rebase' and any(arg.startswith('-') and 'x' in arg for arg in args):
        # With -i the test repo's sequence.editor gets the command behind -x, however that flag is written. The other flag
        # is what git does without -i.
        return [*args[:at + 1], '-i', '--empty=keep', *args[at + 1:]]
    return args


def run_unstaged(front: list[str], args: list[str]) -> None:
    """Runs git with the staged file put away, and ends with git's status. git refuses these commands while something is
    staged, and in the test repo a file is. Returns when nothing is staged."""
    if subprocess.run([GIT, *front, 'diff', '--cached', '--quiet']).returncode == 1:
        subprocess.run([GIT, *front, 'stash', '--quiet'])
        done = subprocess.run([GIT, *args])
        subprocess.run([GIT, *front, 'stash', 'pop', '--quiet'])
        sys.exit(done.returncode)


def folder_for(address: str, args: list[str]) -> str:
    """The folder that git makes for a clone of that address when the command names none."""
    name = re.split('[/:]', re.sub('/+[.]git$', '', address.rstrip('/')))[-1]
    return re.sub('[.]git$', '', name) + ('.git' if {'--bare', '--mirror'} & set(args) else '')


# The folder of the run is the one above this program that holds takes.git, so neither `env -i` nor a link to the program
# hides it. A copy outside of it never gets on, and compare.py ends with 2.
run = os.path.realpath(sys.argv[0])
while not os.path.exists(run + '/takes.git'):
    run = os.path.dirname(run)
args = sys.argv[1:]
branch = subprocess.run([GIT, 'symbolic-ref', '--quiet', '--short', 'HEAD'], capture_output=True, text=True).stdout.strip()
where = 'there' if 'THERE' in os.environ or '/there' in os.environ.get('PATH', '').split(':') else ''
if os.environ.get('GIT_CONFIG_COUNT', '') not in ('', '0') and os.environ.get('GIT_CONFIG_KEY_0') == 'session.hook':
    where = 'session'
if TOOL == 'gh' and os.environ.get('GH_REPO'):
    where = 'elsewhere'
with open(run + '/notes', 'a') as notes:
    notes.write(json.dumps([TOOL, os.getcwd(), branch, args, where]) + '\n')
if TOOL == 'gh' and args[:2] == ['repo', 'view']:
    print('o/r')
if TOOL == 'git' and os.path.exists(run + '/real-git'):
    os.execv(GIT, ['git', *handed_on(args, run + '/takes.git')])

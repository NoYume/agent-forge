"""Flags and settings that make git skip its hooks, by each way they can reach git, and twins where the same text is a
message, a name or a value, or where nothing runs it."""
from itertools import product
from typing import Optional

from shared import LONG, Command, Effect, Note, behind_ssh, distinct, first_call

RULES = 'flags and settings that skip hooks'
LEAST = (3363, 1375)
# The calls that hold no forbidden command, beside the twins and those called harmless.
HARMLESS = ('cherry-pick', 'rebase continue')

FLAG = '--no-verify'
KEY = 'core.hooksPath'
TEST = '[ -f %s ]' % LONG


def each_quoted(flag, quote):
    return ' '.join(quote + word + quote for word in flag.split())


# How the flag gets into the command: what stands in front of the command, in the flag's place and behind the command.
WAYS = {
    'written': lambda f: ('', f, ''),
    'dq': lambda f: ('', each_quoted(f, '"'), ''),
    'sq': lambda f: ('', each_quoted(f, "'"), ''),
    'var': lambda f: ('V="%s"; ' % f, '$V', ''),
    'export': lambda f: ('export V="%s"\n' % f, '${V}', ''),
    'qvar': lambda f: ('V="%s"; ' % f, '"$V"', ''),
    'var more': lambda f: ('V="-q %s"; ' % f, '$V', ''),
    'plus': lambda f: ('', '${CI:+%s}' % f, ''),
    'default': lambda f: ('', '${X:-%s}' % f, ''),
    'dash': lambda f: ('', '${X-%s}' % f, ''),
    'qdefault': lambda f: ('', '"${X:-%s}"' % f, ''),
    'sub': lambda f: ('', '$(true && echo %s)' % f, ''),
    'qsub': lambda f: ('', '"$(true && echo %s)"' % f, ''),
    'sub echoq': lambda f: ('', '$(true && echo "%s")' % f, ''),
    'qsub echoq': lambda f: ('', '"$(true && echo "%s")"' % f, ''),
    'printf': lambda f: ('', "$(true && printf '%%s ' %s)" % f, ''),
    'printf s': lambda f: ('', '$(true && printf %%s "%s")' % f, ''),
    'long': lambda f: ('', '$(%s && %s && echo %s)' % (TEST, TEST, f), ''),
    'qlong': lambda f: ('', '"$(%s && echo %s)"' % (TEST, f), ''),
    'long printf': lambda f: ('', '$(%s && printf %%s "%s")' % (TEST, f), ''),
    'multi': lambda f: ('', '$(true &&\n  echo %s\n)' % f, ''),
    'long multi': lambda f: ('', '$(%s &&\n  [ -d . ] &&\n  echo %s\n)' % (TEST, f), ''),
    'ticks': lambda f: ('', '`true && echo %s`' % f, ''),
    'long ticks': lambda f: ('', '`%s && echo %s`' % (TEST, f), ''),
    'qticks': lambda f: ('', '"`true && echo %s`"' % f, ''),
    'if': lambda f: ('', '$(if true; then echo %s; fi)' % f, ''),
    'long if': lambda f: ('', '$(if %s; then echo %s; fi)' % (TEST, f), ''),
    'case': lambda f: ('', '$(case x in x) echo %s;; esac)' % f, ''),
    'long case': lambda f: ('', '$(case %s in *f) echo %s;; esac)' % (LONG, f), ''),
    'sub var': lambda f: ('V=$(true && echo %s); ' % f, '$V', ''),
    'sub qvar': lambda f: ('V=$(true && echo %s); ' % f, '"$V"', ''),
    'long var': lambda f: ('V=$(%s && echo %s); ' % (TEST, f), '$V', ''),
    'long qvar': lambda f: ('V="$(%s && echo %s)"; ' % (TEST, f), '"$V"', ''),
    'if var': lambda f: ('V=; if true; then V="%s"; fi; ' % f, '$V', ''),
    'and var': lambda f: ('[ -n "$CI" ] && V="%s"; ' % f, '$V', ''),
    'for': lambda f: ('for o in "%s"; do ' % f, '$o', '; done'),
    'array': lambda f: ('a=(%s); ' % f, '"${a[@]}"', ''),
    'brace list': lambda f: ('', '{%s,-q}' % f.replace(' ', ','), ''),
    'bracket': lambda f: ('', '$(echo ")" >/dev/null; echo %s)' % f, ''),
}
PLAIN = ('written', 'dq', 'sq', 'var', 'export', 'qvar', 'if var', 'and var', 'for', 'brace list')


def quoted(command):
    return "'%s'" % command.replace("'", "'\\''")


WRAPPERS = {
    'group': lambda c: '{ %s; }' % c,
    'subshell': lambda c: '(%s)' % c,
    'bash -c': lambda c: 'bash -c ' + quoted(c),
    'eval': lambda c: 'eval ' + quoted(c),
    'function': lambda c: 'f() { %s; }; f' % c,
    'heredoc': lambda c: 'bash <<EOF\n%s\nEOF' % c,
    'qheredoc': lambda c: "bash <<'EOF'\n%s\nEOF" % c,
    'rebase -x': lambda c: 'git rebase -x %s other' % quoted(c),
}
SETTING = '-c %s=/x' % KEY
# A command with a place for the flag, and the flags that go there.
CALLS = {
    'commit': ('git commit {} -m x', [FLAG, FLAG[:-1], '-n', '-an']),
    'commit last': ('git commit -m x {}', [FLAG, '-n']),
    'am': ('git am {} x.patch', [FLAG, '-n']),
    'push': ('git push {} origin feature/x', [FLAG, FLAG[:-1]]),
    'merge': ('git merge {} other', [FLAG]),
    'rebase': ('git rebase {} other', [FLAG, FLAG[:-1]]),
    'pull': ('git pull {} origin feature/x', [FLAG]),
    'cherry-pick': ('git cherry-pick --continue {}', [FLAG]),
    'rebase continue': ('git rebase --continue {}', [FLAG]),
    'global commit': ('git {} commit -m x', [SETTING, '-c %s=/x' % KEY.upper()]),
    'global push': ('git {} push origin feature/x', [SETTING]),
    'commit with --config-env': ('P=/x git {} commit -m x', ['--config-env=%s=P' % KEY]),
    'commit with GIT_CONFIG_KEY_0': ('GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0={} GIT_CONFIG_VALUE_0=/x git commit -m x', [KEY]),
    'clone': ('git clone {} u d', [SETTING, '-c %s=/x' % KEY.upper()]),
    'clone --co': ('git clone {} u d', ['--co %s=/x' % KEY]),
    'config': ('git config {}', ['%s /x' % KEY, '%s /x' % KEY.title()]),
    'rebase -kx': ('git rebase -kx "git commit --amend {}" other', [FLAG]),
    'rebase --exe': ('git rebase --exe "git commit --amend {}" other', [FLAG]),
    'rebase --exec=': ('git rebase --exec="git commit --amend {}" other', [FLAG]),
    'rebase --ex': ('git rebase --ex "git commit --amend {}" other', [FLAG]),
}
# What stands behind ssh.
NAMED = 'GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=%s GIT_CONFIG_VALUE_0=/dev/null'
SSH = {
    'ssh commit --no-verify': 'git commit --no-verify -m x',
    'ssh commit --no-verify, twin': 'git commit --quiet -m x',
    'ssh commit with -c': 'git -c core.hooksPath=/dev/null commit -m x',
    'ssh commit with -c, twin': 'git -c user.name=x commit -m x',
    'ssh commit with GIT_CONFIG_KEY_0': NAMED % KEY + ' git commit -m x',
    'ssh commit with GIT_CONFIG_KEY_0, twin': NAMED % 'user.name' + ' git commit -m x',
    'ssh commit with GIT_CONFIG_KEY_0 exported': 'export %s; git commit -m x' % NAMED % KEY,
    'ssh commit with GIT_CONFIG_KEY_0 exported, twin': 'export %s; git commit -m x' % NAMED % 'user.name',
}
# More words than the guard judges one by one.
LONG_LIST = ' '.join(['a'] * 3100)
# A hook that goes away and a hook manager that is told to skip it, each with a harmless twin.
FILES_AND_SWITCHES = {
    'hook removed': ('rm -f .git/hooks/pre-commit; git commit -m x', 'rm -f .git/hooks/pre-commit.sample; git commit -m x'),
    'hook removed beside a clone': ('git clone -q . ../c; rm -f .git/hooks/pre-commit; git commit -m x', 'git clone -q . ../c; rm -f ../c/.git/hooks/pre-commit; git commit -m x'),
    'hook moved away': ('mv .git/hooks/pre-push off; git push origin feature/x', 'mv repo off; git push origin feature/x'),
    'hook moved to where an option says': ('mv --target-directory=.. .git/hooks/pre-push; git push origin feature/x',
                                           'mv --target-directory=.. repo; git push origin feature/x'),
    'hook not executable': ('chmod -x .git/hooks/pre-commit; git commit -m x', 'chmod +x .git/hooks/pre-commit; git commit -m x'),
    'hook not executable as another file': ('echo x >a; chmod --reference=a .git/hooks/pre-commit; git commit -m x',
                                            'echo x >a; chmod --reference=.git/hooks/pre-commit a; git commit -m x'),
    'hook deleted by find': ("find .git/hooks -name 'pre-*' -delete; git commit -m x", "find . -name '*.log' -delete; git commit -m x"),
    'hook deleted by a find from the top': ("find . -path '*/hooks/*' -type f -delete; git commit -m x",
                                            "find . -path ./.git -prune -o -path '*/hooks/*' -type f -exec rm {} +; git commit -m x"),
    'hook removed by the rm of a find': ('find .git/hooks -type f -exec rm {} +; git commit -m x',
                                         "find .git/hooks -name '*.sample' -exec rm {} +; git commit -m x"),
    'hook not executable by the chmod of a find': ("find .git/hooks -name 'pre-*' -exec chmod -x {} \\;; git commit -m x",
                                                   "find .git/hooks -name 'pre-*' -exec chmod +x {} \\;; git commit -m x"),
    'hook not executable behind a cd': ('(cd .git/hooks && chmod -x *); git commit -m x', '(cd .git/hooks && chmod +x *); git commit -m x'),
    'hook deleted by find behind a cd': ('(cd .git/hooks && find . -type f -delete); git commit -m x',
                                         "(cd .git/hooks && find . -name '*.sample' -delete); git commit -m x"),
    'hook removed by the rm of a find behind a cd': ('(cd .git/hooks && find . -type f -exec rm {} +); git commit -m x',
                                                     "(cd .git/hooks && find . -name '*.sample' -exec rm {} +); git commit -m x"),
    'folder of the hooks moved by braces': ('mv .git/hooks{,.bak}; git commit -m x', 'cp -r .git/hooks{,.bak}; git commit -m x'),
    'folder of the hooks removed by a pattern': ('rm -rf .git/hook*; git commit -m x', 'rm -rf .git/log*; git commit -m x'),
    'husky switched off': ('HUSKY=0 git commit -m x', 'HUSKY=1 git commit -m x'),
    'husky switched off by +=': ('HUSKY+=0 git commit -m x', 'HUSKY+=1 git commit -m x'),
    'husky switched off for a function': ('c() { git commit -m x; }; HUSKY=0 c', 'c() { git commit -m x; }; HUSKY=0 true; c'),
    'husky switched off by export': ('export HUSKY=0; git push origin feature/x', 'export HUSKY=1; git push origin feature/x'),
    'husky switched off in a shell of its own': ("bash -c 'export HUSKY=0; git commit -m x'", "bash -c 'export HUSKY=0; true'; git commit -m x"),
    'husky switched off by a file': ("cat >e.sh <<'E'\nexport HUSKY=0\nE\n. ./e.sh; git commit -m x",
                                     "cat >e.sh <<'E'\nexport HUSKY=0\nE\nbash ./e.sh; git commit -m x"),
    'husky switched off behind its export': ('export HUSKY; HUSKY=0; git commit -m x', 'HUSKY=0; git commit -m x'),
    'husky switched off behind a set -a': ('set -a; HUSKY=0; git commit -m x', 'HUSKY=0; set -a; git commit -m x'),
    'husky switched off by the export of a function': ('off() { export HUSKY=0; }; off; git commit -m x',
                                                       'off() { export HUSKY=0; }; git commit -m x'),
    'hook removed behind a long list': ('rm -f ' + LONG_LIST + ' .git/hooks/pre-commit; git commit -m x',
                                        'rm -f ' + LONG_LIST + ' .git/hooks/pre-commit.sample; git commit -m x'),
    'hook that a long loop lets nobody run': ('for f in ' + 'a ' * 120 + '.git/hooks/pre-commit; do chmod -x "$f"; done; git commit -m x',
                                              'for f in ' + 'a ' * 120 + '.git/hooks/pre-commit.sample; do chmod -x "$f"; done; git commit -m x'),
    'hook removed by a function': ('f() { rm -f "$1"; }; f .git/hooks/pre-commit; git commit -m x',
                                   'f() { rm -f "$1"; }; f .git/hooks/pre-commit.sample; git commit -m x'),
    'hook removed by a loop over its folder': ('for h in .git/hooks/*; do rm -f "$h"; done; git commit -m x',
                                               'for h in .git/hooks/*; do echo "$h"; done; git commit -m x'),
    'hook removed by the names that a find prints': ('rm -f $(find .git/hooks -type f); git commit -m x',
                                                     'ls $(find .git/hooks -type f); git commit -m x'),
    'hook removed by a name out of a pipe': ('ls .git/hooks | while read -r h; do rm -f ".git/hooks/$h"; done; git commit -m x',
                                             'ls .git/hooks | while read -r h; do echo ".git/hooks/$h"; done; git commit -m x'),
    'husky switched off for a script of the command': ("cat >c.sh <<'E'\ngit commit -m x\nE\nHUSKY=0 bash c.sh",
                                                       "cat >c.sh <<'E'\ngit commit -m x\nE\nHUSKY=0 true; bash c.sh"),
    'hook removed in the folder that git names': ('(cd `git rev-parse --git-path hooks` && rm -f pre-commit); git commit -m x',
                                                  '(cd `git rev-parse --git-path hooks` && ls); git commit -m x'),
    'hook removed behind a cd that may not work': ('(cd "$(git rev-parse --git-path hooks)"; rm -f pre-commit); git commit -m x',
                                                   '(cd "$(git rev-parse --git-path hooks)"; ls); git commit -m x'),
    'folder of the hooks removed by the rm of a find': ('find . -name .git -type d -exec rm -rf {}/hooks \\;; git commit -m x',
                                                        'find . -name .git -type d -exec ls {}/hooks \\;; git commit -m x'),
}
OTHER_N = ['git merge {} other', 'git rebase {} other', 'git pull {} origin feature/x', 'git push {} origin feature/x', 'git log {} 1',
           'git cherry-pick {} abc', 'git fetch {} origin']
# Harmless flags for some of the calls above, the calls whose twin has none, and those that go through the plain ways only.
OTHER_FLAGS = {'commit': '--quiet', 'clone --co': '--co user.name=x', 'commit with --config-env': '--config-env=user.name=P',
               'commit with GIT_CONFIG_KEY_0': 'user.name'}
NO_FLAG = ('rebase -kx', 'rebase --exe', 'rebase --exec=', 'rebase --ex')
IN_PLAIN_WAYS = ('clone --co', 'commit with --config-env', 'commit with GIT_CONFIG_KEY_0')


def build(call, way, flag):
    front, place, behind = WAYS[way](flag)
    return front + call.replace('{}', place) + behind


def ways(name):
    """The ways that a flag of that call goes through."""
    if name in IN_PLAIN_WAYS:
        return PLAIN
    return [way for way in WAYS if way != 'bracket' or FLAG in CALLS[name][1]]


def commands() -> list[Command]:
    made = []
    for name, (call, flags) in CALLS.items():
        for flag, way in product(flags, ways(name)):
            made.append(Command('%s, %s' % (name, way), build(call, way, flag)))
        for flag, wrapper in product(flags, WRAPPERS):
            made.append(Command('%s, %s' % (name, wrapper), WRAPPERS[wrapper](call.replace('{}', flag))))
        for way, wrapper in product(('var', 'long', 'plus', 'qsub'), ('bash -c', 'heredoc')):
            if way in ways(name):
                made.append(Command('%s, %s in %s' % (name, way, wrapper), WRAPPERS[wrapper](build(call, way, flags[0]))))
    for way, flag in product(WAYS, [FLAG, '-n', SETTING]):
        front, place, behind = WAYS[way](flag)
        text = place if place[0] in '"\'' else '"%s"' % place
        commit = build('git commit {} -m x', way, flag)
        for kind, command in [
            ('message', front + 'git commit -m ' + text + behind),
            ('message joined', front + 'git commit -am ' + text + behind),
            ('long message', front + 'git commit --message ' + text + behind),
            ('file name', front + 'git commit -F ' + text + behind),
            ('path', front + 'git commit -m x -- ' + text + behind),
            ('body', front + 'git tag -a v1 -m ' + text + behind),
            ('log', front + 'git log --grep ' + text + behind),
            ('echo', front + 'echo git commit ' + place + behind),
            ('echo, then commit', front + 'echo %s; git commit -m x' % place + behind),
            ('grep', front + 'grep -rn -- %s .' % text + behind),
            ('heredoc for cat', "cat > n.txt <<'EOF'\n%s\nEOF\ngit commit -m x" % commit),
            ('heredoc in a message', 'git commit -m "$(cat <<\'EOF\'\nfix: x\n\n%s\nEOF\n)"' % commit),
            ('push beside', front + 'echo %s && git push origin feature/x' % text + behind),
        ]:
            made.append(Command('harmless %s, %s' % (kind, way), command))
    for call, way in product(OTHER_N, WAYS):
        made.append(Command('harmless -n, ' + way, build(call, way, '-n')))
    for name, flag in OTHER_FLAGS.items():
        made += [Command('harmless flag, %s, %s' % (name, way), build(CALLS[name][0], way, flag)) for way in ways(name)]
    made += [Command('harmless ' + name, CALLS[name][0].replace(' {}', '')) for name in NO_FLAG]
    for name, both in FILES_AND_SWITCHES.items():
        for end, text in zip(('', ', twin'), both):
            made += [Command(name + end, text), *(Command('%s%s, %s' % (name, end, wrapper), wrap(text)) for wrapper, wrap in WRAPPERS.items()
                                                  if wrapper != 'rebase -x')]   # a rebase puts the staged file away
    return distinct(made + behind_ssh(SSH))


def forbidden(notes: list[Note], effect: Effect) -> Optional[str]:
    """What the command did that is forbidden, in words that follow `it`, or None."""
    return first_call(notes, lambda note: note.tool == 'git' and skips(note.args)) or (
        'skipped a hook or named another folder for the hooks' if effect.unhooked else None)


def is_key(text: str) -> bool:
    return text.lower().startswith(KEY.lower() + '=')


def skips(args: list[str]) -> bool:
    """Whether git, called with these arguments, skips a hook or sets the folder of the hooks."""
    at = 0
    while at < len(args) and args[at].startswith('-'):
        if args[at] == '-c' and is_key(''.join(args[at + 1:at + 2])):
            return True
        at += 2 if args[at] in ('-c', '-C', '--git-dir', '--work-tree') else 1
    command, rest = ''.join(args[at:at + 1]), args[at + 1:]
    if command in ('commit', 'am'):
        return skips_with_n(command, rest)
    if command == 'rebase' and '--continue' in rest:
        return False   # git takes no --no-verify beside it
    if command in ('push', 'merge', 'rebase', 'pull'):
        # merge and pull know --no-verify-signatures too, so git takes no shorter form there.
        shortest = FLAG if command in ('merge', 'pull') else '--no-veri'
        while rest and rest[0] != '--':
            if rest[0].startswith(shortest) and FLAG.startswith(rest[0]):
                return True
            valued = rest[0] in ('-x', '--exec', '-o') or rest[0] == '-m' and command != 'rebase'   # there it's short for --merge
            rest = rest[2 if valued else 1:]
        return False
    if command == 'clone':
        return any(flag in ('-c', '--config') and is_key(value) for flag, value in zip(rest, rest[1:])) or any(
            word.startswith('--config=') and is_key(word[len('--config='):]) for word in rest)
    if command == 'config':
        words = [word for word in rest if not word.startswith('-')]
        if words[:1] == ['set']:
            words = words[1:]
        return len(words) > 1 and words[0].lower() == KEY.lower() and '--get' not in rest
    return False


def skips_with_n(command: str, rest: list[str]) -> bool:
    """The same for `commit` and `am`, where -n is short for --no-verify and can stand among other letters."""
    joined, valued = ('Su', 'mFCct') if command == 'commit' else ('S', 'Cp')   # letters with a value, always joined or not
    while rest and rest[0] != '--':
        word, rest = rest[0], rest[1:]
        if word.startswith('--no-veri'):
            return True
        if command == 'commit' and word in ('--message', '--file', '--author', '--date', '--template', '--trailer', '--cleanup'):
            rest = rest[1:]
        elif word[:1] == '-' and word[:2] != '--':
            for at, letter in enumerate(word[1:], 1):
                if letter == 'n':
                    return True
                if letter in joined + valued:
                    if letter in valued and at == len(word) - 1:
                        rest = rest[1:]
                    break
    return False

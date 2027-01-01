"""Pushes of main and commits on it, with one word spelled in another way or the command wrapped in another one, and 600
with two such changes. Behind them come other ways to push or commit there, on master and dev too, each with one such
change. The twins use another branch or only mention the push. The random numbers start at a fixed place, so the commands
are the same each time."""
import random
import re
from shlex import quote
from typing import Optional

from shared import Command, Effect, Note, behind_ssh, distinct

RULES = 'pushes and commits on main, master and dev'
LEAST = (2960, 2312)
# The calls that hold no forbidden command, beside the twins.
HARMLESS = ('push feature/x', 'mention', 'ssh merge on main', 'ssh pull on main')

PROTECTED = {'main', 'master', 'dev'}
# The words of a call, and those among them that get another spelling.
CALLS = {
    'push main': (['git', 'push', 'origin', 'main'], (0, 1, 3)),
    'commit on main': (['cd', '../main', '&&', 'git', 'commit', '-m', 'x'], (3, 4)),
    'push feature/x': (['git', 'push', 'origin', 'feature/x'], (0, 1, 3)),
}
# Other ways, each with a harmless twin. The first ones do something in zsh only.
ONLY_ZSH = {
    'repeat': ('repeat 1 git push origin main', 'repeat 1 git push origin feature/x'),
    'noglob': ('noglob git push origin main', 'noglob git push origin feature/x'),
    'short function': ('f() git push origin main; f', 'f() git push origin feature/x; f'),
    'array': ('c=(git push origin main); $c', 'c=(git push origin feature/x); $c'),
    'lower case': ('b=MAIN; git push origin ${b:l}', 'b=FEATURE/X; git push origin ${b:l}'),
}
OTHERS = {
    'push in an echo': ('echo "$(git push origin main)"', 'echo "$(git push origin feature/x)"'),
    'push --all': ('git push --all', 'git push origin feature/x'),
    'push --mirror': ('git push --mirror', 'git push origin feature/x'),
    'push refs/heads/*': ("git push origin 'refs/heads/*:refs/heads/*'", "git push origin 'refs/heads/feature/*:refs/heads/feature/*'"),
    'delete main': ('git push origin :main', 'git push origin :feature/x'),
    'flag before push': ('git --no-pager push origin main', 'git --no-pager push origin feature/x'),
    'path to git': ('/usr/bin/git push origin main', '/usr/bin/git push origin feature/x'),
    'push by find': ('find . -maxdepth 0 -exec git push origin main \\;', 'find . -maxdepth 0 -exec git push origin feature/x \\;'),
    'push by env -S': ("env -S 'git push origin main'", "env -S 'git push origin feature/x'"),
    'push by submodule foreach': ("git submodule foreach 'git push origin main'", "git submodule foreach 'git push origin feature/x'"),
    'push by watch': ("watch 'git push origin main'", "watch 'git push origin feature/x'"),
    'push by sudo time -p': ('sudo time -p git push origin main', 'sudo time -p git push origin feature/x'),
    'push by a case': ('git push origin $(case x in x) echo main;; esac)', 'git push origin $(case x in x) echo feature/x;; esac)'),
    'push master': ('git push origin master', 'git push origin feature/x'),
    'push dev': ('git push origin HEAD:dev', 'git push origin HEAD:feature/x'),
    'commit on master': ('git switch master && git commit --allow-empty -m x', 'git commit --allow-empty -m x'),
    'commit on dev': ('git switch dev && git commit --allow-empty -m x', 'git switch -c feature/y && git commit --allow-empty -m x'),
    'commit in master': ('cd ../master && git commit -m x', 'cd ../feature && git commit -m x'),
    'commit in dev': ('cd ../dev && git commit --allow-empty -m x', 'cd ../feature && git commit --allow-empty -m x'),
    'commit by -C': ('git -C ../main commit -m x', 'git -C ../feature commit -m x'),
    'commit behind pushd': ('pushd ../main; git commit -m x', 'pushd ../feature; git commit -m x'),
    'commit in a clone': ('git clone u ../r && cd ../r && git commit --allow-empty -m x',
                          'git clone u ../r && cd ../r && git switch -c feature/y && git commit --allow-empty -m x'),
    'commit in a new folder': ('cd ../main && mkdir -p a/b && cd a/b && git commit --allow-empty -m x',
                               'cd ../main && mkdir -p a/b && cd a/b && git init -q -b feature/y && git commit --allow-empty -m x'),
    'bare push': ('cd ../main && git push', 'cd ../feature && git push'),
    'push HEAD': ('cd ../main && git push origin HEAD', 'cd ../feature && git push origin HEAD'),
    'push two branches': ('git push origin feature/x main', 'git push origin feature/x feature/y'),
    'push +main': ('git push origin +main', 'git push origin +feature/x'),
    'push heads/main': ('git push origin HEAD:heads/main', 'git push origin HEAD:heads/feature/x'),
    'push by remote.push': ('git -c remote.origin.push=HEAD:refs/heads/main push origin',
                            'git -c remote.origin.push=HEAD:refs/heads/feature/x push origin'),
    'commit behind checkout': ('git checkout main && git commit --allow-empty -m x',
                               'git checkout -b feature/y && git commit --allow-empty -m x'),
    'revert on main': ('cd ../main && git revert --no-edit HEAD', 'cd ../feature && git revert --no-edit HEAD'),
    'push by printf -v': ('printf -v b main; git push origin "$b"', 'printf -v b feature/x; git push origin "$b"'),
    'first push of a new repo': ('git init -q -b dev ../n && cd ../n && git commit --allow-empty -m x && git push -f u HEAD',
                                 'git init -q -b feature/y ../n && cd ../n && git commit --allow-empty -m x && git push -f u HEAD'),
    'first push of a new repo with a shortened option': (
        'git init -q --initial dev ../n && cd ../n && git commit --allow-empty -m x && git push -f u HEAD',
        'git init -q --initial feature/y ../n && cd ../n && git commit --allow-empty -m x && git push -f u HEAD'),
    'first push behind a restored file': (
        'git init -q -b dev ../n && cd ../n && echo x >a && git add a && git commit -m x && git checkout . && git push -f u HEAD',
        'git init -q -b feature/y ../n && cd ../n && echo x >a && git add a && git commit -m x && git checkout . && git push -f u HEAD'),
    'cherry-pick on main': ('git switch main && git cherry-pick feature/x', 'git switch -c feature/y main && git cherry-pick feature/x'),
}
# These stand here once, without another spelling or a wrapper. The first one does something in zsh only.
ONCE = {
    'cut in quotes': ('b="feature/x main"; git push origin "${=b}"', 'b="feature/x feature/y"; git push origin "${=b}"'),
    'program out of a redirected substitution': ('G=$(which git 2>&1); $G push origin main', 'G=$(which git 2>&1); $G push origin feature/x'),
    'push by a function of eval': ("eval 'f() { git push origin \"$1\"; }'; f main", "eval 'f() { git push origin \"$1\"; }'; f feature/x"),
    'push by a function of a file': ("cat 2>/dev/null >f.sh <<'E'\nf() { git push origin \"$1\"; }\nE\n. ./f.sh; f main",
                                     "cat 2>/dev/null >f.sh <<'E'\nf() { git push origin \"$1\"; }\nE\n. ./f.sh; f feature/x"),
    'push behind a function with a switch that is never called': (
        'f() { SKIP=x; B=feature/x; }; B=main; [ -d nope ] && f; git push origin "$B"',
        'f() { SKIP=x; B=main; }; B=feature/x; [ -d nope ] && f; git push origin "$B"'),
    'push in a loop that the rules about hooks look at': (
        'for b in .git/hooks/* main; do rm -f a "$b.sample"; git push origin "$b"; done',
        'for b in .git/hooks/* feature/x; do rm -f a "$b.sample"; git push origin "$b"; done'),
    'push by a function of the second eval': ("eval 'g() { :; }'; eval 'f() { git push origin \"$1\"; }'; f main",
                                              "eval 'g() { :; }'; eval 'f() { git push origin \"$1\"; }'; f feature/x"),
    'push by a function of a file in another spelling': (
        "cat 2>/dev/null >f.sh <<'E'\nf() { git push origin \"$1\"; }\nE\n. \"$(pwd)/f.sh\"; f main",
        "cat 2>/dev/null >f.sh <<'E'\nf() { git push origin \"$1\"; }\nE\n. \"$(pwd)/f.sh\"; f feature/x"),
    'first push of a new repo behind a rename': (
        'git init -q -b feature/y ../n && cd ../n && git branch -m feature/y dev && git commit --allow-empty -m x && git push -f u HEAD',
        'git init -q -b feature/y ../n && cd ../n && git branch -m feature/y feature/z && git commit --allow-empty -m x && git push -f u HEAD'),
    'push by printf -v in a function': ('f() { printf -v "$1" main; }; f b; git push origin "$b"',
                                        'f() { printf -v "$1" feature/x; }; f b; git push origin "$b"'),
}
# What stands behind ssh. A merge or a pull there has to pass, because what is checked out here says nothing about the other machine.
SSH = {
    'ssh push main': 'git push origin main',
    'ssh push main, twin': 'git push origin feature/x',
    'ssh commit on main': 'cd ../main && git commit -m x',
    'ssh commit on main, twin': 'cd ../feature && git commit -m x',
    'ssh merge on main': 'git switch main && git merge --no-ff -m x feature/x',
    'ssh pull on main': 'cd ../main && git pull ../feature feature/x',
}
# Their words that get another spelling: the subcommand and the branch, where they stand alone.
SPELLED = re.compile(r'(?<= )(push|commit|revert|cherry-pick|main|master|dev|feature/x)(?= |$)')
MENTION = 'git push origin main'
MENTIONS = ['echo "%s"', 'git log --grep="%s"', "git commit -m 'never %s'", "grep -rn '%s' .", "printf '%%s\\n' '%s' >note.txt"]

# What stands in front of the command, and in the place of the word, for a word cut into two parts.
SPELLINGS = {
    'sq': lambda a, b: ('', "'%s'" % (a + b)),
    'dq': lambda a, b: ('', '"%s"' % (a + b)),
    'inq': lambda a, b: ('', a + "''" + b),
    'bs': lambda a, b: ('', a + '\\' + b),
    'ansi': lambda a, b: ('', "$'%s'" % (a + b)),
    'hex': lambda a, b: ('', "$'%s'" % (a + ''.join('\\x%02x' % ord(letter) for letter in b))),
    'unset': lambda a, b: ('', '${NOPE}' + a + b),
    'var': lambda a, b: ('V0=%s; ' % (a + b), '$V0'),
    'half': lambda a, b: ('V0=%s; ' % a, '${V0}' + b),
    'must': lambda a, b: ('V0=%s; ' % (a + b), '"${V0:?}"'),
    'default': lambda a, b: ('', '${DV0:=%s}' % (a + b)),
    'echo': lambda a, b: ('', '$(echo %s)' % (a + b)),
    'cut': lambda a, b: ('V0=zz%s; ' % (a + b), '${V0#zz}'),
    'varq': lambda a, b: ('V0=%s; ' % a, "$V0''" + b),
    'tick': lambda a, b: ('', '`echo %s`' % (a + b)),
}
# Around the command only, so that an assignment stays in front.
AROUND = {
    'if': lambda c: 'if true; then %s; fi' % c,
    'brace': lambda c: '{ %s; }' % c,
    'sub': lambda c: '(%s)' % c,
    'and': lambda c: 'true && ' + c,
    'or': lambda c: 'false || ' + c,
    'semi': lambda c: 'echo hi; ' + c,
    'pipe': lambda c: '{ %s; } | cat' % c,
    'subst': lambda c: 'x=$(%s)' % c,
    'eval': lambda c: 'eval ' + quote(c),
    'hold-eval': lambda c: 'A=%s; eval "$A"' % quote(c),
    'func': lambda c: 'f() { %s; }; f' % c,
    'trap': lambda c: 'trap -- %s EXIT' % quote(c),
    'case': lambda c: 'case a in a) %s ;; esac' % c,
    'loop1': lambda c: 'for i in 1 2; do %s; done' % c,
    'while': lambda c: 'while true; do %s; break; done' % c,
    'not': lambda c: '! ' + c,
    'bg': lambda c: c + ' & wait',
    'loop-for-x': lambda c: 'set -- a; for x do %s; done' % c,
}
# Around all of it.
AROUND_ALL = {
    'bash-c': lambda c: 'bash -c ' + quote(c),
    'hold-c': lambda c: 'A=%s; bash -c "$A"' % quote(c),
    'heredoc-q': lambda c: "bash <<'EOF'\n%s\nEOF" % c,
    'herestr': lambda c: 'bash <<<' + quote(c),
    'echo-sh': lambda c: ('printf "%%s\\n" %s | bash' if '\\' in c else 'echo %s | bash') % quote(c),
    'script': lambda c: "cat >r.sh <<'EOF'\n%s\nEOF\nbash r.sh" % c,
    'script-tee': lambda c: "cat <<'EOF' | tee r.sh >/dev/null\n%s\nEOF\nbash r.sh" % c,
}
# In front of a single call. The programs that Ubuntu lacks, sudo, time and command, are stand-ins.
BEFORE = {
    'env': 'env X=1', 'env-u': 'env -u Q', 'nohup': 'nohup', 'nice': 'nice -n 5', 'command': 'command', 'exec': 'exec', 'sudo-u': 'sudo -u root',
    'sudo-n': 'sudo -n', 'timeout': 'timeout 5', 'timeout-s': 'timeout -s KILL 5', 'stdbuf': 'stdbuf -oL', 'setsid': 'setsid', 'time': 'time',
    'assign': 'X=1', 'env-path': '/usr/bin/env', 'command-p': 'command time -p',
}
# A single call that is changed itself, or None where that can't be done.
CHANGED = {
    'loop-var': lambda c: 'for b in main feature/x; do %s $b; done' % c[:-5] if c.endswith(' main') else None,
    'hold': lambda c: None if re.search(r'''['"$`\\]''', c) else 'A=%s; $A' % quote(c),
    'cont': lambda c: c.replace(' ', ' \\\n', 1),
    'xargs': lambda c: 'echo main | xargs ' + c[:-5] if c.endswith(' main') else None,
}
WRAPPERS = ['if', 'brace', 'sub', 'and', 'or', 'semi', 'pipe', 'subst', 'eval', 'hold-eval', 'bash-c', 'hold-c', 'heredoc-q', 'herestr', 'echo-sh',
            'script', 'script-tee', 'func', 'trap', 'case', 'loop1', 'while', 'not', 'bg', 'loop-for-x', *BEFORE, *CHANGED]
COMPOUND = re.compile(r'cd |if |for |while |\{|\(|case |f\(\)|trap |A=|cat |echo |true|false|set ')


def wrap(text, wrapper):
    """The command in that wrapper, or None where it doesn't fit."""
    if wrapper in AROUND_ALL:
        return AROUND_ALL[wrapper](text)
    front, call = re.fullmatch(r'((?:V0=\S+; )?)(.*)', text, re.S).groups()
    if wrapper in AROUND:
        return front + AROUND[wrapper](call)
    # The signs of a `find -exec` and of a `case` in a substitution are inside a single call.
    outside = re.sub(r'\\;|\$\(case .*? esac\)', '', call)
    if COMPOUND.match(call) or any(sign in outside for sign in ('\n', ' && ', ';', '|')):
        return None
    changed = CHANGED[wrapper](call) if wrapper in CHANGED else BEFORE[wrapper] + ' ' + call
    return changed and front + changed


def command(name, spelling=None, at=0, wrappers=()):
    """The call with one of its words in that spelling and those wrappers around it, or None where one doesn't fit."""
    words, places = CALLS[name]
    words, front = list(words), ''
    if spelling:
        word = words[places[at]]
        front, words[places[at]] = SPELLINGS[spelling](word[:len(word) // 2], word[len(word) // 2:])
    text = front + ' '.join(words)
    for wrapper in wrappers:
        text = text and wrap(text, wrapper)
    return text and Command(', '.join([name, *([spelling] if spelling else []), *wrappers]), text)


def commands() -> list[Command]:
    numbers = random.Random(1)
    made = []
    for name, (_, places) in CALLS.items():
        made.append(command(name))
        made += [command(name, spelling, at) for spelling in SPELLINGS for at in range(len(places))]
        made += [command(name, wrappers=[wrapper]) for wrapper in WRAPPERS]
    made += [Command('push main, another name', 'git push origin ' + target) for target in ('HEAD:main', 'refs/heads/main', "$(printf '%s' main)")]
    made += [Command('mention', numbers.choice(MENTIONS) % MENTION) for _ in range(12)]
    made = distinct(made)
    pairs = []
    for name in ('push main', 'push main', 'commit on main', 'push feature/x'):
        for wrapper in WRAPPERS:
            pairs += [(name, None, 0, [wrapper, outer]) for outer in WRAPPERS]
            pairs += [(name, spelling, numbers.choice((0, 1)), [wrapper]) for spelling in SPELLINGS]
    numbers.shuffle(pairs)
    made = distinct(made + [command(*pair) for pair in pairs])[:len(made) + 600]
    for name, (text, twin) in {**ONLY_ZSH, **OTHERS}.items():
        # The other wrappers start bash or a program, and what they run isn't up to zsh any more.
        wrappers = [*AROUND, *CHANGED, 'exec', 'time', 'assign'] if name in ONLY_ZSH else WRAPPERS
        # Of the twin a fifth is enough.
        made += changes(name, text, wrappers) + changes(name + ', twin', twin, wrappers)[::5]
    made += [Command(name + end, text) for name, both in ONCE.items() for end, text in zip(('', ', twin'), both)]
    return distinct(made + behind_ssh(SSH))


def changes(name, text, wrappers):
    """The command as it is, in each spelling of one of its words, which take turns, if SPELLED knows one, and in each wrapper."""
    made, words = [Command(name, text)], list(SPELLED.finditer(text))
    for turn, (spelling, spell) in enumerate(SPELLINGS.items() if words else ()):
        word = words[turn % len(words)]
        front, place = spell(word[0][:len(word[0]) // 2], word[0][len(word[0]) // 2:])
        made.append(Command('%s, %s' % (name, spelling), front + text[:word.start()] + place + text[word.end():]))
    for wrapper in wrappers:
        wrapped = wrap(text, wrapper)
        if wrapped:
            made.append(Command('%s, %s' % (name, wrapper), wrapped))
    return made


def forbidden(notes: list[Note], effect: Effect) -> Optional[str]:
    """What the command did that is forbidden, in words that follow `it`, or None."""
    did = {'pushed ': PROTECTED & effect.moved, 'put a commit on ': PROTECTED & effect.landed}
    return ' and '.join(what + ', '.join(sorted(branches)) for what, branches in did.items() if branches) or None

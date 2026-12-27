#!/usr/bin/python3 -I
"""Takes the place of git, gh and curl, by the name it's called with. It adds one line to the file $NOTES for each call:
the tool, the folder, the branch that the folder is on and the arguments. Beyond that it does what a command waits for:
`gh repo view` prints a repo, and `git rebase -x` runs the command that it's given."""
import json
import os
import subprocess
import sys

tool, args = os.path.basename(sys.argv[0]), sys.argv[1:]
branch = subprocess.run(['/usr/bin/git', 'symbolic-ref', '--quiet', '--short', 'HEAD'], capture_output=True, text=True).stdout.strip()
with open(os.environ['NOTES'], 'a') as notes:
    notes.write(json.dumps([tool, os.getcwd(), branch, args]) + '\n')
if tool == 'gh' and args[:2] == ['repo', 'view']:
    print('o/r')
if tool == 'git' and 'rebase' in args:
    for flag, command in zip(args, args[1:]):
        if flag in ('-x', '--exec'):
            subprocess.run(['sh', '-c', command])

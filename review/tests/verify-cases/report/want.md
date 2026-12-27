<!-- agent-verify 9fceb02d0ae598e95dc970b74767f19372d61af8 d1cfd71fdf1d2ca1a5dc5b44bcb2bb17e1a2e266364595f048f96c47c604c38b -->

**Verifier: 3 of 5 claims held for every input tried, 1 contradicted, 1 not checked. Edge cases: 1 worth a look, 1 not checked, 1 held.** Ran commit `9fceb02` against `83baae6`, the last commit that it shares with its base branch.

Earlier reports on this PR: 1 contradicted, 1 worth a look.

- **Contradicted:** "`review-tally` refuses a file with two tables."
  Expected: It exits 2 and leaves the file as it was.
  The output on the new code:
  ```
  exit status 0
  | PR |

  | b |
  ```
  Tried (1): `two.md`, with a blank line between the tables.
  Not tried: tables in a code block, which the help names as a limit.
- **Edge case worth a look:** "A tally file that can't be read gives an error."
  Expected: It exits 2 and writes nothing.
  The probe printed nothing on the new code.
  The judge doubts this failure: A folder is not a file that can't be read.
- **Not checked:** "The digest lists the PR the next morning."
  Reason: This needs GitHub's schedule.
  Expected: The digest has a line for the PR.
- **Edge case not checked:** "A tally file of 50,000 rows is read to its end."
  Reason: The probe ran out of time.
- **Held for every input tried:** "`review-tally` counts a PR once when it is listed twice."
  Tried (1): a list with PR 101 in it twice.
  Not tried: a PR that is listed three times.
- **Held for every input tried:** "A file with one table is still updated in place."
  Tried (1): a table with a line before it and one after it.
- **Held for every input tried:** "`--help` names the option `--into`."
  Tried (1): `--help`.
- **Edge case held for every input tried:** "An empty tally file gives an error that names the file."
  Tried (1): `empty.md`, a file of 0 bytes.

Every probe and its output are below. Each probe ran beside the PR's code, so code written to fool a probe could have done it. "Held" speaks only for the inputs that were tried, and another one can still fail. The lists of inputs are in the words of the model that wrote the probes.

<details>
<summary>Probes and outputs</summary>

**Contradicted:** "`review-tally` refuses a file with two tables."

Probe:
```bash
#!/bin/bash
printf '| a |\n\n| b |\n' > two.md
review/review-tally --into two.md; rc=$?
echo "exit status $rc"
cat two.md
[[ $rc == 2 ]] && exit 40
exit 41
```

Old code, both runs: the probe answered that an input gave another result.
```
exit status 0
| PR |
```

New code, both runs: the probe answered that an input gave another result.
```
exit status 0
| PR |

| b |
```

**Edge case worth a look:** "A tally file that can't be read gives an error."

Probe:
```bash
#!/bin/bash
mkdir locked.md
review/review-tally --into locked.md
[[ $? == 2 ]] && exit 40
exit 41
```

Old code, both runs: the probe answered that an input gave another result. The probe printed nothing.

New code, both runs: the probe answered that an input gave another result. The probe printed nothing.

**Edge case not checked:** "A tally file of 50,000 rows is read to its end."
Reason: The probe ran out of time.
Expected: The last row is counted.

Probe:
```bash
#!/bin/bash
seq 50000 | review/review-tally --rows -
exit 40
```

Old code, run 1: the probe ended with status 0, which is no answer.
```
no such option
```

Old code, run 2: not recorded.

New code, run 1: the probe answered that every input it tried gave the expected result. The record has only the start of the output.
```
49999
50000
```

New code, run 2: the probe ran out of time.
```
31
```

**Held for every input tried:** "`review-tally` counts a PR once when it is listed twice."
Expected: The table has one row for PR 101.

Probe:
```bash
#!/bin/bash
[[ -x review/review-tally ]] || exit 42
rows=$(review/review-tally twice.json | grep -c '^| 101 ')
echo "rows: $rows"
[[ $rows == 1 ]] && exit 40
exit 41
```

Old code, both runs: the probe answered that an input gave another result.
```
rows: 2
```

New code, both runs: the probe answered that every input it tried gave the expected result.
```
rows: 1
```

**Held for every input tried:** "A file with one table is still updated in place."
Expected: The text around the table stays.

Probe:
```bash
#!/bin/bash
printf 'before\n| a |\nafter\n' > one.md
review/review-tally --into one.md
grep -q before one.md && grep -q after one.md && exit 40
exit 41
```

Old code, both runs: the probe answered that every input it tried gave the expected result. The probe printed nothing.

New code, both runs: the probe answered that every input it tried gave the expected result. The probe printed nothing.

**Held for every input tried:** "`--help` names the option `--into`."
Expected: The help has a line that starts with `--into`.

Probe:
```bash
#!/bin/bash
review/review-tally --help | tee help.txt
grep -q '^ *--into' help.txt && exit 40
exit 41
```

Old code, both runs: the probe answered that an input gave another result.
```
usage: review-tally <prs.json>
```

New code, both runs: the probe answered that every input it tried gave the expected result.
```
usage: review-tally <prs.json>
  --into <file>  update the table in the file
```

**Edge case held for every input tried:** "An empty tally file gives an error that names the file."
Expected: It exits 2 and prints `empty.md`.

Probe:
```bash
#!/bin/bash
: > empty.md
out=$(review/review-tally --into empty.md 2>&1); rc=$?
echo "$rc $out"
[[ $rc == 2 && $out == *empty.md* ]] && exit 40
exit 41
```

Old code, both runs: the probe answered that what the edge case is about isn't there. The probe printed nothing.

New code, both runs: the probe answered that every input it tried gave the expected result.
```
2 empty.md: no table in it
```

</details>

React with 👍 if this matches what you see, and 👎 if it doesn't.

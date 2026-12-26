<!-- agent-verify 9fceb02d0ae598e95dc970b74767f19372d61af8 b3bbc2bc9a991a2f2ba9ea997af6d4d206a3d386202b152a646afba209870c9f -->

**Verifier: 3 of 5 claims confirmed, 1 contradicted, 1 not checked. Edge cases: 1 worth a look, 1 not checked, 1 held.** Ran commit `9fceb02` against `83baae6`, where its branch left `dev`.

Earlier reports on this PR: 1 contradicted, 1 worth a look.

- **Contradicted:** "`review-tally` refuses a file with two tables."
  Expected: It exits 2 and leaves the file as it was.
  The output on the new code:
  ```
  exit status 0
  | PR |

  | b |
  ```
- **Edge case worth a look:** "A tally file that can't be read gives an error."
  Expected: It exits 2 and writes nothing.
  The probe printed nothing on the new code.
  The judge doubts this probe: A folder is not a file that can't be read.
- **Not checked:** "The digest lists the PR the next morning."
  Reason: This needs GitHub's schedule.
  Expected: The digest has a line for the PR.
- **Edge case not checked:** "A tally file of 50,000 rows is read to its end."
  Reason: The probe ran out of time.
- **Edge case held:** "An empty tally file gives an error that names the file."

The confirmed claims, every probe and its output are below. Each probe ran beside the PR's code, so code written to fool a probe could have done it. A claim can cover more inputs than its probe tried. The result speaks for the ones it tried.

<details>
<summary>Confirmed claims, probes and outputs</summary>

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

Old code, both runs: the probe answered that the claim does not hold.
```
exit status 0
| PR |
```

New code, both runs: the probe answered that the claim does not hold.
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

Old code, both runs: the probe answered that the edge case does not hold. The probe printed nothing.

New code, both runs: the probe answered that the edge case does not hold. The probe printed nothing.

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

New code, run 1: the probe answered that the edge case holds. The record has only the start of the output.
```
49999
50000
```

New code, run 2: the probe ran out of time.
```
31
```

**Edge case held:** "An empty tally file gives an error that names the file."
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

New code, both runs: the probe answered that the edge case holds.
```
2 empty.md: no table in it
```

"Confirmed" means that the probe saw the claim hold on the new code for each input it tried. On the old code the claim did not hold, or what it is about wasn't there yet. Only a claim that something still works held there too.

**Confirmed:** "`review-tally` counts a PR once when it is listed twice."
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

Old code, both runs: the probe answered that the claim does not hold.
```
rows: 2
```

New code, both runs: the probe answered that the claim holds.
```
rows: 1
```

**Confirmed:** "A file with one table is still updated in place."
Expected: The text around the table stays.

Probe:
```bash
#!/bin/bash
printf 'before\n| a |\nafter\n' > one.md
review/review-tally --into one.md
grep -q before one.md && grep -q after one.md && exit 40
exit 41
```

Old code, both runs: the probe answered that the claim holds. The probe printed nothing.

New code, both runs: the probe answered that the claim holds. The probe printed nothing.

**Confirmed:** "`--help` names the option `--into`."
Expected: The help has a line that starts with `--into`.

Probe:
```bash
#!/bin/bash
review/review-tally --help | tee help.txt
grep -q '^ *--into' help.txt && exit 40
exit 41
```

Old code, both runs: the probe answered that the claim does not hold.
```
usage: review-tally <prs.json>
```

New code, both runs: the probe answered that the claim holds.
```
usage: review-tally <prs.json>
  --into <file>  update the table in the file
```

</details>

React with 👍 if this matches what you see, and 👎 if it doesn't.

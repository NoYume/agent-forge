<!-- agent-verify 9fceb02d0ae598e95dc970b74767f19372d61af8 d1cfd71fdf1d2ca1a5dc5b44bcb2bb17e1a2e266364595f048f96c47c604c38b -->

**Verifier: 3 of 5 claims held for every input tried, 1 contradicted, 1 not checked. Edge cases: 1 worth a look, 1 not checked, 1 held.** Ran commit `9fceb02` against `83baae6`.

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
  The judge doubts this failure: A folder is not a file that can't be read.
- **Not checked:** "The digest lists the PR the next morning."
  Reason: This needs GitHub's schedule.
  Expected: The digest has a line for the PR.
- **Edge case not checked:** "A tally file of 50,000 rows is read to its end."
  Reason: The probe ran out of time.

<details>
<summary>What held (4), with the inputs that were tried</summary>

- "`review-tally` counts a PR once when it is listed twice."
  Tried (1): a list with PR 101 in it twice.
  Not tried: a PR that is listed three times.
- "A file with one table is still updated in place."
  Tried (1): a table with a line before it and one after it.
- "`--help` names the option `--into`."
  Tried (1): `--help`.
- **Edge case:** "An empty tally file gives an error that names the file."
  Tried (1): `empty.md`, a file of 0 bytes.

</details>

Every probe and its output are in the [run's artifacts](https://github.com/o/r/actions/runs/86) for 90 days.

React with 👍 if this report is right about the PR, and 👎 if anything in it is wrong.

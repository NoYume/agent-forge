# Technical writing

A doc exists so the reader can do something: run the tool, call the function, change the system safely. Write what they need for that and stop. Detail belongs where a wrong guess costs the reader something real: lost data, a broken build, a security hole, money, or hours of debugging.

## What each doc contains

Use these shapes. Skip a part when there is nothing true to put in it.

**README for a tool or package**, in this order:
1. One or two sentences: what it does and when you'd use it.
2. The shortest command that works, then the common variants.
3. Options as a table: name, default, meaning.
4. Behavior the reader wouldn't guess from the options and that can hurt them: what it deletes or overwrites, exit codes that scripts depend on, inputs it gets wrong. One line each.
5. Configuration and environment variables, if any.

The code shows how it works step by step, so the README doesn't repeat that. Leave out empty sections ("Tests: none yet"), project history and praise.

**Docstring:** one line saying what the function does or returns. Then arguments, return value, errors raised and side effects, but only those the name and type hints don't already make clear.

**Code comment:** why the code is the way it is. Constraints, a non-obvious reason, a workaround with a link to its issue. Don't describe what the next line does, and don't record history ("changed from X", "new approach"). Delete a comment that only restates the code.

**Architecture doc:**
1. One paragraph saying what the system does.
2. A diagram (see [mermaid.md](mermaid.md)).
3. One line per component: name as it appears in the code, and what it is responsible for.
4. The main data flows, as numbered steps or a sequence diagram.
5. Where to make common changes.

**Changelog or migration note:** what changed, and what the reader has to do about it. Breaking changes first.

**Ticket comment:** two to four lines. What changed, a link to the PR or commit, and anything the reader has to do.

**Team docs in Notion, Google Docs or Word:** match the doc's structure and tone. Edit the affected section in place. Don't append an "Update:" block unless the doc already keeps a log that way.

## Sentences

- Put the point first. A reader skimming the first line of each paragraph should get the gist.
- One idea per sentence. Split a sentence that needs two commas to hold together.
- Use one term for one thing, and use the name from the code, in backticks, spelled exactly as in the code.
- Name who acts: "`fetch_all` sorts the rows", not "the rows are sorted".
- Give numbers with units and defaults: "24 hours", "`--retries 3` by default".
- Use bold only for a warning about data loss or security, at most once per doc.
- Prefer a runnable example to a paragraph that describes the same thing.

## Before and after

Before (part of a README for a 50-line backup script):

```markdown
## How it works

### 1. Find old backups
The script first lists every file in the backup directory. It then parses the timestamp out of each filename using the format `db-YYYYMMDD-HHMM.sql.gz`. Files that don't match this format are ignored and are not considered backups.

### 2. Decide what to keep
The script sorts the backups from newest to oldest. It keeps the first N, where N is the value of `--keep`, which defaults to 7. Everything after that is marked for deletion, so **older backups are permanently removed**.

### 3. Delete
Each marked file is deleted with `os.remove` ...
```

After:

```markdown
## Things to know

- It permanently deletes every backup older than the newest `--keep` (default 7). There is no trash or dry run.
- Only files named `db-YYYYMMDD-HHMM.sql.gz` count as backups. Anything else in the folder is left alone and isn't counted.
- It exits 0 even when the folder is empty, so a cron job won't notice that backups stopped.
```

The "after" keeps every fact that changes what the reader does and drops the walkthrough of the code.

## Check before you propose or write

- Can a reader run or use the thing from the first screen?
- Is every sentence something the reader needs and couldn't get faster from the code?
- Does every name, flag, path and default match the code as it is now?
- Did you cut history, process narration and empty sections?

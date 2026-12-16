---
name: updating-documentation
description: Use when a code change (code added, changed, renamed, removed or refactored) is done and verified, before reporting the task finished or running finishing-a-development-branch; also when writing or editing a README, docstring, code comment, architecture doc, Mermaid diagram, changelog, or a team doc in Notion, Google Docs, Word or a ticket tracker.
---

# Updating documentation

Docs change after the code, with the user's approval, and every doc change is reported. This file says when and where. [technical-writing.md](technical-writing.md) says how to write the text, and [mermaid.md](mermaid.md) covers diagrams. Doc prose also follows the `humanizer` skill in embedded mode.

## When this runs

Run it once the code change is complete and verified, before you report the task done or start `finishing-a-development-branch`. In a superpowers flow that is right after `verification-before-completion`.

Until then, write no doc files. During brainstorming or planning you may note in the plan which docs the change will likely affect.

Two cases are handled differently:

- If the user asks for a specific doc ("write a README for X", "update the Notion page"), that request is the approval for that doc. Write it now, following technical-writing.md. Any other doc it affects still goes through the proposal.
- Comments and docstrings on the code you are writing are part of that code. Write them as you go, following technical-writing.md. Existing comments and docstrings elsewhere that your change made wrong go in the proposal.

## Steps

1. **List what changed** in terms a reader of the docs would notice: public functions and classes, CLI flags, env vars, config keys, endpoints, file paths, defaults, output formats, and anything removed or renamed.
2. **Find the docs that are now wrong or missing.**
   - In the repo: grep every removed or renamed name, flag and path across Markdown files, `docs/`, CHANGELOG, docstrings, comments and Mermaid blocks. Check the README's usage and options sections.
   - Outside the repo: read the project's list of outside docs. That is a "Documentation targets" section in CLAUDE.md, or any links table or sync procedure for outside docs in CLAUDE.md or AGENTS.md, whatever its heading. Follow the project's own rules for those docs, such as who may edit a deck. A target is affected only when it describes something the change touched.
   - If the project has no such list, you will ask about it at the end of the proposal (step 4).
   - Tickets: the issue the user named or the issue this change closes.
3. **If no doc is affected, say nothing about docs.** Don't add a line saying you left Notion or the README alone.
4. **Propose, then stop.** End your reply with the block below, filled in. It can follow your summary of the code change in the same message. Write nothing until the user answers.

   ```
   Docs to update (nothing written yet):

   In the repo
   1. README.md, "Running locally": replace `--port` with `--listen HOST:PORT`. Why: server.py replaced the flag.
   2. docs/architecture.md, diagram: remove the `worker/retry_queue.py` node. Why: the retry queue was deleted.

   Outside the repo
   3. Notion "Billing service", components section: remove the retry queue. Why: the retry queue was deleted.
   4. GitHub org/billing#88: comment summarizing the fix. Why: this change closes it.

   Reply with all, some (by number), or none.
   ```

   Every item names the destination (path or doc name, plus the section), the change, and the code change that causes it. Leave out a group that has no items.
   - No outside-docs list: if the project's CLAUDE.md and AGENTS.md have no list of outside docs (not even "Documentation targets: none"), put this line after the items, before "Reply with...": "This project has no list of outside docs. Are there any (Notion, Google Docs or Slides, Word, a ticket tracker) I should keep in sync? I can save the list, or 'none', under 'Documentation targets' in CLAUDE.md." When the user answers, save their list or "none" there, so the question isn't asked again.
   - Diagrams: fix any diagram the change made wrong. Propose a new diagram only when a component, service, data flow or API boundary was added or removed, and label it "(new diagram)".
   - Tickets: the only action is a comment.
5. **Write only the approved items.**
   - Read the current version of each doc before editing it.
   - Outside docs go through the matching tool: the Notion, Google Docs, Slides, Sheets or Drive, or Microsoft 365 connector, or `gh` for GitHub Issues. If the tool is missing or refuses, don't work around it by making a copy or a new doc. Give the user the text to paste.
   - In tickets, post a comment. Don't edit the description, change the status or open new tickets.
   - If you find another doc that needs changing while you write, add it to the report as a new proposal item. Don't write it.
6. **Report what you did.** For each item: where (path or link), what changed, and why. Then list anything declined, skipped or failed, with the reason.

## Approval rules

- The project's list of outside docs says where docs live. It does not give permission to write to them.
- Approval of a code plan or design is not approval of doc changes.
- A one-line doc fix needs approval like any other.
- Approval covers the numbered items the user picked, nothing else.

| Thought | What to do |
|---|---|
| "It's a one-line README fix, I'll just do it." | Propose it. Approving takes the user one word. |
| "CLAUDE.md lists Notion, so it wants me to update it." | The list tells you where to look. Propose the update. |
| "The user approved the plan, and docs are part of the work." | The plan covered code. Propose the docs. |
| "The user is in a hurry." | A short proposal is faster for them than fixing a doc they didn't want. |
| "I'll update the docs while coding so I don't forget." | Note them in the plan. Propose after the code is verified. |
| "I should mention I didn't touch Notion." | If nothing is affected, say nothing. |

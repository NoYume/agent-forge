@~/agent-forge/global/RTK.md
@~/agent-forge/global/AGENTS.md

# Writing in Claude Code

The Writing section in `AGENTS.md` sets the rule. In Claude Code:

- Load the `humanizer:humanizer` skill with the Skill tool the first time you write prose in a session, before writing. After that, apply its rules without reloading, unless context was compacted and they're no longer in view.
- On your own writing, use its embedded mode: give me only the final text, not the draft or the list of remaining tells. Show those only when I ask you to review or humanize something.
- In pstack mode, the Development loops section below sets which writing skill applies.

# Development loops

Two skill libraries can drive development work: superpowers (the `superpowers:*` skills) and pstack (the `pstack:*` skills, in `~/.claude/plugins/cache/cursor-plugins/pstack/`). One library drives a session at a time, and its mode decides which process skills run.

- **Switching.** Superpowers mode is the default. I switch to pstack mode by asking for pstack ("use pstack", "pstack this") or typing any `/pstack:` command, and back by asking for superpowers or typing a `/superpowers:` command. The mode holds until I switch again. A question about a library ("what does pstack's arena do?") is not a switch.
- **Superpowers mode.** Run superpowers as its session-start instructions say.
- **pstack mode.** Follow the pstack skill I invoked, or `poteto-mode` when I ask for pstack without naming one. Read pstack's Claude Code adapter (`docs/harness/claude-code.md`) once per session, and load other pstack skills by reading their `SKILL.md`, as the adapter says. pstack mode replaces superpowers' session-start instructions, so superpowers skills stay unused: pstack has its own skill for each stage they cover.
- **Process skills from outside the active library** run only when I name them. That covers the other library and the standalone skills in `~/.claude/skills/` that plan, spec, grill, design, review or hand off work: grilling, grill-with-docs, to-spec, to-tickets, codebase-design, domain-modeling, improve-codebase-architecture, handoff and retro. Domain skills for work neither library covers (frontend design, Cloudflare, dataviz, artifacts, document connectors) stay available in both modes, and so do the writing skills below.
- **Writing in pstack mode.** Replies and technical prose follow pstack's `unslop`. Writing with a human voice (emails, website and project copy, blog posts, personal docs) still follows humanizer. Docs still go through `updating-documentation`'s process of timing, proposal and approval, with pstack's `technical-writing` replacing that skill's `technical-writing.md` for how the text reads. Superpowers mode follows the Writing section as written.
- **Both modes.** The Git, commit message, package manager and "How to write code" rules beat any skill in either library, so a pstack step that commits, pushes or opens a PR follows the Git section. A step that needs a Cursor-only tool (`/deslop`, `cursor-team-kit`, Bugbot, Automations) is skipped, as the adapter says.

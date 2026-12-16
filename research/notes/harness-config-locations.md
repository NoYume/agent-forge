# Where each harness reads instructions, skills and config

Research agent report, 2026-12-15, saved as returned.

I checked all four harnesses against their current official docs and against GitHub issues or forum reports, on 2026-12-15. Installed versions here are Claude Code 2.1.347, codex-cli 0.177.4 and opencode v2.5.1.

**The main risk is real:** Claude Code currently turns a symlinked `~/.claude/settings.json` into a regular file when it saves settings, on macOS. That bug report (#117152) is on 2.1.346, one version behind yours. So `settings.json` should not be a plain symlink.

## Claude Code

| Item | Facts |
|---|---|
| Global instructions | `~/.claude/CLAUDE.md`, plus `~/.claude/rules/*.md` ([memory](https://code.claude.com/docs/en/memory)) |
| `@path` imports | Relative and absolute paths both work, including `@~/...`. Relative paths resolve from the importing file. Imports can nest up to 4 hops. Imports from user-scope files (`~/.claude/CLAUDE.md`, `~/.claude/rules/`) load without an approval dialog. Only external imports in *project* files trigger the one-time approval dialog. |
| AGENTS.md | Read natively since v2.1.277, but only in the project, and only when no `CLAUDE.md` or `CLAUDE.local.md` exists in the working directory or above it. `/config` → Project instructions can be set to `claude-md-and-agents-md` to read both. There is **no global `~/.claude/AGENTS.md`**. `.agents/` is never read ([memory#agents-md](https://code.claude.com/docs/en/memory)). |
| Project order | managed → `~/.claude/CLAUDE.md` → ancestor `CLAUDE.md`/`.claude/CLAUDE.md` → `CLAUDE.local.md`. Subdirectory files load on demand. |
| Skills | `~/.claude/skills/<name>/SKILL.md`. Personal skills win over project skills. It does not read `~/.agents/skills` ([skills](https://code.claude.com/docs/en/skills)). |
| Commands / subagents / hooks | `~/.claude/commands/*.md`, `~/.claude/agents/*.md`, and hooks in `settings.json` ([claude-directory](https://code.claude.com/docs/en/claude-directory)) |
| Config | `~/.claude/settings.json` (strict JSON). `/config` also writes `~/.claude.json`, and "don't ask again" approvals go to `.claude/settings.local.json` in the project ([settings](https://code.claude.com/docs/en/settings)). |

## OpenAI Codex CLI

| Item | Facts |
|---|---|
| Global instructions | `$CODEX_HOME/AGENTS.override.md`, else `AGENTS.md` (`CODEX_HOME` defaults to `~/.codex`). No import syntax is documented. Combined size is capped at 32 KiB by `project_doc_max_bytes` ([agents-md](https://learn.chatgpt.com/docs/agent-configuration/agents-md)). |
| Project order | Walks from the git root down to the working directory, taking at most one file per directory (`AGENTS.override.md` → `AGENTS.md` → fallback names). Files closer to the working directory come later and win. |
| Skills | `.agents/skills` (from the working directory up to the repo root), `~/.agents/skills`, `/etc/codex/skills`, plus bundled system skills. "Codex supports symlinked skill folders and follows the symlink target" ([build-skills](https://learn.chatgpt.com/docs/build-skills)). |
| Prompts | `~/.codex/prompts/*.md`, top level only. Deprecated in favour of skills ([custom-prompts](https://learn.chatgpt.com/docs/custom-prompts.md)). |
| Subagents | `~/.codex/agents/*.toml` and `.codex/agents/`, with required fields `name`, `description`, `developer_instructions` ([subagents](https://learn.chatgpt.com/docs/agent-configuration/subagents.md)) |
| Hooks | `~/.codex/hooks.json` or `[hooks]` in `config.toml`. On by default. Each hook must be trusted (tracked by hash) through `/hooks` ([hooks](https://learn.chatgpt.com/docs/hooks.md)). |
| Config | `~/.codex/config.toml` (TOML). Precedence: CLI flags > project `.codex/config.toml` (trusted projects only) > profile > user > system ([config-basic](https://learn.chatgpt.com/docs/config-file/config-basic)). Per-project `projects.<path>.trust_level` and `notice.*` keys live in the user file, so Codex writes to it ([config-reference](https://learn.chatgpt.com/docs/config-file/config-reference.md)). |

## Google Antigravity

| Item | Facts |
|---|---|
| Global instructions | `~/.gemini/AGENTS.md`, `~/.gemini/GEMINI.md`, `~/.gemini/config/{AGENTS,GEMINI}.md`, plus `~/.gemini/config/rules/*.md` (these need a `trigger` in frontmatter) ([rules](https://antigravity.google/docs/rules.md)). |
| Imports | `@[label](path)` inlines another file and accepts `~/` and relative paths. Plain `@file` does not inline. Limits are 24 KB per file and 20k tokens for all always-on rules combined. |
| Project | `AGENTS.md`, `GEMINI.md`, `.agents/AGENTS.md`, `.agents/rules/*.md`, from the workspace up to the repo root. All of them are combined; none replaces another. |
| Skills | App/CLI: `~/.gemini/config/skills/`, which wins over `~/.agents/skills/`. IDE: `~/.gemini/config/skills/` (legacy `~/.gemini/antigravity/skills/`). CLI only: `~/.gemini/antigravity-cli/skills`. Workspace: `.agents/skills/`. `~/.claude/skills` is not mentioned ([skills](https://antigravity.google/docs/skills.md)). |
| Agents / hooks / MCP | `~/.gemini/config/agents/`, `~/.gemini/config/hooks.json`, `mcp_config.json`. Workflows are being replaced by skills ([customization-discovery](https://antigravity.google/docs/customization-discovery/), [hooks](https://antigravity.google/docs/hooks.md)). |
| Clash | Gemini CLI also uses `~/.gemini/GEMINI.md` ([gemini-cli#16058](https://github.com/google-gemini/gemini-cli/issues/16058)). |

## OpenCode (now anomalyco/opencode)

| Item | Facts |
|---|---|
| Global instructions | `~/.config/opencode/AGENTS.md`. If that file is missing it falls back to `~/.claude/CLAUDE.md`. Every `AGENTS.md` (or `CLAUDE.md`) up the tree loads, and all are combined ([rules](https://opencode.ai/docs/rules/)). |
| Includes | The `instructions` array in config accepts `~/`, absolute paths, globs and URLs. Inline `@file` loading isn't documented. |
| Skills | Global: `~/.config/opencode/skills`, `~/.claude/skills`, `~/.agents/skills`. Precedence runs `.claude` < `.agents` < opencode dirs < config ([skills](https://opencode.ai/docs/skills/)). |
| Agents / commands | `~/.config/opencode/agents/*.md` and `~/.config/opencode/commands/*.md` ([agents](https://opencode.ai/docs/agents/), [commands](https://opencode.ai/docs/commands/)) |
| Hooks | No settings-style hooks. Hooks come from JS/TS plugins in `~/.config/opencode/plugins/` ([plugins](https://opencode.ai/docs/plugins/)). |
| Config | `~/.config/opencode/opencode.json` or `.jsonc`. Global < project < system < managed ([config](https://opencode.ai/docs/config/)). |

## Symlink risks

- **Claude Code `settings.json` gets replaced by a regular file.** Its atomic save renames a temp file over the symlink ([#117152](https://github.com/anthropics/claude-code/issues/117152), open). A two-hop link chain either fails with EROFS or silently splits the chain ([#78162](https://github.com/anthropics/claude-code/issues/78162)). A re-pointed link is never re-read by the running session ([#116530](https://github.com/anthropics/claude-code/issues/116530)). The settings doc itself says that if another tool generates the file or links it to a read-only copy, your changes don't survive.
- **Claude Code skills.** Symlinked entries under `~/.claude/skills/<name>` are documented as supported, and they work on this machine: your `agent-reach` and `orca-*` links into `~/.agents/skills` load in 2.1.347. **Don't symlink the whole `~/.claude/skills` directory**, though: every skill can then load twice ([#109687](https://github.com/anthropics/claude-code/issues/109687)).
- **Claude Code rules and instruction files.** Symlinks in a *project* `.claude/rules/` are never loaded ([#90523](https://github.com/anthropics/claude-code/issues/90523)), while user-level `~/.claude/rules` symlinks work. The Edit and Write tools refuse to write through a symlinked file and point Claude at the target ([permissions#symlinks](https://code.claude.com/docs/en/permissions); [#66559](https://github.com/anthropics/claude-code/issues/66559)). A `CLAUDE.md` symlinked to `AGENTS.md` can load twice ([#102369](https://github.com/anthropics/claude-code/issues/102369)).
- **Codex.** It used to replace a symlinked `config.toml` on startup ([#6646](https://github.com/openai/codex/issues/6646), closed as "completed" in Jan 2026). A symlinked `SKILL.md` *file* isn't discovered ([#22506](https://github.com/openai/codex/issues/22506), closed as not planned). Symlinked prompts don't work ([#5040](https://github.com/openai/codex/issues/5040), not planned). Directory symlinks can stall custom-agent discovery ([#62453](https://github.com/openai/codex/issues/62453)). Link skill folders, not individual files.
- **OpenCode.**
  - Saving preferences replaces a symlinked `cli.json` ([#45067](https://github.com/anomalyco/opencode/issues/45067)).
  - Edits behind a symlinked `opencode.json` aren't hot-reloaded ([#68900](https://github.com/anomalyco/opencode/issues/68900), on 2.4.5).
  - Hot reload fails when `~/.config/opencode` itself is a symlink ([#54933](https://github.com/anomalyco/opencode/issues/54933), Linux inotify).
  - Edits to agent files behind a symlinked directory are missed until restart ([#58904](https://github.com/anomalyco/opencode/issues/58904)).
  - `AGENTS.md` lookup follows symlinks out of the project and injects instructions twice ([#64799](https://github.com/anomalyco/opencode/issues/64799)).
- **Antigravity.** It has no public issue tracker, so this rests on forum reports only. Junction-linked skills are invisible on Windows ([forum](https://discuss.ai.google.dev/t/antigravity-cli-skills-menu-fails-to-list-skills-on-windows-using-junctions/145746)). A thread titled "Workspace skills under .agents/skills/ are not discovered when using directory symlinks (Antigravity 2.0 macOS)" exists, but I could only see its title. Skill paths have moved between versions, and one user reported all 664 custom skills vanishing after updating to v2.22.0 ([forum](https://discuss.ai.google.dev/t/warning-bitter-experience-664-custom-skills-vanished-instantly-after-updating-to-version-2-22-0/189763)).

## UNCONFIRMED

- Whether Claude Code follows symlinked `~/.claude/commands` or `~/.claude/agents` directories. The docs say nothing, and I found no issues either way.
- Whether a symlinked hook *script* is a problem in Claude Code. The docs say nothing. The only known breakage is the Linux sandbox deleting `~/.claude/hooks` ([#102649](https://github.com/anthropics/claude-code/issues/102649)), which doesn't apply to macOS.
- Whether Codex's current `config.toml` writes preserve a symlink. #6646 is closed but I couldn't find the fixing PR. Also unconfirmed: whether Codex reads `~/.codex/skills` or `~/.claude/skills`, and where hook trust is stored.
- Whether Antigravity follows symlinks on macOS, and where its general settings file lives.
- Whether OpenCode expands `@file` references inside `AGENTS.md`, and whether it reads `~/.claude/agents` or `~/.claude/commands`.

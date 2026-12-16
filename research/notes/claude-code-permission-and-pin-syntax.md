# Claude Code permission rule and marketplace pin syntax

Research agent report, 2026-12-15, saved as returned.

1. **Path syntax.** `Edit(~/agent-forge/global/**)` and `Edit(//Users/daniel/agent-forge/global/**)` both work. A single leading slash is not absolute: "A pattern like `/Users/alice/file` isn't an absolute path. The single leading slash anchors at the settings source, not the filesystem root. Use `//Users/alice/file` for absolute paths." The prefixes, from the table "How path patterns match": `//path` is "Absolute path from filesystem root"; `~/path` is "Path from home directory"; `/path` is "Path relative to the settings source"; `path` or `./path` is "Path relative to current directory." In user settings, `/path` means `~/.claude/path`. Edit covers Write and NotebookEdit: "`Edit` rules apply to all built-in tools that edit files," and "`Write`, `NotebookEdit`, or legacy `MultiEdit`: use `Edit(docs/**)` in place of `Write(docs/**)`." A Read deny also blocks Edit and Write, but the docs say "NotebookEdit isn't covered" by Read, so use an Edit rule for it. Symlinks are matched on both paths: "Deny rules: apply when either the requested path or the file it resolves to matches." Sources: https://code.claude.com/docs/en/permissions.md

2. **Would `~/agent-forge/global/**` match `~/agent-forge/.claude/worktrees/x/global/AGENTS.md`?** No. The `~/` prefix anchors the pattern at home, so the path must start with `/Users/daniel/agent-forge/global/`. The worktree file's path has `.claude/worktrees/x/` between `agent-forge/` and `global/`. The depth shortcut applies only to bare relative patterns such as `secrets/**`: "Every other pattern shape matches at the same depth in every rule type." Source: https://code.claude.com/docs/en/permissions.md

3. **Marketplace pinning.** The key is `ref`, and it goes on the marketplace source object. The docs say: "set `ref` to that commit's full SHA" to keep refreshes from moving a github marketplace. The `sha` field belongs to plugin sources, not marketplace sources:
   ```json
   {
     "extraKnownMarketplaces": {
       "acme-plugins": {
         "source": {
           "source": "github",
           "repo": "acme-corp/plugins",
           "ref": "a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0"
         }
       }
     }
   }
   ```
   A SHA `ref` needs v2.1.324 or later. `autoUpdate` is not documented as a settings key in what I could read. Auto-update is toggled per marketplace in `/plugin`, Marketplaces tab. The docs do not say whether an installed plugin rolls back. My inference is that it stays at its installed version until updated. Sources: https://code.claude.com/docs/en/plugins/marketplace-reference.md and https://code.claude.com/docs/en/plugins/install.md

4. **`onFailure`.** The key is `"onFailure": "block"`, set on the individual hook object beside `type`, `command` and `timeout`. Minimum version is v2.1.295. Example from the docs: `{"type": "command", "command": "node", "args": [...], "onFailure": "block"}`. It applies to `command`, `http` and `mcp_tool` hooks. PreToolUse is covered: a failure blocks the tool call. For SessionStart, the docs do not say whether `onFailure` applies. Exit code 2 on SessionStart lets the session proceed. The field has no effect on Stop, SubagentStop, TaskCompleted, TeammateIdle, or async hooks. Source: https://code.claude.com/docs/en/hooks.md

5. **Print mode and settings flags.**
   - Hooks in `-p`: not stated directly. `--bare` is described as "skip auto-discovery of your hooks," which implies normal `-p` runs load them. User hooks live in `~/.claude/settings.json`, which applies to "All your projects." Sources: https://code.claude.com/docs/en/cli-reference.md and https://code.claude.com/docs/en/hooks.md
   - `--settings` adds to user settings rather than replacing them: "Values you set here override the same keys in your `settings.json` files for this session, but most lists merge with theirs. Keys you omit keep their file-based values."
   - `--setting-sources` exists: "Comma-separated list of setting sources to load (`user`, `project`, `local`)." For example, `claude -p --setting-sources project,local` skips user settings. Managed settings still apply. Source: https://code.claude.com/docs/en/cli-reference.md

Note: the docs map was truncated, so I fetched the pages directly. I could not read the `extraKnownMarketplaces` entry in the settings reference (https://code.claude.com/docs/en/settings-reference.md), which is past the fetched range.

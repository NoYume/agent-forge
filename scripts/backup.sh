#!/usr/bin/env bash
# Archive ~/.claude and ~/.claude.json to ~/Backups/claude-<date>.tar.gz, readable only by the owner.
# The archive holds session keys and tokens, so it stays outside agent-forge.
set -euo pipefail

dest="$HOME/Backups"
out="$dest/claude-$(date +%F).tar.gz"
[[ -e $out ]] && out="$dest/claude-$(date +%F-%H%M).tar.gz"

mkdir -p "$dest"
umask 077
# Sessions keep writing while tar reads, so a "file changed" warning is expected.
files=(.claude)
[[ ! -e $HOME/.claude.json ]] || files+=(.claude.json)
tar -czf "$out" -C "$HOME" "${files[@]}" || [[ -s $out ]]
chmod 600 "$out"
echo "$out  $(du -h "$out" | cut -f1)  $(tar -tzf "$out" | wc -l | tr -d ' ') entries"

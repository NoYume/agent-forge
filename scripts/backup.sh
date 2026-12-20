#!/usr/bin/env bash
# Archive ~/.claude to ~/Backups/claude-<date>.tar.gz, readable only by the owner,
# and keep the five newest archives.
# The archive holds session keys and tokens, so it stays outside agent-forge.
set -euo pipefail

dest="$HOME/Backups"
out="$dest/claude-$(date +%F).tar.gz"
[[ -e $out ]] && out="$dest/claude-$(date +%F-%H%M).tar.gz"

mkdir -p "$dest"
umask 077
# Sessions keep writing while tar reads, so a "file changed" warning is expected.
tar -czf "$out" -C "$HOME" .claude || [[ -s $out ]]
chmod 600 "$out"
# Keep the five newest archives and delete the older ones.
ls -t "$dest"/claude-*.tar.gz | tail -n +6 | xargs rm -f
echo "$out  $(du -h "$out" | cut -f1)  $(tar -tzf "$out" | wc -l | tr -d ' ') entries"

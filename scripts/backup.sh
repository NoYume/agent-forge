#!/usr/bin/env bash
# Archive ~/.claude and ~/.claude.json to ~/Backups/claude-<date>-<time>.tar.gz, readable only by the owner.
# The archive holds session keys and tokens, so it stays outside agent-forge.
set -euo pipefail

dest="$HOME/Backups"
mkdir -p "$dest"
umask 077
# The archive gets its name once it is whole. review/home-guard lets a session add a file to ~/Backups and change none there.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
files=(.claude)
[[ ! -e $HOME/.claude.json ]] || files+=(.claude.json)
for f in "${files[@]}"; do
  [[ ! -L $HOME/$f ]] || { echo "backup.sh: nothing was saved, because $HOME/$f is a link, and the archive would have only that" >&2; exit 1; }
done
# Sessions keep writing while tar reads, so a "file changed" warning is expected.
tar -czf "$tmp/new" -C "$HOME" "${files[@]}" ||
  echo "backup.sh: tar ended with an error. If it names more above than files that changed, the archive lacks those." >&2
entries=$(tar -tzf "$tmp/new" | wc -l) || { echo "backup.sh: nothing was saved, because the archive isn't whole" >&2; exit 1; }
name() { out="$dest/claude-$(date +%F-%H%M%S).tar.gz"; }
name; while [[ -e $out ]]; do sleep 1; name; done
mv "$tmp/new" "$out"
echo "$out  $(du -h "$out" | cut -f1)  ${entries//[[:space:]]/} entries"

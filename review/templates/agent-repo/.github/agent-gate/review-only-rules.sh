#!/usr/bin/env bash
# The review's hook for the Bash tool: review-only-rules.sh <commit>
# It admits one command, the read of REVIEW.md at that commit, and refuses every other. Claude Code
# gives the tool call as JSON on stdin and takes exit 2 as a refusal, with stderr as the reason.
# The command must match to the character, so nothing can be added to it: "git show" with --output
# writes a file.
[[ ${1:-} =~ ^[0-9a-f]+$ ]] || { echo "No command is allowed here." >&2; exit 2; }
want="git show $1:REVIEW.md"
got=$(jq -r '.tool_input.command // ""' 2>/dev/null) || got=''
[[ $got == "$want" ]] && exit 0
echo "Only this command is allowed here: $want" >&2
exit 2

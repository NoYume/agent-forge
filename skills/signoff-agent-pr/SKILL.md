---
name: signoff-agent-pr
description: The owner types this to sign off a flagged agent PR. It shows the PR, asks for a fingerprint, then adds the approved label.
argument-hint: "[PR number]"
disable-model-invocation: true
allowed-tools: Bash(~/agent-forge/review/signoff-agent-pr *) Bash(echo "exit status: *)
---

!`~/agent-forge/review/signoff-agent-pr '$ARGUMENTS' 2>&1; echo "exit status: $?"`

Report the result above to the user in a sentence or two, and run nothing.

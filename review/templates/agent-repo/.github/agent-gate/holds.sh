# shellcheck shell=bash
# A yes/no question to jq. It is sourced, not run. The script that sources it defines die first.

# holds "<what it asks>" <jq arguments>...: 0 when jq answers true, 1 when it answers false or null.
# When jq can't answer, holds calls die "can't tell <what it asks>". A bare jq -e in a condition takes
# that failure for a no. In a subshell, die ends only the subshell.
holds() {
  local what=$1 rc=0; shift
  jq -e "$@" >/dev/null || rc=$?
  (( rc <= 1 )) || die "can't tell $what"
  return "$rc"
}

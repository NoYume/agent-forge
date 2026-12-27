# shellcheck shell=bash
# A yes/no question to jq. It is sourced, not run. The script that sources it defines die first.

# holds "<what it asks>" <jq arguments>...: 1 when the last value jq gives is false or null, 0 when it is
# any other, also 0, "" or []. So the filter should end in a single true or false.
# When jq can't answer, holds calls die "can't tell <what it asks>". A bare jq -e in a condition takes
# that failure for a no. die ends only the shell it runs in, so call holds in the script's own shell: the
# script goes on silently after a holds in <( ), local x=$( ), [[ $( ) ]] or a pipe that is a condition.
holds() {
  local what=$1 rc=0; shift
  jq -e "$@" >/dev/null || rc=$?
  (( rc <= 1 )) || die "can't tell $what"
  return "$rc"
}

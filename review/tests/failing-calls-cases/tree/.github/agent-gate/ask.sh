# shellcheck shell=bash
# ask <question> <file>: whether the file answers true. The script stops when jq can't tell.
ask() {
  local rc=0
  jq -e "$1" "$2" >/dev/null || rc=$?
  (( rc <= 1 )) || die "can't tell $1"
  return "$rc"
}

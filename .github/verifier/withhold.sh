# shellcheck shell=bash
# The rule for a credential in the record of the runs. The PR's own code writes the outputs, so it could
# print something shaped like a key to get rid of a report with failures. So such a hit costs only that
# output, and the results, which come from the exit statuses, stay as they are. verify-trial and
# verify-post source this.
#
# The caller defines clean <file>: text-check on the file, with the path of a hit on stdout.

# The text that goes in place of an output.
withheld="This output held what looks like a credential, so it isn't shown."

# withhold <record.json>: replaces each output that holds a credential, in the file. 0 the file is clean,
# 3 it holds a credential outside the outputs, anything else is clean's error. It writes files beside the
# record, with names that start with its own.
#
# text-check names the first hit only, and a run of it on a large record takes seconds. With a hit in
# each of 32 outputs, a run for each find would outlast the report job. So after the first hit each output
# is checked on its own, and then the whole file once more.
withhold() {
  local file=$1 rc=0 i n
  clean "$file" >"$file.found" || rc=$?
  (( rc == 3 )) || return "$rc"
  # The path holds names from the record, which can be longer than a command line holds. When jq can't read
  # it, the outputs are checked all the same, and the last look at the whole file decides.
  rc=0
  jq -e -n --slurpfile path "$file.found" '$path[0] | length == 3 and .[0] == "runs" and .[2] == "output"' >/dev/null || rc=$?
  (( rc != 1 )) || return 3
  # An output on each line, as JSON.
  jq -c '.runs[].output' "$file" >"$file.outputs" || return 2
  n=$(( $(wc -l <"$file.outputs") ))
  : >"$file.hits"
  for (( i = 0; i < n; i++ )); do
    sed -n "$((i + 1))p" "$file.outputs" >"$file.one" || return 2
    rc=0
    clean "$file.one" >/dev/null || rc=$?
    case $rc in
      0) ;;
      3) echo "$i" >>"$file.hits" ;;
      *) return "$rc" ;;
    esac
  done
  jq -c --rawfile hits "$file.hits" --arg text "$withheld" \
    'reduce ($hits | split("\n")[] | select(. != "") | tonumber) as $i (.; .runs[$i].output = $text)' "$file" >"$file.next" || return 2
  mv "$file.next" "$file" || return 2
  rc=0
  clean "$file" >/dev/null || rc=$?
  return "$rc"
}

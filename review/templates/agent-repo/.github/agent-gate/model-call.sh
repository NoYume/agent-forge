# shellcheck shell=bash
# The call to the model's CLI: the pinned version and its download, the time limit and the two tries.
# It is sourced, not run. The script that sources it sets R, the folder it works in, and grace, the
# seconds between TERM and KILL, and defines die. REVIEW_CLAUDE names the CLI to run, for tests.

cli_url=https://downloads.claude.ai/claude-code-releases/2.1.354/linux-x64/claude
cli_sha256=90de4f327e39b750d9592f5c5254b398f43b5dbc6faa91dc688b7006966ed7e5

seconds() { # seconds <value> <default>: the value when it is a whole number above zero
  if [[ $1 =~ ^[1-9][0-9]*$ ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi
}

# The CLI: the one prepare downloaded and checked, or the one a test names.
cli() {
  if [[ -n ${REVIEW_CLAUDE:-} ]]; then printf '%s' "$REVIEW_CLAUDE"; else printf '%s' "$R/bin/claude"; fi
}

# limited <seconds> <marker file> <command...>: runs the command in a process group of its own and
# gives its status. When it outlives the limit, the marker file is written and the whole group gets
# TERM, then KILL after $grace seconds.
limited() {
  local secs=$1 marker=$2 pid dog rc=0
  shift 2
  set -m
  "$@" &
  pid=$!
  set +m
  ( trap 'exit 0' TERM
    i=0
    while (( i < secs * 5 )); do
      kill -0 "$pid" 2>/dev/null || exit 0
      sleep 0.2
      i=$((i + 1))
    done
    : >"$marker"
    kill -TERM -- "-$pid" 2>/dev/null || true
    i=0
    while (( i < grace * 5 )); do
      kill -0 -- "-$pid" 2>/dev/null || exit 0
      sleep 0.2
      i=$((i + 1))
    done
    kill -KILL -- "-$pid" 2>/dev/null || true
  ) >/dev/null 2>&1 &
  dog=$!
  wait "$pid" 2>/dev/null || rc=$?
  [[ -e $marker ]] || kill "$dog" 2>/dev/null || true
  wait "$dog" 2>/dev/null || true
  return "$rc"
}

# tries <name> <limit in seconds> <check function> <run function>: the step's one or two runs of the CLI.
# Each run's session is appended to <name>.log and its stderr to <name>.err. The check function reads
# the session in $R/<name>.try and returns 0 for a usable one, 1 for one worth a second try, and 2 for
# one that must end the step. Returns 0 with the usable session left in $R/<name>.try, else 1.
tries() {
  local name=$1 limit=$2 check=$3 run=$4 deadline try left rc
  : >"$R/$name.log"; : >"$R/$name.err"
  rm -f "$R/$name.timeout"
  # The first try gets the whole limit, and the second what the first left of it.
  deadline=$((SECONDS + limit)) left=$limit
  for try in 1 2; do
    (( try == 1 )) || left=$((deadline - SECONDS))
    (( left > 0 )) || break
    printf 'try %s\n' "$try" >>"$R/$name.err"
    rc=0
    limited "$left" "$R/$name.timeout" "$run" >"$R/$name.try" 2>>"$R/$name.err" || rc=$?
    cat "$R/$name.try" >>"$R/$name.log"
    if [[ -e $R/$name.timeout ]]; then
      echo "${0##*/}: the model step ran out of time after $limit seconds" >&2
      return 1
    fi
    if (( rc == 0 )); then
      rc=0; "$check" || rc=$?
      case $rc in
        0) return 0 ;;
        2) die "the session's tool list is not the one this step allows" ;;
      esac
    fi
    echo "${0##*/}: try $try of the model step failed" >&2
  done
  return 1
}

# The session a log ends with: the messages from its last init on. A log with two tries holds two.
last_session='[.[] | objects] | (map(.type == "system" and .subtype == "init") | rindex(true)) as $i | if $i == null then [] else .[$i:] end'

# The CLI, at the pinned version, kept only when its checksum is the pinned one.
get_cli() {
  if [[ -z ${REVIEW_CLAUDE:-} ]]; then
    mkdir "$R/bin"
    curl -fsSL --proto '=https' --retry 2 --max-time 120 -o "$R/bin/claude.part" "$cli_url" 2>"$R/api.err" \
      || die "can't download the CLI: $(head -n 1 "$R/api.err")"
    if command -v sha256sum >/dev/null; then got=$(sha256sum "$R/bin/claude.part" | cut -d' ' -f1)
    else got=$(shasum -a 256 "$R/bin/claude.part" | cut -d' ' -f1); fi
    if [[ $got != "$cli_sha256" ]]; then
      rm -f "$R/bin/claude.part"
      die "the downloaded CLI's sha256 is $got, not the pinned $cli_sha256"
    fi
    chmod 700 "$R/bin/claude.part"
    mv "$R/bin/claude.part" "$R/bin/claude"
  fi
}

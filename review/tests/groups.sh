# shellcheck shell=bash
# Runs groups of tests beside each other. The runners whose tests stand in groups load it, and it is not a program of its own.
# A group is a function that counts its tests in n and the failed ones in fail, as the runner does. The runner sets tmp, n and
# fail, has a function bad, and calls groups_so_far in its EXIT trap when it didn't get to its end.
groups_open=''

# run_groups [-m] <prefix>: runs each function whose name begins with the prefix, so a new group is never left out. When all have
# ended, it prints what each one printed and adds up their counts. Call it on a line of its own, because set -e doesn't hold in
# the groups of a call in a condition. -m gives each group a process group of its own, for tests that send INT: it stays ignored
# in any other background job.
run_groups() {
  local own='' group gn gfail
  if [[ $1 == -m ]]; then own=1; shift; fi
  groups_open=$(compgen -A function "$1") || { bad "no group of tests begins with $1"; return 0; }
  for group in $groups_open; do
    [[ -z $own ]] || set -m
    ( trap - EXIT; set +m; n=0 fail=0; "$group"; echo "$n $fail" >"$tmp/$group.counts" ) >"$tmp/$group.out" 2>&1 &
    [[ -z $own ]] || set +m
  done
  wait
  for group in $groups_open; do
    cat "$tmp/$group.out"
    # A group that stopped before its end wrote no counts. review/checks/failing-calls/check looks for these words in what the
    # runner printed, so they change in both places.
    if read -r gn gfail 2>/dev/null <"$tmp/$group.counts"; then n=$((n + gn)); fail=$((fail + gfail)); else bad "$group stopped before its end"; fi
  done
  groups_open=''
}

# groups_so_far: what the groups printed until now, for a run that is cut off before run_groups prints it.
groups_so_far() {
  local group
  for group in $groups_open; do
    cat "$tmp/$group.out" 2>/dev/null || :
    [[ -s $tmp/$group.counts ]] || echo "$group did not get to its end"
  done
}

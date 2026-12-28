# shellcheck shell=bash
# The app's reports on a commit, which verify-pick and verify-post source. A report is the check run
# "verifier report" that the app wrote: only the app that made a check run can change it.
#
# The caller defines die <message>.

# The app's id, as in review/signoff-agent-pr. A slug changes when the app is renamed, and another app
# can then take the old one.
APP_ID=6294574
CHECK_NAME='verifier report'

# reports <owner/repo> <sha> <pr> <out file>: writes a JSON array of the states of this PR's reports on
# the commit, newest first. A state names its PR, because two PRs can share a commit.
reports() {
  local out=$4 enc
  enc=$(jq -rn --arg n "$CHECK_NAME" '$n | @uri') || die "can't encode the check's name"
  gh api --paginate "repos/$1/commits/$2/check-runs?check_name=$enc&filter=all&per_page=100" \
    >"$out.pages" 2>"$out.err" || die "can't list the checks on $2: $(head -n 1 "$out.err")"
  jq -s -c --argjson app "$APP_ID" --arg name "$CHECK_NAME" --argjson pr "$3" '
    [.[].check_runs[] | select(.name == $name and .app.id == $app and .status == "completed")]
    | sort_by(.id) | reverse
    | map(.output.text // "" | try fromjson catch null | select(type == "object" and .pr == $pr))' \
    "$out.pages" >"$out" 2>/dev/null || die "the checks on $2 are not in the shape GitHub lists them"
}

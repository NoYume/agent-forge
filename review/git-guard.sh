#!/usr/bin/env bash
# PreToolUse(Bash) guard for git and gh. It runs in every permission mode, including
# bypass, so it holds the rules that must never depend on a model's judgement.
#
# Everywhere:
#   - `gh pr merge` only with --auto, never --admin; no merging through `gh api`.
#   - The `approved` label is the user's sign-off: Claude never adds it, and never
#     removes `needs-review` (risk-gate workflows read both).
#   - No ruleset, branch protection or repo settings changes; no skipping git hooks.
#   - `agent-automerge resume` and changes to the gate's and the review's variables
#     (AGENT_AUTOMERGE, AGENT_GATE_MODEL, AGENT_REVIEW_MODE, AGENT_APP_CLIENT_ID) are the
#     user's; Claude may pause with `agent-automerge pause`.
#   - The review token and the app's key in the Keychain are never read, and the environments
#     and their secrets are never written: only `agent-repo-setup` does either.
#   - Running `signoff-agent-pr` or its Touch ID helper `touchid.swift` is the user's.
# Commits and pushes, in every repo (linked worktrees count as their main repo):
#   - Claude commits on its own branches, never on main, master or dev. The first commit of
#     a brand-new repo is the exception.
#   - Claude never pushes main, master or dev.
#   - In ~/.claude/git-repo-overrides (one absolute path per line, # for comments), a path
#     followed by `push-main` lets Claude commit on and push main or master in that repo.
# When Claude may commit (after the user's approval, or on its own when autonomous) is
# set by "Agent PR workflow" in ~/agent-forge/global/AGENTS.md; a hook can't tell those apart.

input=$(cat)
cmd=$(jq -r '.tool_input.command // ""' <<<"$input")
cwd=$(jq -r '.cwd // ""' <<<"$input")
overrides_file=${GIT_GUARD_OVERRIDES:-$HOME/.claude/git-repo-overrides}

deny() {
  jq -n --arg r "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
  exit 0
}
has() { grep -Eq -- "$1" <<<"$cmd"; }

w='(^|[^[:alnum:]_-])'                                   # start of a word
git_re="${w}git([[:space:]]+-[cC][[:space:]]+[^[:space:]]+)*[[:space:]]+"
write_method='(-X|--method)[[:space:]=]*(POST|PUT|PATCH|DELETE)|(^|[[:space:]])(-f|-F|--field|--raw-field|--input)([[:space:]=])'

# --- Rules that hold in every repo ---------------------------------------------------

if has "${w}gh[[:space:]]+pr[[:space:]]+merge([[:space:]]|$)"; then
  if has '--admin' || ! has '(^|[[:space:]])--auto([[:space:]]|$)'; then
    deny "Only 'gh pr merge <n> --auto --rebase' is allowed: GitHub merges once the required checks pass. Merging now, or with --admin, is the user's call."
  fi
fi

if has "${w}gh[[:space:]]+api" && has 'pulls/[^[:space:]]+/merge([^[:alnum:]_]|$)|mergePullRequest|enablePullRequestAutoMerge'; then
  deny "Merge PRs only with 'gh pr merge <n> --auto --rebase'."
fi

label_cmd="${w}gh[[:space:]]+(pr|issue)[[:space:]]+(create|edit)|${w}gh[[:space:]]+(api|label)|${w}curl[[:space:]]"
if has "$label_cmd"; then
  if has "(--add-label|--label|${w}-l|labels|${w}gh[[:space:]]+label)[^;&|]*${w}approved([^[:alnum:]_-]|$)"; then
    deny "The 'approved' label is the user's sign-off on a flagged PR. Leave it for the user."
  fi
  # DELETE counts as an HTTP method or in `gh label delete`, not as a word inside a --jq filter.
  if has 'needs-review' && has "--remove-label|(-X|--method|--request)[[:space:]=]*[Dd][Ee][Ll][Ee][Tt][Ee]|${w}gh[[:space:]]+label[[:space:]]+(delete|edit)|removeLabels|clearLabels"; then
    deny "Only the user clears 'needs-review'. Leave the label on and tell the user the PR is waiting for them."
  fi
  # The GraphQL mutation takes a label's id, so the command can't be checked for which label it is.
  if has "${w}gh[[:space:]]+api|${w}curl[[:space:]]" && has 'deleteLabel'; then
    deny "Deleting a label through GraphQL could remove 'needs-review'. Leave labels alone and tell the user."
  fi
  # The method matches in any case. PATCH on an issue with a labels field replaces every label too.
  if has "${w}gh[[:space:]]+api|${w}curl[[:space:]]" && has 'labels' \
    && { grep -Eqi -- '(-X|--method|--request)[[:space:]=]*(PUT|DELETE)|removeLabels|clearLabels' <<<"$cmd" \
         || { grep -Eqi -- '(-X|--method|--request)[[:space:]=]*PATCH' <<<"$cmd" && has 'issues/[0-9]+'; }; }; then
    deny "Replacing or deleting PR labels through the API could drop 'needs-review'. Add labels with 'gh pr edit <n> --add-label <name>'."
  fi
fi

if has "${w}gh[[:space:]]+repo[[:space:]]+(edit|delete|rename|archive)|${w}gh[[:space:]]+ruleset[[:space:]]+(create|edit|delete)"; then
  deny "Repo settings and rulesets are the user's. Give the user the command instead."
fi
if has "${w}gh[[:space:]]+api" && has "$write_method"; then
  if has 'rulesets|/protection|repos/[^/[:space:]]+/[^/[:space:]]+/?([[:space:]\"'"'"']|$)'; then
    deny "Repo settings, rulesets and branch protection are the user's. Give the user the command instead."
  fi
fi

# agent-automerge: an agent may pause auto-merge, only the user resumes it. This denies running
# `resume` (after the script's name and any flags, in one simple command), not naming the file.
if has "${w}agent-automerge[\"']?([[:space:]]+-[^[:space:];&|]*)*[[:space:]]+[\"']?resume([^[:alnum:]_-]|$)"; then
  deny "Only the user resumes auto-merge ('agent-automerge resume'). Pausing is allowed: 'agent-automerge pause'."
fi
# The sign-off script and its Touch ID helper are the user's: the script adds the `approved` label
# after a fingerprint. The block below runs only when the command text names `signoff-agent-pr` or
# `touchid.swift`. Inside it, a command that runs one of the files (by its name or through a shell,
# `eval`, `env`, `xargs`, a loop, an `if` or `swift`) is denied, and one that only names them (grep,
# cat, git add) is allowed; quotes and backslashes inside a name are ignored. A command with a `claude`
# run anywhere in it that names `signoff-agent-pr` is denied too. That one is a tripwire: it does not
# see a prompt that comes from a file or is built at run time, and the fingerprint prompt is the check
# that holds. The command is cut into simple commands at ; & | ( ) and backticks outside quotes (and at
# $( and backticks inside double quotes). A name inside a quoted string that is not run is not caught,
# nor one built at run time or by a glob. Where the command can't be cut (no awk) or is too long to
# check in the hook's time, it is denied.
# The longest command checked, in bytes (the C locale counts a multibyte character as several, which only errs
# toward denying). Bash 3.2 is quadratic on a backslash-heavy command in a multibyte locale: 8000 took 20 s there.
signoff_max=4000
signoff_too_long() { local LC_ALL=C; (( ${#cmd} > signoff_max )); }
# One simple command per line, and a line of \001PIPE where a | was. Each is written as soon as it
# is cut, so a long word costs a pass over it, not a copy per character.
simple_commands() {
  printf '%s' "$cmd" | LC_ALL=C awk 'BEGIN { RS = "\001" } {
    s = $0; n = length(s); q = ""; st = 1
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1)
      if (c == "\\" && q != "\047") { i++; continue }
      if (q == "\047") { if (c == "\047") q = ""; continue }
      if (q == "\"") {
        if (c == "\"") q = ""
        else if (substr(s, i, 2) == "$(") { print substr(s, st, i - st); i++; st = i + 1 }
        else if (c == "`") { print substr(s, st, i - st); st = i + 1 }
        continue
      }
      if (c == "\047" || c == "\"") { q = c; continue }
      if (c ~ /[;&|()`]/) {
        print substr(s, st, i - st)
        if (c == "|") print "\001PIPE"
        st = i + 1
      }
    }
    print substr(s, st)
  }' 2>/dev/null
}
# The leading option words of a command (those before the first word that is not one), padded with
# spaces. -n and -typecheck count only there. A word starting with + is one too: `bash -n +n` runs.
lead_options() {
  lead=' '
  local w
  for w in "$@"; do
    [[ $w == -* || $w == +* ]] || break
    lead+="$w "
  done
}
runs_signoff() {
  local LC_ALL=C   # bytes, as in the awk: bash 3.2 is quadratic on multibyte text, and nothing here needs it
  local segs seg claude_run=0 words i w base lead names='(signoff-agent-pr|touchid\.swift)([^[:alnum:]_-]|$)'
  segs=$(simple_commands) || return 2
  while IFS= read -r seg; do
    [[ $seg == $'\001PIPE' ]] && continue
    seg=${seg//[\"\'\\]/}
    [[ $seg == *[![:space:]]* ]] || continue
    read -ra words <<<"$seg"
    i=0
    while (( i < ${#words[@]} )); do
      w=${words[i]}
      case $w in
        command) [[ ${words[i + 1]:-} == -[vV] ]] && continue 2; i=$((i + 1)) ;;
        '>'|'>>'|'<') i=$((i + 2)) ;;
        *=*|-*|[0-9]*|'>'*|'<'*|'{'|'!'|do|then|else|elif|if|while|until|env|exec|nohup|time|nice|sudo|xargs|builtin|timeout|xcrun) i=$((i + 1)) ;;
        *)
          # A wrapper by its path (/usr/bin/env) is still a wrapper.
          if [[ $w != *=* ]]; then
            case ${w##*/} in
              do|then|else|elif|if|while|until|env|exec|nohup|time|nice|sudo|xargs|builtin|timeout|xcrun) i=$((i + 1)); continue ;;
            esac
          fi
          break ;;
      esac
    done
    if (( i < ${#words[@]} )); then
      base=${words[i]##*/}
      lead_options "${words[@]:i+1}"
      local rest=" ${words[*]:i+1} "
      case $base in
        signoff-agent-pr) return 0 ;;
        swift*) [[ $rest =~ touchid\.swift([^[:alnum:]_-]|$) && $lead != *" -typecheck "* ]] && return 0 ;;
        source|.|eval) [[ $rest =~ $names ]] && return 0 ;;
        bash|sh|zsh|dash|ksh|fish)
          # -n alone is a syntax check; with -c the string runs, wherever the -n stands, and a + option
          # (+n) turns -n off again.
          if [[ $rest =~ $names ]]; then
            [[ $lead =~ [[:space:]]-[a-zA-Z]*n[a-zA-Z]*[[:space:]] && ! $lead =~ [[:space:]]-[a-zA-Z]*c[a-zA-Z]*[[:space:]] && $lead != *" +"* ]] || return 0
          fi ;;
        claude) claude_run=1 ;;
      esac
    fi
  done <<<"$segs"
  # A tripwire: any claude run in a command that names the script is denied, wherever the name ends up.
  # It does not see a prompt that comes from a file or is built at run time; the fingerprint prompt is
  # the check that holds.
  if (( claude_run )) && [[ $cmd == *signoff-agent-pr* || $(tr -d "\"'\\\\" <<<"$cmd") == *signoff-agent-pr* ]]; then return 0; fi
  return 1
}
if grep -Eq -- "signoff-agent-pr|touchid\.swift" < <(tr -d "\"'\\\\" <<<"$cmd"); then
  could_not_check="The guard could not check this command for a sign-off run (it is too long, or it could not be parsed). Put long text in a file with the Write tool and pass the file."
  if signoff_too_long; then
    deny "$could_not_check"
  fi
  runs_signoff; rc=$?
  if (( rc == 0 )); then
    deny "Signing off a PR is the user's: '/signoff-agent-pr' asks for a fingerprint, then adds 'approved'. Leave the PR waiting and tell the user."
  elif (( rc != 1 )); then
    deny "$could_not_check"
  fi
fi
# The gate's and the review's repo variables are the user's to change. Reading them is fine. A
# variable's name is not case-sensitive, so neither is this match.
gate_var='AGENT_(AUTOMERGE|GATE_MODEL|REVIEW_MODE|APP_CLIENT_ID)'
gate_var_reason="AGENT_AUTOMERGE, AGENT_GATE_MODEL, AGENT_REVIEW_MODE and AGENT_APP_CLIENT_ID are the user's to change. Pause with 'agent-automerge pause'; the user resumes."
api_write="$write_method|(--request)[[:space:]=]*(POST|PUT|PATCH|DELETE)|(^|[[:space:]])(-d|--data[a-z-]*|--json)([[:space:]=]|$)"
if grep -Eqi -- "${w}gh[[:space:]]+variable[[:space:]]+(set|delete)([[:space:]][^;&|]*)?[[:space:]][\"']?${gate_var}[\"']?([^[:alnum:]_]|\$)" <<<"$cmd"; then
  deny "$gate_var_reason"
fi
if has "${w}gh[[:space:]]+api|${w}curl[[:space:]]" && has "$api_write" && grep -Eqi -- "$gate_var" <<<"$cmd"; then
  deny "$gate_var_reason"
fi

# The Keychain holds the review token and the app's key. Asking whether an item is there is fine.
# Asking for its value (-w, -g) is not, wherever in the command the item's name and the flag are, and
# neither is dumping the Keychain.
if has "${w}security[[:space:]]+dump-keychain" ||
   { has "${w}security[[:space:]]" && has 'claude-review-oauth|agent-forge-app-key' && has '[[:space:]]-[[:alpha:]]*[wg][[:alpha:]]*([^[:alnum:]_-]|$)'; }; then
  deny "The Keychain holds the review token and the app's key. Only agent-repo-setup reads them."
fi

# The environments hold those two secrets and say which branch may read them. Listing them is fine.
if has "${w}gh[[:space:]]+secret[[:space:]]+(set|delete|remove)([[:space:]][^;&|]*)?[[:space:]](--env([[:space:]=]|$)|-e)" ||
   { has "${w}gh[[:space:]]+api|${w}curl[[:space:]]" && has "$api_write" && has '(repos|repositories)/[^[:space:]]*/environments'; }; then
  deny "Environments and their secrets are set by agent-repo-setup."
fi

if has "${git_re}.*(--no-verify|core\.hooksPath)|${git_re}commit([[:space:]]+[^;&|]*)?[[:space:]]-n([[:space:]]|$)"; then
  deny "Git hooks always run. Fix whatever the hook reports instead of skipping it."
fi

# --- Commits and pushes ---------------------------------------------------------------

commit_re="${git_re}(commit|am|cherry-pick|revert)([[:space:]]|$)|(merge|rebase|cherry-pick|revert)[[:space:]]+--continue"
push_re="${git_re}push([^;&|]*)"
is_commit=0; is_push=0
has "$commit_re" && is_commit=1
[[ $cmd =~ $push_re ]] && { is_push=1; push_args=${BASH_REMATCH[3]}; }
(( is_commit || is_push )) || exit 0

unquote() { local s=${1#[\"\']}; s=${s%[\"\']}; printf '%s' "${s/#\~/$HOME}"; }

# Which repo is the command aimed at: `git -C <dir>`, else a leading `cd <dir> &&`, else cwd.
dir=$cwd
if [[ $cmd =~ git[[:space:]]+-C[[:space:]]+([^[:space:]]+) ]]; then
  dir=$(unquote "${BASH_REMATCH[1]}")
elif [[ $cmd =~ ^[[:space:]]*cd[[:space:]]+([^[:space:]\;\&\|]+) ]]; then
  dir=$(unquote "${BASH_REMATCH[1]}")
fi
[[ $dir = /* ]] || dir=$cwd/$dir

common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
repo=
[[ -n $common ]] && repo=$(cd "${common%/.git}" 2>/dev/null && pwd -P)
branch=$(git -C "$dir" branch --show-current 2>/dev/null)

push_main=0
if [[ -n $repo && -f $overrides_file ]]; then
  while IFS= read -r line; do
    line=${line%%#*}
    read -r path flags <<<"$line"
    [[ -n $path ]] || continue
    if [[ $(cd "$(unquote "$path")" 2>/dev/null && pwd -P) == "$repo" ]]; then
      [[ " $flags " == *" push-main "* ]] && push_main=1
      break
    fi
  done < "$overrides_file"
fi
protected='main|master|dev'
(( push_main )) && protected='dev'

if (( is_commit )) && [[ -n $repo && $branch =~ ^($protected)$ ]]; then
  # The first commit of a brand-new repo has nowhere else to go.
  if git -C "$dir" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    deny "Commit on your own branch, not on $branch: <type>/<description> when the user is directing you, agent/<type>/<description> in a worktree when you're autonomous. See 'Agent PR workflow' in ~/agent-forge/global/AGENTS.md."
  fi
fi

if (( is_push )) && [[ -n $repo ]]; then
  if [[ $push_args =~ ([[:space:]]|:|\+)(refs/heads/)?($protected)([[:space:]]|$) ]]; then
    deny "Claude pushes only its own branches. Changes reach ${BASH_REMATCH[3]} through a PR: gh pr create --base dev."
  fi
  # A bare `git push` (no branch named) from main or dev pushes that branch.
  if [[ $branch =~ ^($protected)$ && ! $push_args =~ [/:] ]]; then
    deny "This would push $branch. Push your own branch instead."
  fi
fi

exit 0

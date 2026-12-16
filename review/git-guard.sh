#!/usr/bin/env bash
# PreToolUse(Bash) guard for git and gh. It runs in every permission mode, including
# bypass, so it holds the rules that must never depend on a model's judgement.
#
# Everywhere:
#   - `gh pr merge` only with --auto, never --admin; no merging through `gh api`.
#   - The `approved` label is the user's sign-off: Claude never adds it, and never
#     removes `needs-review` (risk-gate workflows read both).
#   - No ruleset, branch protection or repo settings changes; no skipping git hooks.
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
  if has 'needs-review' && has "--remove-label|[Dd][Ee][Ll][Ee][Tt][Ee]|${w}gh[[:space:]]+label[[:space:]]+edit|removeLabels|clearLabels"; then
    deny "Only the user clears 'needs-review'. Leave the label on and tell the user the PR is waiting for them."
  fi
  if has "${w}gh[[:space:]]+api|${w}curl[[:space:]]" && has 'labels' && has '(-X|--method)[[:space:]=]*(PUT|DELETE)|removeLabels|clearLabels'; then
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

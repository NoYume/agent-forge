# A ruleset as GitHub answers it, for the agent-repo-setup tests. $sent is the body it was sent. With null it is the
# ruleset that setup makes: 1 is agent-pr: dev and 2 is agent-pr: default branch, with the checks in $checks. Those are
# comma-separated. Each is tied to GitHub Actions, or to the app id after an @. A check that ends in @ is tied to nothing.
# GitHub adds fields of its own to the record and to its rules, and it orders the rules its own way.
def checks: $checks | split(",") | map(split("@") |
  if length == 1 then {context: .[0], integration_id: 15368} elif .[1] == "" then {context: .[0]}
  else {context: .[0], integration_id: (.[1] | tonumber)} end);
def pull_request($method; $threads): {type: "pull_request", parameters: {required_approving_review_count: 0,
  dismiss_stale_reviews_on_push: false, require_code_owner_review: false, require_last_push_approval: false,
  required_review_thread_resolution: $threads, allowed_merge_methods: [$method]}};
def made: {target: "branch", enforcement: "active", bypass_actors: []} +
  if $id == 1 then {name: "agent-pr: dev", conditions: {ref_name: {exclude: [], include: ["refs/heads/dev"]}},
    rules: [{type: "required_linear_history"}, pull_request("rebase"; true)]}
  else {name: "agent-pr: default branch", conditions: {ref_name: {exclude: [], include: ["~DEFAULT_BRANCH"]}},
    rules: [pull_request("merge"; false)]} end |
  .rules += [{type: "deletion"}, {type: "non_fast_forward"},
    {type: "required_status_checks", parameters: {strict_required_status_checks_policy: false, required_status_checks: checks}}];
($sent // made) + {id: $id, source_type: "Repository", source: "NoYume/stub", node_id: "RRS_stub",
  created_at: "2026-12-18T07:21:19.753-06:00", updated_at: "2026-12-20T17:50:16.157-06:00", current_user_can_bypass: "never",
  _links: {self: {href: "https://api.github.com/repos/NoYume/stub/rulesets/\($id)"}}} |
.rules |= (sort_by(.type) | map(
  if .type == "pull_request" then .parameters += {required_reviewers: [], require_extra_approval_for_unattributed_changes: true}
  elif .type == "required_status_checks" then .parameters += {do_not_enforce_on_create: false} else . end))

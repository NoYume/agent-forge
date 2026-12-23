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
#   - Every commit and push in a command is judged by the folder and the branch the command has reached by
#     then (`cd`, `git -C`, `git checkout`, `git switch`). In a new folder (`cd "$(mktemp -d)"`) a commit is
#     allowed, and a push that names one of those branches is not.
#   - Not seen: a git alias, a script that was already in a file, and a string handed to
#     another program (tmux, watch).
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
# gh takes a method in any case, and --request is curl's name for the flag.
write_method='(-X|--method|--request)[[:space:]="'\'']*([Pp][Oo][Ss][Tt]|[Pp][Uu][Tt]|[Pp][Aa][Tt][Cc][Hh]|[Dd][Ee][Ll][Ee][Tt][Ee])|(^|[[:space:]])(-f|-F|--field|--raw-field|--input)([[:space:]=])'
api_write="$write_method|(^|[[:space:]])(-d|--data[a-z-]*|--json)([[:space:]=]|$)"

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
repo_url='repos/[^/[:space:]]+/[^/[:space:]]+/?([[:space:]\"'"'"']|$)'
settings="Repo settings, rulesets and branch protection are the user's. Give the user the command instead."
if has "${w}gh[[:space:]]+api" && has "$write_method" && has "rulesets|/protection|$repo_url"; then deny "$settings"; fi   # curl: judge_curl, below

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

skipped_hooks="Git hooks always run. Fix whatever the hook reports instead of skipping it."
# Git takes a long option by any unambiguous start (--no-veri, and --no-v for `git am`), and a config key in any case.
if grep -Eqi -- "${w}git[[:space:]]+.*(--no-v(er?)?([^[:alnum:]-]|$)|--no-veri|core\.hooksPath)" <<<"$cmd"; then
  deny "$skipped_hooks"
fi

# --- Commits, pushes and curl calls that change settings ------------------------------

if ! { [[ $cmd == *git* ]] && grep -Eq -- '(^|[^[:alnum:]_])(commit|am|cherry-pick|revert|push)([^[:alnum:]_-]|$)|--continue' < <(tr -d "\"'\\\\" <<<"$cmd"); } &&
   ! { [[ $cmd == *curl* ]] && has 'rulesets|/protection|repos/'; }; then
  exit 0
fi

# Reads $1 the way a shell does (quotes, $( ), backticks, heredocs, comments, redirections) and prints, in the
# order they run, the simple commands that matter here. One per line, its fields separated by \037:
#   run <chain> <1|0> <1|0> <words>   a command that has a word such as git, cd or bash in it, or that sets a
#                               variable. The first flag is 1 when `&&` follows it, the second when it is sure to
#                               run: nothing it waits for, no `if`
#   text <chain> <string>       a heredoc, a here-string or the words of an `echo` or a `printf` that a shell reads, or
#                               that go to a file which the command runs (`bash x.sh`, `./x.sh`)
#   ( and )                     a subshell or a substitution, one in an unquoted heredoc too: a `cd` in it ends with it
#   clones                      printed first: the command clones a repo
# Commands joined by `&&` share a chain: each runs only if the ones before it worked. A chain inside parentheses
# has the outer chain's number in front (2.5 is inside 2).
# Words come without their quotes, and with \036 for a newline. A `git` inside a string is text, not a command.
# Exits 3 when a quote or a parenthesis never closes (then the text was not read the way the shell reads it), and
# when there is more to judge than the hook's time allows: 100 lines, or 5000 words in one command.
read_commands() {
  printf '%s' "$1" | LC_ALL=C awk '
  # A word grows in parts, so that a long one is not copied once per character.
  function add(s) { part = part s; has = 1; if (length(part) > 250) { word = word part; part = "" } }
  function end_word() {
    if (!has) return
    word = word part
    if (redirect == "<<") { heredoc[++waiting] = word; expands[waiting] = !quoted; pipe_of[-waiting] = pipe }
    else if (redirect == "<<<") text(word)
    else if (redirect ~ />/) files[pipe] = files[pipe] "\037" base(word)
    else if (redirect == "") {
      if (word ~ /^([^=]*\/)?(git|cd|pushd|popd|eval|curl|ssh)$/ || (at && word ~ /^(rm|mkdir|\$(\{[A-Za-z0-9_]+\}|[A-Za-z0-9_]+))$/)) keep = 1
      if (script == 2) script = 1
      else if (script) {   # the first word after a shell that is no option, unless -c or -n comes before it
        if (word !~ /^[-+]/) { ran[base(word)]; shell[pipe] = 0 }   # so it reads no commands from elsewhere
        if (word !~ /^[-+]/ || word ~ /^-[a-zA-Z]*[cns]/) script = 0
        else if (word ~ /[oO]$/) script = 2
      }
      if (word ~ /^([^=]*\/)?(ba|z|da|k|fi)?sh$/ || (at && word ~ /^(source|\.)$/)) {
        if (last !~ /^(-s|--shell)$/) keep = shell[pipe] = script = 1   # not in `shellcheck -s bash x.sh`
      } else if (word ~ /^([^=]*\/)?ssh$/) shell[pipe] = 1
      if (tee) files[pipe] = files[pipe] "\037" base(word)
      if (at && word == "tee") tee = 1
      if (at && word ~ /^(echo|printf)$/) { says = length(line word) + 3; printf_ = word == "printf" }
      if (at) {   # no word yet but variables, options and commands that run another one
        if (word ~ /^[A-Za-z_][A-Za-z0-9_]*=/) sets = 1
        else if (word ~ /\//) ran[base(word)]
        at = word ~ /^([A-Za-z_][A-Za-z0-9_]*=.*|-.*|[0-9.]+[smhd]?|sudo|env|time|nohup|nice|timeout|exec|command|builtin|xargs|export|local|declare|readonly|typeset|if|while|until|then|do|else|elif|!|\{)$/
      }
      last = word
      if (leads) {   # still among the words a command can start with
        if (word ~ /^(if|for|while|until|case|select|\{)$/) block++
        if (word ~ /^(fi|done|esac|\})$/ && block) block--
        leads = word ~ /^(if|while|until|then|do|else|elif|!|\{)$/
      }
      line = line "\037" word; count++
    }
    word = part = redirect = ""; has = joins = quoted = 0
  }
  # Keeps a string that a shell may read. Which ones are read is clear at the end.
  function text(s) { out[++m] = "text\037" outer chain "\037" s; from[m] = 0; pipe_of[m] = pipe; free++ }
  function base(path) { sub(/.*\//, "", path); return path }
  function end_command(joined) {
    end_word(); redirect = ""
    if (line ~ /\037(gh\037repo|([^\037]*\/)?git(\037-[cC]\037[^\037]*|\037-[^\037]*)*)\037clone\037/) clones = 1
    if (sets && !keep) { if (length(line) > 2000 || ++setters > 300) sets = 0; else free++ }
    if (keep || sets) { out[++m] = "run\037" outer chain "\037" joined "\037" (fresh && !block && outer == "") line; if (count > 5000) exit 3 }
    if (says) {   # `printf` may put each word on a line of its own
      line = substr(line, says); gsub(/\\n/, "\036", line); if (printf_) gsub(/\037/, "\036", line); else gsub(/\037/, " ", line)
      text(line)
    }
    line = last = ""; keep = sets = script = count = fresh = tee = says = 0; leads = at = 1
  }
  function end_pipe() { pipe = ++pipes; within[pipe] = d ? piped[d] : 0 }
  function end_chain() { end_command(0); chain = ++chains; fresh = 1; end_pipe() }
  # kind is "(" for a subshell, and "$" or "`" for a substitution, which is part of the word around it.
  function open(kind) {
    if (kind == "(" && redirect == "") end_command(0)
    d++; kinds[d] = kind; starts[d] = i; quotes[d] = q; words[d] = word part; haves[d] = has
    lines[d] = line; keeps[d] = keep; redirects[d] = redirect; outers[d] = outer; inner[d] = chain
    scripts[d] = script; blocks[d] = block; freshes[d] = fresh; leadses[d] = leads; ats[d] = at; setses[d] = sets; lasts[d] = last
    tees[d] = tee; sayses[d] = says; printfs[d] = printf_; piped[d] = pipe; end_pipe()
    script = block = sets = tee = says = 0; leads = at = 1; last = ""
    outer = outer chain "."; chain = ++chains
    q = word = part = line = redirect = ""; has = keep = 0
    out[++m] = "("
    if (m - free > 100) exit 3
  }
  function close_it(   k, s) {
    end_command(0)
    if (out[m] == "(") m--; else out[++m] = ")"
    q = quotes[d]; word = words[d]; part = ""; has = haves[d]; line = lines[d]; keep = keeps[d]; redirect = redirects[d]
    outer = outers[d]; chain = inner[d]; script = scripts[d]; block = blocks[d]; fresh = freshes[d]; leads = leadses[d]
    at = ats[d]; sets = setses[d]; last = lasts[d]; tee = tees[d]; says = sayses[d]; printf_ = printfs[d]; pipe = piped[d]
    if (kinds[d] != "(" || redirect != "") {
      for (k = starts[d]; k <= i && k < starts[d] + 200; k++) s = s (C[k] == "\n" ? "\036" : C[k])
      add(s)
    }
    d--
  }
  # The heredocs that wait for this newline. One whose last line never comes was no heredoc (1 << 2).
  function read_heredocs(   h, k, s, bodies, first, last_of, end, was, depth) {
    for (h = 1; h <= waiting; h++) {
      if (heredoc[h] in absent) continue
      absent[heredoc[h]]; s = ""
      for (k = i + 1; k <= n + 1; k++) {
        if (k <= n && C[k] != "\n") { if (length(s) < 256) s = s C[k]; continue }
        sub(/^\t+/, "", s)
        if (s == heredoc[h]) { delete absent[s]; out[++m] = "text\037" outer chain; pipe_of[m] = pipe_of[-h]; from[m] = i + 1; to[m] = k - length(s) - 1
          if (expands[h]) { first[++bodies] = from[m]; last_of[bodies] = to[m] - 1 }
          i = k; break
        }
        s = ""
      }
    }
    waiting = 0; end = i; was = joins; depth = d
    for (h = 1; h <= bodies; h++) {   # a shell runs the substitutions in a body whose last line was named without quotes
      scan(first[h], last_of[h], "<")
      if (d != depth) exit 3
      word = part = q = ""; has = 0
    }
    i = end; joins = was
  }
  # Whether a shell reads the text out[k], from its pipeline or one around it, or the command runs a file it goes to.
  function is_run(k,   p, names, j) {
    for (p = pipe_of[k]; p; p = within[p]) {
      if (shell[p]) return 1
      for (j = split(files[p], names, "\037"); j > 1; j--) if (names[j] in ran) return 1
    }
    return 0
  }
  # Reads the characters from start to stop. in_q is the quote they are in: "<" is a heredoc, where only a
  # backslash and a substitution mean something.
  function scan(start, stop, in_q,   c) {
    q = in_q
    for (i = start; i <= stop; i++) {
      c = C[i]
      if (q == "\047") { if (c == q) q = ""; else add(c == "\n" ? "\036" : c); continue }
      if (q == "$") {   # $\047 \047, where a backslash escapes
        if (c == "\\") { c = C[++i]; add(c == "n" ? "\036" : c) } else if (c == "\047") q = ""; else add(c == "\n" ? "\036" : c)
        continue
      }
      if (c == "\\") {
        c = C[++i]
        quoted = 1
        if (c != "\n") add(q ~ /["<]/ && c !~ /[$`"\\]/ ? "\\" c : c)
        continue
      }
      if (c == "`") { if (d && kinds[d] == "`" && q == "") close_it(); else open("`"); continue }
      if (c == "$" && C[i + 1] == "(") { open("$"); i++; continue }
      if (q == "<") continue
      if (q == "\"") { if (c == q) q = ""; else add(c == "\n" ? "\036" : c); continue }
      if (c == "\047" || c == "\"") {
        q = c; has = quoted = 1
        if (c == "\047" && C[i - 1] == "$" && part ~ /\$$/) { q = "$"; part = substr(part, 1, length(part) - 1) }
        continue
      }
      if (c == "#" && !has) { while (i < n && C[i + 1] != "\n") i++; continue }
      if (c ~ /[<>]/ || (c == "&" && C[i + 1] == ">")) {
        if (word part ~ /^[0-9]+$/) { word = part = ""; has = 0 }
        end_word()
        for (; C[i] ~ /[<>&|]/; i++) redirect = redirect C[i]
        if (redirect == "<<" && C[i] == "-") i++
        i--; continue
      }
      if (c == "(") { open("("); continue }
      if (c == ")") { if (d) close_it(); else end_chain(); continue }
      if (c == " " || c == "\t") { end_word(); continue }
      if (c == "\n") {   # it ends the chain, except right after `&&` or `|`
        end_command(0); if (waiting) read_heredocs()
        if (!joins) end_chain()
        continue
      }
      if (c ~ /[&|]/ && (C[i + 1] == "&" || (c == "|" && C[i + 1] != "|"))) {
        end_command(c == "&"); joins = 1
        if (c == "&") end_pipe()
        if (C[i + 1] == "&") i++
        continue
      }
      if (c ~ /[;&|]/) {
        end_chain()
        if (c == "|") { fresh = 0; joins = 1 }
        if (C[i + 1] == c) i++
        continue
      }
      add(c)
    }
  }
  BEGIN { RS = "\001" }
  {
    n = split($0, C, ""); chain = chains = fresh = leads = at = pipe = pipes = 1
    scan(1, n, "")
    end_command(0)
    if (m - free > 100) exit 3
    if (clones) print "clones"
    for (k = 1; k <= m; k++) {
      if (out[k] !~ /^text/) print out[k]
      else if (!is_run(k)) continue
      else if (++texts > 100) exit 3
      else if (!from[k]) print out[k]
      else {
        printf "%s\037", out[k]
        for (i = from[k]; i < to[k]; i++) printf "%s", (C[i] == "\n" ? "\036" : C[i])
        print ""
      }
    }
    if (d || q != "") exit 3
  }' 2>/dev/null
}

shopt -u patsub_replacement 2>/dev/null   # bash 5.2 gives an `&` in the replacement a meaning
# Puts $1 in `filled`, with the folder reached by now for `$(pwd)`, and with the value of each variable that the
# command has set by now. set_variable keeps those, as set_NAME. A word with more than 20 variables, or longer than
# 2000 characters, is left with a `$` in it: one that only a run would tell.
known() {
  # shellcheck disable=SC2016
  local rest=${1//'$(pwd)'/$here} whole name value top count=0
  if [[ $rest =~ \$\(git\ rev-parse\ --show-toplevel(\ 2\>\ ?/dev/null)?\) ]]; then
    top=$(git -C "$here" rev-parse --show-toplevel 2>/dev/null)
    rest=${rest//"${BASH_REMATCH[0]}"/${top:-$here}}
  fi
  filled=''
  while (( count++ < 20 && ${#filled} < 2000 )) && [[ $rest =~ \$(\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*)) ]]; do
    whole=${BASH_REMATCH[0]} name=set_${BASH_REMATCH[2]}${BASH_REMATCH[3]} value=${BASH_REMATCH[0]}
    if [[ -n ${!name+set} ]]; then value=${!name}
    elif [[ $name == set_HOME ]]; then value=$HOME
    elif [[ $name == set_PWD ]]; then value=$here
    elif [[ $name == set_OLDPWD ]]; then value=$left; fi
    filled+=${rest%%"$whole"*}$value rest=${rest#*"$whole"}
  done
  filled+=$rest
}
set_variable() { # set_variable NAME=value
  known "${1#*=}"
  (( ${#filled} < 2000 )) || filled='$'
  printf -v "set_${1%%=*}" %s "$filled"
}

# Puts in `reached` the folder that $2, a path in the command, means from the folder $1. One that only a run would
# tell is its text after a `?`, and one that `mktemp -d` makes is `?new`.
folder() {
  local part parts base=$1
  known "$2"
  case $filled in
    '' | '~') reached=$HOME ;;
    \~/*) reached=$HOME/${filled#??} ;;
    \?*) reached=$filled ;;
    *[\$\`]*)
      reached="?$filled"
      [[ $filled =~ mktemp[^\)]*[[:space:]](-[a-zA-Z]*d|--directory) ]] && reached='?new' ;;
    /*) reached=$filled ;;
    *)
      if [[ $base == \?* ]]; then
        while [[ $filled/ == ../* && $base == */* ]]; do base=${base%/*} filled=${filled#..} filled=${filled#/}; done
        [[ $filled/ == ../* ]] && base="?$base"
      fi
      reached=$base${filled:+/$filled} ;;
  esac
  [[ $reached == /*/.* || $reached == *//* ]] || return
  IFS=/ read -ra parts <<<"$reached"
  reached=''
  for part in "${parts[@]}"; do
    case $part in '' | .) ;; ..) reached=${reached%/*} ;; *) reached+=/$part ;; esac
  done
  reached=${reached:-/}
}

# What the command does to folders: made is the new repos and worktrees, dirs the folders that are there after a
# `mkdir` or a `git init`, and removed those it removes. clones is 1 when it clones a repo.
made=('?new') dirs=() removed=() clones=0
is_made() {
  local path
  for path in "${made[@]}"; do [[ $1/ == "$path"/* ]] && return; done
  return 1
}
new_repo() { # new_repo <init|add> <folder> <the words after it>
  local kind=$1 to=$2 path new=0
  shift 2
  while (( $# )); do
    case $1 in
      -b | -B | --initial-branch | --template | --separate-git-dir | --object-format | --reason) shift ;;
      -*) ;;
      *) folder "$to" "$1"; to=$reached; break ;;
    esac
    (( $# )) && shift
  done
  [[ $kind == init ]] && dirs+=("$to")
  # Where a repo is now, neither makes a new one, unless the command removes the old one first.
  [[ -e $to/.git ]] || new=1
  for path in "${removed[@]}"; do [[ $to/ == "$path"/* || $path == "$to/.git" ]] && new=1; done
  (( new )) && made+=("$to") looked=$'\001'
}

# A `cd`: change_folder <1 when && follows> <1 when sure to run> <path>. One that may fail or not run counts in
# its own chain (cd_in). After it the command can still be in the old folder (cd_from), which is then the one
# judged when the folder in the `cd` is missing (cd_gone) or when the old one is on main. solid is the last folder
# whose path is known.
change_folder() {
  local to=$left sure=$2 gone=0 path there=0
  [[ $here == \?* ]] || solid=$here
  [[ $3 == - ]] || { folder "$here" "$3"; to=$reached; }
  if [[ $to/ != '?new'/* && ! -d $to ]]; then
    for path in "${dirs[@]}"; do [[ $path/ == "$to"/* ]] && there=1; done
    if (( ! there )); then
      sure=0
      if ! is_made "$to"; then
        gone=1
        if (( ! $1 || clones )); then
          if [[ $to == \?* ]]; then cd_note=$unknown_folder; else cd_note=" The folder $to$not_there"; fi
          to=$here
        fi
      fi
    fi
  fi
  if (( ! sure )); then
    [[ -n $cd_in ]] || cd_in=$chain cd_from=$here
    cd_gone=$gone
  fi
  left=$here here=$to
}

# Sets tree, branch, previous and protected for the folder $1, at the point `chain` of the command. A checkout
# earlier in the command moved the branch of its worktree: moved_trees and moved_to keep those moves. moved_in is
# the chain that a move counts in, for one that can fail and leave the command on main, or empty. spot is the folder
# to ask git in: a folder that is not there yet is in the repo around it, unless the command makes a repo there, and
# one that only a run would tell is judged like the last one whose path is known.
looked=$'\001' spot='' absent='' moved_trees=() moved_to=() moved_in=()
look() {
  local common repo line k
  if [[ $1 != "$looked" ]]; then
    looked=$1 spot=$1 absent='' tree='' on_disk='' protected='main|master|dev'
    if ! is_made "$1"; then
      if [[ $1 == \?* ]]; then
        spot=$solid absent=$unknown_folder
      else
        while [[ ! -d $spot && $spot == */* ]]; do spot=${spot%/*}; done
        spot=${spot:-/}
        [[ $spot == "$1" ]] || absent=" The folder $1$not_there"
      fi
      tree=$(git -C "$spot" rev-parse --absolute-git-dir 2>/dev/null)
    fi
    if [[ -n $tree ]]; then
      on_disk=$(git -C "$spot" branch --show-current 2>/dev/null)
      common=$(git -C "$spot" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
      repo=$(cd "${common%/.git}" 2>/dev/null && pwd -P)
    fi
    if [[ -n $repo && -f $overrides_file ]]; then
      while IFS= read -r line; do
        line=${line%%#*}
        [[ $line =~ ^[[:space:]]*(.*[^[:space:]])[[:space:]]+push-main[[:space:]]*$ ]] || continue
        line=${BASH_REMATCH[1]#[\"\']}
        folder / "${line%[\"\']}"
        if [[ $(cd "$reached" 2>/dev/null && pwd -P) == "$repo" ]]; then protected='dev'; break; fi
      done < "$overrides_file"
    fi
  fi
  [[ $1 == \?* ]] && looked=$'\001'
  branch=$on_disk previous='' not_counted=''
  for (( k = 0; k < ${#moved_trees[@]}; k++ )); do
    [[ ${moved_trees[k]} == "$tree" ]] || continue
    if [[ -z ${moved_in[k]} || $chain. == "${moved_in[k]}".* ]]; then
      previous=$branch branch=${moved_to[k]}
    else
      not_counted=" The checkout in this command may fail or not run, so it counts only for what '&&' joins to it."
    fi
  done
}

# A checkout or switch: judge_checkout <1 when && follows> <1 when sure to run> <words>. Moves the branch when the words name one.
judge_checkout() {
  local joined=$1 sure=$2 new='' name='' names=0 track=0 makes='' from='' in='' word
  shift 2
  while (( $# )); do
    case $1 in
      --) (( $# > 1 )) && names=2; break ;;
      --orphan | --create | --force-create) makes=$1 new=${2:-}; shift; break ;;
      -p | --patch | -d | --detach) return ;;
      -t | --track | --track=*) track=1 ;;
      --*) ;;
      -[bBcC]?*) makes=${1:0:2} new=${1:2}; break ;;
      -*[bBcC]) makes=$1 new=${2:-}; shift; break ;;
      -?*) ;;
      *) known "$1"; name=$filled names=$((names + 1)) ;;
    esac
    shift
  done
  # The start point of a new branch can stand before or after the options.
  from=$name
  [[ -z $makes ]] || for word in "${@:2}"; do [[ $word == -* ]] || from=$word; done
  [[ -n $tree ]] || return
  if [[ -n $new ]]; then
    known "$new"; new=$filled
  elif (( names == 1 )); then
    [[ -n $previous ]] || previous=$(git -C "$spot" rev-parse --abbrev-ref '@{-1}' 2>/dev/null)
    if [[ $name == - ]]; then new=$previous
    elif (( track )); then new=${name#*/}
    # A name that is no branch is a path to restore.
    elif [[ $name =~ ^(main|master|dev)$ || $name == "$previous" ]] || is_branch "$name" ||
         git -C "$spot" for-each-ref --format='%(refname:lstrip=3)' "refs/remotes/*/$name" 2>/dev/null | grep -Fxq -- "$name"; then new=$name
    fi
  fi
  [[ -n $new ]] || return
  if [[ $branch =~ ^($protected)$ && ! $new =~ ^($protected)$ ]]; then
    # Only a branch made from here, under a name that is free or with -B or -C, can't fail.
    if [[ $sure == 0 || -z $makes || -n $from ]] || ! can_make "$new" "$makes"; then
      # In a pipe, or without `&&`, nothing that follows waits for the checkout to work.
      in=$chain
      (( joined )) || in=none
    fi
  fi
  moved_trees+=("$tree") moved_to+=("$new") moved_in+=("$in")
}
# Whether a branch $1 can be made: a valid name that nothing holds, or that -B or -C takes over.
can_make() {
  [[ $1 != *[\$\`]* ]] && git check-ref-format "refs/heads/$1" || return 1
  [[ $2 == *[BC] || $2 == --force-create ]] && is_branch "$1" && return
  # A branch a/b stands in the way of a, and a of a/b.
  [[ -z $(git -C "$spot" for-each-ref --count=1 "refs/heads/$1" 2>/dev/null) && $1 != */*/*/*/*/* ]] || return
  local name=$1
  while [[ $name == */* ]]; do name=${name%/*}; is_branch "$name" && return 1; done
  return 0
}
is_branch() { git -C "$spot" show-ref --verify --quiet "refs/heads/$1"; }

judge_commit() { # judge_commit <subcommand> <words>
  local sub=$1
  shift
  if [[ $sub == commit || $sub == am ]]; then
    while (( $# )); do
      case $1 in
        --) break ;;
        --no-v | --no-ve | --no-ver | --no-veri*) deny "$skipped_hooks" ;;
        --message | --file | --author | --date | --template | --reuse-message | --reedit-message | --fixup | --squash | --trailer | --cleanup | --pathspec-from-file) shift ;;
        --*) ;;
        # In joined short options, m, F, C, c, t, S and u take the rest of the word as their value, so an n
        # after one is no option. The first five take the next word when nothing is left of this one.
        -*)
          [[ $1 =~ ^-[^mFCctSu]*n ]] && deny "$skipped_hooks"
          [[ $1 =~ ^-[^mFCctSu]*[mFCct]$ ]] && shift ;;
      esac
      (( $# )) && shift
    done
  fi
  # The first commit of a brand-new repo has nowhere else to go.
  if [[ $branch =~ ^($protected)$ ]] && git -C "$spot" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    deny "Commit on your own branch, not on $branch: <type>/<description> when the user is directing you, agent/<type>/<description> in a worktree when you're autonomous. See 'Agent PR workflow' in ~/agent-forge/global/AGENTS.md.$not_counted$cd_note$absent"
  fi
}

judge_push() { # judge_push <words>
  local name names=0 current=0 deletes=0 to_re="^\+?([^:]*:)?(refs/heads/|heads/)?($protected)$"
  while (( $# )); do
    case $1 in
      --all | --branches | --mirror) deny "This pushes every branch, main and dev too. Name your own branch: git push -u origin <branch>." ;;
      --no-v | --no-ve | --no-ver | --no-veri*) deny "$skipped_hooks" ;;
      -d | --delete) deletes=1 ;;
      -o | --push-option | --receive-pack | --exec | --repo) shift ;;
      -*) ;;
      *)
        known "$1"; name=$filled
        if [[ $name =~ $to_re ]]; then
          deny "Claude pushes only its own branches. Changes reach ${BASH_REMATCH[3]} through a PR: gh pr create --base dev."
        fi
        # The first name is the remote. HEAD, or a name only a run would tell, can be the current branch.
        names=$((names + 1))
        (( names > 1 )) && case ${name#+} in HEAD | @ | [\$\`]*) current=1 ;; esac ;;
    esac
    (( $# )) && shift
  done
  if [[ $branch =~ ^($protected)$ ]] && (( names < 2 || (current && ! deletes) )); then
    deny "This would push $branch. Push your own branch instead.$not_counted$cd_note$absent"
  fi
}

judge_curl() { # judge_curl <words>: the methods and paths of GitHub's settings; curl reaches other services too
  local method='' body=0 path=0
  while (( $# )); do
    case $1 in
      --request) method=${2:-}; shift ;;
      --data* | --json | --form* | --upload-file) body=1; shift ;;
      --get) method=GET ;;
      --*) ;;
      -*)
        # Joined short options, up to the first that takes a value: the rest of the word, or the next one.
        if [[ $1 =~ ^-[sSfLkgiIvNnjqRZOJ0-9#]*G ]]; then method=GET; fi
        if [[ $1 =~ ^-[sSfLkgiIvNnjqRZOJG0-9#]*([XdFT])(.*)$ ]]; then
          if [[ ${BASH_REMATCH[1]} == X ]]; then method=${BASH_REMATCH[2]:-${2:-}}; else body=1; fi
          [[ -n ${BASH_REMATCH[2]} ]] || shift
        fi ;;
      *) known "$1"; [[ $filled =~ (github[^/]*|\$[^/]*|/api/v3)/((repos|repositories|orgs)/.*/(rulesets|branches/.*/protection)|repos/[^/]+/[^/?]+/?(\?|$)) ]] && path=1 ;;
    esac
    (( $# )) && shift
  done
  method=$(tr '[:lower:]' '[:upper:]' <<<"$method")
  if (( path )) && [[ $method =~ ^(POST|PUT|PATCH|DELETE)$ || ( -z $method && $body == 1 ) ]]; then deny "$settings"; fi
}

judge_git() { # judge_git <1 when && follows> <1 when sure to run> <the words after git>
  local joined=$1 sure=$2 aim=$here
  shift 2
  while (( $# )); do
    case $1 in
      -C | --git-dir) folder "$aim" "${2:-}"; aim=$reached; shift ;;
      --git-dir=*) folder "$aim" "${1#*=}"; aim=$reached ;;
      -c) grep -qi '^core\.hooksPath' <<<"${2:-}" && deny "$skipped_hooks"; shift ;;
      --work-tree | --namespace | --config-env | --attr-source | --super-prefix) shift ;;
      -*) ;;
      *) break ;;
    esac
    (( $# )) && shift
  done
  [[ $here == \?* ]] || solid=$here
  case ${1:-} in
    commit | am | cherry-pick | revert) look "$aim"; judge_commit "$@" ;;
    merge | rebase) [[ " $* " == *' --continue '* ]] && { look "$aim"; judge_commit "$1"; } ;;
    push) look "$aim"; judge_push "${@:2}" ;;
    checkout | switch) look "$aim"; judge_checkout "$joined" "$sure" "${@:2}" ;;
    init) new_repo init "$aim" "${@:2}" ;;
    worktree) [[ ${2:-} == add ]] && new_repo add "$aim" "${@:3}" ;;
    submodule) judge_apart "${*:2}" ;;           # submodule foreach <command>
    git) judge_git "$joined" "$sure" "${@:2}" ;;   # sudo -u git git ...
  esac
}

# Every command in the text $1, and in the text it hands to a shell. A `cd` in that text ends with it.
judge() {
  local commands status line words joined sure sets k within=$chain outer=()
  local chain=$chain here=$here cd_in=$cd_in cd_from=$cd_from cd_gone=$cd_gone
  commands=$(read_commands "$1"); status=$?
  while IFS= read -r line; do
    IFS=$'\037' read -ra words <<<"$line"
    case ${words[0]:-} in
      '(') outer+=("$here"$'\036'"$cd_in"$'\036'"$cd_from"$'\036'"$cd_gone"); continue ;;
      ')') IFS=$'\036' read -r here cd_in cd_from cd_gone <<<"${outer[${#outer[@]}-1]}"; unset "outer[${#outer[@]}-1]"; continue ;;
      run | text) chain=${within:+$within.}${words[1]} ;;
      clones) clones=1; continue ;;
      *) continue ;;
    esac
    if [[ -n $cd_in && $chain. != "$cd_in".* ]]; then
      look "$cd_from"
      if [[ $cd_gone == 1 || $branch =~ ^($protected)$ ]]; then
        [[ $here == "$cd_from" ]] || cd_note=" The 'cd' in this command may fail or not run, so it counts only for what '&&' joins to it."
        here=$cd_from
      fi
      cd_in=''
    fi
    if [[ ${words[0]} == text ]]; then judge_apart "${words[2]:-}"; continue; fi
    joined=${words[2]} sure=${words[3]} words=("${words[@]:4}")
    [[ -z $within ]] || sure=0
    while [[ ${words[0]:-} =~ ^(do|then|else|elif|if|while|until|!|\{)$ ]]; do words=("${words[@]:1}"); done
    case ${words[0]:-} in
      cd | pushd)
        for (( k = 1; k < ${#words[@]}; k++ )); do [[ ${words[k]} == -?* ]] || break; done
        [[ ${words[0]} == pushd ]] && pushed+=("$here")
        change_folder "$joined" "$sure" "${words[k]:-}"; continue ;;
      popd)
        k=$(( ${#pushed[@]} - 1 ))
        if (( k >= 0 )); then left=${pushed[k]}; unset "pushed[k]"; fi
        change_folder "$joined" "$sure" -; continue ;;
      rm | mkdir)
        for line in "${words[@]:1:10}"; do
          [[ $line == -* ]] && continue
          folder "$here" "$line"
          if [[ ${words[0]} == rm ]]; then removed+=("$reached"); else dirs+=("$reached"); fi
        done
        continue ;;
    esac
    sets=1
    for (( k = 0; k < ${#words[@]}; k++ )); do
      case ${words[k]} in
        [A-Za-z_]*=*) (( sets )) && [[ ${words[k]%%=*} =~ ^[A-Za-z0-9_]+$ ]] && set_variable "${words[k]}" ;;
        *=* | -* | export | local | declare | readonly | typeset | env) ;;
        git | */git) judge_git "$joined" "$sure" "${words[@]:k+1}"; break ;;
        curl | */curl) judge_curl "${words[@]:k+1}"; break ;;
        eval) judge_text "${words[*]:k+1}"; break ;;
        echo | printf | man | grep | rg | which | type) (( sets )) && break ;;   # a `git` after these is text
        \$*)
          (( sets )) || continue
          known "${words[k]}"
          [[ $filled != "${words[k]}" && ( $filled == *git* || $filled == *curl* ) ]] && { judge_text "$filled ${words[*]:k+1}"; break; }
          sets=0 ;;
        ssh | */ssh) judge_apart "${words[*]:k+1}"; break ;;
        sh | bash | zsh | dash | ksh | fish | */sh | */bash | */zsh | */dash | */ksh | */fish)
          for (( k++; k < ${#words[@]}; k++ )); do
            [[ ${words[k]} =~ ^-[a-zA-Z]*c[a-zA-Z]*$ ]] && { judge_text "${words[k+1]:-}"; break; }
          done
          break ;;
        *) sets=0 ;;
      esac
    done
  done <<<"$commands"
  return "$status"
}
judged=0   # texts read: variables that run each other have no end
judge_text() {
  (( ++judged <= 200 )) || deny "$could_not_read"
  judge "$(tr '\036' '\n' <<<"$1")" || [[ $1 != *git* && $1 != *curl* ]] || deny "$could_not_read"
}
# For text that runs elsewhere, or may only be written to a file: a checkout in it moves nothing outside it.
judge_apart() {
  local count=${#moved_to[@]}
  judge_text "$1"
  moved_trees=("${moved_trees[@]:0:count}") moved_to=("${moved_to[@]:0:count}") moved_in=("${moved_in[@]:0:count}")
}

here=$cwd left=$cwd pushed=() chain='' cd_in='' cd_from='' cd_gone=0 cd_note='' solid=$cwd
not_there=" isn't there yet, so the guard judged the one around or before it. Make it in a command of its own first."
unknown_folder=" The guard can't tell which folder this command means, so it judged the one before it. Write out the folder's path."
could_not_read="The guard could not read this command to its end, so it can't tell what it commits, pushes or changes on GitHub. Run that part on its own, and put long text in a file with the Write tool."
judge "$cmd" || deny "$could_not_read"

exit 0

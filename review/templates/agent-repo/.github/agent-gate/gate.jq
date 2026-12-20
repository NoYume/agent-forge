# The gate's rules. Facts in, outcome out. No I/O.
# Each rule below returns a list of reasons: {code, detail}.

def reason($code; $detail): {code: $code, detail: $detail};

# The patterns every repo gets: CI, dependencies, build, deploy and test config, and the files that tell
# git or GitHub how to treat other files (.gitattributes, .gitmodules, CODEOWNERS). Each name matches in
# any folder, after a slash or at the start. .github/ matches only at the root, where GitHub reads it.
def common_paths:
  "^\\.github/|(^|/)(\\.claude/|\\.gitattributes$|\\.gitmodules$|CODEOWNERS$|package\\.json$|bun\\.lockb?$|package-lock\\.json$|pnpm-lock\\.yaml$|yarn\\.lock$|pyproject\\.toml$|uv\\.lock$|requirements[^/]*\\.txt$|environment\\.ya?ml$|\\.bun-version$|\\.python-version$|\\.nvmrc$|Dockerfile|docker-compose|wrangler\\.(toml|jsonc?)$|vercel\\.json$|netlify\\.toml$|fly\\.toml$|tsconfig[^/]*\\.json$|playwright\\.config|vitest\\.config|jest\\.config|pytest\\.ini$|conftest\\.py$|lighthouserc)";

def test_paths:
  "^((.*/)?(tests?|__tests__)/|.*\\.(test|spec)\\.[cm]?[jt]sx?$|.*_test\\.py$|(.*/)?test_[^/]*\\.py$)";

def lockfile:
  test("(^|/)(bun\\.lockb?|package-lock\\.json|pnpm-lock\\.yaml|yarn\\.lock|uv\\.lock|poetry\\.lock|Cargo\\.lock)$");

def well_formed_file:
  type == "object" and (.path | type) == "string" and (.status | type) == "string"
  and (.additions | type) == "number" and (.deletions | type) == "number";

# Facts that can't be trusted are reported as gate-error, then replaced with safe stand-ins.
def malformed:
  [ if (.files | type) != "array" or (.files | all(well_formed_file) | not) then "the file list is malformed" else empty end,
    if .files_complete != true then "the file list is incomplete" else empty end,
    if .modes_complete != true then "the file modes could not be read" else empty end,
    if (.risk_paths | type) != "array" then "risk_paths is not a list" else empty end,
    if (.labels | type) != "array" then "labels is not a list" else empty end,
    if (.base | type) != "string" or (.default_branch | type) != "string" then "base or default branch is missing" else empty end,
    if (.same_head | type == "array" and all(.[]; type == "number")) | not then "same_head is not a list of PR numbers" else empty end,
    if (.held | type) != "boolean" or (.approved_by_other | type) != "boolean" then "held or approved_by_other is not true or false" else empty end
  ] | map(reason("gate-error"; .));

def list: if type == "array" then . else [] end;

def normalise:
  .files = [(.files | list)[] | select(well_formed_file)]
  | .labels |= list
  | .risk_paths |= list
  | .same_head = [(.same_head | list)[] | numbers]
  | .held = (.held == true)
  | .approved_by_other = (.approved_by_other != false);

# Lines of .github/risk-paths: comments, blank lines and CR are dropped.
def repo_patterns:
  [.risk_paths[] | strings | gsub("\r"; "") | sub("#.*"; "") | select(test("^\\s*$") | not)];

def valid_pattern: . as $p | try ("" | test($p) | true) catch false;

def error_reasons:
  [repo_patterns[] | select(valid_pattern | not)
   | reason("gate-error"; "invalid pattern in .github/risk-paths: \(.)")]
  + [.risk_paths[] | select(type != "string")
     | reason("gate-error"; "risk-paths entry is not a string: \(tojson)")];

# A rename counts under its old name too.
def path_reasons:
  [repo_patterns[] | select(valid_pattern)] as $repo
  | [.files[] | .path, .previous_path | strings
     | select(. as $f | test(common_paths) or any($repo[]; . as $p | $f | test($p)))]
  | unique
  | if length > 0 then [reason("path"; "touches \(join(", "))")] else [] end;

# A symlink can point at a file the diff doesn't show, and a submodule pointer brings in another repo's
# code. The file list shows neither as anything but a file, so the mode from the head's tree decides.
def mode_reasons:
  def of($mode; $what):
    [.files[] | select(.status != "removed" and .mode == $mode) | .path] | unique
    | if length > 0 then [reason("path"; "\($what): \(join(", "))")] else [] end;
  of("120000"; "adds or changes a symlink") + of("160000"; "changes a submodule pointer");

# A test renamed to a path outside the test pattern counts as deleted, under its old name.
def deleted_test_reasons:
  [.files[] | if .status == "removed" and (.path | test(test_paths)) then .path
              elif .status == "renamed" and (.previous_path | type) == "string" and (.previous_path | test(test_paths))
                   and (.path | test(test_paths) | not) then .previous_path
              else empty end]
  | if length > 0 then [reason("deleted-tests"; "deletes \(join(", "))")] else [] end;

# A lockfile's lines don't count only when common_paths flags it. A Cargo.lock or poetry.lock isn't
# in common_paths, so its lines count.
def size_reasons:
  (.files | length) as $count
  | ([.files[] | select(.path | lockfile and test(common_paths) | not) | .additions + .deletions] | add // 0) as $lines
  | if $count > 100 or $lines > 2000
    then [reason("size"; "\($count) files, \($lines) changed lines without lockfiles")]
    else [] end;

# needs-review holds a PR while the label is on. It goes on holding after the label is gone, until the
# owner takes it off: .held says the label has been on and its last event in GitHub's list is not the
# owner's removal. Anything else that removes the label, a workflow's token for one, releases nothing.
def label_reasons:
  if any(.labels[]; . == "needs-review") then [reason("needs-review"; "labelled needs-review")]
  elif .held then [reason("needs-review"; "needs-review was taken off, and the gate saw no removal by the owner")]
  else [] end;

def branch_reasons:
  if .base == .default_branch then [reason("default-branch"; "targets \(.base)")] else [] end;

def paused_reasons:
  if .automerge != "on" then [reason("paused"; "auto-merge is not on")] else [] end;

# Proof: a non-empty "## Verification" with a valid "Level:" line, and a non-empty "## How to undo".
# Headings inside a code fence (``` or ~~~) don't count, and a section runs to the next "## " heading.
# Nothing inside an HTML comment counts. A comment that opens at the start of a line hides every line
# up to its "-->". One opened mid-line also ends at a heading or a fence line, as it does on GitHub.
def fence_mark: (capture("^(?<m>`{3,}|~{3,})") | .m) // null;

def sections:
  reduce (.[] | sub("\r$"; "")) as $l ({fence: null, comment: null, cur: null, sec: {}};
    ($l | fence_mark) as $m
    | if .comment == "inline" and ($m != null or ($l | test("^## "))) then .comment = null else . end
    | if .comment != null then
        if $l | test("-->") then .comment = null else . end
      elif .fence != null then
        # A fence closes on a line of the same character, at least as long, and nothing else.
        if $m != null and $m[:1] == .fence[:1] and ($m | length) >= (.fence | length) and ($l | test("^[`~]+\\s*$"))
        then .fence = null
        elif .cur != null then .sec[.cur] += [{text: $l, fenced: true}]
        else . end
      elif $m != null then
        .fence = $m
      elif $l | test("^## ") then
        .cur = ($l | sub("^## +"; "") | sub("\\s+$"; "") | ascii_downcase)
        | .sec[.cur] //= []
      else
        ($l | gsub("<!--.*?-->"; "")) as $t
        | (if $t | test("<!--") then .comment = (if $t | test("^\\s{0,3}<!--") then "block" else "inline" end) else . end)
        | if .cur != null then .sec[.cur] += [{text: ($t | sub("<!--.*"; "")), fenced: false}] else . end
      end)
  | .sec;

# The level is the first word after "Level:", in a plain, list or bold line; trailing punctuation is dropped.
def level_line: test("^\\s*([-*+]\\s+)?(\\*\\*)?level:"; "i");

def level_word:
  sub("^\\s*([-*+]\\s+)?(\\*\\*)?level:(\\*\\*)?\\s*"; ""; "i")
  | (capture("^(?<w>\\S+)") | .w) // "" | sub("[.,;:!]+$"; "") | ascii_downcase;

def has_text: any(.[]; .text | test("\\S"));

def proof_problems:
  ((.body | if type == "string" then . else "" end) | split("\n") | sections) as $s
  | ($s["verification"] // []) as $v
  | ([$v[] | select(.fenced | not) | .text | select(level_line) | level_word]) as $levels
  | [ if ($v | has_text | not) then "## Verification is missing or empty" else empty end,
      if ($levels | length) == 0 or any($levels[]; IN("unit", "simulation", "hardware", "manual", "ci") | not)
      then "## Verification needs a Level: unit, simulation, hardware, manual or ci" else empty end,
      if ($s["how to undo"] // [] | has_text | not) then "## How to undo is missing or empty" else empty end ];

def proof_reasons:
  if .base == .default_branch then []
  else proof_problems | if length > 0 then [reason("no-proof"; join("; "))] else [] end
  end;

# The check belongs to the head commit, whichever PR started the run. So a PR passes only into dev or the
# default branch, and only while no other open PR has the same head.
def other_base_reasons:
  if .base != "dev" and .base != .default_branch then [reason("other-base"; "targets \(.base)")] else [] end;

def shared_head_reasons:
  if (.same_head | length) > 0 then [reason("shared-head"; "same head as \(.same_head | map("#\(.)") | join(", "))")] else [] end;

# What puts a PR in the blocked tier: no sign-off clears it.
def block_reasons: proof_reasons + other_base_reasons + shared_head_reasons;

# Why a blocking reason drops a sign-off.
def block_cause: {"no-proof": "the PR has no proof", "other-base": "the PR targets a branch the gate does not pass",
                  "shared-head": "another open PR has the same head commit"}[.] // "the PR is blocked";

# The classifier's answer as flag reasons. Only a plain "no" to both questions leaves the PR unflagged. The classifier's
# own text rides along in "why" for the comment to show: its first 600 characters, then "..." when it was
# longer. It is display text: no rule reads it, and the sign-off record never stores it.
def classifier_reasons($what):
  (.classifier | if type == "object" then .answer else null end) as $a
  | (.classifier | if type == "object" and (.reason | type) == "string"
                    then .reason | if length > 600 then .[:600] + "..." else . end
                    else "" end) as $why
  | (.classifier | if type == "object" then .lasting else null end) as $l
  # Each question flags by itself on a yes. An answer that is neither yes nor no, to either question,
  # is a classifier failure. The classifier's text goes on the first reason, so it is shown once.
  | [ if $a == "yes" then reason("sensitive"; "the classifier flagged \($what)") else empty end,
      if $l == "yes" then reason("lasting-decision"; "the classifier found a lasting decision in \($what)") else empty end,
      if ($a | IN("yes", "no")) and ($l | IN("yes", "no")) then empty
      else reason("classifier-failed"; "no usable classifier answer for \($what)") end ]
  | if $why != "" and length > 0 then .[0] += {why: $why} else . end;

def approved: any(.labels[]; . == "approved");

def file_paths: [.files[].path];

# A file's fingerprint is "<sha> <status> <previous_path or ->", so a status or rename change counts.
# Any mode but a plain file's follows the status, as in "<sha> added:120000 -": the same content turned
# into a symlink, or made executable, is a change too.
def fingerprint:
  "\(.sha) \(.status)\(.mode | if type == "string" and . != "100644" then ":" + . else "" end) "
  + (.previous_path | if type == "string" and length > 0 then . else "-" end);

def file_prints: [.files[] | {key: .path, value: fingerprint}] | from_entries;

def print_shape: type == "string" and test("^[^ ]+ [^ ]+ .+");

# The sha and status must be single words, or the fingerprint can't be read back.
def fingerprint_usable:
  (.sha | type) == "string" and (.sha | test("^[^ ]+$")) and (.status | test("^[^ ]+$"));

# A sign-off record is {"files": {"<path>": "<fingerprint>"}, "reasons": ["<code>"]}.
# The old shape, a bare sha per path, is malformed.
def record_ok:
  type == "object"
  and (.files | type) == "object" and (.files | all(.[]; print_shape))
  and (.reasons | type) == "array" and (.reasons | all(.[]; type == "string"));

# The current files whose fingerprint differs from the record or that the record lacks.
def delta($r): [.files[] | select($r.files[.path] != fingerprint)];

def codes: map(.code);

def carried($r):
  [$r.reasons[] | select(IN("sensitive", "lasting-decision", "classifier-failed"))] | unique
  | map(reason(.; "carried over from the earlier sign-off"));

# What stops a sign-off from being trusted at all: it is dropped. $bad is the facts the gate
# couldn't read; a bad risk-paths line is an ordinary flag and doesn't count here.
def untrusted($block; $bad):
  [.files[] | select(fingerprint_usable | not) | .path] as $unusable
  | [ ($block | map(.code) | unique[] | reason(.; block_cause)),
    if ($bad | length) > 0 then reason("gate-error"; "the gate's facts can't be trusted") else empty end,
    if ($unusable | length) > 0 then reason("gate-error"; "no usable content hash or status for \($unusable | join(", "))") else empty end,
    if has("signoff") | not then reason("gate-error"; "the sign-off record is missing from the facts") else empty end,
    if .signoff != null and (.signoff | record_ok | not) then reason("gate-error"; "the sign-off record is malformed") else empty end ];

# A dropped sign-off has no record, so adding the label again starts a fresh sign-off.
def dropped($reasons; $causes; $paths):
  {signoff: "dropped", classify_paths: $paths, reasons: $reasons, causes: $causes, record: null};

# The outcome the PR gets with no sign-off: the fixed reasons, then the classifier's.
def unsigned($block; $fixed):
  (($block | length) == 0 and ($fixed | length) == 0) as $ask
  | {signoff: "none", record: null, causes: [],
     classify_paths: (if $ask then file_paths else null end),
     reasons: ($block + $fixed + (if $ask then classifier_reasons("the PR") else [] end))};

# Sign-off: what the approved label means now. Returns the signoff status, the record to store,
# the paths to ask the classifier about, the reasons, and the causes when a sign-off is dropped.
def signed($block; $bad; $fixed):
  . as $f
  | (($block | length) == 0 and ($fixed | length) == 0) as $ask
  | ($f | untrusted($block; $bad)) as $untrusted
  | if ($f | approved | not) then
      $f | unsigned($block; $fixed)
    elif ($untrusted | length) > 0 then
      dropped($block + $fixed; $untrusted; null)
    elif $f.approved_by_other then
      # The label is on, but the owner did not put it there: its last event is someone else's. A record
      # that matches is not enough, because the owner may have taken the sign-off back since.
      # The PR is judged as if unlabelled; the drop adds no flag of its own.
      $f | unsigned($block; $fixed)
      | .signoff = "dropped"
      | .reasons |= map(.detail += "; sign-off dropped: the approved label was put on by someone else; add the label again")
    elif $f.signoff == null and $f.fresh_allowed != true then
      # The label has no record, and this run wasn't started by the owner adding it to this head.
      # The PR is judged as if unlabelled; the drop adds no flag of its own.
      $f | unsigned($block; $fixed)
      | .signoff = "dropped"
      | .reasons |= map(.detail += "; sign-off dropped: signed off before the gate could record it; add the label again")
    elif $f.signoff == null then
      ($fixed + (if $ask then ($f | classifier_reasons("the PR")) else [] end)) as $reasons
      | {signoff: "fresh", causes: [], reasons: $reasons,
         classify_paths: (if $ask then ($f | file_paths) else null end),
         record: {files: ($f | file_prints), reasons: ($reasons | codes | unique)}}
    elif (($f.signoff.files | keys) - ($f | file_paths) | length) > 0 then
      # A signed file is no longer a path of the PR, so it left the PR; a rename counts as leaving.
      # The PR is judged as if unlabelled; the drop adds no flag of its own.
      (($f.signoff.files | keys) - ($f | file_paths)) as $gone
      | $f | unsigned($block; $fixed)
      | .signoff = "dropped"
      | .reasons |= map(.detail += "; sign-off dropped: \($gone | join(", ")) left the PR after you signed off")
    else
      $f.signoff as $r
      | ($f | delta($r)) as $d
      | ($fixed | codes) as $cur
      | [$cur[] | select(. as $c | $r.reasons | any(.[]; . == $c) | not)] as $new
      | if ($new | length) > 0 then
          dropped($fixed; [$new[] | reason(.; "\(.) was not there when you signed off")]; null)
        elif ($d | length) == 0 then
          {signoff: "stands", record: {files: $r.files, reasons: $r.reasons}, causes: [], classify_paths: null, reasons: ($fixed + carried($r))}
        elif ($cur | any(IN("needs-review", "default-branch", "paused"))) then
          dropped($fixed;
                  [$cur[] | select(IN("needs-review", "default-branch", "paused"))
                   | reason(.; "\(.) needs a fresh sign-off after a content change to \($d | map(.path) | join(", "))")];
                  null)
        else
          ($f | .files = $d | error_reasons + path_reasons + mode_reasons + deleted_test_reasons + size_reasons) as $dflags
          | ($d | map(.path)) as $dp
          | if ($dflags | length) > 0 then
              dropped($fixed; [$dflags[] | .detail |= "changed since sign-off, " + .]; null)
            else
              ($f | classifier_reasons("the files changed since sign-off: \($dp | join(", "))")) as $c
              | if ($c | length) == 0 then
                  {signoff: "stands", causes: [], classify_paths: $dp,
                   reasons: ($fixed + carried($r)),
                   record: {files: ($r.files + ($f | file_prints)), reasons: $r.reasons}}
                else
                  dropped($fixed; $c; $dp)
                end
            end
        end
    end;

# Each cause is added to the reason with its code, or becomes a reason if there is none.
def with_causes($causes):
  reduce $causes[] as $c (.;
    if any(.[]; .code == $c.code)
    then map(if .code == $c.code then .detail += "; sign-off dropped: \($c.detail)" else . end)
    else . + [$c + {detail: "sign-off dropped: \($c.detail)"}] end);

def outcome($block; $bad; $fixed):
  . as $f
  | signed($block; $bad; $fixed) as $s
  | ($s.reasons | with_causes($s.causes)) as $reasons
  | (if ($block | length) > 0 then "blocked" elif ($reasons | length) > 0 then "owner" else "auto" end) as $tier
  # A run that still has to ask the classifier has no answer yet, so it can't pass on a sign-off.
  | ($s.classify_paths != null and $f.classifier == null) as $unanswered
  | ($tier == "auto"
     or ($tier == "owner" and ($s.signoff | IN("fresh", "stands")) and ($unanswered | not))) as $pass
  | {tier: $tier,
     pass: $pass,
     reasons: $reasons,
     signoff: $s.signoff,
     record: $s.record,
     classify_paths: $s.classify_paths,
     # What the next run reads as .held.
     needs_review: ($f | label_reasons | length > 0),
     labels: ((if $tier == "owner" and ($pass | not)
               then {add: ["awaiting-owner"], remove: []}
               else {add: [], remove: ["awaiting-owner"]} end)
              | if $s.signoff == "dropped" then .remove += ["approved"] else . end)};

malformed as $bad
| normalise
| outcome(block_reasons; $bad;
          $bad + error_reasons + path_reasons + mode_reasons + deleted_test_reasons + size_reasons
          + label_reasons + branch_reasons + paused_reasons)

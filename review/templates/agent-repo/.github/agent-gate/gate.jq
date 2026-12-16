# The gate's rules. Facts in, outcome out. No I/O.
# Each rule below returns a list of reasons: {code, detail}.

def reason($code; $detail): {code: $code, detail: $detail};

# The patterns every repo gets: CI, dependencies, build, deploy and test config.
def common_paths:
  "^(\\.github/|\\.claude/|package\\.json$|bun\\.lockb?$|package-lock\\.json$|pnpm-lock\\.yaml$|yarn\\.lock$|pyproject\\.toml$|uv\\.lock$|requirements[^/]*\\.txt$|environment\\.ya?ml$|\\.bun-version$|\\.python-version$|\\.nvmrc$|Dockerfile|docker-compose|wrangler\\.(toml|jsonc?)$|vercel\\.json$|netlify\\.toml$|fly\\.toml$|tsconfig[^/]*\\.json$|playwright\\.config|vitest\\.config|jest\\.config|pytest\\.ini$|conftest\\.py$|lighthouserc)";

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
    if (.risk_paths | type) != "array" then "risk_paths is not a list" else empty end,
    if (.labels | type) != "array" then "labels is not a list" else empty end,
    if (.base | type) != "string" or (.default_branch | type) != "string" then "base or default branch is missing" else empty end
  ] | map(reason("gate-error"; .));

def list: if type == "array" then . else [] end;

def normalise:
  .files = [(.files | list)[] | select(well_formed_file)]
  | .labels |= list
  | .risk_paths |= list;

# Lines of .github/risk-paths: comments, blank lines and CR are dropped.
def repo_patterns:
  [.risk_paths[] | strings | gsub("\r"; "") | sub("#.*"; "") | select(test("^\\s*$") | not)];

def valid_pattern: . as $p | try ("" | test($p) | true) catch false;

def error_reasons:
  [repo_patterns[] | select(valid_pattern | not)
   | reason("gate-error"; "invalid pattern in .github/risk-paths: \(.)")];

# A rename counts under its old name too.
def path_reasons:
  [repo_patterns[] | select(valid_pattern)] as $repo
  | [.files[] | .path, .previous_path | strings
     | select(. as $f | test(common_paths) or any($repo[]; . as $p | $f | test($p)))]
  | unique
  | if length > 0 then [reason("path"; "touches \(join(", "))")] else [] end;

def deleted_test_reasons:
  [.files[] | select(.status == "removed" and (.path | test(test_paths))) | .path]
  | if length > 0 then [reason("deleted-tests"; "deletes \(join(", "))")] else [] end;

def size_reasons:
  (.files | length) as $count
  | ([.files[] | select(.path | lockfile | not) | .additions + .deletions] | add // 0) as $lines
  | if $count > 100 or $lines > 1000
    then [reason("size"; "\($count) files, \($lines) changed lines without lockfiles")]
    else [] end;

def label_reasons:
  if any(.labels[]; . == "needs-review") then [reason("needs-review"; "labelled needs-review")] else [] end;

def branch_reasons:
  if .base == .default_branch then [reason("default-branch"; "targets \(.base)")] else [] end;

def paused_reasons:
  if .automerge != "on" then [reason("paused"; "auto-merge is not on")] else [] end;

# Proof: a non-empty "## Verification" with a valid "Level:" line, and a non-empty "## How to undo".
# Headings inside a code fence don't count, and a section runs to the next "## " heading.
def sections:
  reduce (.[] | sub("\r$"; "")) as $l ({fence: false, cur: null, sec: {}};
    if (.fence | not) and ($l | test("^## ")) then
      .cur = ($l | sub("^## +"; "") | sub("\\s+$"; "") | ascii_downcase)
      | .sec[.cur] //= []
    elif $l | test("^```") then
      .fence |= not
    elif .cur != null then
      .sec[.cur] += [{text: $l, fenced: .fence}]
    else . end)
  | .sec;

def has_text: any(.[]; .text | test("\\S"));

def proof_problems:
  ((.body | if type == "string" then . else "" end) | split("\n") | sections) as $s
  | ($s["verification"] // []) as $v
  | ([$v[] | select(.fenced | not) | .text | select(test("^\\s*level:"; "i"))
      | sub("^\\s*level:\\s*"; ""; "i") | sub("\\s+$"; "") | ascii_downcase]) as $levels
  | [ if ($v | has_text | not) then "## Verification is missing or empty" else empty end,
      if ($levels | length) == 0 or any($levels[]; IN("unit", "simulation", "hardware", "manual", "ci") | not)
      then "## Verification needs a Level: unit, simulation, hardware, manual or ci" else empty end,
      if ($s["how to undo"] // [] | has_text | not) then "## How to undo is missing or empty" else empty end ];

def proof_reasons:
  if .base == .default_branch then []
  else proof_problems | if length > 0 then [reason("no-proof"; join("; "))] else [] end
  end;

def outcome($proof; $flags):
  (if ($proof | length) > 0 then "blocked" elif ($flags | length) > 0 then "owner" else "auto" end) as $tier
  | ($tier == "auto") as $pass
  | {tier: $tier,
     pass: $pass,
     reasons: ($proof + $flags),
     signoff: "none",
     record: null,
     classify_paths: null,
     labels: (if $tier == "owner" and ($pass | not)
              then {add: ["awaiting-owner"], remove: []}
              else {add: [], remove: ["awaiting-owner"]} end)};

malformed as $bad
| normalise
| outcome(proof_reasons;
          $bad + error_reasons + path_reasons + deleted_test_reasons + size_reasons
          + label_reasons + branch_reasons + paused_reasons)

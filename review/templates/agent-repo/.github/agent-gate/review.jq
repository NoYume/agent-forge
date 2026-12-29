# The review's rules. Facts and the model step's result in, a plan or an outcome out. No I/O.
# review-rules runs this with $facts, $result and $what, and -L pointing at this folder.
#
# The facts are what review-gather read from GitHub. The result is what the reading job left:
# {status, read_head, compared, report_ok, list}. compared is the commit the reading job compared the
# head with, or null. Each of the list's findings has changed, whether the push changed its line;
# repeated, true for a listed finding that the report gave a line for again; and from_push and
# returns, the model's word on whether the push caused it and which fixed finding it repeats. Only a
# from_push of false lets a finding be listed. The record is the review's state for one PR, stored as
# the text of the app's "review verdict" check.
# Every finding in it is an Important one:
#   {id, severity, category, path, line, text, state, rounds, comment, seen, held, author_reason,
#    reviewer_reason, late}
# state is open, listed, fixed, wrong, intentional, dismissed or overridden. Only open blocks. An
# overridden one was signed off by the owner. The record's signoff is {head, covers, no_review}, where
# covers holds the ids he had seen. An overridden finding outside covers has no thread. A listed
# finding was found too late to block: it has no thread and no rounds. late is true on every finding
# that was ever listed, and missing on the others. comment is the id of the finding's inline comment,
# and seen the highest comment id in its thread that a run has read. held says the PR got needs-review
# for this finding, so the label is added once. cleared says the owner signed off after a closed
# finding was held for him, so it no longer waits. unshown is true while neither a thread nor the summary has
# shown the finding, or that it blocks now. The rules set it, and review-apply takes it off once GitHub has the
# thread or the summary.
# A key that starts with _ is a mark for something the run owes the PR: _reply and _why, a reply in the finding's
# thread; _reopen, its thread reopened; _held_now, the needs-review label, for the finding or for the record. An
# outcome's replies, reopenings and label are read off the marks, and review-apply takes each one off once the PR
# has it. So the record of a run that stopped says what was decided and what the PR still lacks, and the next run
# posts that.
# The record's own rounds counts the runs that ended red after a push or with a reply to read, and its
# held says the PR got needs-review for three of them. A record from before the count has neither.
# reviewed is {head, base, files}: the commit the last finished review read, the PR's base then, and the PR's files there. It
# is null before the first one. files is null when the record was too large to keep them (stored in common.jq), or when a run
# since that review saw the PR against another base.
# reviews counts the reviews of the PR that finished, and nothing sets it back. A record reviewed
# before this count has no reviews and never gets one, because the number can't be known.
# notes is what the last review says beside its findings: {nits, pre_existing, not_checked, left_out,
# late_left_out, not_compared}. The two left_out count the blocking and the listed findings beyond the
# limit. not_compared is true when that review could not compare the head with the commit the review
# before it read, and missing otherwise.
include "common";

def cut($n): if length > $n then .[:$n] + "..." else . end;
# Text kept in the record: one line, cut. It is escaped later, at the point it goes into a body.
def clean($n): if type == "string" then tidy | cut($n) else "" end;
def said: type == "string" and test("\\S");

def closed: .state as $s | any("fixed", "wrong", "intentional", "dismissed", "overridden"; . == $s);
def observe($f): $f.mode != "enforce";

# For a finding: its thread in the facts, and the replies the review counts, oldest first.
def thread($f): ($f.threads // {})[(.comment // "") | tostring];
def replies($f): [(thread($f) // {}).replies // [] | .[] | select((.id | type) == "number")] | sort_by(.id);
def has_new_reply($f): (.seen // 0) as $seen | any(replies($f)[]; .id > $seen);
def thread_ref($f): {id, thread: (thread($f) // {}).thread} | select(.thread | type == "string");
# Whether nobody has seen a finding. Older rules leave the mark on one that they post, so a thread counts as well.
def unshown: .unshown == true and .comment == null;

# What the run needs. The first match wins.
# A sign-off needs no model when the owner gave it on this head (signed_here). One that the gate kept
# through a later push covers what was posted when he signed and nothing after it, so the new code
# is reviewed like any other. A review that left findings out is run again, whatever changed: nothing
# else would ever post them.
def plan($f):
  $f.record as $rec
  | if (($f.same_head // []) | length) > 0 then "shared"
    elif $f.draft == true then "draft"
    elif $f.signoff == true and $f.signed_here == true then "signoff"
    elif $f.fork == true then "fork"
    elif $rec == null or $rec.reviewed == null or $rec.reviewed.files != $f.files or ($rec.notes.left_out // 0) > 0 then "review"
    elif any($rec.findings[]?; .state == "open" and has_new_reply($f)) then "settle"
    else "carry" end;

# The level is the repo's default, and at least high when the gate's fixed rules flag the PR or the
# review could not run them. low, max and ultra are never used.
def level($f):
  ($f.default_level | if . == "high" or . == "xhigh" then . else "medium" end) as $d
  | if $d == "medium" and any(($f.gate_reasons // [])[];
      . == "path" or . == "size" or . == "deleted-tests" or . == "needs-review" or . == "gate-unread")
    then "high" else $d end;

def fresh($f):
  {v: 1, pr: $f.pr, base: $f.base, head: $f.head, run: $f.run, verdict: "fail", cause: "", mode: $f.mode, level: "medium",
   reviewed: null, next_id: 1, findings: [], notes: {nits: [], pre_existing: [], not_checked: "", left_out: 0, late_left_out: 0}, signoff: null,
   rounds: 0, held: false, reviews: 0};

# The list is the second call's answer. Anything outside this shape is a list the review can't read.
def item_ok:
  type == "object" and (.ref | type) == "string"
  and (.severity as $s | any("important", "nit", "pre-existing"; . == $s))
  and (.state as $s | any("open", "fixed", "wrong", "intentional"; . == $s))
  and (.path | type) == "string" and (.text | type) == "string"
  and (.line | type | . == "number" or . == "null");
def list_ok: type == "object" and (.findings | type) == "array" and (.findings | length) <= 100 and all(.findings[]; item_ok);

# A finding is serious when it is about security or data loss, or sits in a path the gate flags.
def serious($f): .category == "security" or .category == "data loss" or (.path as $p | any(($f.flagged // [])[]; . == $p));
def hold: if .held == true then . else .held = true | ._held_now = true end;
def owner_checks: " The owner checks this before the PR merges.";

# One open finding of the record, with the list's item for it ($it, null when the list leaves it
# out). A finding the list leaves out stays as it is. ._reply is what the review answers in its thread. An
# answer that a stopped run still owes goes out unless this run has a newer one.
def settle($f; $it; $plan):
  replies($f) as $rs
  | {_reply, _why} as $owed
  | has_new_reply($f) as $new
  # A reply counts as read only when the list has an item for its finding. Without one, no call may
  # have read it.
  | if $it == null then .
    else
      del(._reply, ._why)
      | (if $new then .author_reason = ($rs[-1].body | clean(500)) else . end)
      | .seen = ([(.seen // 0), ($rs[-1].id // 0)] | max)
      | (if ($it.reply | said) then .reviewer_reason = ($it.reply | clean(500)) | ._why = .reviewer_reason else . end)
      | $it.state as $st
      # A settle run reads no new code. "fixed" there means the last review kept open what the code
      # had already fixed, or the reply changed the reviewer's mind. The finding says so in by_reply.
      # In observe the owner checks it, as he checks a withdrawal.
      | if $st == "fixed" then .state = "fixed" | ._reply = "Fixed."
          | (if $plan == "settle" then .by_reply = true | (if observe($f) then hold else . end) else . end)
        elif $st == "wrong" then .state = "wrong" | ._reply = "Withdrawn: the finding was wrong." | (if observe($f) then hold else . end)
        elif $st == "intentional" then .state = "intentional" | ._reply = "Withdrawn: the behaviour is intended." | (if observe($f) then hold else . end)
        else
          # Kept open. A round counts only when the code or the thread changed since the last run, and
          # not on the run that gives a signed-off finding, or one from a run that stopped, its first
          # thread: nobody could answer before. Without the files of the last review nobody can tell
          # whether the code changed, so then only a new reply counts.
          (if ($plan == "review" and ($f.record.reviewed.files | . != null and . != $f.files) or $new) and (unshown | not) then .rounds += 1 else . end)
          | (($rs | length) > 0 or .author_reason != "") as $answered
          | if .rounds >= 3 and $answered and (serious($f) | not) then
              .state = "dismissed" | ._reply = "Closed on the author's reason after three rounds. The summary keeps both reasons." | ._why = null
              | (if observe($f) then hold else . end)
            elif .rounds >= 3 and $answered then
              hold | (if ._held_now then ._reply = "Still open after three rounds. The owner decides this one." else . end)
            elif .rounds >= 3 then
              hold | (if ._held_now then ._reply = "Nobody answered this finding in three rounds, so the owner decides it." | ._why = null else . end)
            else . end
          | if ._reply == null and $new and ._why != null then ._reply = "Still open." else . end
        end
      | (if ._held_now and closed then ._reply += owner_checks else . end)
      | if ._reply == null then . + $owed else . end
    end;

def reply_body: ._reply + (if ._why != null then " " + (._why | prose(500)) else "" end);

def category: .category as $c | if any("security", "data loss", "other"; . == $c) then $c else "security" end;
def line_number: .line | if type == "number" then floor else null end;

# Whether an Important item of the list blocks. It is listed instead when the script can tell that it
# was found late: it is about neither security nor data loss, an earlier review read its code, and the
# push neither changed its line nor caused it. Anything missing or odd makes it block, with two
# exceptions. A missing returns names nothing, and a record with no notes.left_out left nothing out. A
# missing or null from_push is no answer, so only false says the push didn't cause it. $f.record is the
# record before the run. $compared is the commit the reading job compared the head with. $again says
# the item is a listed finding the report repeats. That one was shown before, so findings left out
# don't count. A review of the same commit has no push that could have changed its code, caused it or
# brought a fixed one back, so there it blocks only for its category.
def blocks($f; $compared; $again):
  $f.record as $rec
  | .category != "other"
    or ($rec.reviewed // null) == null
    or (($again | not) and ($rec.notes.left_out // 0) > 0)
    or (($again and $rec.reviewed.head == $f.head | not)
        and ((($compared | type) != "string" or $compared != $rec.reviewed.head or .changed != false)
             or .from_push != false
             or (.returns as $r | ($r != null and ($r | type) != "string") or any($rec.findings[]?; .id == $r and .state == "fixed"))));

# A new Important finding from the list, with the id it gets.
def new_finding($id):
  {id: $id, severity: "important", category: category,
   path: (.path | tidy), line: line_number, text: (.text | clean(1000)),
   state: "open", rounds: 0, comment: null, seen: 0, held: false, author_reason: "", reviewer_reason: "", unshown: true};
def note: {path: (.path | tidy), line: line_number, text: (.text | clean(1000))};

# One listed finding of the record, with every item of the list that has its id ($items). When a
# repeat of it would not be listed now, it starts to block and takes that item's text, category and
# line, so the thread says what the review found there, also when the call filed a new problem under
# this id. An item with no text leaves the saved one, so the thread is never empty. One with no line leaves
# none, because the saved line can be from before a push. When every repeat
# would still be listed, it takes the first line one of them has. It closes only when the code is fixed
# and no item repeats it.
def relist($f; $items; $compared):
  [$items[] | select(repeats)] as $again
  | if ($again | length) == 0 then (if any($items[]; .state == "fixed") then .state = "fixed" else . end)
    else
      # Of several that block, a security or data loss one counts first, then one with a line.
      ([$again[] | select(blocks($f; $compared; true))] | sort_by([category == "other", line_number == null])) as $block
      | (if ($block | length) > 0 then .state = "open" | .unshown = true | .category = ($block[0] | category)
           | ($block[0].text) as $t | (if $t | said then .text = ($t | clean(1000)) else . end) else . end)
      | .line = (if ($block | length) > 0 then $block[0] | line_number else first($again[] | line_number | numbers) // .line end)
    end;

# The list applied to the record. A settle run raises nothing new and keeps the last review's notes.
def apply_list($f; $list; $plan; $compared):
  # In a review, an item that is a new finding though it carries an id (common.jq) goes through the
  # rules for new ones. One under a fixed finding's id returns that finding: the call put the id in the
  # wrong field. A settle run takes none, so an open item there keeps its open finding open.
  .findings as $old
  | ($list.findings
     | map(if $plan == "review" and new_despite_id($old; $list.findings) then
             .ref as $ref | (if any($old[]; .id == $ref and .state == "fixed") then .returns = $ref else . end) | .ref = "new"
           else . end)) as $items
  | ($items | map(select(.ref != "new")) | group_by(.ref) | map({key: .[0].ref, value: .}) | from_entries) as $by
  # For an open finding, an item that keeps it open wins over one that would close it.
  | .findings |= map(if .state == "open" then settle($f; $by[.id] // [] | (map(select(.state == "open")) + .)[0]; $plan)
                     elif .state == "listed" and $plan == "review" then relist($f; $by[.id] // []; $compared)
                     else . end)
  | if $plan == "settle" then .
    else
      ($items | map(select(.ref == "new" and .state == "open"))) as $new
      | ($new | map(select(.severity == "important"))) as $imp
      # The blocking ones and the listed ones have a limit of 10 each. The blocking ones take the
      # first ids.
      | [$imp[] | select(blocks($f; $compared; false))] as $block
      | [$imp[] | select(blocks($f; $compared; false) | not)] as $late
      | ([$block[:10][] | [., {}]] + [$late[:10][] | [., {state: "listed", late: true}]]) as $add
      | .next_id as $next
      | .findings += [$add | to_entries[] | .key as $i | .value as [$item, $marks] | $item | new_finding("f\($next + $i)") + $marks]
      | .next_id = $next + ($add | length)
      | .notes = {nits: [$new[] | select(.severity == "nit") | note][:5],
                  pre_existing: [$new[] | select(.severity == "pre-existing") | note][:5],
                  not_checked: ($list.not_checked | clean(600)),
                  left_out: ([($block | length) - 10, 0] | max),
                  late_left_out: ([($late | length) - 10, 0] | max)}
      | ($f.record.reviewed.head // null) as $last
      | if $last != null and $last != $f.head and $last != $compared then .notes.not_compared = true else . end
    end;

# Whether a finding the owner signed off is one he had not seen: a review that was still running when
# he signed found it, so it is not among the ids the sign-off covers ($covers).
def unseen($covers): .state == "overridden" and ($covers | type) == "array" and (.id as $id | any($covers[]; . == $id) | not);
# A finding with no thread may get its first one on a later commit, so its line is dropped once a push
# changed its file. Every run checks that first, against the files of the last review. Without them the file may have changed.
def fresh_line($f):
  if .comment == null and (.state == "open" or .state == "overridden") and (.path as $p | $f.record.reviewed.files | . == null or .[$p] != $f.files[$p]) then .line = null else . end;
# One with no thread was only in the summary, as signed off. That it blocks again is something nobody has seen yet.
# A reply that a stopped run owes is about the sign-off, so it no longer holds.
def reopened: .state = "open" | ._reopen = true | del(._reply, ._why) | (if .comment == null then .unshown = true else . end);

# A sign-off the gate no longer shows: what it covered blocks again. One the gate still shows stays:
# what the owner signed stays covered while the run judges what came after it. What he had not seen
# blocks again on the first commit he did not sign.
def drop_signoff($f):
  if $f.signoff == true then .signoff.covers as $covers | .findings |= map(if unseen($covers) then reopened else . end)
  elif .signoff != null or any(.findings[]; .state == "overridden") then
    .findings |= map(del(.cleared) | if .state == "overridden" then reopened else . end) | .signoff = null
  else . end;

# The owner's sign-off covers what is open now. It is stored with the head it was read for. One given on
# a newer commit also covers what a review found after the earlier one, since the summary has shown it. What
# nobody has seen passes on this commit, but is not covered. An answer that a stopped run still owes goes out without the
# sentence that the owner has yet to look.
def sign_off($f):
  (.signoff.head != $f.head) as $newer | .signoff.covers as $covers
  | [.findings[] | select((.state == "open" or ($newer and unseen($covers))) and (unshown | not)) | .id] as $now
  | .findings |= map(if .state == "open" then .state = "overridden" | ._reply = "Signed off by the owner." | del(._why)
                     elif closed and .held == true then .cleared = true | (if ._reply != null then ._reply |= rtrimstr(owner_checks) else . end)
                     else . end)
  | .signoff = {head: $f.head, covers: ((.signoff.covers // []) + $now | unique),
                no_review: (if .signoff != null then .signoff.no_review == true else .reviewed == null end)};

# What a list does to the record. A list for a PR whose files are what the last review saw settles
# replies and raises nothing ($mode is "settle").
def take_list($f; $r; $mode):
  apply_list($f; $r.list; $mode; $r.compared)
  | if $mode != "review" then .
    else
      # The count starts on a PR no review has finished on. A record reviewed without one stays without.
      (if .reviews != null then .reviews += 1 elif .reviewed == null then .reviews = 1 else . end)
      | .reviewed = {head: $f.head, base: $f.base, files: $f.files}
      # A review has now run, so a sign-off given without one no longer stands in for it.
      | (if .signoff != null then .signoff.no_review = false else . end)
    end;

# A review that finished after the owner signed this commit. An open finding that it saw fixed closes as
# fixed. The sign-off covers the other open ones, so an item about one of those is dropped, unless it is
# a new finding under that id. What the review then finds passes on this commit too, but is not covered,
# and gets no thread.
def sign_off_during($f; $r):
  .findings as $was | $r.list.findings as $items
  | ($r | .list.findings |= map(select(.ref as $ref
      | (any($was[]; .id == $ref and .state == "open") | not) or new_despite_id($was; $items)))) as $rest
  | .findings |= map(.id as $id | [$items[] | select(.ref == $id and (new_despite_id($was; $items) | not))] as $its
      | if .state == "open" and ($its | length) > 0 and all($its[]; .state == "fixed") then .state = "fixed" | ._reply = "Fixed." | del(._why) else . end)
  | sign_off($f) | take_list($f; $rest; "review") | .findings |= map(if .state == "open" then .state = "overridden" else . end);

def count($s): [.findings[] | select(.state == $s)] | length;
def title($cause; $rec; $f):
  if $cause == "open-findings" then ($rec | count("open")) as $n
    | if $n == 1 then "1 Important finding is open" else "\($n) Important findings are open" end
  elif $cause == "shared-head" then "No review: PR #\(($f.same_head // [])[0]) has the same head commit"
  else {"clean": "The review found nothing that blocks", "carried": "Nothing changed since the last review",
        "signed-off": "Signed off by the owner", "signed-off-no-review": "Signed off by the owner with no review",
        "partial-rerun": "No review: only the last job was rerun",
        "model-failed": "No review: the model step failed", "model-timeout": "No review: the model step ran out of time",
        "rules-not-read": "No review: the reviewer did not read REVIEW.md", "bad-list": "No review: the findings could not be read",
        "text-refused": "No review: a finding held what looks like a credential", "head-moved": "A newer push replaced this run",
        "draft": "No review: the PR is a draft", "fork": "No review: the PR comes from a fork",
        "record-too-large": "The review's record is too large to store"}[$cause] end;

# The summary comment. It shows what the record holds, and no run reads it back.
def where: "\(.path)\(if (.line | type) == "number" then ":\(.line)" else "" end)" | span;
def reasons:
  (if .author_reason != "" then " The author's reason: " + (.author_reason | prose(200)) else "" end)
  + (if .reviewer_reason != "" then " The reviewer's reason: " + (.reviewer_reason | prose(200)) else "" end);
def finding_line: "- " + where + " (" + .id + (if .category != "other" then ", " + .category else "" end) + "): " + (.text | prose(300)) + reasons;
def why_held($f):
  if .state == "open" and .author_reason == "" then " Nobody answered this finding in three rounds."
  elif .state == "open" then " It is still open after three rounds, and it is one the owner decides."
  elif .state == "dismissed" then " It was closed on the author's reason after three rounds."
  elif .state == "fixed" and .by_reply == true then " The reviewer marked it fixed after a reply, with no new code."
  elif .state == "fixed" then " It waited for the owner while it was open, and a later review found it fixed in the code."
  else " The reviewer withdrew it." end;
# Whether a finding waits for the owner. A sign-off ends that, and the gate can drop it again.
def waiting: .held == true and .state != "overridden" and .cleared != true;
def listed($max): if length > $max then .[:$max] + ["- and \(length - $max) more"] else . end | join("\n");
def lead($cause; $rec; $f):
  if $cause == "clean" then "The review found nothing that blocks."
  elif $cause == "carried" then "Nothing changed since the last review, so its result stands."
  elif $cause == "open-findings" then title($cause; $rec; $f) + "."
  elif $cause == "signed-off" then "The owner signed this PR off."
  elif $cause == "signed-off-no-review" then "Signed off by the owner with no review."
  elif $cause == "partial-rerun" then "No review ran: only the last job of the run was rerun, so it has no new result to judge. Rerun the review with all its jobs."
  elif $cause == "model-failed" then "No review ran: the model step failed. Rerun the review."
  elif $cause == "model-timeout" then "No review ran: the model step ran out of time. Rerun the review."
  elif $cause == "rules-not-read" then "No review ran: the reviewer did not read `REVIEW.md` from the default branch. Rerun the review."
  elif $cause == "bad-list" then "No review ran: the findings could not be read. Rerun the review."
  else title($cause; $rec; $f) + "." end;
def summary($cause; $f):
  . as $rec
  | [.findings[] | select(.state == "open" and .held != true)] as $open
  | [.findings[] | select(waiting)] as $held
  | [.findings[] | select(.state == "listed")] as $late
  | .signoff.covers as $covers | [.findings[] | select(unseen($covers))] as $unseen
  | (.notes.nits // []) as $nits | (.notes.pre_existing // []) as $pre
  | ["<!-- agent-review -->", lead($cause; $rec; $f)]
    + (if $cause == "open-findings" and .held == true then ["The review is still red after three rounds, so the owner decides this PR."] else [] end)
    + (if (["partial-rerun", "model-failed", "model-timeout", "rules-not-read", "bad-list"] | index($cause)) != null and (.findings | length) > 0
       then ["What follows is from the last review that ran."] else [] end)
    + (if (.notes.left_out // 0) > 0 then ["The review found \(.notes.left_out) more Important \(if .notes.left_out == 1 then "finding" else "findings" end) and left \(if .notes.left_out == 1 then "it" else "them" end) out. It posts at most 10 a review."] else [] end)
    + (if ($open | length) > 0 then ["Open, each in its own thread:\n\n" + ($open | map(finding_line) | listed(30))] else [] end)
    + (if ($held | length) > 0 then ["Waiting for the owner:\n\n" + ($held | map(finding_line + why_held($f)) | listed(10))] else [] end)
    + (if ($unseen | length) > 0 then ["Signed off before the review finished, so these have no thread:\n\n" + ($unseen | map(finding_line) | listed(20))] else [] end)
    + (if ($late | length) > 0 then ["Found late, not blocking. When these were found, an earlier review had already read the code and the last push had not changed it:\n\n" + ($late | map(finding_line) | listed(20))] else [] end)
    + (if (.notes.late_left_out // 0) > 0 then ["The review found \(.notes.late_left_out) more late \(if .notes.late_left_out == 1 then "finding and left it" else "findings and left them" end) out."] else [] end)
    + (if .notes.not_compared == true then ["The last review could not compare its commit with the one the review before it read. When that happens, every new finding blocks."] else [] end)
    + (if any(.findings[]; closed) then
        ["Closed: " + ([[count("fixed"), "fixed"], [count("wrong") + count("intentional"), "withdrawn"],
                        [count("dismissed"), "closed on the author's reason"], [count("overridden"), "signed off"]]
                       | map(select(.[0] > 0) | "\(.[0]) \(.[1])") | join(", ")) + "."]
       else [] end)
    + (if (.notes.not_checked // "") != "" then ["Not checked: " + (.notes.not_checked | prose(600))] else [] end)
    + (if ($nits | length) + ($pre | length) > 0 then
        ["<details>\n<summary>\($nits | length) \(if ($nits | length) == 1 then "Nit" else "Nits" end) and \($pre | length) Pre-existing \(if ($pre | length) == 1 then "finding" else "findings" end)</summary>\n\n"
         + ([$nits[] | "- Nit, " + where + ": " + (.text | prose(300))] + [$pre[] | "- Pre-existing, " + where + ": " + (.text | prose(300))] | join("\n"))
         + "\n\n</details>"]
       else [] end)
  | join("\n\n") + "\n";

def nothing: {threads: [], replies: [], resolve: [], reopen: [], summary: null};
def to_reopen($f):
  select(._reopen == true and .state == "open") | thread_ref($f) as $t | select((thread($f) // {}).resolved != false) | $t;
# A finding with the marks the PR can take: no reply without a thread, and no reopening of a thread that is open.
def owed($f):
  (if ._reply == null or .comment == null then del(._reply, ._why) else . end)
  | if any(to_reopen($f); true) then . else del(._reopen) end;
# Whether the sign-off on a finding is gone and no run with a result has reopened it yet. The PR gets nothing about it.
def lifted($f): .state == "overridden" and $f.signoff != true;

# The outcome for a record that was worked on. Everything the run posts is read off the marks. They stay on the
# record until the PR has it. So does all that an earlier run owes, when this one posts nothing. A label that is owed
# waits while a sign-off stands, because the gate drops the sign-off when the label comes after it.
def outcome($verdict; $cause; $f; $post):
  (.verdict = $verdict | .cause = $cause | if $post then .findings |= map(owed($f)) else . end) as $rec
  | {verdict: $verdict, cause: $cause, title: title($cause; $rec; $f),
     record: $rec,
     post: (if $post then
              {threads: [$rec.findings[] | select(.comment == null and .state == "open") | {id, path, line, body: (.text | prose(1000))}],
               replies: [$rec.findings[] | select(._reply != null and (lifted($f) | not)) | {id, comment, body: reply_body}],
               resolve: [$rec.findings[] | select(closed and (lifted($f) | not)) | thread_ref($f) as $t | select((thread($f) // {}).resolved != true) | $t],
               reopen: [$rec.findings[] | to_reopen($f)],
               summary: ($rec | summary($cause; $f))}
            else nothing end),
     labels: {add: (if $post and ($rec._held_now == true or any($rec.findings[]; ._held_now == true and waiting)) then ["needs-review"] else [] end)}};

# A pass with a finding still overridden rests on the owner's sign-off, and its cause says so: the
# gate reruns a review with that cause when it drops the sign-off.
# A red run counts a round for the PR when $counted says it judged a push or a reply. A reply stays
# unread until a list has an item for its finding, so a rerun on the same reply counts too. The third
# such round holds the PR for the owner, in either mode, and a pass starts the count again.
def no_rounds: .rounds = 0 | .held = false | del(._held_now);
def judged($f; $ok; $counted):
  if any(.findings[]; .state == "open") then
    .rounds = (.rounds // 0) + (if $counted then 1 else 0 end)
    | (if .rounds >= 3 and .held != true then ._held_now = true else . end)
    | .held = (.held == true or ._held_now == true)
    | outcome("fail"; "open-findings"; $f; true)
  else no_rounds | outcome("pass"; (if any(.findings[]; .state == "overridden") then "signed-off" else $ok end); $f; true) end;
def signed($f): no_rounds | outcome("pass"; (if .signoff.no_review then "signed-off-no-review" else "signed-off" end); $f; true);
# The first review of a PR counts no round, and neither does one that only posts findings left out.
def counted($f; $plan):
  $plan == "settle" or ($plan == "review" and ($f.record.reviewed // null) != null and $f.record.reviewed.files != $f.files);

def decide($f; $r):
  plan($f) as $plan
  | (($f.record // fresh($f)) | .pr = $f.pr | .base = $f.base | .head = $f.head | .run = $f.run | .mode = $f.mode | .level = level($f)
     | .findings |= map(fresh_line($f))) as $rec
  | if ($r.read_head | type) == "string" and $r.read_head != $f.head then
      # The head moved under the run. The record stays as it was, on the commit the run read.
      $rec | .head = $r.read_head | outcome("fail"; "head-moved"; $f; false)
    elif $plan == "shared" then
      # Two PRs on one commit share one check. Write back what the commit already holds.
      {verdict: "fail", cause: "shared-head", title: title("shared-head"; null; $f), record: $f.head_record, post: nothing, labels: {add: []}}
    elif $plan == "draft" then $rec | outcome("fail"; "draft"; $f; false)
    elif $plan == "fork" then $rec | outcome("fail"; "fork"; $f; false)
    elif $plan == "signoff" then
      ($rec | sign_off($f) | signed($f)) as $signed
      # When the owner signed while the review was reading, what it found is kept. A review that failed,
      # or whose record would not fit in a check, is left out, so it can't stop the sign-off.
      | if plan($f | .signoff = false) == "review" and $r.status == "ok" and ($f.rules_sha == null or $r.report_ok == true) and ($r.list | list_ok) then
          ($rec | sign_off_during($f; $r) | signed($f)) as $kept
          | if ($kept.record | paid | fits) then $kept else $signed end
        else $signed end
    elif $r.status == "refused" then $rec | outcome("fail"; "text-refused"; $f; false)
    # An attempt that reran the last job alone has the first job's plan and no result of its own.
    elif $r.status == "stale" then $rec | outcome("fail"; "partial-rerun"; $f; true)
    elif $r.status == "failed" then $rec | outcome("fail"; "model-failed"; $f; true)
    elif $r.status == "timeout" then $rec | outcome("fail"; "model-timeout"; $f; true)
    elif $r.status == "none" then
      # The run called no model. That is right for a PR nothing changed in, and no review for one
      # that needs it.
      if $plan == "review" then $rec | outcome("fail"; "model-failed"; $f; true)
      else $rec | drop_signoff($f) | judged($f; "carried"; false) end
    elif $r.status != "ok" then $rec | outcome("fail"; "model-failed"; $f; true)
    elif $plan == "review" and $f.rules_sha != null and $r.report_ok != true then $rec | outcome("fail"; "rules-not-read"; $f; true)
    elif ($r.list | list_ok | not) then $rec | outcome("fail"; "bad-list"; $f; true)
    else
      $rec | drop_signoff($f) | take_list($f; $r; (if $plan == "review" then "review" else "settle" end))
      | judged($f; "clean"; counted($f; $plan))
    end;

# A record without the files of its last review has them again on that commit, where they are the PR's. Against another base
# the PR can have other files on the same commit. When the head moved back to that commit under the run, the facts hold the
# files of the one it read. The files of a review against another base say nothing about what the PR changes against this one,
# so they go. A record whose review named no base keeps its files.
($facts[0] | if .record.reviewed.files == null and .record.reviewed.head == .head and .record.reviewed.base == .base
                and ($result[0].read_head // .head) == .head
             then .record.reviewed.files = .files
             elif (.record.reviewed.base // .base) != .base then .record.reviewed.files = null else . end) as $f
| if $what == "plan" then {plan: plan($f), level: level($f)}
  else decide($f; $result[0]) end

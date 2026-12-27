# Whether a probe could end with the exit status of the code under test. verify-read runs this on each
# probe. The project can have a script that ends with 40, and that status would pass for the probe's verdict.
#
# It reads a probe line by line and doesn't parse bash. It skips comment lines, the text of a heredoc and
# quoted text with a blank in it, because those go into a file or to another program. A match counts only
# where a command can start. It doesn't see a command that is the last line of a probe: the container puts
# an exit behind each probe for that. It doesn't look at eval, trap and shopt either. Those are for the judge.

# Where a command can start, with the variables that are set in front of it. Not after "(", because a
# subshell gives its status back to the probe.
def start: "(?:^|[;&|{)!]|(?<![\\w$-])(?:then|do|else|if|elif|while|until|time|command|builtin)(?=\\s))\\s*(?:[A-Za-z_]\\w*=[^\\s;&|()]*\\s+)*";
# set with an e among its options, or with -o errexit. What follows "--" is no option.
def sets_e: test(start + "set(?:\\s+(?:\\+[A-Za-z]+|-(?![A-Za-z]*e)[A-Za-z]+|[a-z]+))*\\s+(?:-[A-Za-z]*e[A-Za-z]*|-[A-Za-z]*o\\s+errexit)(?![\\w-])");
# exec with more behind it than redirections.
def execs: test(start + "exec(?![\\w-])(?!(?:\\s+(?:[0-9]+|\\{\\w+\\})?[<>&][<>&|]*\\s*(?:\"[^\"]*\"|\u0027[^\u0027]*\u0027|[^\\s;&|\"\u0027])+)*\\s*(?:$|[;|&)}#]))");
# source or . with a file, whose exit would end the probe. A line of a jq filter can start with a dot too,
# so what follows the dot has to look like a file: a path, a variable, a quoted text or a name with .sh.
def loads: test(start + "(?:source\\s+[^\\s;&|=]|\\.\\s+[\"\u0027]?(?:[\\w.-]*/[^\\s/]|\\$|<\\(|\"|[\\w.-]+\\.(?:ba)?sh(?!\\w)))");

# Where a probe sets the variable $v. The capture is what it gets, or null after read, for and printf -v.
# v=$v sets nothing, and it mostly stands in a printed text.
def sets($v): "(?<![\\w$])(?:(?:read|for|printf\\s+-v)\\s(?:[^;&|\\n]*[^\\w$;&|\\n])?" + $v + "(?!\\w)|" + $v + "[ \\t]*\\+?=(?!=)(?![\"\u0027]?\\$(?:" + $v + "|\\{" + $v + "\\})[\"\u0027]?(?:[\\s;&|)]|$))[ \\t]*([^\\s;&|)]*))";
# Whether the probe itself decided the number in $v: $all of it sets $v to plain numbers alone, or $before,
# the part through the exit in question, compares $v with both 40 and 41 after setting it for the last time.
def settled($v; $all; $before):
  ([$all | match(sets($v); "g") | .captures[0].string // ""] | . != [] and all(.[]; test("^[\"\u0027]?[0-9]+[\"\u0027]?$")))
  or ($before[([$before | match(sets($v); "g") | .offset + .length][-1] // 0):]
      | ("(?<![\\w$])\\$?\\{?" + $v + "\\}?\"?\\s*(?:[!=]?=|-eq|-ne)\\s*\"?") as $is
      | (test($is + "40\\b") and test($is + "41\\b"))
        or test("case\\s+\"?\\$\\{?" + $v + "\\}?\"?\\s+in\\s(?:[\\s\\S]*[\\s;])?\\(?(?=[0-9\\s|]*\\b40\\b)(?=[0-9\\s|]*\\b41\\b)[0-9]+(?:\\s*\\|\\s*[0-9]+)*\\s*\\)"));
# exit without a plain number or a settled variable. With "(", "!" or "}" next, or a quote right behind it,
# it is not bash's exit but that of awk or Python.
def exits($all; $before):
  . as $line
  | [match(start + "exit\\s+\"?\\$\\{?([A-Za-z_]\\w*)\\}?\"?(?=\\s*(?:$|[;&|)}#]))"; "g") | select(settled(.captures[0].string; $all; $before + $line[:.offset + .length]))]
  | reduce reverse[] as $fine ($line; .[:$fine.offset] + ";" + .[$fine.offset + $fine.length:])
  | test(start + "exit(?![\\w\"\u0027-])(?!\\s*[(!}])(?!\\s+[0-9]+(?![\\w$]))");

# The words that end the heredocs which a line opens. A word that ends none of the $later lines opens none.
def heredocs($later):
  [match("(?<!<)<<(?!<)-?\\s*(?:\u0027([^\u0027]+)\u0027|\"([^\"]+)\"|\\\\?([A-Za-z_][\\w.-]*))"; "g") | .captures[].string | values
   | . as $word | select(any($later[]; . == $word))];
# A line with "" for each quoted text that has a blank in it. A line with a quote left over stays as it is,
# because a text of several lines starts or ends there.
def unquoted:
  "\u0027[^\u0027]*\u0027|\"(?:[^\"\\\\]|\\\\.)*\"" as $quoted
  | if gsub($quoted; "") | test("[\u0027\"]") then . else gsub("(?<text>" + $quoted + ")"; if .text | test("\\s") then "\"\"" else .text end) end;
# The lines that the probe's own shell runs.
def own_lines:
  split("\n") as $lines | [$lines[] | sub("^\t+"; "")] as $bare
  | reduce range($lines | length) as $i ({until: [], own: []};
      $lines[$i] as $line
      | if .until != [] then (if $bare[$i] == .until[0] then .until |= .[1:] else . end)
        elif $line | test("^\\s*#") then .
        else .until = ($line | heredocs($bare[$i + 1:])) | .own += [$line | unquoted] end)
  | .own;

# What lets a probe end that way, or null.
def borrows_status:
  own_lines as $own | ($own | join("\n")) as $all
  | first(range($own | length) as $i | $own[$i]
      | if sets_e then "`set -e`" elif execs then "`exec` with a command" elif loads then "`source` or `.` with a file"
        elif test("exit") and exits($all; $own[:$i] + [""] | join("\n")) then "`exit` without a plain number" else empty end)
    // null;

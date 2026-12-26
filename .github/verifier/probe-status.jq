# Whether a probe could end with the exit status of the code under test. verify-read runs this on each
# probe. The project can have a script that ends with 40, and that status would pass for the probe's verdict.
#
# It reads a probe line by line and doesn't parse bash. A comment line is skipped, and so is the text of a
# heredoc, which goes into a file or to another program. A match counts only where a command can start, so
# a word inside quotes seldom does. It doesn't see a command that is the last line of a probe: verify-run
# puts an exit behind each probe for that.

# Where a command can start. Not after "(", because a subshell gives its status back to the probe.
def start: "(?:^|[;&|{)!]|(?<![\\w$-])(?:then|do|else|if|elif|while|until|time|command|builtin)(?=\\s))\\s*";
# set with an e among its options, or with -o errexit. What follows "--" is no option.
def sets_e: test(start + "set(?:\\s+(?:\\+[A-Za-z]+|-(?![A-Za-z]*e)[A-Za-z]+|[a-z]+))*\\s+(?:-[A-Za-z]*e[A-Za-z]*|-[A-Za-z]*o\\s+errexit)(?![\\w-])");
# exec with more behind it than redirections.
def execs: test(start + "exec(?![\\w-])(?!(?:\\s+(?:[0-9]+|\\{\\w+\\})?[<>&][<>&|]*\\s*(?:\"[^\"]*\"|\u0027[^\u0027]*\u0027|[^\\s;&|\"\u0027])+)*\\s*(?:$|[;|&)}#]))");
# exit without a plain number. With "(", "!" or "}" next, or a quote right behind it, it is not bash's exit
# but that of awk or Python.
def exits: test(start + "exit(?![\\w\"\u0027-])(?!\\s*[(!}])(?!\\s+[0-9]+(?![\\w$]))");
# The words that end the heredocs which a line opens. A word that ends none of the $later lines opens none.
def heredocs($later):
  [match("(?<!<)<<(?!<)-?\\s*(?:\u0027([^\u0027]+)\u0027|\"([^\"]+)\"|\\\\?([A-Za-z_][\\w.-]*))"; "g") | .captures[].string | values
   | . as $word | select(any($later[]; . == $word))];

# What lets a probe end that way, or null.
def borrows_status:
  split("\n") as $lines | [$lines[] | sub("^\t+"; "")] as $bare
  | if $lines[0] // "" | test("^#!.*\\s-[A-Za-z]*e") then "`set -e`"
    else reduce range($lines | length) as $i ({until: [], found: null};
        $lines[$i] as $line
        | if .found then .
          elif .until != [] then (if $bare[$i] == .until[0] then .until |= .[1:] else . end)
          elif $line | test("^\\s*#") then .
          else .until = ($line | heredocs($bare[$i + 1:]))
            | .found = ($line | if sets_e then "`set -e`" elif execs then "`exec` with a command" elif exits then "`exit` without a plain number" else null end) end)
      | .found end;

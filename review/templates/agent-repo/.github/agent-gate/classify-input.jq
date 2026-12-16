# The classifier's input. Run with -r, the GitHub file list (the array from pulls/<n>/files)
# as input and --argjson paths '["a", "b"]'. Prints one block per listed path, in that order:
# "### <status> <path>", then the patch, or "(no text diff)" when the API gives none.
# A path that isn't in the file list still gets a block, so the model never misses one.
. as $files
| [$paths[] | . as $p
   | ([$files[] | select(.filename == $p)] | first // {status: "unknown"}) as $f
   | "### \($f.status) \($p)\n"
     + ($f.patch | if type == "string" and length > 0 then . else "(no text diff)" end)]
| join("\n\n")

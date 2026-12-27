# For claims-input.jq and verify.jq, so that a model reads no character that a report leaves out.

# Without the characters nobody sees, some of which can spell out hidden text: the ones that Unicode
# lists as drawn as nothing (Default_Ignorable_Code_Point), and the blank braille pattern. An emoji
# loses its variation selector and its joins with these, and stays an emoji.
def visible:
  explode
  | map(select(. < 173 or ((. == 173 or . == 847 or . == 4447 or . == 4448 or . == 6068 or . == 6069 or (. >= 6155 and . <= 6159)
      or (. >= 8203 and . <= 8205) or (. >= 8288 and . <= 8303) or . == 10240 or . == 12644 or (. >= 65024 and . <= 65039)
      or . == 65279 or . == 65440 or (. >= 65520 and . <= 65528) or (. >= 113824 and . <= 113827)
      or (. >= 119155 and . <= 119162) or (. >= 917504 and . <= 921599)) | not)))
  | implode;

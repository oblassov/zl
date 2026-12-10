#!/bin/sh
# Print the screen of zmx session $1 for the zl preview, with its colours.
# Some programs, such as Claude Code, draw blank gaps with the cursor-forward
# code ESC [ n C instead of spaces. fzf's preview drops that code, which
# removes the gaps, so replace each one with n spaces.
zmx history --screen --vt "$1" | awk '
  {
    out = ""
    while (match($0, /\033\[[0-9]*C/)) {
      n = substr($0, RSTART + 2, RLENGTH - 3)
      out = out substr($0, 1, RSTART - 1) sprintf("%*s", (n == "" ? 1 : n), "")
      $0 = substr($0, RSTART + RLENGTH)
    }
    print out $0
  }'

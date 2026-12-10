#!/bin/sh
# Print one line per zmx session for the zl menu: the name, a tab, then the
# program, folder and attached clients in aligned columns, then a tab and the
# full folder path, which the menu hides and uses for Alt+N. ZL_RECENT holds
# the sessions this zl entered, one per line, newest first. They come first in
# that order, then the other sessions in zmx list order. A session renamed
# by zl leaves its socket behind when it ends, and zmx list reports that once
# with err=, so skip such lines.
# zmx reports the folder as a URL, so a space arrives as %20. The first awk
# decodes each %XX in the cwd field back into its byte. LC_ALL=C makes %c print
# a raw byte, so a multibyte letter such as é (%C3%A9) comes out intact.
zmx list 2>/dev/null | LC_ALL=C awk -F'\t' -v OFS='\t' '
  function hex(c) { return index("0123456789abcdef", tolower(c)) - 1 }
  {
    for (i = 1; i <= NF; i++) if ($i ~ /^cwd=/) {
      s = $i; out = ""
      while (match(s, /%[0-9A-Fa-f][0-9A-Fa-f]/)) {
        out = out substr(s, 1, RSTART - 1) \
          sprintf("%c", hex(substr(s, RSTART + 1, 1)) * 16 + hex(substr(s, RSTART + 2, 1)))
        s = substr(s, RSTART + 3)
      }
      $i = out s
    }
    print
  }' | awk -F'\t' -v home="$HOME" '
  function line(i) {
    printf "%s\t%*s%-16s %-40s %s client%s\t%s\n", name[i], width - length(name[i]), "", \
      cmd[i], cwd[i], clients[i], (clients[i] == 1 ? "" : "s"), path[i]
  }
  BEGIN { m = split(ENVIRON["ZL_RECENT"], recent, "\n") }
  /name=/ && !/\terr=/ {
    delete f
    for (i = 1; i <= NF; i++) {
      k = $i; sub(/^ +/, "", k); v = k
      sub(/=.*/, "", k); sub(/^[^=]*=/, "", v); f[k] = v
    }
    dir = f["cwd"]; sub(/^file:\/\/[^\/]*/, "", dir)
    n++; name[n] = f["name"]; cmd[n] = (f["cmd"] != "" ? f["cmd"] : "shell"); path[n] = dir
    if (index(dir, home) == 1) dir = "~" substr(dir, length(home) + 1)
    cwd[n] = dir; clients[n] = f["clients"]
    at[f["name"]] = n
    if (length(f["name"]) > width) width = length(f["name"])
  }
  END {
    for (k = 1; k <= m; k++)
      if (recent[k] in at) { line(at[recent[k]]); shown[recent[k]] = 1 }
    for (i = 1; i <= n; i++) if (!(name[i] in shown)) line(i)
  }'

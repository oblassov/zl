#!/bin/sh
# Test zl against a private zmx session directory, so the tests never see or
# touch the user's own sessions. Each check prints PASS or FAIL, and the script
# exits 1 if any check fails. The menu checks drive zl in a scripted terminal
# with timed key presses, so a slow machine may need longer pauses.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
ZMX_DIR=$work/sock
export ZMX_DIR
unset ZMX_SESSION
# Use fzf's default layout, where Up moves to the next line, whatever the
# user's own fzf options say.
unset FZF_DEFAULT_OPTS FZF_DEFAULT_OPTS_FILE
failures=0

cleanup() {
  for s in $(zmx list --short 2>/dev/null); do zmx kill "$s" >/dev/null 2>&1; done
  rm -rf "$work"
}
trap cleanup EXIT

# check DESCRIPTION EXPECTED ACTUAL
check() {
  if [ "$2" = "$3" ]; then
    echo "PASS $1"
  else
    echo "FAIL $1: expected [$2], got [$3]"
    failures=$((failures + 1))
  fi
}

# attached: the names of the sessions with a client attached
attached() {
  zmx list | grep 'clients=1' | cut -f1 | sed 's/^ *name=//' | tr '\n' ' ' | sed 's/ $//'
}

# field SESSION KEY: the value of KEY in the zmx list line of SESSION
field() {
  zmx list | awk -F'\t' -v s="$1" -v k="$2" '{
    n = $1; sub(/^ *name=/, "", n)
    if (n == s) for (i = 2; i <= NF; i++) if (index($i, k "=") == 1) print substr($i, length(k) + 2)
  }'
}

# run_zl ARGS KEYS [DIR]: run "zl ARGS" with the zl.zsh in DIR, by default the
# repository, in a scripted terminal fed by the function KEYS, then print zl's
# exit status and the terminal's quit key afterwards
run_zl() {
  printf '. %s/zl.zsh\nzl %s\necho "ZL-EXIT=$?"\nstty -a\n' "${3:-$here}" "$1" >"$work/t.zsh"
  "$2" | script -q -c "zsh -f $work/t.zsh" "$work/t.log" >/dev/null 2>&1
  printf '%s %s' "$(grep -a -o 'ZL-EXIT=[0-9]*' "$work/t.log" | cut -d= -f2)" \
    "$(grep -a -o 'quit = [^;]*' "$work/t.log" | tr -d '\r')"
}

# Help and the inside-a-session guard
for a in help -h --help; do
  check "zl $a prints the manual" "zl - switch between zmx sessions from one terminal" \
    "$(zsh -fc ". '$here/zl.zsh'; zl $a" | head -n 1)"
done
check "zl refuses inside a session" 1 "$(ZMX_SESSION=x zsh -fc ". '$here/zl.zsh'; zl" 2>/dev/null; echo $?)"

# The list: decoded folders, and the session just left comes first. The
# folders stay in place, and the menu checks reuse "zt dir".
for d in "zt dir" "zt é" "zt 100%"; do
  mkdir "$work/$d"
  (cd "$work/$d" && zmx run "$d" true >/dev/null 2>&1)
  check "list shows the folder of session '$d'" "$work/$d" \
    "$("$here/zl_list.sh" | awk -F'\t' -v s="$d" '$1 == s { print $3 }')"
done
check "list puts the given session first" "zt é" "$(ZL_RECENT="zt é" "$here/zl_list.sh" | head -n 1 | cut -f1)"
check "list shows ZL_RECENT sessions in that order, then the rest" "zt 100%|zt dir|zt é" \
  "$(ZL_RECENT=$(printf 'zt 100%%\nzt dir') "$here/zl_list.sh" | cut -f1 | paste -sd'|')"
for d in "zt dir" "zt é" "zt 100%"; do zmx kill "$d" >/dev/null; done

# The preview turns cursor-forward codes into spaces
zmx run zt-p printf 'a\033[5Cb\n' >/dev/null 2>&1
check "preview keeps gaps drawn with cursor-forward codes" 1 \
  "$("$here/zl_preview.sh" zt-p | grep -c 'a     b')"
zmx kill zt-p >/dev/null

# The menu, driven key by key
(cd "$work/zt dir" && zmx run zt-dir true >/dev/null 2>&1)
keys_main() {
  sleep 2; attached >"$work/start"
  printf '\034'; sleep 1.5; printf '\r'; sleep 1.5; attached >"$work/enter"
  printf '\034'; sleep 1.5; printf 'zt-b'; sleep 0.7; printf '\r'; sleep 1.5; attached >"$work/create"
  printf '\034'; sleep 0.05; printf '\034'; sleep 2; attached >"$work/previous"
  printf '\034'; sleep 1.5; printf '\033'; sleep 1.5; attached >"$work/esc"
  printf '\034'; sleep 1.5; printf 'zt-c sleep 300'; sleep 0.7; printf '\r'; sleep 1.5; field zt-c cmd >"$work/command"
  printf '\034'; sleep 1.5; printf 'zt-q true'; sleep 0.7; printf '\r'; sleep 2
  printf 'zt-dir'; sleep 0.7; printf '\033n'; sleep 1; printf 'zt-n\r'; sleep 1.5
  field zt-n cwd | sed 's|^file://[^/]*||' >"$work/alt-n"
  printf '\034'; sleep 1.5; printf 'zt-a'; sleep 0.7; printf '\033r'; sleep 1; printf 'echo sent-ok\r'; sleep 1.5
  zmx history zt-a | grep -c '^sent-ok$' >"$work/alt-r"
  printf '\025zt-b'; sleep 0.7; printf '\004'; sleep 1; printf 'y\r'; sleep 1.5
  zmx list --short | grep -c '^zt-b$' >"$work/ctrl-d"
  printf '\021'; sleep 1.5
}
result=$(run_zl zt-a keys_main)
check "zl NAME attaches to NAME" zt-a "$(cat "$work/start")"
check "Enter on the first line goes back to the session just left" zt-a "$(cat "$work/enter")"
check "Enter on a new name creates it" zt-b "$(cat "$work/create")"
check "Ctrl+\\ twice switches to the previous session" zt-a "$(cat "$work/previous")"
check "Esc goes back to the session just left" zt-a "$(cat "$work/esc")"
check "NAME COMMAND runs COMMAND" "sleep 300" "$(cat "$work/command")"
check "a command that exits at once reopens the menu, and Alt+N creates in the folder" \
  "$(printf '%s' "$work" | sed 's/ /%20/g')/zt%20dir" "$(cat "$work/alt-n")"
check "Alt+R types a command into the session" 1 "$(cat "$work/alt-r")"
check "Ctrl+D with y kills the session" 0 "$(cat "$work/ctrl-d")"
check "Ctrl+Q quits with status 0 and restores the quit key" "0 quit = ^\\" "$result"

keys_order() {
  sleep 2; printf '\034'; sleep 1.5; printf 'zt-c'; sleep 0.7; printf '\r'; sleep 1.5
  printf '\034'; sleep 1.5; printf '\033[A'; sleep 0.5; printf '\r'; sleep 1.5; attached >"$work/order"
  printf '\034'; sleep 1.5; printf 'zt-dir'; sleep 0.7; printf '\004'; sleep 1; printf 'y\r'; sleep 1.5
  printf '\025'; sleep 0.7; printf '\033[A'; sleep 0.3; printf '\033[A'; sleep 0.5; printf '\r'; sleep 1.5
  attached >"$work/reload"
  printf '\034'; sleep 1.5; printf '\021'; sleep 1.5
}
run_zl zt-n keys_order >/dev/null
check "Up then Enter attaches the session entered before the one just left" zt-n "$(cat "$work/order")"
check "the list keeps its order after Ctrl+D reloads it" zt-a "$(cat "$work/reload")"

keys_rename() {
  sleep 2; printf '\034'; sleep 1.5; printf '\033OQ'; sleep 1; printf 'zt-r\r'; sleep 1.5
  zmx list --short | grep -c '^zt-[ar]$' >"$work/rename"; zmx list --short | grep -x zt-r >>"$work/rename"
  printf '\033'; sleep 1.5; attached >"$work/rename-esc"
  printf '\034'; sleep 1.5; printf '\r'; sleep 1.5; attached >"$work/rename-first"
  printf '\034'; sleep 1.5; printf '\033OQ'; sleep 1; printf 'zt-c\r'; sleep 1.5
  zmx list --short | grep -c '^zt-[rc]$' >"$work/rename-taken"
  printf '\021'; sleep 1.5
}
run_zl zt-a keys_rename >/dev/null
check "F2 renames the highlighted session" "1 zt-r" "$(tr '\n' ' ' <"$work/rename" | sed 's/ $//')"
check "Esc after a rename goes back to the renamed session" zt-r "$(cat "$work/rename-esc")"
check "the renamed session keeps its place at the top" zt-r "$(cat "$work/rename-first")"
check "F2 refuses a name that is taken" 2 "$(cat "$work/rename-taken")"
zmx send zt-r "$(printf 'exit\r')" >/dev/null; sleep 1.5
check "list hides a renamed session that has ended" 0 "$("$here/zl_list.sh" | cut -f1 | grep -c '^zt-r$')"

# zt-k is entered from zt-j and killed in the menu, then the shell in zt-j exits.
keys_ended() {
  sleep 2; printf '\034'; sleep 1.5; printf 'zt-k'; sleep 0.7; printf '\r'; sleep 1.5
  printf '\034'; sleep 1.5; printf '\004'; sleep 1; printf 'y\r'; sleep 1.5
  printf '\033'; sleep 1.5; attached >"$work/esc-killed"
  printf 'exit\r'; sleep 1.5; printf '\033'; sleep 1.5
  zmx list --short | grep -c '^zt-[jk]$' >"$work/esc-ended"
  grep -a -c 'ZL-EXIT=0' "$work/t.log" >"$work/esc-quit"
  # Esc has quit zl by now. If it did not, these keys do, so the test cannot hang.
  printf '\034'; sleep 1; printf '\021'; sleep 1
}
run_zl zt-j keys_ended >/dev/null
check "Esc after killing the session just left goes to the one before it" zt-j "$(cat "$work/esc-killed")"
check "Esc quits when every session entered has ended" 1 "$(cat "$work/esc-quit")"
check "Esc does not start an ended session again" 0 "$(cat "$work/esc-ended")"

# The shell in a renamed session sources zl.zsh from a private ZDOTDIR, as a
# shell that sources zl.zsh from ~/.zshrc does, and prints ZMX_SESSION after
# F2 has renamed its session.
mkdir "$work/zdot"
printf '. %s/zl.zsh\n' "$here" >"$work/zdot/.zshrc"
zmx run zt-e true >/dev/null 2>&1
zmx send zt-e "$(printf 'ZDOTDIR=%s exec zsh -i\r' "$work/zdot")" >/dev/null; sleep 1.5
keys_follow() {
  sleep 2; printf '\034'; sleep 1.5; printf '\033OQ'; sleep 1; printf 'zt-f\r'; sleep 1.5
  zmx send zt-f "$(printf '\r')"; sleep 1
  zmx send zt-f "$(printf "print -r -- \"E=\$ZMX_SESSION\"\r")"; sleep 1
  zmx history zt-f | grep -a -c '^E=zt-f' >"$work/follow"
  printf '\021'; sleep 1.5
}
run_zl zt-e keys_follow >/dev/null
check "the shell in a renamed session takes the new name" 1 "$(cat "$work/follow")"

# A clone outside ~/.custom/zl: copy the scripts elsewhere and hide the real
# home, so zl can only find its list and preview next to the zl.zsh it was
# sourced from. Up then Enter attaches the second line, which needs the list.
mkdir "$work/copy" "$work/home"
cp "$here/zl.zsh" "$here/zl_list.sh" "$here/zl_preview.sh" "$work/copy"
keys_copy() {
  sleep 2; printf '\034'; sleep 1.5; printf 'zt-y'; sleep 0.7; printf '\r'; sleep 1.5
  printf '\034'; sleep 1.5; printf '\033[A'; sleep 0.5; printf '\r'; sleep 1.5; attached >"$work/copy-up"
  printf '\034'; sleep 1.5; printf '\021'; sleep 1.5
}
(HOME=$work/home run_zl zt-x keys_copy "$work/copy" >/dev/null)
check "zl finds its helper scripts next to the zl.zsh it was sourced from" zt-x "$(cat "$work/copy-up")"

keys_esc() { sleep 2; printf '\033'; sleep 1.5; }
check "plain zl quits on Esc when there is no session to go back to" "0 quit = ^\\" "$(run_zl '' keys_esc)"

[ "$failures" -eq 0 ] && echo "All checks passed." || echo "$failures check(s) failed."
[ "$failures" -eq 0 ]

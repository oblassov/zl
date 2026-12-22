# zl: switch between zmx sessions from one terminal with an fzf menu.
# "zl help" prints the manual, which describes every command and key.
# The preview moves to the right when the window has more than twice as many
# columns as lines, because a terminal cell is about twice as tall as wide.
zl() {
  if [[ $1 == (help|-h|--help) ]]; then
    cat <<'EOF'
zl - switch between zmx sessions from one terminal

USAGE
  zl              open the session menu
  zl NAME         attach to NAME, creating it if needed, then use the menu
  zl help         show this manual (also zl -h and zl --help)

INSIDE A SESSION
  Ctrl+\          detach and open the menu; the session keeps running
  Ctrl+\ Ctrl+\   switch to the previous session
  exit            end the session for good

IN THE MENU
  type text       filter the list by session name
  Up / Down       move the highlight
  Enter           attach to the highlighted session, or create the typed
                  name if no session matches
  NAME COMMAND    then Enter: create NAME running COMMAND, such as
                  "editor nvim ."; quotes work as in a shell
  Alt+Enter       create exactly the typed name, even if it matches a session
  Alt+N           ask for "NAME [COMMAND]" and create it in the highlighted
                  session's folder
  Alt+R           ask for a command and type it into the highlighted session;
                  the menu stays open
  Ctrl+D          kill the highlighted session after a y/N question
  F2              ask for a new name and rename the highlighted session
  Ctrl+\          switch to the previous session
  Esc             go back to the session just left (Ctrl+C and Ctrl+G too);
                  if it has ended, to the one before it, or quit zl if every
                  session entered from this zl has ended
  Ctrl+Q          quit zl; every session keeps running

LIST AND PREVIEW
  Each line shows a session's name, program, folder and attached clients.
  The sessions entered from this zl come first, the most recent at the top,
  so the session just left is highlighted. Sessions entered elsewhere follow.
  The preview shows the highlighted session's screen: on the right in a
  landscape window, below the list in a portrait one.

NOTES
  zl refuses to run inside a zmx session.
  Alt+R types into whatever runs in the session, Neovim included.
  Ctrl+[ does not work as Esc: Ghostty sends it as ESC [ 91 ; 5 u.
  zmx has no rename, so F2 moves the session's socket. The session's shell
  takes the new name into ZMX_SESSION at its next prompt, so the prompt and
  zmx detach follow the rename. A program or nested shell started before the
  rename keeps the old name. zmx keeps writing its log under the old name.
  Without zl, plain zmx works: zmx attach NAME, zmx list, zmx kill NAME.
  Files: zl.zsh (this command), zl_list.sh (the list) and zl_preview.sh (the
  preview), all in the folder zl.zsh was sourced from.
EOF
    return 0
  fi
  if [[ -n $ZMX_SESSION ]]; then
    echo "zl: already inside zmx session $ZMX_SESSION" >&2
    return 1
  fi
  local name=$1 next dir=$PWD rc old new sock skip_attach=0
  local -a words cmd recent live
  # The helper scripts sit next to zl.zsh, wherever it was cloned.
  local here=${functions_source[zl]:A:h}
  # Ctrl+\ is the terminal's quit key outside raw mode. Turn it off while zl
  # runs, so a second Ctrl+\ pressed before fzf starts waits for fzf instead
  # of killing it. The always block restores the terminal however zl ends.
  local tty_settings=$(stty -g)
  stty quit undef
  {
    while true; do
      if [[ -n $name ]] && (( ! skip_attach )); then
        # recent holds the sessions this zl entered, newest first. The menu
        # lists them first, so sessions used from other windows stay below.
        recent=($name ${recent:#$name})
        # A command that exits at once makes attach fail. zmx prints the error,
        # and the menu opens again instead of zl stopping.
        (cd -- "$dir" && zmx attach "$name" "${cmd[@]}")
        cmd=()
      fi
      skip_attach=0
      next=$(ZL_RECENT=${(F)recent} "$here/zl_list.sh" | ZL_RECENT=${(F)recent} ZL_DIR=$here fzf --prompt "zmx session> " --height 100% \
        --delimiter '\t' --with-nth 1,2 --nth 1 --accept-nth 1 --tabstop 1 \
        --preview '"$ZL_DIR/zl_preview.sh" {1}' --preview-window down,50% \
        --bind 'start,resize:transform:[ "$FZF_COLUMNS" -gt $((FZF_LINES * 2)) ] && echo "change-preview-window(right,50%)" || echo "change-preview-window(down,50%)"' \
        --header $'Enter: attach or create (NAME COMMAND runs COMMAND)  Alt+Enter: create typed name\nAlt+N: new session in highlighted folder  Alt+R: type a command into highlighted\nCtrl+D: kill  F2: rename  Ctrl+\\: previous session  Esc: back  Ctrl+Q: quit' \
        --bind enter:accept-or-print-query --bind alt-enter:print-query \
        --bind 'ctrl-d:execute(printf "Kill zmx session %s? [y/N] " {1}; read -r answer; [ "$answer" = y ] && zmx kill {1})+reload("$ZL_DIR/zl_list.sh")' \
        --bind 'alt-n:become(printf "New session in %s, NAME [COMMAND]: " {3} >/dev/tty; read -r line </dev/tty; printf "%s\t%s" {3} "$line"; exit 4)' \
        --bind 'alt-r:execute(printf "Command to type into %s: " {1}; read -r line; [ -n "$line" ] && zmx send {1} "$(printf "%s\r" "$line")")+refresh-preview' \
        --bind 'f2:become(printf "Rename %s to: " {1} >/dev/tty; read -r line </dev/tty; printf "%s\t%s" {1} "$line"; exit 6)' \
        --bind 'ctrl-q:become(exit 3)' --bind 'ctrl-\:become(exit 5)')
      rc=$?
      dir=$PWD
      case $rc in
        0) ;;
        4) # Alt+N: next is "FOLDER<TAB>NAME [COMMAND...]"
          dir=${next%%$'\t'*}
          next=${next#*$'\t'} ;;
        130) # Esc, Ctrl+C or Ctrl+G: reattach the newest entered session that still
          # runs, or stop if there is none. zmx attach would start an ended one again.
          live=(${(f)"$("$here/zl_list.sh" | cut -f1)"})
          recent=(${recent:*live})
          (( ${#recent} )) || return 0
          name=$recent[1]
          continue ;;
        3) return 0 ;; # Ctrl+Q
        6) # F2: next is "OLD<TAB>NEW". Reopen the menu without attaching.
          old=${next%%$'\t'*} new=${next#*$'\t'}
          skip_attach=1
          [[ -n $new ]] || continue
          sock=$(_zl_socket_dir)
          if [[ $new == */* || -e $sock/$new ]]; then
            echo "zl: cannot rename $old to $new: the name has a / or is taken" >&2
          elif mv -- "$sock/$old" "$sock/$new"; then
            recent=("${(@)recent:/$old/$new}")
            [[ $name == "$old" ]] && name=$new
          fi
          continue ;;
        5) # Ctrl+\ again: switch to the session before the one just left
          if [[ -n $recent[2] ]] && zmx list --short | grep -qxF -- "$recent[2]"; then
            next=$recent[2]
          else
            continue
          fi ;;
        *) echo "zl: fzf failed" >&2; return 1 ;;
      esac
      words=(${(Q)${(z)next}})
      if (( ${#words} )); then
        name=$words[1]
        cmd=(${words[2,-1]})
      fi
    done
  } always {
    stty "$tty_settings"
  }
}

# _zl_socket_dir: print the folder that holds zmx's session sockets.
_zl_socket_dir() {
  zmx version | sed -n 's/^socket_dir\t*//p'
}

# zmx sets ZMX_SESSION when it starts a session's shell, and F2 renames the
# session by moving its socket, so the shell keeps the old name. Before each
# prompt, when the socket for ZMX_SESSION is gone, take the name of the
# session whose shell is this one: zmx list reports the shell's pid.
# The hook runs first, so prompt themes that show ZMX_SESSION see the new name.
_zl_follow_rename() {
  [[ -n $ZMX_SESSION ]] || return 0
  : ${_zl_sock:=$(_zl_socket_dir)}
  [[ -S $_zl_sock/$ZMX_SESSION ]] && return 0
  local name=$(zmx list 2>/dev/null | awk -F'\t' -v pid="pid=$$" \
    '$2 == pid { sub(/^ *name=/, "", $1); print $1 }')
  [[ -n $name ]] && export ZMX_SESSION=$name
  return 0
}
precmd_functions=(_zl_follow_rename ${precmd_functions:#_zl_follow_rename})

# zl

zl switches between [zmx](https://github.com/neurosnap/zmx) sessions from one
terminal with an fzf menu. Ctrl+\ inside a session detaches and opens the
menu. The menu lists the sessions this zl entered first, newest at the top,
and shows a preview of the highlighted session's screen. From the menu you
can attach, create, rename and kill sessions, or type a command into one.

## Requirements

- zsh 5.9
- zmx 1.0.2
- fzf 0.75.0
- `script` from util-linux, for `make test`
- shellcheck 0.12, for `make lint`

These are the versions zl is tested with.

## Install

Clone the repository into any folder and source `zl.zsh` from `~/.zshrc`:

```sh
git clone https://github.com/oblassov/zl.git ~/src/zl
echo 'source ~/src/zl/zl.zsh' >>~/.zshrc
```

zl finds `zl_list.sh` and `zl_preview.sh` next to the `zl.zsh` it was sourced
from.

## Use

```sh
zl              # open the session menu
zl NAME         # attach to NAME, creating it if needed, then use the menu
zl help         # print the manual with every command and key
```

## Tests

`make test` runs `tests/run.sh`. The tests use a private zmx session folder,
so they never see or touch your own sessions. They drive zl in a scripted
terminal with timed key presses, so a slow machine may need longer pauses.

`make lint` checks the syntax of every script and runs shellcheck on the
POSIX shell scripts.

## License

MIT, see [LICENSE](LICENSE).

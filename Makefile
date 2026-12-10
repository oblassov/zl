# make test runs the zl tests against a private zmx session directory.
# make lint runs the static checks.
SH_SCRIPTS = zl_list.sh zl_preview.sh tests/run.sh

.PHONY: test lint

test:
	sh tests/run.sh

lint:
	zsh -n zl.zsh
	for f in $(SH_SCRIPTS); do sh -n "$$f" || exit 1; done
	shellcheck -s sh -- $(SH_SCRIPTS)

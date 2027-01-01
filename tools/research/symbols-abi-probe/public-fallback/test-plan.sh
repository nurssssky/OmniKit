#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
"${CC:-cc}" -std=c11 -Wall -Wextra -Werror -pedantic \
    "$here/SymbolFallbackPlan.c" "$here/test-plan.c" -lm -o "$work/test-plan"
"$work/test-plan"

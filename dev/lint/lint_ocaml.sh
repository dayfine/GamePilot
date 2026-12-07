#!/bin/sh
# Builds the OCaml linters in dev/lint/ and runs them over the roots in dev/lint/ocaml_lint.conf.
# Waived findings live in dev/lint/ocaml_lint_exceptions.conf (one reason per entry).
# Long comments (comment_length) fail only where the change against BASE touches them; with
# --all-comments every long comment in the tree is listed.
#   sh dev/lint/lint_ocaml.sh [--all-comments | BASE]    (default BASE: $LINT_BASE or origin/main)
set -eu
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root/dev/lint"
dune build ./bin/main.exe
cd "$root"
lint=dev/lint/_build/default/bin/main.exe
if [ "${1:-}" = "--all-comments" ]; then
    exec "$lint" dev/lint/ocaml_lint.conf
fi
changed=$(mktemp)
trap 'rm -f "$changed"' EXIT
sh dev/lint/changed_lines.sh "${1:-${LINT_BASE:-origin/main}}" >"$changed"
"$lint" dev/lint/ocaml_lint.conf "$changed"

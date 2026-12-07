#!/bin/sh
# Tests dev/lint/changed_lines.sh on a scratch git repo: an added line, a changed line, a deleted
# line, a new file and a file that is not OCaml.
#   sh dev/lint/test_changed_lines.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
git init -q -b main
git config user.email test@example.com
git config user.name test
printf 'a\nb\nc\nd\n' >m.ml
printf 'a\nb\nc\n' >n.mli
printf 'a\n' >notes.txt
git add . && git commit -qm base
git checkout -qb pr
printf 'a\nB\nc\nd\ne\n' >m.ml
printf 'a\nc\n' >n.mli
printf 'x\ny\n' >new.ml
printf 'b\n' >notes.txt
git add -A && git commit -qm pr
expected='m.ml 2
m.ml 5
n.mli 1
n.mli 2
new.ml 1
new.ml 2'
got=$(sh "$here/changed_lines.sh" main | sort -u)
if [ "$got" = "$expected" ]; then echo "ok   changed_lines"; else
    echo "FAIL changed_lines: expected"; echo "$expected"; echo "got"; echo "$got"; exit 1; fi

#!/bin/sh
# Tests link_submodules.sh on throwaway repos: a fresh worktree's submodule is cloned borrowing
# from the main clone, and an already cloned one is repacked down to what it does not borrow.
set -eu

script=$(cd "$(dirname "$0")" && pwd)/link_submodules.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GIT_ALLOW_PROTOCOL=file
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

fail() { echo "FAIL: $1"; exit 1; }
# KB of objects a clone holds itself, loose and packed.
own_kb() { git -C "$1" count-objects -v | awk '/^size:|^size-pack:/{t += $2} END {print t}'; }

git init -q "$tmp/sub"
for i in 1 2 3; do
    head -c 200000 /dev/urandom >"$tmp/sub/blob$i"
    git -C "$tmp/sub" add . && git -C "$tmp/sub" commit -qm "c$i"
done
git init -q "$tmp/super"
git -C "$tmp/super" -c protocol.file.allow=always submodule add -q "$tmp/sub" third_party/sub
git -C "$tmp/super" commit -qm super
git -c protocol.file.allow=always clone -q --recurse-submodules "$tmp/super" "$tmp/main"
ref=$(git -C "$tmp/main/third_party/sub" rev-parse --path-format=absolute --git-dir)

# A fresh worktree: the script clones the submodule with --reference.
git -C "$tmp/main" worktree add -q "$tmp/wt1"
(cd "$tmp/wt1" && sh "$script" >/dev/null 2>&1)
own=$(git -C "$tmp/wt1/third_party/sub" rev-parse --path-format=absolute --git-dir)
grep -qxF "$ref/objects" "$own/objects/info/alternates" || fail "fresh clone does not borrow"
[ -f "$tmp/wt1/third_party/sub/blob3" ] || fail "fresh clone not checked out"

# A worktree that cloned its own copy: the script links it and drops the borrowed objects.
git -C "$tmp/main" worktree add -q "$tmp/wt2"
git -C "$tmp/wt2" -c protocol.file.allow=always submodule update -q --init
own=$(git -C "$tmp/wt2/third_party/sub" rev-parse --path-format=absolute --git-dir)
[ "$(own_kb "$tmp/wt2/third_party/sub")" -gt 100 ] ||
    fail "own clone should start with its own pack"
(cd "$tmp/wt2" && sh "$script" >/dev/null)
grep -qxF "$ref/objects" "$own/objects/info/alternates" || fail "own clone does not borrow"
[ "$(own_kb "$tmp/wt2/third_party/sub")" -lt 100 ] ||
    fail "own clone kept the borrowed objects"
git -C "$tmp/wt2/third_party/sub" fsck --no-progress 2>/dev/null || fail "own clone broken after repack"

# Run again: nothing changes, one alternates line.
(cd "$tmp/wt2" && sh "$script" >/dev/null)
[ "$(grep -c . "$own/objects/info/alternates")" -eq 1 ] || fail "alternates line repeated"

# The main clone itself is left alone.
(cd "$tmp/main" && sh "$script") | grep -q "main clone" || fail "main clone not recognised"

echo "test_link_submodules: ok"

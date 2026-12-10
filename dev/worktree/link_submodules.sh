#!/bin/sh
# Gives a linked worktree its submodules without a second copy of their history: each submodule
# borrows the objects of the main clone's checkout of it (git alternates). A worktree's own
# submodule clones cost about 1.3 GB (Arduino-Source and Packages); borrowed, a few MB.
#
#   sh dev/worktree/link_submodules.sh [path...]   (run inside the worktree; default: every submodule)
#
# A submodule not checked out yet is cloned with `git submodule update --init --reference`. One
# already checked out gets the alternates line, then `git repack -d` packs
# its loose objects and `git repack -a -d -l` drops what it borrows.
# A path the main clone has not checked out is skipped; one it holds shallow is cloned as usual. The main clone keeps its own objects:
# never `git gc --prune=now` in its submodules while worktrees borrow from them.
set -eu

top=$(git rev-parse --show-toplevel)
common=$(git -C "$top" rev-parse --path-format=absolute --git-common-dir)
main=$(dirname "$common")
if [ "$top" = "$main" ]; then
    echo "link_submodules: $top is the main clone; nothing to borrow"
    exit 0
fi

if [ "$#" -eq 0 ]; then
    set -- $(git -C "$top" config -f .gitmodules --get-regexp '\.path$' | awk '{print $2}')
fi

size_kb() { du -sk "$1" | cut -f1; }

for path in "$@"; do
    if ! ref=$(git -C "$main/$path" rev-parse --path-format=absolute --git-dir 2>/dev/null) ||
        [ "$ref" = "$common" ]; then
        echo "link_submodules: skip $path: the main clone has no checkout of it"
        continue
    fi
    if [ "$(git -C "$main/$path" rev-parse --is-shallow-repository)" = true ]; then
        echo "link_submodules: $path keeps its own objects: the main clone's copy is shallow" \
            "(git -C $main/$path fetch --unshallow once to share it)"
        git -C "$top" submodule update --init -- "$path"
        continue
    fi
    case $(git -C "$top" submodule status -- "$path") in
    -*)
        git -C "$top" submodule update --init --reference "$ref" -- "$path"
        echo "link_submodules: $path cloned, borrowing from $ref"
        continue
        ;;
    esac
    own=$(git -C "$top/$path" rev-parse --path-format=absolute --git-dir)
    if [ "$own" = "$ref" ]; then
        continue
    fi
    alternates="$own/objects/info/alternates"
    if ! grep -qxF "$ref/objects" "$alternates" 2>/dev/null; then
        echo "$ref/objects" >>"$alternates"
    fi
    before=$(size_kb "$own")
    git -C "$top/$path" repack -d -q
    git -C "$top/$path" repack -a -d -l -q
    git -C "$top/$path" prune-packed
    echo "link_submodules: $path now borrows from $ref ($((before / 1024)) MB -> $(($(size_kb "$own") / 1024)) MB)"
done

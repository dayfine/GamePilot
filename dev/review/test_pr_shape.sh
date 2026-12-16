#!/bin/sh
# Tests dev/review/pr_shape.sh on scratch git repos: each case commits a base, branches, commits
# the PR's files and checks the script's exit status and the lines it prints.
#   sh dev/review/test_pr_shape.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0
sv=src/games/pokemon/sv

repo() { # name: a fresh repo with one base commit, on branch pr; prints its path
    r=$tmp/$1
    git init -q -b main "$r"
    git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
    git -C "$r" checkout -q -b pr
    echo "$r"
}

add() { # repo, path...: writes each file and commits them
    r=$1
    shift
    for p in "$@"; do
        mkdir -p "$r/$(dirname "$p")"
        echo "$p" >"$r/$p"
    done
    git -C "$r" add -A
    git -C "$r" -c user.name=t -c user.email=t@t commit -q -m change
}

images() { # repo, folder, count: adds count .jpg files under the folder
    r=$1
    dir=$2
    n=$3
    i=0
    set --
    while [ "$i" -lt "$n" ]; do
        set -- "$@" "$dir/frame-$i.jpg"
        i=$((i + 1))
    done
    add "$r" "$@"
}

check() { # name, repo, body text, want exit, want pattern...: runs the check, greps its output
    name=$1
    r=$2
    printf '%s\n' "$3" >"$tmp/body"
    want=$4
    shift 4
    got=0
    out=$(cd "$r" && sh "$here/pr_shape.sh" main pr "$tmp/body") || got=$?
    ok=1
    [ "$got" -eq "$want" ] || ok=0
    for pat in "$@"; do
        printf '%s\n' "$out" | grep -qE "$pat" || { ok=0; echo "  missing: $pat"; }
    done
    if [ "$ok" -eq 1 ]; then
        echo "ok   $name"
    else
        echo "FAIL $name (exit $got, want $want)"
        printf '%s\n' "$out" | sed 's/^/  | /'
        fails=$((fails + 1))
    fi
}

many() { # repo, count: adds count doc files
    r=$1
    n=$2
    i=0
    set --
    while [ "$i" -lt "$n" ]; do
        set -- "$@" "docs/page-$i.md"
        i=$((i + 1))
    done
    add "$r" "$@"
}

valid_body="Summarize the change in one sentence.

## Why
Explain what was wrong or missing.

## How
Describe the change; no contract change.

## Tested
Unit tests pass."

r=$(repo under)
many "$r" 19
check "19 files pass R38" "$r" "$valid_body" 0 "^R36 OK:" "^R38 OK: 19 files" "^R37-split OK" "^R37-frames OK: no reader"

# Omitting BODY_FILE skips R36 and still checks R37/R38.
got=0
out=$(cd "$r" && sh "$here/pr_shape.sh" main pr) || got=$?
if [ "$got" -eq 0 ] && printf '%s\n' "$out" | grep -qE "^R36 OK: skipped"; then
    echo "ok   omitted body file skips R36"
else
    echo "FAIL omitted body file skips R36 (exit $got)"
    printf '%s\n' "$out" | sed 's/^/  | /'
    fails=$((fails + 1))
fi

# R36.3 PR body structure cases.
check "R36: empty body fails" "$r" "" 1 "^R36 FAIL:.*plain-text summary.*missing ## Why.*missing ## How.*missing ## Tested"
check "R36: starts with ## Summary fails" "$r" "## Summary
A sentence.

## Why
Reason.

## How
Change.

## Tested
Tests." 1 "^R36 FAIL:.*plain-text summary"
check "R36: starts with ## Why fails" "$r" "## Why
Reason.

## How
Change.

## Tested
Tests." 1 "^R36 FAIL:.*plain-text summary"
check "R36: starts with bullet fails" "$r" "- A bullet.

## Why
Reason.

## How
Change.

## Tested
Tests." 1 "^R36 FAIL:.*plain-text summary"
check "R36: starts with code fence fails" "$r" '```
code
```

## Why
Reason.

## How
Change.

## Tested
Tests.' 1 "^R36 FAIL:.*plain-text summary"
check "R36: missing ## Why fails" "$r" "One sentence.

## How
Change.

## Tested
Tests." 1 "^R36 FAIL:.*missing ## Why"
check "R36: missing ## How fails" "$r" "One sentence.

## Why
Reason.

## Tested
Tests." 1 "^R36 FAIL:.*missing ## How"
check "R36: missing ## Tested fails" "$r" "One sentence.

## Why
Reason.

## How
Change." 1 "^R36 FAIL:.*missing ## Tested"
check "R36: wrong heading order (## How before ## Why) fails" "$r" "One sentence.

## How
Change.

## Why
Reason.

## Tested
Tests." 1 "^R36 FAIL:.*in order: ## Why, ## How, ## Tested"
check "R36: empty ## Tested section fails" "$r" "One sentence.

## Why
Reason.

## How
Change.

## Tested
" 1 "^R36 FAIL:.*## Tested has no body"
check "R36: empty ## Why section fails" "$r" "One sentence.

## Why

## How
Change.

## Tested
Tests." 1 "^R36 FAIL:.*## Why has no body"

r=$(repo over)
many "$r" 20
check "20 files fail R38" "$r" "$valid_body" 1 "^R36 OK:" "^R38 FAIL: 20 files"
check "20 files with an R38 reason pass" "$r" "$valid_body
R38: rename only, 1-3 lines per file" 0 "^R36 OK:" "^R38 OK: 20 files, .*rename only"
check "an R38 line with no reason fails" "$r" "$valid_body
R38:" 1 "^R36 OK:" "^R38 FAIL"

r=$(repo mixed)
images "$r" $sv/readers/test/images/wild-ball 8
add "$r" $sv/readers/lib/wild_ball_button.ml $sv/actions/lib/catch.ml
check "reader beside an action fails R37" "$r" "$valid_body" 1 "^R36 OK:" "^R37-split FAIL: 1 reader files beside 1 behaviour" \
    "ok wild_ball_button: 8 images in .*images/wild-ball/"
check "reader beside an action with an R37 reason passes" "$r" "$valid_body
R37: the reader's first user, 10 lines" 0 \
    "^R36 OK:" "^R37-split OK: .*first user"

r=$(repo plan)
add "$r" src/games/foo/readers/lib/menu.ml src/games/foo/programs/story/plans/01.plan.json
check "reader beside a plan fails R37 (non-Pokemon game)" "$r" "$valid_body" 1 "^R36 OK:" "^R37-split FAIL" \
    "WARN menu: no images folder"

r=$(repo frames)
images "$r" $sv/readers/test/images/battle-bag 3
images "$r" $sv/readers/test/images/battle-bag-icons 9
images "$r" $sv/readers/test/images/orthworm 2
add "$r" $sv/readers/lib/battle_bag.ml $sv/readers/lib/battle_bag_icons.ml $sv/readers/lib/battle_bag.mli \
    $sv/readers/lib/titan_marker.ml $sv/readers/lib/battle_status_card.ml $sv/readers/lib/dialog_box.ml
mkdir -p "$r/$sv/readers/test"
echo '(* Titan_marker on frames (images/orthworm) *)' >"$r/$sv/readers/test/test_titan_marker.ml"
git -C "$r" add -A
git -C "$r" -c user.name=t -c user.email=t@t commit -q -m test
check "image counts, by folder name, test file, prefix and body" "$r" "$valid_body
R37-images: dialog_box battle-bag-icons
R38: test images" 0 \
    "^R36 OK:" \
    "^R37-frames WARN: 3 of 5 changed readers" \
    "WARN battle_bag: 3 images in .*/battle-bag/" \
    "ok battle_bag_icons: 9 images in .*/battle-bag-icons/" \
    "WARN titan_marker: 2 images in .*/orthworm/" \
    "WARN battle_status_card: no images folder" \
    "ok dialog_box: 9 images in .*/battle-bag-icons/"

r=$(repo enough)
images "$r" $sv/readers/test/images/wild-ball 8
add "$r" $sv/readers/lib/wild_ball_button.ml
check "a reader with 8 images is OK by prefix" "$r" "$valid_body" 0 "^R36 OK:" "^R37-frames OK: 1 readers" \
    "ok wild_ball_button: 8 images in .*/wild-ball/"

[ "$fails" -eq 0 ] || { echo "$fails case(s) failed"; exit 1; }
echo "all pr_shape cases pass"

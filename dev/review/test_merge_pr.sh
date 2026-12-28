#!/bin/sh
# Tests dev/review/merge_pr.sh and dev/review/ungated_merges.sh against a fake `gh` put first on
# PATH: it serves each PR's `gh pr view` JSON and file list from a scratch folder and writes
# every call that would change the PR (`pr ready`, the merge PUT) to a log, so each case checks
# what was sent to GitHub. Nothing here reaches the network.
#   sh dev/review/test_merge_pr.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
fake=$(mktemp -d)
trap 'rm -rf "$fake"' EXIT
export FAKE_GH="$fake"
cat >"$fake/gh" <<'GH'
#!/bin/sh
# view-N.json, files and threads (open review threads, default 0): what the reads print; log: the writes; refuse: the merge PUT fails.
case "$1 $2" in
"pr view") cat "$FAKE_GH/view-$3.json" ;;
"pr list") cat "$FAKE_GH/list" ;;
"pr ready") echo "ready $3" >>"$FAKE_GH/log" ;;
"api --paginate") cat "$FAKE_GH/files" ;;
"api graphql") cat "$FAKE_GH/threads" 2>/dev/null || echo 0 ;;
"api -H")
    url=$4
    path=${url#repos/*/contents/}
    ref=${path#*?ref=}
    path=${path%\?ref=*}
    cat "$FAKE_GH/blobs/$ref/$path"
    ;;
"api -X")
    echo "$*" >>"$FAKE_GH/log"
    [ ! -e "$FAKE_GH/refuse" ] || { echo "Head branch was modified" >&2; exit 1; }
    ;;
*) echo "fake gh: unexpected call: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$fake/gh"
PATH="$fake:$PATH"

tip=aaaaaaaa11111111aaaaaaaa11111111aaaaaaaa
old=bbbbbbbb22222222bbbbbbbb22222222bbbbbbbb
green='{"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"}'
running='{"__typename": "CheckRun", "status": "IN_PROGRESS", "conclusion": ""}'
review() { # sha, verdict, submittedAt: a qc-structural review as JSON
    python3 -I -c 'import json, sys
print(json.dumps({"body": sys.argv[1], "submittedAt": sys.argv[2]}))' \
        "Reviewed SHA: $1

## Structural QC — a PR

## Verdict

$2" "${3:-2026-12-06T01:00:00Z}"
}
pr() { # number, checks, reviews, other fields (JSON, each ending in a comma): writes the PR's view
    printf '{%s "number": %s, "title": "A change", "headRefOid": "%s", "statusCheckRollup": [%s], "reviews": [%s]}' \
        "${4:-}" "$1" "$tip" "$2" "$3" >"$fake/view-$1.json"
}
open='"state": "OPEN", "isDraft": false,'
draft='"state": "OPEN", "isDraft": true,'
files() { # path, status: the PR's one file
    printf '{"path": "%s", "status": "%s"}\n' "$1" "${2:-modified}" >"$fake/files"
}
merge() { # merge_pr.sh's arguments: its output, then "exit N", then the calls logged
    rm -f "$fake/log"
    status=0
    out=$(sh "$here/merge_pr.sh" "$@" 2>&1) || status=$?
    printf '%s\nexit %s\n' "$out" "$status"
    [ ! -e "$fake/log" ] || cat "$fake/log"
}

failures=0
has() { # name, wanted text, got
    case $3 in *"$2"*) echo "ok   $1" ;; *)
        echo "FAIL $1: wanted [$2] in [$3]"; failures=1 ;;
    esac
}
lacks() { # name, unwanted text, got
    case $3 in *"$2"*) echo "FAIL $1: [$2] in [$3]"; failures=1 ;; *) echo "ok   $1" ;; esac
}

files src/a.ml
pr 7 "$green" "$(review "$tip" APPROVED)" "$open"
got=$(merge 7 --message "The body.")
has "an APPROVED PR merges" "exit 0" "$got"
has "the merge is a squash" "merge_method=squash" "$got"
has "the merge names the head judged" "sha=$tip" "$got"
has "the title defaults to the PR's, numbered" "commit_title=A change (#7)" "$got"
has "the message is passed" "commit_message=The body." "$got"
lacks "a ready PR is not marked ready again" "ready 7" "$got"
has "a given title is passed" "commit_title=Mine" "$(merge 7 --title Mine --message m)"

got=$(merge 7 --message m --dry-run)
has "a dry run passes the gate" "would squash-merge as \"A change (#7)\"" "$got"
lacks "a dry run sends nothing" "api -X" "$got"

pr 7 "$green" "$(review "$tip" APPROVED)" "$draft"
got=$(merge 7 --message m)
has "a draft the gate passed is marked ready" "ready 7" "$got"
has "and then merged" "api -X PUT repos/dayfine/GamePilot/pulls/7/merge" "$got"
lacks "a dry run leaves a draft a draft" "ready 7" "$(merge 7 --message m --dry-run)"

refused() { # name, reason wanted: merge_pr.sh refuses the PR as written, and sends nothing
    got=$(merge 7 --message m)
    has "$1 is refused" "exit 1" "$got"
    has "$1 says why" "$2" "$got"
    lacks "$1 sends nothing" "ready 7" "$got"
    lacks "$1 is not merged" "api -X" "$got"
}
pr 7 "$green" "" "$draft"
refused "no verdict" "\"run qc-structural\" (CI pass, qc-structural none)"
pr 7 "$green" "$(review "$old" APPROVED)" "$draft"
refused "a verdict at an older commit" "qc-structural stale(bbbbbbbb)"
pr 7 "$green" "$(review "$tip" NEEDS_REWORK)" "$open"
refused "NEEDS_REWORK" "\"rework\""
pr 7 "$green, $running" "$(review "$tip" APPROVED)" "$open"
refused "CI still running" "\"wait for CI\""
pr 7 "$green" "$(review "$tip" APPROVED)" "$open \"mergeable\": \"CONFLICTING\","
refused "a conflict with main" "\"merge main\""
pr 7 "$green" "$(review "$old" NEEDS_REWORK), $(review "$old" NEEDS_REWORK), $(review "$tip" APPROVED)" "$open"
refused "a PR reworked twice" "\"user review (reworked twice)\""
pr 7 "$green" "$(review "$tip" APPROVED)" "$open"
echo 1 >"$fake/threads"
refused "an open review thread" "\"answer comments (1)\""
rm -f "$fake/threads"
pr 7 "$green" "$(review "$tip" APPROVED)" '"state": "MERGED", "isDraft": false,'
refused "a merged PR" "it is MERGED"
files docs/design/a.md
pr 7 "$green" "" "$open"
refused "a design doc" "\"user review (design doc: docs/design/a.md)\""

files docs/a.md
has "a docs-only PR merges with no verdict" "exit 0" "$(merge 7 --message m)"
files src/x/lib/a.ml added
pr 7 "$green" "$(review "$tip" APPROVED)" "$open"
has "an APPROVED structural PR merges" "merged at $tip (merge (structural: module added" \
    "$(merge 7 --message m)"

touch "$fake/refuse"
got=$(merge 7 --message m)
has "a merge GitHub refuses fails" "exit 1" "$got"
has "and says the head may have moved" "GitHub refused the merge at $tip" "$got"
rm -f "$fake/refuse"

got=$(merge 7)
has "no message is refused" "no --message" "$got"
lacks "no message reads nothing" "api" "$got"
has "no PR number is a usage error" "exit 2" "$(merge --message m)"

# ungated_merges.sh: 1 approved before its merge, 2 approved only after, 3 never, 4 docs.
merged='"mergedAt": "2026-12-06T03:00:00Z", "mergedBy": {"login": "someone"},'
files src/a.ml
pr 1 "$green" "$(review "$tip" APPROVED 2026-12-06T02:00:00Z)" "$merged"
pr 2 "$green" "$(review "$old" APPROVED 2026-12-06T02:00:00Z), $(review "$tip" APPROVED 2026-12-06T04:00:00Z)" "$merged"
pr 3 "$green" "" "$merged"
printf '1\n2\n3\n' >"$fake/list"
got=$(sh "$here/ungated_merges.sh")
lacks "a merge approved at its head is not listed" "1	2026" "$got"
has "a merge approved only afterwards is listed" "2	2026-12-06T03:00:00Z	someone	pass	stale(bbbbbbbb)	A change" "$got"
has "a merge with no verdict is listed" "3	2026-12-06T03:00:00Z	someone	pass	none" "$got"
files docs/a.md
printf '3\n' >"$fake/list"
lacks "a docs-only merge is not listed" "3	2026" "$(sh "$here/ungated_merges.sh")"

# Tier 0: waiver-shrink merges without a qc-structural verdict and is not listed by ungated_merges.sh.
printf '{"path": "dev/lint/ocaml_lint_exceptions.conf", "status": "modified", "additions": 0, "deletions": 3}\n' >"$fake/files"
pr 7 "$green" "" "$open"
has "a waiver-shrink PR merges with no verdict" "merged at $tip (merge (tier 0: waiver-shrink))" \
    "$(merge 7 --message m)"
pr 3 "$green" "" "$merged"
printf '3\n' >"$fake/list"
lacks "a waiver-shrink merge is not listed" "3	2026" "$(sh "$here/ungated_merges.sh")"

# Tier 0: comment-only .ml merges without a qc-structural verdict via annotate_comment_only.py.
cat >"$fake/comment_only_bin" <<'CHECKER'
#!/bin/sh
[ "$1" = "--comment-only" ] && [ -f "$2" ] && [ -f "$3" ] || exit 2
[ -e "$FAKE_GH/comment_only_ok" ]
CHECKER
chmod +x "$fake/comment_only_bin"
mkdir -p "$fake/blobs/$old/src" "$fake/blobs/$tip/src"
printf '(* old *)\nlet x = 1\n' >"$fake/blobs/$old/src/a.ml"
printf '(* new *)\nlet x = 1\n' >"$fake/blobs/$tip/src/a.ml"
printf '{"path": "src/a.ml", "status": "modified", "additions": 1, "deletions": 1}\n' >"$fake/files"
pr 7 "$green" "" "$open \"baseRefOid\": \"$old\","
touch "$fake/comment_only_ok"
has "a comment-only .ml PR merges with no verdict" "merged at $tip (merge (tier 0: comment-only))" \
    "$(GAMEPILOT_COMMENT_ONLY_BIN="$fake/comment_only_bin" merge 7 --message m)"
rm -f "$fake/comment_only_ok"
got=$(GAMEPILOT_COMMENT_ONLY_BIN="$fake/comment_only_bin" merge 7 --message m)
has "a non-comment-only .ml PR is refused without verdict" "exit 1" "$got"
has "a non-comment-only .ml PR asks for qc-structural" "\"run qc-structural\"" "$got"
got=$(GAMEPILOT_COMMENT_ONLY_BIN="$fake/missing_bin" merge 7 --message m)
has "missing comment-only checker falls back conservatively" "exit 1" "$got"
has "missing comment-only checker asks for qc-structural" "\"run qc-structural\"" "$got"

# A design doc in which only code names were renamed (annotate_doc_renames.py) is not held.
mkdir -p "$fake/blobs/$old/docs/design" "$fake/blobs/$tip/docs/design"
design() { # before, after: the PR's one design doc at its base and at its head
    printf '%b' "$1" >"$fake/blobs/$old/docs/design/a.md"
    printf '%b' "$2" >"$fake/blobs/$tip/docs/design/a.md"
    files docs/design/a.md
    pr 7 "$green" "$(review "$tip" APPROVED)" "$open \"baseRefOid\": \"$old\","
}
held() { # name: the design doc written by design() goes to the user
    refused "$1" "\"user review (design doc: docs/design/a.md)\""
}
design 'It ends on `Map_walk.Battle_over`\nand reads `src/a.ml`.\n' \
    'It ends on `Walk_interrupt.Battle_over` and\nreads `src/b/a.ml`.\n'
has "a design doc with renamed code names, wrapped anew, merges" "exit 0" "$(merge 7 --message m)"
design '[`Old.t`](../../src/old.mli)\n' '[`New.t`](../../src/new.mli)\n'
has "a design doc with a renamed code name and its link merges" "exit 0" "$(merge 7 --message m)"
design '[`Old.t`](a.md)\n' '[`New.t`](b.md)\n'
held "a design doc that links another page"
design '`Old.t`: [this module](../../src/a.ml).\n' '`New.t`: [this module](../../src/b.ml).\n'
held "a design doc whose words link another module"
design '`Old.t`: [`src/a.ml`](../../src/a.ml).\n' '`New.t`: [`src/a.ml`](../../src/b.ml).\n'
held "a design doc whose path links another file"
design 'It ends on `Old.t`.\n' 'It never ends on `New.t`.\n'
held "a design doc with other words"
design '`Rules` uses `Plan`.\n' '`Plan` uses `Rules`.\n'
held "a design doc with two names swapped"
design '`A.run` calls `B.run`; `A.run` ends.\n' '`C.run` calls `B.run`; `D.run` ends.\n'
held "a design doc with one name made two"
design '`A.run` calls `B.run`.\n' '`C.run` calls `C.run`.\n'
held "a design doc with two names made one"
design '`A.run` calls `B.run`; `A.run` ends.\n' '`C.run` calls `B.run`; `A.run` ends.\n'
held "a design doc that keeps the old name too"
design '`A.run` calls `B.run`; `C.run` ends.\n' '`A.run` calls `C.run`; `C.run` ends.\n'
held "a design doc given a name it already had"
design 'The limit is `20`, the way `flee`.\n' 'The limit is `30`, the way `fight`.\n'
held "a design doc with another value in backticks"
design '`A.run` is one step.\nDone.\n' '`B.run` is one step.\n\nDone.\n'
held "a design doc with its paragraphs changed"
design 'See `A_mod.x`.\n\n- Never:\n  - a\n- b\n' \
    'See `B_mod.x`.\n\n- Never:\n  - a\n  - b\n'
held "a design doc with a list item under another"
design 'See `A_mod.x`.\n\n- a\n- b\n' \
    'See `B_mod.x`.\n\n- a - b\n'
held "a design doc with two list items made one"
design 'See `A_mod.x`.\n\n# Limits\nNone.\n' \
    'See `B_mod.x`.\n\n# Limits None.\n'
held "a design doc with a line taken into the heading"
design 'See `A_mod.x`.\n\n| a |\n| b |\n' \
    'See `B_mod.x`.\n\n| a | | b |\n'
held "a design doc with two table rows made one"
design 'See `A_mod.x`.\n\n```\nif a:\n  b\nc\n```\n' \
    'See `B_mod.x`.\n\n```\nif a:\n  b\n  c\n```\n'
held "a design doc with a line moved in a code block"
design 'See `A_mod.x`.\n\nText.\n' \
    'See `B_mod.x`.\n\n    Text.\n'
held "a design doc with a paragraph made code"
design 'It needs `3/3` runs.\n' \
    'It needs `1/3` runs.\n'
held "a design doc with another count"
design 'Press `A` there.\n' \
    'Press `B` there.\n'
held "a design doc with another button"
design 'It is `True`.\n' \
    'It is `False`.\n'
held "a design doc with another truth value"
design 'It reads `src/a.ml`.\n' \
    'It reads `Foo`.\n'
held "a design doc with a path made a name"
design 'From `origin/main`.\n' \
    'From `gamepilot/base`.\n'
held "a design doc with another branch"
design '`Session` decides; `Replay.run` reads.\n' \
    '`Replay` decides; `Replay.run` reads.\n'
held "a design doc with a name whose module it already spoke of"
design '`Session` decides. Replay reads.\n' \
    '`Replay` decides. Replay reads.\n'
held "a design doc with a name it already spoke of in prose"
design '`Session` decides.\n```\nSession\n```\n' \
    '`Replay` decides.\n```\nSession\n```\n'
held "a design doc with the old name left in a diagram"
design 'See `A_mod.x`.\n\n1. a\n2. b\n' \
    'See `B_mod.x`.\n\n1. a 2. b\n'
held "a design doc with two numbered items made one"
design 'See `A_mod.x`.\n\nText.\n---\n' \
    'See `B_mod.x`.\n\nText. ---\n'
held "a design doc with a rule taken into the text"
design 'See `A_mod.x`.\n\nText.\n```\nx\n```\n' \
    'See `B_mod.x`.\n\nText. ```\nx\n```\n'
held "a design doc with a code block taken into the text"
design 'See `A_mod.x`.\n\n```\na\nb\n```\n' \
    'See `B_mod.x`.\n\n```\na b\n```\n'
held "a design doc with two lines of a code block made one"
design 'See `A_mod.x`.\n\n    a\n    b\n' \
    'See `B_mod.x`.\n\n    a b\n'
held "a design doc with two lines of indented code made one"
design 'It takes `1/0.5`.\n' \
    'It takes `1/0.8`.\n'
held "a design doc with another fraction"
design 'It prints ``A.run``.\n' \
    'It prints ``B.run``.\n'
held "a design doc with other text in double backticks"
design '`A.run`\n' '`A.run`\n'
held "a design doc with nothing renamed"
design 'A `Session` ends; MySession and Sessions do not.\n' \
    'A `Replay` ends; MySession and Sessions do not.\n'
has "a design doc that keeps longer words with the old name in them merges" "exit 0" "$(merge 7 --message m)"
design '`A.run`\n' '`B.run`\n'
rm -f "$fake/blobs/$old/docs/design/a.md"
held "a design doc that could not be read"
design '- It ends on `Old_mod.t` and\n  goes on.\n' '- It ends on `New_mod.t`\n  and goes on.\n'
has "a design doc with a renamed code name in a wrapped list item merges" "exit 0" "$(merge 7 --message m)"
design '`A.run`\n' '`B.run`\n'
pr 7 "$green" "" "$open \"baseRefOid\": \"$old\","
refused "a design doc with renamed code names and no verdict" "\"run qc-structural\""
files docs/design/a.md renamed
held "a design doc moved to another path"

# Tier 3: gate/policy and review:user are refused even when APPROVED.
files dev/review/gate_row.py
pr 7 "$green" "$(review "$tip" APPROVED)" "$open"
refused "a gate/policy PR" "\"user review (gate/policy: dev/review/gate_row.py)\""

files src/a.ml
pr 7 "$green" "$(review "$tip" APPROVED)" "$open \"labels\": [{\"name\": \"review:user\"}],"
refused "a review:user labeled PR" "\"user review (review:user label)\""

exit $failures

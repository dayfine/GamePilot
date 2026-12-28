#!/bin/sh
# Squash-merges one PR, only when the PR gate says so (AGENTS.md, "PR gate loop"). The one way an
# agent merges: never `gh pr merge` or the merge API by hand.
#   sh dev/review/merge_pr.sh N --message TEXT [--title TEXT] [--dry-run]
# It reads the PR once, computes its gate row (dev/review/gate_row.py, as pr_gate_status.sh does)
# and goes on only when the PR is open and its next step is `merge`, `merge (tier 0: ...)` or
# `merge (structural: ...)`: CI green and an APPROVED qc-structural verdict at exactly that head,
# or the Tier 0 (docs-only, comment-only, waiver-shrink) and prose-only rules. Anything else (`run qc-structural`, `wait for CI`, `user review (...)`, ...)
# is refused with the row's reason, exit 1. Then it marks a draft ready and merges with the head
# SHA it judged, so a push in between makes GitHub refuse the merge (409) rather than merge a
# commit nobody reviewed.
# --message is the squash commit's body (the PR's prose and the session trailer); --title
# defaults to "<PR title> (#N)". --dry-run stops before the PR is touched and prints what it
# would do. GAMEPILOT_REPO overrides the repository (default dayfine/GamePilot).
# The user's own merges on GitHub do not come through here, and nothing on GitHub blocks them;
# dev/review/ungated_merges.sh lists the merges that had no verdict.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=${GAMEPILOT_REPO:-dayfine/GamePilot}
usage() {
    echo "usage: sh dev/review/merge_pr.sh N --message TEXT [--title TEXT] [--dry-run]" >&2
    exit 2
}
pr=
title=
message=
dry=0
while [ $# -gt 0 ]; do
    case $1 in
    --title) [ $# -ge 2 ] || usage; title=$2; shift 2 ;;
    --message) [ $# -ge 2 ] || usage; message=$2; shift 2 ;;
    --dry-run) dry=1; shift ;;
    -*) usage ;;
    *) [ -z "$pr" ] || usage; pr=$1; shift ;;
    esac
done
case $pr in '' | *[!0-9]*) usage ;; esac
refuse() {
    echo "#$pr not merged: $1" >&2
    exit 1
}
[ -n "$message" ] || refuse "no --message: a squash merge carries an explicit commit message"

view=$(mktemp)
files=$(mktemp)
trap 'rm -f "$view" "$files"' EXIT
field() { # name: one top-level field of the PR as read
    python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$view" "$1"
}
# The PR first, then its files: the head judged is the one this read names, and the merge below
# names it too, so files of a later push cannot be merged under this head's verdict.
gh pr view "$pr" --repo "$repo" \
    --json number,title,state,isDraft,baseRefOid,headRefOid,reviews,statusCheckRollup,mergeable,labels >"$view"
gh api --paginate "repos/$repo/pulls/$pr/files?per_page=100" \
    --jq '.[] | {path: .filename, status: .status, additions: .additions, deletions: .deletions}' >"$files"
state=$(field state)
sha=$(field headRefOid)
[ "$state" = OPEN ] || refuse "it is $state"
base_sha=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1])).get("baseRefOid") or "")' "$view")
python3 -I "$here/annotate_comment_only.py" "$repo" "$base_sha" "$sha" "$files"
python3 -I "$here/annotate_doc_renames.py" "$repo" "$base_sha" "$sha" "$files"
python3 -I "$here/add_unresolved_threads.py" "$repo" "$pr" "$view"
row=$(python3 -I "$here/gate_row.py" "$files" <"$view")
ci=$(printf '%s\n' "$row" | cut -f 2)
struct=$(printf '%s\n' "$row" | cut -f 3)
next=$(printf '%s\n' "$row" | cut -f 4)
case $next in
merge | "merge (structural: "* | "merge (tier 0: "*) ;;
*) refuse "the gate's next step at $sha is \"$next\" (CI $ci, qc-structural $struct)" ;;
esac
[ -n "$title" ] || title="$(field title) (#$pr)"
if [ "$dry" -eq 1 ]; then
    echo "#$pr: the gate says \"$next\" at $sha (CI $ci, qc-structural $struct)"
    echo "dry run: would squash-merge as \"$title\""
    exit 0
fi
if [ "$(field isDraft)" = True ]; then
    gh pr ready "$pr" --repo "$repo" >/dev/null
fi
gh api -X PUT "repos/$repo/pulls/$pr/merge" -f merge_method=squash -f sha="$sha" \
    -f commit_title="$title" -f commit_message="$message" --jq .message ||
    refuse "GitHub refused the merge at $sha (a push since the gate was read? run the gate again)"
echo "#$pr: merged at $sha ($next)"

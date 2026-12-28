#!/bin/sh
# Lists the recently merged PRs that had no gate at their merge: no APPROVED qc-structural
# verdict for the merged head, posted before the merge (AGENTS.md, "PR gate loop"). A verdict
# posted after the merge does not count. Tier 0 PRs (docs-only, comment-only, waiver-shrink) need
# none and are never listed.
#   PR  MERGED  BY  CI  STRUCT  TITLE
# STRUCT is the verdict as it stood at the merge: none / stale(<sha>) / rework. CI is the head's
# checks as they stand now, for information.
#   sh dev/review/ungated_merges.sh [COUNT]    the last COUNT merged PRs (default 30)
# A listed PR is either the user's own merge on GitHub, which nothing blocks, or a merge that
# went round dev/review/merge_pr.sh: GitHub shows both under the user's account, so the list is
# for the user to read. Read-only. GAMEPILOT_REPO overrides the repository.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=${GAMEPILOT_REPO:-dayfine/GamePilot}
count=${1:-30}
files=$(mktemp)
view=$(mktemp)
trap 'rm -f "$files" "$view"' EXIT
field() { # python expression over the PR `p` as read
    python3 -I -c 'import json, sys; p = json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' \
        "$view" "$1"
}
printf 'PR\tMERGED\tBY\tCI\tSTRUCT\tTITLE\n'
for pr in $(gh pr list --repo "$repo" --state merged --limit "$count" --json number \
    --jq '.[].number'); do
    gh api --paginate "repos/$repo/pulls/$pr/files?per_page=100" \
        --jq '.[] | {path: .filename, status: .status, additions: .additions, deletions: .deletions}' >"$files"
    gh pr view "$pr" --repo "$repo" \
        --json number,title,baseRefOid,headRefOid,reviews,statusCheckRollup,mergedAt,mergedBy >"$view"
    base_sha=$(field 'p.get("baseRefOid") or ""')
    head_sha=$(field 'p.get("headRefOid") or ""')
    python3 -I "$here/annotate_comment_only.py" "$repo" "$base_sha" "$head_sha" "$files"
    python3 -I "$here/annotate_doc_renames.py" "$repo" "$base_sha" "$head_sha" "$files"
    row=$(python3 -I "$here/gate_row.py" "$files" <"$view")
    struct=$(printf '%s\n' "$row" | cut -f 3)
    case $struct in ok | skip) continue ;; esac
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$pr" "$(field 'p["mergedAt"]')" \
        "$(field '(p.get("mergedBy") or {}).get("login", "?")')" \
        "$(printf '%s\n' "$row" | cut -f 2)" "$struct" "$(printf '%s\n' "$row" | cut -f 6)"
done

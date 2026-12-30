#!/bin/sh
# Tests dev/review/gate_row.py on hand-written `gh pr view` JSON, one PR per case. Each case
# names the PR's tip, its files, its checks and its reviews; the fakes are plain JSON strings
# built by pr() below, and each expectation checks one column of the row.
#   sh dev/review/test_gate_row.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
tip=aaaaaaaa11111111aaaaaaaa11111111aaaaaaaa
old=bbbbbbbb22222222bbbbbbbb22222222bbbbbbbb
green='{"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"}'
red='{"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "FAILURE"}'
running='{"__typename": "CheckRun", "status": "IN_PROGRESS", "conclusion": ""}'
code='{"path": "src/a.ml"}'
doc='{"path": "docs/a.md"}'

review() { # sha, verdict: a qc-structural review body as JSON
    python3 -I -c 'import json, sys; print(json.dumps({"body": sys.argv[1]}))' \
        "Reviewed SHA: $1

## Structural QC — a PR

## Verdict

$2"
}
quoting() { # a review that only quotes an APPROVED verdict inside a fence
    python3 -I -c 'import json, sys; print(json.dumps({"body": sys.argv[1]}))' \
        "Reviewed SHA: $tip
\`\`\`
## Structural QC
## Verdict
APPROVED
\`\`\`"
}
pr() { # files, checks, reviews (JSON list bodies)
    printf '{"number": 7, "title": "t", "headRefOid": "%s", "files": [%s], "statusCheckRollup": [%s], "reviews": [%s]}' \
        "$tip" "$1" "$2" "$3"
}
column() { # n: the nth tab-separated field of the row read from stdin
    python3 -I "$here/gate_row.py" | cut -f "$1"
}

failures=0
check() { # name, expected, got
    if [ "$2" = "$3" ]; then echo "ok   $1"; else
        echo "FAIL $1: expected [$2] got [$3]"; failures=1; fi
}
check "green CI is pass" pass "$(pr "$code" "$green" "" | column 2)"
check "one red check is fail" fail "$(pr "$code" "$green, $red" "" | column 2)"
check "a running check is pending" pending "$(pr "$code" "$green, $running" "" | column 2)"
cancelled='{"__typename": "CheckRun", "name": "build", "status": "COMPLETED", "conclusion": "CANCELLED", "startedAt": "2026-11-26T01:00:00Z"}'
rerun='{"__typename": "CheckRun", "name": "build", "status": "COMPLETED", "conclusion": "SUCCESS", "startedAt": "2026-11-26T01:00:03Z"}'
rerun_red='{"__typename": "CheckRun", "name": "build", "status": "COMPLETED", "conclusion": "FAILURE", "startedAt": "2026-11-26T01:00:03Z"}'
old_red='{"__typename": "CheckRun", "name": "build", "status": "COMPLETED", "conclusion": "FAILURE", "startedAt": "2026-11-26T00:00:00Z"}'
check "a cancelled run a rerun passed is pass" pass "$(pr "$code" "$cancelled, $rerun" "" | column 2)"
check "a cancelled run a rerun failed is fail" fail "$(pr "$code" "$cancelled, $rerun_red" "" | column 2)"
check "a check only cancelled is fail" fail "$(pr "$code" "$cancelled" "" | column 2)"
check "a red run a later rerun passed is pass" pass "$(pr "$code" "$old_red, $rerun" "" | column 2)"
check "no checks is none" none "$(pr "$code" "" "" | column 2)"
check "no review is none" none "$(pr "$code" "$green" "" | column 3)"
check "APPROVED at the tip is ok" ok "$(pr "$code" "$green" "$(review "$tip" APPROVED)" | column 3)"
check "a short sha matches the tip" ok \
    "$(pr "$code" "$green" "$(review aaaaaaaa1 APPROVED)" | column 3)"
check "NEEDS_REWORK at the tip is rework" rework \
    "$(pr "$code" "$green" "$(review "$tip" NEEDS_REWORK)" | column 3)"
check "the latest verdict at the tip wins" ok \
    "$(pr "$code" "$green" "$(review "$tip" NEEDS_REWORK), $(review "$tip" APPROVED)" | column 3)"
check "a verdict at an older commit is stale" "stale(bbbbbbbb)" \
    "$(pr "$code" "$green" "$(review "$old" APPROVED)" | column 3)"
check "a fenced quote is not a verdict" none "$(pr "$code" "$green" "$(quoting)" | column 3)"
named() { # name, check JSON: the check with a name
    printf '%s' "$2" | sed "s/^{/{\"name\": \"$1\", /"
}
check "a prose PR needs only review-tools" pass \
    "$(pr "$doc" "$(named review-tools "$green"), $(named "build (macos-latest)" "$running")" "" | column 2)"
check "a prose PR with review-tools red fails" fail \
    "$(pr "$doc" "$(named review-tools "$red"), $(named build "$green")" "" | column 2)"
check "a guide page still waits for the builds" pending \
    "$(pr '{"path": "docs/guide/a.md"}' "$(named review-tools "$green"), $(named build "$running")" "" | column 2)"
check "an agent's rules wait for Harness Check" pending \
    "$(pr '{"path": ".agents/agents/qc-structural.md"}' "$(named review-tools "$green"), $(named check-harness "$running")" "" | column 2)"
check "an agent's rules do not wait for the builds" pass \
    "$(pr '{"path": ".agents/agents/qc-structural.md"}' "$(named review-tools "$green"), $(named check-harness "$green"), $(named build "$running")" "" | column 2)"
check "an agent's rules wait for all until Harness Check is there" pending \
    "$(pr '{"path": ".agents/agents/qc-structural.md"}' "$(named review-tools "$green"), $(named build "$running")" "" | column 2)"
check "a deleted page waits for the builds" pending \
    "$(pr '{"path": "docs/programs/a.md", "changeType": "DELETED"}' "$(named review-tools "$green"), $(named build "$running")" "" | column 2)"
check "a renamed page waits for the builds" pending \
    "$(pr '{"path": "docs/programs/b.md", "changeType": "RENAMED"}' "$(named review-tools "$green"), $(named build "$running")" "" | column 2)"
check "code with prose waits for the builds" pending \
    "$(pr "$doc, $code" "$(named review-tools "$green"), $(named build "$running")" "" | column 2)"
check "a docs-only PR skips" skip "$(pr "$doc" "$green" "" | column 3)"
check "red CI comes first" "fix CI" "$(pr "$code" "$red" "$(review "$tip" APPROVED)" | column 4)"
check "green CI and no verdict asks for one" "run qc-structural" \
    "$(pr "$code" "$green" "$(review "$old" APPROVED)" | column 4)"
check "ok on a plain change merges" merge \
    "$(pr "$code" "$green" "$(review "$tip" APPROVED)" | column 4)"
check "a guide-only PR merges" merge "$(pr "$doc" "$green" "" | column 4)"
check "a design doc goes to the user" "user review (design doc: docs/design/a.md)" \
    "$(pr '{"path": "docs/design/a.md"}' "$green" "" | column 4)"
renamed='{"path": "docs/design/a.md", "codeRenameOnly": true}'
check "code names renamed in a design doc do not hold the PR" merge \
    "$(pr "$renamed, $code" "$green" "$(review "$tip" APPROVED)" | column 4)"
check "a design doc with renamed code names alone needs a verdict" "run qc-structural" \
    "$(pr "$renamed" "$green" "" | column 4)"
check "beside another doc it needs a verdict too" "run qc-structural" \
    "$(pr "$renamed, $doc" "$green" "" | column 4)"
reworded='{"path": "docs/design/b.md", "codeRenameOnly": false}'
check "another design doc with other changes still does" "user review (design doc: docs/design/b.md)" \
    "$(pr "$renamed, $reworded" "$green" "$(review "$tip" APPROVED)" | column 4)"
check "a new lib module merges, marked structural" "merge (structural: module added: src/x/lib/a.ml)" \
    "$(pr '{"path": "src/x/lib/a.ml", "changeType": "ADDED"}' "$green" "$(review "$tip" APPROVED)" | column 4)"
check "a renamed dune file merges, marked structural" "merge (structural: module renamed: src/x/lib/dune)" \
    "$(pr '{"path": "src/x/lib/dune", "changeType": "RENAMED"}' "$green" "$(review "$tip" APPROVED)" | column 4)"
check "a shared .mli change merges, marked structural" "merge (structural: shared interface: src/pokemon/a/lib/b.mli)" \
    "$(pr '{"path": "src/pokemon/a/lib/b.mli", "changeType": "MODIFIED"}' "$green" "$(review "$tip" APPROVED)" | column 4)"
check "a game's own .mli change merges" merge \
    "$(pr '{"path": "src/games/pokemon/frlg/a/lib/b.mli", "changeType": "MODIFIED"}' "$green" "$(review "$tip" APPROVED)" | column 4)"
check "a decoder change merges, marked structural" "merge (structural: format: src/x/lib/plan_decode.ml)" \
    "$(pr '{"path": "src/x/lib/plan_decode.ml", "changeType": "MODIFIED"}' "$green" "$(review "$tip" APPROVED)" | column 4)"
check "a rename that also edits a design doc goes to the user for the doc" \
    "user review (design doc: docs/design/a.md)" \
    "$(pr '{"path": "docs/design/a.md"}, {"path": "src/x/lib/a.ml", "changeType": "RENAMED"}' "$green" "$(review "$tip" APPROVED)" | column 4)"
check "a conflict with main comes first" "merge main" \
    "$(pr "$code" "$red" "" | sed 's/^{/{"mergeable": "CONFLICTING", /' | column 4)"
check "two reworks go to the user" "user review (reworked twice)" \
    "$(pr "$code" "$green" "$(review "$old" NEEDS_REWORK), $(review "$old" NEEDS_REWORK), $(review "$tip" APPROVED)" | column 4)"
approved='{"name": "user:approved"}'
check "the user:approved label merges a reworked PR" "merge (structural: user approved)" \
    "$(pr "$code" "$green" "$(review "$old" NEEDS_REWORK), $(review "$old" NEEDS_REWORK), $(review "$tip" APPROVED)" |
        sed "s/^{/{\"labels\": [$approved], /" | column 4)"
tested='{"name": "console:tested"}'
check "a reworked PR with console evidence merges, marked structural" \
    "merge (structural: reworked twice, console tested)" \
    "$(pr "$code" "$green" "$(review "$old" NEEDS_REWORK), $(review "$old" NEEDS_REWORK), $(review "$tip" APPROVED)" |
        sed "s/^{/{\"labels\": [$tested], /" | column 4)"
check "console evidence does not lift a design doc's hold" "user review (design doc: docs/design/a.md)" \
    "$(pr '{"path": "docs/design/a.md"}, '"$code" "$green" "$(review "$old" NEEDS_REWORK), $(review "$old" NEEDS_REWORK), $(review "$tip" APPROVED)" |
        sed "s/^{/{\"labels\": [$tested], /" | column 4)"
check "console evidence still needs an APPROVED verdict at the tip" "run qc-structural" \
    "$(pr "$code" "$green" "$(review "$old" NEEDS_REWORK), $(review "$old" NEEDS_REWORK)" |
        sed "s/^{/{\"labels\": [$tested], /" | column 4)"
check "the label still needs an APPROVED verdict at the tip" "run qc-structural" \
    "$(pr '{"path": "docs/design/a.md"}, '"$code" "$green" "" | sed "s/^{/{\"labels\": [$approved], /" | column 4)"
threads() { # n: the PR with n unresolved review threads
    pr "$code" "$green" "$(review "$tip" APPROVED)" | sed "s/^{/{\"unresolvedThreads\": $1, /"
}
check "an open review thread holds the merge" "answer comments (1)" "$(threads 1 | column 4)"
check "an open review thread marks the PR draft" draft "$(threads 1 | column 5)"
check "threads that could not be read hold the merge" "answer comments (unread)" "$(threads -1 | column 4)"
check "no open thread merges" merge "$(threads 0 | column 4)"
check "red CI comes before the comments" "fix CI" \
    "$(pr "$code" "$red" "" | sed 's/^{/{"unresolvedThreads": 2, /' | column 4)"
check "an open thread holds a user review too" "answer comments (1)" \
    "$(pr '{"path": "docs/design/a.md"}, '"$code" "$green" "$(review "$tip" APPROVED)" |
        sed 's/^{/{"unresolvedThreads": 1, /' | column 4)"
rest=$(mktemp)
printf '%s\n' '{"path": "src/a.ml", "status": "modified"}' \
    '{"path": "src/x/lib/dune", "status": "removed"}' >"$rest"
check "the REST file list replaces the view's" "merge (structural: module deleted: src/x/lib/dune)" \
    "$(pr "$code" "$green" "$(review "$tip" APPROVED)" | python3 -I "$here/gate_row.py" "$rest" | cut -f 4)"
rm -f "$rest"
check "a PR the gate passed is ready" ready \
    "$(pr "$code" "$green" "$(review "$tip" APPROVED)" | column 5)"
check "a PR waiting on the user is ready" ready \
    "$(pr '{"path": "docs/design/a.md"}' "$green" "" | column 5)"
check "a PR waiting on CI is a draft" draft "$(pr "$code" "$running" "" | column 5)"
check "a stale verdict is a draft" draft \
    "$(pr "$code" "$green" "$(review "$old" APPROVED)" | column 5)"
check "a PR to rework is a draft" draft \
    "$(pr "$code" "$green" "$(review "$tip" NEEDS_REWORK)" | column 5)"
late() { # merged at 03:00, with an APPROVED verdict at the tip posted at the time given
    pr "$code" "$green" "$(review "$tip" APPROVED | sed "s/^{/{\"submittedAt\": \"$1\", /")" |
        sed 's/^{/{"mergedAt": "2026-12-06T03:00:00Z", /'
}
check "a verdict posted before the merge counts" ok "$(late 2026-12-06T02:59:00Z | column 3)"
check "a verdict posted after the merge does not" none "$(late 2026-12-06T04:00:00Z | column 3)"
check "the title is the last column" t "$(pr "$code" "$green" "" | column 6)"

# --- Tier 0: comment-only and waiver-shrink ---
comment_file='{"path": "src/a.ml", "changeType": "MODIFIED", "additions": 5, "deletions": 3, "commentOnly": true}'
check "comment-only .ml skips qc-structural" skip "$(pr "$comment_file" "$green" "" | column 3)"
check "comment-only .ml merges as tier 0" "merge (tier 0: comment-only)" \
    "$(pr "$comment_file" "$green" "" | column 4)"
check "comment-only .ml is ready" ready "$(pr "$comment_file" "$green" "" | column 5)"

make_files() { # count, extra json fields
    python3 -I -c 'import json, sys
n = int(sys.argv[1])
extra = json.loads(sys.argv[2])
items = []
for i in range(n):
    d = {"path": f"src/f{i}.ml", "changeType": "MODIFIED"}
    d.update(extra)
    items.append(json.dumps(d))
print(", ".join(items))' "$1" "$2"
}
c18=$(make_files 18 '{"additions": 10, "deletions": 5, "commentOnly": true}')
check "18 comment-only .ml files stay tier 0 (<=20 files, <=400 lines)" "merge (tier 0: comment-only)" \
    "$(pr "$c18" "$green" "" | column 4)"
c21=$(make_files 21 '{"additions": 2, "deletions": 2, "commentOnly": true}')
check "21 comment-only .ml files exceed tier 0 and require qc-structural" "run qc-structural" \
    "$(pr "$c21" "$green" "" | column 4)"
check "21 comment-only .ml files when approved are large diff" \
    "merge (structural: large diff: 21 files, 84 lines)" \
    "$(pr "$c21" "$green" "$(review "$tip" APPROVED)" | column 4)"
c_over_lines='{"path": "src/a.ml", "changeType": "MODIFIED", "additions": 201, "deletions": 200, "commentOnly": true}'
check "comment-only .ml over 400 lines requires qc-structural" "run qc-structural" \
    "$(pr "$c_over_lines" "$green" "" | column 4)"
check "commentOnly false requires qc-structural" "run qc-structural" \
    "$(pr '{"path": "src/a.ml", "changeType": "MODIFIED", "additions": 1, "deletions": 1, "commentOnly": false}' "$green" "" | column 4)"
check "commentOnly on .mli is not tier 0" "run qc-structural" \
    "$(pr '{"path": "src/a.mli", "changeType": "MODIFIED", "additions": 1, "deletions": 1, "commentOnly": true}' "$green" "" | column 4)"

waiver_shrink='{"path": "dev/lint/ocaml_lint_exceptions.conf", "changeType": "MODIFIED", "additions": 0, "deletions": 4}'
check "waiver-shrink skips qc-structural" skip "$(pr "$waiver_shrink" "$green" "" | column 3)"
check "waiver-shrink merges as tier 0" "merge (tier 0: waiver-shrink)" \
    "$(pr "$waiver_shrink" "$green" "" | column 4)"
check "waiver-shrink is ready" ready "$(pr "$waiver_shrink" "$green" "" | column 5)"
check "waiver file with additions requires qc-structural" "run qc-structural" \
    "$(pr '{"path": "dev/lint/ocaml_lint_exceptions.conf", "changeType": "MODIFIED", "additions": 1, "deletions": 4}' "$green" "" | column 4)"
check "waiver-shrink plus code requires qc-structural" "run qc-structural" \
    "$(pr "$waiver_shrink, $code" "$green" "" | column 4)"

rest2=$(mktemp)
printf '%s\n' '{"path": "src/a.ml", "status": "modified", "additions": 3, "deletions": 2, "commentOnly": true}' >"$rest2"
check "REST file list preserves commentOnly/additions/deletions" "merge (tier 0: comment-only)" \
    "$(pr "$code" "$green" "" | python3 -I "$here/gate_row.py" "$rest2" | cut -f 4)"
rm -f "$rest2"

# --- Tier 1 vs Tier 2: src/engine/ shared .mli and large diff ---
check "src/engine/ .mli is a shared interface (tier 2)" \
    "merge (structural: shared interface: src/engine/run/lib/a.mli)" \
    "$(pr '{"path": "src/engine/run/lib/a.mli", "changeType": "MODIFIED"}' "$green" "$(review "$tip" APPROVED)" | column 4)"
f15=$(make_files 15 '{"additions": 10, "deletions": 10}')
check "15 files / 300 lines stays tier 1" merge \
    "$(pr "$f15" "$green" "$(review "$tip" APPROVED)" | column 4)"
f16=$(make_files 16 '{"additions": 5, "deletions": 5}')
check "16 files escalates to large diff (tier 2)" \
    "merge (structural: large diff: 16 files, 160 lines)" \
    "$(pr "$f16" "$green" "$(review "$tip" APPROVED)" | column 4)"
check "401 changed lines escalates to large diff (tier 2)" \
    "merge (structural: large diff: 1 files, 401 lines)" \
    "$(pr '{"path": "src/a.ml", "additions": 201, "deletions": 200}' "$green" "$(review "$tip" APPROVED)" | column 4)"

# --- Tier 3: gate/policy and review:user ---
check "AGENTS.md goes to user review (gate/policy)" "user review (gate/policy: AGENTS.md)" \
    "$(pr '{"path": "AGENTS.md"}' "$green" "" | column 4)"
check "autosubmission-policy.md goes to user review (gate/policy)" \
    "user review (gate/policy: .agents/rules/autosubmission-policy.md)" \
    "$(pr '{"path": ".agents/rules/autosubmission-policy.md"}' "$green" "" | column 4)"
check "dev/review/ goes to user review (gate/policy)" \
    "user review (gate/policy: dev/review/gate_row.py)" \
    "$(pr '{"path": "dev/review/gate_row.py"}' "$green" "$(review "$tip" APPROVED)" | column 4)"
check ".github/workflows/ goes to user review (gate/policy)" \
    "user review (gate/policy: .github/workflows/review-tools.yml)" \
    "$(pr '{"path": ".github/workflows/review-tools.yml"}' "$green" "$(review "$tip" APPROVED)" | column 4)"
check ".agents/checks/ goes to user review (gate/policy)" \
    "user review (gate/policy: .agents/checks/agent-harness-check.sh)" \
    "$(pr '{"path": ".agents/checks/agent-harness-check.sh"}' "$green" "$(review "$tip" APPROVED)" | column 4)"
check "user:approved overrides gate/policy" "merge (structural: user approved)" \
    "$(pr '{"path": "dev/review/gate_row.py"}' "$green" "$(review "$tip" APPROVED)" |
        sed "s/^{/{\"labels\": [$approved], /" | column 4)"

review_user='{"name": "review:user"}'
check "review:user label forces user review on plain code" "user review (review:user label)" \
    "$(pr "$code" "$green" "$(review "$tip" APPROVED)" |
        sed "s/^{/{\"labels\": [$review_user], /" | column 4)"
check "review:user label forces user review on tier 0" "user review (review:user label)" \
    "$(pr "$comment_file" "$green" "" |
        sed "s/^{/{\"labels\": [$review_user], /" | column 4)"
check "user:approved overrides review:user label" "merge (structural: user approved)" \
    "$(pr "$code" "$green" "$(review "$tip" APPROVED)" |
        sed "s/^{/{\"labels\": [$review_user, $approved], /" | column 4)"
comment_checker='{"path": "dev/lint/lib/comment_only.ml", "changeType": "MODIFIED"}'
check "editing comment_only.ml requires user review (gate/policy)" \
    "user review (gate/policy: dev/lint/lib/comment_only.ml)" \
    "$(pr "$comment_checker" "$green" "$(review "$tip" APPROVED)" | column 4)"

exit $failures

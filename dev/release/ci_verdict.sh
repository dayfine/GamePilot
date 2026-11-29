#!/bin/sh
# Print the CI verdict on one commit: green, pending, failed or none.
#   sh dev/release/ci_verdict.sh <sha>
#
# A commit is green when every CI workflow that ran on it (the newest run of each of
# ocaml.yml, daemon.yml and review-tools.yml; their path filters mean not all three run
# on every commit) completed with success. pending: a run is queued or in progress.
# failed: a run completed otherwise (failure, cancelled, ...). none: no CI run found.
# The runs are listed on stderr.
#
# Environment:
#   GITHUB_REPOSITORY  owner/repo slug (e.g. "dayfine/GamePilot").
#   GH_TOKEN           GitHub token with actions:read permission (read by gh).
set -eu

: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must be set}"
SHA=${1:?usage: ci_verdict.sh <sha>}

RUNS_JSON=$(gh api "repos/${GITHUB_REPOSITORY}/actions/runs?head_sha=${SHA}&per_page=100")
CI_WORKFLOWS='[".github/workflows/ocaml.yml", ".github/workflows/daemon.yml", ".github/workflows/review-tools.yml"]'

MATCHED=$(printf '%s\n' "$RUNS_JSON" | jq --argjson wfs "$CI_WORKFLOWS" '
  [.workflow_runs[] | select(.path as $p | $wfs | index($p))]
  | group_by(.path)
  | map(max_by(.id))
')

echo "CI runs for ${SHA}:" >&2
printf '%s\n' "$MATCHED" | jq -r '.[] | "  \(.path): status=\(.status) conclusion=\(.conclusion)"' >&2

printf '%s\n' "$MATCHED" | jq -r '
  if length == 0 then "none"
  elif any(.[]; .status != "completed") then "pending"
  elif all(.[]; .conclusion == "success") then "green"
  else "failed" end
'

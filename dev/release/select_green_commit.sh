#!/bin/sh
# Print the first commit read from stdin (one SHA per line, newest first) whose CI is
# green (dev/release/ci_verdict.sh), skipping those pending, failed, cancelled or with no
# run. Exits 1 when none is green. The nightly feeds it main's newest commits:
#   git rev-list --first-parent --max-count=30 HEAD | sh dev/release/select_green_commit.sh
#
# Main merges often, and a newer push cancels main's queued CI run, so at 04:00 the tip
# is often pending or cancelled; the nightly then publishes the newest green commit.
#
# Environment: GITHUB_REPOSITORY and GH_TOKEN, as ci_verdict.sh.
set -eu

: "${GH_TOKEN:?GH_TOKEN must be set}"
here=$(cd "$(dirname "$0")" && pwd)

while IFS= read -r sha; do
  [ -n "$sha" ] || continue
  verdict=$(sh "$here/ci_verdict.sh" "$sha")
  echo "${sha}: ${verdict}" >&2
  if [ "$verdict" = "green" ]; then
    printf '%s\n' "$sha"
    exit 0
  fi
done

echo "::error::No commit with green CI among the candidates; refusing to release." >&2
exit 1

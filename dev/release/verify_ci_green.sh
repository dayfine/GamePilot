#!/bin/sh
# Verify that all CI workflow runs on one commit have completed and succeeded
# (dev/release/ci_verdict.sh says green).
#
# Environment:
#   GITHUB_REPOSITORY  owner/repo slug (e.g. "dayfine/GamePilot").
#   TARGET_SHA         Full commit SHA to check (default: GITHUB_SHA).
#   GITHUB_SHA         Used when TARGET_SHA is unset.
#   GH_TOKEN           GitHub token with actions:read permission.
set -eu

: "${GH_TOKEN:?GH_TOKEN must be set}"
SHA=${TARGET_SHA:-${GITHUB_SHA:-}}
: "${SHA:?TARGET_SHA or GITHUB_SHA must be set}"

here=$(cd "$(dirname "$0")" && pwd)
VERDICT=$(sh "$here/ci_verdict.sh" "$SHA")
case "$VERDICT" in
  green) ;;
  none)
    echo "::error::No completed CI workflow runs found for ${SHA}; refusing to release." >&2
    exit 1
    ;;
  *)
    echo "::error::One or more CI workflows are not green on ${SHA} (${VERDICT}); refusing to release." >&2
    exit 1
    ;;
esac

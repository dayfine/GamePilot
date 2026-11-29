#!/bin/sh
# Tests how a release picks its commit, with a fake gh serving canned workflow runs:
# ci_verdict.sh's verdicts, select_green_commit.sh walking past pending, cancelled and
# failed commits, verify_ci_green.sh, and plan_release.sh's skip when the picked commit
# is no newer than the last nightly-* tag.
#   sh dev/release/test_release_target.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/runs"

# gh api repos/<repo>/actions/runs?head_sha=<sha>&... -> runs/<sha>.json, else no runs.
cat >"$tmp/bin/gh" <<'GH'
#!/bin/sh
sha=$(printf '%s\n' "$2" | sed -n 's/.*head_sha=\([^&]*\).*/\1/p')
if [ -f "$FAKE_RUNS/$sha.json" ]; then cat "$FAKE_RUNS/$sha.json"; else echo '{"workflow_runs":[]}'; fi
GH
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH" FAKE_RUNS="$tmp/runs" GITHUB_REPOSITORY=owner/repo GH_TOKEN=fake

run() { printf '{"id":%s,"path":".github/workflows/%s","status":"%s","conclusion":%s}' "$1" "$2" "$3" "$4"; }
runs() { name=$1; shift; printf '{"workflow_runs":[%s]}\n' "$(IFS=,; echo "$*")" >"$tmp/runs/$name.json"; }

runs pending "$(run 1 ocaml.yml in_progress null)" "$(run 2 review-tools.yml completed '"success"')"
runs cancelled "$(run 3 ocaml.yml completed '"cancelled"')"
runs failed "$(run 4 ocaml.yml completed '"success"')" "$(run 5 daemon.yml completed '"failure"')"
runs green "$(run 6 ocaml.yml completed '"success"')" "$(run 7 daemon.yml completed '"success"')"
# A re-run (newer id) supersedes the cancelled run; release.yml is not CI.
runs rerun "$(run 8 ocaml.yml completed '"cancelled"')" "$(run 9 ocaml.yml completed '"success"')" \
  "$(run 10 release.yml completed '"failure"')"
runs release_only "$(run 11 release.yml completed '"success"')"

failures=0
check() {
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected [$2] got [$3]"; failures=1; fi
}

for case in pending:pending cancelled:failed failed:failed green:green rerun:green \
            release_only:none no_runs:none; do
  sha=${case%%:*}
  check "verdict $sha" "${case#*:}" "$(sh "$here/ci_verdict.sh" "$sha" 2>/dev/null)"
done

got=$(printf 'pending\ncancelled\nno_runs\nfailed\ngreen\nrerun\n' \
  | sh "$here/select_green_commit.sh" 2>/dev/null)
check "select walks back to the newest green" green "$got"
got=$(printf 'rerun\ngreen\n' | sh "$here/select_green_commit.sh" 2>/dev/null)
check "select takes a green tip" rerun "$got"
if printf 'pending\ncancelled\n' | sh "$here/select_green_commit.sh" >/dev/null 2>&1; then
  check "select fails with no green commit" "exit 1" "exit 0"
else check "select fails with no green commit" "exit 1" "exit 1"; fi

if TARGET_SHA=green sh "$here/verify_ci_green.sh" >/dev/null 2>&1; then v=0; else v=1; fi
check "verify accepts green" 0 "$v"
if TARGET_SHA=pending sh "$here/verify_ci_green.sh" >/dev/null 2>&1; then v=0; else v=1; fi
check "verify refuses pending" 1 "$v"

# plan_release.sh on a three-commit history: a <- b <- c, nightly tag on b.
repo="$tmp/repo"
git init -q "$repo"
commit() {
  git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "$1"
  git -C "$repo" rev-parse HEAD
}
sha_a=$(commit a)
sha_b=$(commit b)
sha_c=$(commit c)
git -C "$repo" tag nightly-2000-01-01 "$sha_b"
plan() {
  : >"$tmp/out"
  (cd "$repo" && GITHUB_EVENT_NAME=$1 GITHUB_OUTPUT="$tmp/out" TARGET_SHA=$2 \
    sh "$here/plan_release.sh" >/dev/null)
  printf '%s %s %s' "$(sed -n 's/^sha=//p' "$tmp/out")" \
    "$(sed -n 's/^should_build=//p' "$tmp/out")" "$(sed -n 's/^should_publish=//p' "$tmp/out")"
}
check "plan: green commit newer than the last nightly" "$sha_c true true" "$(plan schedule "$sha_c")"
check "plan: green commit is the last nightly" "$sha_b false false" "$(plan schedule "$sha_b")"
check "plan: green commit older than the last nightly" "$sha_a false false" "$(plan schedule "$sha_a")"
check "plan: dry run builds HEAD" "$sha_c true false" "$(plan workflow_dispatch "")"
exit $failures

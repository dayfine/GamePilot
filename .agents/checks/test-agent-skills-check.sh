#!/bin/sh
# harness: project
# Unit tests for .agents/checks/agent-skills-check.sh.
#   sh .agents/checks/test-agent-skills-check.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
CHECK="$here/agent-skills-check.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

failures=0

make_skill() { # root, skill_name, content
  mkdir -p "$1/.agents/skills/$2"
  printf '%s' "$3" >"$1/.agents/skills/$2/SKILL.md"
}

expect_pass() { # label, root
  label="$1"
  root="$2"
  if out=$(sh "$CHECK" "$root" 2>&1); then
    echo "ok   $label"
  else
    echo "FAIL $label: expected pass, got failure: $out" >&2
    failures=1
  fi
}

expect_fail() { # label, root, expected_substring
  label="$1"
  root="$2"
  needle="$3"
  if out=$(sh "$CHECK" "$root" 2>&1); then
    echo "FAIL $label: expected failure, got pass: $out" >&2
    failures=1
    return
  fi
  if printf '%s\n' "$out" | grep -qF -- "$needle"; then
    echo "ok   $label"
  else
    echo "FAIL $label: expected '$needle' in output, got: $out" >&2
    failures=1
  fi
}

# 1. Missing .agents/skills directory passes
mkdir -p "$tmp/no-dir"
expect_pass "missing skills dir" "$tmp/no-dir"

# 2. Empty .agents/skills directory passes
mkdir -p "$tmp/empty-dir/.agents/skills"
expect_pass "empty skills dir" "$tmp/empty-dir"

# 3. Valid skill passes
make_skill "$tmp/valid" "demo" "---
name: demo
description: A short demo skill.
---

# Demo
"
expect_pass "valid skill" "$tmp/valid"

# 4. Exactly 120 lines passes
mkdir -p "$tmp/at-120/.agents/skills/limit"
{
  printf '%s\n' "---" "name: limit" "description: Exactly 120 lines." "---"
  i=5
  while [ "$i" -le 120 ]; do
    printf 'line %d\n' "$i"
    i=$((i + 1))
  done
} >"$tmp/at-120/.agents/skills/limit/SKILL.md"
expect_pass "120 lines passes" "$tmp/at-120"

# 5. 121 lines fails
mkdir -p "$tmp/over-120/.agents/skills/too-long"
{
  printf '%s\n' "---" "name: too-long" "description: Over 120 lines." "---"
  i=5
  while [ "$i" -le 121 ]; do
    printf 'line %d\n' "$i"
    i=$((i + 1))
  done
} >"$tmp/over-120/.agents/skills/too-long/SKILL.md"
expect_fail "121 lines fails" "$tmp/over-120" "121 lines (max 120)"

# 6. Missing opening frontmatter fails
make_skill "$tmp/no-open" "bad" "# No frontmatter
name: bad
description: not in frontmatter
"
expect_fail "missing opening frontmatter" "$tmp/no-open" "missing opening YAML frontmatter"

# 7. Unclosed frontmatter fails
make_skill "$tmp/no-close" "bad" "---
name: bad
description: never closed
"
expect_fail "unclosed frontmatter" "$tmp/no-close" "unclosed YAML frontmatter"

# 8. Missing name fails
make_skill "$tmp/no-name" "bad" "---
description: missing name
---
"
expect_fail "missing name" "$tmp/no-name" "frontmatter missing name:"

# 9. Missing description fails
make_skill "$tmp/no-desc" "bad" "---
name: bad
---
"
expect_fail "missing description" "$tmp/no-desc" "frontmatter missing description:"

# 10. Fields only in body (not frontmatter) fail
make_skill "$tmp/in-body" "bad" "---
other: value
---
name: bad
description: in body
"
expect_fail "fields only in body" "$tmp/in-body" "frontmatter missing name: and description:"

# 11. Empty name value fails
make_skill "$tmp/empty-name" "bad" "---
name:   
description: blank name
---
"
expect_fail "empty name value" "$tmp/empty-name" "frontmatter missing name:"

exit "$failures"

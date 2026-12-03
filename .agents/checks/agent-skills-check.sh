#!/bin/sh
# harness: project
# Validate every .agents/skills/*/SKILL.md file.
#
# Checks that each skill file:
#   1. Starts with YAML frontmatter delimited by `---` lines.
#   2. Declares non-empty `name:` and `description:` fields in frontmatter.
#   3. Stays within 120 lines.
#
# usage: sh .agents/checks/agent-skills-check.sh [ROOT]
#   ROOT defaults to the current directory.
# Exit: 0 ok, 1 one or more skill files failed validation.
set -eu

ROOT=${1:-$PWD}
SKILLS_DIR="$ROOT/.agents/skills"
MAX_LINES=120

if [ ! -d "$SKILLS_DIR" ]; then
  echo "OK: agent-skills-check — no $SKILLS_DIR directory; nothing to check."
  exit 0
fi

FAILED=0
CHECKED=0

check_skill() {
  file="$1"
  rel="${file#"$ROOT"/}"

  lines=$(awk 'END { print NR }' "$file")
  if [ "$lines" -gt "$MAX_LINES" ]; then
    echo "FAIL: $rel: $lines lines (max $MAX_LINES)" >&2
    FAILED=$((FAILED + 1))
  fi

  fm_status=$(awk '
    NR == 1 {
      sub(/\r$/, "")
      if ($0 == "---") { opened = 1; in_fm = 1 }
      next
    }
    in_fm {
      sub(/\r$/, "")
      if ($0 == "---") { closed = 1; in_fm = 0; next }
      if ($0 ~ /^name:[[:space:]]*[^[:space:]]/) has_name = 1
      if ($0 ~ /^description:[[:space:]]*[^[:space:]]/) has_desc = 1
    }
    END {
      if (!opened) { print "no-open" }
      else if (!closed) { print "no-close" }
      else if (!has_name && !has_desc) { print "missing-both" }
      else if (!has_name) { print "missing-name" }
      else if (!has_desc) { print "missing-description" }
      else { print "ok" }
    }
  ' "$file")

  case "$fm_status" in
    ok) ;;
    no-open)
      echo "FAIL: $rel: missing opening YAML frontmatter (--- on line 1)" >&2
      FAILED=$((FAILED + 1))
      ;;
    no-close)
      echo "FAIL: $rel: unclosed YAML frontmatter (missing closing ---)" >&2
      FAILED=$((FAILED + 1))
      ;;
    missing-both)
      echo "FAIL: $rel: frontmatter missing name: and description:" >&2
      FAILED=$((FAILED + 1))
      ;;
    missing-name)
      echo "FAIL: $rel: frontmatter missing name:" >&2
      FAILED=$((FAILED + 1))
      ;;
    missing-description)
      echo "FAIL: $rel: frontmatter missing description:" >&2
      FAILED=$((FAILED + 1))
      ;;
  esac

  CHECKED=$((CHECKED + 1))
}

for f in "$SKILLS_DIR"/*/SKILL.md; do
  [ -f "$f" ] || continue
  check_skill "$f"
done

[ "$FAILED" -eq 0 ] || exit 1
echo "OK: agent-skills-check — $CHECKED skill file(s) valid."

#!/bin/sh
# Prints "PATH LINE" for each line of an .ml or .mli file that the working tree adds or changes
# against the merge base of BASE and HEAD (BASE itself when there is none, as in a shallow CI
# checkout of a PR's merge commit). A deletion marks the lines either side of it. The comment_length
# lint reads this list to check only the comments a change touches.
#   sh dev/lint/changed_lines.sh BASE
set -eu
base=$1
from=$(git merge-base "$base" HEAD 2>/dev/null || git rev-parse "$base")
git diff -U0 -M --no-color --no-ext-diff "$from" -- '*.ml' '*.mli' | awk '
/^\+\+\+ / { path = substr($2, 3); if ($2 == "/dev/null") path = ""; next }
/^@@ / {
    if (path == "") next
    split($3, a, ",")
    start = substr(a[1], 2) + 0
    count = (2 in a) ? a[2] + 0 : 1
    if (count == 0) { print path, start; print path, start + 1 }
    for (i = 0; i < count; i++) print path, start + i
}'

#!/bin/sh
# Checks a PR's shape against review rules R36.3, R37 and R38 (.agents/rules/review-rules.md), off
# the files it changes (the merge base of BASE and HEAD against HEAD, as a PR's diff) and its body:
#   R36         when BODY_FILE is given, the body opens with a plain-text summary sentence before
#               the first heading, followed by ## Why, ## How and ## Tested in that exact order,
#               each with at least one non-empty body line before the next heading or EOF.
#   R38         20 or more files fail, unless the body has a line "R38: <reason>".
#   R37-split   a reader (src/games/[pokemon/]<game>/readers/lib/) changed beside behaviour
#               (actions/, programs/, checkpoints/, series/ or a *.plan.json) fails, unless the
#               body has a line "R37: <reason>".
#   R37-frames  each reader .ml the PR adds or changes: the images in its test folder
#               readers/test/images/<folder>/ at HEAD; under 8 is a warning, never a failure.
#               The folder is the module's name with - for _ (or as is), else the images/<x>
#               its test_<module>.ml names, else one the body names on a line
#               "R37-images: <module> <folder>", else the longest folder whose name begins the
#               module's (wild-ball for wild_ball_button).
# One line per rule, OK / FAIL / WARN with the numbers (frame details indented under it). Exits 1
# on any FAIL.
#   sh dev/review/pr_shape.sh BASE HEAD [BODY_FILE]
set -eu
[ $# -ge 2 ] || { echo "usage: sh dev/review/pr_shape.sh BASE HEAD [BODY_FILE]" >&2; exit 2; }
base=$1
head=$2
body_file=${3:-}
max_files=20
min_images=8

body=""
[ -z "$body_file" ] || body=$(tr -d '\r' <"$body_file")
reason() { # tag: the text after "<tag>:" on the body's first such line, empty if none
    printf '%s\n' "$body" | sed -n "s/^[[:space:]]*$1:[[:space:]]*\([^[:space:]].*\)\$/\1/p" | head -n 1
}

files=$(git diff --name-only "$base...$head")
count=$(printf '%s' "$files" | grep -c . || true)
status=0

check_r36() { # prints the failure reasons for $body against R36.3, empty if OK
    printf '%s\n' "$body" | awk '
        BEGIN {
            in_fence = 0
            first_seen = 0
            first_ok = 0
            why_line = 0; how_line = 0; tested_line = 0
            why_body = 0; how_body = 0; tested_body = 0
            cur = ""
        }
        {
            line = $0
            trimmed = line
            sub(/^[ \t]+/, "", trimmed)
            sub(/[ \t]+$/, "", trimmed)
            if (trimmed == "") next

            if (!first_seen) {
                first_seen = 1
                if (trimmed !~ /^(#|-|\*|```|~~~)/) first_ok = 1
            }

            if (trimmed ~ /^(```|~~~)/) {
                in_fence = !in_fence
                if (cur == "why") why_body = 1
                else if (cur == "how") how_body = 1
                else if (cur == "tested") tested_body = 1
                next
            }
            if (in_fence) {
                if (cur == "why") why_body = 1
                else if (cur == "how") how_body = 1
                else if (cur == "tested") tested_body = 1
                next
            }

            if (line ~ /^##[ \t]/) {
                if (trimmed == "## Why" && why_line == 0) {
                    why_line = NR
                    cur = "why"
                } else if (trimmed == "## How" && how_line == 0) {
                    how_line = NR
                    cur = "how"
                } else if (trimmed == "## Tested" && tested_line == 0) {
                    tested_line = NR
                    cur = "tested"
                } else {
                    cur = ""
                }
                next
            }

            if (cur == "why") why_body = 1
            else if (cur == "how") how_body = 1
            else if (cur == "tested") tested_body = 1
        }
        END {
            errs = ""
            if (!first_seen || !first_ok)
                errs = errs (errs ? "; " : "") "must open with a plain-text summary sentence before the first heading"
            if (why_line == 0)
                errs = errs (errs ? "; " : "") "missing ## Why"
            if (how_line == 0)
                errs = errs (errs ? "; " : "") "missing ## How"
            if (tested_line == 0)
                errs = errs (errs ? "; " : "") "missing ## Tested"
            if ((why_line > 0 && how_line > 0 && why_line > how_line) ||
                (how_line > 0 && tested_line > 0 && how_line > tested_line) ||
                (why_line > 0 && tested_line > 0 && why_line > tested_line))
                errs = errs (errs ? "; " : "") "headings must appear in order: ## Why, ## How, ## Tested"
            if (why_line > 0 && !why_body)
                errs = errs (errs ? "; " : "") "## Why has no body"
            if (how_line > 0 && !how_body)
                errs = errs (errs ? "; " : "") "## How has no body"
            if (tested_line > 0 && !tested_body)
                errs = errs (errs ? "; " : "") "## Tested has no body"
            if (errs != "") print errs
        }
    '
}

if [ -z "$body_file" ]; then
    echo "R36 OK: skipped (no body file)"
else
    r36_err=$(check_r36)
    if [ -z "$r36_err" ]; then
        echo "R36 OK: opening sentence, ## Why, ## How, ## Tested"
    else
        echo "R36 FAIL: $r36_err"
        status=1
    fi
fi

r38=$(reason R38)
if [ "$count" -lt "$max_files" ]; then
    echo "R38 OK: $count files (limit $max_files)"
elif [ -n "$r38" ]; then
    echo "R38 OK: $count files, over the limit of $max_files with a reason: $r38"
else
    echo "R38 FAIL: $count files (limit $max_files); split the PR, or give a line \"R38: <reason>\" in the body"
    status=1
fi

reader_re='^src/games/([^/]+|pokemon/[^/]+)/readers/lib/'
behaviour_re='(^|/)(actions|programs|checkpoints|series)/|\.plan\.json$'
readers=$(printf '%s\n' "$files" | grep -E "$reader_re" || true)
behaviour=$(printf '%s\n' "$files" | grep -E "$behaviour_re" || true)
n_readers=$(printf '%s' "$readers" | grep -c . || true)
n_behaviour=$(printf '%s' "$behaviour" | grep -c . || true)
r37=$(reason R37)
if [ "$n_readers" -eq 0 ] || [ "$n_behaviour" -eq 0 ]; then
    echo "R37-split OK: $n_readers reader files, $n_behaviour behaviour files"
elif [ -n "$r37" ]; then
    echo "R37-split OK: $n_readers reader files beside $n_behaviour behaviour files, with a reason: $r37"
else
    echo "R37-split FAIL: $n_readers reader files beside $n_behaviour behaviour files" \
        "(e.g. $(printf '%s\n' "$readers" | head -n 1) and $(printf '%s\n' "$behaviour" | head -n 1));" \
        "put the reader in its own PR, or give a line \"R37: <reason>\" in the body"
    status=1
fi

folders() { # images dir: its subfolders at HEAD, one per line
    git ls-tree --name-only "$head:$1" 2>/dev/null || true
}

image_folder() { # readers dir, module: the module's images folder name, empty if none found
    dir=$1/test/images
    have=$(folders "$dir")
    dashed=$(printf '%s' "$2" | tr _ -)
    for f in "$dashed" "$2"; do
        if printf '%s\n' "$have" | grep -qxF "$f"; then echo "$f"; return; fi
    done
    named=$(git show "$head:$1/test/test_$2.ml" 2>/dev/null \
        | grep -oE 'images/[A-Za-z0-9_.-]+' | head -n 1 | sed 's|^images/||' || true)
    if [ -n "$named" ] && printf '%s\n' "$have" | grep -qxF "$named"; then echo "$named"; return; fi
    named=$(printf '%s\n' "$body" \
        | sed -n "s/^[[:space:]]*R37-images:[[:space:]]*$2[[:space:]]\{1,\}\([^[:space:]]*\).*/\1/p" | head -n 1)
    if [ -n "$named" ]; then echo "$named"; return; fi
    best=""
    for f in $have; do
        under=$(printf '%s' "$f" | tr - _)
        case "$2" in "${under}"_*) [ ${#f} -le ${#best} ] || best=$f ;; esac
    done
    echo "$best"
}

changed=$(git diff --name-only --diff-filter=AMR "$base...$head" | grep -E "${reader_re}[^/]+\.ml\$" || true)
if [ -z "$changed" ]; then
    echo "R37-frames OK: no reader .ml added or changed"
else
    details=""
    short=0
    total=0
    for path in $changed; do
        total=$((total + 1))
        rdir=${path%/lib/*}
        mod=$(basename "$path" .ml)
        folder=$(image_folder "$rdir" "$mod")
        if [ -z "$folder" ]; then
            n=0
            where="no images folder found under $rdir/test/images/"
        else
            n=$(git ls-tree -r --name-only "$head:$rdir/test/images/$folder" 2>/dev/null \
                | grep -ciE '\.(png|jpe?g|pgm|ppm|bmp)$' || true)
            where="$n images in $rdir/test/images/$folder/"
        fi
        if [ "$n" -lt "$min_images" ]; then
            short=$((short + 1))
            mark=WARN
        else
            mark=ok
        fi
        details="$details
  $mark $mod: $where"
    done
    if [ "$short" -eq 0 ]; then
        echo "R37-frames OK: $total readers changed, each with $min_images or more images"
    else
        echo "R37-frames WARN: $short of $total changed readers have under $min_images test images"
    fi
    printf '%s\n' "$details" | sed '/^$/d'
fi
exit "$status"

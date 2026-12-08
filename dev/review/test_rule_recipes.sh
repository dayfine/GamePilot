#!/bin/sh
# Tests dev/review/rule_recipes.py against temp fixtures covering every rule (R6, R8, R13, R22,
# R23, A5, A6) in both --report and --strict modes.
#   sh dev/review/test_rule_recipes.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
script="$here/rule_recipes.py"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

failures=0
check_rc() { # name, expected_rc, actual_rc
    if [ "$2" = "$3" ]; then echo "ok   $1"; else
        echo "FAIL $1: expected rc=$2 got rc=$3"; failures=1; fi
}
check_contains() { # name, needle, haystack
    if printf '%s\n' "$3" | grep -qF -- "$2"; then echo "ok   $1"; else
        echo "FAIL $1: expected output to contain '$2'"; printf '%s\n' "$3"; failures=1; fi
}
check_absent() { # name, needle, haystack
    if printf '%s\n' "$3" | grep -qF -- "$2"; then
        echo "FAIL $1: did not expect '$2'"; printf '%s\n' "$3"; failures=1
    else echo "ok   $1"; fi
}

# 1. Clean fixture passes both --report and --strict.
clean="$tmp/clean"
mkdir -p "$clean/docs/guide" "$clean/src/base/lib" "$clean/src/games/demo/programs/p/plans"
printf 'type game_steps = { press : unit -> unit }\n' >"$clean/src/base/lib/good.ml"
printf '{"checkpoint":{"events":[{"id":"a","kind":"walk"},{"id":"b","kind":"talk"}]}}\n' \
    >"$clean/src/games/demo/programs/p/plans/01-start-here.plan.json"
printf '{"checkpoint":{"events":[{"id":"c","kind":"fly"}]}}\n' \
    >"$clean/src/games/demo/programs/p/plans/su-01.plan.json"
printf '{"checkpoint":{"events":[{"id":"d","kind":"heal"}]}}\n' \
    >"$clean/src/games/demo/programs/p/plans/tt-01.plan.json"
printf '{"path":"/home/example/game"}\n' >"$clean/docs/guide/example.md"
set +e
out=$(python3 -I "$script" --strict --root "$clean" 2>&1)
rc=$?
set -e
check_rc "clean fixture passes --strict" 0 "$rc"
check_contains "clean fixture reports 0 findings" "Summary: 0 finding(s) (0 hard-invariant)." "$out"

# 2. Advisory-only fixture (R8, R13, R22) reports findings but exits 0 under --strict.
adv="$tmp/advisory"
mkdir -p "$adv/src/core/lib" "$adv/src/games/demo/programs/p/plans"
printf 'type my_rig = { x : int }\ntype callbacks = { y : int }\n' >"$adv/src/core/lib/bad.ml"
ev='[{"id":"a","why":"w1","kind":"walk"},{"id":"b","kind":"talk"},{"id":"c","kind":"heal"}]'
ev2='[{"id":"x","why":"w2","kind":"walk"},{"id":"y","kind":"talk"},{"id":"z","kind":"heal"}]'
printf '{"checkpoint":{"events":%s}}\n' "$ev" >"$adv/src/games/demo/programs/p/plans/01-first-plan.plan.json"
printf '{"checkpoint":{"events":%s}}\n' "$ev2" >"$adv/src/games/demo/programs/p/plans/02.01-second-plan.plan.json"
printf '{"checkpoint":{"events":[]}}\n' >"$adv/src/games/demo/programs/p/plans/03-one-two-three-four-five-six.plan.json"
printf '{"checkpoint":{"events":[]}}\n' >"$adv/src/games/demo/programs/p/plans/mg-03.plan.json"
set +e
out=$(python3 -I "$script" --strict --root "$adv" 2>&1)
rc=$?
set -e
check_rc "advisory-only fixture exits 0 under --strict" 0 "$rc"
check_contains "R8 catches my_rig" "src/core/lib/bad.ml:1: type my_rig" "$out"
check_contains "R8 catches callbacks" "src/core/lib/bad.ml:2: type callbacks" "$out"
check_contains "R13 catches 3 identical events across plans" "01-first-plan.plan.json, src/games/demo/programs/p/plans/02.01-second-plan.plan.json" "$out"
check_contains "R22 catches >5-word plan name" "03-one-two-three-four-five-six.plan.json" "$out"
check_contains "R22 catches legacy non-exempt name" "mg-03.plan.json" "$out"

# 3. Hard-invariant fixtures: each of R6, R23, A5, A6 fails --strict and exits 0 under --report.
r6="$tmp/r6"
mkdir -p "$r6/docs/programs" "$r6/src/program_registry/lib"
printf 'old doc\n' >"$r6/docs/programs/old.md"
printf 'let doc = "docs/programs/old.md"\n' >"$r6/src/program_registry/lib/reg.ml"
set +e
out=$(python3 -I "$script" --strict --root "$r6" 2>&1); rc=$?
python3 -I "$script" --report --root "$r6" >/dev/null 2>&1; rc_rep=$?
set -e
check_rc "R6 fails --strict" 1 "$rc"
check_rc "R6 exits 0 under --report" 0 "$rc_rep"
check_contains "R6 reports docs/programs/ file" "docs/programs/old.md" "$out"
check_contains "R6 reports src reference" "src/program_registry/lib/reg.ml:1:" "$out"

r23="$tmp/r23"
mkdir -p "$r23/src/games/demo/lib" "$r23/src/games/demo/test"
printf 'let p = "third_party/Packages/Resources/x.json"\n' >"$r23/src/games/demo/lib/bad.ml"
printf 'let p = "third_party/Packages/Resources/x.json"\n' >"$r23/src/games/demo/test/ok_test.ml"
set +e
out=$(python3 -I "$script" --strict --root "$r23" 2>&1); rc=$?
set -e
check_rc "R23 fails --strict" 1 "$rc"
check_contains "R23 catches runtime src reference" "src/games/demo/lib/bad.ml:1:" "$out"
check_absent "R23 ignores test/ reference" "ok_test.ml" "$out"

a5="$tmp/a5"
mkdir -p "$a5/src/base/lib" "$a5/src/base/test"
u_prefix="/Users"
h_prefix="/home"
printf 'let p = "%s/alice/file"\n' "$u_prefix" >"$a5/src/base/lib/mac.ml"
printf 'let q = "%s/bob/file"\n' "$h_prefix" >"$a5/src/base/lib/lin.ml"
printf 'let t = "%s/alice/test"\n' "$u_prefix" >"$a5/src/base/test/t.ml"
set +e
out=$(python3 -I "$script" --strict --root "$a5" 2>&1); rc=$?
set -e
check_rc "A5 fails --strict" 1 "$rc"
check_contains "A5 catches mac home path" "src/base/lib/mac.ml:1:" "$out"
check_contains "A5 catches linux home path" "src/base/lib/lin.ml:1:" "$out"
check_absent "A5 ignores test path" "src/base/test/t.ml" "$out"

a6="$tmp/a6"
mkdir -p "$a6/docs"
rom_ext="gba"
sha="0123456789abcdef0123456789abcdef01234567"
printf 'rom = "firered.%s"\n' "$rom_ext" >"$a6/docs/leak.md"
printf 'sha1: %s\n' "$sha" >>"$a6/docs/leak.md"
printf 'the one .%s in GAMEPILOT_MGBA_DIR\n' "$rom_ext" >"$a6/docs/ok.md"
set +e
out=$(python3 -I "$script" --strict --root "$a6" 2>&1); rc=$?
set -e
check_rc "A6 fails --strict" 1 "$rc"
check_contains "A6 catches ROM filename" "docs/leak.md:1:" "$out"
check_contains "A6 catches SHA-1 hash" "docs/leak.md:2:" "$out"
check_absent "A6 allows generic extension mention" "docs/ok.md" "$out"

exit $failures

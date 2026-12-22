#!/bin/sh
# Pre-flight validator for a proposed SV Area Zero console_run.sh / gamepilot run invocation.
# Checks binary freshness, daemon capabilities, explicit game option, and safe run flags
# before touching Console A.
#
# Usage:
#   sh dev/sv/preflight_az_run.sh [--kind K ...] [--] [gamepilot run args...]
set -eu

repo_root=$(cd "$(dirname "$0")/../.." && pwd)
gp_bin="${GAMEPILOT_BIN:-$repo_root/src/_build/default/bin/gamepilot.exe}"

fail() {
    echo "preflight_az_run: FAIL: $1" >&2
    exit 1
}

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
    echo "usage: sh dev/sv/preflight_az_run.sh [--kind K ...] [--] [gamepilot run args...]"
    exit 0
fi

# 1. Check GAMEPILOT_BIN exists and is newer than all src/**/*.ml and src/**/*.mli (excluding _build)
[ -x "$gp_bin" ] || fail "GAMEPILOT_BIN not found or not executable: $gp_bin"

newer_src=$(find "$repo_root/src" -path "*/_build" -prune -o \( -name "*.ml" -o -name "*.mli" \) -newer "$gp_bin" -print 2>/dev/null | head -n 1 || true)
if [ -n "$newer_src" ]; then
    fail "GAMEPILOT_BIN ($gp_bin) is older than source file: $newer_src (rebuild with dune build)"
fi

# 2. Parse proposed console_run.sh / gamepilot run arguments
kind=""
mode=""
runs=""
retries=""
daemon_bin=""
has_game_opt=0
has_no_save=0
has_record=0

while [ $# -gt 0 ]; do
    case "$1" in
        --kind)
            [ $# -ge 2 ] || fail "--kind requires a value"
            kind="$2"; shift 2 ;;
        --kind=*)
            kind="${1#*=}"; shift ;;
        --mode)
            [ $# -ge 2 ] || fail "--mode requires a value"
            mode="$2"; shift 2 ;;
        --mode=*)
            mode="${1#*=}"; shift ;;
        --runs)
            [ $# -ge 2 ] || fail "--runs requires a value"
            runs="$2"; shift 2 ;;
        --runs=*)
            runs="${1#*=}"; shift ;;
        --retries)
            [ $# -ge 2 ] || fail "--retries requires a value"
            retries="$2"; shift 2 ;;
        --retries=*)
            retries="${1#*=}"; shift ;;
        --daemon)
            [ $# -ge 2 ] || fail "--daemon requires a value"
            daemon_bin="$2"; shift 2 ;;
        --daemon=*)
            daemon_bin="${1#*=}"; shift ;;
        --options)
            [ $# -ge 2 ] || fail "--options requires a value"
            case ",$2," in
                *,game=scarlet,*|*,game=violet,*) has_game_opt=1 ;;
            esac
            shift 2 ;;
        --options=*)
            opt_val="${1#*=}"
            case ",$opt_val," in
                *,game=scarlet,*|*,game=violet,*) has_game_opt=1 ;;
            esac
            shift ;;
        --no-save-after-pass)
            has_no_save=1; shift ;;
        --record)
            has_record=1; shift ;;
        --)
            shift ;;
        *)
            shift ;;
    esac
done

# 3. Check --daemon binary exists, is executable, and supports core.keyframe_match@1
[ -n "$daemon_bin" ] || fail "missing --daemon <binary>"
[ -x "$daemon_bin" ] || fail "--daemon binary not found or not executable: $daemon_bin"
if ! strings "$daemon_bin" | grep -q "core\.keyframe_match@1"; then
    fail "--daemon binary ($daemon_bin) does not contain core.keyframe_match@1"
fi

# 4. Check explicit --options game=scarlet|violet
[ "$has_game_opt" -eq 1 ] || fail "must pass explicit --options game=scarlet or --options game=violet"

# 5. Enforce mode/kind safety flags
is_testing=0
if [ "$mode" = "testing" ]; then
    is_testing=1
fi
case "$kind" in
    probe|recording|baseline) is_testing=1 ;;
esac

if [ "$is_testing" -eq 1 ]; then
    [ "$runs" = "1" ] || fail "testing/probe/recording/baseline run requires --runs 1 (got '${runs:-unset}')"
    [ "$retries" = "0" ] || fail "testing/probe/recording/baseline run requires --retries 0 (got '${retries:-unset}')"
    [ "$has_no_save" -eq 1 ] || fail "testing/probe/recording/baseline run requires --no-save-after-pass"
    [ "$has_record" -eq 1 ] || fail "testing/probe/recording/baseline run requires --record"
elif [ "$mode" = "verification" ] || [ "$kind" = "verification" ]; then
    [ "$runs" = "3" ] || fail "verification run requires --runs 3 (got '${runs:-unset}')"
    [ "$has_record" -eq 1 ] || fail "verification run requires --record"
fi

echo "preflight_az_run: PASS (bin=$gp_bin, daemon=$daemon_bin, mode=${mode:-unset}, kind=${kind:-unset})"
exit 0

#!/bin/sh
# BDSP static RNG timing study (docs/design/BDSP-Static-Legendary-RNG.md, "Timing budget").
#
#   sh dev/bdsp_rng_sim/run.sh slices          cut the chamber re-identification slices
#   sh dev/bdsp_rng_sim/run.sh offset          final anchors replayed, counts at each press
#   sh dev/bdsp_rng_sim/run.sh fit             tick fits and blink noise per window
#   sh dev/bdsp_rng_sim/run.sh extrap [FIT_S]  tick extrapolation error by horizon (40)
#   sh dev/bdsp_rng_sim/run.sh attempts [sweep]  reset vs continuous model on 11 attempts
#   sh dev/bdsp_rng_sim/run.sh strategies [N SD TAU OBS]  re-anchor strategies (400 0.004 30 0.025)
#   sh dev/bdsp_rng_sim/run.sh calib SD TAU    wander model against the extrap table
#   sh dev/bdsp_rng_sim/run.sh caps [P...]     expected minutes per shiny by advance cap
#
# slices reads the console runs of 2026-11-29 from $GAMEPILOT_RUNS_DIR (the folder holding
# 2026-11-29-01-static-rng-testing-N) and writes $GAMEPILOT_SIM_SLICES (default
# /tmp/bdsp_rng_sim_slices). The other steps build this folder inside src/ for one build.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
slices=${GAMEPILOT_SIM_SLICES:-/tmp/bdsp_rng_sim_slices}
step=${1:-}
[ $# -gt 0 ] && shift

cut() { # name run lines
    python3 -I "$root/dev/replay_fixtures/cut_wire_slice.py" \
        "$GAMEPILOT_RUNS_DIR/2026-11-29-01-static-rng-testing-$2/wire.jsonl" "$3" >"$slices/$1.jsonl"
}

if [ "$step" = slices ]; then
    : "${GAMEPILOT_RUNS_DIR:?set GAMEPILOT_RUNS_DIR}"
    mkdir -p "$slices"
    cut t9a1_first 9 13235-17032; cut t9a1_final 9 66963-68709
    cut t9a3_first 9 94322-95702; cut t9a3_final 9 130119-132173
    cut t9a8_first 9 198926-202080; cut t9a8_final 9 225824-228488
    cut t12a1_first 12 14895-17406; cut t12a1_final 12 63103-66288
    cut t12a2_first 12 77994-81210; cut t12a2_final 12 94064-98442
    cut t13a1_first 13 11061-13603; cut t13a1_final 13 81918-86726
    cut t14a1_first 14 12835-13757; cut t14a1_final 14 55089-60263
    ls "$slices"
    exit 0
fi

link="$root/src/bdsp_rng_sim"
trap 'rm -f "$link"' EXIT
ln -sfn ../dev/bdsp_rng_sim "$link"
(cd "$root/src" && opam exec -- dune build ./bdsp_rng_sim/ 2>&1)
bin="$root/src/_build/default/bdsp_rng_sim"
case "$step" in
offset) "$bin/offset_study.exe" "$slices" ;;
fit) "$bin/blink_fit.exe" "$slices"/*.jsonl ;;
extrap) "$bin/extrap.exe" "${1:-40}" "$slices"/*.jsonl ;;
attempts) "$bin/mc_attempts.exe" 0 "${1:-}" ;;
strategies) "$bin/strategy_sim.exe" all "${1:-400}" "${2:-0.004}" "${3:-30}" "${4:-0.025}" ;;
calib) "$bin/strategy_sim.exe" calib 0 "$1" "$2" ;;
caps) "$bin/cap_sim.exe" "$@" ;;
*) sed -n '2,15p' "$0"; exit 2 ;;
esac

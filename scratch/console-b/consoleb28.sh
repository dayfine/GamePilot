#!/bin/sh
# consoleb.sh PROGRAM FROM TO LOG [extra args]: console B run from the main fake root.
S=/private/tmp/claude-501/s/215309118803/scratchpad
export GAMEPILOT_BIN=$S/${GP_EXE:-gp-wip24.exe}
export GAMEPILOT_DAEMON=/Users/difan/Projects/wt/GamePilot-hub-main/daemon/build/gamepilot_daemon
export GAMEPILOT_RUNS=/Users/difan/.local/share/gamepilot/runs
export GAMEPILOT_SWITCH_SERIAL=/dev/cu.usbmodem5C940521411
export GAMEPILOT_SWITCH_CAPTURE=1
export GAMEPILOT_LAB_GAME=frlg
prog=$1; from=$2; to=$3; log=$4; shift 4
cd /Users/difan/Projects/wt/GamePilot-restack || exit 1
sh run/run_checkpoints_on_switch.sh "$prog" --from "$from" --to "$to" --watch --listen 0.0.0.0 "$@" > "$log" 2>&1
grep -E "\[Run\] /.*(PASS|FAIL)|failed:" "$log" | tail -6

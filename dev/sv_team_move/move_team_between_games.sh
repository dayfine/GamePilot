#!/bin/sh
# Moves the travelling SV team from one game to the other (Scarlet <-> Violet) through Pokémon
# HOME, on one console: five steps of programs that exist, run in order, each checked from its log.
# It stops at the first step that fails or whose log lacks an expected line, leaving the console as
# that step left it.
#
#   sh dev/sv_team_move/move_team_between_games.sh FROM TO [--dry-run] [--from-step N]
#       [--home-box N] [--to-tile N] [--log-dir DIR]
#
#   FROM, TO      scarlet | violet: the giving game (running, in the overworld, the six travellers
#                 its party) and the taking game.
#   --dry-run     print each step's command and the log lines it must show; nothing is run.
#   --from-step N start at step N (1-5) after a stop was looked at and fixed.
#   --home-box N  the HOME box the team passes through, empty before (91 when not given).
#   --to-tile N   the taking game's tile on the Switch's HOME menu, 1 the first (3 when not given:
#                 after step 3 Pokémon HOME is first, the giving game second). Step 5 reads the
#                 running game's title before any press in it, so a wrong tile stops there.
#   --log-dir DIR where each step's log goes (a new folder under $TMPDIR when not given).
#
# The steps (docs/guide/sv/box_transfer.md, "Moving the team to the other game"):
#   1. sv.box_transfer 04-team-into-box, the giving game: team into box 32, own three on, saved.
#   2. pokemon_home.dex-sync-sv, the giving game: box 32 to the HOME box.
#   3. pokemon_home.dex-sync-sv keep_in_game=true, the taking game: the HOME box to box 32.
#   4. gamepilot ctl reload-game: the taking game started from HOME, its save entered.
#   5. sv.box_transfer 05-team-onto-party, the taking game: own three into box 31, team on, saved.
#
# The console comes from the environment, never from this file:
#   GAMEPILOT_SERIAL   the controller board's serial port (gamepilot run --serial)
#   GAMEPILOT_CAPTURE  the capture device (gamepilot run --capture)
#   GAMEPILOT_CONSOLE  the console's ID in the console config (gamepilot ctl --console), step 4
#   GAMEPILOT_DAEMON   optional: the daemon to start (--daemon), e.g. dev/macos/daemon_via_launchd.sh
#   GAMEPILOT_BIN      optional: the gamepilot command (this checkout's build when not given)
#
# Not checked here, for want of a reader: which Pokémon moved (names and levels). The programs
# read only whether a slot holds one; the script counts the moves they log.
set -u

usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

repo=$(cd "$(dirname "$0")/../.." && pwd)
dry_run=0; from_step=1; home_box=91; to_tile=3; log_dir=
from=${1:-}; to=${2:-}
[ $# -ge 2 ] || usage
shift 2
while [ $# -gt 0 ]; do
    case $1 in
        --dry-run) dry_run=1; shift ;;
        --from-step | --home-box | --to-tile | --log-dir)
            [ $# -ge 2 ] || { echo "$1 needs a value" >&2; exit 2; }
            case $1 in
                --from-step) from_step=$2 ;;
                --home-box) home_box=$2 ;;
                --to-tile) to_tile=$2 ;;
                --log-dir) log_dir=$2 ;;
            esac
            shift 2 ;;
        *) echo "unknown argument $1" >&2; usage ;;
    esac
done

title_of() {
    case $1 in
        scarlet) echo "Pokémon Scarlet" ;;
        violet) echo "Pokémon Violet" ;;
        *) echo "not a game: $1 (scarlet | violet)" >&2; exit 2 ;;
    esac
}
from_title=$(title_of "$from") || exit 2
to_title=$(title_of "$to") || exit 2
[ "$from" != "$to" ] || { echo "FROM and TO are the same game: $from" >&2; exit 2; }
for n in "$from_step" "$home_box" "$to_tile"; do
    case $n in '' | *[!0-9]*) echo "not a number: $n" >&2; exit 2 ;; esac
done
[ "$from_step" -ge 1 ] && [ "$from_step" -le 5 ] || { echo "--from-step takes 1-5" >&2; exit 2; }

if [ "$dry_run" = 1 ]; then
    bin=${GAMEPILOT_BIN:-gamepilot}
    serial=${GAMEPILOT_SERIAL:-\$GAMEPILOT_SERIAL}
    capture=${GAMEPILOT_CAPTURE:-\$GAMEPILOT_CAPTURE}
    console=${GAMEPILOT_CONSOLE:-\$GAMEPILOT_CONSOLE}
else
    bin=${GAMEPILOT_BIN:-$repo/src/_build/default/bin/gamepilot.exe}
    serial=${GAMEPILOT_SERIAL:?set it to the serial port of the controller board}
    capture=${GAMEPILOT_CAPTURE:?set it to the capture device}
    console=${GAMEPILOT_CONSOLE:?set it to the ID of the console in the console config}
    [ -x "$bin" ] || { echo "no gamepilot command at $bin (build it, or set GAMEPILOT_BIN)" >&2; exit 2; }
    [ -n "$log_dir" ] || log_dir=$(mktemp -d "${TMPDIR:-/tmp}/gamepilot-team-move.XXXXXX")
    mkdir -p "$log_dir" || exit 2
    echo "logs: $log_dir"
fi
daemon=${GAMEPILOT_DAEMON:-}

step=0; log=
stop() {
    echo "STOPPED at step $step: $1" >&2
    echo "  log: $log" >&2
    echo "  after a look and a fix: the same command with --from-step $step (or the next step, when this one was finished by hand)" >&2
    exit 1
}

# One step: $1 its number, $2 what it does, the rest its command. Sets $skip for its checks.
run_step() {
    step=$1; what=$2; shift 2
    skip=0
    if [ "$step" -lt "$from_step" ]; then
        skip=1
        echo "[$step/5] $what: skipped (--from-step $from_step)"
        return 0
    fi
    echo "[$step/5] $what"
    if [ "$dry_run" = 1 ]; then
        echo "  run: $*"
        return 0
    fi
    log=$log_dir/step-$step.log
    (cd "$repo" && "$@") >"$log" 2>&1
    code=$?
    [ "$code" -eq 0 ] || stop "exit code $code: $(grep -v '^\[Watch\]' "$log" | tail -1)"
}

# The step's log must show this line ($1, a fixed string).
expect() {
    [ "$skip" = 0 ] || return 0
    if [ "$dry_run" = 1 ]; then echo "  log must show: $1"; return 0; fi
    grep -qF -- "$1" "$log" || stop "its log does not show: $1"
}

# The step's log must show this many box moves ($1), the ones its plan makes.
expect_box_moves() {
    [ "$skip" = 0 ] || return 0
    if [ "$dry_run" = 1 ]; then echo "  log must show: $1 lines of \"box moves:\""; return 0; fi
    moves=$(grep -c '^box moves: ' "$log")
    [ "$moves" -eq "$1" ] || stop "its log shows $moves box moves, not $1"
}

# gamepilot run of one checkpoint of one program, once, on the console: $1 the program, $2 the
# checkpoint, the rest its options. The plans that change a game save themselves.
program_run() {
    program=$1; checkpoint=$2; shift 2
    set -- "$bin" run "$program" --from "$checkpoint" --to "$checkpoint" --mode testing --runs 1 \
        --backend switch --serial "$serial" --capture "$capture" --watch --no-save-after-pass "$@"
    [ -z "$daemon" ] || set -- "$@" --daemon "$daemon"
    run_step "$step_number" "$step_what" "$@"
}

box_plan_moves=9
give=04-team-into-box
take=05-team-onto-party

step_number=1; step_what="$from_title: the team into box 32, its own three onto the party, saved"
program_run sv.box_transfer "$give" --options "game=$from"
expect "[Game] $from_title runs."
expect_box_moves "$box_plan_moves"
expect "SV save: saved"
expect "[Checkpoints] $give: passed (1 of 1 runs)"

step_number=2; step_what="Pokémon HOME, $from_title: box 32 to HOME box $home_box"
program_run pokemon_home.dex-sync-sv 01-dex-sync --options "game=$from" --options "home_boxes=$home_box"
expect "Syncing with $from_title in one HOME session"
expect "HOME $home_box has nothing left to move and game box 32 holds Pokémon"
expect "Returned game box 32 -> HOME $home_box (1/1)."
expect "Saved."
expect "[Checkpoints] 01-dex-sync: passed (1 of 1 runs)"

step_number=3; step_what="Pokémon HOME, $to_title: HOME box $home_box to box 32, kept in the game"
program_run pokemon_home.dex-sync-sv 01-dex-sync --options "game=$to" --options "home_boxes=$home_box" \
    --options keep_in_game=true
expect "Moving into $to_title to stay there"
expect "Deposited HOME $home_box -> game box 32 (1/1)."
expect "Saved."
expect "[Checkpoints] 01-dex-sync: passed (1 of 1 runs)"

set -- "$bin" ctl --console "$console"
[ -z "$daemon" ] || set -- "$@" --daemon "$daemon"
run_step 4 "$to_title started from HOME tile $to_tile, its save entered" "$@" reload-game "$to_tile"
expect "[Reload game] done"

step_number=5; step_what="$to_title: its own three into box 31, the team onto the party, saved"
program_run sv.box_transfer "$take" --options "game=$to"
expect "[Game] $to_title runs."
expect_box_moves "$box_plan_moves"
expect "SV save: saved"
expect "[Checkpoints] $take: passed (1 of 1 runs)"

if [ "$dry_run" = 1 ]; then
    echo "dry run: nothing was run"
else
    echo "done: the team is $to_title's party, both games saved. Not checked: which Pokémon moved (look at the party once)."
fi

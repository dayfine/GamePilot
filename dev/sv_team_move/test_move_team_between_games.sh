#!/bin/sh
# Tests move_team_between_games.sh with no console: its dry run names the five steps in order for
# both directions, and with a stand-in gamepilot command that prints each step's log lines it runs
# all five, stops at the first step whose log lacks an expected line, and resumes with --from-step.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
script=$here/move_team_between_games.sh
plans=$here/../../src/games/pokemon/sv/programs/box_transfer/plans
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() { echo "FAIL: $1"; exit 1; }

# The plans the script names exist.
for id in 04-team-into-box 05-team-onto-party; do
    [ -f "$plans/$id.plan.json" ] || fail "no plan $id"
    grep -q "$id" "$script" || fail "the script does not name $id"
done

# The dry run: each direction's commands, in order, with no console in the environment.
dry_steps() {
    env -u GAMEPILOT_SERIAL -u GAMEPILOT_CAPTURE -u GAMEPILOT_CONSOLE -u GAMEPILOT_DAEMON \
        -u GAMEPILOT_BIN sh "$script" "$@" --dry-run | sed -n 's/^  run: gamepilot //p' |
        sed 's/ --mode testing .*--no-save-after-pass//'
}
want_steps() { # $1 the giving game, $2 the taking game
    cat <<WANT
run sv.box_transfer --from 04-team-into-box --to 04-team-into-box --options game=$1
run pokemon_home.dex-sync-sv --from 01-dex-sync --to 01-dex-sync --options game=$1 --options home_boxes=91
run pokemon_home.dex-sync-sv --from 01-dex-sync --to 01-dex-sync --options game=$2 --options home_boxes=91 --options keep_in_game=true
ctl --console \$GAMEPILOT_CONSOLE reload-game 3
run sv.box_transfer --from 05-team-onto-party --to 05-team-onto-party --options game=$2
WANT
}
for pair in "scarlet violet" "violet scarlet"; do
    # shellcheck disable=SC2086
    [ "$(dry_steps $pair)" = "$(want_steps $pair)" ] || fail "dry run of $pair: $(dry_steps $pair)"
done
sh "$script" scarlet violet --dry-run --home-box 12 --to-tile 2 >"$tmp/dry"
grep -q "home_boxes=12" "$tmp/dry" || fail "--home-box not passed on"
grep -q "reload-game 2" "$tmp/dry" || fail "--to-tile not passed on"
grep -q "log must show: \[Game\] Pokémon Violet runs." "$tmp/dry" || fail "the taking game's title check is not listed"

# Refused before anything runs.
for args in "scarlet scarlet" "scarlet sword" "scarlet" "scarlet violet --from-step 6"; do
    # shellcheck disable=SC2086
    if sh "$script" $args --dry-run >/dev/null 2>&1; then fail "accepted: $args"; fi
done

# A stand-in gamepilot: records its arguments and prints the log a passing step prints, without
# the line named by $STUB_OMIT.
cat >"$tmp/gamepilot" <<'STUB'
#!/bin/sh
echo "$*" >>"$STUB_CALLS"
title() { case "$*" in *game=violet*) echo "Pokémon Violet" ;; *) echo "Pokémon Scarlet" ;; esac; }
lines() {
    case "$*" in
        *"sv.box_transfer"*)
            id=$(echo "$*" | sed 's/.*--from \([^ ]*\).*/\1/')
            echo "[Game] $(title "$*") runs."
            i=0; while [ $i -lt 9 ]; do echo "box moves: party 1 to cell 1,$i"; i=$((i + 1)); done
            echo "SV save: saved: B."
            echo "[Checkpoints] $id: passed (1 of 1 runs)" ;;
        *"keep_in_game=true"*)
            echo "Moving into $(title "$*") to stay there (no return): HOME 91..91 -> boxes 32..32."
            echo "Deposited HOME 91 -> game box 32 (1/1)."
            echo "Saved."
            echo "[Checkpoints] 01-dex-sync: passed (1 of 1 runs)" ;;
        *"dex-sync-sv"*)
            echo "Syncing with $(title "$*") in one HOME session: HOME 91..91 -> boxes 32..32."
            echo "HOME 91 has nothing left to move and game box 32 holds Pokémon: already deposited (1/1)."
            echo "Returned game box 32 -> HOME 91 (1/1)."
            echo "Saved."
            echo "[Checkpoints] 01-dex-sync: passed (1 of 1 runs)" ;;
        *"reload-game"*) echo "[Reload game] done" ;;
    esac
}
if [ -n "${STUB_OMIT:-}" ]; then lines "$@" | grep -vF -- "$STUB_OMIT"; else lines "$@"; fi
exit "${STUB_EXIT:-0}"
STUB
chmod +x "$tmp/gamepilot"
# The script on the stand-in console, its calls counted: $1 the log line the stand-in leaves out
# ("" for none), $2 its exit code, the rest the script's arguments.
chain_with() {
    omit=$1; code=$2; shift 2
    : >"$tmp/calls"
    STUB_OMIT=$omit STUB_EXIT=$code STUB_CALLS=$tmp/calls GAMEPILOT_BIN=$tmp/gamepilot GAMEPILOT_SERIAL=PORT GAMEPILOT_CAPTURE=0 \
        GAMEPILOT_CONSOLE=console-x GAMEPILOT_DAEMON='' sh "$script" "$@" --log-dir "$tmp/logs" \
        >"$tmp/out" 2>&1
}
chain() { chain_with "" 0 "$@"; }
calls() { wc -l <"$tmp/calls" | tr -d ' '; }

chain violet scarlet || fail "a passing chain stopped: $(cat "$tmp/out")"
[ "$(calls)" = 5 ] || fail "a passing chain made $(calls) calls, not 5"
sed -n 4p "$tmp/calls" | grep -q "^ctl --console console-x reload-game 3$" || fail "step 4 is not the game start"
sed -n 1p "$tmp/calls" | grep -q -- "--serial PORT --capture 0 --watch --no-save-after-pass --options game=violet$" ||
    fail "step 1's flags: $(sed -n 1p "$tmp/calls")"

# The taking game's box 32 not filled from HOME: stopped at step 3, the game never started.
if chain_with "Deposited HOME" 0 violet scarlet; then fail "went on without the HOME deposit"; fi
[ "$(calls)" = 3 ] || fail "after a failed step 3: $(calls) calls, not 3"
grep -q "STOPPED at step 3: its log does not show: Deposited HOME 91 -> game box 32 (1/1)." "$tmp/out" ||
    fail "the stop does not say why: $(cat "$tmp/out")"

# The wrong game on the tile: step 5's log has no title line for the taking game.
if chain_with "[Game] Pokémon Scarlet runs." 0 violet scarlet; then fail "went on in the wrong game"; fi
grep -q "STOPPED at step 5" "$tmp/out" || fail "the wrong game did not stop step 5"

# A move missing from a box plan's log.
if chain_with "cell 1,8" 0 scarlet violet; then fail "went on with 8 box moves"; fi
grep -q "STOPPED at step 1: its log shows 8 box moves, not 9" "$tmp/out" || fail "the move count was not checked"

# A step's own failure.
if chain_with "" 1 scarlet violet; then fail "went on after exit code 1"; fi
[ "$(calls)" = 1 ] || fail "after exit code 1: $(calls) calls, not 1"

# Resumed at step 4: the first three are not run again.
chain violet scarlet --from-step 4 || fail "the resumed chain stopped: $(cat "$tmp/out")"
[ "$(calls)" = 2 ] || fail "resumed at step 4: $(calls) calls, not 2"

echo "test_move_team_between_games: ok"

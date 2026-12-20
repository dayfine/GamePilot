#!/bin/sh
# Tests SCARCE_RAW_PATTERNS of dev/scarce-run.conf through the hook that reads them
# (dev/lib/scarce-run-hook.sh): a table of command lines the hook must refuse (a program run on a
# console, outside the gate, in each form it is started) and a table it must leave alone (the
# emulator, ctl, guide, replays, tests, the gate and its wrapper, the human's override). Each line
# goes to the hook as Claude Code sends it, as JSON on stdin. Also checks the hook's registration
# in .claude/settings.json. Starts nothing: the hook only reads the command's text.
# Needs python3, as the hook does.   sh dev/scarce/test_raw_run_patterns.sh
set -eu

root=$(cd "$(dirname "$0")/../.." && pwd)
hook=$root/dev/lib/scarce-run-hook.sh
conf=$root/dev/scarce-run.conf
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
passed=0 failed=0 refused=0 allowed=0

hook_json() { # cwd, command
    python3 -c 'import json, sys
print(json.dumps({"session_id": "s", "hook_event_name": "PreToolUse", "cwd": sys.argv[1],
    "tool_name": "Bash", "tool_input": {"command": sys.argv[2]}}))' "$1" "$2"
}

# What the hook does with a command: refuse (exit 2, the reason on stderr) or allow (exit 0, silent).
verdict() {
    hook_json "$root" "$1" > "$tmp/in"
    code=0
    env HOME="$tmp/home" SCARCE_RUN_CONF="$conf" sh "$hook" < "$tmp/in" > "$tmp/out" 2> "$tmp/err" || code=$?
    if [ "$code" -eq 2 ] && [ ! -s "$tmp/out" ] && [ -s "$tmp/err" ]; then
        echo refuse
    elif [ "$code" -eq 0 ] && [ ! -s "$tmp/out" ] && [ ! -s "$tmp/err" ]; then
        echo allow
    else
        echo "exit $code"
    fi
}

check() { # refuse|allow, command
    got=$(verdict "$2")
    if [ "$got" = "$1" ]; then
        passed=$((passed + 1))
        case $got in refuse) refused=$((refused + 1)) ;; allow) allowed=$((allowed + 1)) ;; esac
    else
        failed=$((failed + 1))
        echo "FAIL: want $1, got $got: $2"
    fi
}

table() { # refuse|allow: the commands on stdin, one a line
    while IFS= read -r command; do
        case $command in "" | "#"*) continue ;; esac
        check "$1" "$command"
    done
}

# A program run on a console, outside the gate.
table refuse << 'EOF'
# the installed command, the console by its name
gamepilot run sv.autostory --from 05.21 --to 05.21 --console console-a
gamepilot run sv.autostory --console a --from 05.21
gamepilot run frlg.dex_collection --from 05-growlithe --console "Console B" --retries 0
gamepilot run sv.autostory --console 'console-b' --from 05.21
gamepilot run sv.autostory --console $CONSOLE --from 05.21
# the console by its devices, as the guide pages print it
gamepilot run plza.autostory --from 00.00-new-game --mode testing --backend switch --serial /dev/cu.made-up-board --capture 0 --watch
gamepilot run plza.autostory --backend switch --capture 0 --serial "$SERIAL"
# --backend switch with no device on the command line, in any place, behind any prefix
gamepilot run sv.autostory --backend switch --from 05.21 --to 05.23
gamepilot run sv.autostory --from 05.21 --to 05.23 --mode testing --backend switch
gamepilot run sv.autostory --backend=switch --from 05.21
gamepilot run sv.autostory --backend "switch" --from 05.21 --no-save-after-pass
timeout 900 gamepilot run sv.autostory --backend switch --from 05.21 --to 05.23
cd src && gamepilot run swsh.autostory --from 04.62 --backend switch --watch
cd src && opam exec -- dune exec -- gamepilot run swsh.autostory --backend switch --from 04.62 --to 04.63
cd src && timeout 600 opam exec -- dune exec -- gamepilot run swsh.autostory --from 04.62 --backend switch
src/_build/default/bin/gamepilot.exe run bdsp.underground --backend switch
nohup gamepilot run sv.autostory --backend switch --from 05.21 > /tmp/made-up.log 2>&1 &
gamepilot run sv.autostory --backend switch --from 05.21 --retries 0 2>&1 | tail -5
bash -lc "cd src && opam exec -- dune exec -- gamepilot run sv.autostory --from 05.21 --backend switch"
gamepilot checkpoints src/games/pokemon/frlg/programs/navel_rock/plans --backend switch --from 01
# through dune and opam, from src/
cd src && opam exec -- dune exec -- gamepilot run sv.autostory --from 00.00-new-game --mode testing --backend switch --serial PORT --capture DEVICE --watch
cd src && dune exec -- gamepilot run swsh.autostory --console console-b --from 04.62
dune exec gamepilot -- run swsh.autostory --console console-b
cd src && dune exec bin/gamepilot.exe -- run swsh.autostory --console console-b
cd src && opam exec -- dune exec --no-build -- gamepilot run swsh.autostory --console console-b
# a built or installed binary by its path, or in a variable
src/_build/default/bin/gamepilot.exe run bdsp.underground --console console-a --watch
cd src && ./_build/default/bin/gamepilot.exe run bdsp.underground --console console-a
/made/up/install/current/bin/gamepilot run sv.autostory --console console-a
"$GAMEPILOT_INSTALL/bin/gamepilot" run sv.autostory --console console-a
"$GAMEPILOT_BIN" run sv.box_transfer --from 04-team-into-box --backend switch --serial "$S" --capture "$C"
$bin run sv.box_transfer --from 04-team-into-box --console console-a
# behind another command
timeout 600 gamepilot run sv.autostory --console console-a --from 05.21
timeout -k 5 1800 opam exec -- dune exec -- gamepilot run sv.autostory --console console-a --from 05.21
caffeinate -i gamepilot run sv.autostory --console console-a --from 05.21
bash -lc "cd src && opam exec -- dune exec -- gamepilot run sv.autostory --console console-a"
sh -c 'gamepilot run sv.autostory --console console-a --from 05.21'
# env prefixes, the background, a pipe, a loop
GAMEPILOT_RUNS=/tmp/made-up nohup gamepilot run sv.autostory --console console-b --from 05.21 &
GAMEPILOT_RUNS=/tmp/made-up exec gamepilot run sv.autostory --console console-b --from 05.21
env GAMEPILOT_WATCH_LISTEN=0.0.0.0 gamepilot run sv.autostory --console console-a --from 05.21
env -u GAMEPILOT_CONSOLE_ID gamepilot run sv.autostory --console console-a
gamepilot run sv.autostory --from 05.21 --console console-a 2>&1 | tail -20
for i in 1 2 3; do gamepilot run sv.autostory --console console-a --from 05.21; done
# every kind of run: detached, a pre-flight, a plan folder, a sequence, several consoles, the old forms
gamepilot run sv.autostory --console console-a --from 05.21 --detach
gamepilot run sv.autostory --preflight --from 05.21 --console console-a
gamepilot run /tmp/made-up/plans --from first-step --to first-step --console console-b --no-save-after-pass
gamepilot run language-sweep.sequence.json --console console-a
gamepilot run frlg.egg_rng --consoles console-a,console-b
gamepilot --override run sv.autostory --console console-a
gamepilot checkpoints src/games/pokemon/frlg/programs/navel_rock/plans --from 01 --console console-b
gamepilot checkpoint probe.plan.json --console console-b
# the repo's scripts that start console runs themselves
sh run/run_checkpoints_on_switch.sh frlg.mail_glitch --from 01-celadon-setup --to 08-activate-and-verify
./run/run_checkpoints_on_switch.sh frlg.mail_glitch --from 01-celadon-setup
nohup sh run/run_checkpoints_on_switch.sh frlg.mail_glitch --from 01-celadon-setup &
sh dev/sv_team_move/move_team_between_games.sh scarlet violet
# a raw run after a gate command, and after the wrapper
sh dev/lib/scarce-run.sh status; gamepilot run sv.autostory --console console-a
sh dev/scarce/console_run.sh --kind baseline -- sv.autostory --console a --from 05.21 && gamepilot run sv.autostory --console a --from 05.22
EOF
check refuse "$(printf 'cd src\nnohup gamepilot run sv.autostory --console console-a --from 05.21 &')"
check refuse "$(printf 'gamepilot run sv.autostory \\\n  --console console-a --from 05.21')"

# Not a console run, or a console run inside the gate.
table allow << 'EOF'
# the emulator: no backend flag (mgba is the default), --backend mgba, the console named mgba
gamepilot run frlg.mail_glitch --from 01-celadon-setup --to 02-trade-farfetchd --mode verification
gamepilot run sv.autostory --from 05.21 --mode testing
cd src && opam exec -- dune exec -- gamepilot run frlg.supplies --backend mgba --mgba-port 47811 --from 01-retro-mail
opam exec -- dune exec -- gamepilot run frlg.wild_rng --from 01-wild-rng
gamepilot run frlg.supplies --console mgba --from 01-retro-mail
gamepilot run frlg.supplies --console "mGBA (FireRed)" --from 01-retro-mail
nohup gamepilot run frlg.mail_glitch --from 01-celadon-setup --mode verification &
sh run/run_checkpoints_on_mgba.sh frlg.mail_glitch --from 01-celadon-setup --to 08-activate-and-verify --mode verification
timeout 900 sh run/run_checkpoints_on_mgba.sh frlg.mail_glitch --from 01-celadon-setup
gamepilot run frlg.supplies --backend mgba --from 01-retro-mail --to 02-buy-balls
gamepilot run frlg.supplies --from 01-retro-mail --backend=mgba
timeout 900 gamepilot run frlg.supplies --backend mgba --from 01-retro-mail
cd src && gamepilot run frlg.supplies --from 01-retro-mail --backend mgba
cd src && timeout 600 opam exec -- dune exec -- gamepilot run frlg.supplies --backend mgba --from 01-retro-mail
gamepilot run frlg.supplies --backend mgba --note switch
# a dry run on the fake board (--backend switch with --replay), and a replay of a wire log
gamepilot run sv.autostory --mode testing --backend switch --replay opening.mkv
gamepilot run sv.autostory --replay opening.mkv --mode testing --backend switch
cd src && timeout 600 opam exec -- dune exec -- gamepilot run sv.autostory --backend switch --replay opening.mkv --from 00.01
src/_build/default/bin/gamepilot.exe replay checkpoint RUN/wire.jsonl src/games/pokemon/sv/programs/autostory/plans/00.01-opening-movie.plan.json
# ctl, also its own run FILE, and the other commands that name a console
gamepilot ctl --console console-a press A
gamepilot ctl --console console-a run probe.ctl
gamepilot ctl --console console-a shot /tmp/made-up/shot.jpg
gamepilot console status --console console-a
gamepilot console park --console console-a
gamepilot bring-up --serial PORT --capture 0
gamepilot runs wait --console console-a
gamepilot stop manual-20270115-002358
gamepilot status
gamepilot programs
gamepilot run --help
# the guide, builds and tests
gamepilot guide --check
cd src && opam exec -- dune exec -- gamepilot guide --write
cd src && opam exec -- dune build @runtest
cd src && opam exec -- dune test games/pokemon/sv
sh dev/sv_team_move/test_move_team_between_games.sh
sh dev/scarce/test_console_run.sh
# naming the command is not running it
grep -rn "gamepilot run .* --console" docs
grep -rn -- "--backend switch" docs src/engine/flags
echo "gamepilot run sv.autostory --backend switch --from 05.21"
rg -n -- '--serial' src/engine/flags
git commit -m "docs: gamepilot run sv.autostory --console console-a example"
echo "gamepilot run sv.autostory --console console-a"
cat docs/guide/sv/autostory.md | grep -- "--serial"
ls run/run_checkpoints_on_switch.sh
# the wrapper, whatever its question says, and the gate itself
sh dev/scarce/console_run.sh --kind probe --question "does gamepilot run pass now" --prediction p --change c -- sv.autostory --console console-a --from 05.21 --retries 0
sh dev/scarce/console_run.sh -- sv.autostory --console console-a --from 05.21 --to 05.23 --mode verification
sh dev/scarce/console_run.sh --kind baseline -- plza.autostory --from 00.00-new-game --backend switch --serial PORT --capture 0
sh dev/scarce/console_run.sh --kind baseline --resource console-a -- sv.autostory --backend switch --from 05.21 --to 05.23
GAMEPILOT_BIN=src/_build/default/bin/gamepilot.exe sh dev/scarce/console_run.sh --kind baseline -- sv.autostory --console console-a --from 05.21
timeout 60 sh dev/scarce/console_run.sh --kind probe --question "does gamepilot run pass now" --prediction p --change c -- sv.autostory --console console-a --from 05.21 --retries 0
sh dev/lib/scarce-run.sh run --target sv.autostory/05.21-made-up --kind verification --resource console-a -- gamepilot run sv.autostory --console console-a --from 05.21
sh dev/lib/scarce-run.sh run --target frlg.mail_glitch/01-celadon-setup --kind recording --resource console-b -- sh run/run_checkpoints_on_switch.sh frlg.mail_glitch --from 01-celadon-setup
# the human's override
SCARCE_RUN_HUMAN=1 gamepilot run sv.autostory --console console-a --from 05.21
SCARCE_RUN_HUMAN=1 sh run/run_checkpoints_on_switch.sh frlg.mail_glitch --from 01-celadon-setup
EOF

# The refusal says what to do instead.
verdict "gamepilot run sv.autostory --console console-a --from 05.21" > /dev/null
if grep -q "gamepilot run sv.autostory --console console-a" "$tmp/err" &&
    grep -q "sh dev/lib/scarce-run.sh run --target" "$tmp/err" &&
    grep -q "\.agents/rules/scarce-runs\.md" "$tmp/err"; then
    passed=$((passed + 1))
else
    failed=$((failed + 1))
    echo "FAIL: the refusal does not name the command, the gate and the rule"
fi

# From a subfolder of a checkout, with no SCARCE_RUN_CONF, the hook finds dev/scarce-run.conf.
if git -C "$root" rev-parse --show-toplevel > /dev/null 2>&1; then
    hook_json "$root/dev/scarce" "gamepilot run sv.autostory --console console-a" > "$tmp/in"
    code=0
    env HOME="$tmp/home" SCARCE_RUN_CONF= sh "$hook" < "$tmp/in" > /dev/null 2>&1 || code=$?
    if [ "$code" -eq 2 ]; then
        passed=$((passed + 1))
    else
        failed=$((failed + 1))
        echo "FAIL: the hook does not find dev/scarce-run.conf from a subfolder (exit $code)"
    fi
fi

# .claude/settings.json registers that hook for the Bash tool, and the command it gives refuses.
registered=$(python3 -c 'import json, sys
hooks = json.load(open(sys.argv[1]))["hooks"]["PreToolUse"]
bash = [h for entry in hooks if entry.get("matcher") == "Bash" for h in entry["hooks"]]
print("\n".join(h["command"] for h in bash if h.get("type") == "command"))' "$root/.claude/settings.json")
hook_json "$root" "gamepilot run sv.autostory --console console-a" > "$tmp/in"
code=0
env HOME="$tmp/home" SCARCE_RUN_CONF= CLAUDE_PROJECT_DIR="$root" sh -c "$registered" < "$tmp/in" > /dev/null 2>&1 || code=$?
if [ "$registered" = 'sh "$CLAUDE_PROJECT_DIR/dev/lib/scarce-run-hook.sh"' ] && [ "$code" -eq 2 ]; then
    passed=$((passed + 1))
else
    failed=$((failed + 1))
    echo "FAIL: .claude/settings.json does not register the hook (command: $registered, exit $code)"
fi

echo "test_raw_run_patterns: $passed passed ($refused commands refused, $allowed allowed), $failed failed"
[ "$failed" -eq 0 ]

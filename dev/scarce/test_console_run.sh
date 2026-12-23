#!/bin/sh
# Tests console_run.sh. The first half reads its --dry-run: the gate command it composes for one
# checkpoint, a range, each console (by id, by name, by devices), verification mode and a probe,
# and what it refuses (a probe that could overrun the streak limit, the emulator, --detach). The
# second half starts launches through it with a made-up `gamepilot` first on PATH, which writes a
# run folder and a RESULTS.tsv row as the runner does, and reads the gate's ledger: open, trial,
# close for a pass, then three failures at one step and the fourth launch refused.
# Everything is under a temp folder: the ledger, the runs folder, consoles.json and the plans.
# No real gamepilot, daemon or console is touched.   sh dev/scarce/test_console_run.sh
set -eu

root=$(cd "$(dirname "$0")/../.." && pwd)
script=$root/dev/scarce/console_run.sh
gate=$root/dev/lib/scarce-run.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
passed=0 failed=0

ok() { passed=$((passed + 1)); }
bad() {
    failed=$((failed + 1))
    echo "FAIL: $1"
}

# A made-up machine: two consoles and the emulator, as consoles.json lists them.
mkdir -p "$tmp/config" "$tmp/empty" "$tmp/bin" "$tmp/runs" "$tmp/home"
cat > "$tmp/config/consoles.json" << 'EOF'
{"consoles": [
  {"id": "console-a", "name": "Console A", "backend": "switch", "capture": "0", "serial": "/dev/made-up-board-a"},
  {"id": "console-b", "name": "Console B", "backend": "switch", "capture": "1", "serial": "/dev/made-up-board-b"},
  {"id": "mgba", "name": "mGBA (made up)", "backend": "mgba", "mgba_port": 47810}
]}
EOF

# A made-up program's plan folder. The runner puts a lettered checkpoint before the bare one.
plans=$tmp/made_up_program/plans
mkdir -p "$plans"
for id in cp-04 cp-05 cp-05a cp-06-last-room; do echo '{}' > "$plans/$id.plan.json"; done

# The made-up gamepilot: one attempt of FAKE_CHECKPOINT in FAKE_MODE with the outcome in
# $tmp/next_outcome ("pass", or "fail<TAB>at<TAB>reason"), FAKE_EVENTS_DONE events done.
cat > "$tmp/bin/gamepilot" << 'EOF'
#!/bin/sh
set -eu
echo "$*" >> "$FAKE_DIR/calls"
n=$(wc -l < "$FAKE_DIR/calls" | tr -d ' ')
IFS='	' read -r result at reason < "$FAKE_DIR/next_outcome"
name=2027-01-15-$FAKE_CHECKPOINT-$FAKE_MODE-$n
mkdir -p "$GAMEPILOT_RUNS/$name"
printf '{"run": "%s", "backend": "switch", "started_ms": 0}\n' "$name" > "$GAMEPILOT_RUNS/$name/run.json"
events=""
i=0
while [ "$i" -lt "$FAKE_EVENTS_DONE" ]; do
    events="$events{\"id\": \"e$i\", \"state\": \"done\"}, "
    i=$((i + 1))
done
printf '{"checkpoint": "%s", "events": [%s{"id": "last", "state": "%s"}]}\n' "$FAKE_CHECKPOINT" "$events" \
    "$([ "$result" = pass ] && echo done || echo failed)" > "$GAMEPILOT_RUNS/$name/watch_plan.json"
[ -f "$GAMEPILOT_RUNS/RESULTS.tsv" ] ||
    printf 'time\trun\tcheckpoint\tmode\tresult\tat\treason\n' > "$GAMEPILOT_RUNS/RESULTS.tsv"
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date +%Y-%m-%dT%H:%M:%S)" "$name" "$FAKE_CHECKPOINT" \
    "$FAKE_MODE" "$result" "$at" "$reason" >> "$GAMEPILOT_RUNS/RESULTS.tsv"
echo "[Run] $GAMEPILOT_RUNS/$name: $result $FAKE_CHECKPOINT"
[ "$result" = pass ]
EOF
chmod +x "$tmp/bin/gamepilot"

# The wrapper and the gate in the made-up machine. The config is the repo's, so the ledger is
# where it says: under XDG_STATE_HOME, here the temp folder. What a case changes: config_dir,
# conf, and for the made-up gamepilot checkpoint, mode and events_done.
# Copy the repo config with G6 off so the made-up program exercises G1-G5.
cp "$root/dev/scarce-run.conf" "$tmp/scarce-run.conf"
printf '\nSCARCE_BRIEF_DIR=""\n' >> "$tmp/scarce-run.conf"
config_dir=$tmp/config conf=$tmp/scarce-run.conf checkpoint=cp-04 mode=testing events_done=0
wrapper() {
    env -u GAMEPILOT_BIN -u SCARCE_RUN_HUMAN -u SCARCE_SESSION HOME="$tmp/home" \
        XDG_STATE_HOME="$tmp/state" GAMEPILOT_CONFIG="$config_dir" GAMEPILOT_RUNS="$tmp/runs" \
        SCARCE_RUN_CONF="$conf" FAKE_DIR="$tmp" FAKE_CHECKPOINT="$checkpoint" FAKE_MODE="$mode" \
        FAKE_EVENTS_DONE="$events_done" PATH="$tmp/bin:$PATH" sh "$script" "$@"
}
gate_alone() {
    env -u SCARCE_RUN_HUMAN -u SCARCE_SESSION HOME="$tmp/home" XDG_STATE_HOME="$tmp/state" \
        SCARCE_RUN_CONF="$conf" sh "$gate" "$@"
}
ledger=$tmp/state/agent-harness/GamePilot/scarce-runs.tsv

# The dry run prints exactly this gate command (after "sh <gate> run ").
dry() { # name, expected, wrapper arguments...
    name=$1 want="sh $gate run $2"
    shift 2
    code=0
    got=$(wrapper --dry-run "$@" 2> "$tmp/err") || code=$?
    if [ "$code" -eq 0 ] && [ "$got" = "$want" ]; then
        ok
    else
        bad "$name: exit $code
  want: $want
  got:  $got $(cat "$tmp/err")"
    fi
}

# The wrapper exits with this code and says this.
refuses() { # name, exit code, text of the message, wrapper arguments...
    name=$1 want_code=$2 text=$3
    shift 3
    code=0
    wrapper --dry-run "$@" > "$tmp/out" 2> "$tmp/err" || code=$?
    if [ "$code" -eq "$want_code" ] && [ ! -s "$tmp/out" ] && grep -q -- "$text" "$tmp/err"; then
        ok
    else
        bad "$name: exit $code, want $want_code with '$text': $(cat "$tmp/out" "$tmp/err")"
    fi
}

# --- targets ---
dry "one checkpoint" \
    "--target made_up_program/cp-04 --kind baseline --resource console-a -- gamepilot run $plans --console console-a --from cp-04 --to cp-04" \
    --kind baseline -- "$plans" --console console-a --from cp-04 --to cp-04
dry "--from alone is that checkpoint" \
    "--target made_up_program/cp-05 --kind baseline --resource console-a -- gamepilot run $plans --console console-a --from cp-05" \
    --kind baseline -- "$plans" --console console-a --from cp-05
dry "a range, in the runner's order" \
    "--target made_up_program/cp-04 --target made_up_program/cp-05a --target made_up_program/cp-05 --target made_up_program/cp-06-last-room --kind baseline --resource console-a -- gamepilot run $plans --console console-a --from cp-04 --to cp-06" \
    --kind baseline -- "$plans" --console console-a --from cp-04 --to cp-06
dry "--to alone runs from the first" \
    "--target made_up_program/cp-04 --target made_up_program/cp-05a --kind baseline --resource console-a -- gamepilot run --plan-dir $plans --console console-a --to cp-05a" \
    --kind baseline -- --plan-dir "$plans" --console console-a --to cp-05a
dry "no range: the program" \
    "--target made_up_program --kind recording --resource console-a -- gamepilot run $plans --console console-a" \
    --kind recording -- "$plans" --console console-a
dry "a pre-flight is its own target" \
    "--target made_up_program/cp-05:preflight --kind baseline --resource console-a -- gamepilot run $plans --console console-a --from cp-05 --to cp-06 --preflight" \
    --kind baseline -- "$plans" --console console-a --from cp-05 --to cp-06 --preflight
dry "a range that cannot be listed: its bounds" \
    "--target no_such.program/x1 --target no_such.program/x9 --kind baseline --resource console-a -- gamepilot run no_such.program --console console-a --from x1 --to x9" \
    --kind baseline -- no_such.program --console console-a --from x1 --to x9
if grep -q "could not list x1..x9" "$tmp/err"; then ok; else bad "no note for a range that cannot be listed"; fi

# A registered program: its checkpoints come from its guide page. The ids are read here from the
# page of the program AGENTS.md names, so a renamed checkpoint does not fail this test.
page=$root/docs/guide/frlg/mail_glitch.md
ids=$(sed -n '/^<!-- generated:checkpoints/,/^<!-- \/generated -->/p' "$page" | sed -n 's/^| \([0-9][^ |]*\) |.*/\1/p')
first=$(echo "$ids" | sed -n 1p) second=$(echo "$ids" | sed -n 2p) third=$(echo "$ids" | sed -n 3p)
if [ -n "$third" ]; then
    dry "a program's range from its guide page" \
        "--target frlg.mail_glitch/$first --target frlg.mail_glitch/$second --target frlg.mail_glitch/$third --kind baseline --resource console-b -- gamepilot run frlg.mail_glitch --console console-b --from $first --to $third" \
        --kind baseline -- frlg.mail_glitch --console console-b --from "$first" --to "$third"
    dry "the program part alone, a bound by its leading part" \
        "--target frlg.mail_glitch/$second --kind baseline --resource console-b -- gamepilot run --console console-b --program mail_glitch --from ${second%%-*}" \
        --kind baseline -- --console console-b --program mail_glitch --from "${second%%-*}"
else
    bad "no checkpoints table found in $page"
fi

# --- the console ---
dry "console B by its name" \
    "--target made_up_program/cp-04 --kind baseline --resource console-b -- gamepilot run $plans --console 'Console B' --from cp-04" \
    --kind baseline -- "$plans" --console "Console B" --from cp-04
dry "console A by its short name" \
    "--target made_up_program/cp-04 --kind baseline --resource console-a -- gamepilot run $plans --console a --from cp-04" \
    --kind baseline -- "$plans" --console a --from cp-04
dry "console B by its devices" \
    "--target made_up_program/cp-04 --kind baseline --resource console-b -- gamepilot run $plans --from cp-04 --backend switch --serial /dev/made-up-board-b --capture 1" \
    --kind baseline -- "$plans" --from cp-04 --backend switch --serial /dev/made-up-board-b --capture 1
dry "console A by its devices" \
    "--target made_up_program/cp-04 --kind baseline --resource console-a -- gamepilot run $plans --from cp-04 --backend switch --capture 0 --serial /dev/made-up-board-a" \
    --kind baseline -- "$plans" --from cp-04 --backend switch --capture 0 --serial /dev/made-up-board-a
config_dir=$tmp/empty
dry "no consoles.json: the name as typed" \
    "--target made_up_program/cp-04 --kind baseline --resource console-b -- gamepilot run $plans --console B --from cp-04" \
    --kind baseline -- "$plans" --console B --from cp-04
config_dir=$tmp/config
dry "devices of no listed console, named with --resource" \
    "--target made_up_program/cp-04 --kind baseline --resource console-b -- gamepilot run $plans --from cp-04 --backend switch --serial /dev/made-up-other --capture 1" \
    --kind baseline --resource console-b -- "$plans" --from cp-04 --backend switch --serial /dev/made-up-other --capture 1
refuses "devices of no listed console" 4 "--resource console-a|console-b" \
    --kind baseline -- "$plans" --from cp-04 --backend switch --serial /dev/made-up-other --capture 1

# --backend switch with no devices: the only Switch console listed, else --resource says which.
mkdir -p "$tmp/one_console"
cat > "$tmp/one_console/consoles.json" << 'EOF'
{"consoles": [
  {"id": "console-b", "name": "Console B", "backend": "switch", "capture": "1", "serial": "/dev/made-up-board-b"},
  {"id": "mgba", "name": "mGBA (made up)", "backend": "mgba", "mgba_port": 47810}
]}
EOF
config_dir=$tmp/one_console
dry "--backend switch where one Switch console is listed" \
    "--target made_up_program/cp-04 --kind baseline --resource console-b -- gamepilot run $plans --backend switch --from cp-04" \
    --kind baseline -- "$plans" --backend switch --from cp-04
dry "--backend=switch where one Switch console is listed" \
    "--target made_up_program/cp-04 --kind baseline --resource console-b -- gamepilot run $plans --from cp-04 --backend=switch" \
    --kind baseline -- "$plans" --from cp-04 --backend=switch
config_dir=$tmp/config
refuses "--backend switch where two Switch consoles are listed" 4 "does not list exactly one Switch console" \
    --kind baseline -- "$plans" --backend switch --from cp-04
if grep -q -- "--resource console-a|console-b" "$tmp/err"; then ok; else bad "no fix for --backend switch with two consoles"; fi
dry "--backend switch, named with --resource" \
    "--target made_up_program/cp-04 --kind baseline --resource console-a -- gamepilot run $plans --backend switch --from cp-04" \
    --kind baseline --resource console-a -- "$plans" --backend switch --from cp-04
config_dir=$tmp/empty
refuses "--backend switch with no consoles.json" 4 "does not list exactly one Switch console" \
    --kind baseline -- "$plans" --backend switch --from cp-04
config_dir=$tmp/config

# --- the kind, the gate's fields, the runs folder ---
dry "verification mode is kind verification" \
    "--target made_up_program/cp-04 --kind verification --resource console-a -- gamepilot run $plans --console console-a --from cp-04 --mode verification" \
    -- "$plans" --console console-a --from cp-04 --mode verification
dry "a given kind stays" \
    "--target made_up_program/cp-04 --kind recording --resource console-a -- gamepilot run $plans --console console-a --from cp-04 --mode verification" \
    --kind recording -- "$plans" --console console-a --from cp-04 --mode verification
refuses "testing mode needs a kind" 4 "--kind is required" -- "$plans" --console console-a --from cp-04
dry "a probe's fields, quoted" \
    "--target made_up_program/cp-04 --kind probe --resource console-a --question 'does the door open?' --prediction 'it opens' --change 'wait 2 s' --measure 3 -- gamepilot run $plans --console console-a --from cp-04 --retries 0" \
    --kind probe --question "does the door open?" --prediction "it opens" --change "wait 2 s" --measure 3 \
    -- "$plans" --console console-a --from cp-04 --retries 0
code=0
got=$(wrapper --dry-run --kind baseline -- "$plans" --console console-a --from cp-04 --runs-dir "$tmp/other runs") || code=$?
case $got in
"GAMEPILOT_RUNS='$tmp/other runs' sh $gate run --target made_up_program/cp-04 "*) ok ;;
*) bad "--runs-dir is not exported as GAMEPILOT_RUNS: exit $code: $got" ;;
esac

# --- the limit on a probe's trials ---
probe="--kind probe --question q --prediction p --change c"
# shellcheck disable=SC2086
{
    refuses "a probe with no --retries" 3 "Fix: --retries 0" $probe -- "$plans" --console console-a --from cp-04
    refuses "a probe of 4 attempts" 3 "4 failing trials" $probe -- "$plans" --console console-a --from cp-04 --retries 3
    refuses "a probe of 2 runs x 2 attempts" 3 "over the streak limit of 3" \
        $probe -- "$plans" --console console-a --from cp-04 --runs 2 --retries 1
    refuses "a verification-mode probe of 3 runs x 2 attempts" 3 "6 failing trials" \
        $probe -- "$plans" --console console-a --from cp-04 --mode verification --retries 1
    dry "a probe of 3 attempts is within the limit" \
        "--target made_up_program/cp-04 --kind probe --resource console-a --question q --prediction p --change c -- gamepilot run $plans --console console-a --from cp-04 --retries 2" \
        $probe -- "$plans" --console console-a --from cp-04 --retries 2
    dry "a verification-mode probe of 3 runs x 1 attempt is within the limit" \
        "--target made_up_program/cp-04 --kind probe --resource console-a --question q --prediction p --change c -- gamepilot run $plans --console console-a --from cp-04 --mode verification --retries 0" \
        $probe -- "$plans" --console console-a --from cp-04 --mode verification --retries 0
    echo "SCARCE_STREAK_LIMIT=5" > "$tmp/five.conf"
    conf=$tmp/five.conf
    dry "the limit is the config's" \
        "--target made_up_program/cp-04 --kind probe --resource console-a --question q --prediction p --change c -- gamepilot run $plans --console console-a --from cp-04 --retries 3" \
        $probe -- "$plans" --console console-a --from cp-04 --retries 3
    conf=$tmp/scarce-run.conf
}
dry "a baseline is not limited" \
    "--target made_up_program/cp-04 --kind baseline --resource console-a -- gamepilot run $plans --console console-a --from cp-04" \
    --kind baseline -- "$plans" --console console-a --from cp-04

for names in console-a,console-b b,a "Console B,mgba,a"; do
    quoted=$names
    case $names in *" "*) quoted="'$names'" ;; esac
    dry "a run on several consoles ($names)" \
        "--target made_up_program --kind baseline --resource console-a,console-b -- gamepilot run $plans --consoles $quoted" \
        --kind baseline -- "$plans" --consoles "$names"
done

# --- not a console run, or not supported ---
refuses "the emulator by name" 4 "is the emulator" --kind baseline -- "$plans" --console mgba --from cp-04
refuses "the default backend" 4 "names no console" --kind baseline -- "$plans" --from cp-04
refuses "the emulator by flag" 4 "names no console" --kind baseline -- "$plans" --backend mgba --from cp-04
refuses "a replay dry run" 4 "names no console" \
    --kind baseline -- "$plans" --backend switch --replay made-up.mkv --from cp-04
refuses "--detach" 4 "background task" --kind baseline -- "$plans" --console console-a --from cp-04 --detach
refuses "only emulators by --consoles" 4 "only the emulator" --kind baseline -- "$plans" --consoles mgba,mgba-2
refuses "--plan" 4 "not supported here" --kind baseline -- --plan "$plans/cp-04.plan.json" --console console-a
refuses "a sequence file" 4 "not supported here" --kind baseline -- made-up.sequence.json --console console-a
refuses "the command after --" 4 "not the command" --kind baseline -- gamepilot run "$plans" --console console-a
refuses "no --" 4 "go after --" --kind baseline
refuses "an option it does not have" 4 "unknown option" --kind baseline --target x -- "$plans" --console console-a

if [ ! -e "$tmp/calls" ] && [ ! -e "$ledger" ]; then ok; else bad "a dry run started the command or wrote the ledger"; fi

# --- launches, with the made-up gamepilot ---
# The events of a launch in the ledger, in order, as "event:target:kind-or-result:at:measure".
launch_events() { # the launch's place among the ledger's launches, 1 the first
    awk -F '\t' -v nth="$1" 'NR > 1 { if (!($3 in seen)) seen[$3] = ++count
        if (seen[$3] == nth) printf "%s:%s:%s:%s:%s ", $2, $5, ($2 == "open" ? $6 : $7), $8, $9 }' "$ledger"
}
launch() { # name, expected exit, wrapper arguments...
    name=$1 want_code=$2
    shift 2
    code=0
    wrapper "$@" > "$tmp/out" 2> "$tmp/err" || code=$?
    if [ "$code" -eq "$want_code" ]; then ok; else bad "$name: exit $code, want $want_code: $(cat "$tmp/out" "$tmp/err")"; fi
}
calls() { if [ -f "$tmp/calls" ]; then wc -l < "$tmp/calls" | tr -d ' '; else echo 0; fi; }

echo pass > "$tmp/next_outcome"
checkpoint=cp-04 events_done=3
launch "a passing launch" 0 --kind baseline -- "$plans" --console console-a --from cp-04
want="open:made_up_program/cp-04:baseline:: trial:made_up_program/cp-04:pass::4 close:::: "
got=$(launch_events 1)
if [ "$got" = "$want" ]; then ok; else bad "the pass in the ledger: $got"; fi
if [ "$(awk -F '\t' 'NR == 2 { print $4 }' "$ledger")" = console-a ]; then ok; else bad "the launch's resource is not console-a"; fi
if [ "$(sed -n 1p "$tmp/calls")" = "run $plans --console console-a --from cp-04" ]; then
    ok
else
    bad "the command was not gamepilot run with the arguments given: $(cat "$tmp/calls")"
fi
if grep -q "^log: $tmp/state/agent-harness/GamePilot/logs/" "$tmp/out"; then ok; else bad "the verdict names no log under the state folder: $(cat "$tmp/out")"; fi

# An open launch on a console holds it: another target on that console waits, the other console runs.
held=$(gate_alone open --target other_program/x --kind recording --resource console-b)
checkpoint=cp-06-last-room events_done=1
launch "a busy console" 3 --kind baseline -- "$plans" --console "Console B" --from cp-06
if grep -q "G5" "$tmp/err" && [ "$(calls)" -eq 1 ]; then ok; else bad "a busy console did not refuse with G5: $(cat "$tmp/err")"; fi
launch "the other console is free" 0 --kind baseline -- "$plans" --console a --from cp-06
gate_alone close "$held" --exit 0 > /dev/null 2>&1

# Three probes fail at one step, each at another place in the plan: the fourth is refused.
before=$(calls)
checkpoint=cp-05 events_done=6
for place in 7 8 9; do
    printf 'fail\t#%s push_door\tno_fade: no fade within 3000 ms\n' "$place" > "$tmp/next_outcome"
    # shellcheck disable=SC2086
    launch "failing probe at #$place" 10 $probe -- "$plans" --console console-a --from cp-05 --retries 0
done
want="open:made_up_program/cp-05:probe:: trial:made_up_program/cp-05:fail:push_door:6 close:::: "
for nth in 4 5 6; do
    got=$(launch_events "$nth")
    if [ "$got" = "$want" ]; then ok; else bad "failing probe $nth in the ledger: $got"; fi
done
lines=$(wc -l < "$ledger")
# shellcheck disable=SC2086
launch "the fourth launch" 3 $probe -- "$plans" --console console-a --from cp-05 --retries 0
if grep -q "G2" "$tmp/err" && grep -q "replan" "$tmp/err"; then ok; else bad "the refusal is not G2 with its fix: $(cat "$tmp/err")"; fi
if [ "$(calls)" -eq $((before + 3)) ] && [ "$(wc -l < "$ledger")" -eq "$lines" ]; then
    ok
else
    bad "the refused launch ran the command or wrote the ledger"
fi
# The stop is the checkpoint's own: the one beside it still runs.
echo pass > "$tmp/next_outcome"
checkpoint=cp-04 events_done=3
launch "another checkpoint after the stop" 0 --kind baseline -- "$plans" --console console-a --from cp-04

# A part of a checkpoint that passes (--from-event) is on record beside the checkpoint, not as its pass.
mode=from-event
launch "a passing part of a checkpoint" 0 --kind baseline -- "$plans" --console console-a --from cp-04 --from-event 2
mode=testing
got=$(awk -F '\t' '$2 == "trial" { last = $5 ":" $7 ":" $9 } END { print last }' "$ledger")
if [ "$got" = "made_up_program/cp-04:part:pass:4" ]; then ok; else bad "a passing part in the ledger: $got"; fi

# A launch whose command writes no row is aborted, not passed.
cat > "$tmp/bin/gamepilot" << 'EOF'
#!/bin/sh
echo "gamepilot: made-up error before any run" >&2
exit 2
EOF
launch "a launch that wrote no row" 1 --kind baseline -- "$plans" --console console-a --from cp-06
got=$(awk -F '\t' '$2 == "trial" { last = $5 ":" $7 ":" $15 } END { print last }' "$ledger")
case $got in
"made_up_program/cp-06-last-room:aborted:"*"no row"*) ok ;;
*) bad "no row is not an aborted trial: $got" ;;
esac

# Nothing was written outside the temp folder's state and runs.
if [ -z "$(find "$tmp/home" -type f)" ]; then ok; else bad "files under the made-up home: $(find "$tmp/home" -type f)"; fi

# A launch on two consoles waits for either, holds both, and verifies for each and for the two.
says() { # name, expected exit, gate arguments...
    name=$1 want_code=$2
    shift 2
    code=0
    gate_alone "$@" > "$tmp/out" 2> "$tmp/err" || code=$?
    if [ "$code" -eq "$want_code" ]; then ok; else bad "$name: exit $code, want $want_code: $(cat "$tmp/out" "$tmp/err")"; fi
}
both="--target other_program/two --kind recording --resource console-a,console-b"
for console in console-a console-b; do
    held=$(gate_alone open --target other_program/x --kind recording --resource "$console")
    # shellcheck disable=SC2086
    says "two consoles while $console is busy" 3 check $both
    SCARCE_RUN_ID=$held says "a launch on $console alone is not on both" 3 verify --resource console-a,console-b
    gate_alone close "$held" --exit 0 > /dev/null 2>&1
done
# shellcheck disable=SC2086
held=$(gate_alone open $both)
for console in console-a console-b; do
    says "$console while a launch holds both" 3 check --target other_program/x --kind recording --resource "$console"
    if grep -q "G5" "$tmp/err"; then ok; else bad "$console was not refused with G5: $(cat "$tmp/err")"; fi
done
says "another resource beside them" 0 check --target other_program/x --kind recording --resource console-ab
for asked in console-a console-b console-a,console-b console-b,console-a; do
    SCARCE_RUN_ID=$held says "verify $asked in the launch on both" 0 verify --resource "$asked"
done
for asked in console console-c console-a,console-c; do
    SCARCE_RUN_ID=$held says "verify $asked in the launch on both" 3 verify --resource "$asked"
done
says "an empty name in the resource" 4 verify --resource console-a,,console-b
gate_alone close "$held" --exit 0 > /dev/null 2>&1

echo "test_console_run: $passed passed, $failed failed"
[ "$failed" -eq 0 ]

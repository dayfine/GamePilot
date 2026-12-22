#!/bin/sh
# Starts a program run on a Switch console through the scarce-run gate: the one supported way for
# an agent to start one (.agents/rules/scarce-runs.md). It takes the gate's fields and the
# arguments of `gamepilot run`, works out the gate's targets and resource from them, and starts
# `sh dev/lib/scarce-run.sh run ... -- gamepilot run ...`, which checks the gate, waits on the run
# and prints a short verdict. Start it as a background task and read only the verdict.
#
#   sh dev/scarce/console_run.sh --kind probe|baseline|verification|recording \
#       [--question TEXT --prediction TEXT --change TEXT] [--measure N] [--resource NAME] \
#       [--dry-run] -- PROGRAM|PLAN_FOLDER --console ID [--from ID] [--to ID] [gamepilot run flags]
#
#   --kind      why the run exists. A probe tests one hypothesis and needs --question, --prediction
#               and --change. Left out, it is verification when the run has --mode verification.
#   --measure   the graded number of a run with one trial, when the run folder records none.
#   --resource  the console, when the run's flags do not say which one it is (see below).
#   --dry-run   print the gate command this would start, and start nothing.
#
# What it works out from the arguments of `gamepilot run`:
#
#   targets   one per checkpoint of --from..--to, named PROGRAM/CHECKPOINT (frlg.mail_glitch/
#             01-celadon-setup). --from alone is that checkpoint; --to alone runs from the first.
#             With neither, the one target is the program. The checkpoints and their order come
#             from the program's guide page (docs/guide/<game>/<program>.md, its generated
#             checkpoints table, which CI keeps equal to the plans), or for a plan folder from its
#             *.plan.json files in the runner's order (Checkpoint_order: a lettered part, cp-05a,
#             before cp-05); a bound may be an id's leading part (05.21 for 05.21-atticus). When
#             the range cannot be listed (a program with no page, an id that is not in the table),
#             the targets are the two bounds as typed, and it says so. A --preflight run reads the
#             save and tries no checkpoint, so its one target is PROGRAM/FROM:preflight. What each
#             target's trials are is in dev/scarce/console_run_trials.py.
#   resource  the console's id in consoles.json ($GAMEPILOT_CONFIG, as Console_config finds it):
#             the one --console names (console-a, a, "Console A"), or the one whose serial port
#             and capture device are the run's --serial and --capture, or for --backend switch
#             with no devices the only Switch console listed. With no consoles.json a name
#             becomes console-<name>. For --consoles A,B the launch is on every one of them
#             (console-a,console-b), so it waits for each and holds each. Devices that match no console, and --backend switch where
#             several Switch consoles are listed, need --resource.
#   kind      verification for --mode verification, when --kind is not given.
#
# It refuses, before the gate is asked:
#
#   - a probe that can fail more than SCARCE_STREAK_LIMIT times in a row on one checkpoint in one
#     launch. A checkpoint runs --runs times (1 in testing, 3 in verification), each run up to
#     --retries + 1 attempts, and every attempt is a trial (--max-rounds adds none: a round that
#     is out of attempts ends the run). Without --retries the plan's own retries apply, so a probe
#     must give it: --retries 0 is one attempt.
#   - a run that is not on a console (the emulator, a --replay dry run): start it directly.
#   - --detach (the gate must wait on the run), and what it cannot name targets for:
#     --plan, --resume, a sequence file. Those go to the gate itself, with their
#     targets and resource stated: sh dev/lib/scarce-run.sh run --target ... --resource ... -- CMD.
#
# gamepilot checks too, for an agent of any CLI: `gamepilot run` (and --detach, the old
# checkpoints forms, sequences) and `gamepilot queue` on a Switch ask
# `sh dev/lib/scarce-run.sh verify --resource CONSOLE` before they touch it, and stop when the
# gate refuses: the run must be inside an open launch on that console (the SCARCE_RUN_ID this
# script's gate gives it). A person's run is not asked: SCARCE_RUN_HUMAN=1, or a terminal on stdin
# (an agent's shell has none). When the script cannot be asked (a build outside the repo, no sh)
# the run goes on and says so. The rule and the resource names are in src/core/scarce_gate
# (Scarce_gate), the question in src/core/scarce_verify (Scarce_verify).
#
# The hub (`gamepilot ui`) marks a run as a person's only when the request comes from its own page,
# which sends back the token the hub wrote into it (header X-Gamepilot-Person). Any other request
# that starts a run (POST /api/runs, /api/sequences, /api/sequences/ID/resume) is an agent's: the
# hub asks the gate first and answers 403 with the reason when it refuses. An agent inside a gate
# launch passes its id: run ... -- sh -c 'curl -H "X-Scarce-Run-Id: $SCARCE_RUN_ID" ...'.
#
# Environment: GAMEPILOT_BIN, the gamepilot command (gamepilot on PATH when not set);
# GAMEPILOT_CONFIG, the folder of consoles.json. --runs-dir DIR in the run's arguments is exported
# as GAMEPILOT_RUNS, as the command does, so the gate's result reader finds the run's records.
#
# Exit: the gate's (0 every trial passed, 10 a trial failed, 1 one was aborted, 3 refused), 3 for
# the probe limit, 4 for a usage error.
set -eu

REFUSED=3
USAGE=4
TAB=$(printf '\t')
root=$(cd "$(dirname "$0")/../.." && pwd)
gate=$root/dev/lib/scarce-run.sh
gate_form="sh dev/lib/scarce-run.sh run --target T --resource console-a|console-b --kind K -- COMMAND"

die() { # message [, exit code]
    echo "console_run: $1" >&2
    exit "${2:-$USAGE}"
}

usage() { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; }

kind="" question="" prediction="" change="" measure="" resource="" dry_run="" after_dashes=""
while [ $# -gt 0 ]; do
    case $1 in
    --kind | --question | --prediction | --change | --measure | --resource)
        [ $# -ge 2 ] || die "$1 needs a value"
        case $1 in
        --kind) kind=$2 ;;
        --question) question=$2 ;;
        --prediction) prediction=$2 ;;
        --change) change=$2 ;;
        --measure) measure=$2 ;;
        --resource) resource=$2 ;;
        esac
        shift 2
        ;;
    --dry-run) dry_run=1; shift ;;
    -h | --help) usage; exit 0 ;;
    --) after_dashes=1; shift; break ;;
    *) die "unknown option $1: the arguments of gamepilot run go after --" ;;
    esac
done
[ -n "$after_dashes" ] && [ $# -gt 0 ] || die "the arguments of gamepilot run go after --"
case $1 in
gamepilot | gamepilot.exe | */gamepilot | */gamepilot.exe | run)
    die "after -- give the arguments of gamepilot run, not the command: GAMEPILOT_BIN names the command"
    ;;
esac

# The run's arguments, read as gamepilot reads them: the target is --program or --plan-dir
# anywhere, else the first argument; a flag given twice keeps its last value.
target="" plan_dir_flag="" from="" to="" mode="" runs="" retries="" console="" consoles="" serial="" capture=""
backend=mgba replay="" runs_dir="" preflight="" unsupported="" want="" first=1
for a in "$@"; do
    if [ -n "$want" ]; then
        case $want in
        --program) target=$a plan_dir_flag="" ;;
        --plan-dir) target=$a plan_dir_flag=1 ;;
        --from) from=$a ;;
        --to) to=$a ;;
        --mode) mode=$a ;;
        --runs) runs=$a ;;
        --retries) retries=$a ;;
        --console) console=$a ;;
        --consoles) consoles=$a ;;
        --serial) serial=$a ;;
        --capture) capture=$a ;;
        --backend) backend=$a ;;
        --replay) replay=$a ;;
        --runs-dir) runs_dir=$a ;;
        esac
        want="" first=""
        continue
    fi
    case $a in
    --program | --plan-dir | --from | --to | --mode | --runs | --retries | --console | --consoles | --serial | \
        --capture | --backend | --replay | --runs-dir) want=$a ;;
    --backend=*) backend=${a#--backend=} ;;
    --consoles=*) consoles=${a#--consoles=} ;;
    --plan | --resume | --detach) unsupported=$a ;;
    --preflight) preflight=1 ;;
    -*) ;;
    *) [ -z "$first" ] || target=$a ;;
    esac
    first=""
done
[ -z "$want" ] || die "$want needs a value"
case $target in *.sequence.json) unsupported="a sequence file" ;; esac
case $unsupported in
"") ;;
--detach)
    die "--detach returns before the run ends, so the gate would record nothing: leave it out and start this script as a background task"
    ;;
*) die "$unsupported is not supported here. Start it through the gate with its targets and resource stated: $gate_form" ;;
esac
[ -n "$target" ] || die "a program id or a plan folder is required, first or as --program ID or --plan-dir DIR"
for n in "$runs" "$retries"; do
    case $n in *[!0-9]*) die "--runs and --retries take whole numbers, got '$n'" ;; esac
done
[ -f "$gate" ] || die "no $gate: this checkout has no scarce-run gate"

# The console in consoles.json: "ID BACKEND" for the one a name ($2) or a serial port and capture
# device ($3, $4) pick, as Console_name and Console_config.match_by_flags pick it, or with none
# of the three for the only Switch console; nothing when there is no file or no single match.
configured_console() {
    python3 -c '
import json, sys
path, name, serial, capture = sys.argv[1:5]
try:
    consoles = json.load(open(path))["consoles"]
except Exception:
    sys.exit(0)
ident = lambda c: str(c.get("id", ""))
low = name.lower()
forms = [
    lambda c: ident(c) == name,
    lambda c: ident(c).lower() == low,
    lambda c: ident(c).lower() == "console-" + low,
    lambda c: str(c.get("name", "")).lower() == low,
]
if not name:
    forms = [lambda c: c.get("backend") == "switch" and (not (serial and capture) or (
        c.get("capture") == capture and (c.get("serial") or "") == serial))]
for form in forms:
    hits = [c for c in consoles if form(c)]
    if hits:
        if len(hits) == 1:
            print(ident(hits[0]), hits[0].get("backend", ""))
        break
' "$1" "$2" "$3" "$4" 2>/dev/null || true
}

not_console="is not a run on a console, so it is not gated: start it without this script"
config_dir=${GAMEPILOT_CONFIG:-}
[ -n "$config_dir" ] || config_dir=${HOME:-.}/.local/share/gamepilot/config

# Prints the id of the console a name picks; nothing for the emulator.
named_console() {
    found=$(configured_console "$config_dir/consoles.json" "$1" "" "")
    if [ -n "$found" ]; then
        [ "${found#* }" = mgba ] || echo "${found%% *}"
        return
    fi
    # No consoles.json, or none of that name: the name as typed, as console-<name>.
    spelled=$(printf '%s' "$1" | tr '[:upper:] ' '[:lower:]-')
    case $spelled in
    mgba*) ;;
    console-*) echo "$spelled" ;;
    *) echo "console-$spelled" ;;
    esac
}

if [ -n "$console" ]; then
    console_id=$(named_console "$console")
    [ -n "$console_id" ] || die "console $console is the emulator: this $not_console"
elif [ -n "$consoles" ]; then
    # Sorted, each once: the resource Scarce_gate asks for.
    console_id=$(printf '%s\n' "$consoles" | tr ',' '\n' | while read -r name; do
        named_console "$name"
    done | LC_ALL=C sort -u | paste -s -d , -)
    [ -n "$console_id" ] || die "--consoles $consoles names only the emulator: this $not_console"
elif [ "$backend" = switch ] && [ -z "$replay" ]; then
    # By its devices; with none on the command line, the only Switch console there is.
    found=$(configured_console "$config_dir/consoles.json" "" "$serial" "$capture")
    console_id=${found%% *}
    unknown="no console in $config_dir/consoles.json has this --serial and --capture"
    [ -n "$serial" ] && [ -n "$capture" ] ||
        unknown="--backend switch names no console, and $config_dir/consoles.json does not list exactly one Switch console"
    [ -n "$console_id" ] || [ -n "$resource" ] ||
        die "$unknown, so the gate cannot tell which console this run is on. Fix: name it in the run with --console ID (in place of --backend, --serial and --capture), or here with --resource console-a|console-b"
else
    die "this run names no console (no --console ID and no --backend switch). An emulator run or a --replay dry run $not_console. For a console run, add --console ID"
fi
[ -n "$resource" ] || resource=$console_id
case $resource in "" | *[[:space:]]*) die "--resource must be one word without blanks: '$resource'" ;; esac

if [ -z "$kind" ]; then
    [ "$mode" = verification ] ||
        die "--kind is required: probe (one hypothesis, with --question, --prediction and --change), baseline, verification or recording"
    kind=verification
fi

# The limit the gate reads, from the config it reads.
conf=${SCARCE_RUN_CONF:-$root/dev/scarce-run.conf}
limit=$(
    SCARCE_REPO_ROOT=$root
    # shellcheck disable=SC1090
    [ ! -f "$conf" ] || . "$conf" > /dev/null 2>&1
    echo "${SCARCE_STREAK_LIMIT:-3}"
) || limit=3
case $limit in "" | *[!0-9]*) limit=3 ;; esac
if [ "$kind" = probe ] && [ -z "$preflight" ]; then
    per_checkpoint=${runs:-1}
    [ -n "$runs" ] || [ "$mode" != verification ] || per_checkpoint=3
    fix="Fix: --retries 0 is one attempt a run; keep --runs x (--retries + 1) at $limit or under"
    [ -n "$retries" ] ||
        die "refused: a probe says how many attempts it may make. Without --retries the plan's own retries apply, and one launch could fail more than $limit times at one step (SCARCE_STREAK_LIMIT) before the gate sees it. $fix" "$REFUSED"
    # Without leading zeros, which the shell's arithmetic would read as octal.
    per_checkpoint=$(printf '%s' "$per_checkpoint" | sed 's/^0*\(.\)/\1/')
    attempts=$(($(printf '%s' "$retries" | sed 's/^0*\(.\)/\1/') + 1))
    most=$((per_checkpoint * attempts))
    [ "$most" -le "$limit" ] ||
        die "refused: this probe could record $most failing trials on one checkpoint ($per_checkpoint runs x $attempts attempts), over the streak limit of $limit (SCARCE_STREAK_LIMIT). $fix" "$REFUSED"
fi

# A plan folder's checkpoint ids in the runner's order (Plan_folder.checkpoint_ids).
plan_folder_ids() {
    for f in "$1"/*.plan.json; do
        [ -f "$f" ] || continue
        f=${f##*/}
        echo "${f%.plan.json}"
    done | awk '{
        base = $0; part = "~"
        if (match($0, /[0-9][a-z]+$/)) { base = substr($0, 1, RSTART); part = substr($0, RSTART + 1) }
        printf "%s\t%s\t%s\n", base, part, $0
    }' | LC_ALL=C sort -t "$TAB" -k 1,1 -k 2,2 | cut -f 3
}

# A guide page's checkpoint ids: the first column of its generated checkpoints tables.
guide_page_ids() {
    awk -F ' *[|] *' '
        /^<!-- generated:checkpoints/ { on = 1; next }
        /^<!-- \/generated -->/ { on = 0 }
        on && /^\| / && $2 != "Checkpoint" && $2 !~ /^[-:]+$/ { print $2 }' "$1"
}

# The id a bound names among $ids: itself, or the one id that starts with it and a dash
# (Plan_folder.resolve); nothing when none or several do.
resolve() {
    printf '%s\n' "$ids" | awk -v want="$1" '
        $0 == want { exact = 1 }
        index($0, want "-") == 1 { n++; named = $0 }
        END { if (exact) print want; else if (n == 1) print named }'
}

case $target in
*/* | *\\*) plan_dir_flag=1 ;;
esac
if [ -n "$plan_dir_flag" ]; then
    # Named for its folder, or for the program folder around a folder called plans.
    name=$(basename "$target")
    [ "$name" != plans ] || name=$(basename "$(dirname "$target")")
    ids=$(plan_folder_ids "$target")
    listed_in=$target
else
    name=$target
    case $name in
    *.*) ;;
    *)
        # The program part alone names its game when one game has a page for it.
        pages=0 page=""
        for p in "$root"/docs/guide/*/"$name".md; do
            [ -f "$p" ] || continue
            pages=$((pages + 1)) page=$p
        done
        [ "$pages" -ne 1 ] || name=$(basename "$(dirname "$page")").$name
        ;;
    esac
    listed_in=$root/docs/guide/${name%%.*}/${name#*.}.md
    ids=""
    [ ! -f "$listed_in" ] || ids=$(guide_page_ids "$listed_in")
fi

# --from alone is that checkpoint, --to alone runs from the first (Plan_folder.select_optional_range).
first_id=$from
[ -n "$first_id" ] || [ -z "$to" ] || first_id=$(printf '%s\n' "$ids" | sed -n 1p)
last_id=${to:-$first_id}
targets=""
if [ -z "$last_id" ]; then
    targets=$name
elif [ -n "$ids" ] && [ -n "$first_id" ]; then
    from_id=$(resolve "$first_id")
    to_id=$(resolve "$last_id")
    [ -z "$from_id" ] || [ -z "$to_id" ] ||
        targets=$(printf '%s\n' "$ids" | awk -v from="$from_id" -v to="$to_id" -v name="$name" '
            $0 == from { on = 1 }
            on { line = line name "/" $0 " " }
            on && $0 == to { print line; exit }')
fi
if [ -z "$targets" ]; then
    targets=$name/${first_id:-$last_id}
    [ -z "$first_id" ] || [ "$last_id" = "$first_id" ] || targets="$targets $name/$last_id"
    echo "console_run: note: could not list ${first_id:+$first_id..}$last_id from $listed_in: the targets are the bounds as typed, and a checkpoint between them is neither gated nor recorded" >&2
fi
# A pre-flight reads the save for the range's first checkpoint: one target of its own.
[ -z "$preflight" ] || targets=${targets%% *}:preflight

# The gate's launch, built from the back: the command, then the gate's fields in front of it.
set -- -- "${GAMEPILOT_BIN:-gamepilot}" run "$@"
[ -z "$measure" ] || set -- --measure "$measure" "$@"
[ -z "$change" ] || set -- --change "$change" "$@"
[ -z "$prediction" ] || set -- --prediction "$prediction" "$@"
[ -z "$question" ] || set -- --question "$question" "$@"
set -- --kind "$kind" --resource "$resource" "$@"
reversed=""
for t in $targets; do reversed="$t $reversed"; done
for t in $reversed; do set -- --target "$t" "$@"; done
set -- sh "$gate" run "$@"

[ -z "$runs_dir" ] || export GAMEPILOT_RUNS="$runs_dir"
if [ -n "$dry_run" ]; then
    line=""
    for a in ${runs_dir:+"$runs_dir"} "$@"; do
        case $a in
        "" | *[!A-Za-z0-9_./:=+@,%^-]*) a="'$(printf '%s' "$a" | sed "s/'/'\\\\''/g")'" ;;
        esac
        [ -n "$line" ] || [ -z "$runs_dir" ] || a="GAMEPILOT_RUNS=$a"
        line="$line${line:+ }$a"
    done
    printf '%s\n' "$line"
    exit 0
fi
exec "$@"

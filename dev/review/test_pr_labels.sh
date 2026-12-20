#!/bin/sh
# Tests dev/review/pr_labels.py against a fake `gh` put first on PATH: it serves `gh pr list` from
# a scratch file of open PRs and refuses any other call, so nothing here reaches the network.
#   sh dev/review/test_pr_labels.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
fake=$(mktemp -d)
trap 'rm -rf "$fake"' EXIT
export FAKE_GH="$fake"
cat >"$fake/gh" <<'GH'
#!/bin/sh
case "$1 $2" in
"pr list")
    case " $* " in *" --state open "*) ;; *) echo "fake gh: not --state open: $*" >&2; exit 1 ;; esac
    cat "$FAKE_GH/list"
    ;;
*) echo "fake gh: unexpected call: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$fake/gh"
PATH="$fake:$PATH"

prs() { # "number created labels..." per argument, labels comma-separated: writes the open list
    python3 -I -c 'import json, sys
out = []
for arg in sys.argv[1:]:
    number, created, labels = (arg.split(" ") + [""])[:3]
    out.append({"number": int(number), "title": "PR " + number, "createdAt": created,
                "labels": [{"name": l} for l in labels.split(",") if l]})
print(json.dumps(out))' "$@" >"$fake/list"
}
run() { # args: the script's output and exit, one string
    status=0
    out=$(GAMEPILOT_PR_CAP=5 python3 -I "$here/pr_labels.py" "$@" 2>&1) || status=$?
    printf '%s\nexit %s' "$out" "$status"
}

failures=0
has() { # name, expected substring, got
    case $3 in
    *"$2"*) echo "ok   $1" ;;
    *) echo "FAIL $1: expected [$2] in [$3]"; failures=1 ;;
    esac
}

# The scope gate.
prs "7 2026-12-01T00:00:00Z game:sv" "8 2026-12-01T00:00:00Z stacked" \
    "9 2026-12-01T00:00:00Z game:sv,core" "10 2026-12-01T00:00:00Z core,review:user"
has "a game label passes" "exit 0" "$(run 7)"
has "no scope label fails" "exit 1" "$(run 8)"
has "no scope label names the labels" "game:frlg, game:bdsp, game:sv, game:plza, game:swsh" "$(run 8)"
has "no scope label names core" "or core (engine" "$(run 8)"
has "two scope labels fail" "has 2 scope labels (core, game:sv)" "$(run 9)"
has "two scope labels exit 1" "exit 1" "$(run 9)"
has "core passes beside other labels" "core (no cap)" "$(run 10)"
has "a closed PR passes" "#11 is not open" "$(run 11)"

# The cap: ranked by creation time, drafts count (the list holds every open PR).
prs "21 2026-12-06T00:00:00Z game:sv" "20 2026-12-02T00:00:00Z game:sv" \
    "22 2026-12-03T00:00:00Z game:sv" "23 2026-12-04T00:00:00Z game:sv,stacked" \
    "24 2026-12-05T00:00:00Z game:sv" "19 2026-12-07T00:00:00Z game:sv" \
    "30 2026-12-01T00:00:00Z core" "31 2026-12-01T00:00:00Z core" "32 2026-12-01T00:00:00Z core" \
    "33 2026-12-01T00:00:00Z core" "34 2026-12-01T00:00:00Z core" "35 2026-12-08T00:00:00Z core" \
    "40 2026-12-09T00:00:00Z game:frlg"
has "the 5th by creation time passes" "5th of 6 open" "$(run 21)"
has "the 6th by creation time fails" "is the 6th open PR labelled game:sv" "$(run 19)"
has "the 6th exits 1" "exit 1" "$(run 19)"
has "the 6th names the five older" "#20 PR 20; #22 PR 22; #23 PR 23; #24 PR 24; #21 PR 21" "$(run 19)"
has "a low number made later is still ranked by time" "exit 0" "$(run 20)"
has "core has no cap" "exit 0" "$(run 35)"
has "another game is counted alone" "1st of 1 open" "$(run 40)"

# --check-new: before `gh pr create`.
has "a full game refuses a new PR" "game:sv already has 6 open PRs" "$(run --check-new game:sv)"
has "a full game exits 1" "exit 1" "$(run --check-new game:sv)"
has "a game with room passes" "game:frlg: 1 open, room for 4 more" "$(run --check-new game:frlg)"
has "core is never full" "exit 0" "$(run --check-new core)"
has "a non-scope label is refused" "stacked is not a scope label" "$(run --check-new stacked)"
prs "1 2026-12-01T00:00:00Z game:sv" "2 2026-12-01T00:00:00Z game:sv" "3 2026-12-01T00:00:00Z game:sv" \
    "4 2026-12-01T00:00:00Z game:sv" "5 2026-12-01T00:00:00Z game:sv"
has "five open is full" "exit 1" "$(run --check-new game:sv)"
has "five open PRs all pass" "exit 0" "$(run 5)"

# --short, and --open FILE instead of gh (dev/review/pr_gate_status.sh).
prs "1 2026-12-01T00:00:00Z game:sv" "2 2026-12-01T00:00:00Z" "3 2026-12-01T00:00:00Z game:sv" \
    "4 2026-12-01T00:00:00Z game:sv" "5 2026-12-01T00:00:00Z game:sv" \
    "6 2026-12-01T00:00:00Z game:sv" "7 2026-12-01T00:00:00Z game:sv"
mv "$fake/list" "$fake/saved"
got=$(run --open "$fake/saved" --short 1 2 7)
has "--short ok" "$(printf '1\tok')" "$got"
has "--short add label" "$(printf '2\tadd label')" "$got"
has "--short over cap" "$(printf '7\tover cap (game:sv #6)')" "$got"
has "--short exits 0" "exit 0" "$got"
# The real cap, with no override: 15 (user, 2026-12-20), so the 7th open PR passes.
has "the default cap lets the 7th pass" "$(printf '7\tok')" \
    "$(env -u GAMEPILOT_PR_CAP python3 -I "$here/pr_labels.py" --open "$fake/saved" --short 7)"
has "a bad argument is a usage error" "exit 2" "$(run --short x)"

exit $failures

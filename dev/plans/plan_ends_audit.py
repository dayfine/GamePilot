#!/usr/bin/env python3
"""Where each FRLG checkpoint plan starts and ends, for the queue runner.

The queue runner (docs/design/Queue-Runner.md) runs checkpoints in any order;
FRLG's Start_travel moves the player from the last end to the next start by
Fly, so a plan chains after any other only if it ends outdoors (on a map whose
name has no `_`: a town or route, not a building or cave). This expands each
plan's fragments (src/games/pokemon/frlg/fragments/fragments.json) and prints
its start, its last event, where that event leaves the player, and whether
that is outdoors.

    python3 dev/plans/plan_ends_audit.py [PROGRAM ...] [--stranded]

PROGRAM is a folder under programs/, its group first (dex/collection).

Exit 0 always: an audit, not a check.
"""

import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FRLG = os.path.join(ROOT, "src", "games", "pokemon", "frlg")


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


PLACES_FILE = load(os.path.join(FRLG, "places", "places.json"))
PLACES = PLACES_FILE["places"]
TOWNS = PLACES_FILE["towns"]
FRAGMENTS = load(os.path.join(FRLG, "fragments", "fragments.json"))["fragments"]
PARAM = re.compile(r"\{([a-z_]+)(?:\.([a-z]+))?\}")


def substitute(value, args):
    if isinstance(value, str):
        def one(m):
            name, field = m.group(1), m.group(2)
            if name not in args:
                return m.group(0)
            arg = args[name]
            if field:
                return TOWNS.get(arg, {}).get(field, m.group(0))
            return arg if isinstance(arg, str) else json.dumps(arg)
        return PARAM.sub(one, value)
    if isinstance(value, list):
        return [substitute(v, args) for v in value]
    if isinstance(value, dict):
        return {k: substitute(v, args) for k, v in value.items()}
    return value


def expand(events, args=None):
    out = []
    for e in events:
        e = substitute(e, args or {})
        if "fragment" in e:
            frag = FRAGMENTS[e["fragment"]]
            inner = expand(frag["events"], e.get("args", {}))
            for i in inner:
                i["_via"] = e["fragment"]
            out.extend(inner)
        else:
            out.append(e)
    return out


def pose_of(spec):
    """(map, text) of a grid pose, a place target or a declared_after."""
    if not isinstance(spec, dict):
        return None
    if "place" in spec:
        p = PLACES.get(spec["place"])
        return (p["map"], spec["place"]) if p else (None, spec["place"])
    if "map" in spec:
        return (spec["map"], "%s %s" % (spec["map"], spec.get("tiles", "")))
    if "anywhere" in spec:
        return ("*" + spec["anywhere"], "anywhere " + spec["anywhere"])
    return None


def end_of(event):
    if pose_of(event.get("declared_after")):
        return pose_of(event["declared_after"])
    args = event.get("args", {})
    if "target" in args:
        return pose_of(args["target"])
    return None


def outdoors(map_name):
    return map_name is not None and not map_name.startswith("*") and (
        "_" not in map_name or map_name.endswith("_Exterior"))


def program_folders():
    """Every folder under programs/ that holds a plans/ folder, grouped ones by group/program."""
    top = os.path.join(FRLG, "programs")
    found = []
    for folder, below, _ in os.walk(top):
        if "plans" in below:
            below.remove("plans")
            found.append(os.path.relpath(folder, top).replace(os.sep, "/"))
    return sorted(found)


def audit(program):
    plans = os.path.join(FRLG, "programs", program, "plans")
    rows = []
    for name in sorted(os.listdir(plans)):
        if not name.endswith(".plan.json"):
            continue
        cp = load(os.path.join(plans, name)).get("checkpoint", {})
        events = expand(cp.get("events", []))
        start = pose_of(cp.get("start"))
        # A menu action (a party swap, a save) leaves the player where the
        # last event that moved them did.
        moved = [e for e in events if end_of(e)]
        last = moved[-1] if moved else (events[-1] if events else {})
        end = end_of(last)
        label = last.get("id", "?") + (" (" + last["_via"] + ")" if "_via" in last else "")
        rows.append([program, cp.get("id", name), start[1] if start else "-",
                     label, end[1] if end else "? (" + str(last.get("action", last.get("kind"))) + ")",
                     outdoors(end[0]) if end else False, end, start])
    # Not outdoors, but the program's next checkpoint starts on that map: a
    # link inside a chain (a dungeon's floors), run in order, not on its own.
    for row, nxt in zip(rows, rows[1:] + [None]):
        link = (not row[5] and nxt is not None and row[6] and nxt[7]
                and row[6][0] == nxt[7][0])
        row[5] = "yes" if row[5] else ("link" if link else "NO")
    return [tuple(r[:6]) for r in rows]


def main(argv):
    only_bad = "--stranded" in argv
    programs = [a for a in argv if not a.startswith("--")] or program_folders()
    counts = {"yes": 0, "link": 0, "NO": 0}
    print("| program | checkpoint | start | last event | ends at | outdoors |")
    print("|---|---|---|---|---|---|")
    for program in programs:
        for row in audit(program):
            counts[row[5]] += 1
            if only_bad and row[5] != "NO":
                continue
            print("| %s | %s | %s | %s | %s | %s |" % row)
    print("\n%(yes)d end outdoors, %(link)d end where their program's next"
          " checkpoint starts, %(NO)d neither" % counts)


if __name__ == "__main__":
    main(sys.argv[1:])

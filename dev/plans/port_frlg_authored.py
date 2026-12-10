#!/usr/bin/env python3
"""Ports the fork's FRLG AutoStory plans (PokemonSimulation's
data/story/frlg-authored/frlg-<id>.plan.json, format
pokesim-authored-checkpoint/1) to frlg.autostory's plans
(gamepilot-checkpoint/1), formatted as dev/lint/fmt_json.py does.

Usage: port_frlg_authored.py SRC_DIR OUT_DIR ID...
  e.g. port_frlg_authored.py ~/PokemonSimulation/data/story/frlg-authored \
         src/games/pokemon/frlg/programs/autostory/plans 00.02 00.03

Each event keeps its id, kind, args and declared end; its notes are appended
to its why. The fork's options event is GamePilot's game_settings, and a
game_action names its variant as its action, and a route or legs event
walks (action "walk") unless the fork's variant is "run". The execution's handoff (to SID
Helper) and live_start are left out: GamePilot chains the next checkpoint.
A talk right before an answer folds into it. Sections become a list in metadata.notes. A step's variant
(trainer_line, trainer_wait) is named in its why: GamePilot steps one tile.
"""
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "lint"))
import fmt_json  # noqa: E402

SRC, OUT, IDS = sys.argv[1], sys.argv[2], sys.argv[3:]

def pose(p):
    assert p["certainty"] == "tile" and p["where"]["kind"] == "tiles", p
    out = {"map": p["map"], "tiles": p["where"]["tiles"]}
    if "facing" in p["where"]:
        out["facing"] = p["where"]["facing"]
    return out

def sentence(x):
    x = x.strip()
    return x if not x or x[-1] in ".!?\")" else x + "."

def why(e):
    w = e.get("why", "").strip()
    notes = [n.strip() for n in e.get("notes", []) if n.strip()]
    if not notes:
        return w
    return " ".join([sentence(w)] + notes) if w else " ".join(notes)

ARG_KEYS = {
    "route": ["target", "fight_wild"],
    "ready": ["target"],
    "step": ["direction"],
    "battle": ["may_lose"],
    "answer": ["yes"],
    "legs": ["legs", "fight_wild"],
    "shop": ["items"],
}

KINDS = {"options": "game_settings"}

def event(e):
    kind = e["kind"]
    out = {"id": e["id"], "kind": KINDS.get(kind, kind)}
    if kind in ("route", "legs"):
        # The fork walks a route or legs unless its variant is "run".
        out["action"] = "run" if e.get("variant") == "run" else "walk"
    if kind == "game_action":
        out["action"] = e["variant"]
    args = {}
    for k in ARG_KEYS.get(kind, []):
        if k in e:
            args[k] = pose(e[k]) if k == "target" else e[k]
    if args:
        out["args"] = args
    for k in ("skip_if", "once_per_save"):
        if k in e:
            out[k] = e[k]
    if "declared_after" in e:
        out["declared_after"] = pose(e["declared_after"])
    w = why(e)
    v = e.get("variant")
    if kind == "step" and v:
        w += f" (The fork's {v} step: GamePilot steps one tile.)"
    out["why"] = w
    known = {"id", "kind", "why", "notes", "variant", "declared_after", "skip_if", "once_per_save"} | set(ARG_KEYS.get(kind, []))
    extra = set(e) - known
    assert not extra, (e["id"], extra)
    if kind in ("route", "legs"):
        assert v in (None, "run"), (e["id"], v)
    return out

STAYS = {"heal", "talk", "answer", "save", "game_settings"}

def end_pose(events):
    """The last single-tile pose the plan names: a declared end or a route's
    target, over the events after it that never move the player."""
    for e in reversed(events):
        p = e.get("declared_after") or (e.get("args", {}).get("target") if e["kind"] in ("route", "ready") else None)
        if p:
            return p if len(p["tiles"]) == 1 else None
        if e["kind"] not in STAYS:
            return None
    return None

def fold_talks(events):
    """The fork's talk before an answer starts the talk the answer answers;
    GamePilot's talk presses B through the text, the question too (NO), and
    its answer presses the A that starts the talk. The talk folds into the
    answer: its why goes first."""
    out = []
    for e in events:
        if e["kind"] == "answer" and out and out[-1]["kind"] == "talk":
            talk = out.pop()
            assert set(talk) <= {"id", "kind", "why"}, talk["id"]
            e = dict(e, why=" ".join(w for w in (sentence(talk["why"]), e["why"]) if w))
        out.append(e)
    return out

ALL = [f[5:-10] for f in os.listdir(SRC) if f.startswith("frlg-00.")]

def gp_id(cid):
    """GamePilot sorts a lettered id before the bare one (Checkpoint_order),
    the fork after it: a fork id with lettered parts gets an "a"."""
    return cid + "a" if cid + "b" in ALL else cid

for cid in IDS:
    src = json.load(open(os.path.join(SRC, f"frlg-{cid}.plan.json")))
    gid = gp_id(cid)
    c = src["checkpoint"]
    events = fold_talks([event(e) for s in c["sections"] for e in s["events"]])
    ids = [e["id"] for e in events]
    assert len(ids) == len(set(ids)), cid
    notes = list(c.get("notes", []))
    if gid != cid:
        notes.append(f"The fork's {cid}: GamePilot puts a lettered id before the bare one, so it is {gid} here.")
    notes.append(
        "Ported from the fork's AutoStory plan "
        f"(PokemonSimulation data/story/frlg-authored/frlg-{cid}.plan.json; "
        "the fork's StoryData). Its sections: "
        + "; ".join(f"{s['id']} ({s['title']}): {', '.join(e['id'] for e in s['events'])}" for s in c["sections"])
        + ".")
    metadata = {"phase": "testing", "notes": " ".join(notes)}
    end = end_pose(events)
    if end:
        metadata["postconditions"] = {"position": end}
    plan = {
        "format": "gamepilot-checkpoint/1",
        "game": "frlg",
        "execution": {k: v for k, v in src["execution"].items() if k not in ("handoff", "live_start")},
        "metadata": metadata,
        "checkpoint": {
            "id": gid,
            "title": c["title"],
            **({"start": pose(c["start"])} if c.get("start") else {}),
            "events": events,
        },
    }
    with open(os.path.join(OUT, f"{gid}.plan.json"), "w") as f:
        f.write(fmt_json.fmt(plan) + "\n")
    print("wrote", cid, len(events), "events")

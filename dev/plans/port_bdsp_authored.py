#!/usr/bin/env python3
"""Ports the fork's BDSP AutoStory plans (Arduino-Source bdsp/lean,
SerialPrograms/Source/PokemonBDSP/Programs/AutoStory/StoryData/bdsp-<id>.plan.json,
format pokesim-authored-checkpoint/1) to bdsp.autostory's plans
(gamepilot-checkpoint/1), formatted as dev/lint/fmt_json.py does.

Usage: port_bdsp_authored.py SRC_DIR OUT_DIR ID...
  e.g. git -C third_party/Arduino-Source archive origin/bdsp/lean \
         SerialPrograms/Source/PokemonBDSP/Programs/AutoStory/StoryData | tar -x -C /tmp/x
       port_bdsp_authored.py /tmp/x/.../StoryData \
         src/games/pokemon/bdsp/programs/autostory/plans 00.01 00.02

Each event keeps its id, args and why; its pose_after becomes declared_after.
What GamePilot's Pokémon rules have no field for is named in its why: a
step's or legs' variant (to_wall, to_dialogue, or_legs) and a scene's
variant. Legs to a wall (to_wall) that declare their end become a route to
it, since GamePilot's legs press every tile. A route whose variant is into_scene (route to the target, then the
legs on until the scene stops the player) becomes the route and a legs event
after it. The fork's own BDSP actions (the briefcase, the starter, the
Azure Flute) become game actions of the same name, which no runner has yet.
"""
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "lint"))
import fmt_json  # noqa: E402

SRC, OUT, IDS = sys.argv[1], sys.argv[2], sys.argv[3:]


def pose(p):
    out = {"map": p["map"], "tiles": p["tiles"]}
    if "facing" in p:
        out["facing"] = p["facing"]
    return out


def sentence(x):
    x = x.strip()
    return x if not x or x[-1] in ".!?\")" else x + "."


def note(why, text):
    return f"{sentence(why)} ({text})" if why else f"({text})"


# The fork's actions GamePilot's Pokémon rules name the same, or by another name.
KINDS = {"route": "route", "legs": "legs", "step": "step", "scene": "scene",
         "battle": "battle", "talk": "talk", "heal": "heal",
         "new_game": "new_game", "options": "game_settings"}


def legs_event(id_, legs, why):
    return {"id": id_, "kind": "legs", "action": "run",
            "args": {"legs": legs, "fight_wild": False}, "why": why}


def events(e):
    action, args, why = e["action"], dict(e.get("args", {})), e.get("why", "")
    variant = args.pop("variant", None)
    after = args.pop("pose_after", None)
    args.pop("skip_if_loaded", None)
    kind = KINDS.get(action)
    out = {"id": e["id"], "kind": kind or "game_action"}
    if kind in ("route", "legs"):
        out["action"] = "run"
    elif kind is None:
        out["action"] = action
    extra = []
    if kind == "route":
        target = args.pop("target")
        more = args.pop("legs", None)
        # Only FireRed's routes fight (Pokemon_action_decode): every one here runs.
        assert not args.pop("fight_wild", False), e["id"]
        out["args"] = {"target": pose(target)}
        if variant == "into_scene":
            out["why"] = note(why, "the fork's into_scene route: to its target, then the legs after it on until the scene stops the player")
            extra.append(legs_event(e["id"] + "_on", more, "on until the scene starts (the fork's into_scene legs)"))
            variant = None
        else:
            assert more is None, e["id"]
    elif kind == "legs" and variant == "to_wall" and after:
        # GamePilot's legs press every tile: a hold to the wall of at most so
        # many tiles is a route to the end it declares.
        legs = args.pop("legs")
        assert not args.pop("fight_wild", False), e["id"]
        out.update(kind="route", args={"target": pose(after)})
        why = note(why, "the fork's to_wall legs, " + ", ".join(f"{l['direction']} {l['tiles']}" for l in legs) + " at most: here a route to their declared end")
        variant, after = None, None
    elif kind == "legs":
        out["args"] = {"legs": args.pop("legs"), "fight_wild": args.pop("fight_wild", False)}
    elif kind == "step":
        out["args"] = {"direction": args.pop("direction")}
        alt = args.pop("legs", None)
        if variant == "or_legs":
            why = note(why, "the fork's or_legs step: off the mat it first walks " + ", ".join(f"{l['direction']} {l['tiles']}" for l in alt) + " first; GamePilot steps once")
            variant = None
    elif kind == "battle":
        if "may_lose" in args:
            out["args"] = {"may_lose": args.pop("may_lose")}
    elif args and kind is None:
        out["args"] = args
        args = {}
    if variant:
        why = note(why, f"the fork's {variant} variant")
    assert not args, (e["id"], args)
    if after:
        out["declared_after"] = pose(after)
    out.setdefault("why", why)
    return [out] + extra


for cid in IDS:
    src = json.load(open(os.path.join(SRC, f"bdsp-{cid}.plan.json")))
    c = src["checkpoint"]
    evs = [x for e in c["events"] for x in events(e)]
    ids = [e["id"] for e in evs]
    assert len(ids) == len(set(ids)), cid
    ex = src["execution"]
    notes = [
        "Ported from the fork's AutoStory plan (Arduino-Source bdsp/lean, "
        f"PokemonBDSP/Programs/AutoStory/StoryData/bdsp-{cid}.plan.json) by "
        "dev/plans/port_bdsp_authored.py.",
        f"The fork's execution: on_failure {ex['on_failure']}, saves in "
        f"{ex['saves_in'] or 'no place'}.",
    ]
    plan = {
        "format": "gamepilot-checkpoint/1",
        "game": "bdsp",
        "execution": {},
        "metadata": {"phase": "testing", "notes": " ".join(notes)},
        "checkpoint": {
            "id": cid,
            "title": c["title"],
            **({"start": pose(c["start"])} if c.get("start") else {}),
            "events": evs,
        },
    }
    with open(os.path.join(OUT, f"{cid}.plan.json"), "w") as f:
        f.write(fmt_json.fmt(plan) + "\n")
    print("wrote", cid, len(evs), "events")

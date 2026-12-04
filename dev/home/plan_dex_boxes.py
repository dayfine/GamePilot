#!/usr/bin/env python3
"""Plan HOME transfers from a verified slot inventory."""
import argparse
from collections import defaultdict
import json
from pathlib import Path

from dex_box_route import route


LAYOUT_PATH = (
    Path(__file__).resolve().parents[2]
    / "docs/roadmap/home-swsh-sv-dex-boxes.json"
)
BOX_CAPACITY = 30
HOME_BOXES = 300
LIVING_DEX_LAST_BOX = 70
TRANSFER_BOXES = range(251, 261)
SOURCE_BOXES = (*TRANSFER_BOXES, *range(2, LIVING_DEX_LAST_BOX + 1, 2))
REQUIRED_GAMES = {
    "swsh_sv_overlap": {"swsh", "sv"},
    "swsh_only": {"swsh"},
    "sv_only": {"sv"},
}
GAMES = {"swsh", "sv"}
UNKNOWN = "unknown"


def required_slots(layout, start):
    """Yield the fixed slot for each target, starting each section in a new box."""
    for section in layout["sections"]:
        name = section["name"]
        for index, national in enumerate(section["national_dex_numbers"]):
            box_offset, slot_offset = divmod(index, BOX_CAPACITY)
            yield name, national, start + box_offset, slot_offset + 1
        start += section["boxes"]


def destination_boxes(layout, start):
    boxes = range(start, start + layout["total_standard_boxes"])
    if start <= LIVING_DEX_LAST_BOX or boxes[-1] > HOME_BOXES:
        raise ValueError("destination range must fit in HOME boxes 71–300")
    if set(boxes).intersection(TRANSFER_BOXES):
        raise ValueError("destination range overlaps the source boxes 251–260")
    return boxes


def read_pokemon(box, slot, pokemon):
    if pokemon is None:
        return None
    location = f"HOME box {box}, slot {slot}"
    if not isinstance(pokemon, dict):
        raise ValueError(f"{location}: expected a Pokémon or null")
    national = pokemon.get("national_dex")
    form = pokemon.get("form")
    games = pokemon.get("games")
    if type(national) is not int or national < 1:
        raise ValueError(f"{location}: expected a positive National Dex number")
    if not isinstance(form, str) or not form.strip():
        raise ValueError(f"{location}: expected an observed form")
    if not isinstance(games, list) or any(
        not isinstance(game, str) or game not in GAMES for game in games
    ):
        raise ValueError(f"{location}: expected verified games (swsh and/or sv)")
    return {"national_dex": national, "form": form, "games": sorted(set(games))}


def read_inventory(inventory, box_numbers, *, partial=False):
    if not isinstance(inventory, dict):
        raise ValueError("inventory must be a JSON object keyed by HOME box number")
    boxes = {}
    for box in box_numbers:
        slots = inventory.get(str(box))
        if partial and str(box) not in inventory:
            slots = [UNKNOWN] * BOX_CAPACITY
        if not isinstance(slots, list) or len(slots) != BOX_CAPACITY:
            raise ValueError(f"HOME box {box}: expected all {BOX_CAPACITY} slots")
        boxes[box] = [
            UNKNOWN if partial and pokemon == UNKNOWN
            else read_pokemon(box, slot, pokemon)
            for slot, pokemon in enumerate(slots, 1)
        ]
    return boxes


def source_candidates(boxes):
    candidates = defaultdict(list)
    for box in SOURCE_BOXES:
        for slot, pokemon in enumerate(boxes[box], 1):
            if isinstance(pokemon, dict):
                candidates[pokemon["national_dex"]].append(
                    {"box": box, "slot": slot, "pokemon": pokemon}
                )
    return candidates


def compatible(pokemon, national, games):
    return (
        isinstance(pokemon, dict)
        and pokemon["national_dex"] == national
        and games.issubset(pokemon["games"])
    )


def milestone_targets(layout, targets, milestone):
    if milestone == "all":
        return targets
    if milestone == "galar_400":
        return [target for target in targets if target[0] != "sv_only"]
    sv = next(section for section in layout["sections"] if section["name"] == "sv_only")
    end = sv["milestones"][milestone]["end_index"]
    included = set(sv["national_dex_numbers"][:end])
    return [
        target for target in targets
        if target[0] == "swsh_sv_overlap" or target[1] in included
    ]


def plan(layout, inventory, start, *, limit=None, milestone="all"):
    destinations = destination_boxes(layout, start)
    targets = list(required_slots(layout, start))
    selected = milestone_targets(layout, targets, milestone)
    selected_boxes = sorted({box for _, _, box, _ in selected})
    boxes = read_inventory(
        inventory, (*SOURCE_BOXES, *selected_boxes), partial=limit is not None
    )
    complete = all(UNKNOWN not in slots for slots in boxes.values())
    candidates = source_candidates(boxes)
    moves, missing, blocked = [], [], []
    already_placed = 0
    for section, national, box, slot in selected:
        games = REQUIRED_GAMES[section]
        target = {
            "section": section,
            "national_dex": national,
            "games": sorted(games),
            "destination": {"box": box, "slot": slot},
        }
        occupant = boxes[box][slot - 1]
        if occupant == UNKNOWN:
            continue
        if compatible(occupant, national, games):
            already_placed += 1
            continue

        source = next(
            (
                entry for entry in candidates[national]
                if compatible(entry["pokemon"], national, games)
            ),
            None,
        )
        if occupant is not None:
            blocked.append({**target, "occupant": occupant, "source": source})
        if source is None:
            missing.append(target)
        elif occupant is None:
            moves.append({**target, "source": source})

    target_slots = {(box, slot) for _, _, box, slot in targets}
    occupied_padding = [
        {"box": box, "slot": slot, "pokemon": pokemon}
        for box in selected_boxes
        for slot, pokemon in enumerate(boxes[box], 1)
        if isinstance(pokemon, dict) and (box, slot) not in target_slots
    ]
    chosen_moves = moves[:limit]
    return {
        "milestone": milestone,
        "targets": len(selected),
        "destination_boxes": [destinations[0], destinations[-1]],
        "milestone_boxes": selected_boxes,
        "already_placed": already_placed,
        "inventory_complete": complete,
        "available_moves": len(moves),
        "moves": chosen_moves,
        "routing": route(chosen_moves),
        "missing": missing if complete else None,
        "blocked": blocked,
        "occupied_padding": occupied_padding,
    }


def verify_moves(moves, after):
    """Require a fresh observation of both ends of every selected move."""
    if not moves:
        raise ValueError("there are no planned moves to verify")
    box_numbers = sorted({
        move[endpoint]["box"] for move in moves for endpoint in ("source", "destination")
    })
    boxes = read_inventory(after, box_numbers, partial=True)
    failures = []
    for move in moves:
        source, dest = move["source"], move["destination"]
        for place, expected in ((source, None), (dest, source["pokemon"])):
            box, slot = place["box"], place["slot"]
            observed = boxes[box][slot - 1]
            if observed != expected:
                failures.append({
                    "box": box, "slot": slot, "expected": expected, "observed": observed
                })
    return {"passed": not failures, "moves_checked": len(moves), "failures": failures}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inventory", type=Path, help="snapshot of the HOME boxes")
    parser.add_argument("--destination-start", type=int, required=True)
    parser.add_argument(
        "--milestone",
        choices=("all", "galar_400", "kitakami_150", "kitakami_150_blueberry_200",
                 "full_dlc", "full_sv"),
        default="all",
    )
    parser.add_argument("--limit", type=int, help="cap moves and allow a partial trial inventory")
    parser.add_argument("--verify-after", type=Path, help="fresh snapshot after applying the moves")
    args = parser.parse_args()
    if args.limit is not None and args.limit < 1:
        parser.error("--limit must be positive")
    try:
        layout = json.loads(LAYOUT_PATH.read_text(encoding="utf-8"))
        inventory = json.loads(args.inventory.read_text(encoding="utf-8"))
        report = plan(
            layout, inventory, args.destination_start,
            limit=args.limit, milestone=args.milestone,
        )
        if args.verify_after:
            after = json.loads(args.verify_after.read_text(encoding="utf-8"))
            report["verification"] = verify_moves(report["moves"], after)
    except (OSError, ValueError) as error:
        parser.exit(2, f"{parser.prog}: {error}\n")
    print(json.dumps(report, indent=2))
    if args.verify_after and not report["verification"]["passed"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()

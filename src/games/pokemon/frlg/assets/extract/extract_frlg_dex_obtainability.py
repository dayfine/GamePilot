#!/usr/bin/env python3
"""Writes how FireRed obtains each of dex #1-#150, for the shiny living dex.

docs/design/FRLG-Shiny-Living-Dex.md, section 1. Reads pret pokefirered:
include/constants/species.h (dex numbers), src/data/wild_encounters.json (the
_FireRed and _LeafGreen groups: grass, surfing, Rock Smash, the three rods),
src/data/pokemon/evolution.h, src/data/ingame_trades.h (FireRed's side of each
#if) and the map scripts with givemon or setwildbattle (data/maps/*/scripts.inc,
FireRed's side of each .ifdef), and writes
src/games/pokemon/frlg/assets/dex_obtainability.json. The save's one-time
choices (starter, fossil, Dojo) are kept as each gift's "choice", not decided.
Run it from the repo root with a pret checkout that has those files:

    python3 src/games/pokemon/frlg/assets/extract/extract_frlg_dex_obtainability.py ~/Projects/pokefirered

--summary CHOICE,... prints the design's table for one save's choices instead
(e.g. --summary squirtle,helix,hitmonchan), from the written asset.
"""

import glob
import json
import os
import re
import sys

OUTPUT = "src/games/pokemon/frlg/assets/dex_obtainability.json"
FORMAT = "gamepilot-dex-obtainability/1"
LAST_DEX = 150  # Mew (#151) is left out of the living dex.

# Fishing slots by rod (pret src/wild_encounter.c, GetFishingWildMonListHeader:
# Old Rod 0-1, Good Rod 2-4, Super Rod 5-9).
RODS = ["old_rod"] * 2 + ["good_rod"] * 3 + ["super_rod"] * 5
KINDS = {"land_mons": "land", "water_mons": "surf", "rock_smash_mons": "rock_smash"}
SEVII = re.compile(r"MAP_(ONE|TWO|THREE|FOUR|FIVE|SIX|SEVEN)_ISLAND|MAP_MT_EMBER")

# A gift the save picks one of. The fossil is picked in Mt. Moon
# (data/maps/MtMoon_B2F), not in the Cinnabar Lab script that revives it.
CHOICES = {
    "bulbasaur": "starter",
    "charmander": "starter",
    "squirtle": "starter",
    "omanyte": "fossil",
    "kabuto": "fossil",
    "hitmonlee": "dojo",
    "hitmonchan": "dojo",
}
# setwildbattle that is not a catch: Pokemon Tower's ghost Marowak.
NOT_A_CATCH = "StartMarowakBattle"


def slug(constant):
    return constant[len("SPECIES_"):].lower().replace("_", "-")


def read(pret, path):
    with open(os.path.join(pret, path), encoding="utf-8") as f:
        return f.read()


def dex_numbers(pret):
    text = read(pret, "include/constants/species.h")
    found = re.findall(r"#define (SPECIES_\w+) (\d+)\n", text)
    return {slug(c): int(n) for c, n in found if 1 <= int(n) <= LAST_DEX}


def wild(pret):
    """{species: {game: set of "region:kind"}} for both games' groups."""
    data = json.loads(read(pret, "src/data/wild_encounters.json"))
    out = {}
    for header in data["wild_encounter_groups"][0]["encounters"]:
        game = header["base_label"].rsplit("_", 1)[-1].lower()
        region = "sevii" if SEVII.match(header["map"]) else "kanto"
        for field, kind in list(KINDS.items()) + [("fishing_mons", None)]:
            for i, mon in enumerate(header.get(field, {}).get("mons", [])):
                how = "%s:%s" % (region, kind or RODS[i])
                out.setdefault(slug(mon["species"]), {}).setdefault(game, set()).add(how)
    return out


def evolutions(pret):
    """{species: {"species": from, "how": method, "param": level or item}}."""
    text = read(pret, "src/data/pokemon/evolution.h")
    out = {}
    current = None
    for line in text.splitlines():
        head = re.match(r"\s*\[(SPECIES_\w+)\]\s*=", line)
        if head:
            current = slug(head.group(1))
        for method, param, target in re.findall(r"\{(EVO_\w+),\s*(\w+),\s*(SPECIES_\w+)\}", line):
            how = method[len("EVO_"):].lower()
            if param.startswith("ITEM_"):
                param = param[len("ITEM_"):].lower().replace("_", "-")
            elif param.isdigit():
                param = int(param)
            out[slug(target)] = {"species": current, "how": how, "param": param}
    return out


def firered_side(text):
    """The lines FireRed builds: drops the LeafGreen side of .ifdef/#if."""
    keep, stack = [], []
    for line in text.splitlines():
        s = line.strip()
        if re.match(r"(\.ifdef|#if defined\()\s*\(?FIRERED", s):
            stack.append(True)
        elif re.match(r"(\.ifdef|#if defined\()\s*\(?LEAFGREEN", s):
            stack.append(False)
        elif s in (".else", "#else") and stack:
            stack[-1] = not stack[-1]
        elif s in (".endif", "#endif") and stack:
            stack.pop()
        elif all(stack):
            keep.append(line)
    return keep


def in_game_trades(pret):
    lines = firered_side(read(pret, "src/data/ingame_trades.h"))
    text = "\n".join(lines)
    out = {}
    for species, wants in re.findall(r"\.species = (SPECIES_\w+),.*?\.requestedSpecies = (SPECIES_\w+)", text, re.S):
        out.setdefault(slug(species), []).append({"for": slug(wants)})
    return out


def script_mons(pret):
    """Gifts and static battles of FireRed's map scripts."""
    gifts, statics = {}, {}
    for path in sorted(glob.glob(os.path.join(pret, "data/maps/*/scripts.inc"))):
        place = os.path.basename(os.path.dirname(path))
        lines = firered_side(read(pret, os.path.relpath(path, pret)))
        held = {}  # a variable's species, for a givemon of that variable
        for line in lines:
            setvar = re.search(r"setvar (\w+), (SPECIES_\w+)", line)
            if setvar:
                held.setdefault(setvar.group(1), []).append(slug(setvar.group(2)))
        for i, line in enumerate(lines):
            give = re.search(r"givemon (\w+), (\d+)", line)
            if give:
                var = give.group(1)
                names = [slug(var)] if var.startswith("SPECIES_") else held.get(var, [])
                for name in names:
                    kind = "prize" if "GameCorner" in place else "gift"
                    entry = {"map": place, "kind": kind}
                    if name in CHOICES:
                        entry["choice"] = CHOICES[name]
                    if entry not in gifts.setdefault(name, []):
                        gifts[name].append(entry)
            battle = re.search(r"setwildbattle (SPECIES_\w+), (\d+)", line)
            if battle and not any(NOT_A_CATCH in l for l in lines[i + 1:i + 3]):
                entry = {"map": place, "level": int(battle.group(2))}
                if entry not in statics.setdefault(slug(battle.group(1)), []):
                    statics[slug(battle.group(1))].append(entry)
    return gifts, statics


def asset(pret):
    numbers = dex_numbers(pret)
    wilds, evos, trades = wild(pret), evolutions(pret), in_game_trades(pret)
    gifts, statics = script_mons(pret)
    rows = []
    for name, dex in sorted(numbers.items(), key=lambda p: p[1]):
        games = wilds.get(name, {})
        rows.append({
            "dex": dex,
            "species": name,
            "evolves_from": evos.get(name),
            "wild": sorted(games.get("firered", [])),
            "leafgreen_wild": sorted(games.get("leafgreen", [])),
            "static": statics.get(name, []),
            "gift": gifts.get(name, []),
            "trade": trades.get(name, []),
        })
    return {"format": FORMAT, "game": "firered", "species": rows}


# {1 The design's table} How one save gets each species, first match wins.
HOW = ["wild", "static", "gift", "prize", "evolve", "eggs", "link trade", "leafgreen", "second save"]


def family(rows, name):
    """The species's line: every species sharing its first stage (babies too)."""
    by = {r["species"]: r for r in rows}

    def first(n):
        evo = by[n]["evolves_from"] if n in by else None
        return first(evo["species"]) if evo else n

    def stages(n):
        return {n}.union(*[stages(r["species"]) for r in rows if (r["evolves_from"] or {}).get("species") == n])

    base = first(name)
    return stages(base) | ({base} if base not in by else set())


def gets(row, chosen):
    """The first of HOW's direct sources the save has for this species."""
    if row["wild"]:
        return "wild"
    if row["static"]:
        return "static"
    for gift in row["gift"]:
        if gift.get("choice") is None or row["species"] in chosen:
            return gift["kind"]
    return None


def table(data, chosen):
    rows = data["species"]
    by_name = {r["species"]: r for r in rows}
    how = {r["species"]: gets(r, chosen) for r in rows}
    changed = True
    while changed:  # an evolution of something the save has, not by trade
        changed = False
        for r in rows:
            evo = r["evolves_from"]
            if how[r["species"]] is None and evo and how.get(evo["species"]) and not evo["how"].startswith("trade"):
                how[r["species"]], changed = "evolve", True
    has = dict(how)
    for r in rows:
        name, evo = r["species"], r["evolves_from"]
        line = family(rows, name)
        if how[name]:
            continue
        if evo and evo["how"].startswith("trade"):
            how[name] = "link trade"
        elif r["trade"] or any(has.get(n) for n in line):
            how[name] = "eggs"
        elif any(by_name[n]["leafgreen_wild"] for n in line if n in by_name):
            how[name] = "leafgreen"
        else:
            how[name] = "second save"
    return [(h, [r["species"] for r in rows if how[r["species"]] == h]) for h in HOW]


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(", ", ": "))


def write(data, out):
    out.write('{\n  "format": %s,\n  "game": %s,\n  "species": [\n' % (compact(data["format"]), compact(data["game"])))
    out.write(",\n".join("    " + compact(r) for r in data["species"]))
    out.write("\n  ]\n}\n")


def main(argv):
    if len(argv) == 3 and argv[1] == "--summary":
        with open(OUTPUT, encoding="utf-8") as f:
            data = json.load(f)
        for how, names in table(data, argv[2].split(",")):
            print("%-13s %3d  %s" % (how, len(names), ", ".join(names)))
        return
    with open(OUTPUT, "w", encoding="utf-8", newline="\n") as out:
        write(asset(argv[1]), out)


if __name__ == "__main__":
    main(sys.argv)

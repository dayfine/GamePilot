#!/usr/bin/env python3
"""Writes each FRLG species' catch rate and types, for the catch odds and the
damage a catch's chip move does.

Reads pret pokefirered's src/data/pokemon/species_info.h ([SPECIES_X] blocks:
.types and .catchRate) and names each species by the slugs of
src/games/pokemon/frlg/assets/base_stats.json (letters and digits compared, so
HO_OH is ho-oh; every Deoxys forme is DEOXYS). Writes
src/games/pokemon/frlg/assets/species_battle.txt: <slug> <catch rate> <type 1>
<type 2> per line, in base_stats.json's order. Run it from the repo root:

    python3 src/games/pokemon/frlg/assets/extract/extract_frlg_species_battle.py /path/to/pokefirered
"""

import json
import re
import subprocess
import sys

BASE_STATS = "src/games/pokemon/frlg/assets/base_stats.json"
OUTPUT = "src/games/pokemon/frlg/assets/species_battle.txt"
BLOCK = re.compile(
    r"\[SPECIES_(\w+)\]\s*=\s*\{[^}]*?\.types = \{TYPE_(\w+), TYPE_(\w+)\},\s*"
    r"\.catchRate = (\d+),",
    re.S,
)


def key(name):
    return re.sub(r"[^a-z0-9]", "", name.lower())


def main(pret):
    source = subprocess.run(
        ["git", "-C", pret, "show", "HEAD:src/data/pokemon/species_info.h"],
        check=True, capture_output=True, text=True).stdout
    species = {}
    for name, type1, type2, rate in BLOCK.findall(source):
        species[key(name)] = (int(rate), type1.lower(), type2.lower())
    with open(BASE_STATS, encoding="utf-8") as f:
        slugs = list(json.load(f))
    with open(OUTPUT, "w", encoding="utf-8", newline="\n") as out:
        out.write("# FRLG species catch rates and types, made by "
                  "src/games/pokemon/frlg/assets/extract/extract_frlg_species_battle.py\n")
        out.write("# from pret pokefirered src/data/pokemon/species_info.h: "
                  "<slug> <catch rate> <type 1> <type 2>\n")
        for slug in slugs:
            found = species.get(key(slug.split("-")[0] if slug.startswith("deoxys") else slug))
            if found is None:
                sys.exit("no species_info entry for " + slug)
            out.write("%s %d %s %s\n" % (slug, *found))


if __name__ == "__main__":
    main(sys.argv[1])

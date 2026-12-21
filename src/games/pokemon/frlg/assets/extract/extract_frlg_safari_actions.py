#!/usr/bin/env python3
"""Writes the Safari Zone's optimal BALL / BAIT / ROCK / RUN tables, by species.

PA/CC's SafariOptimalAction (PokemonFRLG_SafariOptimalAction.cpp) reads one
JSON file per species from Packages' Resources/PokemonFRLG/SafariOptimalAction/
International/: 30 rows, row n - 1 the actions to take with n Safari Balls
left, each 0 (BALL), 1 (BAIT), 2 (ROCK) or 3 (RUN). This gathers them into one
object keyed by the species' lowercase name, one row a line:

    python3 -I src/games/pokemon/frlg/assets/extract/extract_frlg_safari_actions.py \
        third_party/Packages > src/games/pokemon/frlg/assets/safari_optimal_actions.json
"""

import json
import os
import sys


def main(packages):
    folder = os.path.join(
        packages, "Resources", "PokemonFRLG", "SafariOptimalAction", "International"
    )
    tables = {}
    for name in sorted(os.listdir(folder)):
        if name.endswith(".json"):
            with open(os.path.join(folder, name)) as f:
                tables[name[: -len(".json")].lower()] = json.load(f)
    lines = []
    for species, rows in tables.items():
        body = ",\n".join("    " + json.dumps(row) for row in rows)
        lines.append('  "%s": [\n%s\n  ]' % (species, body))
    print("{\n" + ",\n".join(lines) + "\n}")


if __name__ == "__main__":
    main(sys.argv[1])

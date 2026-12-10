#!/usr/bin/env python3
"""Writes each FRLG move's base power, effect and type, for the trainer battles'
choice of a damaging move and the damage a catch's chip move does.

Reads Packages' Resources/PokemonFRLG/BattleMoves.json
({slug: {type, power, accuracy, pp, effect}}) and writes
src/games/pokemon/frlg/assets/move_powers.txt: <slug> <power> <effect> <type> per
line,
in the JSON's order. A status move's power is 0; a move whose damage the game
works out another way (Seismic Toss, Return) has power 1, as in pret
pokefirered src/data/battle_moves.h. Run it from the repo root after the
Packages submodule moves:

    python3 src/games/pokemon/frlg/assets/extract/extract_frlg_move_powers.py third_party/Packages
"""

import json
import sys

SOURCE = "Resources/PokemonFRLG/BattleMoves.json"
OUTPUT = "src/games/pokemon/frlg/assets/move_powers.txt"


def main(packages):
    with open(packages + "/" + SOURCE, encoding="utf-8") as f:
        moves = json.load(f)
    with open(OUTPUT, "w", encoding="utf-8", newline="\n") as out:
        out.write("# FRLG move powers, made by src/games/pokemon/frlg/assets/extract/extract_frlg_move_powers.py\n")
        out.write("# from Packages %s: <slug> <power> <effect> <type>\n" % SOURCE)
        for slug, move in moves.items():
            out.write("%s %d %s %s\n" % (slug, move["power"], move["effect"], move["type"]))


if __name__ == "__main__":
    main(sys.argv[1])

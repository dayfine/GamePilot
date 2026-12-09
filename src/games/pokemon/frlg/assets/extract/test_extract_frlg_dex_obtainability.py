"""The committed dex_obtainability.json against the design's table.

docs/design/FRLG-Shiny-Living-Dex.md, section 1, for console B's choices
(Squirtle, the Helix fossil, Hitmonchan). Run from the repo root:

    python3 -m unittest src/games/pokemon/frlg/assets/extract/test_extract_frlg_dex_obtainability.py
"""

import json
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import extract_frlg_dex_obtainability as extract  # noqa: E402

B_CHOICES = ["squirtle", "omanyte", "hitmonchan"]


def load():
    with open(extract.OUTPUT, encoding="utf-8") as f:
        return json.load(f)


class DexObtainabilityTest(unittest.TestCase):
    def setUp(self):
        self.data = load()
        self.table = dict(extract.table(self.data, B_CHOICES))

    def test_one_row_per_dex_number(self):
        self.assertEqual(self.data["format"], extract.FORMAT)
        self.assertEqual([r["dex"] for r in self.data["species"]], list(range(1, 151)))

    def test_counts_per_category(self):
        counts = {how: len(names) for how, names in self.table.items()}
        self.assertEqual(sum(counts.values()), 150)
        # The design's 21 evolve + 8 eggs: here the three Eevee evolutions
        # evolve a gift; that one Eevee cannot supply four is the ledger's.
        self.assertEqual(
            counts,
            {"wild": 85, "static": 5, "gift": 5, "prize": 1, "evolve": 24, "eggs": 5,
             "link trade": 4, "leafgreen": 13, "second save": 8},
        )

    def test_one_species_per_category(self):
        expect = {
            "wild": "persian",  # Sevii Islands only
            "static": "snorlax",
            "gift": "squirtle",  # the chosen starter
            "prize": "porygon",
            "evolve": "butterfree",
            "eggs": "hitmonlee",  # Tyrogue from Hitmonchan
            "link trade": "gengar",
            "leafgreen": "ninetales",  # a LeafGreen line, not wild itself
            "second save": "kabuto",
        }
        for how, name in expect.items():
            self.assertIn(name, self.table[how], how)

    def test_ghost_marowak_is_not_a_static(self):
        marowak = next(r for r in self.data["species"] if r["species"] == "marowak")
        self.assertEqual(marowak["static"], [])

    def test_game_corner_prizes_are_firered_side(self):
        prizes = [r["species"] for r in self.data["species"]
                  if any(g["kind"] == "prize" for g in r["gift"])]
        self.assertEqual(prizes, ["clefairy", "abra", "scyther", "porygon", "dratini"])


if __name__ == "__main__":
    unittest.main()

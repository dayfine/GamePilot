"""Dex Collection's committed needs.json against make_frlg_dex_needs.py.

Run from the repo root:

    python3 -m unittest src/games/pokemon/frlg/assets/extract/test_make_frlg_dex_needs.py
"""

import collections
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_frlg_dex_needs as make  # noqa: E402


def lines():
    with open(make.NEEDS, encoding="utf-8") as f:
        return {l["species"]: l for l in json.load(f)["needs"]}


class DexNeedsTest(unittest.TestCase):
    def test_committed_file_is_the_scripts(self):
        with open(make.NEEDS, encoding="utf-8") as f:
            self.assertEqual(f.read(), make.build(make.B_CHOICES))

    def test_every_dex_species_once(self):
        with open(make.obtain.OUTPUT, encoding="utf-8") as f:
            dex = [r["species"] for r in json.load(f)["species"]]
        named = [s for l in lines().values() for s in [l["species"]] + l.get("also", [])]
        twice = [s for s, n in collections.Counter(named).items() if n > 1]
        self.assertEqual(twice, [])
        self.assertEqual([s for s in dex if s not in named], [])

    def test_a_stage_not_wild_is_a_copy_of_the_lines_first(self):
        caterpie = lines()["caterpie"]
        self.assertEqual((caterpie["wanted"], caterpie["also"]), (2, ["butterfree"]))
        self.assertNotIn("also", lines()["metapod"])

    def test_trade_evolutions_need_a_trade(self):
        for name in ["alakazam", "machamp", "golem", "gengar"]:
            self.assertEqual(lines()[name]["needs"], "link trade", name)
            self.assertIsNone(lines()[name]["checkpoint"], name)

    def test_hand_lines_win(self):
        horsea = lines()["horsea"]
        self.assertNotIn("generated", horsea)
        self.assertEqual(horsea["also"], ["seadra"])
        self.assertNotIn("seadra", lines())


if __name__ == "__main__":
    unittest.main()

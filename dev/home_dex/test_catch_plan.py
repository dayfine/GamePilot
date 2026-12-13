"""catch_plan.py on a made-up tracker of four species and three small PokeAPI CSVs: a species
in an SV dex goes to the SV file under its first dex, a shared slot is listed again in the
SwSh file's second block, a species in a SwSh dex only goes to the SwSh file, and one in
neither goes to the elsewhere file with a `?`. A species listed twice in the tracker fails
the checks.

  python3 -m unittest dev/home_dex/test_catch_plan.py
"""

import contextlib
import csv
import io
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import catch_plan  # noqa: E402

TRACKER_COLS = ["section", "national_dex", "paldea_no", "box", "slot", "name_en",
                "name_zh_hant", "odd_box_status", "odd_box_slots", "eligible_odd_box_slots"]
TRACKER = [
    ["sv_only", "907", "2", "286", "30", "Floragato", "蒂蕾喵", "eligible", "61/2", "61/2"],
    ["swsh_sv_overlap", "194", "-", "262", "1", "Wooper", "烏波", "blocked", "13/14", "-"],
    ["swsh_only", "618", "-", "273", "5", "Stunfisk", "泥巴魚", "absent", "-", "-"],
    ["sv_only", "151", "-", "276", "1", "Mew", "夢幻", "absent", "-", "-"],
]
POKEDEXES = "id,region_id,identifier,is_main_series\n27,8,galar,1\n31,10,paldea,1\n" \
            "28,8,isle-of-armor,1\n29,8,crown-tundra,1\n32,10,kitakami,1\n33,10,blueberry,1\n"
DEX_NUMBERS = "species_id,pokedex_id,pokedex_number\n907,31,2\n194,31,54\n194,32,7\n" \
              "194,27,100\n618,27,226\n"
SPECIES = "id,identifier,evolves_from_species_id,is_baby\n906,sprigatito,,0\n" \
          "907,floragato,906,0\n194,wooper,,0\n618,stunfisk,,0\n151,mew,,0\n"


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def read_tsv(path):
    with open(path, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f, delimiter="\t"))


class CatchPlan(unittest.TestCase):
    def run_plan(self, tracker_rows):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        d = folder.name
        write(os.path.join(d, "data", "pokedexes", "pokedexes.csv"), POKEDEXES)
        write(os.path.join(d, "data", "dexnums", "pokemon_dex_numbers.csv"), DEX_NUMBERS)
        write(os.path.join(d, "data", "species", "pokemon_species.csv"), SPECIES)
        write(os.path.join(d, "missing.tsv"),
              "".join("\t".join(r) + "\n" for r in [TRACKER_COLS] + tracker_rows))
        printed = io.StringIO()
        with contextlib.redirect_stdout(printed):
            code = catch_plan.main([os.path.join(d, "missing.tsv"), "--data", os.path.join(d, "data"),
                                    "--out", os.path.join(d, "out"), "--prefix", "plan-"])
        files = {name: read_tsv(os.path.join(d, "out", "plan-%s.tsv" % name))
                 for name in ("sv", "swsh", "elsewhere")}
        return code, printed.getvalue(), files

    def test_each_species_lands_in_one_file(self):
        code, printed, files = self.run_plan(TRACKER)
        self.assertEqual(code, 0)
        self.assertIn("sv: 2  swsh: 1  elsewhere: 1  sum: 4", printed)
        self.assertEqual([(r["name_en"], r["sv_dex"], r["sv_dex_no"]) for r in files["sv"]],
                         [("Floragato", "paldea", "2"), ("Wooper", "paldea", "54")])
        self.assertEqual(files["sv"][0]["how"], "starter: evolve from Sprigatito")
        self.assertEqual(files["sv"][0]["odd_box_status"], "eligible")
        self.assertEqual(files["sv"][1]["also_in_swsh"], "galar 100")
        self.assertEqual([(r["block"], r["name_en"], r["galar_no"]) for r in files["swsh"]],
                         [("swsh_only_obtainable", "Stunfisk", "226"),
                          ("shared_slot_also_in_sv_file", "Wooper", "100")])
        self.assertEqual([(r["name_en"], r["where"]) for r in files["elsewhere"]], [("Mew", "?")])

    def test_a_species_listed_twice_fails_the_checks(self):
        code, printed, _ = self.run_plan(TRACKER + [TRACKER[0]])
        self.assertEqual(code, 1)
        self.assertIn("FAIL", printed)


if __name__ == "__main__":
    unittest.main()

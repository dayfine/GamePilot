"""Writes ../fixtures/egg_pokefinder.txt from PokeFinder's Gen 3 egg test vectors.

PokeFinder's Test/Gen3/egg3.json holds, per breeding method, every egg its
generator makes from held seed 0 (advances 0-9) and pickup seed 0 (advances
0-9) at compatibility 70, both parents 31 in every IV, TID 12345 and SID
54321. Only the Ruby/Sapphire/FireRed/LeafGreen methods apply to FRLG:

    python3 pokefinder_egg3.py egg3.json

with egg3.json fetched, at the PokeFinder commit the fixture was made from, by
    gh api -H "Accept: application/vnd.github.raw" \
        "repos/Admiral-Fish/PokeFinder/contents/Test/Gen3/egg3.json?ref=865c72d99f15d8df5ca886e79e26d860f6dc2267" \
        > egg3.json

Lines: "pokefinder METHOD HELD PICKUP : PID IVs(hp atk def spa spd spe)
INHERITANCE(same order; 0 none, 1 parent A, 2 parent B) NATURE ABILITY SHINY",
then one "pokefinder_search METHOD : COUNT HELD:PICKUP..." line per method.
"""

import json
import os
import sys

METHODS = {
    "RSFRLGBred": "m1",
    "RSFRLGBredSplit": "m2",
    "RSFRLGBredAlternate": "m3",
    "RSFRLGBredMixed": "m4",
}


def main(path):
    cases = json.load(open(path))["generate"]
    lines, searches = [], []
    for case in cases:
        method = METHODS.get(case["method"])
        if method is None:
            continue
        hits = []
        for r in case["results"]:
            ivs = " ".join(str(v) for v in r["ivs"])
            inh = " ".join(str(v) for v in r["inheritance"])
            lines.append(
                f"pokefinder {method} {r['advances']} {r['pickupAdvances']} : "
                f"{r['pid']:08x} {ivs} {inh} {r['nature']} {r['ability']} {r['shiny']}"
            )
            hits.append(f"{r['advances']}:{r['pickupAdvances']}")
        searches.append(f"pokefinder_search {method} : {len(hits)} " + " ".join(hits))
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "fixtures", "egg_pokefinder.txt")
    with open(out, "w") as f:
        f.write("\n".join(lines + searches) + "\n")


if __name__ == "__main__":
    main(sys.argv[1])

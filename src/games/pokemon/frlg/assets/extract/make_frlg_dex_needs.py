#!/usr/bin/env python3
"""Writes Dex Collection's needs ledger for all of dex #1-#150.

docs/design/FRLG-Shiny-Living-Dex.md, section 1. Reads dex_obtainability.json
(extract_frlg_dex_obtainability.py), the program's plans and its needs.json,
and writes needs.json again: the lines typed by hand (no "generated") are kept
as they are, first and in their order, and win over the generated ones; every
other species of #1-#150 gets a generated line, in dex order. Run it from the
repo root after the asset, the plans or a hand line changes:

    python3 src/games/pokemon/frlg/assets/extract/make_frlg_dex_needs.py [CHOICE,...]

CHOICE,... are the save's starter, fossil and Dojo picks (default console B's:
squirtle,omanyte,hitmonchan).

A line wants one shiny of its species, plus one for each later stage FireRed
has no source of in Kanto (wild outside the Sevii Islands, static, gift or
prize): that stage comes from evolving a copy, and is listed in "also". A stage
reached only by a link trade gets its own line, which no checkpoint catches.
"needs" says what a line needs beyond FireRed's catches: "eggs", "link trade",
"leafgreen" or "second save".
"""

import glob
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, "dev/lint")
import extract_frlg_dex_obtainability as obtain  # noqa: E402
import fmt_json  # noqa: E402

PROGRAM = "src/games/pokemon/frlg/programs/dex_collection"
NEEDS = PROGRAM + "/needs.json"
FORMAT = "gamepilot-dex-needs/1"
B_CHOICES = ["squirtle", "omanyte", "hitmonchan"]
NOT_A_CATCH = {"pc_deposit", "party_swap"}
OUT_OF_SCOPE = {"eggs", "link trade", "leafgreen", "second save"}
RULE = (
    "One shiny per species, plus one more of a line's species for each later stage FireRed has no "
    "source of in Kanto (wild outside the Sevii Islands, static, gift or prize): that stage is "
    "evolved from a copy and listed in \"also\", which a box census counts as the line. Lines typed "
    "by hand come first, in the user's order of 2026-11-30; the \"generated\" ones follow in dex "
    "order, made by assets/extract/make_frlg_dex_needs.py from assets/dex_obtainability.json. "
    "\"needs\": what the line needs beyond FireRed's catches."
)


def checkpoints():
    """{species: the last checkpoint of the program that catches it}."""
    out = {}
    for path in sorted(glob.glob(PROGRAM + "/plans/*.plan.json")):
        with open(path, encoding="utf-8") as f:
            checkpoint = json.load(f)["checkpoint"]
        for event in checkpoint["events"]:
            species = event.get("args", {}).get("species")
            if isinstance(species, str) and event.get("way") not in NOT_A_CATCH:
                out[species] = checkpoint["id"]
                break
    return out


def has_source(row, chosen):
    """FireRed has this species itself, in Kanto, on this save."""
    if any(w.startswith("kanto:") for w in row["wild"]) or row["static"]:
        return True
    return any(g.get("choice") is None or row["species"] in chosen for g in row["gift"])


def heads(rows, chosen, named):
    """{line species: [stages it supplies]}: a stage FireRed has no source of
    is evolved from a copy of its line's first stage in the dex; a stage evolved
    by trade, or with a source, heads its own line."""
    by = {r["species"]: r for r in rows}

    def first(name):
        evo = by[name]["evolves_from"]
        return first(evo["species"]) if evo and evo["species"] in by else name

    lines = {}
    for r in rows:
        evo = r["evolves_from"]
        if r["species"] in named and r["species"] not in lines:
            lines[r["species"]] = None  # a hand line's species or stage
        elif evo and evo["species"] in by and not has_source(r, chosen) and not evo["how"].startswith("trade"):
            root = lines[first(r["species"])]
            if root is None:  # the hand line does not supply it: its own line
                lines[r["species"]] = []
            else:
                root.append(r["species"])
        else:
            lines[r["species"]] = []
    return lines


def why(row, also, how):
    name = row["species"]
    if how == "link trade":
        return "%s evolves only by a link trade, not planned" % name.capitalize()
    parts = []
    if also:
        parts.append("%s not caught in Kanto: evolved from a copy" % " and ".join(a.capitalize() for a in also))
    if how == "gift" and also:
        parts.append("the gift gives one, the other copies need eggs")
    if how in OUT_OF_SCOPE:
        parts.append({"eggs": "needs eggs (a Ditto at the Day Care)", "leafgreen": "a LeafGreen line",
                      "second save": "the save's other one-time choice"}[how])
    if not parts:
        parts.append("%s in FireRed" % ("wild" if how == "wild" else how))
    return "; ".join(parts)


def needs_of(how, also, gift_only):
    if how in OUT_OF_SCOPE:
        return how
    if gift_only and also:
        return "eggs"
    return None


def categories(rows, chosen):
    return {name: h for h, names in obtain.table({"species": rows}, chosen) for name in names}


def generated(rows, chosen, catches, how, named):
    by = {r["species"]: r for r in rows}
    out = []
    for head, also in heads(rows, chosen, named).items():
        if also is None:
            continue
        row = by[head]
        line = {"species": head, "wanted": 1 + len(also), "why": why(row, also, how[head]),
                "checkpoint": catches.get(head)}
        if also:
            line["also"] = also
        need = needs_of(how[head], also, how[head] == "gift")
        if need:
            line["needs"] = need
        line["generated"] = True
        out.append(line)
    return out


def hand_named(hand):
    return {l["species"] for l in hand} | {a for l in hand for a in l.get("also", [])}


def merge(hand, gen, how):
    """The hand lines, then each generated line no hand line names. A hand line
    without "needs" gets the one its species calls for."""
    for line in hand:
        need = needs_of(how.get(line["species"]), line.get("also"), how.get(line["species"]) == "gift")
        if need and "needs" not in line:
            line["needs"] = need
    named = hand_named(hand)
    return hand + [l for l in gen if l["species"] not in named]


def build(chosen):
    """needs.json's text, as the script writes it."""
    with open(obtain.OUTPUT, encoding="utf-8") as f:
        rows = json.load(f)["species"]
    with open(NEEDS, encoding="utf-8") as f:
        hand = [l for l in json.load(f)["needs"] if not l.get("generated")]
    how = categories(rows, chosen)
    gen = generated(rows, chosen, checkpoints(), how, hand_named(hand))
    lines = merge(hand, gen, how)
    data = {"format": FORMAT, "game": "frlg", "rule": RULE, "needs": lines}
    return fmt_json.fmt(data) + "\n"


def main(argv):
    text = build(argv[1].split(",") if len(argv) > 1 else B_CHOICES)
    with open(NEEDS, "w", encoding="utf-8", newline="\n") as out:
        out.write(text)


if __name__ == "__main__":
    main(sys.argv)

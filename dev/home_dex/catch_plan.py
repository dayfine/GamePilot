#!/usr/bin/env python3
"""Catch plan from the HOME missing tracker (docs/roadmap/home-swsh-sv-dex-missing.tsv).

For each missing species: which game to get it in, by which regional dex number, in which
version, and how. Writes three TSVs beside the tracker and prints the counts and checks
(exit code 0 when every check passes):
  <prefix>sv.tsv         every missing species in an SV regional dex, listed once under the
                         first of Paldea, Kitakami, Blueberry, in that dex's order
  <prefix>swsh.tsv       block swsh_only_obtainable: missing species in no SV dex but in a
                         SwSh dex; block shared_slot_also_in_sv_file: the swsh_sv_overlap
                         rows again with the SwSh way to get them (counted in the SV file)
  <prefix>elsewhere.tsv  species in neither (header only when there are none)

  python3 -I dev/home_dex/catch_plan.py docs/roadmap/home-swsh-sv-dex-missing.tsv \
    --data DATA_DIR --out docs/roadmap --prefix home-swsh-sv-dex-catch-plan-

DATA_DIR holds three of PokeAPI's CSVs, each in its own folder (read as CSV only; this
script downloads nothing):
  pokedexes/pokedexes.csv  dexnums/pokemon_dex_numbers.csv  species/pokemon_species.csv
Fetch each from https://raw.githubusercontent.com/PokeAPI/pokeapi/master/data/v2/csv/<name>.csv
(for example `curl -sSfo DATA_DIR/pokedexes/pokedexes.csv <url>`). They are not kept in this
repo.

Regional dex numbers and evolution parents come from the CSVs. Version exclusives and
"how" come from the hand tables below, written from memory: a `?` in a note marks a claim
to check before relying on it, and "evolve from X" without "or wild" makes no claim that
the species is not also wild. odd_box_status is carried from the tracker: an `eligible`
row has a usable copy in the odd boxes and needs a move, not a catch.

  python3 -m unittest dev/home_dex/test_catch_plan.py
"""
import argparse
import collections
import csv
import os
import sys

SV_DEXES = ["paldea", "kitakami", "blueberry"]
SWSH_DEXES = ["galar", "isle-of-armor", "crown-tundra"]
SWSH_SHORT = {"galar": "galar", "isle-of-armor": "ioa", "crown-tundra": "ct"}

# ---- version exclusives (national dex numbers) -------------------------------
SV_SCARLET = {246, 247, 248, 425, 426, 434, 435, 633, 634, 635, 690, 691, 765, 874,
              936, 984, 985, 986, 987, 988, 989, 1005, 1007,
              207, 472, 408, 409, 1009, 1020, 1021}
SV_VIOLET = {371, 372, 373, 200, 429, 316, 317, 692, 693, 766, 875, 885, 886, 887,
             937, 990, 991, 992, 993, 994, 995, 1006, 1008,
             190, 424, 410, 411, 1010, 1022, 1023}
SWSH_SWORD = {83, 865, 273, 274, 275, 303, 338, 554, 555, 559, 560, 574, 575, 576,
              627, 628, 633, 634, 635, 684, 685, 766, 776, 782, 783, 784, 874, 841,
              888, 138, 139, 371, 372, 373, 127, 692, 693}
SWSH_SHIELD = {77, 78, 222, 864, 270, 271, 272, 302, 337, 453, 454, 577, 578, 579,
               629, 630, 246, 247, 248, 682, 683, 765, 780, 704, 705, 706, 875, 842,
               889, 140, 141, 443, 444, 445, 214, 690, 691}

# ---- starters ----------------------------------------------------------------
def _lines(*firsts):
    return {n for f in firsts for n in range(f, f + 9)}

# Gen 1-8 starter lines (three 3-stage lines from each first number).
OLD_STARTERS = _lines(1, 152, 252, 387, 495, 650, 722, 810)
PALDEA_STARTERS = set(range(906, 915))
GALAR_STARTERS = set(range(810, 819))

# ---- SV "how" overrides: national dex -> (how, note) --------------------------
PARADOX_NOTE = "wild in Area Zero after the main story"
SV_HOW = {
    212: ("trade evolution: Scyther holding Metal Coat", "? may also be a 5/6-star Tera raid"),
    199: ("trade evolution: Slowpoke holding King's Rock", "? may also be a Tera raid"),
    477: ("trade evolution: Dusclops holding Reaper Cloth", "? not sure it is wild in Kitakami"),
    609: ("evolve from Lampent with Dusk Stone", ""),
    671: ("evolve from Floette with Shiny Stone", ""),
    740: ("evolve from Crabrawler with Ice Stone", ""),
    758: ("evolve from Salandit (female only, Lv33)", ""),
    687: ("evolve from Inkay (Lv30, console held upside down)", ""),
    841: ("evolve from Applin with Tart Apple", "Tart Apple sold in both versions"),
    842: ("evolve from Applin with Sweet Apple", "Sweet Apple sold in both versions"),
    855: ("evolve from Sinistea with Cracked/Chipped Pot", ""),
    869: ("evolve from Milcery (hold a sweet and spin)", ""),
    849: ("evolve from Toxel (Lv30; form by nature)", ""),
    448: ("evolve from Riolu (friendship, daytime) or wild", ""),
    745: ("evolve from Rockruff (Lv25; form by time of day) or wild", ""),
    754: ("evolve from Fomantis (Lv34, daytime)", ""),
    901: ("evolve from Ursaring with Peat Block under a full moon (Kitakami)",
          "Bloodmoon Ursaluna is a static battle from Perrin's quest (Kitakami dex 150)"),
    902: ("evolve from white-striped Basculin (Kitakami) after 294 recoil damage without fainting", ""),
    923: ("evolve from Pawmo (1000 steps with Let's Go, then level up)", ""),
    925: ("evolve from Tandemaus (Lv25)", ""),
    937: ("evolve from Charcadet with Malicious Armor",
          "armor only in Violet (10 Sinistea Chips, Zapapico); the item can be traded over"),
    947: ("evolve from Bramblin (1000 steps with Let's Go)", ""),
    954: ("evolve from Rellor (1000 steps with Let's Go)", ""),
    964: ("evolve from Finizen (Lv38 while in a Union Circle with another player)",
          "needs multiplayer; ? may also be a 5/6-star Tera raid"),
    979: ("evolve from Primeape (use Rage Fist 20 times, then level up)", ""),
    982: ("evolve from Dunsparce (level up knowing Hyper Drill)", ""),
    983: ("evolve from Bisharp (defeat 3 Bisharp that hold a Leader's Crest)", ""),
    1000: ("evolve from Gimmighoul (999 Gimmighoul Coins)", ""),
    1001: ("static: shrine, after pulling the 8 purple stakes", "one per save"),
    1002: ("static: shrine, after pulling the 8 yellow stakes", "one per save"),
    1003: ("static: shrine, after pulling the 8 green stakes", "one per save"),
    1004: ("static: shrine, after pulling the 8 blue stakes", "one per save"),
    1007: ("static: second Koraidon in Area Zero after the main story", "Scarlet; one spare per save"),
    1008: ("static: second Miraidon in Area Zero after the main story", "Violet; one spare per save"),
    1011: ("evolve from Applin with Syrupy Apple (Kitakami)", ""),
    1013: ("evolve from Poltchageist with Unremarkable/Masterpiece Teacup", ""),
    1014: ("static: Kitakami, after The Teal Mask story", "one per save"),
    1015: ("static: Kitakami, after The Teal Mask story", "one per save"),
    1016: ("static: Kitakami, after The Teal Mask story", "one per save"),
    1017: ("static: The Teal Mask story", "one per save"),
    1020: ("static: Area Zero, Perrin's quest after 200 Blueberry dex entries", "Scarlet; one per save"),
    1021: ("static: Area Zero, Perrin's quest after 200 Blueberry dex entries", "Scarlet; one per save"),
    1022: ("static: Area Zero, Perrin's quest after 200 Blueberry dex entries", "Violet; one per save"),
    1023: ("static: Area Zero, Perrin's quest after 200 Blueberry dex entries", "Violet; one per save"),
    1024: ("static: The Indigo Disk story", "one per save"),
}
for _n in list(range(984, 990)) + list(range(990, 996)) + [1005, 1006]:
    SV_HOW[_n] = ("wild (paradox, Area Zero)", PARADOX_NOTE)

# Evolved species that are also common wild spawns in SV (confident ones only).
SV_WILD_EVOLVED = {130, 188, 288, 308, 323, 334, 354, 735, 552, 586, 603, 670, 666,
                   691, 822, 834, 844, 857, 247, 634, 916, 918, 922, 929, 941, 949,
                   952, 956, 966, 975, 997}

# ---- SwSh "how" overrides ----------------------------------------------------
SWSH_HOW = {
    6: ("evolve from Charmeleon", "Charmander: gift in Hop's house after the story (one per save), or raids"),
    208: ("trade evolution: Onix holding Metal Coat", "? also a wild wanderer in the Wild Area, I believe"),
    292: ("evolve Nincada at Lv20 with an empty party slot and a Poke Ball in the bag", ""),
    407: ("evolve from Roselia with Shiny Stone", ""),
    468: ("evolve from Togetic with Shiny Stone", ""),
    477: ("trade evolution: Dusclops holding Reaper Cloth", "? may also wander in the Wild Area"),
    526: ("trade evolution: Boldore", "? also a wild wanderer in the Wild Area, I believe"),
    555: ("evolve from Galarian Darumaka with Ice Stone", "Galarian form; Darumaka is Sword only"),
    562: ("wild (Galarian Yamask, Route 6)", "Unovan Yamask: in-game trade in Ballonlea for a Galarian Yamask"),
    609: ("evolve from Lampent with Dusk Stone", ""),
    618: ("wild (Galarian Stunfisk)", ""),
    678: ("evolve from Espurr (Lv25)", ""),
    687: ("evolve from Inkay (Lv30, console held upside down)", ""),
    758: ("evolve from Salandit (female only, Lv33)", ""),
    768: ("evolve from Wimpod (Lv30)", ""),
    772: ("gift: Battle Tower, after becoming Champion", "one per save; cannot breed. Silvally needs its own Type: Null"),
    773: ("evolve from Type: Null (friendship)", "the gift Type: Null is one per save; Type: Null and Silvally are both missing, so two gifts or a trade"),
    841: ("evolve from Applin with Tart Apple", "Tart Apple is Sword only (item can be traded over)"),
    842: ("evolve from Applin with Sweet Apple", "Sweet Apple is Shield only (item can be traded over)"),
    849: ("evolve from Toxel (Lv30; form by nature)", "Toxel: gift at the Route 5 nursery, or wild/raids"),
    855: ("evolve from Sinistea with Cracked/Chipped Pot", ""),
    864: ("evolve from Galarian Corsola (Lv38)", "Corsola is Shield only"),
    869: ("evolve from Milcery (hold a sweet and spin)", ""),
    880: ("fossil: Fossilized Bird + Drake, Route 6", "fossils from the Digging Duo; Bird/Drake commoner in Sword"),
    881: ("fossil: Fossilized Bird + Dino, Route 6", "fossils from the Digging Duo"),
    882: ("fossil: Fossilized Fish + Drake, Route 6", "fossils from the Digging Duo"),
    883: ("fossil: Fossilized Fish + Dino, Route 6", "fossils from the Digging Duo; Fish/Dino commoner in Shield"),
    888: ("static: Energy Plant, post-game story", "Sword only; one per save"),
    889: ("static: Energy Plant, post-game story", "Shield only; one per save"),
    890: ("static: main story (cannot be missed)", "one per save"),
}

# ---- regional forms: which form a slot wants ---------------------------------
# national dex -> note.  For a shared (swsh_sv_overlap) slot the copy must be a
# form that exists in SwSh.
REGIONAL_FORMS = {
    27: "Kantonian or Alolan both register; Alolan Sandshrew is Violet only (Blueberry)",
    75: "Kantonian or Alolan both register",
    109: "single form; evolves to Kantonian Weezing in SV, Galarian in SwSh",
    157: "SV evolves the Johtonian form; Hisuian only from Legends: Arceus (also registers)",
    194: "shared slot wants JOHTONIAN Wooper (Paldean Wooper cannot enter SwSh); Johtonian is wild in Kitakami and in Galar",
    199: "Johtonian or Galarian both register",
    211: "shared slot wants JOHTONIAN Qwilfish (Hisuian cannot enter SwSh)",
    215: "shared slot wants JOHTONIAN Sneasel (Hisuian cannot enter SwSh)",
    503: "SV evolves the Unovan form; Hisuian only from Legends: Arceus (also registers)",
    555: "SwSh-only slot: Galarian Darmanitan (Sword) is the native one; Unovan by transfer also registers",
    562: "SwSh-only slot: Galarian Yamask is the native one; Unovan via Ballonlea trade",
    618: "SwSh-only slot: Galarian Stunfisk is the native one",
    628: "shared slot wants UNOVAN Braviary (Hisuian cannot enter SwSh)",
    705: "shared slot wants KALOSIAN Sliggoo (Hisuian cannot enter SwSh)",
    706: "shared slot wants KALOSIAN Goodra (Hisuian cannot enter SwSh)",
    713: "shared slot wants KALOSIAN Avalugg (Hisuian cannot enter SwSh)",
    724: "SV evolves the Alolan form; Hisuian only from Legends: Arceus (also registers)",
    864: "Cursola evolves only from Galarian Corsola",
    901: "standard Ursaluna or Bloodmoon both register",
    902: "evolves only from white-striped Basculin",
}

# ---- species obtainable in neither SV nor SwSh (for catch-plan-elsewhere) -----
ELSEWHERE = {}  # national dex -> where; unknown species get "?"

OUT_COLS_SV = ["sv_dex", "sv_dex_no", "paldea_no", "kitakami_no", "blueberry_no",
               "national_dex", "name_en", "name_zh_hant", "section", "home_box",
               "home_slot", "odd_box_status", "version", "how", "also_in_swsh",
               "swsh_version", "shared_slot", "regional_form", "note"]
OUT_COLS_SWSH = ["block", "swsh_dex", "swsh_dex_no", "galar_no", "ioa_no", "ct_no",
                 "national_dex", "name_en", "name_zh_hant", "section", "home_box",
                 "home_slot", "odd_box_status", "version", "how", "shared_slot",
                 "regional_form", "note"]
OUT_COLS_ELSE = ["national_dex", "name_en", "name_zh_hant", "section", "home_box",
                 "home_slot", "odd_box_status", "where", "note"]


BABIES = set()  # baby species ids, filled from pokemon_species.csv


def read_csv(path):
    with open(path, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def load_data(data_dir):
    dex_id = {r["identifier"]: r["id"] for r in
              read_csv(os.path.join(data_dir, "pokedexes", "pokedexes.csv"))}
    wanted = {dex_id[d]: d for d in SV_DEXES + SWSH_DEXES}
    numbers = collections.defaultdict(dict)  # nat -> dex name -> number
    for r in read_csv(os.path.join(data_dir, "dexnums", "pokemon_dex_numbers.csv")):
        if r["pokedex_id"] in wanted:
            numbers[int(r["species_id"])][wanted[r["pokedex_id"]]] = int(r["pokedex_number"])
    parent, ident = {}, {}
    BABIES.clear()
    for r in read_csv(os.path.join(data_dir, "species", "pokemon_species.csv")):
        ident[int(r["id"])] = r["identifier"]
        if r["is_baby"] == "1":
            BABIES.add(int(r["id"]))
        if r["evolves_from_species_id"]:
            parent[int(r["id"])] = int(r["evolves_from_species_id"])
    return numbers, parent, ident


def version_of(nat, first, second, names):
    if nat in first:
        return names[0]
    if nat in second:
        return names[1]
    return "both"


def parent_name(nat, parent, ident, input_names):
    p = parent[nat]
    return input_names.get(p) or ident[p].replace("-", " ").title()


def sv_how(nat, parent, ident, names):
    if nat in SV_HOW:
        return SV_HOW[nat]
    if nat in PALDEA_STARTERS:
        return ("starter: evolve from %s" % parent_name(nat, parent, ident, names),
                "one starter line per save (Scarlet and Violet saves give two); "
                "the third by trade, then breed")
    if nat in OLD_STARTERS:
        tip = "base stage is wild in the Blueberry Terarium after that biome's BBQ starter upgrade"
        if nat in parent:
            return ("evolve from %s" % parent_name(nat, parent, ident, names), tip)
        return ("wild (Blueberry Terarium)", tip)
    if nat in parent and parent[nat] in BABIES:
        return ("wild (or evolve from baby %s)" % parent_name(nat, parent, ident, names), "")
    if nat in parent:
        base = "evolve from %s" % parent_name(nat, parent, ident, names)
        return (base + " or wild" if nat in SV_WILD_EVOLVED else base, "")
    return ("wild", "")


def swsh_how(nat, parent, ident, names):
    if nat in SWSH_HOW:
        return SWSH_HOW[nat]
    if nat in GALAR_STARTERS:
        how = ("starter" if nat not in parent
               else "starter: evolve from %s" % parent_name(nat, parent, ident, names))
        return (how, "one starter line per save; the others by trade, then breed")
    if nat in parent and parent[nat] in BABIES:
        return ("wild (or evolve from baby %s)" % parent_name(nat, parent, ident, names), "")
    if nat in parent:
        return ("evolve from %s (or wild/raid)" % parent_name(nat, parent, ident, names), "")
    return ("wild", "")


def join_notes(*parts):
    return "; ".join(p for p in parts if p)


def swsh_numbers(nums):
    return ", ".join("%s %03d" % (SWSH_SHORT[d], nums[d]) for d in SWSH_DEXES if d in nums)


def shared_slot_text(row, sv_version, swsh_version):
    if row["section"] != "swsh_sv_overlap":
        return ""
    return ("yes: one copy must enter both Sword and Violet; SwSh-legal form; "
            "sure source = caught in SwSh (%s), else SV (%s) copy checked in HOME"
            % (swsh_version, sv_version))


def build(rows, numbers, parent, ident):
    names = {int(r["national_dex"]): r["name_en"] for r in rows}
    sv, swsh, shared_view, other = [], [], [], []
    for r in rows:
        nat = int(r["national_dex"])
        nums = numbers.get(nat, {})
        common = {"national_dex": nat, "name_en": r["name_en"],
                  "name_zh_hant": r["name_zh_hant"], "section": r["section"],
                  "home_box": r["box"], "home_slot": r["slot"],
                  "odd_box_status": r["odd_box_status"],
                  "regional_form": REGIONAL_FORMS.get(nat, "")}
        sv_dex = next((d for d in SV_DEXES if d in nums), None)
        swsh_dex = next((d for d in SWSH_DEXES if d in nums), None)
        sv_ver = version_of(nat, SV_SCARLET, SV_VIOLET, ("scarlet", "violet"))
        sw_ver = version_of(nat, SWSH_SWORD, SWSH_SHIELD, ("sword", "shield"))
        shared = shared_slot_text(r, sv_ver, sw_ver)
        swsh_cols = {"swsh_dex": SWSH_SHORT.get(swsh_dex, ""),
                     "swsh_dex_no": nums.get(swsh_dex, ""),
                     "galar_no": nums.get("galar", ""),
                     "ioa_no": nums.get("isle-of-armor", ""),
                     "ct_no": nums.get("crown-tundra", "")}
        if sv_dex:
            how, note = sv_how(nat, parent, ident, names)
            if r["paldea_no"] not in ("-", "") and int(r["paldea_no"]) != nums.get("paldea"):
                note = join_notes(note, "? input paldea_no %s differs from PokeAPI" % r["paldea_no"])
            sv.append(dict(common, sv_dex=sv_dex, sv_dex_no=nums[sv_dex],
                           paldea_no=nums.get("paldea", ""),
                           kitakami_no=nums.get("kitakami", ""),
                           blueberry_no=nums.get("blueberry", ""),
                           version=sv_ver, how=how, also_in_swsh=swsh_numbers(nums),
                           swsh_version=sw_ver if swsh_dex else "",
                           shared_slot=shared, note=note))
            if shared and swsh_dex:
                h, n = swsh_how(nat, parent, ident, names)
                shared_view.append(dict(common, block="shared_slot_also_in_sv_file",
                                        version=sw_ver, how=h, shared_slot=shared,
                                        note=n, **swsh_cols))
        elif swsh_dex:
            h, n = swsh_how(nat, parent, ident, names)
            flag = "no: SwSh entry only; any copy HOME lets into Sword/Shield"
            swsh.append(dict(common, block="swsh_only_obtainable", version=sw_ver,
                             how=h, shared_slot=flag, note=n, **swsh_cols))
        else:
            where = ELSEWHERE.get(nat, "?")
            other.append(dict(common, where=where,
                              note="" if where != "?" else "? not in an SV or SwSh regional dex; add to ELSEWHERE"))
    sv.sort(key=lambda x: (SV_DEXES.index(x["sv_dex"]), x["sv_dex_no"]))
    order = [SWSH_SHORT[d] for d in SWSH_DEXES]
    for lst in (swsh, shared_view):
        lst.sort(key=lambda x: (order.index(x["swsh_dex"]), x["swsh_dex_no"]))
    other.sort(key=lambda x: x["national_dex"])
    return sv, swsh, shared_view, other


def write_tsv(path, cols, rows):
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\n")
        w.writerow(cols)
        for r in rows:
            w.writerow([r.get(c, "") for c in cols])


def check_and_summarize(rows, sv, swsh, shared_view, other):
    out, ok = [], True
    src = {int(r["national_dex"]): r["name_en"] for r in rows}
    primary = sv + swsh + other
    seen = collections.Counter(r["national_dex"] for r in primary)
    dup = [n for n, c in seen.items() if c > 1]
    total_ok = len(primary) == len(rows) and set(seen) == set(src) and not dup
    names_ok = all(src.get(r["national_dex"]) == r["name_en"] for r in primary + shared_view)
    ok = total_ok and names_ok and len(src) == len(rows)
    out.append("input rows: %d" % len(rows))
    out.append("sv: %d  swsh: %d  elsewhere: %d  sum: %d"
               % (len(sv), len(swsh), len(other), len(primary)))
    out.append("check sum == input and no species in two files: %s" % ("PASS" if total_ok else "FAIL %s" % dup))
    out.append("check national_dex/name match input: %s" % ("PASS" if names_ok else "FAIL"))
    c = collections.Counter(r["sv_dex"] for r in sv)
    out.append("SV blocks: " + ", ".join("%s %d" % (d, c[d]) for d in SV_DEXES))
    c = collections.Counter(r["swsh_dex"] for r in swsh)
    out.append("SwSh blocks: " + ", ".join("%s %d" % (d, c[d]) for d in ("galar", "ioa", "ct")))
    out.append("elsewhere: %d" % len(other))
    c = collections.Counter(r["version"] for r in sv)
    out.append("SV version: scarlet %d, violet %d, both %d" % (c["scarlet"], c["violet"], c["both"]))
    c = collections.Counter(r["version"] for r in swsh)
    out.append("SwSh version (swsh file): sword %d, shield %d, both %d" % (c["sword"], c["shield"], c["both"]))
    c = collections.Counter(r["version"] for r in shared_view)
    out.append("shared slots (second block of swsh file, also listed in sv file): %d; SwSh version: sword %d, shield %d, both %d"
               % (len(shared_view), c["sword"], c["shield"], c["both"]))
    for label, lst in (("sv", sv), ("swsh", swsh), ("elsewhere", other)):
        c = collections.Counter(r["odd_box_status"] for r in lst)
        out.append("odd_box_status in %s: %s" % (label, ", ".join("%s %d" % kv for kv in sorted(c.items()))))
    q = [(f, r) for f, lst in (("sv", sv), ("swsh", swsh), ("swsh/shared", shared_view), ("elsewhere", other))
         for r in lst if "?" in r.get("note", "") or r.get("where") == "?"]
    out.append("rows with ? (%d):" % len(q))
    out.extend("  %s\t%d\t%s\t%s" % (f, r["national_dex"], r["name_en"], r.get("note", "")) for f, r in q)
    return ok, out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("missing_tsv")
    ap.add_argument("--data", required=True, help="folder with dexnums/, pokedexes/, species/")
    ap.add_argument("--out", required=True, help="output folder")
    ap.add_argument("--prefix", default="catch-plan-", help="file name before sv.tsv, swsh.tsv, elsewhere.tsv")
    a = ap.parse_args(argv)
    with open(a.missing_tsv, newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f, delimiter="\t"))
    numbers, parent, ident = load_data(a.data)
    sv, swsh, shared_view, other = build(rows, numbers, parent, ident)
    os.makedirs(a.out, exist_ok=True)
    write_tsv(os.path.join(a.out, a.prefix + "sv.tsv"), OUT_COLS_SV, sv)
    write_tsv(os.path.join(a.out, a.prefix + "swsh.tsv"), OUT_COLS_SWSH, swsh + shared_view)
    write_tsv(os.path.join(a.out, a.prefix + "elsewhere.tsv"), OUT_COLS_ELSE, other)
    ok, lines = check_and_summarize(rows, sv, swsh, shared_view, other)
    sys.stdout.write("\n".join(lines) + "\n")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())

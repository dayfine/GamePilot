# Pokémon HOME box layout for SwSh Base + Full SV Pokédexes

This plan organizes a single Pokémon HOME living-dex slice into **3 disjoint sections (24 boxes, 672 standard species)** so that, together with the living dex's odd boxes for Gen 8 and Gen 9 ([Sync from odd boxes](#sync-from-odd-boxes)), one box layout covers **SwSh Base Galar (400)** and **Full SV** (**Paldea 400 + Kitakami 200 + Blueberry 240**), with minimum box transfers for each milestone.

Machine-readable species lists and index offsets live in [`home-swsh-sv-dex-boxes.json`](home-swsh-sv-dex-boxes.json).

## 3-section HOME box layout

All boxes assume HOME's standard capacity of **30 Pokémon per box**.

| Section | JSON key | Species | Boxes | Slots used in last box | Contents |
|---|---|---:|---:|---:|---|
| 1. Shared overlap | `swsh_sv_overlap` | 244 | 9 | 4 / 30 | `Galar 400 ∩ Full SV (std)` (sorted ascending by National Dex) |
| 2. SwSh-only | `swsh_only` | 128 | 5 | 8 / 30 | `Galar 400 \ Full SV (std)`, without National Dex 810–898 (sorted ascending by National Dex) |
| 3. SV-only (DLC-first) | `sv_only` | 300 | 10 | 30 / 30 | `Full SV (std) \ Galar 400`, without National Dex 906–1025 (ordered by DLC milestone priority) |
| **Total (standard)** | — | **672** | **24** | — | With the odd boxes, covers Galar 400 + Paldea 400 + Kitakami 200 + Blueberry 240 |

Inside `swsh_sv_overlap`, the 244 species already contribute **244/400 Galar**, **143/400 Paldea**, **105/200 Kitakami**, and **76/240 Blueberry**. Odd boxes 81–89 add 117 Gen 9 species (**103 Paldea**, **18 Kitakami**, **10 Blueberry**); odd boxes 73–79 add 28 Galar species.

## Sync from odd boxes

The living dex keeps its canonical copies in the odd HOME boxes from 21 on: box 2k+19
holds National Dex 30(k−1)+1 to 30k. The game-only generations sync straight
from there instead of being boxed again. `odd_box_sync` in the layout JSON
records which ranges and boxes, and the planner lists them for each
milestone (`sync_from_odd_boxes`).

| Game | Synced from odd boxes | Species in the section's range | Stays in the designed boxes |
|---|---|---|---|
| SV | National Dex 906–1025 from boxes 81, 83, 85, 87, 89 (25, 30, 30, 28 and 4 layout species; boxes 81 and 89 also hold three Hisuian species and Pecharunt) | 117 `sv_only` species | the 300 other `sv_only` species, and `swsh_sv_overlap` |
| SwSh | National Dex 810–898 from boxes 73 (810 only), 75, 77, 79 (11, 10 and 7 `swsh_only` species) | 28 `swsh_only` species | the 128 other `swsh_only` species, and `swsh_sv_overlap` |

Shared species, Gen 8 ones included, stay in `swsh_sv_overlap`, since one copy
there registers in both games. No `swsh_sv_overlap` species is above 898.
Kleavor, Ursaluna, Basculegion and Overqwil (900–904) stay in `sv_only`.

### Projection from the missing tracker

The counts below come from [`home-swsh-sv-dex-missing.tsv`](home-swsh-sv-dex-missing.tsv)
as it stood on December 9 (318 rows, the state the layout was synced in) and
the regional dexes.
“Eligible” is the tracker's `odd_box_status`.

| Regional dex | In the layout, filled | Missing | Gen 9 eligible in odd boxes | Gen 9 blocked / absent | Other `sv_only` eligible | Shared eligible | Shared blocked | With every eligible copy |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Paldea | 240 | 160 | 52 | 8 / 4 | 18 | 31 | 19 | **341** |
| Kitakami | 134 | 66 | 14 | 0 / 0 | 12 | 24 | 12 | **184** |
| Blueberry (240) | 155 | 85 | 3 | 0 / 4 | 31 | 14 | 9 | **203** |

The four absent Paldea species are Meowscarada, Skeledirge, Iron Treads and
Koraidon; Blueberry's are Gouging Fire, Raging Bolt, Iron Boulder and Iron
Crown, plus Brionne outside Gen 9. Across all missing rows, 59 Gen 9 species
have an eligible odd-box copy. A shared copy blocked only for the shared
slot may still enter SV, so the shared-blocked column is an upper bound on
top of the last one.

Scarlet reads 239 Paldea caught and Violet 263 after the layout was synced
into both; 290 earns 3 Exp. Candy L. Syncing boxes 81–89 alone adds up to
52 Paldea entries to Scarlet, about **291**, assuming the 239 are the layout's
species. Violet gains at least as many as it has not yet registered.

For SwSh, 20 of the 28 `swsh_only` species in 810–898 are missing: 17
eligible in odd boxes 75–79, Nickit blocked, and Orbeetle and Zamazenta
absent. The other 8 were in their old slots and become spares.

Since December 29 the tracker has no row for a species synced from its odd
box. The 10 rows it keeps in those ranges (8 SV, 2 SwSh) are copies the game
can't take or that are absent; their box and slot are the odd-box slot.

### Re-pack the filled boxes

Done on December 29, 2026 (see the [pass](#december-29-2026-odd-box-re-pack)
below); this was the plan.

Removing the synced ranges leaves the first 9 boxes and the first 128
`swsh_only` slots where they were: from start 261, shared 261–269 and
SwSh-only 270–274 slots 1–8 keep all 240 filled Pokémon in place. SV-only
now starts at box 275 instead of 276, so its 209 filled Pokémon each move to
an earlier slot, at least one box earlier. The 42 Gen 9 and 8 Gen 8 copies in
old slots become spares.

Re-pack in place with the planner, with the old SV-only boxes as sources:

```sh
cd src
opam exec -- dune exec -- gamepilot home-dex-boxes home-inventory.json --destination-start 261 --source-boxes 275-289 --limit 10
```

The planner fills only empty targets and never takes a Pokémon already in
its own slot, so each batch empties slots that a later batch fills. First
move the 7 Gen 9 copies that sit on new SV-only targets (282/17, 282/19,
282/20, 282/25, 284/3, 284/4, 284/5; the plan lists them under `blocked`) to
empty slots in boxes 285–289. A simulation on the tracker's state then
places all 209 in **21 batches of ten or fewer: 216 moves in all**, against
449 to re-place every filled Pokémon in a fresh range and 418 to
empty the SV-only boxes and fill them again. Afterwards boxes 285–289 hold
only spares, and eight slots of box 274 (21–29) the leftover Gen 8 copies. Refresh the
destination snapshot and the tracker with the audit once it is saved; the
new layout then has **449 of 672 filled**, 223 missing (81 shared, 51
SwSh-only, 91 SV-only).

## `sv_only` ordering (DLC priority first)

`sv_only` is partitioned into 6 contiguous blocks (each sorted ascending by National Dex) so prefixes of `sv_only` hit the SV DLC milestones in as few boxes as possible. Dex progress counts `swsh_sv_overlap` and odd boxes 81–89 too, so the split between the two Kitakami blocks and between the two Blueberry blocks counts the Gen 9 species already synced from there:

| Block | JSON `sv_only` slice | Count | Cumulative | Cumulative boxes | Dex progress (with `swsh_sv_overlap` and odd boxes 81–89) |
|---|---|---:|---:|---:|---|
| `kitakami_blueberry_shared` | `[0:9]` | 9 | 9 | 1 | Kitakami 132/200, Blueberry 95/240 |
| `kitakami_to_150` | `[9:27]` | 18 | 27 | 1 | **Kitakami 150/200**, Blueberry 95/240, Paldea 253/400 |
| `blueberry_to_200` | `[27:132]` | 105 | 132 | 5 | **Kitakami 150/200, Blueberry 200/240**, Paldea 282/400 |
| `kitakami_to_200` | `[132:182]` | 50 | 182 | 7 | **Kitakami 200/200**, Blueberry 200/240, Paldea 308/400 |
| `blueberry_to_240` | `[182:222]` | 40 | 222 | 8 | **Kitakami 200/200, Blueberry 240/240**, Paldea 322/400 |
| `paldea_only` | `[222:300]` | 78 | 300 | 10 | **Paldea 400/400, Kitakami 200/200, Blueberry 240/240** |

Putting the 9 species in `(Kitakami ∩ Blueberry) \ Galar` first counts each of them toward both DLC dexes, keeping the **150 Kitakami + 200 Blueberry** milestone to **132 species (5 boxes)** and **200 Kitakami + 240 Blueberry** to **222 species (8 boxes)**.

## Transfer ranges by milestone

Dex counts in this table assume every assigned slot is filled. The latest
save and the odd-box projection are recorded below.

| Target milestone | Sections / slices to transfer | Total boxes | Resulting dex counts |
|---|---|---:|---|
| SwSh Base Galar 400 | `swsh_sv_overlap` (9) + `swsh_only` (5) + odd boxes 73–79 (4) | 18 | Galar 400/400 |
| SV Kitakami 150 | `swsh_sv_overlap` (9) + `sv_only[0:27]` (1) + odd boxes 81–89 (5) | 15 | Kitakami 150/200, Blueberry 95/240, Paldea 253/400 |
| SV Kitakami 150 + Blueberry 200 | `swsh_sv_overlap` (9) + `sv_only[0:132]` (5) + odd boxes 81–89 (5) | 19 | Kitakami 150/200, Blueberry 200/240, Paldea 282/400 |
| SV Full DLC (Kitakami 200 + Blueberry 240) | `swsh_sv_overlap` (9) + `sv_only[0:222]` (8) + odd boxes 81–89 (5) | 22 | Kitakami 200/200, Blueberry 240/240, Paldea 322/400 |
| SV Full Standard (Paldea 400 + Full DLC) | `swsh_sv_overlap` (9) + `sv_only[0:300]` (10) + odd boxes 81–89 (5) | 24 | Paldea 400/400, Kitakami 200/200, Blueberry 240/240 |

The exact `end_index`, box counts, and resulting dex counts are recorded under `sections[2].milestones` in [`home-swsh-sv-dex-boxes.json`](home-swsh-sv-dex-boxes.json).

## Fill the HOME boxes from spare Pokémon

The living dex uses pairs of boxes. Boxes 21 and 22 cover National Dex 001–030,
boxes 23 and 24 cover 031–060, and the pattern continues through boxes 89 and 90
(box 90 holds gifts, not spares). It began at box 1 until December 29, 2026, when
every box moved back by 20 to leave boxes 1–20 as a staging area; the dated records
below name the boxes as they were then.
The odd box in each pair holds the canonical copies. The even boxes hold
duplicates and variants. An even-box slot can be empty or contain a different
species, so read the Pokémon in each slot before assigning a move.

Scan the even boxes and HOME boxes **241–260**. The first pass used
251–260 and the even boxes. A separate audit of 241–250 found 299 Pokémon
across 251 species. Of the 180 missing species found there, 115 had a
standard copy that HOME showed as transferable to Violet. The current HOME
slot inventory determines what can fill the new layout.

### Move the spares in small batches

Use the planner, `gamepilot home-dex-boxes`, with observations from the
source boxes and the destination boxes you want to work on. It reads the
layout from this folder (`--layout` names another file) and prints JSON. Choose a separate contiguous range. The first 9 boxes hold the shared section, the next 5 hold SwSh-only, and the last
10 hold SV-only. For example, with a start of 261 the three ranges are 261–269,
270–274, and 275–284. Slots follow the species order in the layout JSON, left
to right across each row, then top to bottom. Each section starts in slot 1
of its first box.

The snapshot is a JSON object keyed by HOME box number as a string.
List 30 slots per observed box, left to right and top to bottom. Use
`null` for a verified empty slot, `"unknown"` for an unread slot, and a record
such as `{"national_dex": 194, "form": "paldean", "games": ["sv"]}` for a Pokémon.
List the games where that form can enter and cover the dex entry required by
the layout. A shared slot requires both games. Check the actual copy in
HOME when a species has multiple forms. A catalog entry for a battle-only
form does not rule out the ordinary copy. For a regional form, confirm it
can enter the required games and register the intended dex entry. For
example, use Johtonian Wooper for the shared Wooper slot.

When working from a captured source audit, add a `review` to the exact box
and slot after checking the copy in HOME. For example, a standard Gengar
can be reviewed as follows.

```json
{
  "national_dex": 94,
  "violet_blocked": false,
  "multiple_forms": true,
  "review": {"national_dex": 94, "form": "standard", "games": ["sv", "swsh"]}
}
```

The planner skips unreviewed audit records and rejects a review whose species
differs from the scan. A Violet block removes SV eligibility for that copy.

```sh
cd src
opam exec -- dune exec -- gamepilot home-dex-boxes home-inventory.json --destination-start 261 --limit 10 > batch.json
```

Move eligible spares from the boxes you already scanned. Skip unread slots,
occupied destinations, and targets for which the scan found no eligible
spare. Continue with the next available move. The planner takes spares
from the boxes `--source-boxes` lists, in that order, and reports destination
obstructions separately. The default, `241-260,22-88/2`, is this save's
arrangement: boxes 241–260 first for duplicate candidates, then the even
boxes 22–88. The destination range may cover a source box: a Pokémon there
that is not in its own slot is a spare, as in the re-pack above. The default is **at most ten moves per batch**. `--limit 10`
plans just the next batch. `--batch-size` controls the maximum per batch
when planning several batches.

1. Check the source and destination slots and start with an empty staging box.
2. Apply the selected batch in HOME. Capture its source and destination slots
   again and check that the staging box is empty.
3. Verify the batch using the original snapshot and the new observations.
   Save HOME after verification passes. Exit without saving if the batch
   fails, then restart from the last saved position.
4. Reopen HOME, check the saved placements, refresh the inventory, and plan
   the next batch. Positions already filled are skipped on the next run.

```sh
cd src
opam exec -- dune exec -- gamepilot home-dex-boxes home-inventory.json --destination-start 261 --limit 10 --verify-after after.json
```

For a multi-batch plan, keep its original input and flags and use
`--verify-batch N` to verify an individual batch. The planner verifies
the source vacancy and the destination's expected species, form, and game
eligibility. Moves and HOME saves are driven separately on the console.

### Audit what's still missing

After the move pass, scan the destination boxes and run the audit. The
audit reads only destination slots. It lists empty targets and targets
holding the wrong Pokémon or form, including the National Dex number and
exact slot for future runs or manual deposits, in National Dex order. It requires readings of
every selected target slot so an unread slot cannot be mistaken for a gap.

```sh
cd src
opam exec -- dune exec -- gamepilot home-dex-boxes final-destinations.json --destination-start 261 --audit-missing > missing.json
jq -r '.missing[] | [.section, .national_dex, .destination.box, .destination.slot] | @tsv' missing.json
```

### Resume from the latest verified save

The [destination snapshot](home-swsh-sv-dex-destination.json) records HOME
boxes 261–284 in six-slot rows; `unrecorded` is a form nobody wrote down. The [missing tracker](home-swsh-sv-dex-missing.tsv)
lists each missing species by English and Traditional Chinese name, National
Dex number, and destination section, box, and slot, in National Dex order.
Names come from
[PokeAPI’s species names](https://github.com/PokeAPI/pokeapi/blob/master/data/v2/csv/pokemon_species_names.csv).
Both use the re-packed layout's slots.

The odd-box columns record the December 4, 2026 audit of HOME boxes 1, 3, …,
69, numbered as they were then: add 20 for the box since December 29, 2026. The status is `eligible` when at least one copy can enter the required
game or games, `blocked` when HOME blocks every observed copy for that
destination, and `absent` when the scan found no copy. `unaudited` marks a
slot that was filled on December 4 and found empty later (Charmeleon, 261/2):
the scan saw a copy in its odd-box slot, but nobody checked which games take
it. A shared slot requires
the same copy to work in both Sword and Violet. Source locations are
written as box/slot, with `-` for an empty list. The TSV lists every observed
odd-box location and the subset eligible for that destination.

To resume, combine fresh source observations with the destination snapshot
and plan the next batch. After a batch survives saving and reopening,
refresh the destination snapshot and use the audit command above to
regenerate the first four tracker columns. Carry forward names and
odd-box results by National Dex number for species still missing, and
update odd-box results when those source boxes are audited again.

The dated records below, except the December 29 one, count the original
29-box, 817-slot layout, before the odd-box re-pack.

### December 29, 2026 odd-box re-pack

Species introduced in the game itself (SV 906–1025, SwSh-only 810–898) no
longer have a slot here: each game takes them from living-dex boxes 73–89.
The other SV-only and SwSh-only Pokémon moved up, so the layout is boxes
261–284. The 65 Gen 8 and Gen 9 spares left in boxes 286–289 then moved to
the even boxes beside their living-dex boxes (78, 82, 84, 86 and 88), each in
its own slot where that was free, so boxes 285–294 are empty.

26 odd-box copies that their game refuses (most came from Legends: Z-A)
were swapped for copies it takes, and four absent species were filled:
Meowscarada, Iron Hands, Archaludon and Hydrapple. Ceruledge, Capsakid and
Arctibax still have only refused copies. Spares filled six gaps: Koffing,
Bagon, Cherubi, Pidove, Bunnelby and Cutiefly.

After the pass, **557 of 672 slots are filled and 115 missing**: 31 shared,
48 SwSh-only and 36 SV-only. With the 10 odd-box species above, the tracker
lists 125. Minccino (265/6) is new in it: that slot held a second Cinccino.
Grubbin (266/20) stays in it: a Charjabug stood in that slot and is now in its own.


### December 4, 2026 stocktake

The verified HOME save has **359 of 817 assigned slots filled** and
**458 missing**. The odd-box audit found eligible copies for **293** of those
missing species. HOME blocked the copies for 152 species in their required
game or games, and 13 species were absent from the audited boxes. If all
293 eligible copies went into their assigned slots in HOME boxes 261–289,
the layout would have **652 filled and 165 missing**. The odd-box copies
were left in place during the audit.

| HOME packing milestone | Assigned slots | Verified filled | Verified missing | Eligible odd-box additions | Projected filled | Projected missing |
|---|---:|---:|---:|---:|---:|---:|
| SwSh Base Galar 400 | 400 | 147 | 253 | 169 | 316 | **84** |
| SV Kitakami 150 | 289 | 179 | 110 | 74 | 253 | **36** |
| SV Kitakami 150 + Blueberry 200 | 404 | 234 | 170 | 106 | 340 | **64** |
| SV Full DLC | 494 | 277 | 217 | 139 | 416 | **78** |
| SV Full Standard | 661 | 359 | 302 | 192 | 551 | **110** |
| Both games | 817 | 359 | 458 | 293 | 652 | **165** |

The 11-box Kitakami 150 route assigns slots to 150 Kitakami species and
139 other species. After the projected moves, those slots would contain
**131 Kitakami species**. The 36 gaps would be **19 Kitakami species and
17 other species**. The rest of the designed layout would contain **50
additional Kitakami species** in their own assigned slots. Violet can
register all 181 from across the layout. Combining them with the 70 caught
on the recorded Violet save gives a projection of **182 / 200**, assuming
the transfers register. That clears Kitakami 150 while the 11-box route
still has 19 of its assigned Kitakami species missing.

The projected layout would also supply **187 of the 240 standard Blueberry
species**, leaving up to 13 to reach 200 after those registrations. The
Blueberry count on the Violet save was unavailable for this stocktake.

### December 5, 2026 Sword transfers

The Sword pass moved **82 Sword/Shield-only species** from the
even boxes into their assigned HOME slots, including 40 confirmed in the
first pass. All batches were verified after reopening HOME with Sword.
The Sword/Shield-only section now holds **82 of 156 species**,
with **74 missing**. The full HOME layout has
**441 of 817 slots filled** and **376 missing**.
The December 4 stocktake above records the state before these moves.

### December 12, 2026 spare pass (HOME box 296)

Box 296 held 20 Pokémon. Nine filled missing slots: Roaring Moon (289/24),
Skarmory (278/30), Pignite (280/25), Dusknoir (264/23), Rotom (264/25),
Emboar (280/26), Deerling (281/5), Sawsbuck (281/6) and Kilowattrel (288/2).
The scan of boxes 261–289 found 9 more slots filled by hand since the
December 9 tracker: Charizard (261/3), Pikachu (261/4), Treecko, Grovyle and
Sceptile (279/7–9), Vigoroth (279/17), Camerupt (279/22), Altaria (279/24)
and Chesnaught (281/10). Slot 261/2 (Charmeleon) was empty and is back in the
tracker. The other 11 stayed in box 296: their species are already in their
slots, and Sword blocks Fuecoco and Dondozo. After the pass, **516 of 817
slots are filled and 301 missing**: 78 shared, 71 SwSh-only and 152 SV-only.
Boxes 261, 264, 278–281, 288 and 289 were then synced into Scarlet and
Violet.

Six of the nine moves were staged through an empty Scarlet box, at about
21 s a carry, against about 35 s for a move made one by one inside HOME.

The [destination snapshot](home-swsh-sv-dex-destination.json) was not
refreshed. It still has the December 5 state (441 filled slots); the scans
since then recorded only which slots are filled.

### December 9, 2026 spare pass (HOME box 296)

A scan of HOME boxes 261–289 found 6 slots filled by hand since the
December 8 tracker (277/17, 278/16–18, 279/13–14). Box 296 held the
newest catches; five of them filled missing slots: Oricorio (276/9),
Araquanid (266/30), Metagross (279/30), Corviknight (267/25) and Diglett
(261/13). Boxes 297–299 still hold the December 8 leftovers: species
already in their slots, two Hisuian copies (Sneasel, Sliggoo) that a
shared slot can't take, and a Falinks that Sword blocks. After the pass,
**499 of 817 slots are filled and 318 missing**: 81 shared, 71 SwSh-only
and 166 SV-only. The layout boxes were then synced into Scarlet and
Violet.

### December 8, 2026 spare pass (HOME boxes 296–300)

A fresh scan of all 29 destination boxes found **446 of 817 slots filled**;
five slots had been filled by hand since December 5. The spares in HOME boxes
296–299 (SV) and 300 (SwSh and others) filled **42 more slots**: 11 shared,
3 SwSh-only and 28 SV-only. A shared slot took a copy only when HOME showed it
transferable to both Violet and Sword. Each batch of ten or fewer moves was
checked (source empty, destination filled) before HOME saved. A rescan after
the last save found **488 of 817 filled and 329 missing** (84 shared, 71
SwSh-only, 174 SV-only); the [missing tracker](home-swsh-sv-dex-missing.tsv)
now lists those 329. Box 295 holds four more SV-eligible Pokémon (Milotic,
Porygon2, Porygon-Z, Heracross) whose species were already placed.

### Ten-move console trial

On Console A, the limited plan moved Charmander from box 251 slot 2 to box
261 slot 1 and nine Pokémon from even box 32 into box 264 slots 13–21.
The trial staged the transfers in an empty Violet Box 1 and verified all
ten source vacancies and destination identities against screenshots.
The other slots in the four HOME boxes matched their pre-trial contents,
and Violet Box 1 was empty again. After exiting without saving, all four
HOME boxes matched their pre-trial contents when reopened.

The first saved batch moved the same ten Pokémon in the optimized order.
HOME confirmed the save. The separate destination audit scanned all 29
boxes after reopening and found **10 of 817 slots filled**. The 807 unfilled
slots are 234 shared, 156 SwSh-only, and 417 SV-only. The audit describes
current placements so later spare passes can reduce that list.

### Move efficiency and runtime by milestone

The ten-move trial took **3 min 34 sec** from the first selected Pokémon
through the final screenshot. The wire log recorded **348 button presses**,
including 40 pickups and drops. The batch staged each Pokémon in the
matching Violet slot, then unloaded in destination-slot order.

The planner now compares source-first and destination-first routing with
staging batches capped at ten by default. With a larger cap it also
compares grouping at 15, 20, and 25 moves where they fit. It groups pickups and drops by box and can
choose staging slots near the HOME pane, then order pickups and drops by
cursor travel. The report's `routing.batches` gives the staging slots and
the two visit orders. Empty the staging box between batches. Use
`--milestone kitakami_150` or another milestone from `--help` to restrict
moves and estimates to that target without changing the destination layout.
For a milestone audit, scan just that milestone’s destination slots.

For the same ten moves, the model reduces in-box cursor presses from 282
to 220 (**22% fewer**) and keeps four box visits and 40 pickups and drops.
The input savings are about **22 seconds** at the trial's scripted pace.
The resulting move estimate is **2 min 11 sec to 2 min 35 sec** with
8–14 seconds per box visit. The saved console run used exactly 220 in-box
cursor presses and 40 pickups and drops.

The tables in this section model the original 817-slot layout. The table models an empty destination layout and one eligible extra for
every target, in its National Dex slot in the even source box. The planner
uses 0.36 seconds per cursor input, 0.50 seconds per pickup or drop, and
8–14 seconds per HOME box visit. The fill column includes staging,
navigation, and a 30–45 second save and reopen allowance per ten-move batch.
Inventory scanning, manual verification, and acquiring missing Pokémon add
time. Run the planner on the observed inventory for the available move count
and a batch estimate.

| Milestone | Target Pokémon | Fill and save in HOME | Register in game and return to HOME |
|---|---:|---:|---:|
| SwSh Base Galar 400 | 400 | 107–131 min | 5–7 min for 15 boxes in one range, projected |
| SV Kitakami 150 | 289 | 78–95 min | 6–9 min for 11 boxes in two ranges |
| SV Kitakami 150 + Blueberry 200 | 404 | 110–135 min | 7–10 min for 15 boxes in two ranges |
| SV Full DLC | 494 | 136–168 min | 8–11 min for 18 boxes in two ranges |
| SV Full Standard | 661 | 182–224 min | 9–12 min for 23 boxes in two ranges |
| All SwSh and SV boxes | 817 | 222–272 min (3 h 42 min–4 h 32 min) | 14–20 min across both games, including the SwSh projection |

Registration estimates use the December 2 Scarlet round trip of HOME boxes
241–250. Ten boxes took **4 min 45 sec** end to end, with steady-state
deposit and return at about **14 seconds per box** combined. The ranges above
allow 2–3 minutes per contiguous run for launch, both saves, and closing,
plus 13–17 seconds per box. At destination start 261, SwSh uses boxes
261–274 and odd boxes 73–79. SV uses 261–269, the relevant prefix starting
at 275, and odd boxes 81–89.
The current round-trip runner handles one contiguous range in SV at a time.
Each row is a standalone estimate from an empty layout. For a later
milestone on the same collection, reuse filled boxes and calculate only
the outstanding moves.

## Paldea numbers in the missing tracker

[`home-swsh-sv-dex-missing.tsv`](home-swsh-sv-dex-missing.tsv) carries a `paldea_no` column
(regional number from [PokeAPI's Paldea list](https://pokeapi.co/api/v2/pokedex/paldea/), `-`
for species outside the Paldea dex). 43 of its rows are Paldea species; the other 357 Paldea
species have their layout slot or odd-box slot filled. Of the 43,
`odd_box_status` `eligible` rows (16) are the pool for moving species into Scarlet and Violet;
`blocked` rows in `swsh_sv_overlap` (8) are worth a recheck, since Sword alone may have blocked
them. It does not say which entries each game has registered; the plan to reach 290 caught in
each game is [issue 1287](https://github.com/dayfine/GamePilot/issues/1287).

## Catch plan

Three files list where to get each of the tracker's 125 missing species:

- [`home-swsh-sv-dex-catch-plan-sv.tsv`](home-swsh-sv-dex-catch-plan-sv.tsv): the 75 species
  in an SV regional dex, each once, under Paldea (43), Kitakami (10) or Blueberry (22) in that
  dex's order. 8 are Scarlet only and 7 Violet only.
- [`home-swsh-sv-dex-catch-plan-swsh.tsv`](home-swsh-sv-dex-catch-plan-swsh.tsv): the 50
  species in a SwSh dex and no SV dex, all in the Galar dex (2 Sword only, 1 Shield only). A
  second block repeats the 31 shared-slot species with the SwSh way to get them; those are
  counted in the SV file.
- [`home-swsh-sv-dex-catch-plan-elsewhere.tsv`](home-swsh-sv-dex-catch-plan-elsewhere.tsv):
  species in neither. It has no rows.

`odd_box_status` is carried from the tracker. The 64 `eligible` rows have a usable copy in the
odd boxes and need a move, not a catch; the other 61 have no usable copy on record.

Regional dex numbers and evolution parents come from PokeAPI's CSVs. Version exclusives and the
`how` column come from a hand table written from memory, so check a row before relying on it.
A `?` in `note` marks an unsure claim (2 rows: Gigalith, Steelix).
A shared slot needs one copy that enters both Sword and Violet in a form SwSh knows. A copy
caught in Sword or Shield is the sure source. A SwSh-legal form caught in SV should also work,
but that is unverified: check one in HOME before catching many.

Regenerate the three files after the tracker changes (the script's header says how to fetch
the CSVs into `DATA_DIR`):

```sh
python3 -I dev/home_dex/catch_plan.py docs/roadmap/home-swsh-sv-dex-missing.tsv \
  --data DATA_DIR --out docs/roadmap --prefix home-swsh-sv-dex-catch-plan-
```

## Living index as the sync source (comparison, December 12, 2026)

An open proposal, not a decision: drop the layout boxes and sync each game straight from the
living index in the odd boxes, leaving behind what the game can't take. A is today's design
(layout boxes 261–289, plus the odd boxes for Gen 8 and Gen 9). B is the odd boxes only. The
numbers were computed on the December 9 tracker (318 rows), before the pass above.

| One full sync | A, SV | A, SwSh | B, SV | B, SwSh |
|---|---:|---:|---:|---:|
| HOME boxes touched | 24 | 18 | 35 | 30 |
| Carries (a box or a group, each way) | 82 | 40 | 352 | 248 |
| Button presses | 1,536 | 846 | 5,842 | 4,098 |
| Minutes with today's code | 17.6 | 11.6 | 73.8 | 60.4 |
| Odd-box slots that need an audit first | – | – | 347 in 28 boxes | 258 in 29 boxes |

Every row is modelled. The minutes use the median step times of 22 passed console sync runs;
no full sync of either design has been timed. The model's group counts match the
console's logs for odd boxes 61, 63, 65 and 67. B is slow with today's code because each odd
box is its own range with two saves; one deposit pass for all the boxes, which is not written,
models at 36.1 min for SV and 27.4 min for SwSh.

Both designs must catch the same 113 species: those with no usable copy in the layout or the
odd boxes. A also needs a copy in the layout for 130 species whose only usable copy is in an
odd box (47 SV-only, 52 shared, 31 SwSh-only), so A needs 243 more copies and B 113.

Unverified:

- The audit row: for those slots the layout holds the species, so nobody read whether the
  odd-box copy enters the game. Each one that doesn't adds to B's 113.
- The odd-box marks under Sword. Only boxes 61–67 were read on the console, with Scarlet and
  Violet (the same marks in both).
- Which regional form sits in an odd-box slot, for the 31 species where one game refuses a form.

## Notes

### Blueberry extras (entries 241–243)

Blueberry Pokédex entries 241–243 are **Walking Wake (`#1009`)**, **Iron Leaves (`#1010`)**, and **Pecharunt (`#1025`)**. They are not required for the 240-species standard Blueberry Pokédex completion rewards (Mark Charm / Perrin's 200-species unlock), and are listed separately in `sv_blueberry_extras` (`[1009, 1010, 1025]`). They fall in the Gen 9 range, so syncing odd boxes 87 and 89 registers them in SV as well.

### Perrserker and regional forms

- **Perrserker (`#863`)** sits in `swsh_only`. Although Galarian Meowth and Perrserker can be transferred into SV, Perrserker is not part of the Paldea, Kitakami, or Blueberry Pokédex, so SV never needs it for dex completion.
- **Regional forms in `swsh_sv_overlap`**: several overlap species have forms introduced after Gen 8 that cannot enter SwSh (for example, Paldean Wooper `#194`, Hisuian Qwilfish `#211`, Hisuian Sneasel `#215`, White-Striped Basculin `#550`, and Hisuian Growlithe/Arcanine `#58`/`#59`). Store a **SwSh-compatible form** (standard/Kantonian/Johtonian/Galarian/Alolan as permitted in SwSh) in `swsh_sv_overlap` so the exact same 9 boxes deposit cleanly into both SwSh and SV and register the species entry in both games.

## Appendix — Pokémon Violet save on Console A

Scanned in-game on 2026-12-04 from the Mossui Town save. The lists include entries marked **Caught** on each shelf. The game reports the **Battled** count separately.

| Pokédex | Caught | Battled |
|---|---:|---:|
| Paldea | 134 / 400 | 139 |
| Kitakami | 70 / 200 | 76 |

The scan found Paldean Wooper at Paldea No. 053, while Kitakami No. 005 (Johtonian Wooper) was unfilled on this save. Regional and National numbers follow [PokeAPI’s Paldea list](https://pokeapi.co/api/v2/pokedex/paldea/) and [Kitakami list](https://pokeapi.co/api/v2/pokedex/kitakami/).

### Paldea caught entries

| Regional No. | Pokémon | National No. |
|---:|---|---:|
| 001 | Sprigatito | 906 |
| 004 | Fuecoco | 909 |
| 014 | Nymble | 919 |
| 016 | Hoppip | 187 |
| 019 | Fletchling | 661 |
| 021 | Talonflame | 663 |
| 022 | Pawmi | 921 |
| 026 | Houndoom | 229 |
| 027 | Yungoos | 734 |
| 029 | Skwovet | 819 |
| 030 | Greedent | 820 |
| 031 | Sunkern | 191 |
| 032 | Sunflora | 192 |
| 033 | Kricketot | 401 |
| 034 | Kricketune | 402 |
| 037 | Vivillon | 666 |
| 038 | Combee | 415 |
| 043 | Happiny | 440 |
| 045 | Blissey | 242 |
| 046 | Azurill | 298 |
| 048 | Azumarill | 184 |
| 049 | Surskit | 283 |
| 050 | Masquerain | 284 |
| 051 | Buizel | 418 |
| 053 | Wooper | 194 |
| 054 | Clodsire | 980 |
| 055 | Psyduck | 54 |
| 056 | Golduck | 55 |
| 059 | Igglybuff | 174 |
| 060 | Jigglypuff | 39 |
| 061 | Wigglytuff | 40 |
| 062 | Ralts | 280 |
| 065 | Gallade | 475 |
| 066 | Drowzee | 96 |
| 067 | Hypno | 97 |
| 070 | Gengar | 94 |
| 073 | Pichu | 172 |
| 076 | Fidough | 926 |
| 081 | Bounsweet | 761 |
| 087 | Bonsly | 438 |
| 088 | Sudowoodo | 185 |
| 089 | Rockruff | 744 |
| 094 | Shinx | 403 |
| 095 | Luxio | 404 |
| 096 | Luxray | 405 |
| 097 | Starly | 396 |
| 098 | Staravia | 397 |
| 099 | Staraptor | 398 |
| 101 | Mareep | 179 |
| 102 | Flaaffy | 180 |
| 103 | Ampharos | 181 |
| 104 | Petilil | 548 |
| 105 | Lilligant | 549 |
| 107 | Breloom | 286 |
| 113 | Squawkabilly | 931 |
| 122 | Phanpy | 231 |
| 126 | Gible | 443 |
| 127 | Gabite | 444 |
| 128 | Garchomp | 445 |
| 129 | Nacli | 932 |
| 130 | Naclstack | 933 |
| 131 | Garganacl | 934 |
| 132 | Wingull | 278 |
| 133 | Pelipper | 279 |
| 136 | Arrokuda | 846 |
| 138 | Basculin | 550 |
| 141 | Meowth | 52 |
| 142 | Persian | 53 |
| 149 | Dugtrio | 51 |
| 152 | Camerupt | 323 |
| 153 | Bronzor | 436 |
| 154 | Bronzong | 437 |
| 158 | Mankey | 56 |
| 161 | Meditite | 307 |
| 162 | Medicham | 308 |
| 170 | Tadbulb | 938 |
| 175 | Croagunk | 453 |
| 176 | Toxicroak | 454 |
| 183 | Espeon | 196 |
| 186 | Glaceon | 471 |
| 188 | Dunsparce | 206 |
| 190 | Deerling | 585 |
| 191 | Sawsbuck | 586 |
| 192 | Girafarig | 203 |
| 198 | Toxel | 848 |
| 200 | Dedenne | 702 |
| 201 | Pachirisu | 417 |
| 203 | Grafaiai | 945 |
| 204 | Stantler | 234 |
| 208 | Electrode | 101 |
| 210 | Magneton | 82 |
| 211 | Magnezone | 462 |
| 212 | Ditto | 132 |
| 214 | Arcanine | 59 |
| 215 | Teddiursa | 216 |
| 216 | Ursaring | 217 |
| 217 | Zangoose | 335 |
| 218 | Seviper | 336 |
| 219 | Swablu | 333 |
| 220 | Altaria | 334 |
| 222 | Gogoat | 673 |
| 223 | Tauros | 128 |
| 228 | Zorua | 570 |
| 232 | Murkrow | 198 |
| 233 | Honchkrow | 430 |
| 234 | Gothita | 574 |
| 239 | Mimikyu | 778 |
| 240 | Klefki | 707 |
| 246 | Tropius | 357 |
| 253 | Cacturne | 332 |
| 260 | Scyther | 123 |
| 261 | Scizor | 212 |
| 263 | Flittle | 955 |
| 266 | Hippowdon | 450 |
| 274 | Larvesta | 636 |
| 281 | Tinkaton | 959 |
| 287 | Grimmsnarl | 861 |
| 297 | Sableye | 302 |
| 300 | Falinks | 870 |
| 301 | Hawlucha | 701 |
| 302 | Spiritomb | 442 |
| 309 | Glimmora | 970 |
| 310 | Rotom | 479 |
| 311 | Greavard | 971 |
| 318 | Tyranitar | 248 |
| 326 | Slowking | 199 |
| 330 | Cloyster | 91 |
| 331 | Qwilfish | 211 |
| 346 | Flamigo | 973 |
| 348 | Dragonair | 148 |
| 353 | Abomasnow | 460 |
| 354 | Delibird | 225 |
| 375 | Tatsugiri | 978 |
| 388 | Frigibax | 996 |

### Kitakami caught entries

| Regional No. | Pokémon | National No. |
|---:|---|---:|
| 002 | Ariados | 168 |
| 004 | Yanmega | 469 |
| 006 | Quagsire | 195 |
| 008 | Mightyena | 262 |
| 010 | Illumise | 314 |
| 012 | Crawdaunt | 342 |
| 014 | Swadloon | 541 |
| 015 | Leavanny | 542 |
| 019 | Arbok | 24 |
| 020 | Pichu | 172 |
| 025 | Victreebel | 71 |
| 028 | Starly | 396 |
| 029 | Staravia | 397 |
| 030 | Staraptor | 398 |
| 038 | Ninetales | 38 |
| 042 | Politoed | 186 |
| 047 | Aipom | 190 |
| 048 | Ambipom | 424 |
| 051 | Piloswine | 221 |
| 053 | Stantler | 234 |
| 056 | Shiftry | 275 |
| 057 | Ralts | 280 |
| 060 | Gallade | 475 |
| 061 | Kricketot | 401 |
| 062 | Kricketune | 402 |
| 063 | Pachirisu | 417 |
| 066 | Petilil | 548 |
| 067 | Lilligant | 549 |
| 070 | Rockruff | 744 |
| 072 | Skwovet | 819 |
| 073 | Greedent | 820 |
| 076 | Poltchageist | 1012 |
| 079 | Arcanine | 59 |
| 082 | Golem | 76 |
| 083 | Bonsly | 438 |
| 084 | Sudowoodo | 185 |
| 086 | Gurdurr | 533 |
| 087 | Conkeldurr | 534 |
| 090 | Arrokuda | 846 |
| 095 | Morpeko | 877 |
| 099 | Mankey | 56 |
| 105 | Lombre | 271 |
| 107 | Nosepass | 299 |
| 108 | Probopass | 476 |
| 109 | Shinx | 403 |
| 110 | Luxio | 404 |
| 111 | Luxray | 405 |
| 113 | Charjabug | 737 |
| 114 | Vikavolt | 738 |
| 117 | Sandslash | 28 |
| 120 | Gengar | 94 |
| 122 | Gliscor | 472 |
| 124 | Houndoom | 229 |
| 127 | Vullaby | 629 |
| 147 | Lampent | 608 |
| 149 | Surskit | 283 |
| 150 | Masquerain | 284 |
| 153 | Clefable | 36 |
| 154 | Bronzor | 436 |
| 155 | Bronzong | 437 |
| 157 | Glimmora | 970 |
| 158 | Feebas | 349 |
| 159 | Milotic | 350 |
| 160 | Dunsparce | 206 |
| 164 | Gible | 443 |
| 165 | Gabite | 444 |
| 166 | Garchomp | 445 |
| 189 | Mimikyu | 778 |
| 192 | Grimmsnarl | 861 |
| 194 | Basculin | 550 |

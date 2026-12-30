# HOME living index sync: the odd boxes as the dex source, plus a small overflow

Status: accepted in direction by the user (2026-12-12: "Recommendation — B + small overflow —
commit as a design"). The details below are open for review.

## Problem

Pokémon HOME holds the user's living dex in its odd boxes: box 2k+19 holds National Dex
30(k−1)+1 to 30k, so boxes 21, 23, …, 89 cover 001–1025 (boxes 1, 3, …, 69 until 2026-12-29:
the runs described below used the old numbers). To register species in Scarlet, Violet,
Sword and Shield, we built a second, dedicated set of copies: the dex-sync layout in boxes
261–289 ([home-swsh-sv-dex-boxes.md](../../roadmap/home-swsh-sv-dex-boxes.md)), 672 slots in three
sections, filled from spares by hand and with `gamepilot home-dex-boxes`.

That layout is quick to sync, since most of its boxes move whole. But it is a second collection to
catch, sort and audit. Since 12-10 the Gen 8 and Gen 9 ranges already sync straight from the odd
boxes, because `Box_sync` moves a box around the Pokémon HOME marks as unable to enter the game.
The same works for every odd box.

## The two designs

- **A, dedicated boxes.** Keep the layout in 261–289 and fill its empty slots with extra copies.
  Each game syncs its layout boxes plus the odd boxes of its own generation.
- **B, living index.** Each game syncs the odd boxes. HOME's no-entry marks are the per-game
  filter. A dedicated copy is kept only for a species whose odd-box copy the game refuses.

| | A | B |
|---|---|---|
| Sync time per game, today's code (modelled) | SV ≈ 18 min, SwSh ≈ 12 min | SV ≈ 74 min, SwSh ≈ 60 min |
| Sync time with a multi-box pass (modelled) | same | SV ≈ 36 min, SwSh ≈ 27 min |
| HOME saves per game, today's code | 14 (SV), 10 (SwSh) | 70 (SV), 60 (SwSh) |
| Copies still to get | ≈ 243 | 113 |
| Species to catch | 113 | 113 |
| Boxes besides the living dex | 24 | 5–6 (estimate) |
| Unknown | none | ≈ 400 odd-box copies never read for eligibility |

Modelled: `Partial_box.areas` and the press counts ported to a script, timed with the medians of
22 passed console runs (launch 46 s, close 10 s, reopen 14 s, a whole box 14 s both ways, a
partial box about 25 s plus 6 s per group, two saves of about 20 s per range). Measured on the
console: one-box ranges of 61–69 took 126–211 s each as separate runs, and an 8-box sync in four
ranges took 463 s (about 83 s for a one-box range, 15 s per further box in a range).

The copy and catch counts are from the 318-row missing tracker (12-09). The tracker has 301 rows
after the 12-12 spare pass: 88 blocked, 13 absent and 1 unaudited, so both columns shrink (B to
about 102), and the difference between A and B stays. Since the
December 29 re-pack it has 125 rows, and the species each game introduced are already synced
from the odd boxes, as both designs assume.

## Decision

B, with a small overflow. The living dex is the one collection we keep complete. Everything a
game cannot take from it goes in a few overflow boxes, and nothing else is boxed twice.

B costs sync time. Two things pay that back: a species registered in a save stays registered, so
after the first full sync a game only needs the boxes with new arrivals (see "The audit"), and
the multi-box pass halves the full sync (see "Speed").

## How a sync works

Per game (Scarlet, Violet, Sword, Shield), one program run:

1. `Box_sync` takes the odd boxes as `home_boxes=21,23,…`. Today each odd box is its own range:
   deposit, save, reopen, return, save.
2. In each box it reads the no-entry marks (`No_entry_mark`: the pink mark or the purple shield)
   and moves the other Pokémon in rectangles (`Partial_box`). A group HOME refuses goes again one
   Pokémon at a time (`Group_move`), and one refused alone stays in HOME.
3. A Pokémon that sat in the game's box across HOME's save is in the game, and the game's Pokédex
   registers it. The return puts each Pokémon back in its own slot.

No list of regional dex members drives the moves: HOME's marks decide. A sync also carries
species the game accepts but lists in no regional dex. They cost time and nothing else. The sync
plan (below) uses the regional dexes only to choose boxes and to say which refusals matter.

Regional forms: an odd-box slot holds one copy, of one form. A game registers the species when
it accepts that copy. Where the copy is a form the game refuses (a Hisuian form under Sword, a
Galarian-only form under SV), the mark shows it, the slot is recorded as refused for that game,
and the species goes on the overflow list for it. 31 species of the two dexes have such a form;
which form each odd-box copy is has not been written down.

## The audit

Every sync is also the audit. For each slot of each box it synced, it records one outcome for
the connected game:

| Outcome | Meaning |
|---|---|
| `moved` | the Pokémon entered the game's box and came back: registered in that save |
| `marked` | it shows a no-entry badge: stayed |
| `refused` | no badge, but HOME refused it alone: stayed |
| `empty` | no Pokémon in the slot |

The record is a tracked TSV, `docs/roadmap/home-living-index-audit.tsv`: one row per slot, keyed
by National Dex number, box and slot, with one column per game (`scarlet`, `violet`, `sword`,
`shield`). An unread cell is `-`. A later observation replaces an earlier one for the same slot
and game.

`gamepilot home-sync-plan GAME` reads it and prints the next sync: the odd boxes that hold a
wanted species no sync has read under that game, their ranges, the slots expected to move, a time
estimate, and the species that need an overflow copy (marked, refused or empty). Run before the
first audit, it plans every odd box, each moving whole. A slot whose Pokémon changes (a new
catch, a replaced copy) goes back to `-`, so its box is planned again.

Over time this file replaces the layout-oriented missing tracker
(`home-swsh-sv-dex-missing.tsv`): the catch plan is then "wanted by a game, and neither the
odd-box copy nor an overflow copy is `moved` or expected to move".

## The overflow boxes

An overflow copy is a second copy of a species whose odd-box copy one of the four games refuses
or lacks, and which that game accepts.

- They sit in a short run of boxes, filled from the first free slot. There is no sorted layout:
  the audit TSV has rows for these boxes too and is the index. So a new copy costs one move, and
  nothing is ever re-packed.
- Every game syncs all overflow boxes after its odd boxes; the marks filter them the same way.
- Known today: about 40 species whose odd-box copy is refused. Estimate after the audit: 140–170
  copies, 5–6 boxes.

Upkeep uses a new generic program, `pokemon_home.box-move`: "move these slots to those slots". It
takes a list of moves (from box and slot, to box and slot), checks each source holds a Pokémon and
each destination is empty, carries them in saved batches, and knows nothing about the dex. On
12-12 a hand pass staged its moves through an empty game box at about 21 s per carry, against
about 35 s inside HOME, so the program stages through the game's box (`Batch_route` already plans
that route).

Which species is in a slot is a separate scan step (the icon matcher of
[HOME-Dex-Fill.md](HOME-Dex-Fill.md)); its output and the audit give `home-sync-plan` what it
needs to print a move list for `box-move`. This replaces the `pokemon_home.dex-fill` program of
HOME-Dex-Fill.md. That doc's readers (occupancy, no-entry mark, icon harvest and match) stand.

## Boxes 261–289

Nothing is deleted and no copy is lost.

1. Until a game's audit of the odd boxes is done, it keeps syncing the layout boxes as today.
2. After the audit, each layout copy is one of two things. If its species' odd-box copy is
   refused or absent for some game, it is an overflow copy: the overflow's seed. Otherwise it is a
   spare.
3. `home-sync-plan` prints the moves: overflow copies to the overflow boxes, in the fewest moves.
   The spares stay where they are; their boxes are simply no longer synced. Moving the smaller
   set (about 150 overflow copies, under an hour at 21 s each) is cheaper than moving about 300
   spares out.
4. The layout doc, its JSON and the missing tracker are then marked historical.

## Sword and Shield

SwSh needs its own sync program under A or B: `pokemon_home.dex-sync-swsh`, the same `Box_sync`
with Sword's or Shield's tile and box count. Its guide page and options mirror `dex-sync-sv`.
The marks under Sword have never been read on the odd boxes.

## Speed

- **Multi-box pass.** A range today is a run of consecutive HOME boxes, so 35 odd boxes are 35
  ranges and 70 saves. A pass instead takes a list of boxes: deposit each into the game's last
  boxes backwards, one save, reopen, return each, one save. With up to 32 boxes per pass that is 2
  passes for SV and 1 for SwSh: about 36 and 27 minutes (modelled). It needs as many empty
  boxes at the end of the game's storage as the pass has boxes, so the pass size is an option.
- **Return a partial box in one group.** The deposit of a box with marks needs one group per
  rectangle of unmarked Pokémon, since a selection is a rectangle and must hold no marked one: a
  box masked `X.X / .X. / X.X` is five groups. The return does not: the game's box then holds
  only the Pokémon that moved, so the whole box is one selection, and dropped on the HOME box
  each lands in its own slot, between the Pokémon that stayed. `Partial_box.return` goes group
  by group today. With 174 groups modelled for SV at about 6 s each, one group per box would
  save roughly a quarter of an hour of a full sync. Unverified: that HOME accepts a group whose
  empty slots lie over Pokémon in the destination box. Checked on the first partial box of the
  audit sync, before the code changes.
- **Only what is new.** After a game's first full sync, the plan lists only boxes with an unread
  slot: a new catch is one box, about 3 minutes.
- Long syncs need `time_limit_s` (PR #1555) and `keep_in_game` (PR #1545).

## Risks and unknowns

- **Why a copy is blocked is unverified.** We record what HOME shows (mark, shield, refusal), per
  game. No rule about a copy's origin is assumed anywhere in the plan.
- **The low odd boxes were never test-synced.** Only 61–69 ran (12-10, Scarlet and Violet).
  About 400 copies are unread: 347 slots under SV and 258 under Sword. The first run is one low
  box, watched.
- **HOME's warning about "?" Pokémon.** HOME warns about Pokémon it shows as "?" for the connected
  game. What that means for a moved copy is not checked; the first low-box run stops before the
  save if the warning appears.
- **Fragmented boxes.** A box with many marks moves in many groups (box 63: 7). The model counts
  174 groups for SV under a dex filter; the real marks may give more or fewer.
- **The living dex leaves its boxes during a sync.** A failed check stops with HOME open and
  unsaved, as today, so nothing is lost; a pass of 32 boxes makes that the whole dex.
- **Game storage.** How many empty boxes each save has at its end is not recorded.

## Plan of PRs

1. This design doc.
2. The audit record and the sync plan: pure libraries and `gamepilot home-sync-plan` (reads
   files only).
3. `Box_sync` returns each box's observations; `dex-sync-sv` writes them to the run folder;
   `home-sync-plan --fold` adds them to the audit TSV.
4. Console: one low odd box under Scarlet, then the audit sync of 21–79 under Scarlet and Violet;
   the audit TSV is committed.
5. `pokemon_home.dex-sync-swsh`, with its guide page; then the audit under Sword and Shield.
6. The multi-box pass in `Box_sync` and its options; the one-group return of a partial box.
7. `pokemon_home.box-move`, with its guide page.
8. The overflow: the move list from `home-sync-plan`, a console pass seeded from 261–289, and
   the roadmap docs marked historical.

## Open questions

1. Which boxes hold the overflow? Proposal: the first six empty boxes after 289.
2. Should the spares left in 261–289 be moved out later (to the even boxes), or stay?
3. One audit column per game, or one per pair? Scarlet and Violet read the same marks on 61–67.
   Proposal: per game, since `moved` also means "registered in this save".
4. How many boxes may a pass use in each save (empty boxes at the end of its storage)?
5. Is a full sync of a new save at about 30 minutes acceptable, or should the overflow grow to
   hold whole generations for speed?

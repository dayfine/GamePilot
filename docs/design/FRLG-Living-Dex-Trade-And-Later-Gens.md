# FRLG living dex: trade evolutions and later-game evolutions (2026-12-12)

The user asked (2026-12-12): "we should plan for the linked trade ones too", and "we should plan
for the ones that can evolve further in later games, like 波克基斯 (Togekiss) 梦妖 (Misdreavus →
Mismagius) to name a few".

This doc extends [FRLG-Shiny-Living-Dex.md](FRLG-Shiny-Living-Dex.md) (sections 1, 7 and 8) and
its requirement file, `src/games/pokemon/frlg/assets/shiny_living_dex.json`. Today the file lists
each trade evolution as its own line with `"requires": "link trade"` and the reason "not planned",
and counts nothing for evolutions that only later games have. Part 1 plans the trades. Part 2
counts the extra copies to keep for later games. Part 3 proposes the file change. Nothing here
changes the file yet: the counts change what the census wants, so they wait for the user's answers
to section 4.

Sources: pret pokefirered (`ce6406d` locally, map files from `master`): `src/pokemon.c`
(`GetEvolutionTargetSpecies`), `src/trade.c`, `src/data/pokemon/species_info.h`, and the map
files of Sevault Canyon, Memorial Pillar, Water Path and the Rocket Warehouse. Evolution chains are
from PokeAPI (`/pokemon-species/<name>` then `/evolution-chain/<id>`), fetched for all 215 species
the file lists (its lines and their `also` stages). The catch checkpoints are the files in
`src/games/pokemon/frlg/programs/dex_collection/plans/`.

## 1. Trade evolutions

FireRed and LeafGreen have 10 trade evolutions: the 4 Kanto ones and 6 Gen II ones with a held
item. Each one needs **one more copy of the stage that is sent**: one copy stays in its own slot and
the other is traded away, evolves on the partner's save and is traded back. A trade keeps the
Pokémon's personality value (so it stays shiny) and its original trainer, so the returned Pokémon
is this save's own and obeys.

| Evolves into | Send one more | Held item: where in FRLG | only_in | Partner save needs the National Dex | Copy caught by |
|---|---|---|---|---|---|
| Alakazam | Kadabra | none | both | no | Abra, `45-switch-abra`, Rare Candies to Lv 16 |
| Machamp | Machoke | none | both | no | `61-switch-machoke` |
| Golem | Graveler | none | both | no | Geodude, `43-switch-geodude`, Rare Candies to Lv 25 |
| Gengar | Haunter | none | both | no | `48-switch-haunter` |
| Politoed | Poliwhirl | King's Rock: one ball, Sevault Canyon (18, 45) | both | yes | `67-switch-poliwhirl` |
| Slowking | Slowpoke | King's Rock: the same ball, so a LeafGreen save needs a second | leafgreen | yes | none yet (LeafGreen) |
| Steelix | Onix | Metal Coat: one ball, Memorial Pillar (4, 47) | both | yes | `62-switch-onix` |
| Scizor | Scyther | Metal Coat: a second one, copied with the Mail Glitch | firered | yes | `10-shiny-scyther` |
| Kingdra | Seadra | Dragon Scale: one ball, Water Path (17, 87) | both | yes | `69-switch-seadra` |
| Porygon2 | Porygon | Up-Grade: one ball, Rocket Warehouse (4, 5) | both | yes | `55-switch-porygon` (Game Corner prize) |

**Counts.** A FireRed save needs 9 more copies (every row but Slowking); a LeafGreen save 9 too (every
row but Scizor), each traded there and back. Trades can
be chained: the partner sends back the last evolved Pokémon in the same trade that takes the next
copy, so n evolutions take n + 1 trades, the first and last swapping a filler. The items: one each
from the four balls, plus a second Metal Coat on FireRed (Steelix and Scizor) or a second King's
Rock on LeafGreen (Politoed and Slowking). No wild Pokémon in FRLG holds any of the four
(`species_info.h` gives them only to Politoed, Slowking, Steelix, Kingdra and Porygon2), so the
second item is a Mail Glitch copy (`frlg.mail_glitch`'s item duplication copies a held item). The
item is used up by the evolution. All four balls are on the Sevii Islands past Rainbow Pass, which
console B's save has reached; no plan picks them up yet.

**The partner's National Dex.** pret's `GetEvolutionTargetSpecies` evolves a Pokémon by a held
item into a species past #151 only when the save doing the evolving has the National Dex, and
`trade.c` refuses to send or receive a species past #151 without it (`CANT_TRADE_NATIONAL`). So
the 4 Kanto trades work with any partner save that has the Pokédex (the Cable Club opens then);
the 6 item trades need a partner with the National Dex.

### What is known and what is not

Known:
- FRLG trades through the Cable Club (Pokémon Center 2F, link cable) and the Union Room (Wireless
  Adapter). One trade moves one Pokémon each way; many trades fit in one session.
- Console B runs the FireRed save in the Switch GBA app (Squirtle, National Dex, Sevii 4-7
  open). A LeafGreen save exists ([FRLG-Shiny-Living-Dex.md](FRLG-Shiny-Living-Dex.md),
  section 1).
- mGBA links several of its own windows by an emulated cable. That can be the test bed for a trade
  program, but trades there do not reach a Switch save.

Not known, to check by hand on the consoles first:
1. Whether the Switch GBA app offers FRLG's link at all (local wireless between two Switches, or
   online play), and whether it carries the cable (Cable Club) or the Wireless Adapter (Union Room).
2. Which save is the partner: console A has no FRLG save we know of. A second Nintendo Account's
   save on the same console can't trade with B's save, since one console runs one game.
3. Whether the partner save has the Pokédex (Kanto trades) and the National Dex (item trades).
   If the partner is the LeafGreen save, the same link also brings the 20 LeafGreen-only lines to
   B, which is a larger prize than the trades.
4. How two consoles are driven at once: today a program drives one console. A trade program needs
   both daemons and a meeting point (both in the Trade Center, the same menu step), and both
   consoles free of other work for its length.

## 2. Evolutions that only later games have

From the PokeAPI chains of all 215 species, 21 FRLG species evolve in Gen II, IV, VI, VIII or IX
into a species FRLG can't make (Espeon and Umbreon are Gen II, but evolve by friendship at a time
of day, and FRLG has no clock: pret's `EVO_FRIENDSHIP_DAY` and `EVO_FRIENDSHIP_NIGHT` cases are
commented out). Each needs **one more copy of the stage named**, kept unevolved until it can move
to a later game. Four more lines gained a pre-evolution in Gen IV; those come from breeding in a
later game and need no copy here, since a shiny parent does not make a shiny egg.

| Later species | Gen | Keep one more | How it evolves there (PokeAPI) | only_in | Copy caught by |
|---|---|---|---|---|---|
| Magnezone | 4 | Magneton | Thunder Stone (SwSh, BDSP); level up at a magnetic field | both | `18-switch-magneton` |
| Lickilicky | 4 | Lickitung | level up knowing Rollout | both | eggs |
| Rhyperior | 4 | Rhydon | trade holding a Protector; Protector in Legends: Arceus | both | Rhyhorn, none yet; Rare Candies to Lv 42 |
| Tangrowth | 4 | Tangela | level up knowing Ancient Power | both | none yet |
| Electivire | 4 | Electabuzz | trade holding an Electirizer; the item in Legends: Arceus | firered | `46-switch-electabuzz` |
| Magmortar | 4 | Magmar | trade holding a Magmarizer; the item in Legends: Arceus | leafgreen | none yet (LeafGreen) |
| Porygon-Z | 4 | Porygon2 | trade holding a Dubious Disc; the item in Legends: Arceus | both | `55-switch-porygon`, traded with a second Up-Grade (Mail Glitch) |
| Togekiss | 4 | Togetic | Shiny Stone | both | eggs (Togepi) |
| Yanmega | 4 | Yanma | level up knowing Ancient Power | both | `79-switch-yanma` |
| Mismagius | 4 | Misdreavus | Dusk Stone | leafgreen | none yet (LeafGreen) |
| Honchkrow | 4 | Murkrow | Dusk Stone | firered | none yet (Lost Cave) |
| Weavile | 4 | Sneasel | level up at night holding a Razor Claw | leafgreen | none yet (LeafGreen) |
| Mamoswine | 4 | Piloswine | level up knowing Ancient Power | both | Swinub, `91-switch-swinub`, Rare Candies to Lv 33 |
| Leafeon | 4 | Eevee | Leaf Stone (SwSh, BDSP, SV); level up by a Moss Rock | both | eggs |
| Glaceon | 4 | Eevee | Ice Stone (SwSh, BDSP, SV); level up by an Ice Rock | both | eggs |
| Sylveon | 6 | Eevee | level up knowing a Fairy move with high friendship | both | eggs |
| Espeon | 2 | Eevee | level up with high friendship by day | both | eggs |
| Umbreon | 2 | Eevee | level up with high friendship at night | both | eggs |
| Kleavor | 8 | Scyther | Black Augurite (Legends: Arceus only) | firered | `10-shiny-scyther` |
| Annihilape | 9 | Primeape | use Rage Fist 20 times (SV) | both | `64-switch-primeape` |
| Dudunsparce | 9 | Dunsparce | level up knowing Hyper Drill (SV) | both | none yet (Three Isle Port) |
| Munchlax | 4 | none | pre-evolution: Snorlax bred holding a Full Incense | both | - |
| Mime Jr. | 4 | none | pre-evolution: Mr. Mime bred holding an Odd Incense | both | - |
| Happiny | 4 | none | pre-evolution: Chansey or Blissey bred holding a Luck Incense | both | - |
| Mantyke | 4 | none | pre-evolution: Mantine bred holding a Wave Incense | leafgreen | - |

**Counts.** 18 more copies on a FireRed save (the 21 rows with a copy, less Magmortar, Mismagius
and Weavile) and 18 on a LeafGreen save (less Electivire, Honchkrow and Kleavor). On FireRed, 7 of
the 18 are eggs (Eevee 5, Lickitung, Togetic) and 11 are catches, 6 of them with a checkpoint
today. Eevee goes from 4 copies to 9. They fit in Box 3, the spare box (30 slots; section 8 of the
living dex doc), beside the trade copies waiting for a partner.

**Not counted.** Perrserker, Sirfetch'd, Mr. Rime, Clodsire, Overqwil and Sneasler, and Galarian
Slowbro and Slowking, evolve only from a regional form (Galarian Meowth, Farfetch'd, Mr. Mime and
Slowpoke, Paldean Wooper, Hisuian Qwilfish and Sneasel), which FRLG doesn't have. Regional forms of
Kanto species (Alolan Raichu, Exeggutor, Marowak) are forms of a species FRLG already fills.

**The gate.** These copies are worth keeping only if a Pokémon can leave this save. A FireRed
cartridge reaches HOME through Pal Park on a DS, then Gen V and Bank; a save in the Switch GBA app
has no such path that we know of. Section 4 asks this first.

## 3. Proposed change to `shiny_living_dex.json`

**Trades as evolve steps.** A trade evolution becomes a step of the sent stage's line, the same way
stones and levels are: the evolved species moves into that line's `also`, its own entry goes, and
the line's `wanted` grows by one. The step takes `"trade"` with the held item, or `null`:

```json
{
  "species": "haunter",
  "wanted": 2,
  "why": "Gengar evolves only by a link trade: a second Haunter traded there and back",
  "checkpoint": "48-switch-haunter",
  "also": ["gengar"],
  "evolve": [{ "from": "haunter", "into": "gengar", "trade": null }]
}
```

Politoed's step is `{"from": "poliwhirl", "into": "politoed", "trade": "kings-rock"}` on the
Poliwhirl line. `Dex_needs` decodes the step as a new `Evolve_catch.step` kind (`Trade of string
option`) beside `Level` and `Stone`; `dex_evolutions` skips trade steps, and the trade program reads
them. A line's `requires` drops "link trade", since its steps say so; the Gen II rows' National Dex
need follows from the species number.

**Later games as a list beside `evolve`.** Each line with a later evolution gets `"later"`, one
item per later species, naming the stage kept and how it evolves there:

```json
"later": [{ "keep": "magneton", "into": "magnezone", "how": "Thunder Stone (SwSh, BDSP)" }]
```

`later` is not counted in `wanted`: the ledger gains `wanted_with_later` (`wanted` plus the number
of `later` items), and the census reads it only when a run asks (`--options later=keep`), so the
FRLG dex is not held back by copies that may never move. The decoder checks that `keep` is the
line's species or one of its `also` stages.

Both changes stay in format `gamepilot-living-dex/1`: they add optional fields, and a file without
them reads as today. The code change is in `dex_needs.ml`, `Evolve_catch` and `dex_evolutions`, with
`test_dex_needs.ml` cases for a trade step, an unknown item and a `later` item whose `keep` is not
in the line. It is its own PR after this doc is agreed.

## 4. Open questions for the user

1. **Can a Pokémon leave the Switch GBA app's FireRed save?** If not, Part 2 is only a record, and
   the 18 extra copies are not caught.
2. **Is FRLG's link available in the Switch GBA app, and with which save as partner?** Console A
   has no FRLG save we know of. Should the partner be the LeafGreen save (which also opens the
   LeafGreen exclusives by trade), or a new FireRed save started on A?
3. **The second Metal Coat (and later Up-Grades): Mail Glitch copies, or one ball each and the
   rest skipped?**
4. **Eevee at 9 copies.** Keep all five later Eeveelutions as eggs, or only some (Espeon and
   Umbreon need no new game, only friendship and a clock)?
5. **Where the extra copies live**: Box 3 as proposed, or a box of their own.
6. **Order**: trades before the egg program (#601), or after it.

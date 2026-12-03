# Pokémon HOME box layout for SwSh Base + Full SV Pokédexes

This plan organizes a single Pokémon HOME living-dex slice into **3 disjoint sections (29 boxes, 817 standard species)** so one box layout covers **SwSh Base Galar (400)** and **Full SV** (**Paldea 400 + Kitakami 200 + Blueberry 240**), with minimum box transfers for each milestone.

Machine-readable species lists and index offsets live in [`home-swsh-sv-dex-boxes.json`](home-swsh-sv-dex-boxes.json).

## 3-section HOME box layout

All boxes assume HOME's standard capacity of **30 Pokémon per box**.

| Section | JSON key | Species | Boxes | Slots used in last box | Contents |
|---|---|---:|---:|---:|---|
| 1. Shared overlap | `swsh_sv_overlap` | 244 | 9 | 4 / 30 | `Galar 400 ∩ Full SV (std)` (sorted ascending by National Dex) |
| 2. SwSh-only | `swsh_only` | 156 | 6 | 6 / 30 | `Galar 400 \ Full SV (std)` (sorted ascending by National Dex) |
| 3. SV-only (DLC-first) | `sv_only` | 417 | 14 | 27 / 30 | `Full SV (std) \ Galar 400` (ordered by DLC milestone priority) |
| **Total (standard)** | — | **817** | **29** | — | Disjoint union covering Galar 400 + Paldea 400 + Kitakami 200 + Blueberry 240 |

Inside `swsh_sv_overlap`, the 244 species already contribute **244/400 Galar**, **143/400 Paldea**, **105/200 Kitakami**, and **76/240 Blueberry**.

## `sv_only` ordering (DLC priority first)

`sv_only` is partitioned into 6 contiguous blocks (each sorted ascending by National Dex) so prefixes of `sv_only` hit the SV DLC milestones in as few boxes as possible:

| Block | JSON `sv_only` slice | Count | Cumulative | Cumulative boxes | Dex progress (with `swsh_sv_overlap`) |
|---|---|---:|---:|---:|---|
| `kitakami_blueberry_shared` | `[0:9]` | 9 | 9 | 1 | Kitakami 114/200, Blueberry 85/240 |
| `kitakami_to_150` | `[9:45]` | 36 | 45 | 2 | **Kitakami 150/200**, Blueberry 85/240, Paldea 159/400 |
| `blueberry_to_200` | `[45:160]` | 115 | 160 | 6 | **Kitakami 150/200, Blueberry 200/240**, Paldea 194/400 |
| `kitakami_to_200` | `[160:210]` | 50 | 210 | 7 | **Kitakami 200/200**, Blueberry 200/240, Paldea 222/400 |
| `blueberry_to_240` | `[210:250]` | 40 | 250 | 9 | **Kitakami 200/200, Blueberry 240/240**, Paldea 233/400 |
| `paldea_only` | `[250:417]` | 167 | 417 | 14 | **Paldea 400/400, Kitakami 200/200, Blueberry 240/240** |

Putting the 9 species in `(Kitakami ∩ Blueberry) \ Galar` first counts each of them toward both DLC dexes, keeping the **150 Kitakami + 200 Blueberry** milestone to **160 species (6 boxes)** and **200 Kitakami + 240 Blueberry** to **250 species (9 boxes)**.

## Transfer ranges by milestone

| Target milestone | Sections / slices to transfer | Total boxes | Resulting dex counts |
|---|---|---:|---|
| SwSh Base Galar 400 | `swsh_sv_overlap` (9) + `swsh_only` (6) | 15 | Galar 400/400 |
| SV Kitakami 150 | `swsh_sv_overlap` (9) + `sv_only[0:45]` (2) | 11 | Kitakami 150/200, Blueberry 85/240, Paldea 159/400 |
| SV Kitakami 150 + Blueberry 200 | `swsh_sv_overlap` (9) + `sv_only[0:160]` (6) | 15 | Kitakami 150/200, Blueberry 200/240, Paldea 194/400 |
| SV Full DLC (Kitakami 200 + Blueberry 240) | `swsh_sv_overlap` (9) + `sv_only[0:250]` (9) | 18 | Kitakami 200/200, Blueberry 240/240, Paldea 233/400 |
| SV Full Standard (Paldea 400 + Full DLC) | `swsh_sv_overlap` (9) + `sv_only[0:417]` (14) | 23 | Paldea 400/400, Kitakami 200/200, Blueberry 240/240 |

The exact `end_index`, box counts, and resulting dex counts are recorded under `sections[2].milestones` in [`home-swsh-sv-dex-boxes.json`](home-swsh-sv-dex-boxes.json).

## Notes

### Blueberry extras (entries 241–243)

Blueberry Pokédex entries 241–243 are **Walking Wake (`#1009`)**, **Iron Leaves (`#1010`)**, and **Pecharunt (`#1025`)**. They are not required for the 240-species standard Blueberry Pokédex completion rewards (Mark Charm / Perrin's 200-species unlock), so they are kept out of the 817-species standard layout and listed separately in `sv_blueberry_extras` (`[1009, 1010, 1025]`). If you want them registered in SV as well, they fit in the 3 spare slots at the end of box 14 of `sv_only` (27/30 used).

### Perrserker and regional forms

- **Perrserker (`#863`)** sits in `swsh_only`. Although Galarian Meowth and Perrserker can be transferred into SV, Perrserker is not part of the Paldea, Kitakami, or Blueberry Pokédex, so SV never needs it for dex completion.
- **Regional forms in `swsh_sv_overlap`**: several overlap species have forms introduced after Gen 8 that cannot enter SwSh (for example, Paldean Wooper `#194`, Hisuian Qwilfish `#211`, Hisuian Sneasel `#215`, White-Striped Basculin `#550`, and Hisuian Growlithe/Arcanine `#58`/`#59`). Store a **SwSh-compatible form** (standard/Kantonian/Johtonian/Galarian/Alolan as permitted in SwSh) in `swsh_sv_overlap` so the exact same 9 boxes deposit cleanly into both SwSh and SV and register the species entry in both games.

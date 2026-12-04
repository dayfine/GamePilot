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

# HOME dex fill: spare boxes into the dex-sync layout

Status: proposed (2026-12-09). Waits for the user's review.

Superseded in part (2026-12-12) by [HOME-Living-Index-Sync.md](HOME-Living-Index-Sync.md): the
`pokemon_home.dex-fill` program gives way to a generic `pokemon_home.box-move`, and the layout in
261–289 to a small overflow. The readers below (occupancy, no-entry mark, icon harvest) stand.

## Problem

The dex-sync layout ([home-swsh-sv-dex-boxes.md](/docs/roadmap/home-swsh-sv-dex-boxes.md)) gives
every species one slot in HOME boxes 261–289. New spares land in HOME boxes 296–300 (296–299
for SV, 300 for SwSh and others), and they have to be moved into their empty slots before
`pokemon_home.dex-sync-sv` runs. On 2026-12-08 this was done in a working session, by hand plus
scratch scripts. The steps were:

1. Connect HOME to Violet. Shoot each destination box (261–289) and mark each slot empty or
   filled, with a per-slot pixel-spread test.
2. Hover each slot of the source boxes (296–300) and read the species from the name bar by eye.
   Note any 🚫 mark, which means the copy can't enter the connected game.
3. Reconnect to Sword and read the 🚫 marks again, for the shared and SwSh-only slots.
4. Plan the moves: each spare goes to its species' empty slot. A shared slot takes only a copy
   that both games accept.
5. Carry the spares in batches of 10: Y on the source, L/R to the destination box, Y on the slot.
   Shoot every touched box and check each source is empty and each destination filled. Save HOME
   only after the check passes, then reopen it.
6. Scan the destination boxes again and rewrite the missing tracker
   (`home-swsh-sv-dex-missing.tsv`).

The planner (`gamepilot home-dex-boxes`) and the HOME box library (`src/pokemon/home`) already
cover parts of steps 4 and 5. Step 2 is the one a program can't do yet: the repo has no OCR, and
the name bar shows each Pokémon in its own language.

## Proposal

A new program, `pokemon_home.dex-fill`, with one checkpoint per step. It is registered beside
`dex-sync-sv` and has these options:

| Option | Default | Meaning |
|---|---|---|
| `source_boxes` | `296-300` | HOME boxes to take spares from |
| `destination_start` | `261` | first box of the layout |
| `batch_size` | `10` | moves per verified save |

### Reading which species is in a slot: icons from the user's own living dex

The living-dex boxes already hold one known copy of each species. Odd box `b`, slot `s` holds
National Dex `15 * (b - 21) + s`, so boxes 21, 23, …, 89 cover 001–1025. The filled slots of
261–289 are known species too. A one-time `harvest` step shoots those boxes and cuts each slot's
icon into a template per species (gitignored data in the runs folder, like the other templates
captured on the console).

A source slot is read by matching its icon against those templates. A match below a set margin,
or a regional form whose icon differs from the template, reads as `unknown`. The planner already
skips unknown slots, and the report lists them for the user to move by hand. No OCR is needed, and
no image comes from outside the console.

### Eligibility

A new 🚫 reader finds the red marker in each slot's top-right corner. Last time, a plain red-pixel
count also caught red Pokémon. The new reader checks the marker's shape: a template of the circle
and slash cut from frames of box 300.

The program connects to Scarlet (or Violet) to read SV eligibility, then to Sword for the shared
and SwSh-only slots, as on 12-08.

### Moves, checks and saves

- **Carry:** a new `Box_moves.carry`, from a HOME slot to another HOME slot. It uses the same
  checks between presses as today's game-to-HOME move: the cursor is on the slot before each Y,
  and the slot holds the Pokémon after the drop.
- **Check each batch:** an occupancy read of every touched box, the same test as the 12-08
  scripts (empty ≈ 5, filled ≥ 21; the threshold has headroom on both sides).
- **Save:** only after the batch checks out. On any mismatch, exit HOME without saving.
  `Home_menus` already has save and reopen.

### End state and report

The last checkpoint scans 261–289 and writes the audit JSON that the planner's `--audit-missing`
reads. The run folder keeps the moves, the `unknown` slots (with crops), and the new missing
tracker, ready to copy into `docs/roadmap` in a docs PR.

## Plan of PRs

1. Occupancy reader and 🚫 reader, with tests on frames from 12-08 and today. Includes the
   tolerance tests for colour readers.
2. Icon harvest and matcher, tested on the living-dex boxes: every odd-box slot must match itself,
   with a reported margin.
3. `Box_moves.carry` and batch verify, with a scripted test.
4. The `pokemon_home.dex-fill` program: registry entry, plans and guide page. Then a console run on
   296–300, with the user. Box 296 holds the user's catches from 2026-12-08, which are new spares.
   Boxes 297–300 are what the 12-08 pass left behind: species whose slots were already filled, or
   copies blocked for the slot's game. So a correct run plans its moves from 296 and none from
   297–300 (unless their slots have emptied since). That is the first run's check.

## Decisions (user, 2026-12-09)

- Regional forms: a Hisuian copy enters SV but not SwSh (as on 12-08). The matcher keeps a template
  per form it has seen, so a Hisuian spare can be read. The planner gives it only an `sv_only`
  slot: a shared slot needs a copy that both games accept, and the 🚫 read under Sword rules
  Hisuian copies out anyway.
- `dex-sync-sv` stays a separate program, but it is run right after every fill (Scarlet, then
  Violet), so the moved spares register in the Pokédex. The guide page says so, and a run that
  moved anything ends its report with the `dex-sync-sv` commands to run next.

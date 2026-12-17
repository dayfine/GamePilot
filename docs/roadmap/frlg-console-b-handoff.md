# FRLG on console B: handoff (2026-12-16)

Where the FireRed save on console B stands at the end of the 12-15/12-16 session, what runs it, and
what is next. Everything here points at the record it comes from; check that before acting on it.

## The save

- Console B (the lab Switch's second console: controller serial `5C940521411`, capture 1). Console
  A runs SV for another lane: never drive it.
- Last save: on the Power Plant floor, 2026-12-16 ~17:25, right after a **shiny Magnemite** was
  caught (kept frame: run `2026-12-16-16-switch-magnemite-testing-2`, Lv 22, Luxury Ball). The run
  then deposited it in its slot (Box 10 pos 21) at the Lavender Center, but was stopped at the
  heal before its closing save, and the console went to sleep (colour bars; HOME does not wake
  it). If the game was closed, the save has the Magnemite in the party at the Power Plant: walk
  out, and deposit it into Box 10 pos 21 again. If the game is still suspended at the Lavender
  Center, save there.
- Queue stopped for this handoff after that run (queue log below).
- Party: Parasect Lv 100 (Spore, False Swipe, Pursuit, Stun Spore; slot 1), a flier, Lapras,
  Oddish Lv 14 (the Cut/Sweet Scent helper, not a shiny). Keep a flier in the party.
- Bag (read 12-16): Rare Candy 500 (top of Items), Luxury Ball 562 (top of Poké Balls), Master
  Ball 51, King's Rock 5, Metal Coat 5, Sun Stone 3, Moon Stone 1, Escape Rope 21, the stones the
  user bought at Celadon. PC: 499 Rare Candy, 499 Luxury Ball, 994 King's Rock, 994 Metal Coat,
  996 Sun Stone (all from ACE).
- Box 13 slot 2 holds a Bad EGG (harmless: ACE needs only slot 7 on empty). Box 13 slot 7+ and
  Box 14 must stay empty for ACE.

## Living dex

- The file is `~/.local/share/gamepilot/frlg/dex/console-console-b.living-dex.json` (format and
  rules: `docs/design/FRLG-Shiny-Living-Dex.md`; deposits are recorded by slot since #1806/#1797).
  12-16 21:45 UTC: 215 slots, 93 filled, 1 waiting, 7 holding another species, 114 empty. It is
  marked stale since the 12-17 00:41 UTC deposit (Pidgeot); a census or the next recorded deposit
  refreshes it.
- 12-16 evolutions by slot (withdraw from the evolution's slot, candy, deposit back): Nidorino
  (Box 9 pos 3), Nidorina (Box 8 pos 30), Dodrio (Box 10 pos 25), Pidgeot (Box 8 pos 18). The
  Pidgeot run failed only at its end check (see "Known problems") and was saved by hand.
- Needs and wants per species: memory note `frlg-dex-count-needs`; box layout:
  `frlg-living-dex-boxes`; order of the remaining work: `frlg-b-order-1215`.

## How the runs are driven

All of it lives in the session scratchpad, which a reboot clears; a copy of the scripts, the queue
log and every local plan is on the branch `archive/frlg-console-b-1216`
(`scratch/console-b/` and the dex_collection plans folder).

- `consoleb28.sh PROGRAM FROM TO LOG --options ...`: one console B run (lab lock, daemon, watch).
  Needs `GAMEPILOT_LABLOCK=/Users/difan/.lab/lablock.sh` and the binary in `GP_EXE`.
- `dex_queue_runner.sh` reads `dex_queue.txt` one line at a time and waits while the console is
  busy; it logs `=== queue ...` lines to `dex_tries.log` and halts when a run ends under 90 s (a
  sleeping console). `wait_manual.sh TAG` holds the queue until `manual_done.flag` is touched.
- `roundrobin.sh ROUNDS CP:SPECIES[:EXIT+EXIT] ...` gives each species ~8 attempts per round
  (memory `dex-catch-timebox`), runs the exit plans after a miss indoors, and stops a species once
  caught.
- Local plans (not in any PR): `s0-*` (exits from caves and the Route 4/Celadon Centers, ACE trips,
  evolutions by slot) and `s7-*` (Sevii catches and evolutions). The dex_collection end check is
  the next plan's start, so keep one-off plans out of the folder or give them an explicit end.

## What is queued next (not started)

1. Indoor Kanto, round-robin with exits: Zubat (Mt. Moon), Golbat, Machop, Machoke, Primeape
   (Victory Road 2F), Porygon (Game Corner prize). Magnemite is done (shiny, 12-16).
2. Sevii caves: Dunsparce, Swinub, Delibird, Slugma, Murkrow, Unown; ferry back to Vermilion
   after each miss (`00-sevii-to-vermilion`).
3. Second copies to evolve into their slots: Natu → Xatu (Lv 25), Wooper → Quagsire (20),
   Spinarak → Ariados (22), Ledyba → Ledian (18).
4. Later: a second shiny Oddish for Bellossom (the party Oddish is not one); second Nidorans for
   Nidoking/Nidoqueen (one Moon Stone short: ACE it once #1807 lands); Poliwhirl in the Poliwrath
   slot with a Water Stone (Box 10 pos 2); an Eevee egg plus two gift-RNG Eevees from new saves for
   the three Eeveelutions; the Good Rod; the Sevii item balls.
5. LeafGreen-only lines (Vulpix, Bellsprout, Staryu) need a LeafGreen save; the plan for new saves
   (starter RNG, SID, trades) is in the planning PR the starter work came from (#1789).

## Egg RNG

- State, design and the fork's structure: `docs/roadmap/frlg-egg-rng.md` and `docs/guide/frlg/`
  (egg_rng page). A shiny Squirtle came from egg RNG on 12-14 (kept frame in run `2026-12-14-03-egg-pickup-testing-3`).
- Rules: no Max Repel (memory `egg-rng-no-repel`); follow the fork's EggRng structure; the wild
  catch at the pond identifies the seed.
- Open: Day Care take-back (#1796, held: party-room planning question for the user), the Day Care
  egg actions (#1783, approved, not run on a console).

## Open PRs from this lane

| PR | What | State |
|---|---|---|
| #1783 | Day Care collect / hatch egg actions | qc APPROVED, CI green, not run on a console |
| #1794 | SID Helper port | NEEDS_REWORK: wants the Trainer Card TID reader in its own PR, which needs Switch frames |
| #1795 | Starters in gift RNG | qc APPROVED, CI green, not run on a console |
| #1796 | Take back the last Day Care Pokémon | stopped after two reworks: party-room order question for the user |
| #1797 | Record living-dex deposits | qc APPROVED; pr-labels fails only on the FRLG PR cap |
| #1806 | pc_withdraw from named box slots | ran on console 12-16 (four evolutions); needs qc |
| #1807 | ACE Sun Stone and Moon Stone | Sun Stone ran on console 12-16; Moon Stone not yet |
| #1808 | ACE box check from one frame per box | ran on console 12-16 (all ACE runs); needs qc |
| #1809 | Guide: clearing a Bad EGG | the steps did not work by `ctl` (see below) |
| #1811 | `ctl press A+RIGHT` | works, but the yellow hand needs A pressed before the d-pad |

The user's merge rule (12-16): a PR that passed qc and ran on a console, whose only failing check
is the FRLG PR cap, may be merged.

## Known problems

- **End check after the last plan in a folder**: a plan with no `end` is checked against the next
  plan's start in the folder (Pidgeot was checked against a Four Island cave exit). Give one-off
  plans an explicit end.
- **Runs that end inside a building** leave the next "outdoors" plan unable to Fly
  (`fly_unavailable: ... party still open after FLY`). Chain an exit plan or start the next plan at
  that spot.
- **The Bad EGG**: the yellow-hand delete needs A held, then a d-pad press while A is still held.
  `ctl press A+RIGHT` (#1811) presses both on one frame and the game only moves the cursor. Needs a
  `ctl` sequence (A down, then the d-pad, then A up) or a program step.
- **Slow party reads** under heavy machine load (load average over 100 on 12-16) hit the 420 s
  event limit; check `uptime` before blaming the program.
- **Disk**: `~/Projects/wt` was 48 GB on 12-16 (budget 30 GB with GamePilot and Arduino-Source);
  most of it is other lanes' worktrees. The dune cache was trimmed to 8 GB.

## Records

- Queue log: `dex_tries.log` (scratchpad; copy on the archive branch).
- Run folders: `~/.local/share/gamepilot/runs/2026-12-16-*` (story.log, kept shiny frames).
- Memory notes (Claude's, under `~/.claude/projects/-Users-difan-Projects-GamePilot/memory/`):
  `frlg-b-order-1215`, `frlg-dex-count-needs`, `dex-catch-timebox`, `queue-dont-list`,
  `egg-rng-no-repel`, `frlg-keep-a-flier`, `frlg-catch-prep-supplies`, `console-b-taken`.

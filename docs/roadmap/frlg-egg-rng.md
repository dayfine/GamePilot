# A8. FRLG egg RNG

Goal: a shiny Day Care egg on the Switch, for the living-dex entries a wild, static or gift
encounter can't give on one save (issue [#601](https://github.com/dayfine/GamePilot/issues/601)):
Hitmonlee from a Hitmonchan and Ditto Tyrogue egg, the other starters, a second base form.

## What exists

- **The egg math**, `Egg_search` in `src/games/pokemon/frlg/rng` (#1448): whether a step makes an
  egg (compatibility 20/50/70), the PID's held half, the pickup's PID high half, IVs and
  inheritance, checked against the fork's `Pokemon_AdvRng.cpp` and PokeFinder.
- **The target search**, `Egg_target`: of two seed lists and advance ranges, the shiny egg with the
  fewest held plus pickup advances. The fork has none: its `EggRng` takes the held and pickup seeds
  and advances as options. Ten Lines covers FRLG static and wild targets, not eggs.
- Ditto changes only the compatibility the player reads from the Day Care man. FRLG has no
  Everstone nature passing (that is Emerald's), and neither the fork nor this port models one.

## What a program needs next

The fork's `PokemonFRLG_EggRng.cpp` is the model, at the Four Island Day Care:

1. **Prepare** (by hand or a checkpoint): two parents deposited, Max Repel used, 250 steps walked
   (`daycare_steps`) so the next step is a held roll, then save. The egg is made on the step at
   the held frame; the hatch sets nothing.
2. **Held frame**: boot to the held seed (seed table, as static RNG), wait the in-game delay, step
   left (`EGG_HELD_FIXED_DURATION` 4000 ms, advances offset +135). The fork checks the seed it hit by
   catching a wild Pokémon at the pond, then picks the egg up at once, hatches it and reads its
   stats (Rare Candies to narrow), to see which held state it got. Once the target held frame has
   been hit, it hits it again and saves.
3. **Pickup frame**: from that save, boot to the pickup seed, wait in the Start menu, talk to the
   Day Care man and accept (`EGG_PICKUP_FIXED_DURATION` 12000 ms, offset −246), hatch by riding
   (`hatch_daycare_egg`, up to 45 minutes) and read the summary. Shiny ends the run; a miss feeds
   calibration and resets.

The two frames need their own `Rng_timings` entries (fixed durations and advance offsets above, on
the Switch frame model) and their own readers: the Day Care man's prompt, the egg-hatch dialog and
the hatched summary.

## Calibration

The same offset grid as static RNG (#1522): each frame keeps its own grid over the console's
seed-frame and advance offsets. A missed held frame is placed by the hatched egg's PID low half,
nature and IVs (the held half alone nearly pins the held state in an advance window); a missed pickup by the PID high half and
IVs. Each miss's candidate states become grid candidates, and the next attempt aims at the grid's
best offset. Held calibration carries over to pickup only as a prior: the two presses differ.

## Not planned yet

Which of the 151 need eggs (the living-dex tracker decides), the program's options (parents' IVs,
species, compatibility as run options), and the mGBA dev loop for it.

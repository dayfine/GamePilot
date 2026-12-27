# FRLG: all 28 shiny Unown (2026-12-24)

The user (2026-12-24): "yes all 28, plan for it". This doc plans the catches on console B's FireRed
save: where each form is, which shiny frames to aim at, what code is missing, what mGBA can prove
before the Switch, and the trips. The boxes are in
[FRLG-Shiny-Living-Dex.md](FRLG-Shiny-Living-Dex.md), section 11. One is caught so far:
the shiny A, on the Switch in Monean Chamber (seed 7458, advance 3009).

Sources: pret pokefirered (`src/wild_encounter.c`, `src/pokemon.c`, the Tanoby map files), our
`Frlg_rng`, and a scan of the seed table for this save's trainer IDs.

## 1. Where each form is

All are Lv 25 and need the Tanoby Key puzzle solved (`FLAG_SYS_UNLOCKED_TANOBY_RUINS`).

| Chamber | Forms (share of its encounters) |
|---|---|
| Monean | A 99%, ? 1% |
| Liptoo | C 50%, D 30%, H 14%, U 5%, O 1% |
| Weepth | N 60%, S 30%, I 8%, E 2% |
| Dilford | P 40%, L 20%, J 20%, R 14%, Q 6% |
| Scufib | Y 40%, G 25%, T 20%, F 13%, K 2% |
| Rixy | V 50%, W 30%, X 10%, M 8%, B 2% |
| Viapois | Z 99%, ! 1% |

## 2. Why the shiny frame can be wide

The game picks a slot, which fixes the letter, then redraws the PID until its letter matches. There is no
nature roll. Start points two advances apart therefore end on the same PID, and one shiny covers a run
of consecutive frames. How many depends on the letter.

The widest run up to advance 4,000 for each letter, in start points, on this save:

| Width | Letters |
|---|---|
| 142 | Z |
| 44-52 | T 52, N 51, A 47, C 46, P 44 |
| 23-34 | V 34, W 32, L 28, D 26, S 25, Y 24, G 23 |
| 8-19 | J 19, H 18, R 16, M 12, F 10, I 9, X 9, Q 8 |
| 5 | K |
| 1-3 | U 3, ! 3, B 2, E 2, O 2, ? 1 |

The console moves two advances a frame, so a width of 47 is about 47 frames, or 0.8 s, of tolerance.

**A miss says less about the timing.** Its nature and stats name the Pokémon and so the seed, but many
advances give that same Pokémon (a median of 26 in Monean). One miss can correct the seed timing, not
the in-game offset. That offset is corrected once at least three different misses agree on one. A new
chamber starts from the middle offset of the chambers already measured, since they land alike. Only
when none is measured does it start from the general wild offset, which lands 12 to 14 advances late
in Liptoo.

## 3. What is missing in the code

| Piece | Today | Change |
|---|---|---|
| Target choice (`rng/lib/wild_target.ml`) | weighs a run's width against its wait and aims at its middle | done |
| A miss that fits many advances (`Rolling_calibrator`, `Tied`) | when every match is the same Pokémon, corrects the seed timing at once and the in-game offset when misses agree | done |
| The letter of a catch (`Unown_catch`) | nature and stats, read after the star, give the PID and so the letter; the log says when it is in doubt | done |
| Asking for a letter | `--options letter=c`; a letter the chamber does not have is refused at the start | done |
| Slots (`Unown_slots`) | one slot a form, for a deposit in the checkpoint that caught it; a trip's plan home names the slots in the order of the catches | a way to know the letter of a catch stored by a later checkpoint |
| Places (`places.json`) | Monean and Liptoo | the other five chambers |
| Plans | Monean's, and Liptoo's: into the chamber, one letter a run with a save after it, and home | the same for the other chambers |
| Tests | every chamber's letters, and the caught shiny A | a shiny in each of the other chambers |

## 4. What mGBA can test

The lab has emulator saves past the Rainbow Pass, so everything but the Switch's own timing can be tried
there first.

| Piece | Unit tests | mGBA | Switch |
|---|---|---|---|
| Target choice, tied misses, letter from a PID | yes | - | - |
| Tanoby Key puzzle (a computed solution of 105 steps, 32 of them pushes) | walk simulator | yes, before the Switch | then once |
| Way through Sevault Canyon, surfing, chamber doors | walk simulator | yes | yes |
| Letter of a real catch, summary reads | recorded frames | yes: catch plain Unown and compare the letter with the one in memory | yes |
| A shiny Unown from seed to slot | - | yes, with mGBA's own seed table and offsets | yes |
| Seed and in-game timing | - | no: the Switch differs | first real catch |

## 5. The trips

**Before the first:**

1. Look at the save: is the puzzle solved? A solved chamber is lit, and the Key room's boulders sit on
   their switches.
2. Beat the trainers on the way once with a strong party (14 in Sevault Canyon with its entrance, 4 in
   the ruins), then save. The catching party lost to them on 2026-12-20.
3. Solve the puzzle if needed (Strength in the party).
4. Free Box 7 positions 5-29 and Box 2 positions 28 and 29.

**Each trip:** a party of three (a Spore lead, a Surf user, a Sweet Scent user) leaves three free slots.
Catch three, saving in the chamber after each, then store them from Seven Island's Pokémon Center.

| Trip | Chambers | Forms |
|---|---|---|
| 1 | Monean, Liptoo | A, C, D |
| 2 | Liptoo | H, U, O |
| 3 | Weepth | N, S, I |
| 4 | Dilford | P, L, J |
| 5 | Dilford, Scufib | R, Q, T |
| 6 | Scufib | Y, G, F |
| 7 | Rixy | V, W, X |
| 8 | Rixy, Viapois | M, Z, B |
| 9 | Scufib, Viapois | K, ! |
| 10 | Weepth, Monean | E, ? |

A comes first because it fills a living-dex slot. The others follow the remaining living-dex work.

## 6. Time

Catching: about 12 hours, at 25 minutes each. That is the average of 37 shiny Sweet Scent catches on the
Switch, not of Unown: wide letters should be quicker, B, E, O, U, `!` and `?` slower. Ten round trips,
the trainers and the puzzle are not measured. Budget again after the first trip.

## 7. PRs

1. Target choice and tied misses, with unit tests.
2. The letter of a catch and the letter option, with unit tests: done. The mGBA catch is left.
3. A slot for each form: done. The Box 2 extras are left.
4. The Tanoby Key plan, run on mGBA.
5. The six chambers' places and the trip plans, run on mGBA, then trip 1 on the Switch.

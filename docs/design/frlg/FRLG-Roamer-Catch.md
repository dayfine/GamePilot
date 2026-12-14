# FRLG roamer catch: odds, Taunt and the next run

How the roaming beast catch (`frlg.roaming_rng`) should play the battle, from the pokefirered
decomp and our Raikou run (2026-12-12/13: 26 catch battles, 194 Luxury Balls, caught on the
first ball of a battle started from the banked asleep save). Raikou is done on console B; this
is the plan for Entei and Suicune on the next saves. Line numbers are pokefirered at `HEAD`.

## The mechanics that decide it

| Mechanic | Source | Consequence |
|---|---|---|
| Catch value `a = (3*10/10) * (3M-2H) / (3M)` in integer math, then x2 asleep, x1.5 paralysed | `battle_script_commands.c:9549-9556` | `a` is 2 at any HP at or below 50%, 1 above. Lower HP never helps |
| Per Luxury Ball, Raikou Lv50 at 50% HP or less | same, shakes at `:9587-9590` | asleep 1.60%, paralysed 1.23%, no status 0.83%; above 50% each halves |
| Roamer HP and status, sleep counter included, saved after every battle | `roamer.c:215-220`, `battle_main.c:3927-3935` | The banked asleep save gives the same sleep turns on every reload |
| Hypnosis sleep is 2-5; the foe acts on the turn it wakes | `battle_script_commands.c:2356`, `battle_util.c:1266-1301` | Asleep 1-4 turns after Hypnosis, mean 2.5 |
| A trapped roamer picks its four moves at random; Roar is one | `battle_ai_script_commands.c:341-344` | An acting, untaunted beast picks Roar 1/4 of the time |
| Roar's level check: Lv50 against our Lv100 fails 43/256 | `battle_script_commands.c:6882-6900` | An untaunted action ends the battle 20.8% of the time |
| The AI scores a taunted move 0 | `battle_ai_script_commands.c:~300-307`, `battle_util.c:389` | **Under Taunt the beast never picks Roar** |
| Taunt lasts the turn it lands and the next; Roar has priority -6 | `battle_script_commands.c:8765-8770`, `battle_util.c:1027-1029`, `battle_moves.h:601-610` | A Taunt cast on the same turn always lands before Roar |
| Pressure: each move aimed at the beast costs 2 PP | `battle_script_commands.c:1141` | Hypnosis and Taunt get 10 uses each, Mean Look 3 |
| Haunter learns TM12 Taunt and TM32 Double Team | `tmhm_learnsets.h:2129, 2138` | One copy of each TM (Rocket Hideout B2F, Safari Zone West) |
| Ethers and Luxury Balls are not sold anywhere | `data/maps/*/map.json`, `field_specials.c:712-716` | A won battle spends for real; a reload returns what a lost one spent |

## What the model gives

A Markov model of the battle (turns of about 15 s, about 75 s of setup, a 3-minute hunt and
reload), calibrated to the 7.4 balls per battle we saw:

| Strategy | Per battle | Battles to a catch | Time per catch |
|---|---|---|---|
| Today (no Taunt) | 12-16% | 6-8.5 | 48-57 min (we saw about 91) |
| One battle, Taunt always up | about 60% (60-ball budget) | 1.1-1.7 | 70-73 min, about 12 Max Ethers and 58 Luxury Balls spent |
| Split + Taunt on the risky turns | 18-24% | 4-5.5 | 47-53 min |
| Split + Taunt + Double Team | about 30% | about 3.3 | 43-48 min |

Longer hunts favour Roar protection more: at a 10-minute hunt, today is about 116 min per catch
and Taunt + Double Team about 66.

The floor is about 62 balls thrown on a sleeping beast per catch, so no tactic beats about 25-30
minutes; shorter turns (Battle Scene off) and shorter hunts are what is left after these.

A first ball timed by the RNG is not feasible: in battle the RNG advances twice per frame plus
every turn's rolls, a good state is a single isolated frame, and between the seed and the ball
lie a reload, a Fly and minutes of hunting. It would need a Gen 3 battle RNG tracer and a
frame-exact press in battle, for maybe 20-40% per try.

## The plan for the next roamer

1. Keep the split: chip the beast to 50% HP or less, bank it asleep (`01b-roamer-sleep`), and
   reload that save for each catch battle.
2. Haunter's moves: Mean Look, Hypnosis, Taunt, Double Team. Night Shade only in the chip step.
3. In each catch battle:
   - Mean Look, then Double Team up to +6 and the X Accuracies while the banked sleep lasts.
   - Balls on the first two turns after a Hypnosis.
   - On the third turn after a Hypnosis, if the beast still sleeps and no Taunt runs: Taunt
     (it covers the third and fourth turns; the fourth is a certain wake).
   - On the turn it wakes: Hypnosis. Haunter is faster, so the beast never acts.
   - The banked sleep wakes on the same turn on every reload: learn it once and cover it with
     one Taunt.
4. About 3 Taunts and 5 Hypnosis per battle, within the base PP, so no Ethers.
5. The chip threshold (`chip_above_percent`, today 67) becomes 50.

Not yet verified: the turn, setup and hunt times are estimates, not read from run logs; Haunter's
stats are estimated; whether the save still holds TM12 and TM32; and the banked sleep counter's
value.

# FRLG roamer catch: simulation record

A simulation of the shiny roamer catch battle (Haunter, Mean Look, Hypnosis, Luxury Balls), kept so
the next question about it starts from these runs. The mechanics and their decomp sources are in
[FRLG-Roamer-Catch](/docs/design/frlg/FRLG-Roamer-Catch.md). Newest entry first; add an entry for
each new question and leave the old ones as they are.

| File | What it does |
|---|---|
| `battle_model.cpp` | The battle and the hunt, turn by turn, from the decomp's rules |
| `compare_encounters.cpp` | How many encounters to split the catch into, with and without Taunt |
| `compare_move_order.cpp` | Which moves, in which order, from Entei's saved sleep |
| `measure_timings.py` | Reads hunt, battle and turn times from a set of runs' watch logs |

```
clang++ -O2 -std=c++17 -o compare_move_order compare_move_order.cpp && ./compare_move_order 300000
```

## 2026-12-27: why so many one-ball battles, and is Taunt worth it now?

**Seen on LeafGreen:** 11 battles, 78 balls, no catch. Entei woke on turn 4 of every battle: the
save keeps its sleep counter (3), and Mean Look and two X Accuracies use the turns before it. Four
of the 11 ended there, after one ball. Hypnosis hit 24 of 24 after the X Accuracies.

**Inputs:** sleep counter 3, half HP, a mean hunt of 13 minutes (11 hunts found Entei after 11
minutes on average, and three more were cut short). Turn times are those of the Raikou runs; this
hunt's differ by a few seconds a turn. 300,000 battles per row.

| Moves | Catch per battle | Balls per battle | Roar by the first ball | Minutes per catch |
|---|---|---|---|---|
| Now: two X Accuracies, then balls | 13.0% | 8.2 | 21% | 139 |
| No X Accuracy | 11.9% | 7.5 | 0% | 146 |
| X Accuracies only after the first wake | 12.5% | 8.0 | 0% | 142 |
| Taunt on turn 4 only | 15.3% | 9.9 | 5% | 124 |
| Taunt on turn 4 and each third sleep turn | 18.5% | 12.3 | 5% | 111 |
| Double Team five times, no Taunt | 18.5% | 13.0 | 29% | 110 |
| Taunt and Double Team three times | 21.6% | 16.0 | 13% | 104 |

**Check against the console:** the model gives 8.2 balls per battle and 21% ended by the first
ball; the console gave 7.1 and 4 of 11.

**Decision:** keep the moves as they are. One-ball battles look bad but are short; the orders that
avoid them without a new move are no faster. Taunt saves about 28 minutes per catch, and LeafGreen
has neither TM and the program has no Taunt step. It gains more with longer hunts (44 minutes at a
20-minute hunt) and would serve Suicune too.

**Not modelled:** the time to fetch a TM, and a search that gets stuck.

## 2026-12-26: Taunt, and how many encounters?

**Inputs:** a random sleep counter, a mean hunt of 17 minutes, times measured from the Raikou runs.
Minutes run from the saved shiny Entei to its catch.

| Encounters | Now: median / mean | With Taunt: median / mean |
|---|---|---|
| 4: shiny check, chip HP, sleep, catch | 165 / 211 | 146 / 180 |
| 3: shiny check, chip and sleep together, catch | 163 / 209 | not recorded |
| 3: shiny check, chip HP, sleep and catch in one battle | 164 / 224 | 140 / 189 |
| 2: shiny check, then everything | 182 / 259 | 147 / 209 |

**Decision:** no Taunt and no Double Team: about 31 minutes saved, less than fetching the TM and
writing and testing the step. Bank the sleep before the catch, and let that step chip the HP too.

**Found on the way:** Raikou was caught twice in its 26 battles and 194 balls; an end check threw
the first catch away. That is about 97 balls per catch, not 194.

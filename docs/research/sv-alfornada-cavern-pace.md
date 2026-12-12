# SV 12.03 and 12.04: the pace gap in Alfornada Cavern (2026-12-12)

Status: **measurement only, nothing fixed.** Both checkpoints pass on console A (Scarlet) and took
the save to Tulip, but they run ten to twenty times slower than the user's hand drive. The target
is 1.5 times the hand time with few battles. This note records where the time goes and what to
try, in order.

The checkpoints: 12.03 rides from the cavern's mouth to the u-turn at (900, 941) on
`south_province_six`; 12.04 rides from there out of the cavern to Alfornada's Pokecenter, lands on
its flypoint and heals. Both are aim routes (`docs/design/Waypoint-Movement.md`, "Aim
waypoints"): one straight hold per waypoint, a map check where the waypoint says `confirm`, and a
re-aim until the read is within the radius.

## The numbers

Hand drive (the user, `tulip2.tsv`, 2026-12-11): about 34 s for 12.03's stretch and about 31 s for
12.04's (382 s to 413.5 s of the recording), with no battle in either.

Program, passing runs of the final plans only (run records
`2026-12-12-12.03-into-alfornada-cavern-testing-N` and `...12.04-out-of-alfornada-cavern-testing-N`):

| Checkpoint | Runs | Total | Wild battles | Map checks | Camera turns | Stick held |
|---|---|---|---|---|---|---|
| 12.03 | 56, 58, 59, 60 | 387 to 644 s | 3 to 10 | 6 to 10 | 50 to 88 | 42 to 66 s |
| 12.04 | 31, 37, 38 | 464 to 650 s | 4 to 12 | 10 to 14 | 87 to 116 | 82 to 116 s |

That is 11 to 19 times the hand time for 12.03 and 15 to 21 times for 12.04. 12.04's total
includes about 45 s of fly, walk to the counter and heal that the hand drive's 31 s does not.

Where a run's time goes, from the gaps between its log lines (the hold before a read is counted
with the read that follows it, so "stick held" above is inside these):

| Run | Battles | Map checks | Camera turns | Other |
|---|---|---|---|---|
| 12.03 testing-58 (387 s) | 177 s | 98 s | 44 s | 63 s |
| 12.03 testing-60 (578 s) | 285 s | 163 s | 76 s | 53 s |
| 12.04 testing-38 (464 s) | 145 s | 181 s | 80 s | 50 s |
| 12.04 testing-37 (650 s) | 218 s | 229 s | 102 s | 100 s |

Reliability is its own gap: of 61 runs of 12.03 on the two days 16 passed, and of 40 runs of 12.04
9 passed, most of the failures while the route was still being found. The final 12.04 plan passed
two cycles of three; its failures were `direction_unread` (the minimap's N not read during a
camera turn) and `aim_not_reached` in a pocket at (726, 922).

## Why

1. **Battles, 40 to 50% of a run.** The cavern is full of visible wild Pokémon and the program
   rides straight through them. A battle costs 20 to 35 s whether fled or fought, and a second
   battle within 15 s of a flee is fought. The hand drive had none: the user steers around what
   is on screen and never stops.
2. **Stopping to read, 25 to 40%.** Each confirm opens the zoomed map (about 12 to 16 s with the
   re-aim that follows), and every stop is a chance for a Pokémon to walk into the player. 12.04
   has twelve confirmed waypoints for a 31 s drive.
3. **Camera turns, 12 to 17%.** Every hold first turns the camera to the heading in two or three
   steps, about 1 s each; a re-aim turns again. The hand drive turns while moving.
4. **Speed.** The route rides at `ride_speed` 10.6 px/s. The recording shows about 11 px/s before
   the user's left-stick click and about 20 px/s after it, so the dash is nearly twice as fast,
   and the program never dashes here.
5. **Closed-loop arrival overshoots.** Holds are sized from the estimate, the read comes after,
   and a miss costs another turn, hold and map check; the stick time alone is 1.2 to 3.4 times
   the hand drive's whole time.

## What to try, in order

1. **Fewer confirms.** Keep a confirm only where a miss cannot be recovered (the tunnel mouth, the
   exit, the Pokecenter); chain the rest as plain aims. Expected: 60 to 120 s and fewer battles
   started at a stop.
2. **Dash** (`by: dash`, or a stick click at the first hold) with `ride_speed` measured for it.
   Expected: stick time halved, and less time in the cavern for a Pokémon to reach the player.
3. **Turn while moving.** Start the hold as soon as the camera is within a few degrees and finish
   the turn inside it, as the hand drive does.
4. **Read without stopping.** The north-up minimap read against a known icon (the Pokecenter at
   (687, 888)) gave the hand drive's path to a few pixels with the game running; as a reader it
   would replace most map checks on this map. A reader is its own PR (R37 frames), then the
   behaviour.
5. **Dodge by sight.** Steer around a wild Pokémon on screen before it touches the player. The
   largest saving and the most work; after the four above.

For reliability: retry the minimap direction read once before failing with `direction_unread`,
and move or drop the waypoint that leads into the (726, 922) pocket.

## Not measured

The per-category split is from log-line gaps, not from an instrumented timer. No run has been made
with any of the changes above, so the expected savings are estimates. Violet has not run either
checkpoint.

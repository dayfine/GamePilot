# SV Walk Evaluation Checklist & Postconditions

Reference baseline for `station-2-to-3-by-legs`:
- **Golden Handrun (manual):** `90.5 s` total (`L1 44.0 s`, `L2 8.5 s`, `L3 12.2 s`, `L4 25.8 s`), `LStr% 74.1%`, `RYaw% 4.6%`, `RRev/m 7.3`.
- **Clean Auto Reference (Walk 51):** `105.0 s` (`1.16x STM`), `L1 49.8 s`, `L2 15.8 s`, `L3 14.6 s`, `L4 24.8 s`, `0` battles, `0` blocked, `0` leg loops, `MedDelta 2.0 deg`, `p90Delta 14.0 deg`, `>=15 deg 8.5%`.

## Per-Leg Postconditions (Pure Walk Time, Excluding Wild Battles)

| Leg | Timing Bound | Structural & Safety Checks |
|---|---|---|
| **L1** (`along the slope`) | `20 s <= t <= 65 s` (`<= 1.48x` handrun) | `0` falls, `0` companion dodges, `0` `blocked` wall slams (warn/fail on `>= 1`), horizon camera pitch held |
| **L2** (`across the river`) | `3 s <= t <= 25 s` | `0` falls or ledge jumps, `<= 1` `blocked` |
| **L3** (`past the tree`) | `5 s <= t <= 40 s` | `>= 5 s` catches false early-pass (e.g. Walk 52 `1.4 s`), `0` leg backtracks (`L4 -> L3`), `<= 1` `blocked` |
| **L4** (`to the huts`) | `5 s <= t <= 45 s` | Monotonic `L1 -> L2 -> L3 -> L4 -> dialog`, `<= 1` `blocked` |

## Overall Smoothness & Safety Gates

- **Pure-walk STM:** `<= 1.60x` (`<= 145 s` pure walk time, excluding wild battle flee time)
- **Heading jitter:** `p90Delta <= 16.0 deg`, `>=15 deg <= 12.0%`
- **Camera work:** `RYaw% <= 28.0%`, `RRev/m <= 16.0`
- **Wall/cliff escapes:** `0` blind turns toward a `can_fall` side (`-120 deg` on Leg 1)
- **Backtracks:** `0` transitions from leg `k` back to `k - 1`

## Verdict Classification

1. **`CLEAN_PASS`**: Run passed (`result == "pass"`) AND **every** per-leg and smoothness postcondition passed. Counts toward 3/3.
2. **`DIRTY_PASS`**: Run passed (`result == "pass"`) BUT violated one or more postconditions (e.g. ledge drop, repeated `blocked` wall slams, leg backtrack, `STM > 1.60x`). **Does NOT count toward 3/3**; diagnose the first wrong decision as a failure.
3. **`FAIL`**: Run failed (`fell`, `unknown_screen`, `way_lost`, timeout, or aborted). Pinpoint the first wrong decision before any fix.

## First Wrong Decision Audit Questions

Answer every question from the generated visual bundle before writing code:

1. **Perception vs Control:** On `contact_sheet.jpg` and `first_wrong.jpg`, were `WALL` (red), `RIV` (cyan), and `TREE` (green) in the right places? If yes, the bug is in steering/guardrails/leg logic, not the reader.
2. **Corridor Position:** On `map_overlay.png`, where did the path diverge from the reference corridor? Did a wild-Pokémon dodge or `Wall_beside` push us right into rocks or left toward the cliff?
3. **Drop Awareness:** Was `Drop` visible on the left before the fall or bad turn? Did `Open_ground`, `Turn_from_wall`, or `Planned_dodge` ignore it?
4. **Leg Transition Integrity:** Did every leg transition happen at the real geographic landmark (riverbank, far bank, past lone tree, Station 3 dialog), or did a camera pan or false reading end a leg early?
5. **Offline Reproduction:** Which seed in `walks_on_ground.exe` (or which minimal unit test) reproduces this exact failure on `origin/main` before our fix?

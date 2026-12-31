# Measures of the walks by legs

What each figure on the lane tracker's "Nav readiness" tab means, and how it is counted. The cases
the figures come from are listed in [README.md](/docs/research/sv-walk-tests/README.md).

## Terms

- **Run-second**: the way the player runs in one second; the unit of every distance here.
- **Walked line**: the line a passing walk took from the route's start to its goal. It only grades:
  no walk is steered by it.
- **Recorded ground**: where the recorded walks ran, with what the readers saw there.
- **Sharp turn**: a turn of 30 degrees or more made to dodge a Pokémon.
- **Failure starts**: where each of the seven failed console walks by legs stood shortly before it
  went wrong.

## On the console

| Measure | Counted | Target |
|---|---|---|
| Passes in a row by legs | walks steered by the described legs alone that reach the checkpoint's end; a failed walk sets it back to 0 | 3 |
| Looks a second | how often each reading arrives in the wire log of a walk; the slowest reading of ground or Pokémon on the slowest walk counts, without the check for being stuck and the shifts of close rock, which are slower by design | 10 or more |

## Simulated walks

Each walk ends in exactly one of these ways:

| Ending | What happened | Reads as |
|---|---|---|
| at the huts | he came to the huts at Station 3 | arrival |
| fell | he stepped over an edge marked on the recorded ground | failure; look at the place first, since a mark can be in the wrong spot |
| too many battles | a ninth wild battle began; a console walk stops there too | failure |
| gave up | the walk's own code failed, by the name it gives: a leg that never ended, or a player who never came loose | failure, of the code named |
| off the known ground | for three seconds he was where no recorded walk ran | unknown: he may have been lost or on a good way nobody recorded |

The unknown walks are always given beside the other counts. They are never added to the failures or
left out of the total.

| Measure | Counted | Target |
|---|---|---|
| Falls from the start | walks that run off an edge, of 30 from the route's start | 0 |
| Arrivals from the failure starts | walks that reach the huts, of 30 from each of the seven starts | 90 % (proposed) |
| Falls from the failure starts | walks that run off an edge, of the same 210 | 0 |
| Sharp turns a walk | sharp turns over walks, of the same 210 | 1 or fewer (proposed) |

The simulated Pokémon are made up and are never lost from view. Use these figures to compare two
versions of the code, not to predict how often a console walk passes.

## Recorded walks replayed

The readers and the leg code are given a recorded walk's pictures in order. The sticks do nothing:
each picture is judged alone.

| Measure | Counted | Target |
|---|---|---|
| Legs lead the right way | pictures where the leg's heading is within 30 degrees of the heading to the point 3 run-seconds further along the walked line; pictures over 4 run-seconds from the line, and those where no heading is given, are left out | 95 % (proposed) |
| The same, failed walk 7 | as above, at most one picture every 1.9 s | 90 % (proposed) |
| Wrong leg believed | graded pictures of the seven failed walks where a later leg is followed within the first 35 run-seconds of the line, all of which belong to the first leg | 0 |
| Sharp dodges still made | sharp turns of the seven console walks that the code repeats, or replaces by another sharp turn, when the walk's log is replayed from 3 s before each | at most 10 of 91 (proposed) |

## Coverage

| Measure | Counted | Target |
|---|---|---|
| Failed walks reproduced | failed console walks that fail the same way in a test on the code that failed | all |
| Walkthrough sections checked | of the five walks, those whose walkthrough pictures have all been through the readers and the legs | 5 |

## Rules

- A change stays only if no measure gets worse; a measure that gets worse is looked at picture by
  picture before anything is decided.
- A difference between two versions counts only when both ran on the same pictures or the same
  seeds, and on enough walks: 600 simulated walks have shown differences that 2,400 did not.
- A difference is put down to a change only when the code before it is run as well, unchanged, on the
  same seeds, and when the walks that ended differently are traced to the first look where the two
  versions steered apart. Two sets of 256 walks by the same code have differed by 27 arrivals.
- A figure names the code it was measured on when that code is not on `main`.

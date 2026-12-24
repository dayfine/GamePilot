# SV: a long walk as a few legs that can be checked (draft, 2026-12-24)

Status: **design, for review; nothing in the program yet**. It answers the user's questions: what
the right data structure is, how it looks for passed and future checkpoints, and how much of it can
be tested offline. Maps: [Area Zero atlas](../../roadmap/sv-area-zero-atlas.md).

## Why

In Area Zero the minimap gives neither place nor heading. A plan there is a list of stick moves,
and a small drift early on ends at a rock 30 s later. The stick moves do not say where the walk is
going, so the program cannot tell that it went wrong. A leg adds that.

## What a leg says

| Field | Meaning |
|---|---|
| `leg` | A name a person would use: "down the slope to the river" |
| `go` | The general direction over the leg, and its bends |
| `until` | What is seen when the leg is over. It counts only after the leg's own ground was seen (`shows`) |
| `expect` | Running time and total turn, so an `until` that comes too early or never is noticed |
| `pass` | Things to go round, each with the side to pass on and when it comes |
| `room` | How far left or right of the line is still safe, or "not known" |
| `fail_fast` | When to stop: wrong direction, too long, too far aside, stuck, no known picture |
| `inputs` | The stick moves: a starting guess, and what is played when nothing can be read |
| `if_lost` | The saved pictures to look for, to find the way back in |

**"Keep left" is a direction, not an edge.** If the way from the river to Station 3 is straight,
then left, a walk that heads right is wrong and can stop after a few seconds. Nothing follows the
edge of the grass.

**Why `pass` is its own field.** `room` is one width for the whole leg, the same on both sides. The
first boulder on the slope breaks that. It comes about 18 s of running in, on the left. One walk
stood against it at 0.6 s left of the line, one brushed it at 0.2 s left, and two went by at 0.2
to 0.8 s right. All of these are inside the leg's width of 1.0 s. A narrower width would stop good
walks elsewhere on the slope. So the leg has to say "pass right of it here".

## Three examples

The numbers come from the stick moves worked out from the walkthrough video. Distances are in
seconds of running (1 s is about 6.5 m). Headings are in degrees, right is positive, and 0 is a
straight stretch in the middle of that walk.

**Station 2 to 3, the slope.** The full walk has five legs: down the slope to the river, across the
river, straight past the big tree, the left bend, to the huts.

```json
{
  "leg": "down the slope to the river",
  "go": {"heading_deg": 46, "bends": "right to 86 by 22 s, then back left to 22"},
  "shows": {"surface": "grass", "at_least": 0.5}, "until": {"surface": "grass", "at_most": 0.1},
  "expect": {"run_s": 44, "earliest_s": 22, "longest_s": 71},
  "pass": [{"what": "first boulder", "at_run_s": 18, "go_by": "right"},
           {"what": "boulder at the wall", "at_run_s": 27, "go_by": "left"}],
  "room_s": 1.0, "fail_fast": {"off_heading_deg": 30, "for_s": 3, "no_picture_s": 10},
  "inputs": "timed sticks", "if_lost": "saved pictures of this slope"
}
```

**Station 1 to 2, a checkpoint that already passes** (20.06, in review). Three legs: the grass shelf
until the ground is dirt; the ramp and slide until it is grass; to the door until the game takes the
controls. Right walks went up to 2.3 s aside on the first, so its width is not known:

```json
{
  "leg": "along the grass shelf",
  "go": {"heading_deg": 35, "bends": "starts at 103, straightens to 0 by 41 s"},
  "shows": {"surface": "grass", "at_least": 0.5}, "until": {"surface": "rock_trail", "at_least": 0.6},
  "expect": {"run_s": 59, "earliest_s": 30, "longest_s": 94}, "room_s": "not known"
}
```

**The cavern to Station 4, which we cannot read yet.** The leg can be written, but its end cannot:

```json
{
  "leg": "along the wall to the opening",
  "go": {"heading_deg": -71, "bends": "from -108 round to -25"}, "until": "NOT READABLE: the lit opening fills the middle",
  "expect": {"run_s": 28, "earliest_s": 14, "longest_s": 47}, "room_s": "not known"
}
```

None of its five ends has a reader. Only 43% of the video's cave pictures still match a picture
taken 1 s later (97% on the way to Station 3), so saved pictures will probably not work there. It
needs a hand drive with sticks and frames first. A plan with such an end must be refused.

## What the program has today

"Not connected" means that the code and its tests are on `main`, but the running walk never uses it.

| Part | On `main` | Missing |
|---|---|---|
| `inputs` | `timed_sticks` | nothing |
| `until` on grass, dirt, cave floor | `Corridor_surface` reads all three | not connected, and no such end |
| `until` on a picture | `"end": "keyframe"` is accepted in a plan | not connected: the walk plays on as if it were not there |
| `until` on the riverbed or the huts | nothing | a reader each; the river can end on "grass gone" instead |
| `go`, `if_lost` | the picture probe (`core.keyframe_match`) gives matches and turn | the rules; a gate holds 8 pictures, this walk has 32 |
| stuck | `Visual_stall` sees a true standstill | not connected; misses a slide along a wall |
| `room`, `pass` | nothing | a daemon probe that places the player from stored 3D points |

`corridor` also steers; a leg's end must only watch, so it needs its own field.

## What was tested offline

A Python evaluator (not on `main`) plays a recording through the legs, frame by frame. It was tuned
on the video. The tests are few: one full hand drive for Station 2 to 3, two for Station 1 to 2, and
console runs that all ended on the slope.

| Question | Result |
|---|---|
| Station 2 to 3, are the ends read? | Hand drive 5 of 5, 0.3 to 0.8 s late. That run used a riverbed reader; "grass gone" is 2.3 s late there |
| Station 1 to 2, are the ends read? | Grass to dirt 1.0 and 3.0 s late, slide to grass within 0.6 s; **the door was missed in both hand drives** |
| Are wrong walks to Station 3 stopped? | 7 of 7 before the wall, but the rules were made on these runs |
| Are right walks left alone? | To Station 3 yes. **On Station 1 to 2 the sideways stop wrongly ended both hand drives** |
| Does the direction rule work? | **It caught none of the 7 wrong walks to Station 3**: they drifted sideways with the right heading. It did catch the one wrong walk to Station 2 |

Then four new console runs, each judged by the evaluator before anyone looked at its frames:

| Run | Evaluator | By eye |
|---|---|---|
| 1 | not stopped | right; it was already known to be clean |
| 2 | stopped, too far aside | **cannot be decided**: on open grass when a wild battle ended it |
| 3 | stopped, too far aside | right, 3 s before it hit the boulder at the wall |
| 4 | stopped, stuck | right, but **2 s after** it met the first boulder |

- **No leg end has been tested on a fresh run.** None of the four reached the river.
- **The slope's width has almost no slack.** The full right walk needs 0.9 s; wrong walks are
  caught in time only up to 1.0 or 1.1 s. On the other legs no width is proven.
- **`pass` is untested.** It was added because of runs 1 and 4.
- So ends and stops can be tested offline on any recording; getting past a boulder, only
  on the console.

## PR order

Until step 4, one leg is one event in a plan.

1. **Surface end** on `timed_sticks`: `shows`, `until`, earliest and longest time. It connects
   `Corridor_surface` to the running walk as a watcher. No daemon change. It fails if the end never
   comes, and must first be checked on full-size frames.
2. **Connect the picture end**, or refuse it in a plan until it is connected.
3. **Lost and direction**, from saved pictures: logged only at first, then allowed to stop a walk.
4. **The leg list** in the plan format, once steps 1 to 3 have shown which fields earn their place.
5. **Place probe** for `room` and `pass`: logged only until there are more right and wrong walks.
6. **Finding the way back** (`if_lost`), last.

## Questions for the user

1. **Passed checkpoints:** leave them as they are until they break, or rewrite them as legs?
   Proposed: leave them, and use their recordings as tests.
2. **When a leg fails:** stop and retry from the station, or find the way back in the same run?
   Proposed: stop and retry first; step 6 comes later.
3. **The cavern:** will you record one hand drive from the cavern to Station 4, with sticks and
   frames? Without it that walk stays a draft.

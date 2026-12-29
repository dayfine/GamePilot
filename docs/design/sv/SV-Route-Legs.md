# SV: a long walk as a few legs that can be checked

This page is the design. How much of it is built stands in the
[roadmap](../../roadmap/sv-wild-pokemon-avoidance.md), rows P9 to P11; which walks run by their
places, and the maps, stand in the [Area Zero atlas](../../roadmap/sv-area-zero-atlas.md).

## Why

In Area Zero the minimap gives neither place nor heading. A plan there is a list of stick moves,
and a small drift early on ends at a rock 30 s later. The stick moves do not say where the walk is
going, so nothing can tell that it went wrong. A leg says it.

## The files

Under `src/games/pokemon/sv/programs/autostory/`:

- `routes/<name>.json`: one walk. `read_by` says what tells where the player is: `"maps"`, the maps of
  points found in the picture. `ground` names the ground it runs over. Then come the places from the
  start (`from`, `via`, `goal`), how long it may run with no place believed (`unplaced_s`), and the
  same walk as a person would describe it (`described`).
- `grounds/<name>.json`: what stands on an area's plane (rocks, drops, walls), what its `floor` is
  (`"lawn"`, also when left out, or `"cave"`), and the id of the set of `maps` that has this plane.
  Every route over the area names this one file.

```json
{
  "read_by": "maps",
  "ground": "from-station-2",
  "from": {"right": 0, "ahead": 0, "heading": 0},
  "via": [{"right": 37.94, "ahead": 12.35, "level_after": true}],
  "goal": {"right": 29.2, "ahead": 50.1},
  "unplaced_s": 25,
  "described": {"legs": [], "landmarks": [], "sights": []}
}
```

(One of the twelve `via` places is shown, and the lists of `described` are left out.)

`right` and `ahead` are seconds of running on the ground's plane, from an origin that all its routes
share; `from.heading` is measured from that plane's ahead. For Station 2 to 3 the origin is the
walk's own start. `level_after` marks the one place from which the ground is level to the end.

The maps lie outside the repo, in the folder that `GAMEPILOT_SV_PLACE_MAPS` names. Places read in
another set would lie elsewhere, so the ground keeps the set's id, a digest of its files. A run whose
plans name a route is refused before it starts when no maps are held, or none with that id.

### The walk as described

**A walk stays in its corridor and keeps going. No leg says so.** A leg says only what a person
would tell someone who already does that: roughly where to head, which side to take where there is a
choice, what the ground does, and what to look for on the way.

`described` holds the `legs` in order, and the `landmarks` and `sights` they name: what each looks
like, and what reads it. A leg:

```json
{
  "leg": "along the rim to the bare ground",
  "go": {"heading_deg": [0, -20, -70, -60, -90, -105]},
  "keep": "left",
  "drop": ["left"],
  "confirm": ["tree with the beam"],
  "until": {"ground": "bare"}
}
```

| Field | Meaning |
|---|---|
| `leg`, `note` | A name a person would use; `note` is only for the reader of the file |
| `go.heading_deg` | Rough headings in the order they are run. Right is positive |
| `keep` | `left` or `right`: the side to take where the way divides or the ground is open |
| `slope` | `down` or `up`. Down, the way on is hidden until the camera looks down |
| `drop` | The sides where an edge lies close to the way. An edge that no leg names is no reason to turn or stop |
| `confirm` | Landmarks seen on the right way. Not seeing one does not end the leg |
| `until` | What ends the leg: the `ground` turns to `grass` or `bare`, a `heading_deg`, a `landmark` in view, or a `sight` such as the scene's text box |

Only `leg`, `go` and `until` are required.

`Described_route_decode` refuses unknown fields and words, no legs or headings, a heading outside
-180 to 180, two legs, landmarks or sights of one name, a landmark or sight that a leg names but
that is not described, and a landmark that no leg names. A landmark or sight that ends a leg must
have a `read_by`; a landmark that only confirms may be without. The decoder checks only that it is
there: a `read_by` that no reader goes by is text for a person.

**In `described`, heading 0 is the ahead of the ground's plane.** On the routes so far that is
the way the camera faces at the start, before any stick. For Station 2 to 3 the camera's view lay
about 1° to the right of it: -0.2, 3.7, 0.7, 1.4 and 2.5° in tries 9 to 13 (median 1.4, spread 4).

## What the files leave out

The first draft of this design had more fields. The walks showed what a person has to write and
what is better worked out:

1. `go.heading_deg` is a list of rough headings; there is no `bends`.
2. `pass`, `room`, `expect` and `fail_fast` are worked out by what lays the way, from measured
   ground. `room` has a left and a right.
3. A leg does not say how much grass a picture shows. A person would not, and the numbers belong to
   the reader.
4. A stretch without a known picture does not fail a leg: the walk runs on without a place, for at
   most `unplaced_s`.
5. Time is counted in seconds of running. A dodge counts neither toward the time nor as a wrong
   direction.
6. There is no earliest time.
7. There are no `inputs` and no `if_lost`: the sticks are laid while the walk runs, from the places
   or, where there is none, from the leg.

The measured ground (rocks, drops) is in the ground's file. It and the maps it is drawn on come from
our own hand drive and runs only. The runs below used an older ground, in which the source of some
rock outlines is not recorded and may be a walkthrough video, and near the start they read the
player's place in maps made from that video.

## On the console

These runs were steered by Python tools beside the program, which are not on `main`.
Station 2 to 3 in Violet, on 2026-12-25, with four legs in an earlier wording. Each run went from the save inside
Station 2 into Station 3, nothing was saved, and nobody helped on the way. Run names are
`2026-12-25-99.92-area-zero-s2-s3-in-one-run-testing-<n>`.

| Try | Run | Result | Wild battles, all fled | Pictures that gave a place | Longest without a place |
|---|---|---|---|---|---|
| 11 | 3 | pass | 2 | 50 of 74 | 7.0 s |
| 12 | 4 | pass | 0 | 70 of 87 | 5.5 s |
| 13 | 5 | pass | 1 | 61 of 106 | 4.0 s |

What these runs do not show:

- **The legs did not steer or stop anything by themselves.** The tool worked out a way from the legs
  and the measured ground, and laid the sticks along it. The check of each leg only wrote to a log.
- **The leg check is not proven.** In tries 11 and 12 it saw the first three legs end; the last ends with the walk.
  In try 13 it wrongly called the first leg failed during a dodge, and was silent from then on.
  That was changed afterwards and has not been on the console since.
- One section, one game, one save, one day. Scarlet and the other sections are untested.

## How a walk uses its legs

1. **The places steer wherever one is believed.** The legs are for the stretches where none is.
2. **A walk is on one leg at a time, in order, and never stands still to decide.** The player runs on
   along the leg while its `until` is read picture after picture, and goes over to the next leg, still
   running, once enough pictures in a row agree, so that one odd picture ends nothing. A `sight` ends
   the leg at once.
3. **Without a place it runs along the leg's heading and stays in the corridor.** What blocks one
   side makes it lean to the other. Of the edges, only a `drop` that the leg names may make it turn
   or slow down.
4. **A landmark gives the heading while it is in view.** It is read again in every picture as the
   player runs, and the heading follows it. The last leg to a station heads for the huts.
5. **Each kind of landmark has a reader of its own**, which goes by the name in `read_by`. A walk is
   given the readers and asks only those its leg names, so a new kind changes no other code than the
   list of readers.
6. **Each part is logged before it steers.** It reads beside a walk that the places steer, and steers
   once what it logged is right.

## Questions answered

1. **Passed checkpoints** stay as they are. Descriptive legs are separate copies.
2. **When a walk goes wrong** it recovers in the same run; it does not go back to the station.
3. **The cavern to Station 4** comes later, from inferred inputs. No hand drive is needed.

# SV: a long walk as a few legs that can be checked

Status (2026-12-27): **a route is one file, with Station 2 to 3 as the first. A probe plan walks it
through its places; the described legs are read and checked, and steer nothing yet.** The console runs below
are older: Python tools beside the program, which are not on `main`, steered them. Maps:
[Area Zero atlas](../../roadmap/sv-area-zero-atlas.md).

## Why

In Area Zero the minimap gives neither place nor heading. A plan there is a list of stick moves,
and a small drift early on ends at a rock 30 s later. The stick moves do not say where the walk is
going, so nothing can tell that it went wrong. A leg says it.

## The files

Under `src/games/pokemon/sv/programs/autostory/`:

- `routes/<name>.json`: one walk. `read_by` says what tells where the player is (today only
  `"maps"`, the maps of points found in the picture), `ground` names the ground it runs over, then
  come the places from the start (`from`, `via`, `goal`), how long it may run with no place
  believed (`unplaced_s`), and the same walk as a person would describe it (`described`).
- `grounds/<name>.json`: what stands on an area's plane (rocks, drops, walls), and the id of the
  set of `maps` that has this plane. Every route over the area names this one file.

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
plans name a route is refused before it starts when there are no maps, or maps with another id.

A plan's walk names the route by its file:

```json
{"route": "station-2-to-3", "wild": "flee_and_go", "end": "dialog_race"}
```

It is on foot, goes on after a wild battle it fled, and with this `end` a talk ends it. It passes
only when that is near the route's goal.

`described` holds the `legs` in order, and the `landmarks` and `sights` they look for: what each
looks like, and what reads it. A leg:

```json
{
  "leg": "round the left bend",
  "go": {"heading_deg": [20, -35]},
  "shows": {"surface": "grass", "at_least": 0.5},
  "until": {"heading_deg": -35}
}
```

| Field | Meaning |
|---|---|
| `leg`, `note` | A name a person would use; `note` is optional and only for the reader |
| `go.heading_deg` | Rough headings in the order they are run. Right is positive; 0 is the camera's view at the door |
| `shows` | What is seen on the leg: a share of grass, or a landmark. Required. The end counts only after it was seen |
| `until` | What ends the leg: a share of grass, a heading, or a sight such as the scene's text box |

A share is `at_least` (in the box straight ahead) or `at_most` (in every box: left, middle, right).
Grass is the only surface a described route takes.

`Described_route_decode` refuses unknown fields, missing ones other than `note` and `read_by`, no
legs or headings, a heading outside -180 to 180, a share outside 0 to 1, and a landmark or sight
that a leg looks for but that is not described or has no `read_by`. Here `read_by` is text for a
person: the check is that it is there, not that the reader works. It also refuses two legs, two
landmarks or two sights of one name, and `on_legs` that leaves out a leg showing the landmark or names one that is not there.

**In `described`, heading 0 is the way the camera faces when the player first stands outside the
section's starting door and has control, before any stick.** Every section uses this rule, so the files do not repeat it.

The Python tools keep the axes of their own maps. For Station 2 to 3 the door's view lies about 1° to
the right of the maps' 0: -0.2, 3.7, 0.7, 1.4 and 2.5° in tries 9 to 13 (median 1.4, spread 4), from the
first places read in each run less the camera turn sent since the door. Rounded to 5°, every heading
of the described legs is the same number in both axes.

**"Left" is a direction, not an edge.** Nothing follows the edge of the grass.

## What the files leave out

The first draft of this design had more fields. The walks showed what a person has to write and
what is better worked out:

1. `go.heading_deg` is a list of rough headings; there is no `bends`.
2. `pass`, `room`, `expect` and `fail_fast` are worked out by the tool that lays the way, from
   measured ground. `room` has a left and a right.
3. `shows` is on every leg and may name a landmark. Not seeing it in time counts as a failed leg.
4. `until` may also be a heading or a named sight. A stretch without a known picture does not fail
   a leg: the walk runs on without a place, for at most `unplaced_s`.
5. Time is counted in seconds of running. A dodge counts neither toward the time nor as a wrong
   direction.
6. There is no earliest time: an end counts only after the leg has shown its own ground.
7. There are no `inputs` and no `if_lost`: the sticks are laid from the places while the walk runs.

The measured ground (rocks, drops) is in the ground's file. It and the maps it is drawn on come from
our own hand drive and runs only. The runs below used an older ground, in which the source of some
rock outlines is not recorded and may be a walkthrough video, and near the start they read the
player's place in maps made from that video.

## On the console

Station 2 to 3 in Violet, on 2026-12-25, with these four legs. Each run went from the save inside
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

## What the program itself does not do yet

- The described legs do not steer a walk; the places do.
- No reader connects the ground in the picture to a leg's `shows` or `until`.
- It has no reader for the huts.
- It does not tell which leg it is on, or that a leg has failed.

## Questions answered

1. **Passed checkpoints** stay as they are. Descriptive legs are separate copies.
2. **When a walk goes wrong** it recovers in the same run; it does not go back to the station.
3. **The cavern to Station 4** comes later, from inferred inputs. No hand drive is needed.

## Next

1. Station 1 to 2, then the entrance to Station 1: each route in its own PR, once it has passed on
   the console, with its ground if that is new. A test reads every route of the folder.
2. The program follows the described legs, one part above at a time.

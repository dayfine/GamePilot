# SV: a long walk is a few legs, as a person would say them

This page is the design. How much of it is built stands in the
[roadmap](/docs/roadmap/sv-wild-pokemon-avoidance.md), rows P9 to P11.

## Why

In Area Zero the minimap gives neither place nor heading, so a walk has to find its way in the 3D
view. A person who watched someone play it could write the way down in four or five lines, and
someone else could walk it from those. A plan should be those lines.

**The legs are the whole plan of the walk, and they steer it.** No list of places, headings, times
or sticks lies under them, and a route names no other file. What a walk cannot do from its legs is
a missing reader or a missing rule, not a reason for numbers in the plan.

## An example

Station 2 to Station 3:

1. Right, along the grass slope and down to the river, the rock wall on the right, until on the
   riverbed.
2. Across the river, until grass.
3. To the tree and past it, the tree on the right, until the huts are in sight.
4. To the huts, until someone talks.

```json
{
  "legs": [
    {
      "leg": "along the slope, down to the river",
      "go": "right",
      "slope": "down",
      "beside": {"left": "river", "right": "wall"},
      "until": {"ground": "bare", "after": "grass"}
    },
    {"leg": "across the river", "go": "ahead", "until": {"ground": "grass", "after": "bare"}},
    {
      "leg": "past the tree",
      "go": "ahead",
      "pass": {"landmark": "tree", "on": "right"},
      "until": {"in_sight": "huts"}
    },
    {"leg": "to the huts", "go": "ahead", "to": "huts", "until": {"scene": "dialog"}}
  ],
  "landmarks": {
    "tree": {"looks": "a single tree on the far bank", "read_by": "lone_tree"},
    "huts": {"looks": "white hexagonal huts with blue roof edges", "read_by": "station_huts"}
  }
}
```

## A leg

**A walk stays in its corridor and keeps going. No leg says so.** A leg says only what a person
would tell someone who already does that.

| Field | Meaning |
|---|---|
| `leg`, `note` | A name a person would use; `note` is only for the reader of the file |
| `go` | `ahead`, `left` or `right`: where the leg sets off to, seen from the way the player came |
| `to` | The landmark to run to |
| `pass` | A landmark to run past, and the side it is `on` |
| `keep` | `left` or `right`: the side to take where the way divides or the ground is open |
| `slope` | `down` or `up`. Down, the way on is hidden until the camera looks down, and the ground ahead falls |
| `beside` | What lies close on a side: a `wall`, a `drop`, a `fence` or a `river` |
| `until` | What ends the leg |

`leg`, `go` and `until` are required. `until` is one of:

| `until` | The leg ends when |
|---|---|
| `in_sight` | the landmark is in view |
| `passed` | the landmark, named by `pass`, has gone out of view on its side |
| `ground` | the ground under the player is `grass` or `bare`; `after` names the ground that must come first |
| `scene` | the game takes over: a `dialog` or a `fade` |

A landmark has what it `looks` like, for a person, and the reader that finds it (`read_by`). A leg
may only name landmarks that are described, and every landmark must have a reader: the walk depends
on each.

There are no degrees. "Right" is enough where the corridor or a landmark gives the rest, and where
neither does, the leg needs a better landmark.

## How the legs steer

1. **One leg at a time, in order, always running.** `until` is read in picture after picture while
   the player runs. The next leg takes over once enough pictures in a row agree. A `scene` ends the
   leg at once.
2. **`go` turns the view first.** The camera turns to that side, while running, until the leg's
   landmark or the open corridor on that side is ahead. If that landmark was in view shortly before
   the leg began, the camera turns to where it was instead.
3. **A landmark in view gives the heading**, read again in every picture: straight at it for `to`,
   to the open side of it for `pass`.
4. **With no landmark in view the corridor gives the heading.** The walk keeps to the open way
   between the leg's two sides, as a driver keeps to the road. While a `wall` and a `river` that
   are `beside` the way run the same way, it goes along them, in the middle of the open ground.
   Once they part, or only the river is left, it goes along the river. `keep` decides where two
   ways are open.
5. **A leg's warnings turn the camera and bound the dodges.** `slope` tilts it until the way on
   shows; `down` also places wild Pokémon on ground that falls. No dodge leaves the
   way toward a `drop` or a `river` that is `beside` it. An edge that no leg names is no reason to
   stop.
6. **A dodge or a flee is an interruption of the leg, not a new leg.** The walk turns back to the
   leg's landmark or corridor afterwards.

## When it goes wrong

Recovery is by looking, on the same leg if its landmark was ever seen:

- **Held:** the player pushes and the picture does not move. Back off, turn to the open side, then
  go on to the landmark.
- **Landmark lost:** it was in view and is gone, not on its `pass` side. Turn the camera to the side
  where it was last seen, then run to it again.
- **Landmark never seen:** look for it to both sides. If it is not there, the leg before may have
  ended too early: run on by that leg again, the next time from two legs back, then three. As soon
  as the landmark surely shows on the way, the walk goes on by the leg it went back from. It never
  goes back over a leg whose end names the ground that comes first (`after`): that one surely
  ended. Once across a river he looks for the landmark on the far side. After three times back the
  walk fails.
- **Missed at the end:** the player stands at the huts and no scene comes. Back off until the door
  is in view and run at it again, a set number of times.
- **Close to a door,** going in is the escape from a wild Pokémon, so the walk keeps to the door.

A leg that has not ended after far longer than such a leg can take fails the walk too. The failure
gives the leg's name.

## Readers

Each kind of landmark has a reader of its own, which goes by the name in `read_by`. A walk is given
the readers and asks all those its route's landmarks name, whichever leg it is on, so a new kind
changes no other code than the list of readers.

## Proof

A leg is graded offline before it steers on the console: recorded console walks tell where the
player was in each picture, and the heading the leg gives there is compared with the way that led
on. Places measured on those walks are used for that and stay with the research records. They are
not in a plan, and a walk does not read them.

A route is steered by its legs or by measured places, never by both. The walks that run by measured
places change over one at a time, each when its legs pass offline and then three times in a row on
the console. When the last one has, the place format goes.

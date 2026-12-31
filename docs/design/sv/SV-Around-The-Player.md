# SV: what is around the player, believed and kept up to date

A walk keeps one belief of what is around the player: what it is, where it is and how sure that
is. Every picture updates it, and every rule that steers asks it.

## Why

A picture shows only what is in front of the camera, and a reader misses things that are in it.
A person who saw the huts on the left and then ran round a rock still knows where the huts are.
A rule that looks at the newest picture alone does not, and a rule that keeps a memory of its own
helps nobody else: huts seen while an earlier leg is run again are of no use to the leg that needs
them.

## What is believed

Each thing has:

- **a kind**: a landmark (by its name in the route), wall, drop, rock, river, fence, open ground,
  wild Pokémon;
- **a place** relative to the player: a direction, and a distance when one is known. A far landmark
  often has a direction only;
- **how sure** it is: how often it was seen, and how often it was looked for in vain;
- **when** it was last seen.

## How it is updated

1. **The player moves.** Every place is carried along by his turn and his steps, as measured from
   the pictures, or by the sticks sent when a picture gives no measure. A place grows less exact
   with every step it is not seen. A direction without a distance holds only for a short run.
2. **It is seen again.** The reading is matched to the thing of that kind nearest to it, which
   becomes surer and moves to where it was read. A reading that matches nothing starts a new,
   unsure thing. One reading alone steers nothing.
3. **It should be in view and is not read.** It becomes less sure. Out of view, or behind something,
   counts neither for nor against it.
4. **It is touched.** A player held where the ground was believed open has found something solid
   there; ground he ran over is safe.
5. **The heading is corrected.** A thing that is surely known and is read somewhere else tells that
   the believed heading is off, by the same angle for everything. A battle or a fall makes the
   heading unsure until such a reading.

A wild Pokémon moves by itself, so its place goes stale far sooner than a rock's.

## Who asks it

| Rule | Question |
| --- | --- |
| A leg's lead | Where is this landmark, wall or river? |
| The end of a leg | Has the landmark been passed? |
| A dodge | What is near his way, and which side is open and not a drop? |
| Held | Which way is open? |
| Keeping off a drop | Does the ground end ahead of him or beside him? |
| Lost | Is anything of the route known, and where? |

The belief says what is there. It does not say where to run: that stays with the rules.

## Lost

The walk is lost when, for a while, no leg has ended and the player has gained no distance, even
with what the leg looks for in view: a rock may stand before it. The time runs on through a step
back to an earlier leg. He then goes back to open ground. With no landmark known he looks all the
way round from there. He runs to the first one known, going on with the leg that leads there.

## Order

Each step replaces the memories it makes needless and is kept only if the recorded and simulated
walks get no worse.

1. Landmarks, and the heading corrected by them.
2. Lost.
3. Walls, drops, rocks, the river and open ground.
4. Wild Pokémon.

## Proof

- Recorded pictures: a thing seen, turned away from and seen again is believed within a few degrees
  of where it is read the second time.
- Real hazards from our own walks, where the player fell or was held, are believed before he
  reaches them.
- [The simulated and recorded walks](/docs/research/sv-walk-tests/README.md): no fewer arrive and
  no more fall.

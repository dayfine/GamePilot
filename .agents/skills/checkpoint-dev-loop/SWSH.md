# Checkpoint Dev Loop — Sword/Shield plan rules

Companion to [SKILL.md](SKILL.md) and [REFERENCE.md](REFERENCE.md) for SwSh AutoStory plans
(`src/games/pokemon/swsh/programs/autostory/plans/`). The general loop applies; these are the
SwSh-specific traps that cost the most test runs in 03.xx–04.xx.

## Before the first leg

- **Map first.** Read or build the area's waypoint map
  ([`src/games/pokemon/swsh/maps/README.md`](../../../src/games/pokemon/swsh/maps/README.md)).
  Even when the legs stay timed `walk_clearing_battles` (`walk_route` can't cross grass or
  fight yet), the map shows which way the roads go and where the loops and dead ends are.
  Without it, 04.03 took 24 test runs and 04.05's lookout loop took 17.
- **Anchor each walk on something the player hits**: a wall, a fence corner, a door fade. Don't
  anchor on a timed distance from the previous stop.

## How walks end

| End | Use it for | Trap |
| --- | --- | --- |
| `wall` | Fixed points: fences, signs, NPCs blocking a gap | Stops at the first stall on **any** leg, including time left over after a cleared battle. Write one leg per event; give a short step that rubs a ledge `end: done` in its own event. A wild battle can start after both control checks, so the next walk should clear battles too. |
| `dialog` | Story NPCs in towns and rooms | A wild battle's text ("Go! Starmie!") ends it as readily as the story's. Never near grass: there, let `walk_clearing_battles` take story scenes as interrupts and end on a wall or on time. |
| `fade_black` | Doors, warps | Release the stick when the fade starts: the player spawns facing the way they came, and a held stick walks straight back out. |
| `done` (time) | Short steps between fixed points | Fails if the player stalls before the time is up, so don't time a leg into a fence: end it on `wall`. |

Every end above but `wall` fails fast when motion flow reads a stall. In a room with a fixed wide
shot (a stadium lobby), only the small player sprite moves and the flow reads a stall while the
player walks. There, give the walk `"stall_check": false`: each leg holds its full time, and
`dialog`, `fade_black` and `done` still end it as usual. Battles and unknown screens still stop it.
It can't be combined with `end: wall`, since only the stall check sees a wall.

## Trainers and NPCs

- Trainers met from the side don't engage, and timed legs drift a body-length in crowded rooms.
  Walk into the target from open floor with `end: wall`, then `talk_until_battle` turning to
  face it (150 ms stick taps; 80 ms doesn't turn).
- A scene that takes control mid-walk (a Yamper barking, Sonia at the lookout) is cleared like a
  battle by `walk_clearing_battles`, which then resumes the remaining legs.

## Camera

- The camera is fixed but turns along some paths, so headings are relative to the screen.
  It turns the same way every time, so hand-found legs reproduce, but only from the
  same pose.
- Free-camera return routes: reverse the leg order and mirror each heading (h → 360 − h). Take
  durations from run frames, not from the way out: a `fade_black` leg often overshoots its
  walking time, and cutscenes can move the player.

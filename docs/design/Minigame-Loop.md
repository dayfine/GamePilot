# Minigame loop: goal, progress, world model, modes (2026-12-06)

Status: **design only**. Proposes one shared loop for playing minigames on the console (look →
score → decide → act → log), with each minigame supplying only its readers and moves. The first
user is SwSh's Turffield Wooloo herding, whose action (`wooloo_herd`, #900) grew one rule per
failure and still got lost in the third pen.

## 1. Problem

A minigame is a short, self-contained game inside the game: herd the Wooloo onto the mat, dig
the Underground wall, make a sandwich, win a contest. Unlike a walk or a battle, the program
cannot follow a fixed script: things on screen move, the player's moves change them, and the
end comes when a goal is met, not after a set route.

The herd action shows what goes wrong without a shared shape:

- **No goal number.** It ended on guesses (a sweep that saw no wool, the bales gone for 24 looks)
  because it never read how many Wooloo were home. The board beside the mat shows it all the
  time (`17/20`).
- **No sense of progress.** In pen 3 it took 230+ steps (6+ min) with 17 of 20 home and three
  left at the south end. It never went south: nothing told it that some were missing, so it kept
  chasing things in view.
- **Things that never move were chased.** The board, a fence post, a flower each read as wool,
  were chased for 4 steps, ignored for 15, then chased again.
- **Lost position.** Where the player was came from timed dead reckoning, which drifted
  (`-9.7 s E` while "keeping to the east side").
- **Rules piled up.** Lanes, start row, south wall, side, close-in, cutscene end, ignore-still:
  each fixed one run and made the next one harder to follow.

## 2. The questions every minigame answers

| Question | Herding answer | Who supplies it |
|---|---|---|
| What is the goal? | All Wooloo on the mat: board reads `20/20` | minigame: **progress reader** |
| Is this move getting us closer? | Board count up; the pushed Wooloo moved toward the mat | loop scores, minigame gives the **proxy** |
| What is on screen that matters? | Player, Wooloo, Yamper, board, mat, walls | minigame: **entity readers**, **landmarks** |
| Where am I? | Relative to walls, mat, board | minigame landmarks, loop keeps the pose |
| What do I do next? | Push the nearest Wooloo north; none in view but some missing: search | loop picks the **mode**, minigame gives the **moves** |
| How do I plan a move? | Get behind the Wooloo on its line to the mat, close in, push | minigame: **approach** |
| When am I done, or stuck? | `20/20` or bales falling; no progress in N moves | loop, from the progress reader |

## 3. The loop

```
look ─► world model ─► score last move ─► mode ─► plan ─► act ─► log ─┐
 ▲                                                                    │
 └────────────────────────────────────────────────────────────────────┘
```

### 3.1 Progress: a number read from the screen

Each minigame has a **progress reader**: `progress : frame -> (done : int * total : int) option`.
`None` when it is not in view. The loop keeps the last value read.

- Done is `done = total`, or a minigame's own end screen (the bales' cutscene), never a guess.
- **Remaining** (`total - done`) drives the search: some remaining and nothing in view means
  "go look where we have not looked".
- Where no number shows, the minigame gives a proxy (wool left in view, a timer).

### 3.2 Scoring every move

After each act the loop compares the world before and after:

- **Progress**: did the count go up?
- **Proxy**: did the target move toward the goal (Wooloo north, toward the mat)?
- **Self**: did the player move at all (motion flow, #707), or hit a wall?

A move with no gain on any of them is a **miss**. N misses in a row is a **stall**, which changes
mode (3.4). Every step logs `mode, target, move -> Δprogress, Δproxy`, and each stage logs its
time against an expected time, so a slow stage shows at a glance.

### 3.3 World model: entities and landmarks

- **Entities**: things the minigame has (player, Wooloo, Yamper), each with kind, screen position
  and motion tracked across looks. The tracker is shared; readers are per minigame.
- **Scenery**: anything that reads as an entity but never moves across many looks and moves
  with the camera (the board's Wooloo picture, a post) is marked scenery for the rest of the run,
  not ignored for 15 steps and chased again.
- **Landmarks**: fixed things that tell where the player is (walls, the mat, the board, pen
  edges). The pose comes from them; timed dead reckoning only fills gaps between sightings and is
  reset at each one.
- **Map of seen areas**: a coarse grid of the play area marking where the player has looked and
  when. Search uses it.

### 3.4 Modes

| Mode | When | Does |
|---|---|---|
| **Act** | A target is in view | Plan the approach, push, check the result |
| **Search** | Remaining > 0, nothing in view | Go to the least recently seen area (pen 3: the south end), sweeping |
| **Recover** | A stall, or a screen that is not the play field (battle, dialog) | Clear the screen, re-anchor on a landmark, then Search |
| **Done** | Goal met | Stop, let the plan's next event take the cutscene |

Modes are the only top-level branching. Fixes go into a mode's planner or a reader, not into
new top-level rules.

### 3.5 Planning a move

- **Pick the target** by value and cost: the closest, or the cluster easiest to push together.
- **Approach**: stand behind the target on its line to the goal, close in (far targets get away,
  or a Yamper scatters them), then push in short holds, looking after each.
- **Hazards that move** (Yamper running anti-clockwise) are avoided or used: push with their run,
  not against it.

## 4. What a minigame supplies

```ocaml
module type MINIGAME = sig
  type entity_kind
  val progress : look -> (int * int) option     (* done, total *)
  val entities : look -> (entity_kind * point) list
  val landmarks : look -> landmark list          (* fixes the pose *)
  val area : area                                (* coarse grid to search *)
  val approach : pose -> target:point -> goal:point -> move list
  val proxy : before:world -> after:world -> target -> float
  val clear_screen : unit -> (unit, failure) result
end
```

The loop (`Minigame_loop.Make (M)`) owns look, track, score, mode, search, log and the
`game_steps` record (look, hold, wait, now, log). It names no game. Engine-wise it is an action
like any other: a plan event `herd_wooloo` calls it with the pen's args.

## 5. Herding mapped onto it

| Part | Today (#900) | In the loop |
|---|---|---|
| Progress | none | **new** `Wooloo_board` reader: digits on the board |
| Entities | `Wooloo_flock` (wool blobs), player's shirt | same, plus Yamper later |
| Scenery | ignore a still target for 15 steps | marked once, for the run |
| Landmarks | `Wooloo_mat`, `Hay_bales`, wall stalls | same, feeding the pose |
| Search | lane sweeps from the start row | least seen area first, driven by remaining |
| Done | bales cutscene, 4 guess rules | board `20/20` or the cutscene |
| Act | `Wooloo_push.move_toward` | same |

Most of the herd code stays; the guess end rules and the extra branches go.

## 6. Other minigames that fit

- BDSP Underground digging: progress = items uncovered, entities = item outlines, hazard = wall
  cracks.
- SV sandwich: progress = ingredients placed, entities = ingredients on the bread.
- Contests, Octopath 0's minigames, PLZA side games.

Each needs only the readers and moves; none needs a new loop.

## 7. Plan

1. This doc (review).
2. `Wooloo_board` reader with frames from the pen runs (17/20 crops read cleanly at 640×360 from
   mid-pen), perturbation tests as for every colour reader.
3. `Minigame_loop` with modes, scoring, scenery and the seen-area grid; herding moved onto it.
4. Pen 3 to 3/3, then pens 1 and 2 again on the new loop.

## 8. Open questions

- Where does the loop live? It names no game and uses only `game_steps`, so a game-agnostic
  home (`src/engine/minigame_loop`) seems right over `src/pokemon/`.
- Is the seen-area grid worth it for herding, or does "go to the far end from where we have
  been" cover it?

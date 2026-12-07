# Minigame loop: goal, progress, world model, modes (2026-12-06)

Status: **design only**. Proposes one shared loop for playing minigames on the console (look →
score → decide → act → log), with each minigame supplying only what it sees, how it decides and a
simulator. The shape is drawn from BDSP's Underground mining, which already splits seeing from a
pure, simulator-tested solver, and SwSh's Turffield Wooloo herding (#900), which grew one rule
per failure and still got lost in the third pen. Mining is ported first, then herding.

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

## 4. Two minigames, one shape

The shape is drawn from two minigames that differ as much as minigames do: BDSP's Underground
mining (#327, #328: a still board, turn by turn) and SwSh's Wooloo herding (#900: things that move
on their own, in real time).

### 4.1 BDSP mining already has it

| Part | Mining (on main) |
|---|---|
| See | `Mining_grid` reader → `Mining_wall.observation` (dirt layers, iron, exposed items per cell) |
| Decide | `Mining_solver.decide : goal -> tally -> observation -> action`, pure |
| Act | `Mining_play`: move the cursor, pick the tool, strike |
| Progress | items uncovered of the number announced (`Mining_announce_reader`); `Mining_counters` and the slate goal across walls |
| Budget | wall integrity, 49 points, read from the crack gauge and counted locally |
| Done | wall finished, or the solver bails (collapse) when no wanted shard can be left |
| Test | `Mining_wall`, a pure simulator: the solver plays thousands of walls offline |
| Search (overworld) | minimap sparkles are the targets; the Hideaway doorway bounce respawns them |

The split of seeing, choosing (pure) and doing, with a simulator for the choosing, is what herding
lacks: every herd fix costs a five-minute console run.

What mining lacks: `game_steps` (its acts return `unit`, results are strings), and step scoring
or modes (its board does not move by itself, so it needs them less).

### 4.2 The shared shape

```ocaml
module type MINIGAME = sig
  type look                 (* one frame's readings *)
  type observation          (* what the minigame makes of it, with its memory *)
  type memory               (* kept between looks: cursor, tool, tracks, scenery, pose, goal *)
  type action               (* one move: strike (col, row, tool); hold (heading, ms) *)
  type press                (* one console input *)
  val observe : memory -> step:int -> look -> observation sighting  (* Playing obs | Ended why *)
  val progress : memory -> observation -> progress                 (* done of total, budget left *)
  val decide : memory -> stalled:bool -> observation -> action decision
                            (* pure: Move (mode, action) | Done *)
  val inputs : memory -> action -> press input list                 (* Press p | Wait_ms n *)
  val notes : memory -> observation -> action -> string list        (* the move's log lines *)
  val remember : memory -> observation -> action -> memory
end

type progress = { done_ : int; total : int; budget_left : int option }
type mode = Act | Search | Recover
```

Learned from porting mining (#919):

- Reading a frame needs the memory and the step: mining's observation joins the new grid
  with its cursor, last grid, hit counts and integrity count, and ends the wall when the tool
  panel is gone only after a few moves. A look the minigame cannot play is `Ended why`, not
  `None`.
- Done is a decision, not a mode with an action beside it.
- Which presses a move takes depends on the memory (where the cursor is, which tool is
  selected), so the minigame turns an action into `inputs`; the simulator then checks the exact
  presses, not only the moves.
- A stall: the loop counts moves without progress and, past `stall_after`, passes
  `~stalled:true` to `decide`; the minigame picks the recover move. Mining sets no limit.
- The loop logs the minigame's own `notes` and the end; step times go into the outcome
  (elapsed, slowest step), so a port keeps its log lines.

The loop (`Minigame_loop.Make (M)`, `src/engine/minigame_loop`) owns: look → observe → score
(progress before and after) → decide → act through `game_steps` (look, act, wait, now, log) → log, stall counting (N misses → `Recover`), the time per stage,
and the failures. It names no game. A minigame's simulator implements the same `game_steps` over
a model of the board or pen, so `decide` is tested offline the way mining's solver is today.

Moving scenes add a shared **tracker** to `memory` (entities across looks, scenery marked once,
pose from landmarks, a seen-area grid, 3.3); a still board like mining's does not use it.

### 4.3 Each one mapped

| Part | Mining | Herding |
|---|---|---|
| observation | 13×10 cells | wool blobs, player, mat, bales, board |
| progress | items uncovered / announced; integrity left | board `done/20` (new `Wooloo_board`) |
| Act | dig out a wanted shard | approach behind the nearest wool, push north |
| Search | hammer scan, 3 tiles apart | remaining > 0, no wool in view: the least seen end of the pen |
| Recover | (none needed) | battle or dialog cleared; stall → re-anchor at a landmark |
| Done | wall finished or bail | bales' cutscene (the pen's count reached) |
| simulator | `Mining_wall` (exists) | new: top-down pen, wool that flees the player, walls |

## 5. Other minigames that fit

- SV sandwich: progress = ingredients placed, act = drop over the bread.
- Contests, Octopath 0's minigames, PLZA side games.

Each needs only its observation, decide and simulator; none needs a new loop.

## 6. Plan

1. This doc (review).
2. In parallel, so the console keeps working: a narrow pen 3 fix in today's herd: the
   `Wooloo_board` reader (built, branch `swsh/wooloo-board`) gives remaining; remaining > 0 with no
   wool in view searches from the pen's south end.
3. `Minigame_loop` with mining ported onto it first, behaviour unchanged, checked against
   `Mining_wall` offline and one live smoke run on console A.
4. A herd simulator, and herding moved onto the loop: its `decide` tested offline, then pens 1 to
   3 at 3/3 on the console.

## 7. What changes for a reader of the code

- One place to read how any minigame plays: the loop, then the minigame's `decide`.
- A herd or mining fix is a change to `decide` with a simulator test, not a new top-level rule.

## 8. Open questions

- Where does the loop live? It names no game and uses only `game_steps`, so a game-agnostic
  home (`src/engine/minigame_loop`) seems right over `src/pokemon/`.
- Is the seen-area grid worth it for herding, or does "go to the far end from where we have
  been" cover it?
- Does mining's overworld loop (sparkle search, doorway refresh) go on the loop too, as a second
  minigame of the same program, or stay as it is?

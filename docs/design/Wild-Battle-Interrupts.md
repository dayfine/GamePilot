# Wild battles that interrupt a walk: what is shared (draft, 2026-12-06)

Status: **design only**. Asked on
[#840](https://github.com/dayfine/GamePilot/pull/840): "wild battle fight or flee -- how reusable
is this? should probably be a shared pokemon module that can be injectable into games? like the
policy can be injected, the actions are more or less shareable, certain reader / handlers not so
much". This page answers with the split the question draws: a policy, a shared battle loop, and the
parts each game keeps. It assumes #840's run option is gone: a walk always fights, and flees only
when the fight drags on.

## What exists today

The shared half is mostly built already, and SV's walks do not use it.

- `src/pokemon/battle` (`Pokemon_battle`) has the verbs of a battle as one record,
  `Battle.game_steps`: `next_event` (play the text on until the battle asks for something),
  `use_move`, `run`, `send_in`, `level_up`, `answer_use_next`. On it run `Scripted_battle` (SV
  trainer and Titan battles, FRLG's battles) and `Wild_flee` (RUN until over, 5 refusals and it
  gives up; FRLG's walk flee and catch).
- SV has a `Battle.game_steps` adapter, `Sv_actions.Battle_steps`, but its `run` does nothing, so
  SV has written its own flee three times: `Sv_actions.Wild_battle.flee_wild` (the wild hunt),
  AutoStory's `Wild_flee`, and now #840's `Walk_wild_battle`.
- #840/#858/#865 (`Walk_wild_battle`, `After_wild_win`, `Map_walk.face`) put on a walk's own reads
  (dialog, overworld, battle slot, move slot) a fight loop (Fight, the selected move, B through
  text, a turn each time the menu comes back), a 3-turn and 90 s cap, a flee that backs out of the
  move menu, a trapped case (3 refused RUNs: fight on with Tackle, move 2), a Rotom Phone call (B
  until the overworld), the dialog after a win (an evolution or a move offered, B), the end save's
  ball wheel, and a camera turn that failed over a battle.
- The fork does less: SV AutoStory (`PokemonSV_AutoStoryTools.cpp`, `handle_unexpected_battles`;
  `PokemonSV_WorldNavigation.cpp`, `run_wild_battle_press_A`) fights every wild battle by mashing
  A on the top move, never flees, and fails if the lead faints. FRLG's walk
  (`PokemonFRLG_Navigation.cpp`) always flees.
- Elsewhere: FRLG's grid walker clears a wild battle through `Grid_walker.Leg_interrupt.t` with
  `Flee_wild` (the shared `Wild_flee`); BDSP's Underground escapes with
  `Overworld_actions.run_from_battle` (fixed Up, A presses, no `Battle.game_steps` adapter);
  SwSh's `Mash_control.mash_until_overworld ~flee` tries Run twice, then mashes Fight; PLZA's
  battles are real time and have no menu to run from.

## The split

**1. Policy: `Pokemon_battle.Wild_policy`, pure.** What to do at each action menu, from what has
happened so far. No effects, so a game or a plan injects it as a value and it is tested on its own.

```ocaml
type trapped = Fight_on of int list | Give_up
type t = {
  fight : { move_slots : int list; max_turns : int } option;  (* None: flee at once *)
  max_runs : int;          (* refused RUNs before the foe counts as trapping us *)
  trapped : trapped;
  limit_ms : int;          (* backstop for the whole battle *)
  level_up : Level_up_policy.t;
}
type progress = { turns : int; runs : int; elapsed_ms : int }
type step = Attack of int list | Run | Stop of string
val next : t -> progress -> step
val walk : t   (* fight slot 0 for 3 turns, flee, after 3 refusals fight on with slot 2; 90 s *)
val flee_only : t   (* Wild_flee today: RUN, 5 refusals and stop *)
```

The move is a slot, not "whatever the cursor is on": #840 presses A on the selected move, so after
a trapped fight on Tackle the next battle's Fight also uses Tackle. `Attack` takes a list so a
refused move (no PP) rotates, as `Battle_script.Attack` does. Catch-if-shiny is left out: SV reads
no shininess in battle, and an unhandled shiny parks at HOME for a person anyway; a `Shiny` step
joins the policy when a game that reads one (FRLG, BDSP) wants it on a walk.

**2. Shared loop: `Pokemon_battle.Wild_interrupt.run`, over `Battle.game_steps`.** Read the next
event, ask the policy, act; until `Battle_over`. Action menu: the policy's step through `use_move`
or `run`; level-ups, move offers and evolutions to `Level_up` with the policy's `level_up`;
`Switch_in` or `Use_next` (the lead fainted) stop with a failure, as the fork does. It returns
`Won of turns | Fled of runs | Not_over of why`, a value; the caller turns it into its failure.
`Wild_flee.run` becomes `run flee_only`, its outcome mapped as now. No new `game_steps` record:
`Battle.game_steps` is already the shared verb set, and the clock comes in as `now`.

Several of #840's details disappear in this shape rather than move: `use_move` chooses a move from
the action menu and returns, so the move menu never lingers when the fight gives up (the B off the
move menu); turns are action menus; which button plays text on is the adapter's.

**3. Per game.** Each game keeps what reads its screen or knows its world:

- the `Battle.game_steps` adapter: SV's `Battle_steps` gains a real `run` (cursor to slot 3, A:
  #840's `step_toward_run`) and, in its `wild` mode, B and never A through text after the battle
  starts (today it switches to A after 65 s, which would say yes to a move offer);
- telling an interrupt from the walk's own events: SV's 12 s / 20 s wait for a battle menu once the
  overworld goes, expected talk, the Rotom Phone call, the dialog over the overworld after a win
  (`After_wild_win`: SV draws the evolution over the minimap), the end save's ball wheel
  (`Walk_wild_battle.clear`); FRLG's flash timing and tile placement (`Walk_interrupts`);
- what the walk does after: SV's
  [`Walk_interrupt.Battle_over`](../../src/games/pokemon/sv/actions/lib/walk_interrupt.mli), a fresh
  position read and the camera turned again (#865); FRLG's walker, back on the same tile facing the
  same way.

These are where the game is different, and sharing them would make a record of game-specific
hooks with one implementation each. They stay.

## Who adopts it, and what it replaces

| Game | Adopts | Replaces |
|------|--------|----------|
| SV AutoStory | `Wild_interrupt.run walk` | most of `Walk_wild_battle` (its fight, flee and trapped loops) |
| SV wild hunt | `run flee_only` | `Sv_actions.Wild_battle.flee_wild`, `attempt_flee` |
| FRLG walks, catch | `run flee_only` (as `Wild_flee` now) | nothing; FRLG keeps fleeing |
| BDSP | later, with an adapter | `run_from_battle` when its walks need to fight |
| SwSh, PLZA | not now | SwSh's mash flee is another session's; PLZA has no menu |

So the honest count is one game that fights (SV), two that flee through the same loop (FRLG, SV's
hunt), and BDSP when its AutoStory walks meet wild Pokémon. The policy and loop are worth having
because SV already uses `Battle.game_steps` for trainers and would stop keeping a second battle
loop; they are not yet worth more knobs than SV's walk and the flee-only case need.

## Migration, as small PRs

After #840, #858, #865 and the option drop merge, each its own PR, SV first:

1. `Wild_policy` in `src/pokemon/battle`, pure, with tests; `Walk_wild_battle` takes its caps and
   slots from `Wild_policy.walk`. Presses unchanged (structural: a new shared module).
2. `Wild_interrupt.run` on a fake `Battle.game_steps`, tests for win, give-up-then-flee, trapped,
   fainted lead; `Wild_flee.run` as `run flee_only`, FRLG's tests unchanged.
3. SV `Battle_steps`: a real `run`, B only in `wild` mode; tests on recorded frames.
4. SV `Walk_wild_battle` calls `Wild_interrupt.run` on `Battle_steps.make ~wild:true`; detection,
   calls, after-win and the save's clear stay. This changes the probes subscribed and the presses,
   so it is not identical at the wire: three console passes on wild-heavy checkpoints (02.20,
   02.21, 02.25) and the walk replays recorded again.
5. SV's wild hunt flees through `run flee_only`; `Wild_battle.flee_wild` goes.

BDSP and SwSh adopt it when their walks need it, not before.

## Risks

- **One game's evidence.** The caps (3 turns, 90 s, 3 refused RUNs, Tackle in slot 2) come from
  four SV console runs in one day. They are `Wild_policy.walk`'s values, not the shared loop's, and
  a second game gets its own value.
- **FRLG is different on purpose.** Its walks flee by design, the grid walker needs the player
  back on the tile, and its `Leg_interrupt.clear` returns `unit` (`Flee_wild` raises). Fighting
  there would bring FRLG's level-up screens into every walk; it keeps `flee_only`, and turning its
  raise into a `Result` is a separate fix.
- **Step 4 is the costly one.** Moving SV's walk from its own reads to `Battle_steps` is a
  behaviour change at the wire and needs console time; if it does not pay, stopping after step 3
  still leaves the policy shared and one SV flee instead of three.
- **"Can't escape!" and a trainer's refusal look alike** to every reader we have; the loop counts
  refusals, as `Wild_flee` and #840 do, and does not tell them apart.

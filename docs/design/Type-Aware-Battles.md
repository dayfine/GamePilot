# Type-aware battles and team prep (draft, 2026-12-06)

Status: **design only**. Asked by the user for SV AutoStory: "we should also periodically take some
times to revise our moves and get prepared for the battle ahead, e.g. again water type we should
not use fire move". This page splits that into a move choice made in battle and a prepare step made
before a big fight, and stages both from a plan-level hint up.

## What exists today

- SV's trainer and Titan battles (`trainer_battle`, `titan_battle` in `Sv_rules.Action`) play
  `Pokemon_battle.Scripted_battle` with `Sv_actions.Trainer_battle.default_script`: move slots
  `[0; 2; 3; 1]`, the next one only after the game refuses the current (no PP, Disable), members 1
  to 5 sent in after a faint, Potions reactively. Walks' wild battles (#840) fight with the selected
  move. Nothing knows a type.
- SV draws the answer on screen. With the move menu open, each damaging move's card shows a symbol
  and a word under its name: double circle "Super effective", circle "Effective", triangle "Not
  very effective", cross "No effect"; status moves show none (02.05 run frames, Fuecoco's Ember
  "Super effective" and Tackle "Effective" against Kricketune). As in Sword/Shield, the label is
  expected only for a foe the player has met before (to confirm on a first meeting).
- The fork has no SV reader for these labels: `PokemonSV_NormalBattleMenus` finds the move menu
  and its cursor only, and SV AutoStory mashes A on the top move. Its SV battlers
  (`PokemonSV_SinglesMoveTable`, `PokemonSV_BattleMoveTable`) take a user-written per-turn move
  table. Precedent elsewhere: PLZA's `PokemonLZA_MoveEffectivenessSymbol.cpp`, ported as
  `Plza_readers.Move_symbols` (the same four symbols, matched to Packages templates) and used by
  `PokemonLZA_TrainerBattle.cpp` (`Plza_story.Battle`: press the most effective move, the first of
  equals); SwSh's `PokemonSwSh_TypeMatchup.cpp` (an 18x18 multiplier table, used by Max Lair's
  `PkmnLib` battle AI with species and moves read by OCR).
- `Sv_readers.Battle_move_menu` reads which of the four slots is selected, from 1080p probes. No
  1080p move-menu frame is kept: run records hold 640x360 JPEGs.

## (a) In-battle move choice

**Read the labels, do not compute them.** The game already folds in both types, abilities known to
it and Tera type; a type table plus a known foe would need the foe's species read (or written in the
plan), its typing, our moves' types and Tera. A table is the fallback only for a first meeting,
and there the plan's hint below covers story fights, whose foes are fixed.

1. **Reader** `Sv_readers.Move_effectiveness`: the symbol beside each card's label, one box per
   slot, matched like `Move_symbols` (white symbol pixels, a template per symbol). The symbol, not
   the word, so it reads in every language. Returns `symbol option list` (four).
2. **Choice, pure**: `Pokemon_battle.Move_choice` (a new shared module):
   `choose : prefer:int list -> refused:int list -> symbol option list -> int option`. Best
   symbol first; among equals, the plan's order; `No_effect` never while another damaging move is
   unrefused, `Not_very_effective` only when nothing better is left; with no labels at all
   (first meeting, read failed), the plan's order, as today.
3. **Where it plugs in**: `Battle_script.fallback` gains `Best_of of { prefer : int list; ... }`
   beside `Attack`, and `Battle.game_steps` gains
   `read_move_labels : unit -> symbol option list` (FRLG and the fakes return `[]`, so `Best_of`
   is `Attack` there). The loop opens FIGHT, reads, chooses, then `use_move`. This is the same
   injected-policy shape as `Wild_policy` in `Wild-Battle-Interrupts.md`: the walk policy's
   `move_slots` become a `prefer` and a wild fight gets the same choice for free.

Opening FIGHT to read and backing out costs a press pair a turn; SV's `use_move` already opens
the move menu, so the read goes inside it (read, then move the cursor), not before it.

## (b) A "prepare" step before big fights

Gyms, Titans, Team Star bases and rival fights are known in advance, so the plan can say what to
change before them. A new SV event kind, `prepare_party`, run in the overworld before the fight's
checkpoint:

- **Lead**: `"lead": <party slot>` moves that member to the top of the X menu's party list. No
  fork code reorders the party in AutoStory; the X menu path is the one `Overworld_menu` already
  walks. Not readable yet: species or types, so the plan names the slot and the expected species
  for the log.
- **Moves**: the fork reorders moves once, `swap_starter_moves` (`PokemonSV_AutoStoryTools.cpp`,
  Segment 01: summary screen, Y, swap moves 1 and 3, then checks the top move by OCR with
  `PokemonSV_PokemonMovesReader`), ported blind as `Overworld_menu.swap_moves`; and checks the
  lead's four moves before Segment 10 (`confirm_lead_pokemon_moves`). In battle the plan's
  `moves` (stage 1) does the same job with no menu trip, so a prepare step reorders moves only if
  a battle we do not script (a wild fight's selected move) needs it. Relearning moves (Move
  Reminder) and TMs need menu work and an item budget; they come when a fight is lost for want of
  a move.
- **Heal**: the fight's checkpoint already starts from a save after a Pokémon Center where needed;
  `prepare_party` does not heal.

What we hard-code per fight first: the lead slot and the move order, in the fight's plan, chosen
by a person from the party the save has. What is read later: the labels (a), then the summary
screen's moves (a port of `PokemonMovesReader`, OCR of the four move names) so a check can say
"the lead's moves are not the ones the plan's `moves` was written for".

## (c) Stages

1. **Plan hint `moves`** ([#895](https://github.com/dayfine/GamePilot/issues/895), [#899](https://github.com/dayfine/GamePilot/pull/899)) on `trainer_battle` and `titan_battle`: the move slots in order, default
   `[0, 2, 3, 1]`; slots left out are not used. Fixes "fire against water" for every story fight
   today, by hand, with no console reads. Plan format change; tests on the decoder and the script.
2. **Effectiveness reader** ([#896](https://github.com/dayfine/GamePilot/issues/896)): record 1080p move-menu frames in a trainer battle (all four symbols
   and a first meeting with none), cut templates, fixture and colour-shift tests as other SV
   readers.
3. **`Move_choice` and `Best_of`** ([#897](https://github.com/dayfine/GamePilot/issues/897)) in `src/pokemon/battle`, with `Battle_steps` reading labels;
   trainer, Titan and wild battles use it, `moves` becoming the tie-break order. Three console
   passes on a fight where the top move is resisted.
4. **`prepare_party` with `lead`** ([#898](https://github.com/dayfine/GamePilot/issues/898)) before the gyms and Titans, plan by plan.
5. Later: summary-screen moves reader, Move Reminder/TMs, Tera choice from the labels.

## Open questions

- Should `moves` omit a slot entirely (never Ember against Water), or only demote it so a long
  fight that runs every listed move dry still has something? Stage 1 omits: the plan says.
- Is a lead swap before every gym worth a console minute each, or only where the starter is weak?
- Labels on a first meeting: do we accept the plan order there, or also carry a type table for
  story foes (fixed species), as SwSh's `TypeMatchup` does?

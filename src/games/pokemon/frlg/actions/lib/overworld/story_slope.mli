(** AutoStory's Route 17 Cycling Road slope, item counting, flee-battle
    (Snorlax), and overworld full-HP healing actions. Ported from the fork's
    Programs/AutoStory/PokemonFRLG_AutoStorySlope*, SlopeRun*, and
    HealingSteps*.

    Two deliberate differences from the C++: a slope step taps for 100 ms (where
    the C++ taps for 40 ms, which sometimes only turned the player), and
    non-search rolls watch for interrupting Biker battles and resume rolling
    after the battle ends. *)

val actions :
  Checkpoint_state.t -> (string * Pokemon_engine.Game.game_action) list
(** Registers ["slope"], ["count_items"], ["flee_battle"], ["heal_to_full"], and
    ["check_full_hp"], with per-call item-count state. *)

val party_moves_kept : string list
(** Action names in this module that leave the party's moves unchanged. *)

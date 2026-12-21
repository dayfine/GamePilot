(** GamePilot's own: the lead's moves ranked against the foe out
    ({!Trainer_attackers.plan_for_foes}), its name read from the battle screen
    ({!Checkpoint_battles.read_active_foe}) only when a foe comes out: the foe's
    HP box gone from the battle screen (the player's box still up) and back.
    That covers the next foe after a faint (no prompt shows when the player has
    one Pokémon able to fight), a trainer's switch and Roar. *)

type watch
(** Whether a foe has come out since the last look. *)

val watch : unit -> watch
(** A watch that counts the first foe as come out. *)

val see : watch -> Frlg_battle.Battle_look.facts -> unit
(** One frame's facts: the foe's box gone while the player's shows. A bag or
    party list hides both boxes and is not counted. *)

val came_out : watch -> unit -> bool
(** Whether a foe came out since the last call. *)

val tracked :
  read:(unit -> string option) ->
  came_out:(unit -> bool) ->
  rank:(string -> 'a option) ->
  unit ->
  'a option
(** A chooser called each turn: when [came_out] holds, or nothing is ranked yet,
    [read] names the foe and [rank] ranks against it; else the last ranking is
    kept with no read. *)

type t = {
  choose_slots : unit -> int list option;
      (** the lead's move slots, best first *)
  on_frame : Effects.measurements -> unit;  (** each battle frame, seen *)
}
(** A move chooser and the frame watch that tells it a foe came out. *)

val none : t
(** No ranking: the lead's moves in slot order. *)

val slots_for_foe :
  log:(string -> unit) -> string list -> Room_policy.member -> t
(** {!tracked}: the foe read among [candidates] (species slugs) when it comes
    out; the lead's move slots ranked against it. *)

val walk_chooser :
  log:(string -> unit) ->
  options:Run_options.t ->
  Room_policy.member list option ->
  t
(** For a trainer met on a walk, whose foes are not known before the battle:
    {!slots_for_foe} among every Kanto species, when the party read has the lead
    in slot 1 and no [battler] option; else {!none}. *)

val battle_on :
  Checkpoint_state.t ->
  t ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
  Pokemon_battle.Scripted_battle.outcome
(** {!Checkpoint_battles.battle_on} with the chooser's moves and frame watch. *)

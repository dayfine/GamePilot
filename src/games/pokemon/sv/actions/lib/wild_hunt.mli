(** Overworld wild Pokémon hunt and species-targeted catching for SV.

    Patrols a spawn area pulsing [ZL] lock-on ({!Sv_readers.Lock_plate}),
    skipping already-caught species when [skip_caught] is set, throwing [ZR] to
    start wild battles, checking the opponent's 2D species sprite on the battle
    Check Status ([Y]) card ({!Wild_battle.check_species}), catching target
    species with {!Wild_battle.catch_with_poke_ball}, and fleeing non-targets
    with {!Wild_battle.flee_wild}. *)

(** What [ZL] lock-on observed in the overworld. *)
type lock_state =
  | No_lock  (** No wild Pokémon locked on. *)
  | Locked_uncaught  (** Locked onto a wild Pokémon without a caught icon. *)
  | Locked_caught  (** Locked onto an already-caught species. *)
  | In_battle  (** Wild battle menu is already open. *)

(** Outcome of throwing [ZR] at a locked-on wild Pokémon. *)
type engage_outcome =
  | Battle_started  (** Wild battle menu opened after throwing [ZR]. *)
  | Missed  (** No battle started after throwing [ZR]. *)

type game_steps = {
  check_lock : unit -> lock_state;
      (** Hold [ZL] briefly and read {!Sv_readers.Lock_plate} (and caught icon
          on the next frame) or {!Sv_readers.Battle_menu}. *)
  engage_locked : unit -> engage_outcome;
      (** Hold [ZL] and tap [ZR] to start a wild battle, awaiting the battle
          menu. *)
  patrol_step : int -> bool;
      (** Advance one patrol step (indexed by step number) while watching for a
          wild battle; returns [true] if the battle menu opened. *)
  turn_past_caught : unit -> unit;
      (** Rotate camera past a locked-on already-caught Pokémon. *)
  battle : Wild_battle.game_steps;
      (** Battle species check, catching, and fleeing steps. *)
  log : string -> unit;  (** Record a progress line. *)
}
(** What {!Wild_hunt} reads and does in the game. *)

val live_game_steps :
  picture:Wire.box ->
  targets:Sv_readers.Battle_status_card.target list ->
  log:(string -> unit) ->
  game_steps
(** Real Switch steps backed by {!Effects} and {!Sv_readers}. *)

val hunt :
  ?skip_caught:bool ->
  ?min_score:float ->
  ?max_balls:int ->
  ?max_encounters:int ->
  ?max_patrol_steps:int ->
  game_steps ->
  Sv_readers.Battle_status_card.target list ->
  (string list, string) result
(** Hunt until every target in [targets] has been caught once. Returns
    [Ok caught_names] in capture order, or [Error] if encounter, patrol, or ball
    limits are exceeded. *)

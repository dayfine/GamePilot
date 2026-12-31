(** The battles {!Checkpoint_game}'s handlers fight: a
    {!Pokemon_battle.Scripted_battle} on the live battle steps (forget lists
    read on the summary, switch offers read), a paced walk into a wild battle
    ({!Paced_battle}), and the reckoned party's members and their moves. *)

val battle_on :
  ?on_frame:(Effects.measurements -> unit) ->
  Checkpoint_state.t ->
  (Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps) ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
  Pokemon_battle.Scripted_battle.outcome
(** A script played on the live battle steps, wrapped; [on_frame] sees each
    battle frame. *)

val battle :
  Checkpoint_state.t ->
  Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t ->
  Pokemon_battle.Scripted_battle.outcome
(** {!battle_on} unwrapped. *)

val find_battle :
  Checkpoint_state.t ->
  pace:Grid_geometry.Direction.t ->
  patch:Grid_geometry.Tile_pos.t ->
  unit ->
  unit
(** Paces on the patch from the reckoned pose until a wild battle starts
    ({!Paced_battle.find}), the pose kept in step. *)

val known_moves : Checkpoint_state.t -> slot:int -> string list
(** The moves of the member in [slot], read on its summary. *)

val species_at : Checkpoint_state.t -> int -> string option
(** The species in a party slot (1-based), as reckoned. *)

val use_bag_item :
  log:(string -> unit) ->
  needs_party:bool ->
  string list ->
  (string option, Pokemon_engine.Failure.cause) result
(** Opens the battle Items pocket, uses the first available slug in [slugs] (on
    slot 0 when [needs_party] is true), and waits for the battle to return;
    [Error] if the bag failed to close. *)

val read_active_foe : log:(string -> unit) -> string list -> string option
(** Reads the active foe's name on the battle HUD against [foes] (lowercased).
*)

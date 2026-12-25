(** ["check_deposit_slot"], args ["to"], [{"box": 3, "pos": 1}] as
    [pc_deposit]'s ({!Deposit_target}): the box a later deposit names is found
    and its slot is empty, looked at before a step that cannot be undone
    (frlg.ace_setup writes the ? Mail, then deposits). It goes the deposit's own
    way to the box ({!Party_to_box.open_at_box}) and moves nothing. New, not in
    the fork. *)

type game_steps = {
  move : Move_pokemon.game_steps;
  read_grid : unit -> bool list option;
      (** With the hand on the title, which of the box's 30 slots hold a
          Pokémon, row-major ({!Frlg_readers.Pc_box_occupancy.occupied}). *)
}
(** What {!run} reads and presses in the game. *)

val run :
  log:(string -> unit) ->
  game_steps ->
  Living_dex_plan.slot ->
  (unit, Pokemon_engine.Failure.cause) result
(** From the overworld facing the PC back to it. Fails, the PC closed, as
    [box_one_unread] or [deposit_slot_occupied] (both repeat: the player has to
    change the boxes), or [deposit_slot_unread]. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** ["check_deposit_slot"]. *)

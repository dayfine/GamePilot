(** The live game actions of 03.03's loss to the Onix: [walk_at_onix]
    ({!Walk_at_onix} on fresh frames, with {!Swsh_readers.Onix_finder}'s probe)
    and [choose_move] ({!Move_choice}). *)

val run_walk_at_onix :
  picture:Wire.box ->
  log:(string -> unit) ->
  'event ->
  Json_field.obj ->
  (unit, Engine_run.Failure.cause) result
(** The [walk_at_onix] game action. *)

val choose_move :
  Mash_control.game_steps ->
  'event ->
  Json_field.obj ->
  (unit, Engine_run.Failure.cause) result
(** The [choose_move] game action: its [up], then {!Move_choice.run}. *)

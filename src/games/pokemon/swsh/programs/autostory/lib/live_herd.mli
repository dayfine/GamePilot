(** The live [herd_wooloo] event: {!Swsh_actions.Wooloo_herd} on fresh frames,
    with {!Swsh_readers.Wooloo_flock}'s probe for the wool and the walk's screen
    reads ({!Live_walk_screen}) for whether the frame is still the field. A
    sweep's walk to a wall is a plan's [end: wall] walk through
    {!Swsh_actions.Screen_walk}. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  Menu_control.game_steps ->
  Swsh_rules.herd ->
  (unit, Engine_run.Failure.cause) result
(** Herd one pen; the menu steps check control. *)

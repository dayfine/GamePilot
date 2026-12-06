(** The live [herd_wooloo] event: {!Swsh_actions.Wooloo_herd} on fresh frames,
    with {!Swsh_readers.Wooloo_flock}'s, {!Swsh_readers.Wooloo_mat}'s and
    {!Swsh_readers.Hay_bales}' probes for the wool, the mats and the bales, the
    walk's screen reads ({!Live_walk_screen}) for whether the frame is still the
    field, and the walk's motion-flow monitor ({!Swsh_actions.Walk_monitor}) for
    how long each hold moved the player. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  clear_screen:(unit -> (unit, Engine_run.Failure.cause) result) ->
  Swsh_rules.herd ->
  (unit, Engine_run.Failure.cause) result
(** Herd one pen; [clear_screen] clears a dialog, cutscene or battle. *)

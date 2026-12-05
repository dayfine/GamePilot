val run :
  picture:Wire.box ->
  menu_steps:Menu_control.game_steps ->
  (unit, Engine_run.Failure.cause) result
(** Runs the Max Lair explanation against the live game screen. *)

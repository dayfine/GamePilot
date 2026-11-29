(** The lines {!Static_rng_workflow} logs once an attempt's confirm press is
    done: the plan it fired, and the advance at the confirm under both trigger
    models ({!Bdsp_blink_rng.Static_trigger_model}), so a console run's catch
    tells which model holds. GamePilot's own code, not a fork port. *)

val triggered : Bdsp_blink_rng.Static_rng_trigger.outcome -> string
(** ["Triggered adv=... (start=... confirm=...s ...). Watching battle intro..."].
*)

val confirm_models :
  Static_rng_options.t ->
  Bdsp_blink_rng.Static_rng_trigger.plan ->
  string option
(** ["Confirm models (aimed <model>): adv_at_confirm reset=N (encounter E),
     continuous=L..H (encounter EL..EH); target adv=T"], with each model's
    final-A delay plus [advance_offset]; [None] for a direct trigger. *)

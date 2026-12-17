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

val anchor_locked :
  species:string -> Bdsp_blink_rng.Static_rng_trigger.anchor -> string
(** Formats the anchor-locked log line for either a [Quiet_0pk] or [Chamber_1pk]
    anchor. *)

val found :
  Static_rng_options.t ->
  int ->
  Bdsp_rng.Static_encounter.hit ->
  Bdsp_readers.Shiny_encounter_reader.reading ->
  string
(** Summary line when a shiny encounter is confirmed. *)

val calibration :
  Static_rng_options.t ->
  int ->
  int ->
  Bdsp_readers.Shiny_encounter_reader.reading ->
  string
(** Summary line when a non-shiny battle is parked for calibration. *)

val exhausted : Static_rng_options.t -> int -> string -> string
(** Summary line when attempts are exhausted without a shiny encounter. *)

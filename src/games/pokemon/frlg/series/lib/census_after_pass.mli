(** The console's kept box census ({!Census_cache}) after a checkpoint passed:
    when every box and party change the plan made is known
    ({!Frlg_checkpoints.Box_deposits}), they are applied in plan order to the
    kept census ({!apply}), what the save has ({!Dex_have}) and its living dex
    ({!Living_dex_file}), and the census stays fresh; otherwise the census is
    marked out of date and the plan's changes recorded in the living dex
    ({!Living_dex_deposits}). GamePilot's own. *)

val apply :
  Frlg_text.Species_names.t ->
  Frlg_checkpoints.Box_deposits.change list ->
  Frlg_actions.Box_census_steps.entry list * Living_dex_borrowed.t ->
  ( Frlg_actions.Box_census_steps.entry list * Living_dex_borrowed.t,
    string )
  result
(** The census and the borrowed shinies ({!Living_dex_borrowed}) after each
    change, in order: a shiny out of its box slot is borrowed where it is (party
    or Day Care). [Error] when the census does not show the member moved, or a
    deposit has no slot. *)

val mark_stale : ?cache_dir:string -> Census_cache.save -> unit
(** Marks the kept census out of date and the living dex stale; logs a failure.
*)

val update :
  ?cache_dir:string ->
  Census_cache.save ->
  id:string ->
  partial:bool ->
  options:Run_options.t ->
  Pokemon_engine.Plan.t ->
  (string, string) result
(** Applies a pass of checkpoint [id] to the save's kept census and files: [Ok]
    what was kept, or [Error] why the boxes are not known. A [partial] run (part
    of its events) is never known. Writes nothing on [Error]. *)

val after_pass :
  ?cache_dir:string ->
  Census_cache.save ->
  id:string ->
  partial:bool ->
  options:Run_options.t ->
  Pokemon_engine.Plan.t ->
  unit
(** {!update}, else marks the census out of date and records the changes in the
    living dex ({!Living_dex_deposits.record}), or marks it stale when the
    plan's changes are not known; logs which. *)

val of_pass : Live_checkpoint.setup -> Live_checkpoint.checkpoint -> unit
(** {!after_pass} for a checkpoint that passed on the console (on mGBA the start
    state written after it says the census is out of date): nothing on mGBA. *)

val after_rounds :
  ?cache_dir:string ->
  Census_cache.save ->
  partial:bool ->
  options:Run_options.t ->
  Pokemon_engine.Plan.t ->
  unit
(** After the passed rounds of a repeating checkpoint, whose number the plan
    does not count: the kept census and living dex stay when the plan is known
    to move no one ({!Frlg_checkpoints.Box_deposits.of_plan}); else both are
    marked stale ({!mark_stale}). Logs which. *)

val of_rounds : Live_checkpoint.setup -> Live_checkpoint.checkpoint -> unit
(** {!after_rounds} for a repeating checkpoint that passed on the console;
    nothing on mGBA. *)

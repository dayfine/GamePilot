(** The console's kept box census ({!Census_cache}) after a checkpoint passed:
    when every box change the plan made is a deposit to a named slot
    ({!Frlg_checkpoints.Box_deposits}), those deposits are applied to the kept
    census, what the save has ({!Dex_have}) and its living dex
    ({!Living_dex_file}), and the census stays fresh; otherwise the census is
    marked out of date and the living dex file stale. GamePilot's own. *)

val apply_deposits :
  Frlg_text.Species_names.t ->
  Frlg_checkpoints.Box_deposits.deposit list ->
  Frlg_actions.Box_census_steps.entry list ->
  (Frlg_actions.Box_census_steps.entry list, string) result
(** The entries with each deposit in its slot, replacing what the slot held; an
    [Error] for a [living_dex_if_free] deposit whose slot was held, since the PC
    then chose the box. *)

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
(** {!update}, else marks the census out of date and the living dex stale; logs
    which. *)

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
    to change no box ({!Frlg_checkpoints.Box_deposits.of_plan} has no deposit);
    else both are marked stale ({!mark_stale}). Logs which. *)

val of_rounds : Live_checkpoint.setup -> Live_checkpoint.checkpoint -> unit
(** {!after_rounds} for a repeating checkpoint that passed on the console;
    nothing on mGBA. *)

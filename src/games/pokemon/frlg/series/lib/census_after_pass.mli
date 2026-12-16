(** The console's kept box census ({!Census_cache}) after a checkpoint passed:
    when every box change the plan made is a deposit to a named slot
    ({!Frlg_checkpoints.Box_deposits}), those deposits are applied to the kept
    census, what the save has ({!Dex_have}) and its living dex
    ({!Living_dex_file}), after its withdrawals ({!apply_withdrawals}) and
    before its party moves ({!apply_party_moves}), and the census stays fresh;
    otherwise the census is marked out of date and the plan's deposits recorded
    in the living dex ({!Living_dex_deposits}). GamePilot's own. *)

val apply_deposits :
  Frlg_text.Species_names.t ->
  Frlg_actions.Living_dex_evolutions.t ->
  Frlg_checkpoints.Box_deposits.deposit list ->
  Frlg_actions.Box_census_steps.entry list ->
  (Frlg_actions.Box_census_steps.entry list, string) result
(** The entries with each deposit in its slot, replacing what the slot held; a
    [living_dex_if_free] one in the first of its choices shown empty, as the
    console tries them; [Error] when all were held: the PC chose the box. *)

val apply_withdrawals :
  Frlg_checkpoints.Box_deposits.withdrawal list ->
  Frlg_actions.Box_census_steps.entry list * Living_dex_borrowed.t ->
  ( Frlg_actions.Box_census_steps.entry list * Living_dex_borrowed.t,
    string )
  result
(** The census and borrowed shinies after each withdrawal: its box slot (the one
    named, else the species' only one) emptied into the end of the party, a
    shiny borrowed there. An [Error] when that slot is not known to hold it. *)

val apply_party_moves :
  Frlg_checkpoints.Box_deposits.party_move list ->
  Frlg_actions.Box_census_steps.entry list * Living_dex_borrowed.t ->
  ( Frlg_actions.Box_census_steps.entry list * Living_dex_borrowed.t,
    string )
  result
(** The census's party rows and the borrowed shinies ({!Living_dex_borrowed})
    after the party moves: swaps trade rows, a shiny left at the Day Care is
    borrowed there, one taken back in the party. An [Error] when a member moved
    is not in the census's party, or a slot is past its end. *)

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
(** {!update}, else marks the census out of date and records the deposits in the
    living dex ({!Living_dex_deposits.record}), or marks it stale when the
    plan's box changes are not known; logs which. *)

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
    to change no box ({!Frlg_checkpoints.Box_deposits.none}); else both are
    marked stale ({!mark_stale}). Logs which. *)

val of_rounds : Live_checkpoint.setup -> Live_checkpoint.checkpoint -> unit
(** {!after_rounds} for a repeating checkpoint that passed on the console;
    nothing on mGBA. *)

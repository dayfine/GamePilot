(** Batch runner for [frlg.living_dex]
    (docs/design/frlg/FRLG-Shiny-Living-Dex.md, section 4): obtains a full box
    census (reusing a fresh kept v2 census when [census=reuse]), plans
    empty-target moves via {!Frlg_actions.Living_dex_plan}, and runs them in
    batches of [batch] (default 10) facing any Pokémon Center PC, saving in-game
    after each batch and updating the kept census. Writes [pending.json] beside
    the census before each batch and deletes it once the census is updated; a
    stale [pending.json] from an interrupted run triggers a fresh census. *)

val is_living_dex : Run_options.t -> bool
(** [true] when [options] declares [batch] ([frlg.living_dex]). *)

val batch_size : Run_options.t -> int
(** Configured batch size from [options] (default 10). *)

val plan :
  intake_box:int option ->
  Frlg_actions.Living_dex_plan.move list ->
  Yojson.Safe.t
(** Generated [01-organize] checkpoint plan for one batch of PC moves. *)

val run :
  ?cache_dir:string ->
  options:Run_options.t ->
  run_census:(plan_dir:string -> string list -> Run_record.t option) ->
  run_batch:(plan_dir:string -> string list -> int) ->
  (Census_cache.save, string) result ->
  (int, string) result
(** Runs the full living-dex organization loop until no moves remain. Returns
    [Ok 0] on success, [Ok code] if a batch fails, or [Error msg] on setup or
    planning error (e.g. [no_room]). *)

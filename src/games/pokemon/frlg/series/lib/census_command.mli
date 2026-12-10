(** The box census a dex chain's targets are counted from
    ({!Frlg_actions.Box_census}, {!Census_cache}): the generated checkpoint
    00-box-census, run before the chain as a series of its own and judged and
    recorded like any checkpoint. Its passing run's log is kept as census.json
    in that run's folder; it saves nothing. With [--options census=reuse] the
    save's kept census is used while nothing passed on that save since. *)

val id : string
(** ["00-box-census"]. *)

val write_temp_plan :
  prefix:string ->
  id:string ->
  Yojson.Safe.t ->
  (string * string, string) result
(** Writes a generated single-checkpoint plan into a temporary directory,
    returning [(dir, file)]. *)

val remove_temp_plan : say:(string -> unit) -> string * string -> unit
(** Removes a temporary plan file and directory created by {!write_temp_plan}.
*)

val save :
  states:string ->
  console_id:string option ->
  from_id:string ->
  Daemon_process.backend ->
  (Census_cache.save, string) result
(** The save a run's census is kept for: the console's id on a Switch (an
    [Error] without one: no shared key), the chain's first start state in
    [states] on mGBA. *)

val census_option : string
(** ["census"]: [run] (the default) or [reuse]. *)

val plan : Frlg_actions.Census_ledger.line list -> string list -> Yojson.Safe.t
(** 00-box-census's plan for this ledger, the summary read for these catch
    species too. *)

val census :
  ?cache_dir:string ->
  ?shiny_check_all:bool ->
  ?at_pc:bool ->
  options:Run_options.t ->
  run_series:(plan_dir:string -> string list -> Run_record.t option) ->
  Census_cache.save ->
  Frlg_actions.Census_ledger.line list ->
  string list ->
  (Frlg_actions.Box_census_steps.entry list, string) result
(** Runs a box census (or reuses a fresh kept census when [census=reuse]). With
    [shiny_check_all:true], checks every Pokémon's summary star. With
    [at_pc:true], runs [box_census] directly facing the current PC instead of
    flying to Celadon first. *)

val entries :
  ?cache_dir:string ->
  options:Run_options.t ->
  run_series:(plan_dir:string -> string list -> Run_record.t option) ->
  (Census_cache.save, string) result ->
  Frlg_actions.Census_ledger.line list ->
  string list ->
  (Frlg_actions.Box_census_steps.entry list, string) result
(** The save's Pokémon, from a census run with [run_series] or the kept one,
    each line's count printed. Fails when the census fails, when the save is an
    [Error], or on mGBA without the chain's start state. *)

val filter :
  ?cache_dir:string ->
  plan_dir:string ->
  options:Run_options.t ->
  run_series:(plan_dir:string -> string list -> Run_record.t option) ->
  (Census_cache.save, string) result ->
  string list ->
  ((string * Run_options.t) list, string) result
(** The checkpoints of [ids] the [target] option keeps ({!Dex_targets}) after
    {!entries}, each with its run's options: a copy for a later stage the census
    lacks gets [evolve] ({!Frlg_actions.Evolve_catch}). All of [ids] without
    [target], or for a program with no [census] option. *)

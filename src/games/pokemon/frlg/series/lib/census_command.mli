(** The box census a dex chain's targets are counted from
    ({!Frlg_actions.Box_census}, {!Census_cache}): before the chain, the
    generated checkpoint 00-box-census (Fly to Celadon City unless there, to its
    Center's PC, [box_census] with the ledger and the chain's catch species) run
    as a series of its own, judged and recorded like any checkpoint, its plan in
    a temporary folder of its own (removed after). The census logs each Pokémon
    ({!Frlg_actions.Census_ledger.entry_line}); its passing run's log is read
    back and kept in that run's folder as census.json. It saves nothing: the
    chain's first run goes back to the save. With [--options census=reuse] the
    save's kept census is used instead while nothing passed on that save since
    it was taken. Replaces dex_progress.json, which missed Pokémon caught by
    hand or before tracking (console B, 2026-11-30). *)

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

val counts :
  ?cache_dir:string ->
  options:Run_options.t ->
  run_series:(plan_dir:string -> string list -> Run_record.t option) ->
  (Census_cache.save, string) result ->
  Frlg_actions.Census_ledger.line list ->
  string list ->
  (Dex_targets.counts, string) result
(** The shiny Pokémon of the save by the species they count as
    ({!Frlg_actions.Census_ledger.shiny_counts}), from a census run with
    [run_series] (its passing run's record, [None] when it did not pass), or the
    kept one; each ledger line's have printed. [?cache_dir]: {!Census_cache}'s
    folder (tests). Fails when the census fails, when the save is an [Error] (a
    Switch with no console id), or on mGBA without the chain's start state. *)

val filter :
  ?cache_dir:string ->
  plan_dir:string ->
  options:Run_options.t ->
  run_series:(plan_dir:string -> string list -> Run_record.t option) ->
  (Census_cache.save, string) result ->
  string list ->
  (string list, string) result
(** The checkpoints of [ids] the [target] option keeps ({!Dex_targets}), each
    skipped one printed with why; for [everything], [missing-on-dex] and
    [version-exclusive-uncaught] counted by {!counts} first (the ledger's lines
    and the chain's catch species). All of them without [target], and for a
    program that declares no [census] option, whose [target] is its own (a
    species for [frlg.gift_rng] and [frlg.static_rng]). *)

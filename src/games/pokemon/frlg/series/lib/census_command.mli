(** The box census a dex chain's targets are counted from
    ({!Frlg_actions.Box_census}, {!Census_cache}): before the chain, the
    generated checkpoint 00-box-census (Fly to Celadon City unless there, to its
    Center's PC, [box_census] with the ledger and the chain's catch species) run
    as a series of its own, judged and recorded like any checkpoint, its plan in
    ["<runs>/00-box-census-plans"]. It saves nothing: the chain's first run goes
    back to the save. With [--options census=reuse] the save's kept census is
    used instead while nothing passed on that save since it was taken. Replaces
    dex_progress.json, which missed Pokémon caught by hand or before tracking
    (console B, 2026-11-30). *)

val id : string
(** ["00-box-census"]. *)

val census_option : string
(** ["census"]: [run] (the default) or [reuse]. *)

val plan : Frlg_actions.Census_ledger.line list -> string list -> Yojson.Safe.t
(** 00-box-census's plan for this ledger, the summary read for these catch
    species too. *)

val counts :
  ?cache_dir:string ->
  options:Run_options.t ->
  runs_dir:string ->
  run_series:(plan_dir:string -> string list -> int) ->
  Census_cache.save ->
  Frlg_actions.Census_ledger.line list ->
  string list ->
  (Dex_targets.counts, string) result
(** The shiny Pokémon of the save by the species they count as
    ({!Frlg_actions.Census_ledger.shiny_counts}), from a census run with
    [run_series] (exit code 0: passed), or the kept one; each ledger line's have
    printed. [?cache_dir]: {!Census_cache}'s folder (tests). Fails when the
    census fails, or on mGBA without the chain's start state. *)

val filter :
  ?cache_dir:string ->
  plan_dir:string ->
  options:Run_options.t ->
  runs_dir:string ->
  run_series:(plan_dir:string -> string list -> int) ->
  Census_cache.save ->
  string list ->
  (string list, string) result
(** The checkpoints of [ids] the [target] option keeps ({!Dex_targets}), each
    skipped one printed with why; for [everything], [missing-on-dex] and
    [version-exclusive-uncaught] counted by {!counts} first (the ledger's lines
    and the chain's catch species). All of them without [target]. *)

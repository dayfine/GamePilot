(** The log of what a miss's catch was generated from: its seed, advance and
    IVs, which breeding a shiny from it needs ({!Egg_parent_ivs}). GamePilot's
    own. *)

val describe :
  species:string -> Frlg_rng.Rng_miss_refine.origin list -> string list
(** The lines for these origins: the one, or a line saying whether the IVs are
    certain and one line for each candidate. None: that the IVs are not known.
    IVs are written as the egg program's [parent_ivs] option takes them. *)

val report :
  log:(string -> unit) ->
  label:string ->
  species:string ->
  Rng_miss_searcher.t ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Rng_miss_search.hit list ->
  unit
(** Logs {!describe} for the states a miss's search left, under [label]. *)

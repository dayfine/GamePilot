(** The log lines of a calibration battle: the advances around the one aimed at,
    each with the nature and the stats (no EVs) it would give, so the stats read
    off the caught Pokémon name the advance actually hit. Moved unchanged from
    {!Static_rng_workflow}, which keeps the hunt; not a port. *)

val log :
  log:(string -> unit) ->
  opts:Static_rng_options.t ->
  base_state:Bdsp_rng.Xorshift128.state ->
  Bdsp_rng.Static_encounter.hit ->
  unit
(** Writes the summary header, then one line per advance within ten of [hit]'s
    (its offset, nature and stats). *)

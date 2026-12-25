(** The summary's shiny star after an RNG catch, and the shiny's frame kept for
    good, for {!Rng_calibrated_steps}. GamePilot's own. *)

val keep_shiny_frame : log:(string -> unit) -> species:string -> string -> unit
(** [keep_shiny_frame ~log ~species moment] keeps the frame now for good as the
    run folder's [kept-shiny-<species>-<moment>-<n>.png]
    ({!Effects.keep_run_frame}) and logs its path. *)

val caught_species :
  log:(string -> unit) -> species:string -> string option -> string
(** The species a shiny catch is, from the species its summary showed (read):
    the read one, logged as [caught a shiny <read>, not the target <species>]
    when it is another; the target [species] when none read. *)

val check_summary :
  log:(string -> unit) ->
  species:string ->
  slot:int ->
  read_miss:bool ->
  [ `Shiny | `Not_shiny of Rng_miss_calibration.summary_miss option ]
(** From the overworld: opens [slot]'s Summary Page 1, checks the shiny star
    (keeping a shown star's frame, named for [species]), and optionally reads
    Page 1 & Page 2 stats on a miss. *)

val check_caught :
  named:(string -> string) ->
  log:(string -> unit) ->
  species:string ->
  slot:int ->
  read_miss:bool ->
  [ `Shiny of string | `Not_shiny of Rng_miss_calibration.summary_miss option ]
(** {!check_summary} for a wild catch, which may be another slot's species: with
    the star it reads the species on Page 1, which names the kept frame
    ({!caught_species}). [`Shiny] carries it as [named] gives it, the summary
    still open. *)

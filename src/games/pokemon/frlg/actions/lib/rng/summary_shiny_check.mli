(** The summary's shiny star after an RNG catch, and the shiny's frame kept for
    good, for {!Rng_calibrated_steps} (moved out of it unchanged). GamePilot's
    own: the fork's WildRng reads the star the same way. *)

val keep_shiny_frame : log:(string -> unit) -> species:string -> string -> unit
(** [keep_shiny_frame ~log ~species moment] keeps the frame now for good as the
    run folder's [kept-shiny-<species>-<moment>-<n>.png]
    ({!Effects.keep_run_frame}) and logs its path. *)

val check_summary :
  log:(string -> unit) ->
  species:string ->
  slot:int ->
  read_miss:bool ->
  [ `Shiny | `Not_shiny of Rng_miss_calibration.summary_miss option ]
(** From the overworld: opens [slot]'s Summary Page 1, checks the shiny star
    (keeping a shown star's frame), and optionally reads Page 1 & Page 2 stats
    on a miss. *)

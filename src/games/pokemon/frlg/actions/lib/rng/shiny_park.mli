(** The ["static_rng"] action's [park_on_shiny]: resets until the battle intro
    reads shiny, then leaves the battle at turn 1 for a person to play.

    Visual misses are caught for calibration as in {!Static_rng.run}; an intro
    the detector cannot read is reset without a sample. *)

val run :
  Wild_rng.game_steps -> attempts:int -> party:int -> (string, string) result
(** Calibrate visual misses and stop at turn 1 on a confirmed shiny encounter;
    an error when [attempts] run out, an encounter does not start or the steps
    have no visual shiny check. *)

(** The ["static_rng"] action's [park_on_shiny]: resets until the battle intro
    reads shiny, then leaves the battle at turn 1 for a person to play.

    Visual misses are handled as the plan's [catch_misses] says
    ({!Static_rng.plan}); an intro the detector cannot read is reset without a
    sample. *)

val run :
  Wild_rng.game_steps -> attempts:int -> party:int -> (string, string) result
(** Resets on visual misses and stops at turn 1 on a confirmed shiny encounter;
    an error when [attempts] run out, an encounter does not start or the steps
    have no visual shiny check. *)

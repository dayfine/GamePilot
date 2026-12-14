(** The ["egg_rng"] game action: a shiny Day Care egg on Four Island in the
    phases of [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]: 254
    steps (on our own wall-stopped route, {!Daycare_step_route}), the timed held
    step that rolls the PID's low half, and the man's egg at the pickup advance,
    hatched and checked on Summary.

    Where it differs: the fork's pond catch and egg-stat refinement (Rare
    Candies) that verify the held hit before saving are not ported, so the held
    phase saves unverified and a pickup miss only resets. No Rock Smash. *)

type game_steps = {
  prepare : unit -> bool;
      (** The plan's steps on {!Daycare_step_route}, a Max Repel used first if
          the plan says (the log names the leg its end showed on); [false] when
          the route went wrong. *)
  make_held : unit -> unit;
      (** Resets, times the held step (right, on the bike at the step route's
          end), and rides on to the wall ({!Daycare_step_route.after_roll}). *)
  collect_egg : unit -> unit;
      (** Resets, times the talk that takes the egg, ends the man's lines. *)
  egg_slot : unit -> int option;
      (** The first party slot (1-based) whose summary shows an egg
          ({!Party_species.egg}). *)
  hatch_on_lap : int -> bool;
      (** {!Egg_hatch_ride.ride} for at most that many steps. *)
  check_hatched : timed:bool -> int -> bool;
      (** Party slot (1-based) shows the shiny star; if not, its reading is
          logged ({!Egg_miss_report.log_hatched}); when [timed], again after
          Rare Candies to {!candy_level}, with the miss search on that one. *)
  log : string -> unit;
}
(** What {!run} reads and does in the game. *)

(** How {!run} ended. *)
type end_ =
  | Prepared  (** 254 steps since the drop-off; the plan saves next. *)
  | Prep_failed
      (** The step route went wrong (no door fade), or the Max Repel's end never
          showed. *)
  | Held_made  (** The held step was taken; the plan saves next. *)
  | Shiny  (** The hatched egg shows the shiny star. *)
  | Not_shiny  (** Every pickup attempt hatched a plain Pokémon. *)
  | No_hatch  (** An egg did not hatch in the time limit. *)
  | Party_full  (** No party slot for the egg. *)
  | Hatched  (** The hatch phase's egg hatched on the lap, not shiny. *)
  | No_egg
      (** No egg in the party: at the hatch phase's start, or right after a
          pickup's YES (the held step made none). *)

type outcome = { end_ : end_; attempts : int }
(** How the run ended, after how many attempts. *)

val candy_level : int
(** 30: the level a timed miss is candied to before its stats are searched. *)

val live_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  Egg_rng_plan.plan ->
  Egg_rng_plan.target ->
  game_steps
(** The live steps: {!Rng_reset.reset_and_submit} with the title presses and
    {!Egg_presses}, and {!Summary_shiny_check.check_summary} reading a plain
    hatch. *)

val run : game_steps -> Egg_rng_plan.plan -> party:int -> outcome
(** The prep: 254 steps. The held phase: one held step. The hatch phase and each
    of the pickup's attempts (a timed pickup first): the egg found in the party
    ({!No_egg} at once without one), the lap's hatch ride, the summary. [party]
    only refuses a full party. *)

val failure_code : end_ -> string option
(** [None] for {!Prepared}, {!Held_made}, {!Shiny} and {!Hatched}; a short code
    otherwise. *)

val message : outcome -> string
(** One line for the log. *)

(** The ["egg_rng"] game action: a shiny Day Care egg on Four Island in the
    phases of [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]: 254
    steps (on our own wall-stopped route, {!Daycare_step_route}), the held phase
    ({!Egg_held_phase}), and the man's egg at the pickup advance, hatched and
    checked on Summary. The held phase identifies its seed at the pond
    ({!Egg_seed_id}), and so does each pickup before its hatch. Not ported yet:
    the pickup's calibration history (a pickup miss only resets). No Rock Smash.
*)

type game_steps = {
  prepare : unit -> bool;
      (** The plan's steps on {!Daycare_step_route}, a Max Repel used first if
          the plan says (the log names the leg its end showed on); [false] when
          the route went wrong. *)
  held : party:int -> (Egg_held_phase.end_, string) result;
      (** {!Egg_held_phase.run} on the held side's target and calibrations, a
          [party] that many strong before the pond catch and the egg. *)
  collect_egg : unit -> unit;
      (** Resets, times the talk that takes the egg, ends the man's lines. *)
  pickup_seed : party:int -> (Egg_seed_id.outcome, string) result;
      (** From the man to the pond, the seed ID there
          ({!Egg_seed_id_steps.identify}), the catch after [party] and the egg.
      *)
  pickup_target_seed : int;  (** The pickup seed the seed ID must show. *)
  return_to_man : unit -> unit;  (** {!Egg_pond_walk.return_to_man}. *)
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
  | Held_made  (** The held phase committed and saved. *)
  | Held_logged
      (** As {!Held_made} with ["held_save"] no: the commit only logged. *)
  | Held_failed
      (** The held phase stopped: an error (logged) or out of resets. *)
  | Shiny  (** The hatched egg shows the shiny star (a held check's egg too). *)
  | Not_shiny  (** Every pickup attempt hatched a plain Pokémon. *)
  | No_hatch  (** An egg did not hatch in the time limit. *)
  | Party_full  (** No party slot for the egg. *)
  | Hatched  (** The hatch phase's egg hatched on the lap, not shiny. *)
  | No_egg
      (** No egg in the party: at the hatch phase's start, or right after a
          pickup's YES (the held step made none). *)
  | Pond_shiny  (** A pond Pokémon was shiny: left to a person. *)
  | Seed_id_failed
      (** A pickup's seed ID stopped (no battle, Sweet Scent failed), or five in
          a row matched nothing. *)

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
(** The phase the plan names: the prep's steps, the held phase, a pickup (the
    egg, its pond seed ID, back to the man, the hatch) or a hatch. [party],
    before the egg, refuses a pickup with no room for the egg and a catch. *)

val failure_code : end_ -> string option
(** [None] for {!Prepared}, {!Held_made}, {!Held_logged}, {!Shiny} and
    {!Hatched}; a short code otherwise. *)

val message : outcome -> string
(** One line for the log. *)

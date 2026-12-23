(** The ["egg_rng"] game action: a shiny Day Care egg on Four Island in the
    phases of [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]: 254
    steps (on our own wall-stopped route, {!Daycare_step_route}), the held phase
    ({!Egg_held_phase}), and the man's egg at the pickup advance, hatched and
    checked on Summary. The held phase identifies its seed at the pond
    ({!Egg_seed_id}), and so does each pickup before its hatch
    ({!Egg_pickup_phase}). No Rock Smash. *)

type game_steps = {
  prepare : unit -> bool;
      (** The plan's steps on {!Daycare_step_route}; [false] when the route went
          wrong. *)
  held : party:int -> (Egg_held_phase.end_, string) result;
      (** {!Egg_held_phase.run} on the held side's target and calibrations, a
          [party] that many strong before the pond catch and the egg. *)
  pickup : party:int -> (Egg_pickup_phase.end_ * int, string) result;
      (** {!Egg_pickup_phase.run} on the pickup side's target and calibrations,
          a [party] that many strong before the egg and the pond catch; its end
          and its attempts. *)
  egg_slot : unit -> int option;
      (** The first party slot (1-based) whose summary shows an egg
          ({!Party_species.egg}). *)
  hatch_on_lap : int -> bool;
      (** {!Egg_hatch_ride.ride} for at most that many steps. *)
  check_hatched : int -> bool;
      (** The hatch phase's egg: party slot (1-based) shows the shiny star; if
          not, its reading is logged ({!Egg_miss_report.log_hatched}). *)
  log : string -> unit;
}
(** What {!run} reads and does in the game. *)

(** How {!run} ended. *)
type end_ =
  | Prepared  (** 254 steps since the drop-off; the plan saves next. *)
  | Prep_failed
      (** The step route went wrong (no door fade, or SELECT did not mount the
          bike). *)
  | Held_made
      (** The held phase committed and saved; the held frame checked first only
          with ["held_check"] yes. *)
  | Held_logged
      (** As {!Held_made} with ["held_save"] no: the commit only logged. *)
  | Held_failed
      (** The held phase stopped: an error (logged) or out of resets. *)
  | Shiny  (** The hatched egg shows the shiny star (a held check's egg too). *)
  | Not_shiny  (** Every pickup attempt hatched a plain Pokémon. *)
  | No_hatch  (** An egg did not hatch in the time limit. *)
  | Party_full  (** No party slot for the egg. *)
  | Hatched  (** The hatch phase's egg hatched on the lap, not shiny. *)
  | Ivs_logged
      (** The held phase's egg hatched and its IVs were read
          ({!Egg_rng_plan.plan.iv_candies}); nothing saved. *)
  | No_egg
      (** No egg in the party: at the hatch phase's start, or right after a
          pickup's YES (the held step made none). *)
  | Pond_shiny  (** A pond Pokémon was shiny: left to a person. *)
  | Target_not_shiny
      (** The pickup's newest hit is the target frame, yet the egg is not shiny:
          the fork's non-shiny target hit, here a wrong target. *)
  | Pickup_failed
      (** The pickup phase stopped: the waits, a seed ID, or the egg's Summary
          failed, or five searches in a row matched nothing. *)
  | Held_missed of Frlg_rng.Rng_calibration_history.state
      (** The pickup's eggs show 02's unverified save holds this held frame, not
          the target's; the commit and 02's histories are corrected
          ({!Egg_held_handoff.correct}). *)

type outcome = { end_ : end_; attempts : int }
(** How the run ended, after how many attempts. *)

val live_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?history:Egg_history_persistence.t ->
  Egg_rng_plan.plan ->
  Egg_rng_plan.target ->
  game_steps
(** The live steps: the held and pickup phases' own ({!Egg_held_phase_steps},
    {!Egg_pickup_phase_steps}), on [history]'s saved calibration histories when
    given ({!Egg_history_persistence}), and {!Summary_shiny_check.check_summary}
    reading the hatch phase's egg. *)

val run : game_steps -> Egg_rng_plan.plan -> party:int -> outcome
(** The phase the plan names: the prep's steps, the held phase, a pickup (the
    egg, its pond seed ID, back to the man, the hatch) or a hatch. [party],
    before the egg, refuses a pickup with no room for the egg and a catch. *)

val failure_code : end_ -> string option
(** [None] for {!Prepared}, {!Held_made}, {!Held_logged}, {!Shiny} and
    {!Hatched}; a short code otherwise. *)

val message : outcome -> string
(** One line for the log. *)

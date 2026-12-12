(** The ["egg_rng"] game action: a shiny Day Care egg on Four Island, made in
    two timed phases from two saves, as
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp] runs them: the
    held step that rolls the egg's PID low half, then the man's egg at the
    pickup advance, hatched and checked on Summary.

    Where it differs: the fork identifies each attempt's seed by catching a pond
    Pokémon and refines held and pickup hits from the egg's stats with Rare
    Candies before it commits to (saves) the held frame. GamePilot has none of
    that yet: the held phase steps once and the plan saves, unverified, and a
    pickup miss only resets. No Rock Smash. *)

type game_steps = {
  prepare : unit -> bool;
      (** A Max Repel used, then {!Egg_presses.daycare_steps}. *)
  make_held : unit -> unit;
      (** Resets, times the held step, and walks out of the house. *)
  collect_egg : unit -> unit;
      (** Resets, times the talk that takes the egg, ends the man's lines. *)
  hatch : unit -> bool;  (** Rides until the egg hatches; [false] if not. *)
  shiny_at : int -> bool;  (** Party slot (1-based) shows the shiny star. *)
  log : string -> unit;
}
(** What {!run} reads and does in the game. *)

(** How {!run} ended. *)
type end_ =
  | Prepared  (** 254 steps since the drop-off; the plan saves next. *)
  | Prep_failed  (** The Max Repel's end never showed. *)
  | Held_made  (** The held step was taken; the plan saves next. *)
  | Shiny  (** The hatched egg shows the shiny star. *)
  | Not_shiny  (** Every pickup attempt hatched a plain Pokémon. *)
  | No_hatch  (** An egg did not hatch in the time limit. *)
  | Party_full  (** No party slot for the egg. *)

type outcome = { end_ : end_; attempts : int }
(** How the run ended, after how many attempts. *)

val live_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  Egg_rng_plan.plan ->
  Egg_rng_plan.target ->
  game_steps
(** The live steps: {!Rng_reset.reset_and_submit} with the title presses and
    {!Egg_presses}, and {!Wild_rng_steps.shiny_at}. *)

val run : game_steps -> Egg_rng_plan.plan -> party:int -> outcome
(** The prep: 254 steps. The held phase: one held step. The pickup phase: up to
    the plan's attempts of a timed pickup and a hatch, until the egg in slot
    [party + 1] is shiny. *)

val failure_code : end_ -> string option
(** [None] for {!Prepared}, {!Held_made} and {!Shiny}; a short code otherwise.
*)

val message : outcome -> string
(** One line for the log. *)

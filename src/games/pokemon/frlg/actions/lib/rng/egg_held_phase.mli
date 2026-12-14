(** The egg RNG's held phase, ported from [EggRng::reset_and_check_seed] (its
    held branch) and the commit of [EggRng::held_frame_check] in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]: a timed reset
    at the prep's end, Down out of the Day Care (the 255th step rolls the egg),
    the man checked for an egg, the seed identified, and a save only on the
    fork's commit rule. Not ported yet: the pond catch that identifies the seed
    (a stub that fails), and the pickup, hatch and egg search after it that set
    [previously_hit_held_frame]. *)

type game_steps = {
  reset_and_leave : unit -> bool;
      (** Timed reset, then Down until black ({!Egg_presses.leave_pokecenter});
          [false] when it never went black. *)
  egg_waiting : unit -> bool;
      (** {!Frlg_readers.Daycare_man.egg_waiting} within 5 s. *)
  identify_seed : unit -> (int, string) result;
      (** The seed the save booted on: the fork's [catch_wild_for_seed_id]. *)
  save : unit -> (unit, string) result;
  log : string -> unit;
}
(** What {!run} reads and does in the game. *)

type state = {
  resets : int;
  times_not_held : int;
      (** Resets in a row with no egg at the man: the fork's input to
          [select_calibrations_for_frame], not ported yet. *)
  previously_hit_held_frame : bool;
}
(** The fork's loop variables for the held phase. *)

val start : state
(** No resets, nothing hit. *)

(** What one reset found. *)
type seed_check =
  | Not_held  (** No egg at the man: "Egg not ready", reset. *)
  | Wrong_seed of int  (** Another seed, after a held hit: reset. *)
  | Seed of int  (** Go on to {!held_frame_check}. *)

val reset_and_check_seed :
  game_steps -> state -> target_seed:int -> (seed_check * state, string) result
(** One reset. An error when Down never went black or the seed ID failed. *)

val commits : state -> target_seed:int -> seed:int -> bool
(** The fork's rule: save only after a held hit, on the target seed. *)

val held_frame_check :
  game_steps -> state -> target_seed:int -> seed:int -> (bool, string) result
(** Saves when {!commits}; [true] when it saved (the fork's [locked_in]). *)

(** How {!run} ended. *)
type end_ =
  | Committed  (** Saved on the commit rule. *)
  | Out_of_resets  (** The fork's [MAX_RESETS]. *)

val run :
  game_steps ->
  target_seed:int ->
  max_resets:int ->
  (end_ * state, string) result
(** Resets until a commit or [max_resets]. An error when a reset fails, and when
    a seed is found without a commit: the check after it is not ported. *)

val live_game_steps :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  Frlg_rng.Rng_timings.t ->
  game_steps
(** The live steps for the held side's timings; the seed ID a stub that fails
    ("pond seed-ID not ported yet"). *)

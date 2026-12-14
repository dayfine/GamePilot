(** The egg RNG's held phase, ported from [EggRng::reset_and_check_seed] (its
    held branch) and the commit of [EggRng::held_frame_check] in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]: a timed reset
    at the prep's end, Down out of the Day Care (the 255th step rolls the egg),
    the man checked for an egg, the seed identified, and a save only on the
    fork's commit rule. The seed is identified at the pond ({!Egg_seed_id}). Not
    ported yet: the pickup, hatch and egg search after it that decide whether
    the held frame was hit. *)

type game_steps = {
  reset_and_leave : unit -> bool;
      (** Timed reset, then Down until black ({!Egg_presses.leave_pokecenter});
          [false] when it never went black. *)
  egg_waiting : unit -> bool;
      (** {!Frlg_readers.Daycare_man.egg_waiting} within 5 s. *)
  identify_seed : unit -> (Egg_seed_id.outcome, string) result;
      (** The seed the save booted on, from a pond catch ({!Egg_seed_id.run}).
      *)
  return_to_man : unit -> unit;
      (** B out of the catch's Summary, then off the pond to the Day Care man
          ({!Egg_pond_walk.return_to_man}). *)
  save : unit -> (unit, string) result;
  log : string -> unit;
}
(** What {!run} reads and does in the game. *)

type state = {
  resets : int;
  times_not_held : int;
      (** Resets in a row with no egg at the man: the fork's input to
          [select_calibrations_for_frame], not ported yet. *)
  failed_searches : int;  (** Seed IDs in a row whose search matched nothing. *)
  previously_hit_held_frame : bool;
}
(** The fork's loop variables for the held phase. *)

val start : state
(** No resets, nothing hit. *)

val max_failed_searches : int
(** 5: the fork stops after this many searches in a row match nothing. *)

(** What one reset found. *)
type seed_check =
  | Not_held  (** No egg at the man: "Egg not ready", reset. *)
  | Wrong_seed of int  (** Another seed, after a held hit: reset. *)
  | Seed of int  (** Go on to {!held_frame_check}. *)
  | Seed_unknown of string
      (** The catch failed or nothing matched: the fork resets. *)
  | Pond_shiny  (** A shiny at the pond: the fork's [shiny_found]. *)

val reset_and_check_seed :
  game_steps -> state -> target_seed:int -> (seed_check * state, string) result
(** One reset. An error when Down never went black or the seed ID failed. *)

val commits : state -> target_seed:int -> seed:int -> bool
(** The fork's rule: save only after a held hit, on the target seed. *)

val held_frame_check :
  game_steps -> state -> target_seed:int -> seed:int -> (bool, string) result
(** Back to the man, then saves when {!commits}; [true] when it saved (the
    fork's [locked_in]). *)

(** How {!run} ended. *)
type end_ =
  | Committed  (** Saved on the commit rule. *)
  | Out_of_resets  (** The fork's [MAX_RESETS]. *)
  | Shiny_at_pond  (** The pond's Pokémon was shiny; it is left to a person. *)

val run :
  game_steps ->
  target_seed:int ->
  max_resets:int ->
  (end_ * state, string) result
(** Resets until a commit or [max_resets]. An error when a reset fails, after
    {!max_failed_searches} searches in a row match nothing, and when a seed is
    found without a commit: the check after it is not ported. *)

val pond_rare_candies : int
(** 5: the Rare Candies one pond seed ID may use (the fork's [MAX_RARE_CANDIES]
    option, 0 by default there). *)

val live_game_steps :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  party:int ->
  Egg_rng_plan.plan ->
  Egg_rng_plan.target ->
  game_steps
(** The live steps for the held side: the clock read when the blind presses end,
    and the seed ID from the door ({!Egg_pond_walk.daycare_to_pond}), Sweet
    Scent by the last member, the catch into slot [party + 1]. *)

(** The egg RNG's held phase: [EggRng::reset_and_check_seed] (held branch) and
    [EggRng::held_frame_check]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) with the
    fork's calibration histories ({!Frlg_rng.Egg_calibration_histories}): each
    reset timed from them, the seed found at the pond, a commit on the fork's
    rule, then the egg taken, hatched and searched to learn whether the held
    frame was hit. Differs: no Rock Smash, the hatch on {!Egg_hatch_ride}'s lap,
    no parents' IVs, and {!Log_only} (details in the .ml). *)

module H := Frlg_rng.Rng_calibration_history
module EH := Frlg_rng.Egg_calibration_histories
module EM := Frlg_rng.Egg_miss_search
module MS := Frlg_rng.Rng_miss_search

(** What the hatched egg's Summary showed. *)
type hatched =
  | Hatched_shiny  (** The shiny star: the fork's [shiny_found]. *)
  | Hatched of MS.observation  (** Its Lv5 reading. *)
  | Hatch_unread of string  (** The Summary did not read. *)

type game_steps = {
  reset_and_leave : H.calibrations -> (bool, string) result;
      (** The waits for these calibrations, the timed reset, then Down until
          black ({!Egg_presses.leave_pokecenter}); [Ok false] when it never went
          black, an error when the waits cannot be made. *)
  egg_waiting : unit -> bool;
      (** {!Frlg_readers.Daycare_man.egg_waiting} within 5 s. *)
  identify_seed : unit -> (Egg_seed_id.outcome, string) result;
      (** The seed the save booted on, from a pond catch ({!Egg_seed_id.run}).
      *)
  return_to_man : unit -> unit;
      (** B out of the catch's Summary, then off the pond to the Day Care man
          ({!Egg_pond_walk.return_to_man}). *)
  save : unit -> (unit, string) result;
  take_egg : unit -> float;
      (** The fork's [egg_pickup], untimed: the man's lines and YES. Returns the
          ms since the blind presses ended (the fork's [elapsed]). *)
  hatch : on_steps:(int -> unit) -> bool;
      (** On the bike and round the lap until it hatches, the steps ridden to
          [on_steps] once a lap; [false] when it did not. *)
  read_egg : unit -> hatched;
  candies : Egg_calibration_refine.game_steps;
      (** Rare Candies on the hatched egg, and its Summary read again. *)
  egg_search :
    held:EM.window -> pickup:EM.window -> MS.observation -> EM.hit list;
      (** The fork's [get_egg_search_results]. *)
  indistinguishable : EM.hit list -> bool;
      (** {!Egg_calibration_refine.indistinguishable}. *)
  return_to_save : unit -> (unit, string) result;
      (** Back to the last save, to the overworld: the fork's next reset, as its
          pickup phase starts. *)
  show_counters : Wire.Watch.counter list -> unit;
      (** The watch page's counters ({!Egg_rng_counters}), at each step. *)
  log : string -> unit;
}
(** What {!run} reads and does in the game. *)

(** What a commit does. *)
type commit =
  | Save  (** The fork's: save the game. *)
  | Log_only
      (** Log that the rule holds and go on as if saved (the check after it
          still runs); a miss after it does not stop the phase. *)

type target = {
  seed : int;  (** The held seed: the fork's [TARGET_HELD_SEED]. *)
  advance : int;  (** [HELD_ADVANCES]. *)
  seed_values : int list;
      (** The table's seeds around [seed] ({!Egg_rng_plan.seed_window}). *)
  seed_position : int;  (** [seed]'s index in [seed_values]. *)
  model : Frlg_rng.Rng_timings.frame_model;
      (** For the pickup's advance estimate from the elapsed time. *)
  rare_candies : int;  (** Rare Candies one egg reading may use. *)
  commit : commit;
}
(** The held frame aimed at, and how the phase may use the game. *)

type state = {
  resets : int;
  times_not_held : int;
      (** Resets in a row with no egg at the man: bumps the advances
          ({!Frlg_rng.Egg_calibration_histories.select}). *)
  failed_searches : int;  (** Searches in a row that matched nothing. *)
  previously_hit_held_frame : bool;
  hist : EH.t;  (** The calibration histories and the next calibrations. *)
  last_seed : int option;
      (** The seed the last seed ID found: the watch page's (GamePilot's). *)
  max_resets : int;  (** The run's limit, for the watch page (0: none given). *)
}
(** The fork's loop variables for the held phase. *)

val start : ?max_resets:int -> H.calibrations -> state
(** No resets, nothing hit, no history: the plan's held calibrations. *)

val max_failed_searches : int
(** 5: the fork stops after this many searches in a row match nothing. *)

val held_check_advances_radius : int
(** 8092: the pickup advances searched each side of the estimate. *)

val held_max_history : int
(** 10: the held history's length. *)

val initial_advances_radius : int
(** 128: the held advances searched with no decided hit. *)

val hit_advances_radius : int
(** 4: the held advances searched after a held hit. *)

(** What one reset found. *)
type seed_check =
  | Not_held  (** No egg at the man: "Egg not ready", reset. *)
  | Wrong_seed of int  (** Another seed, after a held hit: reset. *)
  | Seed of int  (** Go on to {!held_frame_check}. *)
  | Seed_unknown of string
      (** The catch failed or nothing matched: the fork resets. *)
  | Pond_shiny  (** A shiny at the pond: the fork's [shiny_found]. *)

val update_wild : log:(string -> unit) -> EH.t -> H.state list -> EH.t
(** A seed ID's hits into the wild history, once, forced to finish (2 long,
    advance radius 2): [reset_and_check_seed]'s wild refine, for either side. *)

val reset_and_check_seed :
  game_steps -> target -> state -> (seed_check * state, string) result
(** One reset on calibrations chosen from the histories; a seed found feeds the
    wild history (2 long, advance radius 2). An error when Down never went black
    or the seed ID failed. *)

val commits : state -> target_seed:int -> seed:int -> bool
(** The fork's rule: save only after a held hit, on the target seed. *)

(** How {!held_frame_check} ended. *)
type check =
  | Locked_in  (** Committed, and the egg says the held frame was hit. *)
  | Not_locked  (** No commit, or no decision yet: reset. *)
  | Missed_after_log
      (** {!Log_only} committed and the egg missed: reset, as nothing was saved.
      *)
  | Shiny_egg  (** The hatched egg is shiny. *)

val held_frame_check :
  game_steps -> target -> state -> seed:int -> (check * state, string) result
(** Back to the man, the commit rule, the egg taken, hatched, read and searched
    on [seed], the held history refined, and whether the held frame was hit. An
    error when the egg did not hatch or read, or the frame was missed after a
    save (the fork: redo the prep). *)

(** How {!run} ended. *)
type end_ =
  | Committed
      (** Saved on the commit rule, the egg confirmed the hit, and the game back
          on that save: at the man, the egg waiting. *)
  | Commit_logged
      (** As {!Committed}, under {!Log_only}: nothing saved, the game back on
          the save it booted. *)
  | Out_of_resets  (** The fork's [MAX_RESETS]. *)
  | Shiny_at_pond  (** The pond's Pokémon was shiny; it is left to a person. *)
  | Shiny_hatched  (** A held check's egg hatched shiny. *)

val run :
  game_steps ->
  target ->
  H.calibrations ->
  max_resets:int ->
  (end_ * state, string) result
(** Resets from {!start} until a lock-in or [max_resets]; after a lock-in, back
    to the last save, so the test egg's hatch is never what a later save keeps.
    An error when a reset, check or the return fails, and after
    {!max_failed_searches} searches in a row match nothing. *)

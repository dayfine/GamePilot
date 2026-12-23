(** The egg RNG held phase's types, loop state and limits ({!Egg_held_phase}
    includes them): [EggRng]'s held-branch variables and constants
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]). *)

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
  reset : H.calibrations -> (unit, string) result;
      (** The waits for these calibrations and the timed reset, to the step that
          makes the egg; an error when the waits cannot be made. *)
  leave_house : unit -> bool;
      (** Down until black ({!Egg_presses.leave_pokecenter}); [false] when it
          never went black. *)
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
  candies : Rng_candy_refinement.game_steps;
      (** Rare Candies on the hatched egg ({!target.egg_slot}), and its Summary
          read again. *)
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
(** What {!Egg_held_phase.run} reads and does in the game. *)

(** What a commit does. *)
type commit =
  | Save
      (** Save the game and end there, the held frame not verified: the pickup's
          own eggs check it ({!Egg_held_evidence}). *)
  | Save_and_check
      (** The fork's: save, then hatch a test egg that names the frame. *)
  | Log_only
      (** Log that the rule holds and go on as if saved (the check after it
          still runs); a miss after it does not stop the phase. *)

type iv_read = {
  base : Frlg_rng.Base_stats.stats;  (** The egg species' base stats. *)
  max_candies : int;  (** Rare Candies the read may use. *)
}
(** GamePilot's own IV read ({!Egg_iv_read}): the species and how far the egg
    may level. *)

type target = {
  seed : int;  (** The held seed: the fork's [TARGET_HELD_SEED]. *)
  advance : int;  (** [HELD_ADVANCES]. *)
  seed_values : int list;  (** The seed table's seeds around [seed]. *)
  seed_position : int;  (** [seed]'s index in [seed_values]. *)
  model : Frlg_rng.Rng_timings.frame_model;
      (** For the pickup's advance estimate from the elapsed time. *)
  egg_slot : int;  (** The hatched egg's party slot, from 1. *)
  rare_candies : int;  (** Rare Candies one egg reading may use. *)
  commit : commit;
  iv_read : iv_read option;
      (** GamePilot's own: the first hatched egg's IVs pinned with Rare Candies
          ({!Egg_iv_read}) in place of the egg search, then the phase ends,
          nothing saved. *)
}
(** The held frame aimed at, and how the phase may use the game. *)

type state = {
  resets : int;
  times_not_held : int;
      (** Resets in a row with no egg at the man: bumps the advances
          ({!Frlg_rng.Egg_calibration_histories.select}). *)
  failed_searches : int;  (** Searches in a row that matched nothing. *)
  previously_hit_held_frame : bool;
  resumed_hit : bool;
      (** The hit is an earlier run's, and this run has read no egg
          ({!Egg_resumed_hit}). *)
  hist : EH.t;  (** The calibration histories and the next calibrations. *)
  last_seed : int option;
      (** The seed the last seed ID found: the watch page's (GamePilot's). *)
  last_advance : int option;
      (** The advance the egg search after it found ({!Egg_rng_counters}),
          [None] before it or when several fit: the watch page's. *)
  max_resets : int;  (** The run's limit, for the watch page (0: none given). *)
}
(** The fork's loop variables for the held phase. *)

val start : ?max_resets:int -> ?hist:EH.t -> H.calibrations -> state
(** No resets, nothing hit, no history: the plan's held calibrations; with
    [hist], the histories an earlier run saved
    ([Frlg_rng.Egg_calibration_store]) in place of none. *)

val max_failed_searches : int
(** 5: the fork stops after this many searches in a row match nothing. *)

val held_check_advances_radius : int
(** 8092: the pickup advances searched each side of the estimate. *)

val held_max_history : int
(** 10: the held history's length. *)

val initial_advances_radius : int
(** 128: the held advances searched with no decided hit, or on a resumed hit not
    yet checked. *)

val hit_advances_radius : int
(** 4: the held advances searched after a held hit. *)

(** What one reset found. *)
type seed_check =
  | Not_held  (** No egg at the man: "Egg not ready", reset. *)
  | Wrong_seed of int  (** Another seed, after a held hit: reset. *)
  | Seed of int  (** Go on to {!Egg_held_phase.held_frame_check}. *)
  | Seed_unknown of string
      (** The catch failed or nothing matched: the fork resets. *)
  | Pond_shiny  (** A shiny at the pond: the fork's [shiny_found]. *)

type saved_held = {
  frame : H.state;
      (** The target's, or the one held frame a test egg fits instead. *)
  verified : bool;
      (** A test egg fits [frame] alone; [false]: none was hatched, or it fits
          the target and others too, and the target is assumed. *)
}
(** The held frame a commit's save holds. *)

(** How {!Egg_held_phase.held_frame_check} ended. *)
type check =
  | Locked_in of saved_held
      (** Committed; the save holds this held frame, as far as known. *)
  | Not_locked  (** No commit, or no decision yet: reset. *)
  | Missed_after_log
      (** {!Log_only} committed and the egg missed: reset, as nothing was saved.
      *)
  | Shiny_egg  (** The hatched egg is shiny. *)
  | Ivs_read  (** The hatched egg's IVs were read ({!target.iv_read}). *)

(** How {!Egg_held_phase.run} ended. *)
type end_ =
  | Committed of saved_held
      (** Saved on the commit rule, and the game back on that save: at the man,
          the egg waiting. The held frame is the target's, assumed, unless a
          test egg was hatched and names it. *)
  | Commit_logged
      (** As {!Committed}, under {!Log_only}: nothing saved, the game back on
          the save it booted. *)
  | Out_of_resets  (** The fork's [MAX_RESETS]. *)
  | Shiny_at_pond  (** The pond's Pokémon was shiny; it is left to a person. *)
  | Shiny_hatched  (** A held check's egg hatched shiny. *)
  | Ivs_logged
      (** A held check's egg had its IVs read and logged; nothing saved, the
          hatched egg still in the party. *)

(** The egg RNG's pickup phase: [EggRng::reset_and_check_seed] (pickup branch)
    and [EggRng::pickup_frame_check]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) with the
    fork's calibration histories ({!Frlg_rng.Egg_calibration_histories}), until
    an egg is shiny or its hit should have been. Differs: no Rock Smash, the
    hatch on {!Egg_hatch_ride}'s lap, an aim that may lie between shiny advances
    (details in the .ml). *)

module H := Frlg_rng.Rng_calibration_history
module EH := Frlg_rng.Egg_calibration_histories
module EM := Frlg_rng.Egg_miss_search
module MS := Frlg_rng.Rng_miss_search

type game_steps = {
  reset_and_pickup : H.calibrations -> (unit, string) result;
      (** The waits for these calibrations, the timed reset and the talk that
          takes the egg, to its timed YES; an error when the waits cannot be
          made. *)
  end_man_lines : unit -> unit;  (** B through the man's last lines. *)
  identify_seed : unit -> (Egg_seed_id.outcome, string) result;
      (** From the man to the pond, the seed from a pond catch
          ({!Egg_seed_id_steps.identify}). *)
  return_to_man : unit -> unit;  (** {!Egg_pond_walk.return_to_man}. *)
  egg_slot : unit -> int option;
      (** The first party slot (1-based) whose summary shows an egg. *)
  hatch : on_steps:(int -> unit) -> bool;
      (** On the bike and round the lap until it hatches, the steps ridden to
          [on_steps] once a lap; [false] when it did not. *)
  read_egg : int -> Egg_held_phase.hatched;
      (** The hatched Pokémon's Summary in that slot. *)
  candies : Rng_candy_refinement.game_steps;
      (** Rare Candies on the hatched Pokémon in its slot, and its Summary read
          again. *)
  egg_search :
    held:EM.window -> pickup:EM.window -> MS.observation -> EM.hit list;
      (** The fork's [get_egg_search_results]. *)
  indistinguishable : EM.hit list -> bool;
      (** {!Egg_calibration_refine.indistinguishable}. *)
  show_counters : Wire.Watch.counter list -> unit;
      (** The watch page's counters ({!Egg_rng_counters}), at each step. *)
  log : string -> unit;
}
(** What {!run} reads and does in the game. *)

type target = {
  held_seed : int;  (** [TARGET_HELD_SEED]: the held frame the save holds. *)
  held_advance : int;  (** [HELD_ADVANCES]. *)
  seed : int;  (** [TARGET_PICKUP_SEED]. *)
  advance : int;  (** [PICKUP_ADVANCES]: the advance timed for. *)
  shiny_advances : int list;
      (** Where the egg is shiny: the aim alone, or advances near it
          ({!Frlg_rng.Egg_target.t}). *)
  seed_values : int list;
      (** The table's seeds around [seed] ({!Egg_rng_plan.seed_window}). *)
  seed_position : int;  (** [seed]'s index in [seed_values]. *)
  rare_candies : int;  (** Rare Candies one egg reading may use. *)
}
(** The pickup frame aimed at, on the saved held frame. *)

val held_frame : target -> H.state
(** The held frame the save is taken to hold. *)

type state = {
  attempts : int;  (** Resets so far. *)
  failed_searches : int;  (** Searches in a row that matched nothing. *)
  hist : EH.t;  (** The calibration histories and the next calibrations. *)
  evidence : Egg_held_evidence.t option;
      (** What this run's eggs say of a save 02 did not verify; [None]: a
          verified one, not judged. *)
  last_seed : int option;
      (** The seed the last seed ID found: the watch page's (GamePilot's). *)
  last_advance : int option;
      (** The advance the egg search after it found ({!Egg_rng_counters}),
          [None] before it or when several fit: the watch page's. *)
  max_attempts : int;  (** The run's limit, for the watch page (0: none). *)
}
(** The fork's loop variables for the pickup phase. *)

val start :
  ?max_attempts:int ->
  ?hist:EH.t ->
  ?evidence:Egg_held_evidence.t ->
  H.calibrations ->
  state
(** No attempt: the plan's pickup calibrations (the fork's at the handover), or
    [hist], the pickup side an earlier run saved. The held frame searched stays
    near the target's ({!held_search_radius}), never a saved held history. *)

val max_history : int
(** 5: the pickup history's length. *)

val initial_advances_radius : int
(** 128: the pickup advances searched with no decided hit. *)

val held_search_radius : int
(** 8: the held advances searched each side of the saved target when none on the
    target itself fits (GamePilot's; the fork's 0): the save may hold a held
    frame a few advances off. *)

val min_pickup_radius : int
(** 64: the fewest pickup advances searched each side (GamePilot's; the fork
    halves to 4): late pickups land tens of advances off their target. *)

(** What one attempt found. *)
type attempt =
  | Next  (** Reset and try again. *)
  | Target_hit
      (** The egg recorded a pickup hit on a shiny advance and is plain; on a
          save 02 did not verify, only when it fits nothing else. *)
  | Shiny  (** The hatched egg shows the shiny star. *)
  | Pond_shiny  (** A shiny at the pond: the fork's [shiny_found]. *)
  | No_egg  (** No egg in the party after the pond. *)
  | No_hatch  (** The egg did not hatch in the ride's limit. *)

val attempt : game_steps -> target -> state -> (attempt * state, string) result
(** One reset on calibrations chosen from the histories (the pickup's seed
    bump), the seed ID (its hits into the wild history), and on the target seed
    the hatch and the pickup check. An error when the waits, the seed ID or the
    egg's Summary fail. *)

(** How {!run} ended. *)
type end_ =
  | Hatched_shiny  (** The egg hatched shiny. *)
  | Hit_not_shiny
      (** A shiny pickup advance was hit and its egg plain, with no other held
          frame to explain it. *)
  | Out_of_attempts  (** The fork's [MAX_RESETS]. *)
  | Shiny_at_pond  (** A pond Pokémon was shiny: left to a person. *)
  | Egg_missing  (** No egg in the party: the save's held step made none. *)
  | Not_hatched  (** An egg did not hatch in the ride's limit. *)
  | Held_missed of H.state
      (** The save holds this held frame, not the target's, so the target pickup
          cannot be shiny ({!Egg_held_evidence.saved_elsewhere}); only on a save
          02 did not verify. *)

val run :
  ?hist:EH.t ->
  ?save:(EH.t -> unit) ->
  ?held_unverified:bool ->
  game_steps ->
  target ->
  H.calibrations ->
  max_attempts:int ->
  (end_ * state, string) result
(** Attempts from [hist], each one's histories to [save], until an {!end_}. On a
    [held_unverified] save (default no) the eggs weigh the held frame, and one
    that does not fit it is no hit. An error when an attempt fails, or
    {!Egg_held_phase.max_failed_searches} searches in a row match nothing. *)

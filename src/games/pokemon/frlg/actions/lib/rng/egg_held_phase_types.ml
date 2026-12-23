(* The held phase's types, loop state and limits: Egg_held_phase includes
   them. Port of EggRng's held-branch variables and constants
   (PokemonFRLG_EggRng.cpp). *)

module Id = Egg_seed_id
module H = Frlg_rng.Rng_calibration_history
module EH = Frlg_rng.Egg_calibration_histories
module EM = Frlg_rng.Egg_miss_search
module MS = Frlg_rng.Rng_miss_search

type hatched =
  | Hatched_shiny
  | Hatched of MS.observation
  | Hatch_unread of string

type game_steps = {
  reset : H.calibrations -> (unit, string) result;
  leave_house : unit -> bool;
  egg_waiting : unit -> bool;
  identify_seed : unit -> (Id.outcome, string) result;
  return_to_man : unit -> unit;
  save : unit -> (unit, string) result;
  take_egg : unit -> float;
  hatch : on_steps:(int -> unit) -> bool;
  read_egg : unit -> hatched;
  candies : Rng_candy_refinement.game_steps;
  egg_search :
    held:EM.window -> pickup:EM.window -> MS.observation -> EM.hit list;
  indistinguishable : EM.hit list -> bool;
  return_to_save : unit -> (unit, string) result;
  show_counters : Wire.Watch.counter list -> unit;
  log : string -> unit;
}

type commit = Save | Save_and_check | Log_only
type iv_read = { base : Frlg_rng.Base_stats.stats; max_candies : int }

type target = {
  seed : int;
  advance : int;
  seed_values : int list;
  seed_position : int;
  model : Frlg_rng.Rng_timings.frame_model;
  egg_slot : int;
  rare_candies : int;
  commit : commit;
  iv_read : iv_read option;
}

type state = {
  resets : int;
  times_not_held : int;
  failed_searches : int;
  previously_hit_held_frame : bool;
  resumed_hit : bool;
  hist : EH.t;
  last_seed : int option;
  last_advance : int option;
  max_resets : int;
}

let start ?(max_resets = 0) ?hist c =
  {
    max_resets;
    last_seed = None;
    last_advance = None;
    resets = 0;
    times_not_held = 0;
    failed_searches = 0;
    previously_hit_held_frame = false;
    resumed_hit = false;
    hist = Option.value hist ~default:(EH.make c);
  }

let max_failed_searches = 5
let held_check_advances_radius = 8092
let held_max_history = 10
let initial_advances_radius = 128
let hit_advances_radius = 4

type seed_check =
  | Not_held
  | Wrong_seed of int
  | Seed of int
  | Seed_unknown of string
  | Pond_shiny

type saved_held = { frame : H.state; verified : bool }

type check =
  | Locked_in of saved_held
  | Not_locked
  | Missed_after_log
  | Shiny_egg
  | Ivs_read

type end_ =
  | Committed of saved_held
  | Commit_logged
  | Out_of_resets
  | Shiny_at_pond
  | Shiny_hatched
  | Ivs_logged

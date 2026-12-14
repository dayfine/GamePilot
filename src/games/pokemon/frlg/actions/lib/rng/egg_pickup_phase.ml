(* Port of EggRng::reset_and_check_seed (its pickup branch) and
   EggRng::pickup_frame_check, PokemonFRLG_EggRng.cpp. *)

(* Differs: no Rock Smash; the egg hatches on Egg_hatch_ride's lap, not
   ridden in place; the wild history takes the seed ID's last hits once, not
   after each candy; the egg search has no parents' IVs (the plan takes
   none); the attempt count is the plan's, not MAX_RESETS; a pickup that
   finds no egg in the party stops (the save's held step made none). *)

module Id = Egg_seed_id
module H = Frlg_rng.Rng_calibration_history
module EH = Frlg_rng.Egg_calibration_histories
module EM = Frlg_rng.Egg_miss_search
module MS = Frlg_rng.Rng_miss_search
module Refine = Egg_calibration_refine

type game_steps = {
  collect_egg : H.calibrations -> (unit, string) result;
  identify_seed : unit -> (Id.outcome, string) result;
  return_to_man : unit -> unit;
  egg_slot : unit -> int option;
  hatch : unit -> bool;
  read_egg : int -> Egg_held_phase.hatched;
  candies : int -> Refine.game_steps;
  egg_search :
    held:EM.window -> pickup:EM.window -> MS.observation -> EM.hit list;
  indistinguishable : EM.hit list -> bool;
  log : string -> unit;
}

type target = {
  held_seed : int;
  held_advance : int;
  seed : int;
  advance : int;
  seed_values : int list;
  seed_position : int;
  rare_candies : int;
}

type state = { attempts : int; failed_searches : int; hist : EH.t }

let start c = { attempts = 0; failed_searches = 0; hist = EH.make c }
let max_history = 5
let initial_advances_radius = 128

type attempt = Next | Target_hit | Shiny | Pond_shiny | No_egg | No_hatch

type end_ =
  | Hatched_shiny
  | Hit_not_shiny
  | Out_of_attempts
  | Shiny_at_pond
  | Egg_missing
  | Not_hatched

let ( let* ) = Result.bind

let no_matches =
  "Failed to find any matches 5 times in a row. Check your seed and advances \
   settings."

(* select_calibrations_for_frame on the pickup side: the seed bump, no
   advance bump (the held frame is saved). *)
let select g t state =
  EH.select ~log:g.log state.hist ~seed_values:t.seed_values
    ~seed_position:t.seed_position ~advances:t.advance EH.Pickup
    ~previously_hit_held_frame:true ~times_not_held:0

(* get_egg_search_results as pickup_frame_check calls it: the held frame
   exactly (radius 0), the pickup near its target. *)
let search g t ~radius : Refine.search =
  let window seed target_advance radius : EM.window =
    { seeds = [ seed ]; target_seed = seed; target_advance; radius }
  in
  {
    pairs =
      g.egg_search
        ~held:(window t.held_seed t.held_advance 0)
        ~pickup:(window t.seed t.advance radius);
    indistinguishable = g.indistinguishable;
  }

let newest_hit_target t (h : H.t) =
  match List.rev h.entries with
  | (_, s) :: _ -> H.have_hit_target ~seed:t.seed ~advance:t.advance s
  | [] -> false

(* The egg's Lv5 reading refined into the pickup history. *)
let refine g t state ~slot obs =
  let radius =
    H.advances_radius state.hist.pickup ~initial:initial_advances_radius
  in
  let h = state.hist in
  let r =
    Refine.refine (g.candies slot) (search g t ~radius) Refine.pickup_options
      h.egg_uncertain h.pickup ~max_length:max_history h.calibrations
      ~candies:t.rare_candies { obs with MS.level = 5 }
  in
  g.log "RNG Search finished";
  let failed_searches = if r.hits = [] then state.failed_searches + 1 else 0 in
  let hist = { h with egg_uncertain = r.uncertain; pickup = r.history } in
  let state = { state with failed_searches; hist } in
  if newest_hit_target t hist.pickup then (
    g.log "Target Hit!";
    (Target_hit, state))
  else (
    if hist.pickup.entries <> [] then g.log "Missed target.";
    (Next, state))

(* pickup_frame_check: back to the man, the hatch, the read, the refine. *)
let frame_check g t state =
  g.return_to_man ();
  match g.egg_slot () with
  | None -> Ok (No_egg, state)
  | Some _ when not (g.hatch ()) -> Ok (No_hatch, state)
  | Some slot -> (
      match g.read_egg slot with
      | Egg_held_phase.Hatched_shiny -> Ok (Shiny, state)
      | Hatch_unread why -> Error ("the hatched egg's Summary: " ^ why)
      | Hatched obs -> Ok (refine g t state ~slot obs))

let seed_found g t state ~seed =
  if seed <> t.seed then (
    g.log (Printf.sprintf "Wrong seed hit (%04X)." seed);
    Ok (Next, state))
  else (
    g.log "Hit target seed.";
    frame_check g t state)

let attempt g t state =
  let state =
    { state with hist = select g t state; attempts = state.attempts + 1 }
  in
  g.log "Resetting Game...";
  let* () = g.collect_egg state.hist.calibrations in
  let* found = g.identify_seed () in
  match found with
  | Id.Shiny -> Ok (Pond_shiny, state)
  | Id.Retry why ->
      g.log ("Egg RNG pickup seed ID: " ^ why ^ "; resetting.");
      Ok (Next, state)
  | Id.No_match ->
      g.log "No Wild RNG matches found. Resetting...";
      Ok (Next, { state with failed_searches = state.failed_searches + 1 })
  | Id.Seed { seed; hits } ->
      let hist = Egg_held_phase.update_wild ~log:g.log state.hist hits in
      seed_found g t { state with hist; failed_searches = 0 } ~seed

let run g t calibrations ~max_attempts =
  let rec loop state =
    if state.failed_searches >= Egg_held_phase.max_failed_searches then
      Error no_matches
    else if state.attempts >= max_attempts then Ok (Out_of_attempts, state)
    else
      match attempt g t state with
      | Error _ as e -> e
      | Ok (Next, state) -> loop state
      | Ok (Target_hit, state) -> Ok (Hit_not_shiny, state)
      | Ok (Shiny, state) -> Ok (Hatched_shiny, state)
      | Ok (Pond_shiny, state) -> Ok (Shiny_at_pond, state)
      | Ok (No_egg, state) -> Ok (Egg_missing, state)
      | Ok (No_hatch, state) -> Ok (Not_hatched, state)
  in
  loop (start calibrations)

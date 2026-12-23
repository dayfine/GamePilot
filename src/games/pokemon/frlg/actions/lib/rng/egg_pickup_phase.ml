(* Port of EggRng::reset_and_check_seed (its pickup branch) and
   EggRng::pickup_frame_check, PokemonFRLG_EggRng.cpp. *)

(* Differs: no Rock Smash; the egg hatches on Egg_hatch_ride's lap; the wild
   history takes the seed ID's last hits once, not after each candy; without
   the parents' IVs inherited stats are free (the fork's rows default to 31);
   the attempt count is the plan's, not MAX_RESETS; no egg in the party stops
   the run; the aim may lie between shiny advances, whose plain egg ends it
   (shiny_advances). GamePilot's own: the watch page's counters
   (Egg_rng_counters) and the held window's radius (held_search_radius). *)

module Id = Egg_seed_id
module H = Frlg_rng.Rng_calibration_history
module EH = Frlg_rng.Egg_calibration_histories
module EM = Frlg_rng.Egg_miss_search
module MS = Frlg_rng.Rng_miss_search
module Refine = Egg_calibration_refine

type game_steps = {
  reset_and_pickup : H.calibrations -> (unit, string) result;
  end_man_lines : unit -> unit;
  identify_seed : unit -> (Id.outcome, string) result;
  return_to_man : unit -> unit;
  egg_slot : unit -> int option;
  hatch : on_steps:(int -> unit) -> bool;
  read_egg : int -> Egg_held_phase.hatched;
  candies : Rng_candy_refinement.game_steps;
  egg_search :
    held:EM.window -> pickup:EM.window -> MS.observation -> EM.hit list;
  indistinguishable : EM.hit list -> bool;
  show_counters : Wire.Watch.counter list -> unit;
  log : string -> unit;
}

type target = {
  held_seed : int;
  held_advance : int;
  seed : int;
  advance : int;
  shiny_advances : int list;
  seed_values : int list;
  seed_position : int;
  rare_candies : int;
}

type state = {
  attempts : int;
  failed_searches : int;
  hist : EH.t;
  last_seed : int option;
  last_advance : int option;
  max_attempts : int;
}

let start ?(max_attempts = 0) ?hist c =
  {
    attempts = 0;
    failed_searches = 0;
    hist = Option.value hist ~default:(EH.make c);
    last_seed = None;
    last_advance = None;
    max_attempts;
  }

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

let report ?hatch_steps g t s step =
  let target : H.state = { seed = t.seed; advance = t.advance } in
  let attempt = (s.attempts, s.max_attempts) and last_seed = s.last_seed in
  let last_advance = s.last_advance in
  let seed_window = (t.seed_values, t.seed_position) in
  let p =
    {
      Egg_rng_counters.step;
      attempt;
      target;
      last_seed;
      last_advance;
      seed_window;
      hatch_steps;
    }
  in
  let held : H.state = { seed = t.held_seed; advance = t.held_advance } in
  g.show_counters (Egg_rng_counters.pickup p ~held s.hist)

let no_matches =
  "Failed to find any matches 5 times in a row. Check your seed and advances \
   settings."

(* select_calibrations_for_frame on the pickup side: the seed bump, no
   advance bump (the held frame is saved). *)
let select g t state =
  EH.select ~log:g.log state.hist ~seed_values:t.seed_values
    ~seed_position:t.seed_position ~advances:t.advance EH.Pickup
    ~previously_hit_held_frame:true ~times_not_held:0

(* Not the fork's 0: the held check's Lv5 egg, searched over its wide pickup
   window, fits nearly every held advance that makes an egg, so the save may
   hold a held frame a few advances off. On the exact frame such a save's
   eggs match nothing, and the pickup never calibrates. *)
let held_search_radius = 8

(* Not the fork's halving to 4: a pickup near advance 10409 lands 20 to 50
   advances off its target, so a halved window left the egg's own pickup out,
   and a wrong pair fit or none did. *)
let min_pickup_radius = 64

let log_windows g (held : EM.window) (pickup : EM.window) obs =
  g.log
    (Printf.sprintf
       "Egg RNG pickup search: Lv%d %s; held %04X@%d+-%d, pickup %04X@%d+-%d"
       obs.MS.level
       (MS.format_observation obs)
       held.target_seed held.target_advance held.radius pickup.target_seed
       pickup.target_advance pickup.radius)

(* No pair on the target held frame: the save holds another, and the target
   pickup cannot make the target PID. *)
let held_missed t (best : EM.hit) =
  Printf.sprintf
    "Egg RNG pickup: the egg's PID low half fits held %04X@%d, not the target \
     %04X@%d: the save missed the held frame, so the target pickup cannot \
     hatch the shiny (redo 02, or retarget the pickup for that held frame)."
    best.held.seed best.held.advance t.held_seed t.held_advance

let on_target_held t (h : EM.hit) =
  h.held.seed = t.held_seed && h.held.advance = t.held_advance

let warn_held g t (pairs : EM.hit list) =
  match pairs with
  | best :: _ when not (List.exists (on_target_held t) pairs) ->
      g.log (held_missed t best)
  | _ -> ()

(* get_egg_search_results as pickup_frame_check calls it: the held frame the
   save holds (the fork's exactly, radius 0), then near it when none fits; the
   pickup near its target, at least [min_pickup_radius]; each search logged.
   The held frame exactly comes first: with free inherited stats a Lv5 egg
   fits some pair on nearly every nearby held advance, and a nearer pickup on
   a wrong one would outrank the egg's own pair. *)
let search g t ~radius : Refine.search =
  let window seed target_advance radius : EM.window =
    { seeds = [ seed ]; target_seed = seed; target_advance; radius }
  in
  let pickup = window t.seed t.advance (max radius min_pickup_radius) in
  let search_held held_radius obs =
    let held = window t.held_seed t.held_advance held_radius in
    log_windows g held pickup obs;
    g.egg_search ~held ~pickup obs
  in
  let pairs obs =
    let pairs =
      match search_held 0 obs with
      | [] -> search_held held_search_radius obs
      | on_target -> on_target
    in
    g.log (EM.report pairs);
    warn_held g t pairs;
    pairs
  in
  { pairs; indistinguishable = g.indistinguishable }

(* Differs: an aim that is not shiny is an ordinary miss when hit. *)
let newest_hit_target t (h : H.t) =
  let hit s advance = H.have_hit_target ~seed:t.seed ~advance s in
  match List.rev h.entries with
  | (_, s) :: _ -> List.exists (hit s) t.shiny_advances
  | [] -> false

(* The egg's Lv5 reading refined into the pickup history. *)
let refine g t state ~slot obs =
  let radius =
    H.advances_radius state.hist.pickup ~initial:initial_advances_radius
  in
  let h = state.hist in
  let r =
    Refine.refine ~log:g.log
      { max_rare_candies = t.rare_candies; steps = g.candies; slot }
      (search g t ~radius) Refine.pickup_options h.egg_uncertain h.pickup
      ~max_length:max_history h.calibrations { obs with MS.level = 5 }
  in
  g.log "RNG Search finished";
  let failed_searches = if r.hits = [] then state.failed_searches + 1 else 0 in
  let last_advance = Egg_rng_counters.found_advance r.hits in
  let hist = { h with egg_uncertain = r.uncertain; pickup = r.history } in
  let state = { state with failed_searches; last_advance; hist } in
  if newest_hit_target t hist.pickup then (
    g.log "Target Hit!";
    report g t state Pickup_egg_search;
    (Target_hit, state))
  else (
    if hist.pickup.entries <> [] then g.log "Missed target.";
    report g t state Pickup_egg_search;
    (Next, state))

(* pickup_frame_check: back to the man, the hatch, the read, the refine. *)
let star_check g t state ~slot =
  report g t state Pickup_star_check;
  match g.read_egg slot with
  | Egg_held_phase.Hatched_shiny ->
      report g t state Pickup_save;
      Ok (Shiny, state)
  | Hatch_unread why -> Error ("the hatched egg's Summary: " ^ why)
  | Hatched obs ->
      report g t state Pickup_egg_search;
      Ok (refine g t state ~slot obs)

let frame_check g t state =
  g.return_to_man ();
  let on_steps n = report ~hatch_steps:n g t state Pickup_hatch in
  match g.egg_slot () with
  | None -> Ok (No_egg, state)
  | Some slot ->
      report g t state Pickup_hatch;
      if g.hatch ~on_steps then star_check g t state ~slot
      else Ok (No_hatch, state)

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
  report g t state Pickup_reset;
  let* () = g.reset_and_pickup state.hist.calibrations in
  report g t state Pickup_timed_pickup;
  g.end_man_lines ();
  report g t state Pickup_seed_check;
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
      let hist = EH.update_wild ~log:g.log state.hist hits in
      let state =
        {
          state with
          hist;
          failed_searches = 0;
          last_seed = Some seed;
          last_advance = None;
        }
      in
      seed_found g t state ~seed

(* Saving the histories is GamePilot's own: the fork keeps them in memory
   for one run. *)
let run ?hist ?(save = ignore) g t calibrations ~max_attempts =
  let rec loop state =
    if state.attempts > 0 then save state.hist;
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
  loop (start ~max_attempts ?hist calibrations)
  |> Result.map (fun ((_, s) as r) ->
         save s.hist;
         r)

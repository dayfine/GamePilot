(* Port of EggRng::reset_and_check_seed (its held branch) and
   EggRng::held_frame_check, PokemonFRLG_EggRng.cpp. *)

(* Differs: no Rock Smash; the egg hatches on Egg_hatch_ride's lap, not
   ridden in place; the wild history takes the seed ID's last hits once, not
   after each candy; the egg search has no parents' IVs (the plan takes
   none); Log_only makes the commit a log line, for a first console test; a
   lock-in ends back on the last save (the fork's pickup phase starts with
   that reset), so the checkpoint runner's save after the pass keeps the
   commit's state, not the test egg's hatch. The watch page's counters
   (Egg_rng_counters) are GamePilot's own. *)

module Id = Egg_seed_id
module H = Frlg_rng.Rng_calibration_history
module EH = Frlg_rng.Egg_calibration_histories
module EM = Frlg_rng.Egg_miss_search
module MS = Frlg_rng.Rng_miss_search
module Refine = Egg_calibration_refine

type hatched =
  | Hatched_shiny
  | Hatched of MS.observation
  | Hatch_unread of string

type game_steps = {
  reset_and_leave : H.calibrations -> (bool, string) result;
  egg_waiting : unit -> bool;
  identify_seed : unit -> (Id.outcome, string) result;
  return_to_man : unit -> unit;
  save : unit -> (unit, string) result;
  take_egg : unit -> float;
  hatch : on_steps:(int -> unit) -> bool;
  read_egg : unit -> hatched;
  candies : Refine.game_steps;
  egg_search :
    held:EM.window -> pickup:EM.window -> MS.observation -> EM.hit list;
  indistinguishable : EM.hit list -> bool;
  return_to_save : unit -> (unit, string) result;
  show_counters : Wire.Watch.counter list -> unit;
  log : string -> unit;
}

type commit = Save | Log_only

type target = {
  seed : int;
  advance : int;
  seed_values : int list;
  seed_position : int;
  model : Frlg_rng.Rng_timings.frame_model;
  rare_candies : int;
  commit : commit;
}

type state = {
  resets : int;
  times_not_held : int;
  failed_searches : int;
  previously_hit_held_frame : bool;
  hist : EH.t;
  last_seed : int option;
  max_resets : int;
}

let start ?(max_resets = 0) c =
  {
    max_resets;
    last_seed = None;
    resets = 0;
    times_not_held = 0;
    failed_searches = 0;
    previously_hit_held_frame = false;
    hist = EH.make c;
  }

let max_failed_searches = 5
let held_check_advances_radius = 8092
let held_max_history = 10
let initial_advances_radius = 128
let hit_advances_radius = 4

(* reset_and_check_seed's wild refine: MAX_HISTORY_LENGTH 2, one advance
   possibility, advance radius 2. *)
let wild_max_history = 2
let wild_advance_radius = 2

type seed_check =
  | Not_held
  | Wrong_seed of int
  | Seed of int
  | Seed_unknown of string
  | Pond_shiny

type check = Locked_in | Not_locked | Missed_after_log | Shiny_egg

type end_ =
  | Committed
  | Commit_logged
  | Out_of_resets
  | Shiny_at_pond
  | Shiny_hatched

let ( let* ) = Result.bind

let report ?hatch_steps g t s phase =
  let target : H.state = { seed = t.seed; advance = t.advance } in
  let attempt = (s.resets, s.max_resets) and last_seed = s.last_seed in
  let p = { Egg_rng_counters.phase; attempt; target; last_seed; hatch_steps } in
  let hit = s.previously_hit_held_frame in
  g.show_counters
    (Egg_rng_counters.held p ~not_held:s.times_not_held ~hit s.hist)

let no_black =
  "Down never took the player out of the Day Care: not at the prep's end, so \
   the step count is unsure"

let no_matches =
  "Failed to find any matches 5 times in a row. Check your seed and advances \
   settings."

let missed_after_save =
  "EggRng(): Missed held frame after saving. Restart the program after \
   repeating the manual in-game setup."

(* The seed ID's hits into the wild history, once, forced to finish: the
   candies already narrowed them to one seed. *)
let update_wild ~log (h : EH.t) hits =
  let r =
    H.update ~log h.wild_uncertain h.wild ~max_length:wild_max_history
      h.calibrations ~max_advance_possibilities:1
      ~advance_radius:wild_advance_radius ~force_finish:true hits
  in
  { h with wild_uncertain = r.uncertain; wild = r.history }

let wild_update g state hits =
  { state with hist = update_wild ~log:g.log state.hist hits }

(* A wrong seed resets only once the held frame was hit: before that, the
   fork goes on to learn from it. *)
let seed_found g state ~target_seed ~seed =
  g.log
    (if seed = target_seed then "Hit target seed."
     else Printf.sprintf "Wrong seed hit (%04X)." seed);
  if seed <> target_seed && state.previously_hit_held_frame then
    Ok (Wrong_seed seed, state)
  else Ok (Seed seed, state)

let identify g state ~target_seed =
  match g.identify_seed () with
  | Error _ as e -> e
  | Ok Id.Shiny -> Ok (Pond_shiny, state)
  | Ok (Id.Retry why) ->
      g.log ("Egg RNG held seed ID: " ^ why ^ "; resetting.");
      Ok (Seed_unknown why, state)
  | Ok Id.No_match ->
      let state = { state with failed_searches = state.failed_searches + 1 } in
      Ok (Seed_unknown "no wild RNG match", state)
  | Ok (Id.Seed { seed; hits }) ->
      let state = { state with failed_searches = 0; last_seed = Some seed } in
      let state = wild_update g state hits in
      seed_found g state ~target_seed ~seed

let select g t state =
  EH.select ~log:g.log state.hist ~seed_values:t.seed_values
    ~seed_position:t.seed_position ~advances:t.advance EH.Held
    ~previously_hit_held_frame:state.previously_hit_held_frame
    ~times_not_held:state.times_not_held

let reset_and_check_seed g t state =
  let state =
    { state with hist = select g t state; resets = state.resets + 1 }
  in
  g.log "Resetting Game...";
  report g t state "reset";
  let* left = g.reset_and_leave state.hist.calibrations in
  if not left then Error no_black
  else if not (g.egg_waiting ()) then (
    g.log "Egg not ready. Resetting...";
    Ok (Not_held, { state with times_not_held = state.times_not_held + 1 }))
  else (
    g.log "Egg ready. Checking seed...";
    report g t state "seed check";
    identify g { state with times_not_held = 0 } ~target_seed:t.seed)

let commits state ~target_seed ~seed =
  state.previously_hit_held_frame && seed = target_seed

let save_or_log g = function
  | Save ->
      g.log "Committing to this Held Frame and saving the game...";
      Result.map (fun () -> true) (g.save ())
  | Log_only ->
      g.log
        "Commit rule holds: committing to this Held Frame (saving is off, \
         nothing saved).";
      Ok true

(* The fork's save, or under Log_only a log line; [true]: locked in. *)
let commit g t state ~seed =
  if commits state ~target_seed:t.seed ~seed then save_or_log g t.commit
  else Ok false

let advances_radius state =
  if state.previously_hit_held_frame then hit_advances_radius
  else H.advances_radius state.hist.held ~initial:initial_advances_radius

(* get_egg_search_results on the current seed: the held advance near the
   target, the pickup's near the estimate from the elapsed time. *)
let search g t ~seed ~radius ~estimate : Refine.search =
  let window target_advance radius : EM.window =
    { seeds = [ seed ]; target_seed = seed; target_advance; radius }
  in
  {
    pairs =
      g.egg_search ~held:(window t.advance radius)
        ~pickup:(window estimate held_check_advances_radius);
    indistinguishable = g.indistinguishable;
  }

let verdict g ~locked_in ~definitely ~possibly =
  g.log
    (match (locked_in, definitely, possibly) with
    | true, true, _ -> "Hit the target held frame!"
    | false, true, _ -> "Confirmed hit on the target held frame!"
    | _, false, true -> "Possibly hit target held frame."
    | _, false, false -> "Missed the target held frame.")

(* The end of held_frame_check, once the history has a hit. *)
let decide g t state ~locked_in ~possibly =
  let h = state.hist in
  let definitely, held =
    EH.confirm_held_frame_hit h.held h.egg_uncertain ~locked_in
      ~target_seed:t.seed ~target_advance:t.advance
  in
  verdict g ~locked_in ~definitely ~possibly;
  let state =
    {
      state with
      hist = { h with held };
      previously_hit_held_frame = definitely;
    }
  in
  match (locked_in, definitely || possibly, t.commit) with
  | true, true, _ -> Ok (Locked_in, state)
  | true, false, Save -> Error missed_after_save
  | true, false, Log_only ->
      g.log "Missed after the logged commit: nothing saved, so reset.";
      Ok (Missed_after_log, state)
  | false, _, _ -> Ok (Not_locked, state)

let refine_held g t state ~seed ~radius ~elapsed_ms obs =
  let estimate = Id.advances_estimate t.model ~advances:t.advance ~elapsed_ms in
  g.log (Printf.sprintf "Test pickup advances estimate: %d" estimate);
  let h = state.hist in
  let r =
    Refine.refine g.candies
      (search g t ~seed ~radius ~estimate)
      Refine.held_options h.egg_uncertain h.held ~max_length:held_max_history
      h.calibrations ~candies:t.rare_candies { obs with MS.level = 5 }
  in
  g.log "RNG Search finished";
  let failed_searches = if r.hits = [] then state.failed_searches + 1 else 0 in
  let possibly =
    r.uncertain.attempts <> []
    && List.exists (H.have_hit_target ~seed:t.seed ~advance:t.advance) r.hits
  in
  ( {
      state with
      failed_searches;
      hist = { h with egg_uncertain = r.uncertain; held = r.history };
    },
    possibly )

let after_hatch g t state ~seed ~radius ~locked_in ~elapsed_ms =
  report g t state "egg search";
  match g.read_egg () with
  | Hatched_shiny -> Ok (Shiny_egg, state)
  | Hatch_unread why -> Error ("the hatched egg's Summary: " ^ why)
  | Hatched obs ->
      let state, possibly =
        refine_held g t state ~seed ~radius ~elapsed_ms obs
      in
      if state.hist.held.entries = [] then Ok (Not_locked, state)
      else decide g t state ~locked_in ~possibly

let held_frame_check g t state ~seed =
  let radius = advances_radius state in
  report g t state "to the man";
  g.return_to_man ();
  let* locked_in = commit g t state ~seed in
  report g t state "egg pickup";
  let elapsed_ms = g.take_egg () in
  report g t state "hatch";
  let on_steps n = report ~hatch_steps:n g t state "hatch" in
  if not (g.hatch ~on_steps) then Error "the held check's egg did not hatch"
  else after_hatch g t state ~seed ~radius ~locked_in ~elapsed_ms

let after_seed g t state ~seed ~loop =
  match held_frame_check g t state ~seed with
  | Error _ as e -> e
  | Ok (Shiny_egg, state) -> Ok (Shiny_hatched, state)
  | Ok (Locked_in, state) ->
      g.log "Hit held frame after saving. Back to the save for the pickup...";
      report g t state "locked in";
      let* () = g.return_to_save () in
      Ok ((if t.commit = Save then Committed else Commit_logged), state)
  | Ok ((Not_locked | Missed_after_log), state) ->
      report g t state "missed";
      loop state

let run g t calibrations ~max_resets =
  let rec loop state =
    if state.failed_searches >= max_failed_searches then Error no_matches
    else if state.resets >= max_resets then Ok (Out_of_resets, state)
    else
      match reset_and_check_seed g t state with
      | Error _ as e -> e
      | Ok ((Not_held | Wrong_seed _ | Seed_unknown _), state) -> loop state
      | Ok (Pond_shiny, state) -> Ok (Shiny_at_pond, state)
      | Ok (Seed seed, state) -> after_seed g t state ~seed ~loop
  in
  loop (start ~max_resets calibrations)

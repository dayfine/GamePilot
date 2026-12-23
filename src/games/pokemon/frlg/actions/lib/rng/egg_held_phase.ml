(* Port of EggRng::reset_and_check_seed (its held branch) and
   EggRng::held_frame_check, PokemonFRLG_EggRng.cpp. *)

(* Differs: no Rock Smash; a bike-lap hatch; the wild history takes the seed
   ID's hits once; no parents' IVs leaves inherited stats free (the fork: 31);
   Log_only only logs the commit; a commit's save ends the phase with no test
   egg (Save_and_check: the fork's egg, whose own hits name the frame saved,
   Egg_held_lock_in); a lock-in ends back on the last save, so the runner's
   save keeps the commit; a hit resumed from saved histories counts as one
   (Egg_resumed_hit). The watch counters (Egg_rng_counters) are GamePilot's
   own. *)

module Id = Egg_seed_id
module H = Frlg_rng.Rng_calibration_history
module EH = Frlg_rng.Egg_calibration_histories
module EM = Frlg_rng.Egg_miss_search
module MS = Frlg_rng.Rng_miss_search
module Refine = Egg_calibration_refine
include Egg_held_phase_types

let ( let* ) = Result.bind

let report ?hatch_steps g t s step =
  let target : H.state = { seed = t.seed; advance = t.advance } in
  let attempt = (s.resets, s.max_resets) and last_seed = s.last_seed in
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
  let hit = s.previously_hit_held_frame in
  g.show_counters
    (Egg_rng_counters.held p ~not_held:s.times_not_held ~hit s.hist)

let no_black =
  "Down never took the player out of the Day Care: not at the prep's end, so \
   the step count is unsure"

let no_matches =
  "Failed to find any matches 5 times in a row. Check your seed and advances \
   settings."

let wild_update g state hits =
  { state with hist = EH.update_wild ~log:g.log state.hist hits }

let show_seeds hits =
  List.map (fun (h : H.state) -> h.seed) hits
  |> List.sort_uniq compare
  |> List.map (Printf.sprintf "%04X")
  |> String.concat " or "

(* A wrong seed resets only once the held frame was hit: before that, the
   fork goes on to learn from it. Differs:
   Egg_resumed_hit.reads_wrong_seed. *)
let seed_found g t state ~seed hits =
  let wrong = seed <> t.seed in
  g.log
    (if wrong then Printf.sprintf "Wrong seed hit (%s)." (show_seeds hits)
     else "Hit target seed.");
  if
    wrong && state.previously_hit_held_frame
    && not (Egg_resumed_hit.reads_wrong_seed t state hits)
  then Ok (Wrong_seed seed, state)
  else Ok (Seed seed, state)

let identify g t state =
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
      let state =
        {
          state with
          failed_searches = 0;
          last_seed = Some seed;
          last_advance = None;
        }
      in
      let state = wild_update g state hits in
      seed_found g t state ~seed hits

let select g t state =
  EH.select ~log:g.log state.hist ~seed_values:t.seed_values
    ~seed_position:t.seed_position ~advances:t.advance EH.Held
    ~previously_hit_held_frame:state.previously_hit_held_frame
    ~times_not_held:state.times_not_held

let egg_check g t state =
  report g t state Held_egg_check;
  if not (g.egg_waiting ()) then (
    g.log "Egg not ready. Resetting...";
    Ok (Not_held, { state with times_not_held = state.times_not_held + 1 }))
  else (
    g.log "Egg ready. Checking seed...";
    report g t state Held_seed_check;
    identify g t { state with times_not_held = 0 })

let reset_and_check_seed g t state =
  let state =
    { state with hist = select g t state; resets = state.resets + 1 }
  in
  g.log "Resetting Game...";
  report g t state Held_reset;
  let* () = g.reset state.hist.calibrations in
  report g t state Held_step_out;
  if not (g.leave_house ()) then Error no_black else egg_check g t state

let commits state ~target_seed ~seed =
  state.previously_hit_held_frame && seed = target_seed

let save_or_log g = function
  | Save | Save_and_check ->
      g.log "Committing to this Held Frame and saving the game...";
      Result.map (fun () -> true) (g.save ())
  | Log_only ->
      g.log
        "Commit rule holds: committing to this Held Frame (saving is off, \
         nothing saved).";
      Ok true

(* The fork's save, or under Log_only a log line; [true]: locked in. *)
let commit g t state ~seed =
  if commits state ~target_seed:t.seed ~seed then (
    report g t state Held_save;
    save_or_log g t.commit)
  else Ok false

(* An unconfirmed resumed hit may be further off than a hit's radius. *)
let advances_radius state =
  if Egg_resumed_hit.unconfirmed state then initial_advances_radius
  else if state.previously_hit_held_frame then hit_advances_radius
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

let verdict g ~definitely ~possibly =
  g.log
    (match (definitely, possibly) with
    | true, _ -> "Confirmed hit on the target held frame!"
    | false, true -> "Possibly hit target held frame."
    | false, false -> "Missed the target held frame.")

(* The end of held_frame_check, once the history has a hit. *)
let decide g t state ~possibly =
  let h = state.hist in
  let definitely, held =
    EH.confirm_held_frame_hit h.held h.egg_uncertain ~locked_in:false
      ~target_seed:t.seed ~target_advance:t.advance
  in
  verdict g ~definitely ~possibly;
  Ok
    ( Not_locked,
      {
        state with
        hist = { h with held };
        previously_hit_held_frame = definitely;
        resumed_hit = false;
      } )

(* The Rare Candies one reading may use, on the hatched egg. *)
let candies g t ~max : Rng_candy_refinement.candies =
  { max_rare_candies = max; steps = g.candies; slot = t.egg_slot }

let refine_held g t state ~seed ~radius ~elapsed_ms obs =
  let estimate = Id.advances_estimate t.model ~advances:t.advance ~elapsed_ms in
  g.log (Printf.sprintf "Test pickup advances estimate: %d" estimate);
  let h = state.hist in
  let r =
    Refine.refine ~log:g.log
      (candies g t ~max:t.rare_candies)
      (search g t ~seed ~radius ~estimate)
      Refine.held_options h.egg_uncertain h.held ~max_length:held_max_history
      h.calibrations { obs with MS.level = 5 }
  in
  g.log "RNG Search finished";
  let failed_searches = if r.hits = [] then state.failed_searches + 1 else 0 in
  let last_advance = Egg_rng_counters.found_advance r.hits in
  let possibly =
    r.uncertain.attempts <> []
    && List.exists (H.have_hit_target ~seed:t.seed ~advance:t.advance) r.hits
  in
  ( {
      state with
      failed_searches;
      last_advance;
      hist = { h with egg_uncertain = r.uncertain; held = r.history };
    },
    possibly,
    r.hits )

(* GamePilot's own: the egg search on the hatched reading, logged as a check
   of the plan's parents' IVs, then the IVs read with Rare Candies. *)
let read_ivs g t ~seed ~radius ~elapsed_ms obs r =
  let estimate = Id.advances_estimate t.model ~advances:t.advance ~elapsed_ms in
  let pairs = (search g t ~seed ~radius ~estimate).pairs obs in
  g.log
    (Printf.sprintf "IV read: the egg search finds %d (held, pickup) pair(s)."
       (List.length pairs));
  List.iteri (fun k h -> if k < 5 then g.log ("  " ^ EM.format_hit h)) pairs;
  ignore
    (Egg_iv_read.run ~log:g.log
       (candies g t ~max:r.max_candies)
       ~base:r.base obs
      : _ option)

let after_hatch g t state ~seed ~radius ~locked_in ~elapsed_ms =
  report g t state Held_egg_search;
  match g.read_egg () with
  | Hatched_shiny -> Ok (Shiny_egg, state)
  | Hatch_unread why -> Error ("the hatched egg's Summary: " ^ why)
  | Hatched obs when Option.is_some t.iv_read ->
      Option.iter (read_ivs g t ~seed ~radius ~elapsed_ms obs) t.iv_read;
      Ok (Ivs_read, state)
  | Hatched obs ->
      let before = state in
      let state, possibly, hits =
        refine_held g t state ~seed ~radius ~elapsed_ms obs
      in
      if locked_in then Egg_held_lock_in.decide ~log:g.log t state hits
      else if Egg_resumed_hit.unconfirmed state then
        let state = { state with hist = before.hist } in
        Ok (Not_locked, Egg_resumed_hit.check ~log:g.log state hits)
      else if state.hist.held.entries = [] then Ok (Not_locked, state)
      else decide g t state ~possibly

let test_egg g t state ~seed ~radius ~locked_in =
  report g t state Held_test_pickup;
  let elapsed_ms = g.take_egg () in
  report g t state Held_hatch;
  let on_steps n = report ~hatch_steps:n g t state Held_hatch in
  if not (g.hatch ~on_steps) then Error "the held check's egg did not hatch"
  else after_hatch g t state ~seed ~radius ~locked_in ~elapsed_ms

let held_frame_check g t state ~seed =
  let radius = advances_radius state in
  g.return_to_man ();
  let* locked_in = commit g t state ~seed in
  if locked_in && not (Egg_held_lock_in.hatches_after t) then
    Ok (Locked_in (Egg_held_lock_in.unchecked ~log:g.log t), state)
  else test_egg g t state ~seed ~radius ~locked_in

let after_seed g t state ~seed ~loop =
  match held_frame_check g t state ~seed with
  | Error _ as e -> e
  | Ok (Shiny_egg, state) -> Ok (Shiny_hatched, state)
  | Ok (Ivs_read, state) -> Ok (Ivs_logged, state)
  | Ok (Locked_in saved, state) ->
      g.log "Locked in. Back to the last save for the pickup...";
      if Egg_held_lock_in.hatches_after t then report g t state Held_egg_search;
      let* () = g.return_to_save () in
      Ok
        ((if t.commit = Log_only then Commit_logged else Committed saved), state)
  | Ok ((Not_locked | Missed_after_log), state) ->
      report g t state Held_egg_search;
      loop state

(* Saving the histories is GamePilot's own: the fork keeps them in memory
   for one run. *)
let run ?hist ?(save = ignore) g t calibrations ~max_resets =
  let rec loop state =
    if state.resets > 0 then save state.hist;
    if state.failed_searches >= max_failed_searches then Error no_matches
    else if state.resets >= max_resets then Ok (Out_of_resets, state)
    else
      match reset_and_check_seed g t state with
      | Error _ as e -> e
      | Ok ((Not_held | Wrong_seed _ | Seed_unknown _), state) -> loop state
      | Ok (Pond_shiny, state) -> Ok (Shiny_at_pond, state)
      | Ok (Seed seed, state) -> after_seed g t state ~seed ~loop
  in
  loop
    (Egg_resumed_hit.resume ~log:g.log t (start ~max_resets ?hist calibrations))
  |> Result.map (fun ((_, s) as r) ->
         save s.hist;
         r)

(* Port of EggRng::reset_and_check_seed (its held branch) and
   EggRng::held_frame_check, PokemonFRLG_EggRng.cpp. *)

(* Differs: no Rock Smash; the egg hatches on a bike lap round the Day Care, not
   ridden in place; the wild history takes the seed ID's last hits once, not
   after each candy; a plan without the parents' IVs (Egg_parent_ivs)
   leaves inherited stats free, where the fork's rows default to 31; Log_only makes the commit a log line, for a first console test; a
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

let missed_after_save =
  "EggRng(): Missed held frame after saving. Restart the program after \
   repeating the manual in-game setup."

let wild_update g state hits =
  { state with hist = EH.update_wild ~log:g.log state.hist hits }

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
      let state =
        {
          state with
          failed_searches = 0;
          last_seed = Some seed;
          last_advance = None;
        }
      in
      let state = wild_update g state hits in
      seed_found g state ~target_seed ~seed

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
    identify g { state with times_not_held = 0 } ~target_seed:t.seed)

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
  if commits state ~target_seed:t.seed ~seed then (
    report g t state Held_save;
    save_or_log g t.commit)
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
    possibly )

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
      let state, possibly =
        refine_held g t state ~seed ~radius ~elapsed_ms obs
      in
      if state.hist.held.entries = [] then Ok (Not_locked, state)
      else decide g t state ~locked_in ~possibly

let held_frame_check g t state ~seed =
  let radius = advances_radius state in
  g.return_to_man ();
  let* locked_in = commit g t state ~seed in
  report g t state Held_test_pickup;
  let elapsed_ms = g.take_egg () in
  report g t state Held_hatch;
  let on_steps n = report ~hatch_steps:n g t state Held_hatch in
  if not (g.hatch ~on_steps) then Error "the held check's egg did not hatch"
  else after_hatch g t state ~seed ~radius ~locked_in ~elapsed_ms

let after_seed g t state ~seed ~loop =
  match held_frame_check g t state ~seed with
  | Error _ as e -> e
  | Ok (Shiny_egg, state) -> Ok (Shiny_hatched, state)
  | Ok (Ivs_read, state) -> Ok (Ivs_logged, state)
  | Ok (Locked_in, state) ->
      g.log "Hit held frame after saving. Back to the save for the pickup...";
      report g t state Held_egg_search;
      let* () = g.return_to_save () in
      Ok ((if t.commit = Save then Committed else Commit_logged), state)
  | Ok ((Not_locked | Missed_after_log), state) ->
      report g t state Held_egg_search;
      loop state

(* GamePilot's own, with the saved histories: when the held history holds the
   target's seed and advance, the run starts as if this run had hit it, so the
   next egg on the target seed commits at once. *)
let resume_hit g t state =
  let hit (_, (s : H.state)) = s.seed = t.seed && s.advance = t.advance in
  if List.exists hit state.hist.held.entries then (
    g.log
      "Egg RNG: an earlier run hit the target held frame; the next egg on the \
       target seed commits.";
    { state with previously_hit_held_frame = true })
  else state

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
  loop (resume_hit g t (start ~max_resets ?hist calibrations))
  |> Result.map (fun ((_, s) as r) ->
         save s.hist;
         r)

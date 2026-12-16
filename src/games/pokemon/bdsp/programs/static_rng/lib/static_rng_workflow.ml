module Opts = Static_rng_options
module R = Bdsp_readers.Shiny_encounter_reader
module Trigger = Bdsp_blink_rng.Static_rng_trigger
module E = Bdsp_rng.Static_encounter

type outcome =
  | Shiny_found of { attempt : int; hit : E.hit; reading : R.reading }
  | Calibration_battle of { attempt : int; advance : int; reading : R.reading }
  | Exhausted of { attempts : int; last_reason : string }

type eye_place = Eye_template_capture.place = Pedestal | Chamber
type countdown = { label : string; remaining_ms : int; until_ms : int }
type time_units = { ms_per_s : int; secs_per_min : int; secs_per_hour : int }

let time_units = { ms_per_s = 1000; secs_per_min = 60; secs_per_hour = 3600 }

let format_countdown_ms ms =
  let total_s = max 0 ((ms + time_units.ms_per_s - 1) / time_units.ms_per_s) in
  let h = total_s / time_units.secs_per_hour in
  let m = total_s mod time_units.secs_per_hour / time_units.secs_per_min in
  let s = total_s mod time_units.secs_per_min in
  if h > 0 then Printf.sprintf "%d:%02d:%02d" h m s
  else Printf.sprintf "%d:%02d" m s

let format_target (hit : E.hit) =
  Printf.sprintf "%s %s"
    (E.shiny_name hit.pokemon.shiny)
    (E.nature_name hit.pokemon.nature)

let watch_counters ~attempt ~max_attempts ~phase ?target ?(countdowns = []) () =
  let item { label; remaining_ms; until_ms } =
    Wire.Watch.counter ~until_ms label (format_countdown_ms remaining_ms)
  in
  List.filter_map Fun.id
    [
      Some
        (Wire.Watch.counter "Attempt"
           (Printf.sprintf "%d/%d" attempt max_attempts));
      Some (Wire.Watch.counter "Phase" phase);
      Option.map (Wire.Watch.counter "Target") target;
    ]
  @ List.map item countdowns

type phase_update =
  phase:string -> ?target:string -> ?countdowns:countdown list -> unit -> unit

type game_steps = {
  log : string -> unit;
  show_counters : Wire.Watch.counter list -> unit;
  freeze_player : unit -> unit;
  ready_eye : eye_place -> (unit, string) result;
  recover_pedestal_seed :
    timeout_s:int -> (Pedestal_seed_finder.outcome, string) result;
  enter_chamber : unit -> (unit, string) result;
  walk_in : unit -> (unit, string) result;
  reidentify_quiet_0pk :
    base_state:Bdsp_rng.Xorshift128.state ->
    npcs:int ->
    (Trigger.quiet_anchor, string) result;
  reidentify_in_chamber :
    base_state:Bdsp_rng.Xorshift128.state ->
    (Bdsp_blink_rng.In_chamber_reidentifier.anchor, string) result;
  trigger_encounter :
    on_phase:phase_update ->
    Trigger.config ->
    Trigger.anchor ->
    (Trigger.outcome, string) result;
  detect_shiny : unit -> R.reading;
  soft_reset_to_pedestal : unit -> (unit, string) result;
}

type attempt_result =
  | Hit of E.hit * R.reading
  | Calibrate of int * R.reading
  | Retry of string
  | Stop of string

(* Why an attempt ended early: a miss soft-resets and tries again; a stop ends
   the hunt (no eye template to watch blinks with). *)
type failure = Miss of string | Stop_hunt of string

let miss r = Result.map_error (fun e -> Miss e) r
let stop r = Result.map_error (fun e -> Stop_hunt e) r

let trigger_config_of_options (opts : Opts.t) =
  let target =
    {
      opts.target with
      advances_after_accept =
        opts.target.advances_after_accept + opts.advance_offset;
      advances_after_chamber_confirm =
        opts.target.advances_after_chamber_confirm + opts.advance_offset;
    }
  in
  let base =
    Trigger.default_config ~target ~accept:(Opts.accept_pokemon opts.shiny)
  in
  {
    base with
    search = { base.search with max_target_advance = Some opts.max_advance };
    aim_offset_ms = float_of_int opts.delay_ms;
    trigger_model = opts.trigger_model;
  }

let show_phase ~steps ~attempt ~(opts : Opts.t) ~phase ?target ?countdowns () =
  let max_attempts = opts.max_attempts in
  steps.show_counters
    (watch_counters ~attempt ~max_attempts ~phase ?target ?countdowns ())

let log_phase ~steps ~attempt ~opts ?target ?countdowns phase msg =
  show_phase ~steps ~attempt ~opts ~phase ?target ?countdowns ();
  steps.log (Printf.sprintf "[attempt %d/%d] %s" attempt opts.max_attempts msg)

let ( let* ) = Result.bind
let precheck_min_advances = 400

let check_seed_early_hit ~(opts : Opts.t) state =
  let searcher =
    E.searcher state opts.target.template ~tsv:0 ~synchronize_nature:None
  in
  match
    E.scan ~stop_at_first:true searcher ~min_advances:precheck_min_advances
      ~max_advances:opts.max_advance
      ~accept:(Opts.accept_pokemon opts.shiny)
  with
  | hit :: _ -> Ok hit
  | [] ->
      Error
        (Printf.sprintf
           "no matching shiny in adv=[%d..%d] (pre-chamber seed check)"
           precheck_min_advances opts.max_advance)

let anchor_of_seed (seed : Pedestal_seed_finder.outcome) : Trigger.anchor =
  Trigger.Quiet_0pk
    {
      base_state = seed.state;
      anchor_time_ms = seed.anchor_time_ms;
      anchor_advance = seed.anchor_advance;
      fitted_tick_seconds = seed.tick_seconds;
      npcs = 1;
    }

let reidentify_chamber ~steps ~attempt ~opts ~base_state =
  let* () = stop (steps.ready_eye Chamber) in
  log_phase ~steps ~attempt ~opts "1PK anchor"
    "Re-identifying 1PK advance anchor...";
  Result.map
    (fun a -> Trigger.Chamber_1pk a)
    (miss (steps.reidentify_in_chamber ~base_state))

let enter_and_reidentify ~steps ~attempt ~opts ~seed_hex
    (seed : Pedestal_seed_finder.outcome) (preview : E.hit) =
  log_phase ~steps ~attempt ~opts "Enter chamber"
    (Printf.sprintf
       "Seed confirmed %s (%d blinks, %.1fs, tick=%.4fs; earliest hit adv=%d). \
        Inserting slate..."
       seed_hex seed.events seed.elapsed_seconds seed.tick_seconds
       preview.advances);
  let* () = miss (steps.enter_chamber ()) in
  reidentify_chamber ~steps ~attempt ~opts ~base_state:seed.state

let acquire_standing ~steps ~attempt ~(opts : Opts.t) ~seed_hex
    (seed : Pedestal_seed_finder.outcome) (preview : E.hit) =
  log_phase ~steps ~attempt ~opts "Seed locked"
    (Printf.sprintf
       "Quiet seed confirmed %s (%d blinks, %.1fs, tick=%.4fs; earliest hit \
        adv=%d)."
       seed_hex seed.events seed.elapsed_seconds seed.tick_seconds
       preview.advances);
  match (opts.target.fallback, opts.target.timeline.timeline_buffer) with
  | Bdsp_rng.Static_targets.Doorway_0pk_reidentify { npcs }, _ ->
      log_phase ~steps ~attempt ~opts "Walk in" "Walking to room doorway...";
      let* () = miss (steps.walk_in ()) in
      log_phase ~steps ~attempt ~opts "0PK doorway"
        (Printf.sprintf "Re-identifying 0PK doorway anchor (npcs=%d)..." npcs);
      Result.map
        (fun q -> Trigger.Quiet_0pk q)
        (miss (steps.reidentify_quiet_0pk ~base_state:seed.state ~npcs))
  | Bdsp_rng.Static_targets.Reidentify_1pk, None ->
      log_phase ~steps ~attempt ~opts "Walk in" "Walking to legendary...";
      let* () = miss (steps.walk_in ()) in
      reidentify_chamber ~steps ~attempt ~opts ~base_state:seed.state
  | _ -> Ok (anchor_of_seed seed)

let acquire_anchor ~steps ~attempt ~(opts : Opts.t) =
  steps.freeze_player ();
  let* () = stop (steps.ready_eye Pedestal) in
  let* seed =
    miss (steps.recover_pedestal_seed ~timeout_s:opts.seed_timeout_s)
  in
  let* preview = miss (check_seed_early_hit ~opts seed.state) in
  let seed_hex = Bdsp_rng.Xorshift128.state_to_string seed.state in
  match opts.target.entry_mode with
  | Bdsp_rng.Static_targets.Ramanas_slate_chamber ->
      enter_and_reidentify ~steps ~attempt ~opts ~seed_hex seed preview
  | Bdsp_rng.Static_targets.Standing_at_encounter ->
      acquire_standing ~steps ~attempt ~opts ~seed_hex seed preview

let classify_battle ~log ~(opts : Opts.t) ~base_state hit (reading : R.reading)
    =
  match reading.verdict with
  | R.Shiny -> Hit (hit, reading)
  | R.Not_shiny when opts.shiny = Opts.Include_non_shiny ->
      Static_rng_calibration_log.log ~log ~opts ~base_state hit;
      Calibrate (hit.advances, reading)
  | R.Not_shiny | R.Unknown ->
      Retry ("battle detector: " ^ R.format_reading reading)

let log_triggered ~steps ~attempt ~opts (trig : Trigger.outcome) =
  log_phase ~steps ~attempt ~opts
    ~target:(format_target trig.plan.hit)
    "Triggering"
    (Trigger_report.triggered trig);
  Option.iter
    (fun line ->
      steps.log
        (Printf.sprintf "[attempt %d/%d] %s" attempt opts.Opts.max_attempts line))
    (Trigger_report.confirm_models opts trig.plan)

let anchor_base_state = function
  | Trigger.Quiet_0pk q -> q.base_state
  | Trigger.Chamber_1pk a -> a.base_state

let attempt_body ~steps ~attempt ~(opts : Opts.t) =
  let* anchor = acquire_anchor ~steps ~attempt ~opts in
  let species = opts.target.template.species in
  let line = Trigger_report.anchor_locked ~species anchor in
  steps.log (Printf.sprintf "[attempt %d/%d] %s" attempt opts.max_attempts line);
  let on_phase = show_phase ~steps ~attempt ~opts in
  let tcfg = trigger_config_of_options opts in
  let* trig = miss (steps.trigger_encounter ~on_phase tcfg anchor) in
  log_triggered ~steps ~attempt ~opts trig;
  Ok (anchor_base_state anchor, trig.plan.hit, steps.detect_shiny ())

let run_attempt ~steps ~attempt ~(opts : Opts.t) =
  log_phase ~steps ~attempt ~opts "0PK seed"
    "Freezing player and recovering 128-bit seed from player eye blinks...";
  match attempt_body ~steps ~attempt ~opts with
  | Error (Miss e) -> Retry e
  | Error (Stop_hunt e) -> Stop e
  | Ok (base_state, hit, reading) ->
      classify_battle ~log:steps.log ~opts ~base_state hit reading

let retry_after_miss ~steps ~attempt ~(opts : Opts.t) ~reason next =
  steps.log
    (Printf.sprintf "[attempt %d/%d] miss: %s" attempt opts.max_attempts reason);
  if attempt >= opts.max_attempts then
    Exhausted { attempts = attempt; last_reason = reason }
  else (
    log_phase ~steps ~attempt ~opts "Soft reset"
      "Soft-resetting via Switch HOME back to saved spot...";
    match steps.soft_reset_to_pedestal () with
    | Ok () -> next (attempt + 1)
    | Error e ->
        Exhausted
          { attempts = attempt; last_reason = "soft reset failed: " ^ e })

let stop_hunt ~steps ~attempt ~(opts : Opts.t) reason =
  steps.log
    (Printf.sprintf "[attempt %d/%d] stopping: %s" attempt opts.max_attempts
       reason);
  Exhausted { attempts = attempt; last_reason = reason }

let handle_attempt ~steps ~attempt ~opts ~loop = function
  | Hit (hit, reading) ->
      log_phase ~steps ~attempt ~opts ~target:(format_target hit) "Shiny found"
        ("SHINY CONFIRMED! " ^ R.format_reading reading
       ^ " — parked on battle screen ready for capture.");
      Shiny_found { attempt; hit; reading }
  | Calibrate (advance, reading) ->
      log_phase ~steps ~attempt ~opts "calibration"
        "Parked on the battle screen for a calibration catch.";
      Calibration_battle { attempt; advance; reading }
  | Retry reason -> retry_after_miss ~steps ~attempt ~opts ~reason loop
  | Stop reason -> stop_hunt ~steps ~attempt ~opts reason

let run ~steps (opts : Opts.t) =
  steps.log ("Starting bdsp.static_rng: " ^ Opts.format_summary opts);
  let rec loop attempt =
    handle_attempt ~steps ~attempt ~opts ~loop
      (run_attempt ~steps ~attempt ~opts)
  in
  if not opts.reload_save then loop 1
  else (
    steps.log "Reloading the last save before the first attempt.";
    match steps.soft_reset_to_pedestal () with
    | Ok () -> loop 1
    | Error reason -> Exhausted { attempts = 0; last_reason = reason })

let outcome_to_result (opts : Opts.t) = function
  | Shiny_found { attempt; hit; reading } ->
      (true, Trigger_report.found opts attempt hit reading)
  | Calibration_battle { attempt; advance; reading } ->
      (true, Trigger_report.calibration opts attempt advance reading)
  | Exhausted { attempts; last_reason } ->
      (false, Trigger_report.exhausted opts attempts last_reason)

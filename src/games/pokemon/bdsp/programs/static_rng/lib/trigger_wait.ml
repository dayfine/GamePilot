type wait_defaults = {
  ms_per_s : float;
  secs_per_min : float;
  poll_ms : int;
  handoff_guard_ms : float;
  countdown_ticks : float;
  reanchor_min_advances : int;
  reanchor_lead_ms : float;
  reanchor_margin_ms : float;
  reanchor_window : int;
  search_min_floor : int;
  lease_ms : float;
  keepawake_ms : float;
  keepawake_press_ms : int;
  log_ms : float;
}

let cfg =
  {
    ms_per_s = 1000.0;
    secs_per_min = 60.0;
    poll_ms = 500;
    handoff_guard_ms = 2_500.0;
    countdown_ticks = 10.0;
    reanchor_min_advances = 180;
    reanchor_lead_ms = 240_000.0;
    reanchor_margin_ms = 30_000.0;
    reanchor_window = 240;
    search_min_floor = 50;
    lease_ms = 30_000.0;
    keepawake_ms = 90_000.0;
    keepawake_press_ms = 50;
    log_ms = 60_000.0;
  }

let send_keepawake () =
  let cmd =
    Wire.press ~hold_ms:cfg.keepawake_press_ms
      ~cooldown_ms:cfg.keepawake_press_ms [ Wire.LStick ]
  in
  ignore (Effects.submit [ cmd ] : Wire.batch_done)

let rec wait_loop ~log ~target_adv ~stop_ms ~open_t_ms ~last_lease ~last_ka
    ~last_log =
  let now = Effects.now () in
  let last_lease =
    if now -. last_lease >= cfg.lease_ms then (
      Effects.renew_lease ();
      now)
    else last_lease
  in
  let last_ka =
    if now -. last_ka >= cfg.keepawake_ms then (
      send_keepawake ();
      now)
    else last_ka
  in
  let last_log =
    if now -. last_log >= cfg.log_ms then (
      let rem_s = Float.max 0.0 ((open_t_ms -. now) /. cfg.ms_per_s) in
      log
        (Printf.sprintf "Countdown: %.0fs remaining until adv=%d..." rem_s
           target_adv);
      now)
    else last_log
  in
  if now >= stop_ms then ()
  else (
    ignore
      (Effects.await ~timeout_ms:cfg.poll_ms (fun (m : Effects.measurements) ->
           m.t_ms >= stop_ms)
        : Effects.awaited);
    wait_loop ~log ~target_adv ~stop_ms ~open_t_ms ~last_lease ~last_ka
      ~last_log)

let wait_on_probes ~picture ~log ~target_adv ~stop_ms ~open_t_ms =
  let probes = Bdsp_readers.Battle_detector.probes ~picture in
  Effects.with_probes probes (fun () ->
      let now = Effects.now () in
      wait_loop ~log ~target_adv ~stop_ms ~open_t_ms ~last_lease:now
        ~last_ka:now ~last_log:now)

let log_planned_hit ~log (tcfg : Bdsp_blink_rng.Static_rng_trigger.config)
    (p : Bdsp_blink_rng.Static_rng_trigger.plan) ~now =
  let wait_s = Float.max 0.0 ((p.open_t_ms -. now) /. cfg.ms_per_s) in
  log
    (Printf.sprintf
       "Planned %s at adv=%d (%s, %s, IVs %s) — waiting %.0fs (%.1f min)..."
       tcfg.target.template.species p.hit.advances
       (Bdsp_rng.Static_encounter.shiny_name p.hit.pokemon.shiny)
       (Bdsp_rng.Static_encounter.nature_name p.hit.pokemon.nature)
       (Bdsp_rng.Static_encounter.ivs_to_string p.hit.pokemon.ivs)
       wait_s
       (wait_s /. cfg.secs_per_min))

type phase_cb =
  phase:string ->
  ?target:string ->
  ?countdowns:Static_rng_workflow.countdown list ->
  unit ->
  unit

let waiting_phase (p : Bdsp_blink_rng.Static_rng_trigger.plan) =
  Printf.sprintf "Waiting (adv=%d)" p.hit.advances

let make_countdown ~label ~wall_now_ms ~at_ms ~now :
    Static_rng_workflow.countdown =
  let remaining_ms = int_of_float (Float.max 0.0 (at_ms -. now)) in
  { label; remaining_ms; until_ms = wall_now_ms () + remaining_ms }

let encounter_est_label = "Encounter (est.)"

(* Until the final re-anchor the trigger can still move, so its countdown is an
   estimate from the first plan, shown beside the countdown to the re-anchor. *)
let emit_waiting ~wall_now_ms ~(on_phase : phase_cb) ?reanchor_at_ms
    (p : Bdsp_blink_rng.Static_rng_trigger.plan) ~now =
  let target = Static_rng_workflow.format_target p.hit in
  let encounter label =
    make_countdown ~label ~wall_now_ms ~at_ms:p.open_t_ms ~now
  in
  let countdowns =
    match reanchor_at_ms with
    | None -> [ encounter "Encounter" ]
    | Some at_ms ->
        [
          make_countdown ~label:"Re-anchor in" ~wall_now_ms ~at_ms ~now;
          encounter encounter_est_label;
        ]
  in
  on_phase ~phase:(waiting_phase p) ~target ~countdowns ()

(* The final re-anchor starts [reanchor_lead_ms] before the first plan's
   cry-dialog open: the longest seen took 160 s, so it usually ends with time
   to spare. It watches until it
   locks a tight anchor or until [reanchor_margin_ms] before the open, whichever
   comes first; at that deadline it keeps the tightest anchor seen so far. The
   margin leaves the final plan its prep advances, the clock drift the
   re-anchor removes (about 10 s in one measurement) and the hand-off guard: a re-anchor
   that watches past the open locks past the timeline start, where no model
   reaches the target. *)
let reanchor_budget_seconds (p : Bdsp_blink_rng.Static_rng_trigger.plan) =
  (p.open_t_ms -. cfg.reanchor_margin_ms -. Effects.now ()) /. cfg.ms_per_s

(* The final re-anchor's search window: from [reanchor_window] advances before
   the first anchor's estimate of the chamber advance when the re-anchor starts,
   up to the target. *)
let reanchor_bounds (anchor : Bdsp_blink_rng.In_chamber_reidentifier.anchor)
    (p : Bdsp_blink_rng.Static_rng_trigger.plan) =
  let start_ms = Float.max (Effects.now ()) anchor.anchor_time_ms in
  let at_seconds = (start_ms -. anchor.anchor_time_ms) /. cfg.ms_per_s in
  Result.map
    (fun (est_adv, _) ->
      (max cfg.search_min_floor (est_adv - cfg.reanchor_window), p.hit.advances))
    (Bdsp_blink_rng.Static_trigger_model.chamber_advances_at anchor ~at_seconds)

let emit_refining ~wall_now_ms ~(on_phase : phase_cb)
    (p : Bdsp_blink_rng.Static_rng_trigger.plan) =
  let estimate =
    make_countdown ~label:encounter_est_label ~wall_now_ms ~at_ms:p.open_t_ms
      ~now:(Effects.now ())
  in
  on_phase ~phase:"Refining 1PK anchor"
    ~target:(Static_rng_workflow.format_target p.hit)
    ~countdowns:[ estimate ] ()

(* Once the final re-anchor locks, the late refinement keeps watching its
   blinks (Final_press_plan) until shortly before the open. *)
let after_lock ~log ~wall_now_ms ~(on_phase : phase_cb) tcfg
    (p : Bdsp_blink_rng.Static_rng_trigger.plan)
    (anchor2 : Bdsp_blink_rng.In_chamber_reidentifier.anchor) watch =
  log
    (Printf.sprintf
       "Final 1PK anchor locked at adv=%d (tick=%.4fs, pk_phase=[%.2f..%.2f]s)."
       anchor2.advances_to_last_blink anchor2.fitted_tick_seconds
       anchor2.next_pokemon_blink_min_seconds
       anchor2.next_pokemon_blink_max_seconds);
  if Final_press_plan.refines tcfg then emit_refining ~wall_now_ms ~on_phase p;
  Final_press_plan.choose ~log tcfg ~first_plan:p anchor2 watch

module SRT = Bdsp_blink_rng.Static_rng_trigger

let reanchor_chamber ~picture ~log ~wall_now_ms ~(on_phase : phase_cb)
    ~reidentify_with_bounds tcfg
    (chamber : Bdsp_blink_rng.In_chamber_reidentifier.anchor) (p : SRT.plan) =
  let reanchor_stop_ms = p.open_t_ms -. cfg.reanchor_lead_ms in
  let target = Static_rng_workflow.format_target p.hit in
  let gap_adv = p.hit.advances - chamber.advances_to_last_blink in
  log
    (Printf.sprintf
       "Target adv=%d is %d advances away — waiting for final 1PK re-anchor..."
       p.hit.advances gap_adv);
  emit_waiting ~wall_now_ms ~on_phase ~reanchor_at_ms:reanchor_stop_ms p
    ~now:(Effects.now ());
  wait_on_probes ~picture ~log ~target_adv:p.hit.advances
    ~stop_ms:reanchor_stop_ms ~open_t_ms:p.open_t_ms;
  let ( let* ) = Result.bind in
  let* search_min, search_max = reanchor_bounds chamber p in
  let est =
    make_countdown ~label:encounter_est_label ~wall_now_ms ~at_ms:p.open_t_ms
      ~now:(Effects.now ())
  in
  on_phase ~phase:"Final 1PK re-anchor" ~target ~countdowns:[ est ] ();
  let timeout_seconds = reanchor_budget_seconds p in
  log
    (Printf.sprintf "Running final 1PK re-anchor in [%d..%d] for up to %.0fs..."
       search_min search_max timeout_seconds);
  let* (f : Final_press_plan.t) =
    reidentify_with_bounds ~search_min ~search_max ~timeout_seconds
      (after_lock ~log ~wall_now_ms ~on_phase tcfg p)
  in
  Ok (f.config, SRT.Chamber_1pk f.anchor, f.plan)

let maybe_reanchor ~picture ~log ~wall_now_ms ~on_phase ~reidentify_with_bounds
    tcfg anchor (p : SRT.plan) =
  match anchor with
  | SRT.Quiet_0pk _ -> Ok (tcfg, anchor, p)
  | SRT.Chamber_1pk chamber
    when p.hit.advances - chamber.advances_to_last_blink
         <= cfg.reanchor_min_advances ->
      Ok (tcfg, anchor, p)
  | SRT.Chamber_1pk chamber ->
      reanchor_chamber ~picture ~log ~wall_now_ms ~on_phase
        ~reidentify_with_bounds tcfg chamber p

let uses_timeline_walk_in (tcfg : SRT.config) = function
  | SRT.Quiet_0pk _ -> Option.is_some tcfg.target.timeline.timeline_buffer
  | SRT.Chamber_1pk _ -> false

let handoff_lead_ms tcfg anchor =
  match anchor with
  | SRT.Quiet_0pk q when uses_timeline_walk_in tcfg anchor ->
      Float.max cfg.handoff_guard_ms
        (cfg.countdown_ticks *. q.fitted_tick_seconds *. cfg.ms_per_s)
  | _ -> cfg.handoff_guard_ms

let run_final ~log ~wall_now_ms ~(on_phase : phase_cb) ~prepare_for_trigger
    ~walk_in tcfg anchor (p : SRT.plan) () =
  let now = Effects.now () in
  log_planned_hit ~log tcfg p ~now;
  emit_waiting ~wall_now_ms ~on_phase p ~now;
  let stop_ms = p.open_t_ms -. handoff_lead_ms tcfg anchor in
  wait_loop ~log ~target_adv:p.hit.advances ~stop_ms ~open_t_ms:p.open_t_ms
    ~last_lease:now ~last_ka:now ~last_log:now;
  on_phase ~phase:"Triggering"
    ~target:(Static_rng_workflow.format_target p.hit)
    ();
  log
    (Printf.sprintf "Triggering adv=%d on the %s model." p.hit.advances
       (Bdsp_blink_rng.Static_trigger_model.to_string p.model));
  let ( let* ) = Result.bind in
  let* () =
    if uses_timeline_walk_in tcfg anchor then walk_in ()
    else (
      prepare_for_trigger ();
      Ok ())
  in
  SRT.run ~log tcfg anchor

let log_reset_fallback ~log ~error (p : SRT.plan) =
  log
    (Printf.sprintf
       "No continuous confirm from this anchor (%s); waiting on the reset plan \
        for adv=%d until the final re-anchor."
       error p.hit.advances)

let far_chamber_reset ~log ~error tcfg chamber anchor =
  match SRT.plan (Final_press_plan.reset_config tcfg) anchor with
  | Ok p
    when p.hit.advances
         - chamber.Bdsp_blink_rng.In_chamber_reidentifier.advances_to_last_blink
         > cfg.reanchor_min_advances ->
      log_reset_fallback ~log ~error p;
      Ok p
  | _ -> Error error

let far_reset_plan ~log ~error tcfg anchor =
  match anchor with
  | SRT.Quiet_0pk _ -> Error error
  | SRT.Chamber_1pk chamber -> far_chamber_reset ~log ~error tcfg chamber anchor

let initial_plan ~log (tcfg : SRT.config) anchor =
  match (SRT.plan tcfg anchor, tcfg.trigger_model) with
  | Ok p, _ -> Ok p
  | Error error, Continuous -> far_reset_plan ~log ~error tcfg anchor
  | Error error, Reset -> Error error

let run ~picture ~log ~wall_now_ms ~on_phase ~prepare_for_trigger
    ?(walk_in = fun () -> Ok ()) ~reidentify_with_bounds tcfg anchor =
  let ( let* ) = Result.bind in
  let* p0 = initial_plan ~log tcfg anchor in
  log_planned_hit ~log tcfg p0 ~now:(Effects.now ());
  let* tcfg_final, anchor_final, p_final =
    maybe_reanchor ~picture ~log ~wall_now_ms ~on_phase ~reidentify_with_bounds
      tcfg anchor p0
  in
  let probes = Bdsp_readers.Battle_detector.probes ~picture in
  Effects.with_probes probes
    (run_final ~log ~wall_now_ms ~on_phase ~prepare_for_trigger ~walk_in
       tcfg_final anchor_final p_final)

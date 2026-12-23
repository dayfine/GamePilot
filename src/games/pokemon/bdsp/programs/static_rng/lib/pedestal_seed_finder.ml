module EBR = Bdsp_readers.Eye_blink_reader
module BE = Bdsp_rng.Blink_extraction
module BR = Bdsp_rng.Blink_recovery
module XS = Bdsp_rng.Xorshift128

type config = {
  picture : Wire.box;
  target : EBR.target;
  min_rolls_to_try : int;
  timeout_seconds : float;
  lease_renew_seconds : float;
}

type outcome = {
  state : XS.state;
  events : int;
  anchor_time_ms : float;
  anchor_advance : int;
  tick_seconds : float;
  elapsed_seconds : float;
}

type timing_defaults = {
  ms_per_s : float;
  poll_timeout_ms : int;
  check_period_s : float;
  min_rolls : int;
  timeout_s : float;
  lease_renew_s : float;
  keepawake_s : float;
  keepawake_press_ms : int;
  log_period_s : float;
}

let defaults =
  {
    ms_per_s = 1000.0;
    poll_timeout_ms = 1000;
    check_period_s = 1.0;
    min_rolls = 38;
    timeout_s = 600.0;
    lease_renew_s = 30.0;
    keepawake_s = 90.0;
    keepawake_press_ms = 50;
    log_period_s = 30.0;
  }

let default_config ~picture ~target =
  {
    picture;
    target;
    min_rolls_to_try = defaults.min_rolls;
    timeout_seconds = defaults.timeout_s;
    lease_renew_seconds = defaults.lease_renew_s;
  }

type watch_state = {
  start_s : float;
  mutable last_lease_s : float;
  mutable last_keepawake_s : float;
  mutable last_log_s : float;
  mutable last_check_s : float;
  mutable samples_rev : BE.match_sample list;
  mutable recovery : BR.t;
}

let now_seconds () = Effects.now () /. defaults.ms_per_s

let make_watch config start_s =
  let br_cfg =
    {
      BR.default_config with
      npcs = 1;
      min_rolls_to_try = config.min_rolls_to_try;
    }
  in
  {
    start_s;
    last_lease_s = start_s;
    last_keepawake_s = start_s;
    last_log_s = start_s;
    last_check_s = start_s;
    samples_rev = [];
    recovery = BR.start br_cfg ~watchers:1 ~now:start_s;
  }

let send_keepawake () =
  let cmd =
    Wire.press ~hold_ms:defaults.keepawake_press_ms
      ~cooldown_ms:defaults.keepawake_press_ms [ Wire.LStick ]
  in
  ignore (Effects.submit [ cmd ] : Wire.batch_done)

let maybe_renew_lease config watch now_s =
  if now_s -. watch.last_lease_s >= config.lease_renew_seconds then (
    Effects.renew_lease ();
    watch.last_lease_s <- now_s);
  if now_s -. watch.last_keepawake_s >= defaults.keepawake_s then (
    send_keepawake ();
    watch.last_keepawake_s <- now_s)

let record_frame config watch (frame : Effects.measurements) =
  match EBR.score frame config.target.id with
  | None -> ()
  | Some score ->
      let sample : BE.match_sample =
        { timestamp = frame.t_ms /. defaults.ms_per_s; score }
      in
      watch.samples_rev <- sample :: watch.samples_rev

let keep_after cutoff (s : BE.match_sample) = s.timestamp >= cutoff

let apply_discard watch = function
  | None -> ()
  | Some cutoff ->
      watch.samples_rev <- List.filter (keep_after cutoff) watch.samples_rev

let outcome_of_recovery watch now_s (r : BR.recovery) =
  {
    state = r.state;
    events = r.events;
    anchor_time_ms = r.clock.anchor_time *. defaults.ms_per_s;
    anchor_advance = r.clock.anchor_advance;
    tick_seconds = r.clock.tick_seconds;
    elapsed_seconds = now_s -. watch.start_s;
  }

let log_progress watch now_s (out : BR.outcome) =
  let elapsed = now_s -. watch.start_s in
  let ev_text =
    match out.events with
    | None -> "collecting"
    | Some n -> Printf.sprintf "%d blinks" n
  in
  match out.decision with
  | BR.Provisional { events; _ } ->
      Effects.show_log
        (Printf.sprintf
           "pedestal_seed: PROVISIONAL seed at %d blinks (%.0fs), confirming..."
           events elapsed);
      watch.last_log_s <- now_s
  | _ when now_s -. watch.last_log_s >= defaults.log_period_s ->
      Effects.show_log
        (Printf.sprintf "pedestal_seed: %.0fs elapsed (%s)" elapsed ev_text);
      watch.last_log_s <- now_s
  | _ -> ()

let try_poll watch now_s =
  let samples = List.rev watch.samples_rev in
  let next_rec, out = BR.poll watch.recovery ~now:now_s [ samples ] in
  watch.recovery <- next_rec;
  apply_discard watch out.discard_before;
  log_progress watch now_s out;
  match out.decision with
  | BR.Confirmed r -> Some (Ok (outcome_of_recovery watch now_s r))
  | BR.Gave_up reason -> Some (Error ("Pedestal_seed_finder: " ^ reason))
  | BR.Keep_collecting _ | BR.Provisional _ | BR.Changed _ | BR.Dropped -> None

let await_frame_batch config watch =
  ignore
    (Effects.await ~timeout_ms:defaults.poll_timeout_ms
       (fun (m : Effects.measurements) ->
         record_frame config watch m;
         (m.t_ms /. defaults.ms_per_s) -. watch.last_check_s
         >= defaults.check_period_s)
      : Effects.awaited)

let rec poll_and_continue config watch =
  let check_s = now_seconds () in
  if check_s -. watch.last_check_s < defaults.check_period_s then
    collect config watch
  else (
    watch.last_check_s <- check_s;
    match try_poll watch check_s with
    | Some result -> result
    | None -> collect config watch)

and collect config watch =
  let now_s = now_seconds () in
  maybe_renew_lease config watch now_s;
  if now_s -. watch.start_s >= config.timeout_seconds then
    Error
      (Printf.sprintf "Pedestal_seed_finder: timed out after %.0fs"
         config.timeout_seconds)
  else (
    await_frame_batch config watch;
    poll_and_continue config watch)

let run config =
  let probes = EBR.probes ~picture:config.picture [ config.target ] in
  Effects.with_probes probes (fun () ->
      let watch = make_watch config (now_seconds ()) in
      collect config watch)

type reid_0pk_defaults = {
  min_blinks : int;
  timeout_s : float;
  lease_s : float;
}

let reid_0pk_cfg = { min_blinks = 8; timeout_s = 120.0; lease_s = 30.0 }

let blink_intervals ~tick_s (events : BE.blink_event list) =
  let rec go acc = function
    | a :: (b :: _ as rest) ->
        let dt = b.BE.seconds -. a.seconds in
        let ticks = max 1 (int_of_float (Float.round (dt /. tick_s))) in
        go (ticks :: acc) rest
    | [ _ ] | [] -> List.rev acc
  in
  go [] events

let fit_or_default events =
  match BE.fit_tick_period events with
  | Some fit -> fit.period_seconds
  | None -> Bdsp_rng.Blink_model.npc_tick_seconds

let anchor_from_reid ~base_state ~npcs ~tick_s
    (b : Bdsp_blink_rng.In_chamber_watch.blinks)
    (res : Bdsp_rng.State_reidentifier.result) =
  let last_s = (List.nth b.events (List.length b.events - 1)).seconds in
  {
    Bdsp_blink_rng.Static_rng_trigger.base_state;
    anchor_time_ms = (b.origin +. last_s) *. defaults.ms_per_s;
    anchor_advance = res.advances_to_last_blink;
    fitted_tick_seconds = tick_s;
    npcs;
  }

let run_reid_0pk ~base_state ~npcs ~search_min ~search_max
    (b : Bdsp_blink_rng.In_chamber_watch.blinks) =
  let tick_s = fit_or_default b.events in
  let req : Bdsp_rng.State_reidentifier.request =
    {
      base_state;
      search_min;
      search_max;
      npcs;
      observation = Intervals (blink_intervals ~tick_s b.events);
    }
  in
  let res = Bdsp_rng.State_reidentifier.reidentify_advances req in
  if res.success then Some (anchor_from_reid ~base_state ~npcs ~tick_s b res)
  else None

let try_reid_0pk ~base_state ~npcs ~search_min ~search_max
    (b : Bdsp_blink_rng.In_chamber_watch.blinks) =
  if List.length b.events < reid_0pk_cfg.min_blinks then None
  else run_reid_0pk ~base_state ~npcs ~search_min ~search_max b

let check_watch ~base_state ~npcs ~search_min ~search_max watch now_s =
  if not (Bdsp_blink_rng.In_chamber_watch.due_for_check watch now_s) then None
  else
    Option.bind
      (Bdsp_blink_rng.In_chamber_watch.blinks watch)
      (try_reid_0pk ~base_state ~npcs ~search_min ~search_max)

let rec loop_reid_0pk ~base_state ~npcs ~search_min ~search_max watch =
  let now_s = Bdsp_blink_rng.In_chamber_watch.now_seconds () in
  Bdsp_blink_rng.In_chamber_watch.renew_lease_if_due watch now_s;
  let elapsed = now_s -. Bdsp_blink_rng.In_chamber_watch.start_seconds watch in
  if elapsed >= reid_0pk_cfg.timeout_s then
    Error "0PK doorway re-identification timed out"
  else (
    Bdsp_blink_rng.In_chamber_watch.await_next_frame watch;
    match check_watch ~base_state ~npcs ~search_min ~search_max watch now_s with
    | Some anchor -> Ok anchor
    | None -> loop_reid_0pk ~base_state ~npcs ~search_min ~search_max watch)

let reidentify_0pk ~picture ~target ~base_state ~npcs ~search_min ~search_max
    ~threshold =
  let probes = EBR.probes ~picture [ target ] in
  let run_watch () =
    let watch =
      Bdsp_blink_rng.In_chamber_watch.make ~target_id:target.id ~threshold
        ~lease_renew_seconds:reid_0pk_cfg.lease_s
    in
    loop_reid_0pk ~base_state ~npcs ~search_min ~search_max watch
  in
  Effects.with_probes probes run_watch

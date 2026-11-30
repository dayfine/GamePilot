module EBR = Bdsp_readers.Eye_blink_reader
module BE = Bdsp_rng.Blink_extraction
module MR = Bdsp_rng.Mixed_reidentifier
module XS = Bdsp_rng.Xorshift128
module Win = In_chamber_window

type search_bounds = {
  search_min : int;
  search_max : int;
  min_blinks : int;
  max_blinks : int;
  tick_seconds : float option;
  order_swap_tolerance : float;
  max_pk_phase_width_seconds : float option;
}

type config = {
  picture : Wire.box;
  target : EBR.target;
  base_state : XS.state;
  bounds : search_bounds;
  threshold : float;
  timeout_seconds : float;
  lease_renew_seconds : float;
}

type anchor = {
  base_state : XS.state;
  anchor_time_ms : float;
  advances_to_first_blink : int;
  advances_to_last_blink : int;
  next_pokemon_blink_min_seconds : float;
  next_pokemon_blink_max_seconds : float;
  fitted_tick_seconds : float;
  gaps : BE.frame_gap list;
}

let ms_per_s = 1000.0
let trim_extra_blinks = 4
let max_window_resets = 2

let default_bounds =
  {
    search_min = 0;
    search_max = 40_000;
    min_blinks = 8;
    max_blinks = 24;
    tick_seconds = None;
    order_swap_tolerance = MR.default_order_swap_tolerance;
    max_pk_phase_width_seconds = Some 1.0;
  }

let default_config ~picture ~target ~base_state =
  {
    picture;
    target;
    base_state;
    bounds = default_bounds;
    threshold = 0.25;
    timeout_seconds = 300.0;
    lease_renew_seconds = 30.0;
  }

type watch_state = {
  watch : In_chamber_watch.t;
  mutable resets : int;
  mutable best_anchor : anchor option;
}

let make_watch (config : config) =
  {
    watch =
      In_chamber_watch.make ~target_id:config.target.id
        ~threshold:config.threshold
        ~lease_renew_seconds:config.lease_renew_seconds;
    resets = 0;
    best_anchor = None;
  }

let anchor_of ~base_state ~origin ~last_ev_s ~gaps (res : MR.result) =
  {
    base_state;
    anchor_time_ms = (origin +. last_ev_s) *. ms_per_s;
    advances_to_first_blink = res.advances_to_first_blink;
    advances_to_last_blink = res.advances_to_last_blink;
    next_pokemon_blink_min_seconds = res.next_pokemon_blink_min_seconds;
    next_pokemon_blink_max_seconds = res.next_pokemon_blink_max_seconds;
    fitted_tick_seconds = res.fitted_tick_seconds;
    gaps;
  }

let reid_failure_error ~gaps (attempt : Win.reid_attempt) =
  let diag =
    Win.format_diagnostics ~blinks:attempt.blinks
      ~unknown_ticks:attempt.unknown_ticks ~gaps
  in
  let msg =
    Printf.sprintf "In_chamber_reidentifier: %s (%s)"
      attempt.result.failure_reason diag
  in
  `Done (Error msg)

let trim_watch watch ~cutoff_s =
  In_chamber_watch.trim watch.watch ~cutoff_s;
  watch.resets <- watch.resets + 1

let handle_no_match config watch ~origin ~gaps ~events ~count attempt =
  let trim_at =
    min config.bounds.max_blinks (config.bounds.min_blinks + trim_extra_blinks)
  in
  if count >= trim_at && watch.resets < max_window_resets then
    match Win.trim_cutoff_seconds ~origin events with
    | Some cutoff_s ->
        trim_watch watch ~cutoff_s;
        `Continue
    | None -> reid_failure_error ~gaps attempt
  else if count >= config.bounds.max_blinks then
    reid_failure_error ~gaps attempt
  else `Continue

let phase_width (a : anchor) =
  a.next_pokemon_blink_max_seconds -. a.next_pokemon_blink_min_seconds

let remember_best_anchor watch candidate =
  let replace =
    match watch.best_anchor with
    | None -> true
    | Some prev -> phase_width candidate <= phase_width prev
  in
  if replace then watch.best_anchor <- Some candidate

let phase_within_limit (config : config) anchor =
  match config.bounds.max_pk_phase_width_seconds with
  | None -> true
  | Some max_w -> phase_width anchor <= max_w

let fallback_or_error watch ~gaps attempt =
  match watch.best_anchor with
  | Some anchor -> `Done (Ok anchor)
  | None -> reid_failure_error ~gaps attempt

let handle_match (config : config) watch ~origin ~last_ev_s ~gaps ~count result
    =
  let candidate =
    anchor_of ~base_state:config.base_state ~origin ~last_ev_s ~gaps result
  in
  remember_best_anchor watch candidate;
  if phase_within_limit config candidate then `Done (Ok candidate)
  else if count >= config.bounds.max_blinks then
    `Done (Ok (Option.value watch.best_anchor ~default:candidate))
  else `Continue

let evaluate_events (config : config) watch ~origin ~gaps ~events ~count =
  let eval =
    Win.evaluate ~base_state:config.base_state
      ~search_min:config.bounds.search_min ~search_max:config.bounds.search_max
      ~min_blinks:config.bounds.min_blinks
      ~tick_seconds:config.bounds.tick_seconds
      ~order_swap_tolerance:config.bounds.order_swap_tolerance ~gaps events
  in
  match eval with
  | Win.Matched { result; last_ev_s } ->
      handle_match config watch ~origin ~last_ev_s ~gaps ~count result
  | Win.Ambiguous attempt ->
      if count >= config.bounds.max_blinks then
        fallback_or_error watch ~gaps attempt
      else `Continue
  | Win.No_match attempt -> (
      match watch.best_anchor with
      | Some anchor -> `Done (Ok anchor)
      | None ->
          handle_no_match config watch ~origin ~gaps ~events ~count attempt)

let check_samples config watch =
  match In_chamber_watch.blinks watch.watch with
  | None -> `Continue
  | Some { origin; events; gaps } ->
      let count = List.length events in
      if
        count = In_chamber_watch.last_event_count watch.watch
        || count < config.bounds.min_blinks
      then `Continue
      else (
        In_chamber_watch.set_last_event_count watch.watch count;
        evaluate_events config watch ~origin ~gaps ~events ~count)

let timeout_error config watch =
  Error
    (Printf.sprintf "In_chamber_reidentifier: timed out after %.1f s (%s)"
       config.timeout_seconds
       (In_chamber_watch.diagnostics watch.watch
          ~tick_seconds:config.bounds.tick_seconds))

let rec step_after_frame config watch =
  In_chamber_watch.drain_gaps watch.watch;
  let now_s = In_chamber_watch.now_seconds () in
  In_chamber_watch.renew_lease_if_due watch.watch now_s;
  if not (In_chamber_watch.due_for_check watch.watch now_s) then
    loop config watch
  else
    match check_samples config watch with
    | `Done outcome -> outcome
    | `Continue -> loop config watch

and loop config watch =
  let now_s = In_chamber_watch.now_seconds () in
  In_chamber_watch.renew_lease_if_due watch.watch now_s;
  In_chamber_watch.drain_gaps watch.watch;
  if
    now_s -. In_chamber_watch.start_seconds watch.watch
    >= config.timeout_seconds
  then
    match watch.best_anchor with
    | Some anchor -> Ok anchor
    | None -> timeout_error config watch
  else (
    In_chamber_watch.await_next_frame watch.watch;
    step_after_frame config watch)

let watch_then config after_lock () =
  let watch = make_watch config in
  Result.bind (loop config watch) (fun anchor -> after_lock anchor watch.watch)

let run_then config after_lock =
  match EBR.probes ~picture:config.picture [ config.target ] with
  | [] -> Error "In_chamber_reidentifier: eye ROI lies outside game picture"
  | probes -> Effects.with_probes probes (watch_then config after_lock)

let run config = run_then config (fun anchor _ -> Ok anchor)

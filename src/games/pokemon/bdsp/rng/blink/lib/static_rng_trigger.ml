module AC = Bdsp_rng.Advance_clock
module SE = Bdsp_rng.Static_encounter
module SPS = Bdsp_rng.Static_press_schedule
module ST = Bdsp_rng.Static_targets
module STL = Bdsp_rng.Static_timeline
module ICR = In_chamber_reidentifier
module STM = Static_trigger_model

type quiet_anchor = {
  base_state : Bdsp_rng.Xorshift128.state;
  anchor_time_ms : float;
  anchor_advance : int;
  fitted_tick_seconds : float;
  npcs : int;
}

type anchor = Quiet_0pk of quiet_anchor | Chamber_1pk of ICR.anchor

type search_config = {
  tsv : int;
  synchronize_nature : int option;
  min_wait_advances : int;
  max_wait_advances : int;
  max_target_advance : int option;
  accept : SE.pokemon -> bool;
}

type config = {
  target : ST.t;
  search : search_config;
  timings : SPS.timings;
  white_delay_seconds : float;
  advance_delay : int;
  opening_advances : int;
  aim_offset_ms : float;
  lease_renew_seconds : float;
  trigger_model : STM.t;
}

type plan = {
  hit : SE.hit;
  timeline_start_advance : int;
  schedule : SPS.t;
  open_t_ms : float;
  confirm_t_ms : float;
  model : STM.t;
  confirm_counts : STM.confirm_counts option;
}

type outcome = { plan : plan; batch_done : Wire.batch_done }

let ms_per_s = 1000.0
let min_prep_advances = 10
let span_extra_events = 10

let default_config ~(target : ST.t) ~accept =
  let tl = target.timeline in
  let w = tl.white_delay_seconds in
  let b = SPS.default_timings in
  let timings =
    {
      b with
      ready_seconds = b.ready_seconds +. w;
      max_wait_seconds = b.max_wait_seconds +. w;
    }
  in
  let search =
    {
      tsv = 0;
      synchronize_nature = None;
      min_wait_advances = 20;
      max_wait_advances = 3000;
      max_target_advance = None;
      accept;
    }
  in
  {
    target;
    search;
    timings;
    white_delay_seconds = w;
    advance_delay = tl.advance_delay;
    opening_advances = tl.opening_advances;
    aim_offset_ms = 0.0;
    lease_renew_seconds = 30.0;
    trigger_model = STM.Reset;
  }

let anchor_fields = function
  | Quiet_0pk q -> (q.base_state, q.anchor_advance, q.fitted_tick_seconds)
  | Chamber_1pk a ->
      (a.base_state, a.advances_to_last_blink, a.fitted_tick_seconds)

let timeline_context config anchor : STL.context =
  let _, _, tick_seconds = anchor_fields anchor in
  let tl = config.target.timeline in
  {
    npcs = tl.npcs;
    pokemon_models = tl.pokemon_models;
    white_delay_seconds = config.white_delay_seconds;
    advance_delay = config.advance_delay;
    opening_advances = config.opening_advances;
    advances_after_accept = config.target.advances_after_accept;
    tick_seconds;
  }

let max_span_for config (context : STL.context) =
  let active_s =
    Float.max 0.0
      (config.timings.max_wait_seconds -. context.white_delay_seconds)
  in
  let max_events =
    int_of_float (Float.ceil (active_s *. 2.0)) + span_extra_events
  in
  context.opening_advances + context.advance_delay
  + context.advances_after_accept + max_events

let rec find_start_for_hit config ~context ~min_start ~base_state (hit : SE.hit)
    candidate =
  let min_span =
    context.STL.opening_advances + context.advance_delay
    + context.advances_after_accept
  in
  let max_start = hit.advances - min_span in
  if candidate > max_start then None
  else
    let st = STM.state_at base_state candidate in
    match
      SPS.schedule ~trigger_kind:config.target.default_trigger ~context
        ~timings:config.timings st
    with
    | Ok sched when candidate + sched.span = hit.advances ->
        Some (candidate, sched)
    | _ ->
        find_start_for_hit config ~context ~min_start ~base_state hit
          (candidate + 1)

let schedule_for_hit config ~context ~min_start ~base_state (hit : SE.hit) =
  let earliest = max min_start (hit.advances - max_span_for config context) in
  find_start_for_hit config ~context ~min_start ~base_state hit earliest

let rec first_reachable config ~context ~min_start ~base_state = function
  | [] ->
      Error "Static_rng_trigger: no reachable target advance in search range"
  | hit :: rest -> (
      match schedule_for_hit config ~context ~min_start ~base_state hit with
      | Some (timeline_start_advance, schedule) ->
          Ok (hit, timeline_start_advance, schedule)
      | None -> first_reachable config ~context ~min_start ~base_state rest)

let open_time_clock ~anchor_time_ms ~anchor_advance ~tick_seconds ~npcs
    ~target_advance =
  let clock : AC.t =
    {
      anchor_time = anchor_time_ms /. ms_per_s;
      anchor_advance;
      tick_seconds;
      npcs;
    }
  in
  Ok (AC.middle_of_advance clock target_advance *. ms_per_s)

let compute_open_t_ms config anchor ~target_advance =
  match (anchor, config.target.default_trigger) with
  | Quiet_0pk q, _ ->
      open_time_clock ~anchor_time_ms:q.anchor_time_ms
        ~anchor_advance:q.anchor_advance ~tick_seconds:q.fitted_tick_seconds
        ~npcs:q.npcs ~target_advance
  | Chamber_1pk a, ST.Direct_no_pokemon_model ->
      open_time_clock ~anchor_time_ms:a.anchor_time_ms
        ~anchor_advance:a.advances_to_last_blink
        ~tick_seconds:a.fitted_tick_seconds ~npcs:1 ~target_advance
  | Chamber_1pk a, ST.Timeline_single_confirm ->
      STM.open_time_1pk a ~target_advance

let ( let* ) = Result.bind

let counts_for config a (p : plan) =
  let context = timeline_context config (Chamber_1pk a) in
  STM.confirm_counts ~context a ~start_advance:p.timeline_start_advance
    ~open_t_ms:p.open_t_ms ~confirm_t_ms:p.confirm_t_ms

let with_counts config anchor (p : plan) =
  match (anchor, config.target.default_trigger) with
  | Chamber_1pk a, ST.Timeline_single_confirm ->
      Result.map
        (fun c -> { p with confirm_counts = Some c })
        (counts_for config a p)
  | Quiet_0pk _, _ | Chamber_1pk _, ST.Direct_no_pokemon_model -> Ok p

let build_plan config anchor (hit, timeline_start_advance, schedule) =
  let* open_t_ms =
    compute_open_t_ms config anchor ~target_advance:timeline_start_advance
  in
  let confirm_t_ms =
    open_t_ms
    +. (schedule.SPS.confirm_seconds *. ms_per_s)
    +. config.aim_offset_ms
  in
  with_counts config anchor
    {
      hit;
      timeline_start_advance;
      schedule;
      open_t_ms;
      confirm_t_ms;
      model = STM.Reset;
      confirm_counts = None;
    }

let reset_plan config anchor hits =
  let base_state, anchor_adv, _ = anchor_fields anchor in
  let context = timeline_context config anchor in
  let min_start = anchor_adv + min_prep_advances in
  let* found = first_reachable config ~context ~min_start ~base_state hits in
  build_plan config anchor found

(* The open leads the confirm by at least the reset model's least spacing:
   the dialog's readiness, the guard and the calibration offset. *)
let open_lead_seconds config =
  config.timings.ready_seconds +. config.timings.guard_seconds
  +. Float.max 0.0 (config.aim_offset_ms /. ms_per_s)

let chamber_confirm_advance config (hit : SE.hit) =
  hit.advances - config.target.advances_after_chamber_confirm

let chamber_schedule config ~start (hit : SE.hit) (c : STM.chamber_confirm) =
  let offset_s = config.aim_offset_ms /. ms_per_s in
  {
    SPS.span = hit.advances - start;
    confirm_seconds = open_lead_seconds config -. offset_s;
    events_before_confirm = chamber_confirm_advance config hit - start;
    gap_margin_seconds = c.margin_seconds;
  }

let chamber_plan config (a : ICR.anchor) hit (c : STM.chamber_confirm) =
  let open_s = c.confirm_seconds -. open_lead_seconds config in
  let* start, _ = STM.chamber_advances_at a ~at_seconds:open_s in
  let at_ms s = a.anchor_time_ms +. (s *. ms_per_s) in
  let schedule = chamber_schedule config ~start hit c in
  with_counts config (Chamber_1pk a)
    {
      hit;
      timeline_start_advance = start;
      schedule;
      open_t_ms = at_ms open_s;
      confirm_t_ms = at_ms c.confirm_seconds;
      model = STM.Continuous;
      confirm_counts = None;
    }

let chamber_confirm_for config (a : ICR.anchor) (hit : SE.hit) =
  let prep_s = float_of_int min_prep_advances *. a.fitted_tick_seconds in
  STM.find_chamber_confirm a
    ~advance:(hit.advances - config.target.advances_after_chamber_confirm)
    ~guard_seconds:config.timings.guard_seconds
    ~earliest_seconds:(open_lead_seconds config +. prep_s)

let rec first_chamber_reachable config a = function
  | [] ->
      Error
        "Static_rng_trigger: no target advance with a confirm gap both blink \
         phase ends agree on"
  | hit :: rest -> (
      match chamber_confirm_for config a hit with
      | Error e -> Error e
      | Ok (Some c) -> chamber_plan config a hit c
      | Ok None -> first_chamber_reachable config a rest)

let plan config anchor =
  let base_state, anchor_adv, _ = anchor_fields anchor in
  let searcher =
    SE.searcher base_state config.target.template ~tsv:config.search.tsv
      ~synchronize_nature:config.search.synchronize_nature
  in
  let min_advances = anchor_adv + config.search.min_wait_advances in
  let wait_max = anchor_adv + config.search.max_wait_advances in
  let max_advances =
    Option.fold ~none:wait_max ~some:(min wait_max)
      config.search.max_target_advance
  in
  let hits =
    SE.scan searcher ~min_advances ~max_advances ~accept:config.search.accept
  in
  match (anchor, config.trigger_model, config.target.default_trigger) with
  | Chamber_1pk a, STM.Continuous, ST.Timeline_single_confirm ->
      first_chamber_reachable config a hits
  | _ -> reset_plan config anchor hits

let execute_plan ~log config (p : plan) =
  let open_press = config.target.default_trigger = ST.Timeline_single_confirm in
  let batch_done =
    Static_trigger_press.fire ~log
      ~lease_renew_ms:(config.lease_renew_seconds *. ms_per_s)
      ~open_press ~open_t_ms:p.open_t_ms ~confirm_t_ms:p.confirm_t_ms
  in
  Ok { plan = p; batch_done }

let run ?(log = ignore) config anchor =
  Result.bind (plan config anchor) (execute_plan ~log config)

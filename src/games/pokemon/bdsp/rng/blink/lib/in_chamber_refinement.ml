module BE = Bdsp_rng.Blink_extraction
module MR = Bdsp_rng.Mixed_reidentifier
module ICR = In_chamber_reidentifier
module SRT = Static_rng_trigger
module W = In_chamber_watch
module Win = In_chamber_window

type settings = {
  window_blinks : int;
  min_blinks : int;
  settle_seconds : float;
  open_margin_ms : float;
}

let default_settings =
  {
    window_blinks = 16;
    min_blinks = 8;
    settle_seconds = 0.6;
    open_margin_ms = 3_000.0;
  }

type refined = { anchor : ICR.anchor; plan : SRT.plan; blinks : int }
type outcome = { kept : refined option; evaluations : int; matched : int }

let ms_per_s = 1000.0

let rec last_n n l =
  if List.length l <= n then l
  else match l with [] -> [] | _ :: rest -> last_n n rest

(* The blinks at least [settle_seconds] old at [now_ms]. *)
let settled settings ~now_ms (b : W.blinks) =
  let cutoff = (now_ms /. ms_per_s) -. b.origin -. settings.settle_seconds in
  List.filter (fun (e : BE.blink_event) -> e.seconds <= cutoff) b.events

let anchor_of (base : ICR.anchor) (b : W.blinks) ~last_ev_s (r : MR.result) :
    ICR.anchor =
  {
    base_state = base.base_state;
    anchor_time_ms = (b.origin +. last_ev_s) *. ms_per_s;
    advances_to_first_blink = r.advances_to_first_blink;
    advances_to_last_blink = r.advances_to_last_blink;
    next_pokemon_blink_min_seconds = r.next_pokemon_blink_min_seconds;
    next_pokemon_blink_max_seconds = r.next_pokemon_blink_max_seconds;
    fitted_tick_seconds = r.fitted_tick_seconds;
    gaps = b.gaps;
  }

let reidentify settings ~(base : ICR.anchor) ~target (b : W.blinks) window =
  match
    Win.evaluate ~base_state:base.base_state
      ~search_min:base.advances_to_first_blink ~search_max:target
      ~min_blinks:settings.min_blinks ~tick_seconds:None
      ~order_swap_tolerance:MR.default_order_swap_tolerance ~gaps:b.gaps window
  with
  | Win.Matched { result; last_ev_s } ->
      Some (anchor_of base b ~last_ev_s result)
  | Win.Ambiguous _ | Win.No_match _ -> None

(* The plan is searched at the target alone: from a later anchor the target
   may lie inside the search's least wait, and an earlier hit the plan would
   pick first is not the one the press is aimed at. *)
let target_only (tcfg : SRT.config) (anchor : ICR.anchor) ~target =
  {
    tcfg with
    trigger_model = Continuous;
    search =
      {
        tcfg.search with
        min_wait_advances = max 0 (target - anchor.advances_to_last_blink);
        max_target_advance = Some target;
      };
  }

let continuous_plan settings tcfg ~target ~now_ms anchor =
  match SRT.plan (target_only tcfg anchor ~target) anchor with
  | Ok (p : SRT.plan)
    when p.hit.advances = target
         && p.open_t_ms >= now_ms +. settings.open_margin_ms ->
      Some p
  | Ok _ | Error _ -> None

let window_of settings ~now_ms b =
  last_n settings.window_blinks (settled settings ~now_ms b)

(* Blinks are a player tick (about 1 s) apart, so one within this of the
   locked anchor's last blink is that blink, its time re-read from more frames.
*)
let same_blink_ms = 300.0

(* A window worth re-identifying: enough blinks, the latest one after the
   locked anchor's (the lock already used the ones before). *)
let fresh settings ~(base : ICR.anchor) (b : W.blinks) window =
  match List.rev window with
  | [] -> false
  | (last : BE.blink_event) :: _ ->
      List.length window >= settings.min_blinks
      && (b.origin +. last.seconds) *. ms_per_s
         > base.anchor_time_ms +. same_blink_ms

let with_plan settings tcfg ~target ~now_ms window anchor =
  Option.map
    (fun plan -> { anchor; plan; blinks = List.length window })
    (continuous_plan settings tcfg ~target ~now_ms anchor)

let refine_with settings tcfg ~base ~target ~now_ms b window =
  Option.bind
    (reidentify settings ~base ~target b window)
    (with_plan settings tcfg ~target ~now_ms window)

let refine_once settings tcfg ~base ~target ~now_ms b =
  let window = window_of settings ~now_ms b in
  if fresh settings ~base b window then
    refine_with settings tcfg ~base ~target ~now_ms b window
  else None

let log_kept ~log ~now_ms (r : refined) =
  let a = r.anchor in
  log
    (Printf.sprintf
       "Refined 1PK anchor: adv=%d..%d from %d blinks (tick=%.4fs, \
        pk_phase=[%.2f..%.2f]s); continuous plan adv=%d open in %.1fs, confirm \
        at %.1fms."
       a.advances_to_first_blink a.advances_to_last_blink r.blinks
       a.fitted_tick_seconds a.next_pokemon_blink_min_seconds
       a.next_pokemon_blink_max_seconds r.plan.hit.advances
       ((r.plan.open_t_ms -. now_ms) /. ms_per_s)
       r.plan.confirm_t_ms)

(* The loop's state: what was kept and counted, and how many settled blinks
   the last refinement saw (a refinement runs only on a new one). *)
type state = { outcome : outcome; seen : int }

type run_ctx = {
  log : string -> unit;
  settings : settings;
  tcfg : SRT.config;
  watch : W.t;
  base : ICR.anchor;
  target : int;
  open_ms : float;
}

let stop_ms ctx st =
  let open_ms =
    match st.outcome.kept with
    | Some r -> r.plan.open_t_ms
    | None -> ctx.open_ms
  in
  open_ms -. ctx.settings.open_margin_ms

let evaluate ctx (o : outcome) ~now_ms b window =
  let anchor =
    reidentify ctx.settings ~base:ctx.base ~target:ctx.target b window
  in
  let refined =
    Option.bind anchor
      (with_plan ctx.settings ctx.tcfg ~target:ctx.target ~now_ms window)
  in
  Option.iter (log_kept ~log:ctx.log ~now_ms) refined;
  {
    kept = (match refined with Some _ -> refined | None -> o.kept);
    evaluations = o.evaluations + 1;
    matched = o.matched + Bool.to_int (Option.is_some anchor);
  }

let check ctx st =
  let now_ms = Effects.now () in
  match W.blinks ctx.watch with
  | None -> st
  | Some b ->
      let settled_count = List.length (settled ctx.settings ~now_ms b) in
      let window = window_of ctx.settings ~now_ms b in
      if
        settled_count = st.seen
        || not (fresh ctx.settings ~base:ctx.base b window)
      then st
      else
        {
          outcome = evaluate ctx st.outcome ~now_ms b window;
          seen = settled_count;
        }

let step_after_frame ctx st =
  W.drain_gaps ctx.watch;
  let now_s = W.now_seconds () in
  W.renew_lease_if_due ctx.watch now_s;
  if W.due_for_check ctx.watch now_s then check ctx st else st

let rec loop ctx st =
  let now_s = W.now_seconds () in
  W.renew_lease_if_due ctx.watch now_s;
  W.drain_gaps ctx.watch;
  if now_s *. ms_per_s >= stop_ms ctx st then st.outcome
  else (
    W.await_next_frame ctx.watch;
    loop ctx (step_after_frame ctx st))

let run ~log settings tcfg watch ~base ~target ~open_ms =
  let ctx = { log; settings; tcfg; watch; base; target; open_ms } in
  let outcome = { kept = None; evaluations = 0; matched = 0 } in
  loop ctx { outcome; seen = 0 }

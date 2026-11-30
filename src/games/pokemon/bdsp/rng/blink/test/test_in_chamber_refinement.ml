(* The late refinement on a synthetic 1PK chamber (Synthetic_1pk): the
   re-identifier locks an anchor, and on the same subscription the refinement
   keeps watching, re-identifies on the latest blinks and keeps a continuous
   plan for the target, stopping 3 s before that plan's open. The refined
   anchor is a true player blink, and its confirm lands where the chamber's
   own timeline puts the target's encounter.

   The world (seed, tick, the Pokemon's first blink at 5.4 s) is one where it
   does: a continuous plan checks only the two ends of the blink-phase window,
   and a phase between them can swap a Pokemon blink with a player tick and put
   the confirm on another advance (4.3 s here lands one late; design doc
   §10.3). How often refinement hits is the study's simulation's question
   (dev/bdsp_rng_sim), not this test's. *)

module ST = Bdsp_rng.Static_targets
module STL = Bdsp_rng.Static_timeline
module XS = Bdsp_rng.Xorshift128
module ICR = Bdsp_blink_rng.In_chamber_reidentifier
module SRT = Bdsp_blink_rng.Static_rng_trigger
module Refine = Bdsp_blink_rng.In_chamber_refinement

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let check label ok = if not ok then fail label
let full_pic : Wire.box = { x = 0.0; y = 0.0; w = 1.0; h = 1.0 }

let player_target : Bdsp_readers.Eye_blink_reader.target =
  {
    id = Synthetic_1pk.player_probe_id;
    box = { x = 0.45; y = 0.40; w = 0.05; h = 0.05 };
    template = "player_eye_hash";
  }

let base_state : XS.state =
  { s0 = 0x1122_3344; s1 = 0x5566_7788; s2 = 0x99aa_bbcc; s3 = 0xddee_ff01 }

let start_advance = 2400
let true_period = 1.0197
let first_pk_s = 5.4
let origin_t_ms = 5000.0
let kyogre = Option.get (ST.find "kyogre")

(* Continuous, any Kyogre, at least 150 advances after the anchor (the confirm about 60
   after it), so the
   refinement has about a minute of blinks to watch. *)
let tcfg : SRT.config =
  let base = SRT.default_config ~target:kyogre ~accept:(fun _ -> true) in
  {
    base with
    search =
      { base.search with min_wait_advances = 150; max_wait_advances = 400 };
    trigger_model = Continuous;
  }

let reid_cfg =
  {
    (ICR.default_config ~picture:full_pic ~target:player_target ~base_state) with
    bounds =
      {
        ICR.default_bounds with
        search_min = 0;
        search_max = 10_000;
        min_blinks = 10;
        max_blinks = 18;
      };
  }

(* The chamber's own timeline, as Synthetic_1pk drew it. *)
let truth =
  let rng = XS.create base_state in
  XS.advance rng start_advance;
  STL.simulate_from_phase (XS.state rng) ~tick_seconds:true_period
    ~first_player_tick_seconds:0.0 ~first_pokemon_blink_seconds:first_pk_s
    ~duration_seconds:200.0
  |> Result.get_ok

(* The advance the chamber consumes next at daemon time [t_ms]. *)
let true_advance_at t_ms =
  let t_s = (t_ms -. origin_t_ms) /. 1000.0 in
  match List.find_opt (fun (e : STL.event) -> e.time_seconds >= t_s) truth with
  | Some e -> start_advance + e.advance
  | None -> fail "confirm past the synthetic chamber"

let is_player_blink adv =
  List.exists
    (fun (e : STL.event) ->
      start_advance + e.advance = adv
      && e.actor = STL.Npc 0
      && Bdsp_rng.Blink_model.npc_blinks e.roll)
    truth

type watched = {
  locked : ICR.anchor;
  aim : SRT.plan;
  outcome : Refine.outcome;
  ended_ms : float;
}

let refine_after_lock logs locked watch =
  Result.map
    (fun (aim : SRT.plan) ->
      let outcome =
        Refine.run
          ~log:(fun l -> logs := l :: !logs)
          Refine.default_settings tcfg watch ~base:locked
          ~target:aim.hit.advances ~open_ms:aim.open_t_ms
      in
      { locked; aim; outcome; ended_ms = Effects.now () })
    (SRT.plan tcfg locked)

let () =
  let frames, _, _ =
    Synthetic_1pk.synthesize_1pk_frames ~base_state ~start_advance ~true_period
      ~first_pk_s ~origin_t_ms
  in
  let logs = ref [] in
  let result, stats =
    Synthetic_1pk.run_with_frames ~frames ~injected_gaps:[]
      ~start_t_ms:origin_t_ms (fun () ->
        ICR.run_then reid_cfg (refine_after_lock logs))
  in
  let w = match result with Ok w -> w | Error e -> fail e in
  let r =
    match w.outcome.kept with Some r -> r | None -> fail "no refinement kept"
  in
  check "refinements tried and matched"
    (w.outcome.evaluations >= 1 && w.outcome.matched >= 1);
  check "every refinement kept is logged"
    (List.length !logs >= 1
    && List.for_all
         (String.starts_with ~prefix:"Refined 1PK anchor: adv=")
         !logs);
  check "refined after the lock, on the latest blinks"
    (r.anchor.anchor_time_ms > w.locked.anchor_time_ms
    && r.anchor.advances_to_last_blink > w.locked.advances_to_last_blink
    && r.blinks <= Refine.default_settings.window_blinks
    && r.blinks >= Refine.default_settings.min_blinks);
  check "refined anchor is a true player blink"
    (is_player_blink r.anchor.advances_to_last_blink);
  check "refined plan keeps the target"
    (r.plan.hit.advances = w.aim.hit.advances && r.plan.model = Continuous);
  check "refined confirm lands on the target's chamber advance"
    (true_advance_at r.plan.confirm_t_ms
    = r.plan.hit.advances - kyogre.advances_after_chamber_confirm);
  let stop_ms = r.plan.open_t_ms -. Refine.default_settings.open_margin_ms in
  check "watch stops 3 s before the kept open"
    (w.ended_ms >= stop_ms && w.ended_ms < stop_ms +. 100.0);
  check "refinement presses nothing" (stats.actions = []);
  check "refinement keeps renewing the lease" (stats.renew_lease_calls >= 2);
  print_endline "OK"

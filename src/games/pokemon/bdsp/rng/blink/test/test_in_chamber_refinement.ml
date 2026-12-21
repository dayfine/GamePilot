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
open OUnit2
open Matchers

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
  List.find_map
    (fun (e : STL.event) ->
      if e.time_seconds >= t_s then Some (start_advance + e.advance) else None)
    truth

(* The chamber's event at advance [adv]. *)
let true_event adv =
  List.find_opt (fun (e : STL.event) -> start_advance + e.advance = adv) truth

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
    (SRT.plan tcfg (SRT.Chamber_1pk locked))

type run = {
  watched : watched;
  kept : Refine.refined;
  logs : string list;
  stats : Synthetic_1pk.script_stats;
}

(* The chamber played once: lock, then refine on the same subscription. *)
let run =
  lazy
    (let frames, _, _ =
       Synthetic_1pk.synthesize_1pk_frames ~base_state ~start_advance
         ~true_period ~first_pk_s ~origin_t_ms
     in
     let logs = ref [] in
     let result, stats =
       Synthetic_1pk.run_with_frames ~frames ~injected_gaps:[]
         ~start_t_ms:origin_t_ms (fun () ->
           ICR.run_then reid_cfg (refine_after_lock logs))
     in
     let watched =
       match result with Ok w -> w | Error e -> assert_failure e
     in
     let kept =
       match watched.outcome.kept with
       | Some r -> r
       | None -> assert_failure "no refinement kept"
     in
     { watched; kept; logs = !logs; stats })

let int = equal_to ~printer:string_of_int
let defaults = Refine.default_settings

let counts _ =
  let { watched; _ } = Lazy.force run in
  assert_that watched.outcome.evaluations (ge (module Int_ord) 1);
  assert_that watched.outcome.matched (ge (module Int_ord) 1)

let logs_each_kept _ =
  let { logs; _ } = Lazy.force run in
  assert_that logs (not_ is_empty);
  assert_that logs (each (contains_substring "Refined 1PK anchor: adv="))

let after_the_lock _ =
  let { watched; kept; _ } = Lazy.force run in
  assert_that kept.anchor.anchor_time_ms
    (gt (module Float_ord) watched.locked.anchor_time_ms);
  assert_that kept.anchor.advances_to_last_blink
    (gt (module Int_ord) watched.locked.advances_to_last_blink)

let on_the_latest_blinks _ =
  let { kept; _ } = Lazy.force run in
  assert_that kept.blinks
    (is_between
       (module Int_ord)
       ~low:defaults.min_blinks ~high:defaults.window_blinks)

let on_a_true_blink _ =
  let { kept; _ } = Lazy.force run in
  assert_that
    (true_event kept.anchor.advances_to_last_blink)
    (is_some_and (fun (e : STL.event) ->
         assert_that e.actor (equal_to (STL.Npc 0));
         assert_that (Bdsp_rng.Blink_model.npc_blinks e.roll) (equal_to true)))

let keeps_the_target _ =
  let { watched; kept; _ } = Lazy.force run in
  assert_that kept.plan.hit.advances (int watched.aim.hit.advances)

let on_the_continuous_model _ =
  let { kept; _ } = Lazy.force run in
  assert_that kept.plan.model
    (equal_to ~printer:Bdsp_blink_rng.Static_trigger_model.to_string Continuous)

let lands_on_the_target _ =
  let { kept; _ } = Lazy.force run in
  assert_that
    (true_advance_at kept.plan.confirm_t_ms)
    (is_some_and
       (int (kept.plan.hit.advances - kyogre.advances_after_chamber_confirm)))

(* The watch stops on the first frame 3 s or less before the kept open. *)
let frame_slack_ms = 100.0

let stops_before_the_open _ =
  let { watched; kept; _ } = Lazy.force run in
  let stop_ms = kept.plan.open_t_ms -. defaults.open_margin_ms in
  assert_that watched.ended_ms
    (all_of
       [
         ge (module Float_ord) stop_ms;
         lt (module Float_ord) (stop_ms +. frame_slack_ms);
       ])

let presses_nothing _ =
  let { stats; _ } = Lazy.force run in
  assert_that stats.actions is_empty

let renews_the_lease _ =
  let { stats; _ } = Lazy.force run in
  assert_that stats.renew_lease_calls (ge (module Int_ord) 2)

let () =
  run_test_tt_main
    ("late 1PK refinement on a synthetic chamber"
    >::: [
           "tries and matches refinements" >:: counts;
           "logs every refinement kept" >:: logs_each_kept;
           "refines after the lock" >:: after_the_lock;
           "re-identifies on the latest blinks" >:: on_the_latest_blinks;
           "refined anchor is a true player blink" >:: on_a_true_blink;
           "keeps the target" >:: keeps_the_target;
           "plans on the continuous model" >:: on_the_continuous_model;
           "confirm lands on the target's chamber advance"
           >:: lands_on_the_target;
           "stops 3 s before the kept open" >:: stops_before_the_open;
           "presses nothing" >:: presses_nothing;
           "keeps renewing the lease" >:: renews_the_lease;
         ])

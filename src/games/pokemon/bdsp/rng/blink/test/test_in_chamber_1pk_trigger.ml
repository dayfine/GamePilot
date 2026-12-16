(* Tests in-chamber single-Pokemon blink RNG trigger timing and advance prediction. *)

module EBR = Bdsp_readers.Eye_blink_reader
module BM = Bdsp_rng.Blink_model
module SE = Bdsp_rng.Static_encounter
module ST = Bdsp_rng.Static_targets
module STL = Bdsp_rng.Static_timeline
module XS = Bdsp_rng.Xorshift128
module ICR = Bdsp_blink_rng.In_chamber_reidentifier
module SRT = Bdsp_blink_rng.Static_rng_trigger

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let assert_true label cond = if not cond then fail label

let assert_float_near label ~eps ~got ~want =
  if Float.abs (got -. want) > eps then fail label

let full_pic : Wire.box = { x = 0.0; y = 0.0; w = 1.0; h = 1.0 }
let player_probe_id = Synthetic_1pk.player_probe_id

let player_target : EBR.target =
  {
    id = player_probe_id;
    box = { x = 0.45; y = 0.40; w = 0.05; h = 0.05 };
    template = "player_eye_hash";
  }

open Synthetic_1pk

let is_press_a = function
  | [ Wire.Press { buttons = [ Wire.A ]; _ } ] -> true
  | _ -> false

let test_end_to_end_legendary ~target_id ~base_state ~start_advance ~true_period
    ~first_pk_s =
  let target =
    match ST.find target_id with
    | Some t -> t
    | None -> fail ("missing target " ^ target_id)
  in
  let origin_t_ms = 5000.0 in
  let frames, player_blinks, injected_gap =
    synthesize_1pk_frames ~base_state ~start_advance ~true_period ~first_pk_s
      ~origin_t_ms
  in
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
  in
  let anchor_res, reid_stats =
    run_with_frames ~frames ~injected_gaps:[ injected_gap ]
      ~start_t_ms:origin_t_ms (fun () -> ICR.run reid_cfg)
  in
  let anchor =
    match anchor_res with
    | Ok a -> a
    | Error msg -> fail (target_id ^ " 1PK re-ID failed: " ^ msg)
  in
  let expected_first = start_advance + (List.hd player_blinks).advance in
  assert_true
    (target_id ^ " locked exact first advance")
    (anchor.advances_to_first_blink = expected_first);
  assert_true
    (target_id ^ " locked exact last advance (> first)")
    (anchor.advances_to_last_blink > anchor.advances_to_first_blink);
  assert_true
    (target_id ^ " re-ID sent zero button presses")
    (reid_stats.actions = []);
  assert_true
    (target_id ^ " re-ID renewed lease during watch")
    (reid_stats.renew_lease_calls >= 1);
  assert_true
    (target_id ^ " re-ID recorded injected gap")
    (List.length anchor.gaps >= 1);

  (* Now trigger the shiny encounter from the locked 1PK anchor. *)
  let trig_cfg =
    {
      (SRT.default_config ~target ~accept:(fun p -> p.SE.shiny <> SE.Not_shiny)) with
      search =
        {
          tsv = 0;
          synchronize_nature = None;
          min_wait_advances = 200;
          max_wait_advances = 12_000;
          max_target_advance = None;
          accept = (fun p -> p.SE.shiny <> SE.Not_shiny);
        };
    }
  in
  let expected_plan =
    match SRT.plan trig_cfg (SRT.Chamber_1pk anchor) with
    | Ok p -> p
    | Error msg -> fail (target_id ^ " plan failed: " ^ msg)
  in
  let trig_res, trig_stats =
    run_with_frames ~frames:[||] ~injected_gaps:[]
      ~start_t_ms:anchor.anchor_time_ms (fun () ->
        SRT.run trig_cfg (SRT.Chamber_1pk anchor))
  in
  match trig_res with
  | Error msg -> fail (target_id ^ " trigger failed: " ^ msg)
  | Ok out -> (
      let gen_rng = XS.create base_state in
      XS.advance gen_rng out.plan.hit.advances;
      let generated =
        SE.generate (XS.state gen_rng) target.template ~tsv:0
          ~synchronize_nature:None
      in
      assert_true (target_id ^ " hit is shiny") (generated.shiny <> SE.Not_shiny);
      assert_true
        (target_id ^ " span matches hit")
        (out.plan.timeline_start_advance + out.plan.schedule.span
        = out.plan.hit.advances);
      assert_true
        (target_id ^ " renewed lease during wait")
        (trig_stats.renew_lease_calls >= 2);
      match trig_stats.actions with
      | [ Submitted_at (open_ms, open_cmds); Submitted_at (t_ms, confirm_cmds) ]
        ->
          assert_true
            (target_id ^ " opened cry dialog with A")
            (is_press_a open_cmds);
          assert_float_near
            (target_id ^ " submit_at exact open_t_ms")
            ~eps:1e-6 ~got:open_ms ~want:expected_plan.open_t_ms;
          assert_true
            (target_id ^ " confirmed encounter with A")
            (is_press_a confirm_cmds);
          assert_float_near
            (target_id ^ " submit_at exact confirm_t_ms")
            ~eps:1e-6 ~got:t_ms ~want:expected_plan.confirm_t_ms
      | _ ->
          fail
            (target_id
           ^ " expected [Submit_at open_t_ms A; Submit_at confirm_t_ms A]"))

let string_contains ~sub s =
  let sub_len = String.length sub in
  let s_len = String.length s in
  let rec loop i =
    if i + sub_len > s_len then false
    else if String.sub s i sub_len = sub then true
    else loop (i + 1)
  in
  loop 0

let inject_spurious_dip frames ~origin_t_ms ~at_seconds =
  Array.map
    (fun (frame : Wire.frame) ->
      let t_s = (frame.t_ms -. origin_t_ms) /. 1000.0 in
      if Float.abs (t_s -. at_seconds) <= 0.045 then
        {
          frame with
          probes =
            [
              ( player_probe_id,
                Wire.Template_ncc { score = 0.30; x = 0.46; y = 0.41 } );
            ];
        }
      else frame)
    frames

let rec find_wide_gap = function
  | (a : STL.event) :: ((b : STL.event) :: _ as rest) ->
      if b.time_seconds -. a.time_seconds >= 1.8 then (a, b)
      else find_wide_gap rest
  | _ -> fail "no wide gap between early blinks"

let test_suffix_recovery_after_corrupted_early_blink () =
  let base_state : XS.state =
    { s0 = 0x1122_3344; s1 = 0x5566_7788; s2 = 0x99aa_bbcc; s3 = 0xddee_ff01 }
  in
  let start_advance = 2400 in
  let origin_t_ms = 5000.0 in
  let frames, player_blinks, _ =
    synthesize_1pk_frames ~base_state ~start_advance ~true_period:1.0197
      ~first_pk_s:4.3 ~origin_t_ms
  in
  let prev_ev, clean_start_ev = find_wide_gap player_blinks in
  (* Inject a spurious extra blink midway between [prev_ev] and [clean_start_ev]
     so every prefix containing the glitch has 0 candidates, while the suffix
     starting at [clean_start_ev] is clean and must lock via suffix sliding. *)
  let glitch_s = (prev_ev.time_seconds +. clean_start_ev.time_seconds) /. 2.0 in
  let corrupted_frames =
    inject_spurious_dip frames ~origin_t_ms ~at_seconds:glitch_s
  in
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
  in
  let anchor_res, _ =
    run_with_frames ~frames:corrupted_frames ~injected_gaps:[]
      ~start_t_ms:origin_t_ms (fun () -> ICR.run reid_cfg)
  in
  match anchor_res with
  | Error msg -> fail ("suffix recovery failed: " ^ msg)
  | Ok anchor ->
      let expected_first = start_advance + clean_start_ev.advance in
      assert_true "suffix recovery locked exact clean suffix first blink"
        (anchor.advances_to_first_blink = expected_first);
      assert_true "suffix recovery locked last advance > first"
        (anchor.advances_to_last_blink > anchor.advances_to_first_blink)

let test_no_match_failure_includes_diagnostics () =
  let true_state : XS.state =
    { s0 = 0x1122_3344; s1 = 0x5566_7788; s2 = 0x99aa_bbcc; s3 = 0xddee_ff01 }
  in
  let wrong_state : XS.state =
    { s0 = 0xdead_beef; s1 = 0x0123_4567; s2 = 0x89ab_cdef; s3 = 0xfeed_face }
  in
  let origin_t_ms = 5000.0 in
  let frames, _, injected_gap =
    synthesize_1pk_frames ~base_state:true_state ~start_advance:2400
      ~true_period:1.0197 ~first_pk_s:4.3 ~origin_t_ms
  in
  let reid_cfg =
    {
      (ICR.default_config ~picture:full_pic ~target:player_target
         ~base_state:wrong_state)
      with
      bounds =
        {
          ICR.default_bounds with
          search_min = 0;
          search_max = 500;
          min_blinks = 8;
          max_blinks = 10;
        };
    }
  in
  let res, _ =
    run_with_frames ~frames ~injected_gaps:[ injected_gap ]
      ~start_t_ms:origin_t_ms (fun () -> ICR.run reid_cfg)
  in
  match res with
  | Ok _ -> fail "expected genuine no-match to return Error"
  | Error msg ->
      assert_true "diagnostic includes blink count"
        (string_contains ~sub:"blinks;" msg);
      assert_true "diagnostic includes types"
        (string_contains ~sub:"types=" msg);
      assert_true "diagnostic includes intervals"
        (string_contains ~sub:"dt=[" msg && string_contains ~sub:"]s" msg);
      assert_true "diagnostic includes unknown ticks"
        (string_contains ~sub:"unknown=[" msg);
      assert_true "diagnostic includes gap count"
        (string_contains ~sub:"gaps=" msg)

let run20_base_state : XS.state =
  { s0 = 0x827e_406d; s1 = 0xc935_65fe; s2 = 0x8ebe_004d; s3 = 0x16ed_73a9 }

let run20_tick_seconds = 1.0178
let run20_reanchor_start_advance = 2233
let run20_reanchor_search_min = 1993
let run20_reanchor_search_max = 2413

let make_live_anchor ~base_state ~anchor_advance ~tick_seconds : ICR.anchor =
  let synthetic_anchor_time_ms = 5000.0 in
  let first_blink_lookback = 10 in
  let next_pk_min_s = 3.0 in
  let next_pk_max_s = 5.0 in
  {
    base_state;
    anchor_time_ms = synthetic_anchor_time_ms;
    advances_to_first_blink = anchor_advance - first_blink_lookback;
    advances_to_last_blink = anchor_advance;
    next_pokemon_blink_min_seconds = next_pk_min_s;
    next_pokemon_blink_max_seconds = next_pk_max_s;
    fitted_tick_seconds = tick_seconds;
    gaps = [];
  }

let verify_live_groudon_plan ~label ~base_state ~anchor_advance ~tick_seconds
    ~expected_advance ~expected_shiny ~expected_nature ~(expected_ivs : SE.ivs)
    =
  let target =
    match ST.find "groudon" with
    | Some t -> t
    | None -> fail (label ^ ": missing groudon target")
  in
  let anchor = make_live_anchor ~base_state ~anchor_advance ~tick_seconds in
  let trig_cfg =
    SRT.default_config ~target ~accept:(fun p -> p.SE.shiny <> SE.Not_shiny)
  in
  match SRT.plan trig_cfg (SRT.Chamber_1pk anchor) with
  | Error msg -> fail (label ^ ": plan failed: " ^ msg)
  | Ok plan ->
      let pk = plan.hit.pokemon in
      assert_true
        (label ^ ": selects expected shiny advance")
        (plan.hit.advances = expected_advance);
      assert_true
        (label ^ ": shiny type matches hardware hit")
        (pk.shiny = expected_shiny);
      assert_true
        (label ^ ": nature matches hardware hit")
        (SE.nature_name pk.nature = expected_nature);
      assert_true (label ^ ": IVs match hardware hit") (pk.ivs = expected_ivs);
      assert_true
        (label ^ ": timeline_start_advance + schedule.span = target advance")
        (plan.timeline_start_advance + plan.schedule.span = expected_advance)

let test_live_console_a_groudon_seeds () =
  (* Console A hardware-verified Shiny Groudon hit #1 (Run 16). *)
  verify_live_groudon_plan ~label:"live run 16 groudon"
    ~base_state:
      { s0 = 0xfec1_66b1; s1 = 0x3e14_e56a; s2 = 0x0433_77a7; s3 = 0xabd7_6985 }
    ~anchor_advance:468 ~tick_seconds:1.0163 ~expected_advance:1201
    ~expected_shiny:SE.Star ~expected_nature:"Lonely"
    ~expected_ivs:
      { hp = 5; attack = 25; defense = 31; spatk = 13; spdef = 31; speed = 31 };
  (* Console A hardware-verified Shiny Groudon hit #2 (Run 18). *)
  verify_live_groudon_plan ~label:"live run 18 groudon"
    ~base_state:
      { s0 = 0x481b_a548; s1 = 0xa1a5_5a05; s2 = 0x786f_602c; s3 = 0xedbf_65ca }
    ~anchor_advance:474 ~tick_seconds:1.0175 ~expected_advance:2252
    ~expected_shiny:SE.Star ~expected_nature:"Hardy"
    ~expected_ivs:
      { hp = 31; attack = 24; defense = 31; spatk = 31; spdef = 12; speed = 10 };
  (* Console A hardware-verified seed #3 (Run 20 Attempt 2). *)
  verify_live_groudon_plan ~label:"live run 20 attempt 2 groudon"
    ~base_state:run20_base_state ~anchor_advance:477
    ~tick_seconds:run20_tick_seconds ~expected_advance:2413
    ~expected_shiny:SE.Star ~expected_nature:"Calm"
    ~expected_ivs:
      { hp = 31; attack = 21; defense = 31; spatk = 2; spdef = 5; speed = 31 }

let test_live_run20_final_reanchor_suffix_recovery () =
  let origin_t_ms = 5000.0 in
  let first_pk_s = 4.3 in
  let frames, player_blinks, _ =
    synthesize_1pk_frames ~base_state:run20_base_state
      ~start_advance:run20_reanchor_start_advance
      ~true_period:run20_tick_seconds ~first_pk_s ~origin_t_ms
  in
  let prev_ev, clean_start_ev = find_wide_gap player_blinks in
  let glitch_s = (prev_ev.time_seconds +. clean_start_ev.time_seconds) /. 2.0 in
  let corrupted_frames =
    inject_spurious_dip frames ~origin_t_ms ~at_seconds:glitch_s
  in
  let reid_cfg =
    {
      (ICR.default_config ~picture:full_pic ~target:player_target
         ~base_state:run20_base_state)
      with
      bounds =
        {
          ICR.default_bounds with
          search_min = run20_reanchor_search_min;
          search_max = run20_reanchor_search_max;
          min_blinks = 10;
          max_blinks = 18;
        };
    }
  in
  let anchor_res, _ =
    run_with_frames ~frames:corrupted_frames ~injected_gaps:[]
      ~start_t_ms:origin_t_ms (fun () -> ICR.run reid_cfg)
  in
  match anchor_res with
  | Error msg -> fail ("run 20 final re-anchor suffix recovery failed: " ^ msg)
  | Ok anchor ->
      let expected_first =
        run20_reanchor_start_advance + clean_start_ev.advance
      in
      assert_true "run 20 suffix recovery locked exact clean suffix first blink"
        (anchor.advances_to_first_blink = expected_first);
      assert_true "run 20 suffix recovery locked last advance > first"
        (anchor.advances_to_last_blink > anchor.advances_to_first_blink);
      assert_true "run 20 suffix recovery stayed within final re-anchor window"
        (anchor.advances_to_last_blink <= run20_reanchor_search_max)

let anchor_phase_width (a : ICR.anchor) =
  a.next_pokemon_blink_max_seconds -. a.next_pokemon_blink_min_seconds

let test_pk_phase_width_tightening_and_fallbacks () =
  let base_state : XS.state =
    { s0 = 0x2468_ace0; s1 = 0x1357_9bdf; s2 = 0xfedc_ba98; s3 = 0x7654_3210 }
  in
  let start_advance = 3100 in
  let origin_t_ms = 5000.0 in
  let frames, player_blinks, _ =
    synthesize_1pk_frames ~base_state ~start_advance ~true_period:1.0170
      ~first_pk_s:10.5 ~origin_t_ms
  in
  let make_cfg ~max_blinks ~max_pk_phase_width_seconds ~timeout_seconds =
    {
      (ICR.default_config ~picture:full_pic ~target:player_target ~base_state) with
      timeout_seconds;
      bounds =
        {
          ICR.default_bounds with
          search_min = 2700;
          search_max = 3500;
          min_blinks = 6;
          max_blinks;
          max_pk_phase_width_seconds;
        };
    }
  in
  let run_cfg ~frames cfg =
    match
      run_with_frames ~frames ~injected_gaps:[] ~start_t_ms:origin_t_ms
        (fun () -> ICR.run cfg)
    with
    | Ok anchor, _ -> anchor
    | Error msg, _ -> fail ("pk_phase test unexpectedly failed: " ^ msg)
  in
  let immediate =
    run_cfg ~frames
      (make_cfg ~max_blinks:24 ~max_pk_phase_width_seconds:None
         ~timeout_seconds:300.0)
  in
  let immediate_width = anchor_phase_width immediate in
  assert_true
    (Printf.sprintf "immediate lock (None) has wide pk_phase > 1.0s (got %.3fs)"
       immediate_width)
    (immediate_width > 1.0);
  let tightened =
    run_cfg ~frames
      (make_cfg ~max_blinks:24 ~max_pk_phase_width_seconds:(Some 1.0)
         ~timeout_seconds:300.0)
  in
  let tightened_width = anchor_phase_width tightened in
  assert_true
    (Printf.sprintf
       "max_pk_phase_width_seconds=Some 1.0 kept collecting past immediate lock")
    (tightened.advances_to_last_blink > immediate.advances_to_last_blink);
  assert_true
    (Printf.sprintf "tightened lock has pk_phase <= 1.0s (got %.3fs)"
       tightened_width)
    (tightened_width <= 1.0);
  assert_true "tightened lock preserves exact first advance"
    (tightened.advances_to_first_blink = immediate.advances_to_first_blink);
  (* Falling back at max_blinks when threshold is unreachable never fails. *)
  let at_max =
    run_cfg ~frames
      (make_cfg ~max_blinks:11 ~max_pk_phase_width_seconds:(Some 0.001)
         ~timeout_seconds:300.0)
  in
  assert_true "max_blinks fallback advances past immediate lock"
    (at_max.advances_to_last_blink >= immediate.advances_to_last_blink);
  assert_true "max_blinks fallback keeps phase width <= immediate lock"
    (anchor_phase_width at_max <= immediate_width +. 1e-9);
  (* Falling back on timeout after a unique match never turns a lock into Error. *)
  let immediate_elapsed_s =
    (immediate.anchor_time_ms -. origin_t_ms) /. 1000.0
  in
  let on_timeout =
    run_cfg ~frames
      (make_cfg ~max_blinks:24 ~max_pk_phase_width_seconds:(Some 0.001)
         ~timeout_seconds:(immediate_elapsed_s +. 2.0))
  in
  assert_true "timeout fallback returns tightest unique anchor"
    (on_timeout.advances_to_first_blink = immediate.advances_to_first_blink
    && anchor_phase_width on_timeout <= immediate_width +. 1e-9);
  (* Falling back on a later glitched blink (0 candidates) preserves best anchor. *)
  let after_immediate_ev =
    List.find
      (fun (ev : STL.event) ->
        start_advance + ev.advance > immediate.advances_to_last_blink)
      player_blinks
  in
  let glitched_frames =
    inject_spurious_dip frames ~origin_t_ms
      ~at_seconds:(after_immediate_ev.time_seconds +. 0.5)
  in
  let on_glitch =
    run_cfg ~frames:glitched_frames
      (make_cfg ~max_blinks:24 ~max_pk_phase_width_seconds:(Some 0.001)
         ~timeout_seconds:300.0)
  in
  assert_true "post-lock glitch fallback preserves unique anchor"
    (on_glitch.advances_to_first_blink = immediate.advances_to_first_blink
    && anchor_phase_width on_glitch <= immediate_width +. 1e-9)

let () =
  test_end_to_end_legendary ~target_id:"kyogre"
    ~base_state:
      { s0 = 0x1122_3344; s1 = 0x5566_7788; s2 = 0x99aa_bbcc; s3 = 0xddee_ff01 }
    ~start_advance:2400 ~true_period:1.0197 ~first_pk_s:4.3;
  test_end_to_end_legendary ~target_id:"groudon"
    ~base_state:
      { s0 = 0x2468_ace0; s1 = 0x1357_9bdf; s2 = 0xfedc_ba98; s3 = 0x7654_3210 }
    ~start_advance:3100 ~true_period:1.0170 ~first_pk_s:6.1;
  test_suffix_recovery_after_corrupted_early_blink ();
  test_no_match_failure_includes_diagnostics ();
  test_live_console_a_groudon_seeds ();
  test_live_run20_final_reanchor_suffix_recovery ();
  test_pk_phase_width_tightening_and_fallbacks ();
  print_endline "OK"

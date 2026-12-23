(* Unit tests for Sv_walk.Ground_centering: deadband silence, single-frame
   spike damping, left/right hazard steering capped at 20 deg, hysteresis hold
   and release, hard clamp against turning into a hazard, and dark-frame
   preservation. *)
open OUnit2
open Matchers
module Gc = Sv_walk.Ground_centering

let mk ?(lh = false) ?(rh = false) ?(anchor = 0.01) left_walkable
    center_walkable right_walkable : Gc.reading =
  {
    left_walkable;
    center_walkable;
    right_walkable;
    left_hazard = lh;
    right_hazard = rh;
    player_anchor = anchor;
  }

let test_balanced_deadband_silent _ =
  let st, d1 = Gc.step Gc.initial (mk 0.80 0.90 0.82) in
  assert_that d1 (equal_to ~printer:string_of_float 0.);
  let _, d2 = Gc.step st (mk 0.78 0.88 0.95) in
  assert_that d2 (equal_to ~printer:string_of_float 0.)

let test_single_transient_spike_damped _ =
  (* One startup frame with bal = +0.28 gets damped by EMA to +0.126 < 0.145. *)
  let st, d1 = Gc.step Gc.initial (mk 0.56 0.75 1.00) in
  assert_that d1 (equal_to ~printer:string_of_float 0.);
  let _, d2 = Gc.step st (mk 0.80 0.85 0.95) in
  assert_that d2 (equal_to ~printer:string_of_float 0.)

let test_left_wall_steers_right_capped_20 _ =
  let rec loop st n =
    let next, deg = Gc.step st (mk ~lh:true 0.05 0.40 0.95) in
    assert_that deg (gt (module Float_ord) 0.);
    assert_that deg (le (module Float_ord) 20.);
    if n <= 1 then deg else loop next (n - 1)
  in
  let final_deg = loop Gc.initial 12 in
  assert_that final_deg (equal_to ~printer:string_of_float 20.)

let test_right_wall_steers_left_capped_20 _ =
  let rec loop st n =
    let next, deg = Gc.step st (mk ~rh:true 0.95 0.40 0.05) in
    assert_that deg (lt (module Float_ord) 0.);
    assert_that deg (ge (module Float_ord) (-20.));
    if n <= 1 then deg else loop next (n - 1)
  in
  let final_deg = loop Gc.initial 12 in
  assert_that final_deg (equal_to ~printer:string_of_float (-20.))

let test_hysteresis_hold_and_release _ =
  (* Engage with sustained asymmetry (bal = +0.35). *)
  let st1, _ = Gc.step Gc.initial (mk 0.45 0.70 0.95) in
  let st2, d_engaged = Gc.step st1 (mk 0.45 0.70 0.95) in
  assert_that d_engaged (gt (module Float_ord) 0.);
  (* Mid-band reading (bal = +0.12, between exit=0.115 and enter=0.145) holds. *)
  let st3, d_hold = Gc.step st2 (mk 0.75 0.85 0.95) in
  assert_that d_hold (gt (module Float_ord) 0.);
  (* Balanced readings pull EMA below exit=0.115 and release back to 0. *)
  let st4, _ = Gc.step st3 (mk 0.85 0.90 0.85) in
  let _, d_rel = Gc.step st4 (mk 0.85 0.90 0.85) in
  assert_that d_rel (equal_to ~printer:string_of_float 0.)

let test_hard_clamp_never_steers_into_hazard _ =
  let left_haz = mk ~lh:true 0.20 0.50 0.80 in
  let right_haz = mk ~rh:true 0.80 0.50 0.20 in
  assert_that
    (Gc.clamp_away_from_hazard left_haz (-10.))
    (equal_to ~printer:string_of_float 0.);
  assert_that
    (Gc.clamp_away_from_hazard left_haz 10.)
    (equal_to ~printer:string_of_float 10.);
  assert_that
    (Gc.clamp_away_from_hazard right_haz 10.)
    (equal_to ~printer:string_of_float 0.);
  assert_that
    (Gc.clamp_away_from_hazard right_haz (-10.))
    (equal_to ~printer:string_of_float (-10.));
  (* Even after strong negative EMA, a sudden left hazard never outputs < 0. *)
  let st1, _ = Gc.step Gc.initial (mk ~rh:true 0.95 0.50 0.10) in
  let st2, _ = Gc.step st1 (mk ~rh:true 0.95 0.50 0.10) in
  let _, deg = Gc.step st2 left_haz in
  assert_that deg (ge (module Float_ord) 0.)

let test_dark_frame_preserves_state _ =
  let st1, _ = Gc.step Gc.initial (mk 0.40 0.70 0.95) in
  let st2, d_dark = Gc.step st1 (mk 0.0 0.0 0.0) in
  assert_that d_dark (equal_to ~printer:string_of_float 0.);
  let _, d_after = Gc.step st2 (mk 0.40 0.70 0.95) in
  assert_that d_after (gt (module Float_ord) 0.)

let test_dual_hazard_clamps_both_sides _ =
  let narrow = mk ~lh:true ~rh:true 0.15 0.60 0.15 in
  assert_that
    (Gc.clamp_away_from_hazard narrow (-10.))
    (equal_to ~printer:string_of_float 0.);
  assert_that
    (Gc.clamp_away_from_hazard narrow 10.)
    (equal_to ~printer:string_of_float 0.);
  assert_that
    (Gc.safe_dodge_deg Gc.initial narrow (-28.))
    (equal_to ~printer:string_of_float 0.)

let test_safe_dodge_redirects_away_from_cliff_asymmetry _ =
  (* Strong sustained cliff asymmetry (ema >= 0.55) redirects -28 -> +28. *)
  let ridge = mk 0.18 0.66 0.95 in
  let st1, _ = Gc.step Gc.initial ridge in
  let st2, _ = Gc.step st1 ridge in
  let st3, _ = Gc.step st2 ridge in
  assert_that
    (Gc.safe_dodge_deg st3 ridge (-28.))
    (equal_to ~printer:string_of_float 28.);
  assert_that
    (Gc.safe_dodge_deg st3 ridge 28.)
    (equal_to ~printer:string_of_float 28.);
  (* Mirror: sustained right rock wall redirects +28 right dodge to -28 left. *)
  let right_wall = mk 0.95 0.75 0.18 in
  let rs1, _ = Gc.step Gc.initial right_wall in
  let rs2, _ = Gc.step rs1 right_wall in
  let rs3, _ = Gc.step rs2 right_wall in
  assert_that
    (Gc.safe_dodge_deg rs3 right_wall 28.)
    (equal_to ~printer:string_of_float (-28.));
  (* Mild open-grass asymmetry (0.58 vs 0.99) must NOT invert a Pokemon dodge
     into the Pokemon (testing-8 Raichu regression). *)
  let open_slope = mk 0.58 0.66 0.99 in
  let os1, _ = Gc.step Gc.initial open_slope in
  let os2, _ = Gc.step os1 open_slope in
  assert_that
    (Gc.safe_dodge_deg os2 open_slope (-28.))
    (equal_to ~printer:string_of_float (-28.));
  (* Balanced ground keeps dodge direction unchanged. *)
  let open_field = mk 0.80 0.85 0.82 in
  assert_that
    (Gc.safe_dodge_deg Gc.initial open_field (-28.))
    (equal_to ~printer:string_of_float (-28.))

let test_cliff_fall_detects_sustained_anchor_loss _ =
  let missing = mk ~anchor:0. 0.5 0.5 0.5 in
  let present = mk ~anchor:0.008 0.5 0.5 0.5 in
  let rec apply st = function
    | [] -> st
    | r :: rest ->
        let next, _ = Gc.step st r in
        apply next rest
  in
  let st_short = apply Gc.initial (List.init 70 (fun _ -> missing)) in
  assert_that (Gc.fell st_short) (equal_to ~printer:string_of_bool false);
  let st_flicker = apply st_short (present :: List.init 8 (fun _ -> missing)) in
  assert_that (Gc.fell st_flicker) (equal_to ~printer:string_of_bool true)

let () =
  run_test_tt_main
    ("Ground_centering"
    >::: [
           "balanced_deadband_silent" >:: test_balanced_deadband_silent;
           "single_transient_spike_damped"
           >:: test_single_transient_spike_damped;
           "left_wall_steers_right_capped_20"
           >:: test_left_wall_steers_right_capped_20;
           "right_wall_steers_left_capped_20"
           >:: test_right_wall_steers_left_capped_20;
           "hysteresis_hold_and_release" >:: test_hysteresis_hold_and_release;
           "hard_clamp_never_steers_into_hazard"
           >:: test_hard_clamp_never_steers_into_hazard;
           "dark_frame_preserves_state" >:: test_dark_frame_preserves_state;
           "dual_hazard_clamps_both_sides"
           >:: test_dual_hazard_clamps_both_sides;
           "safe_dodge_redirects_away_from_cliff_asymmetry"
           >:: test_safe_dodge_redirects_away_from_cliff_asymmetry;
           "cliff_fall_detects_sustained_anchor_loss"
           >:: test_cliff_fall_detects_sustained_anchor_loss;
         ])

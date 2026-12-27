(* Unit tests for Sv_avoid.Ground_centering: deadband silence, single-frame
   spike damping, left/right hazard steering capped at 20 deg, hysteresis hold
   and release, hard clamp against turning into a hazard, and dark-frame
   preservation. *)
open OUnit2
open Matchers
module Gc = Sv_avoid.Ground_centering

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

let test_only_a_side_is_clear _ =
  let is want = equal_to ~printer:string_of_bool want in
  let clear left center right =
    Gc.only_a_side_is_clear (mk left center right)
  in
  assert_that (clear 0.9 0.44 0.1) (is true);
  assert_that (clear 0.9 0.46 0.1) (is false);
  assert_that (clear 0.46 0.2 0.05) (is true);
  assert_that (clear 0.05 0.2 0.46) (is true);
  assert_that (clear 0.44 0.2 0.44) (is false)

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
  (* Severe left wall/cliff asymmetry (|ema| >= 0.55) redirects -28 -> +28. *)
  let left_cliff = mk 0.10 0.50 0.95 in
  let rec steps st r n =
    if n <= 0 then st else steps (fst (Gc.step st r)) r (n - 1)
  in
  let st = steps Gc.initial left_cliff 5 in
  assert_that
    (Gc.safe_dodge_deg st left_cliff (-28.))
    (equal_to ~printer:string_of_float 28.);
  assert_that
    (Gc.safe_dodge_deg st left_cliff 28.)
    (equal_to ~printer:string_of_float 28.);
  (* Mirror: severe right rock wall redirects +28 right dodge to -28 left. *)
  let right_wall = mk 0.95 0.50 0.10 in
  let rs = steps Gc.initial right_wall 5 in
  assert_that
    (Gc.safe_dodge_deg rs right_wall 28.)
    (equal_to ~printer:string_of_float (-28.));
  (* Mild open-grass slope asymmetry (e.g. L=0.58, R=0.99 -> ema ~0.26) must
     NOT invert a Pokémon dodge back into the Pokémon. *)
  let mild_slope = mk 0.58 0.66 0.99 in
  let ms = steps Gc.initial mild_slope 5 in
  assert_that
    (Gc.safe_dodge_deg ms mild_slope (-28.))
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
  let st_ledge = apply Gc.initial (List.init 17 (fun _ -> missing)) in
  assert_that (Gc.fell st_ledge) (equal_to ~printer:string_of_bool false);
  let st_fall = apply st_ledge (present :: List.init 17 (fun _ -> missing)) in
  assert_that (Gc.fell st_fall) (equal_to ~printer:string_of_bool true)

let () =
  run_test_tt_main
    ("Ground_centering"
    >::: [
           "only a side is clear" >:: test_only_a_side_is_clear;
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

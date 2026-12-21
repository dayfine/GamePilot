(* Far-band readings are core.motion_flow@1 results that probe_images gave on
   frames of run 2026-12-15-99.32-area-zero-station-2-sc-rock-c-testing-8 (box
   x 0 y 0.03 w 1 h 0.3, scale 0.25, one cell, frames 100 ms apart). *)

open OUnit2
module C = Sv_readers.Yaw_compass

let flow ~dx ~response ~dt_ms : Wire.Motion_flow.t =
  {
    dx;
    dy = 0.0;
    speed = Float.abs dx;
    div = 0.0;
    response;
    coherence = 1.0;
    dt_ms;
    cells = None;
  }

(* Frame 300: running while the camera follows a slow turn left. *)
let turning = flow ~dx:0.00237 ~response:0.90402 ~dt_ms:100.0

(* Frame 356: wedged against a rock, the camera still. *)
let still = flow ~dx:(-0.00007) ~response:0.85718 ~dt_ms:100.0

(* Frame 278: a one-frame glitch, the band jumps 0.135 at a weak peak. *)
let glitch = flow ~dx:0.13529 ~response:0.4173 ~dt_ms:100.0

let feed frames =
  List.fold_left
    (fun t f -> fst (C.update t f))
    (C.create C.default_config)
    frames

let test_turn_sign_and_size _ =
  let t, step = C.update (C.create C.default_config) turning in
  (match step with
  | C.Turned deg ->
      assert_bool "a left turn of about 0.19 deg" (deg < -0.15 && deg > -0.23)
  | _ -> assert_failure "frame 300 counts");
  assert_equal ~printer:string_of_float 1.0 (C.confidence t)

let test_still_frames_stay_put _ =
  let t = feed (List.init 30 (fun _ -> still)) in
  assert_bool "30 still frames move under 0.2 deg"
    (Float.abs (C.yaw_deg t) < 0.2)

let test_glitch_skipped _ =
  let t, step = C.update (C.create C.default_config) glitch in
  assert_equal C.Weak step;
  assert_equal 0.0 (C.yaw_deg t);
  assert_equal 1 (C.skipped t);
  assert_equal 0.0 (C.confidence t)

let test_jump_skipped _ =
  let strong_jump = { glitch with response = 0.9 } in
  let _, step = C.update (C.create C.default_config) strong_jump in
  assert_equal C.Jump step

let test_warm_up_not_counted _ =
  let t, step =
    C.update (C.create C.default_config) { still with dt_ms = 0.0 }
  in
  assert_equal C.Warm_up step;
  assert_equal 1.0 (C.confidence t)

let test_confidence_share _ =
  let t = feed [ turning; turning; turning; glitch ] in
  assert_equal ~printer:string_of_float 0.75 (C.confidence t)

let () =
  run_test_tt_main
    ("yaw_compass"
    >::: [
           "turn sign and size" >:: test_turn_sign_and_size;
           "still frames stay put" >:: test_still_frames_stay_put;
           "glitch skipped" >:: test_glitch_skipped;
           "jump skipped" >:: test_jump_skipped;
           "warm-up not counted" >:: test_warm_up_not_counted;
           "confidence share" >:: test_confidence_share;
         ])

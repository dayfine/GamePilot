open OUnit2
open Matchers
open Motion_flow
module WS = Wall_slide_detector

type invalid_reason = Reader.invalid_reason =
  | Missing_probe
  | Warm_up
  | Low_response
[@@deriving show]

type pause_reason = WS.pause_reason =
  | Invalid of invalid_reason
  | Slow_or_stationary
[@@deriving show]

let eps = 1e-6
let near want = float_equal ~epsilon:eps want
let probe_id = "ground_flow"

let default_cfg =
  match
    WS.config ~r_min:0.3 ~v_min:0.1 ~max_angle_error_deg:25.0
      ~startup_grace_ms:100.0 ~slide_window_ms:300.0
  with
  | Ok c -> c
  | Error msg -> failwith msg

(* Builds a frame whose optical flow corresponds to moving at [heading_deg]
   clockwise from north/up at [speed_per_s] over [dt_ms]. *)
let heading_frame ~t_ms ~heading_deg ?(speed_per_s = 0.4) ?(response = 0.9)
    ?(dt_ms = 50.0) () : Wire.frame =
  let rad = heading_deg *. Float.pi /. 180.0 in
  let dist = speed_per_s *. dt_ms /. 1000.0 in
  let dx = -.dist *. Float.sin rad in
  let dy = dist *. Float.cos rad in
  let mf : Wire.Motion_flow.t =
    {
      dx;
      dy;
      speed = dist;
      div = 0.0;
      response;
      coherence = 1.0;
      dt_ms;
      cells = None;
    }
  in
  { seq = 1; t_ms; probes = [ (probe_id, Wire.Motion_flow mf) ] }

let run_frames cfg ~expected_heading_deg frames =
  let d, rev =
    List.fold_left
      (fun (d, acc) frame ->
        let d, st = WS.update d ~probe_id frame in
        (d, st :: acc))
      (WS.create cfg ~expected_heading_deg, [])
      frames
  in
  (d, List.rev rev)

let is_grace =
  matching ~msg:"Grace"
    (function WS.Grace -> Some () | _ -> None)
    (equal_to ())

let is_aligned ~err =
  matching ~msg:"Aligned"
    (function
      | WS.Aligned { angle_error_deg; _ } -> Some angle_error_deg | _ -> None)
    (near err)

let is_drifting ~err ~sliding_ms =
  matching ~msg:"Drifting"
    (function
      | WS.Drifting { angle_error_deg; sliding_ms; _ } ->
          Some (angle_error_deg, sliding_ms)
      | _ -> None)
    (pair (near err) (near sliding_ms))

let is_paused ~reason ~sliding_ms =
  matching ~msg:"Paused"
    (function
      | WS.Paused { reason; sliding_ms } -> Some (reason, sliding_ms)
      | _ -> None)
    (pair (equal_to ~printer:show_pause_reason reason) (near sliding_ms))

let is_sliding ~err ~sliding_ms =
  matching ~msg:"Sliding"
    (function
      | WS.Sliding { angle_error_deg; sliding_ms; _ } ->
          Some (angle_error_deg, sliding_ms)
      | _ -> None)
    (pair (near err) (near sliding_ms))

let test_config_validation _ =
  assert_that
    (WS.config ~r_min:0.3 ~v_min:0.1 ~max_angle_error_deg:0.0
       ~startup_grace_ms:100.0 ~slide_window_ms:300.0)
    is_error;
  assert_that
    (WS.config ~r_min:0.3 ~v_min:0.1 ~max_angle_error_deg:180.0
       ~startup_grace_ms:100.0 ~slide_window_ms:300.0)
    is_error;
  assert_that
    (WS.config ~r_min:0.3 ~v_min:0.1 ~max_angle_error_deg:25.0
       ~startup_grace_ms:100.0 ~slide_window_ms:0.0)
    is_error

let test_sustained_slide_triggers_and_resets_when_aligned _ =
  let frames =
    [
      heading_frame ~t_ms:0.0 ~heading_deg:140.0 ();
      heading_frame ~t_ms:100.0 ~heading_deg:140.0 ();
      heading_frame ~t_ms:250.0 ~heading_deg:140.0 ();
      (* Aligned frame resets sliding_ms to 0. *)
      heading_frame ~t_ms:300.0 ~heading_deg:95.0 ();
      heading_frame ~t_ms:450.0 ~heading_deg:140.0 ();
      heading_frame ~t_ms:600.0 ~heading_deg:140.0 ();
    ]
  in
  let d, statuses = run_frames default_cfg ~expected_heading_deg:90.0 frames in
  assert_that statuses
    (elements_are
       [
         is_grace;
         is_drifting ~err:50.0 ~sliding_ms:0.0;
         is_drifting ~err:50.0 ~sliding_ms:150.0;
         is_aligned ~err:5.0;
         is_drifting ~err:50.0 ~sliding_ms:150.0;
         is_sliding ~err:50.0 ~sliding_ms:300.0;
       ]);
  assert_that (WS.sliding_ms d) (near 300.0);
  assert_that (WS.is_sliding (List.nth statuses 5)) (equal_to true)

let test_wraparound_across_zero_and_360 _ =
  let frames =
    [
      heading_frame ~t_ms:0.0 ~heading_deg:355.0 ();
      (* Expected 5 deg, actual 355 deg -> 10 deg error (aligned). *)
      heading_frame ~t_ms:100.0 ~heading_deg:355.0 ();
      (* Expected 5 deg, actual 320 deg -> 45 deg error (drifting). *)
      heading_frame ~t_ms:250.0 ~heading_deg:320.0 ();
      heading_frame ~t_ms:400.0 ~heading_deg:320.0 ();
    ]
  in
  let _, statuses = run_frames default_cfg ~expected_heading_deg:5.0 frames in
  assert_that statuses
    (elements_are
       [
         is_grace;
         is_aligned ~err:10.0;
         is_drifting ~err:45.0 ~sliding_ms:150.0;
         is_sliding ~err:45.0 ~sliding_ms:300.0;
       ])

let test_invalid_and_slow_frames_pause_without_tripping _ =
  let frames =
    [
      heading_frame ~t_ms:0.0 ~heading_deg:60.0 ();
      heading_frame ~t_ms:100.0 ~heading_deg:60.0 ();
      heading_frame ~t_ms:250.0 ~heading_deg:60.0 ();
      (* Low-response fade pauses at 150 ms. *)
      heading_frame ~t_ms:400.0 ~heading_deg:60.0 ~response:0.1 ();
      (* Slow/stalled frame pauses at 150 ms instead of tripping wall-slide. *)
      heading_frame ~t_ms:600.0 ~heading_deg:60.0 ~speed_per_s:0.02 ();
      (* Resuming off-axis motion adds 150 ms and triggers Sliding. *)
      heading_frame ~t_ms:750.0 ~heading_deg:60.0 ();
    ]
  in
  let _, statuses = run_frames default_cfg ~expected_heading_deg:0.0 frames in
  assert_that statuses
    (elements_are
       [
         is_grace;
         is_drifting ~err:60.0 ~sliding_ms:0.0;
         is_drifting ~err:60.0 ~sliding_ms:150.0;
         is_paused ~reason:(Invalid Low_response) ~sliding_ms:150.0;
         is_paused ~reason:Slow_or_stationary ~sliding_ms:150.0;
         is_sliding ~err:60.0 ~sliding_ms:300.0;
       ])

let test_reset_updates_expected_heading _ =
  let d = WS.create default_cfg ~expected_heading_deg:370.0 in
  assert_that (WS.expected_heading_deg d) (near 10.0);
  let d = WS.reset ~expected_heading_deg:(-15.0) d in
  assert_that (WS.expected_heading_deg d) (near 345.0);
  assert_that (WS.sliding_ms d) (near 0.0)

let () =
  run_test_tt_main
    ("motion_flow_wall_slide_detector"
    >::: [
           "config validation" >:: test_config_validation;
           "sustained slide triggers and resets when aligned"
           >:: test_sustained_slide_triggers_and_resets_when_aligned;
           "wraparound across 0 and 360" >:: test_wraparound_across_zero_and_360;
           "invalid and slow frames pause without tripping"
           >:: test_invalid_and_slow_frames_pause_without_tripping;
           "reset updates expected heading"
           >:: test_reset_updates_expected_heading;
         ])

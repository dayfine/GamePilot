open OUnit2
open Matchers
open Motion_flow
module SD = Stall_detector

type invalid_reason = Reader.invalid_reason =
  | Missing_probe
  | Warm_up
  | Low_response
[@@deriving show]

let eps = 1e-6
let near want = float_equal ~epsilon:eps want
let probe_id = "ground_flow"

let default_cfg =
  match
    SD.config ~r_min:0.3 ~v_min:0.1 ~startup_grace_ms:150.0
      ~stall_window_ms:250.0
  with
  | Ok c -> c
  | Error msg -> failwith msg

let flow_frame ~t_ms ?(speed = 0.0) ?(response = 0.9) ?(dt_ms = 50.0) () :
    Wire.frame =
  let mf : Wire.Motion_flow.t =
    {
      dx = 0.0;
      dy = speed;
      speed;
      div = 0.0;
      response;
      coherence = 1.0;
      dt_ms;
      cells = None;
    }
  in
  { seq = 1; t_ms; probes = [ (probe_id, Wire.Motion_flow mf) ] }

let run_frames cfg frames =
  let d, rev =
    List.fold_left
      (fun (d, acc) frame ->
        let d, st = SD.update d ~probe_id frame in
        (d, st :: acc))
      (SD.create cfg, [])
      frames
  in
  (d, List.rev rev)

let is_grace =
  matching ~msg:"Grace"
    (function SD.Grace -> Some () | _ -> None)
    (equal_to ())

let is_moving =
  matching ~msg:"Moving"
    (function SD.Moving s -> Some s.speed_per_s | _ -> None)
    __

let is_slow ~stalled_ms =
  matching ~msg:"Slow"
    (function SD.Slow { stalled_ms; _ } -> Some stalled_ms | _ -> None)
    (near stalled_ms)

let is_paused ~reason ~stalled_ms =
  matching ~msg:"Paused"
    (function
      | SD.Paused { reason; stalled_ms } -> Some (reason, stalled_ms)
      | _ -> None)
    (pair (equal_to ~printer:show_invalid_reason reason) (near stalled_ms))

let is_stalled ~stalled_ms =
  matching ~msg:"Stalled"
    (function SD.Stalled { stalled_ms; _ } -> Some stalled_ms | _ -> None)
    (near stalled_ms)

let test_config_validation _ =
  assert_that
    (SD.config ~r_min:(-0.1) ~v_min:0.1 ~startup_grace_ms:100.0
       ~stall_window_ms:250.0)
    is_error;
  assert_that
    (SD.config ~r_min:1.2 ~v_min:0.1 ~startup_grace_ms:100.0
       ~stall_window_ms:250.0)
    is_error;
  assert_that
    (SD.config ~r_min:0.3 ~v_min:(-0.01) ~startup_grace_ms:100.0
       ~stall_window_ms:250.0)
    is_error;
  assert_that
    (SD.config ~r_min:0.3 ~v_min:0.1 ~startup_grace_ms:(-10.0)
       ~stall_window_ms:250.0)
    is_error;
  assert_that
    (SD.config ~r_min:0.3 ~v_min:0.1 ~startup_grace_ms:100.0
       ~stall_window_ms:0.0)
    is_error

let test_startup_grace_ignored_and_no_leak _ =
  (* Grace ends at t = 1150. A frame at t = 1200 contributes only 50 ms, not
     100 ms from the previous grace frame at t = 1100. *)
  let frames =
    [
      flow_frame ~t_ms:1000.0 ~speed:0.0 ();
      flow_frame ~t_ms:1100.0 ~speed:0.0 ();
      flow_frame ~t_ms:1200.0 ~speed:0.0 ();
      flow_frame ~t_ms:1400.0 ~speed:0.0 ();
    ]
  in
  let d, statuses = run_frames default_cfg frames in
  assert_that statuses
    (elements_are
       [
         is_grace;
         is_grace;
         is_slow ~stalled_ms:50.0;
         is_stalled ~stalled_ms:250.0;
       ]);
  assert_that (SD.stalled_ms d) (near 250.0)

let test_moving_frame_resets_stall_counter _ =
  let frames =
    [
      flow_frame ~t_ms:0.0 ~speed:0.0 ();
      flow_frame ~t_ms:150.0 ~speed:0.0 ();
      flow_frame ~t_ms:300.0 ~speed:0.0 ();
      (* speed = 0.02 over 50 ms -> 0.4 / s >= 0.1 *)
      flow_frame ~t_ms:350.0 ~speed:0.02 ();
      flow_frame ~t_ms:450.0 ~speed:0.0 ();
    ]
  in
  let d, statuses = run_frames default_cfg frames in
  assert_that statuses
    (elements_are
       [
         is_grace;
         is_slow ~stalled_ms:0.0;
         is_slow ~stalled_ms:150.0;
         is_moving;
         is_slow ~stalled_ms:100.0;
       ]);
  assert_that (SD.stalled_ms d) (near 100.0)

let test_warmup_and_fade_pause_stall_timer _ =
  let frames =
    [
      flow_frame ~t_ms:0.0 ~speed:0.0 ();
      flow_frame ~t_ms:150.0 ~speed:0.0 ();
      flow_frame ~t_ms:250.0 ~speed:0.0 ();
      (* Warm-up and low-response fade pause the counter at 100 ms. *)
      flow_frame ~t_ms:350.0 ~speed:0.0 ~dt_ms:0.0 ~response:0.0 ();
      flow_frame ~t_ms:500.0 ~speed:0.0 ~dt_ms:50.0 ~response:0.05 ();
      (* Resuming slow frames adds only the post-fade delta (100 ms). *)
      flow_frame ~t_ms:600.0 ~speed:0.0 ();
      flow_frame ~t_ms:650.0 ~speed:0.0 ();
    ]
  in
  let _, statuses = run_frames default_cfg frames in
  assert_that statuses
    (elements_are
       [
         is_grace;
         is_slow ~stalled_ms:0.0;
         is_slow ~stalled_ms:100.0;
         is_paused ~reason:Warm_up ~stalled_ms:100.0;
         is_paused ~reason:Low_response ~stalled_ms:100.0;
         is_slow ~stalled_ms:200.0;
         is_stalled ~stalled_ms:250.0;
       ])

let test_min_dt_stride_and_frozen_dedup_use_frame_clock _ =
  (* Carried-forward reading has reading.dt_ms = 80.0 (from min_dt_ms stride)
     while frame.t_ms advances by 20 ms per capture frame. Summing reading.dt_ms
     would falsely trigger after 4 frames (320 ms); using frame.t_ms triggers
     only once 250 ms of wall/daemon time has actually elapsed. *)
  let cfg =
    match
      SD.config ~r_min:0.3 ~v_min:0.1 ~startup_grace_ms:0.0
        ~stall_window_ms:100.0
    with
    | Ok c -> c
    | Error msg -> failwith msg
  in
  let frames =
    [
      flow_frame ~t_ms:0.0 ~speed:0.0 ~dt_ms:80.0 ();
      flow_frame ~t_ms:20.0 ~speed:0.0 ~dt_ms:80.0 ();
      flow_frame ~t_ms:40.0 ~speed:0.0 ~dt_ms:80.0 ();
      flow_frame ~t_ms:60.0 ~speed:0.0 ~dt_ms:80.0 ();
      flow_frame ~t_ms:80.0 ~speed:0.0 ~dt_ms:80.0 ();
      flow_frame ~t_ms:100.0 ~speed:0.0 ~dt_ms:80.0 ();
    ]
  in
  let _, statuses = run_frames cfg frames in
  assert_that statuses
    (elements_are
       [
         is_slow ~stalled_ms:0.0;
         is_slow ~stalled_ms:20.0;
         is_slow ~stalled_ms:40.0;
         is_slow ~stalled_ms:60.0;
         is_slow ~stalled_ms:80.0;
         is_stalled ~stalled_ms:100.0;
       ]);
  assert_that (SD.is_stalled (List.nth statuses 4)) (equal_to false);
  assert_that (SD.is_stalled (List.nth statuses 5)) (equal_to true)

let test_reset_restarts_grace_and_clears_stall _ =
  let d, _ =
    run_frames default_cfg
      [
        flow_frame ~t_ms:0.0 ~speed:0.0 ();
        flow_frame ~t_ms:150.0 ~speed:0.0 ();
        flow_frame ~t_ms:400.0 ~speed:0.0 ();
      ]
  in
  let d = SD.reset d in
  assert_that (SD.stalled_ms d) (near 0.0);
  let _, status =
    SD.update d ~probe_id (flow_frame ~t_ms:500.0 ~speed:0.0 ())
  in
  assert_that status is_grace

let () =
  run_test_tt_main
    ("motion_flow_stall_detector"
    >::: [
           "config validation" >:: test_config_validation;
           "startup grace ignored and no leak"
           >:: test_startup_grace_ignored_and_no_leak;
           "moving frame resets stall counter"
           >:: test_moving_frame_resets_stall_counter;
           "warmup and fade pause stall timer"
           >:: test_warmup_and_fade_pause_stall_timer;
           "min_dt stride and frozen dedup use frame clock"
           >:: test_min_dt_stride_and_frozen_dedup_use_frame_clock;
           "reset restarts grace and clears stall"
           >:: test_reset_restarts_grace_and_clears_stall;
         ])

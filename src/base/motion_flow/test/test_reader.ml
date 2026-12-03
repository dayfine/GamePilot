open OUnit2
open Matchers
open Motion_flow

type sample = Reader.sample = {
  speed_per_s : float;
  heading_deg : float option;
  dx_per_s : float;
  dy_per_s : float;
  div_per_s : float;
  response : float;
  coherence : float;
  dt_ms : float;
}
[@@deriving test_matcher, show]

type invalid_reason = Reader.invalid_reason =
  | Missing_probe
  | Warm_up
  | Low_response
[@@deriving show]

let eps = 1e-6
let near want = float_equal ~epsilon:eps want

let flow ?(dx = 0.) ?(dy = 0.) ?(speed = Float.hypot dx dy) ?(div = 0.)
    ?(response = 0.8) ?(coherence = 0.95) ?(dt_ms = 50.0) () :
    Wire.Motion_flow.t =
  { dx; dy; speed; div; response; coherence; dt_ms; cells = None }

let frame_with ~t_ms probes : Wire.frame = { seq = 1; t_ms; probes }

let is_valid matcher =
  matching ~msg:"Valid sample"
    (function Reader.Valid s -> Some s | Reader.Invalid _ -> None)
    matcher

let is_invalid want =
  matching ~msg:"Invalid reading"
    (function Reader.Invalid r -> Some r | Reader.Valid _ -> None)
    (equal_to ~printer:show_invalid_reason want)

let test_velocity_normalization _ =
  let f = flow ~dx:(-0.02) ~dy:0.0 ~speed:0.025 ~div:0.005 ~dt_ms:50.0 () in
  let reading = Reader.of_flow ~r_min:0.3 f in
  assert_that reading
    (is_valid
       (match_sample ~speed_per_s:(near 0.5)
          ~heading_deg:(is_some_and (near 90.0))
          ~dx_per_s:(near (-0.4)) ~dy_per_s:(near 0.0) ~div_per_s:(near 0.1)
          ~response:(near 0.8) ~coherence:(near 0.95) ~dt_ms:(near 50.0)))

let test_cardinal_and_diagonal_headings _ =
  (* North/up: ground scrolls down (dy > 0). *)
  assert_that
    (Reader.heading_deg_of_flow ~dx:0.0 ~dy:0.02)
    (is_some_and (near 0.0));
  (* East/right: ground scrolls left (dx < 0). *)
  assert_that
    (Reader.heading_deg_of_flow ~dx:(-0.02) ~dy:0.0)
    (is_some_and (near 90.0));
  (* South/down: ground scrolls up (dy < 0). *)
  assert_that
    (Reader.heading_deg_of_flow ~dx:0.0 ~dy:(-0.02))
    (is_some_and (near 180.0));
  (* West/left: ground scrolls right (dx > 0). *)
  assert_that
    (Reader.heading_deg_of_flow ~dx:0.02 ~dy:0.0)
    (is_some_and (near 270.0));
  (* Northeast: 45 deg. *)
  assert_that
    (Reader.heading_deg_of_flow ~dx:(-0.01) ~dy:0.01)
    (is_some_and (near 45.0));
  (* Northwest: 315 deg. *)
  assert_that
    (Reader.heading_deg_of_flow ~dx:0.01 ~dy:0.01)
    (is_some_and (near 315.0));
  (* Zero vector has no defined heading. *)
  assert_that (Reader.heading_deg_of_flow ~dx:0.0 ~dy:0.0) is_none

let test_angular_diff_wraparound _ =
  assert_that (Reader.angular_diff_deg 355.0 5.0) (near 10.0);
  assert_that (Reader.angular_diff_deg 5.0 355.0) (near 10.0);
  assert_that (Reader.angular_diff_deg 0.0 180.0) (near 180.0);
  assert_that (Reader.angular_diff_deg (-10.0) 10.0) (near 20.0);
  assert_that (Reader.angular_diff_deg 720.0 0.0) (near 0.0)

let test_warmup_and_low_response_ignored _ =
  let warmup = flow ~dt_ms:0.0 ~response:0.0 () in
  assert_that (Reader.of_flow ~r_min:0.3 warmup) (is_invalid Warm_up);
  let neg_dt = flow ~dt_ms:(-16.0) ~response:0.9 () in
  assert_that (Reader.of_flow ~r_min:0.3 neg_dt) (is_invalid Warm_up);
  let fade = flow ~dt_ms:33.3 ~response:0.1 () in
  assert_that (Reader.of_flow ~r_min:0.3 fade) (is_invalid Low_response)

let test_read_from_frame _ =
  let f = flow ~dx:0.0 ~dy:0.01 ~dt_ms:25.0 () in
  let frame =
    frame_with ~t_ms:100.0
      [
        ("other", Wire.Color_count { fraction = 0.5; mean = None });
        ("ground_flow", Wire.Motion_flow f);
      ]
  in
  assert_that
    (Reader.read ~r_min:0.3 frame "ground_flow")
    (is_valid
       (match_sample ~speed_per_s:(near 0.4)
          ~heading_deg:(is_some_and (near 0.0))
          ~dx_per_s:(near 0.0) ~dy_per_s:(near 0.4) ~div_per_s:(near 0.0)
          ~response:(near 0.8) ~coherence:(near 0.95) ~dt_ms:(near 25.0)));
  assert_that
    (Reader.read ~r_min:0.3 frame "missing")
    (is_invalid Missing_probe);
  assert_that (Reader.read ~r_min:0.3 frame "other") (is_invalid Missing_probe)

let () =
  run_test_tt_main
    ("motion_flow_reader"
    >::: [
           "velocity normalization" >:: test_velocity_normalization;
           "cardinal and diagonal headings"
           >:: test_cardinal_and_diagonal_headings;
           "angular diff wraparound" >:: test_angular_diff_wraparound;
           "warmup and low response ignored"
           >:: test_warmup_and_low_response_ignored;
           "read from frame" >:: test_read_from_frame;
         ])

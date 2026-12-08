(* Landmark_aim.align refuses a template that is not a PNG before it uploads
   it or subscribes a probe: the scale-1.0 width comes from the PNG's header. *)

open OUnit2
open Matchers

let rate : Camera_aim.tap_rate =
  {
    ms_per_hundred_px = 35;
    min_tap_ms = 30;
    max_tap_ms = 250;
    min_tap_px = 60;
    right_moves_scene_left = true;
  }

let landmark : Camera_aim.landmark =
  {
    template = "staff.png";
    area = { x = 400; y = 40; w = 1100; h = 360 };
    target_x = 882;
    tolerance_px = 30;
    matcher = Grey_ncc { min_score = 0.6; scales = [ 0.85; 1.; 1.15 ] };
  }

let full_picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let test_not_png _ =
  let result =
    Switch.Landmark_aim.align ~picture:full_picture ~log:ignore
      ~template_png:"GIF89a not a png at all" rate landmark
  in
  assert_that
    (Result.map_error Switch.Landmark_aim.error_code result)
    (is_error_and_holds (equal_to ~printer:Fun.id "landmark_template_not_png"))

let () =
  run_test_tt_main
    ("landmark_aim" >::: [ "template not a png" >:: test_not_png ])

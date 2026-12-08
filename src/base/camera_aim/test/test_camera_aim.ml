(* Tests for [Camera_aim]: a fake camera whose landmark moves by [px_per_ms]
   per ms of a tap (30 ms moving it 60 px), right turns moving it left as on
   SwSh. *)

open OUnit2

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
    template = "clock.png";
    area = { x = 400; y = 40; w = 1100; h = 360 };
    target_x = 882;
    tolerance_px = 30;
    matcher = Colour_mse { max_score = 0.012 };
  }

(* [score] is what every frame's best placement scores: 0.003 is the clock
   under colour difference. *)
let fake_game_steps ?(seen = true) ?(score = 0.003) ?(px_per_ms = 2.0)
    ?(sign = 1.) start =
  let x = ref (float_of_int start) in
  let taps = ref [] in
  let steps : Camera_aim.game_steps =
    {
      read_sighting =
        (fun () ->
          if seen then Some { left_px = int_of_float (Float.round !x); score }
          else None);
      turn =
        (fun ~x:dir ~hold_ms ->
          taps := (dir, hold_ms) :: !taps;
          x := !x -. (sign *. dir *. px_per_ms *. float_of_int hold_ms));
      log = ignore;
    }
  in
  (steps, x, taps)

let code = function Ok () -> "ok" | Error e -> Camera_aim.error_code e
let first_tap taps = fst (List.hd (List.rev taps))

let test_aimed_already _ =
  let steps, _, taps = fake_game_steps 870 in
  assert_equal "ok" (code (Camera_aim.align steps rate landmark));
  assert_equal [] !taps

let test_turns_right_toward_target _ =
  let steps, x, taps = fake_game_steps 1066 in
  assert_equal "ok" (code (Camera_aim.align steps rate landmark));
  assert_bool "first tap turns right" (first_tap !taps > 0.);
  assert_bool "lands within tolerance" (Float.abs (!x -. 882.) <= 30.)

let test_turns_left_toward_target _ =
  let steps, x, taps = fake_game_steps 700 in
  assert_equal "ok" (code (Camera_aim.align steps rate landmark));
  assert_bool "first tap turns left" (first_tap !taps < 0.);
  assert_bool "lands within tolerance" (Float.abs (!x -. 882.) <= 30.)

let test_other_sign_turns_the_other_way _ =
  let rate = { rate with right_moves_scene_left = false } in
  let steps, x, taps = fake_game_steps ~sign:(-1.) 1066 in
  assert_equal "ok" (code (Camera_aim.align steps rate landmark));
  assert_bool "first tap turns left" (first_tap !taps < 0.);
  assert_bool "lands within tolerance" (Float.abs (!x -. 882.) <= 30.)

let test_landmark_not_seen _ =
  let steps, _, _ = fake_game_steps ~seen:false 900 in
  assert_equal "landmark_not_seen" (code (Camera_aim.align steps rate landmark))

let test_colour_score_too_high _ =
  let steps, _, taps = fake_game_steps ~score:0.02 1066 in
  assert_equal "landmark_not_seen" (code (Camera_aim.align steps rate landmark));
  assert_equal [] !taps

(* Grey correlation in haze: the target scores 0.61-0.67, elsewhere 0.30-0.42. *)
let ncc_landmark = { landmark with matcher = Grey_ncc { min_score = 0.5 } }

let test_ncc_aims_on_a_high_score _ =
  let steps, x, _ = fake_game_steps ~score:0.64 1066 in
  assert_equal "ok" (code (Camera_aim.align steps rate ncc_landmark));
  assert_bool "lands within tolerance" (Float.abs (!x -. 882.) <= 30.)

let test_ncc_low_score_is_not_the_landmark _ =
  let steps, _, taps = fake_game_steps ~score:0.38 1066 in
  match Camera_aim.align steps rate ncc_landmark with
  | Error (Not_seen { score = Some 0.38 }) -> assert_equal [] !taps
  | _ -> assert_failure "a 0.38 correlation counted as the landmark"

let test_is_landmark _ =
  let mse = Camera_aim.Colour_mse { max_score = 0.012 } in
  let ncc = Camera_aim.Grey_ncc { min_score = 0.5 } in
  assert_bool "low mse" (Camera_aim.is_landmark mse 0.012);
  assert_bool "high mse" (not (Camera_aim.is_landmark mse 0.6));
  assert_bool "high ncc" (Camera_aim.is_landmark ncc 0.5);
  assert_bool "low ncc" (not (Camera_aim.is_landmark ncc 0.004))

let test_gives_up_when_it_does_not_move _ =
  let steps, _, taps = fake_game_steps ~px_per_ms:0. 1000 in
  assert_equal "camera_not_aimed" (code (Camera_aim.align steps rate landmark));
  assert_equal 10 (List.length !taps)

let test_tap_ms_bounds _ =
  assert_equal 30 (Camera_aim.tap_ms rate 5);
  assert_equal 30 (Camera_aim.tap_ms rate (-5));
  assert_equal 250 (Camera_aim.tap_ms rate 5000);
  assert_equal 35 (Camera_aim.tap_ms rate 100)

let test_check_tolerance _ =
  assert_equal (Ok ()) (Camera_aim.check_tolerance rate landmark);
  match Camera_aim.check_tolerance rate { landmark with tolerance_px = 12 } with
  | Error _ -> ()
  | Ok () -> assert_failure "a 12 px tolerance under a 60 px tap passed"

let () =
  run_test_tt_main
    ("camera_aim"
    >::: [
           "aimed already" >:: test_aimed_already;
           "turns right toward the target" >:: test_turns_right_toward_target;
           "turns left toward the target" >:: test_turns_left_toward_target;
           "other stick sign turns the other way"
           >:: test_other_sign_turns_the_other_way;
           "landmark not seen" >:: test_landmark_not_seen;
           "colour score too high" >:: test_colour_score_too_high;
           "ncc aims on a high score" >:: test_ncc_aims_on_a_high_score;
           "ncc low score is not the landmark"
           >:: test_ncc_low_score_is_not_the_landmark;
           "is_landmark" >:: test_is_landmark;
           "gives up after max taps" >:: test_gives_up_when_it_does_not_move;
           "tap ms bounds" >:: test_tap_ms_bounds;
           "tolerance under half a tap" >:: test_check_tolerance;
         ])

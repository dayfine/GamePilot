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
    max_score = 0.012;
  }

let fake_game_steps ?(seen = true) ?(px_per_ms = 2.0) ?(sign = 1.) start =
  let x = ref (float_of_int start) in
  let taps = ref [] in
  let steps : Camera_aim.game_steps =
    {
      read_left_px =
        (fun () -> if seen then Some (int_of_float (Float.round !x)) else None);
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
           "gives up after max taps" >:: test_gives_up_when_it_does_not_move;
           "tap ms bounds" >:: test_tap_ms_bounds;
           "tolerance under half a tap" >:: test_check_tolerance;
         ])

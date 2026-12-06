(* Tests for [Swsh_actions.Camera_align]: a fake camera whose landmark moves by
   [px_per_ms] per ms of a tap, right turns moving it left as on SwSh. *)

open OUnit2
module Align = Swsh_actions.Camera_align
module Failure = Engine_run.Failure

let fake_game_steps ?(seen = true) ?(px_per_ms = 2.4) start =
  let x = ref (float_of_int start) in
  let taps = ref [] in
  let steps : Align.game_steps =
    {
      read_left_px =
        (fun () -> if seen then Some (int_of_float (Float.round !x)) else None);
      turn =
        (fun ~x:dir ~hold_ms ->
          taps := (dir, hold_ms) :: !taps;
          x := !x -. (dir *. px_per_ms *. float_of_int hold_ms));
      log = ignore;
    }
  in
  (steps, x, taps)

let code = function Ok () -> "ok" | Error c -> Failure.cause_to_string c

let test_aimed_already _ =
  let steps, _, taps = fake_game_steps 880 in
  assert_equal "ok" (code (Align.align steps ~target_x:882 ~tolerance_px:12));
  assert_equal [] !taps

let test_turns_right_toward_target _ =
  let steps, x, taps = fake_game_steps 966 in
  assert_equal "ok" (code (Align.align steps ~target_x:882 ~tolerance_px:12));
  assert_bool "first tap turns right" (fst (List.hd (List.rev !taps)) > 0.);
  assert_bool "lands within tolerance" (Float.abs (!x -. 882.) <= 12.)

let test_turns_left_toward_target _ =
  let steps, x, taps = fake_game_steps 808 in
  assert_equal "ok" (code (Align.align steps ~target_x:882 ~tolerance_px:12));
  assert_bool "first tap turns left" (fst (List.hd (List.rev !taps)) < 0.);
  assert_bool "lands within tolerance" (Float.abs (!x -. 882.) <= 12.)

let test_landmark_not_seen _ =
  let steps, _, _ = fake_game_steps ~seen:false 900 in
  match Align.align steps ~target_x:882 ~tolerance_px:12 with
  | Error c ->
      assert_bool "names the landmark"
        (String.starts_with ~prefix:"landmark_not_seen"
           (Failure.cause_to_string c))
  | Ok () -> assert_failure "aimed at nothing"

let test_gives_up_when_it_does_not_move _ =
  let steps, _, taps = fake_game_steps ~px_per_ms:0. 1000 in
  (match Align.align steps ~target_x:882 ~tolerance_px:12 with
  | Error c ->
      assert_bool "camera_not_aimed"
        (String.starts_with ~prefix:"camera_not_aimed"
           (Failure.cause_to_string c))
  | Ok () -> assert_failure "aimed without moving");
  assert_equal 10 (List.length !taps)

let test_tap_ms_bounds _ =
  assert_equal 30 (Align.tap_ms 5);
  assert_equal 30 (Align.tap_ms (-5));
  assert_equal 250 (Align.tap_ms 5000);
  assert_equal 35 (Align.tap_ms 100)

let () =
  run_test_tt_main
    ("camera_align"
    >::: [
           "aimed already" >:: test_aimed_already;
           "turns right toward the target" >:: test_turns_right_toward_target;
           "turns left toward the target" >:: test_turns_left_toward_target;
           "landmark not seen" >:: test_landmark_not_seen;
           "gives up after max taps" >:: test_gives_up_when_it_does_not_move;
           "tap ms bounds" >:: test_tap_ms_bounds;
         ])

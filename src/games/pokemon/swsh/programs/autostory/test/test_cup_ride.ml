(* Unit tests for Swsh_autostory.Cup_ride. [fake_game_steps] records each spin
   and advances a synthetic clock by its stick time and settle wait;
   [control_free] answers true from the [free_after]th check on. *)

open OUnit2
open Matchers
module Ride = Swsh_autostory.Cup_ride
module Spin = Swsh_autostory.Cup_spin

let fake_game_steps ?(lanes = []) ~free_after () =
  let lanes = ref lanes in
  let in_right_lane () =
    match !lanes with
    | lane :: rest ->
        lanes := rest;
        lane
    | [] -> false
  in
  let spins = ref [] in
  let checks = ref 0 in
  let clock_ms = ref 0. in
  let spin (s : Spin.spin) =
    spins := s :: !spins;
    let stick_ms = s.rounds * Spin.steps_per_round * s.step_ms in
    clock_ms := !clock_ms +. float_of_int (stick_ms + s.settle_ms);
    Ok ()
  in
  let control_free () =
    incr checks;
    Ok (Option.fold ~none:false ~some:(fun n -> !checks >= n) free_after)
  in
  let steps : Ride.game_steps =
    {
      spin;
      control_free;
      in_right_lane;
      now = (fun () -> !clock_ms);
      log = ignore;
    }
  in
  (steps, (fun () -> List.rev !spins), fun () -> !checks)

let ride ?(timeout_ms = Ride.default_timeout_ms) ?right_lane () : Ride.ride =
  {
    pattern =
      [
        { direction = Clockwise; rounds = 6 };
        { direction = Anticlockwise; rounds = 6 };
      ];
    right_lane;
    step_ms = 60;
    settle_ms = 2500;
    timeout_ms;
  }

let spun spins = List.map (fun (s : Spin.spin) -> (s.direction, s.rounds)) spins

let code_of result =
  Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code) result

let test_frees_after_three_pairs _ =
  let steps, spins, checks = fake_game_steps ~free_after:(Some 3) () in
  assert_that (Ride.run steps (ride ())) (is_ok_and_holds (equal_to ()));
  assert_that (checks ()) (equal_to 3);
  assert_that
    (spun (spins ()))
    (equal_to
       [ (Spin.Clockwise, 6); (Spin.Anticlockwise, 6); (Spin.Clockwise, 6) ])

(* In the right lane the ride spins its right-lane pair, and the pattern
   picks up where it left off once the cup is out of the lane. *)
let test_right_lane_pair _ =
  let steps, spins, _ =
    fake_game_steps ~lanes:[ false; true; true; false ] ~free_after:(Some 4) ()
  in
  let right_lane : Ride.pair = { direction = Anticlockwise; rounds = 2 } in
  assert_that
    (Ride.run steps (ride ~right_lane ()))
    (is_ok_and_holds (equal_to ()));
  assert_that
    (spun (spins ()))
    (equal_to
       [
         (Spin.Clockwise, 6);
         (Spin.Anticlockwise, 2);
         (Spin.Anticlockwise, 2);
         (Spin.Anticlockwise, 6);
       ])

let test_frees_after_first_pair _ =
  let steps, spins, _ = fake_game_steps ~free_after:(Some 1) () in
  assert_that (Ride.run steps (ride ())) (is_ok_and_holds (equal_to ()));
  assert_that (List.length (spins ())) (equal_to 1)

(* Each pair is 6 x 12 x 60 ms + 2500 ms = 6820 ms: a 20 s limit allows
   three pairs (the third starts at 13640 ms). *)
let test_times_out _ =
  let steps, spins, checks = fake_game_steps ~free_after:None () in
  assert_that
    (code_of (Ride.run steps (ride ~timeout_ms:20_000 ())))
    (is_error_and_holds (equal_to Ride.timeout_code));
  assert_that (List.length (spins ())) (equal_to 3);
  assert_that (checks ()) (equal_to 3)

let test_check_error_stops _ =
  let steps, spins, _ = fake_game_steps ~free_after:None () in
  let failing =
    {
      steps with
      control_free =
        (fun () -> Error (Engine_run.Failure.cause "menu_stuck" "no close"));
    }
  in
  assert_that
    (code_of (Ride.run failing (ride ())))
    (is_error_and_holds (equal_to "menu_stuck"));
  assert_that (List.length (spins ())) (equal_to 1)

let pattern_arg =
  ( "pattern",
    `List
      [
        `List [ `String "clockwise"; `Int 6 ];
        `List [ `String "anticlockwise"; `Int 6 ];
      ] )

let test_args_defaults _ =
  assert_that
    (Ride.of_args [ pattern_arg ])
    (is_ok_and_holds (equal_to (ride ())))

let test_args_given _ =
  assert_that
    (Ride.of_args
       [
         ("pattern", `List [ `List [ `String "anticlockwise"; `Int 2 ] ]);
         ("settle_ms", `Int 0);
         ("timeout_ms", `Int 30_000);
         ("step_ms", `Int 80);
         ("right_lane", `List [ `String "clockwise"; `Int 3 ]);
       ])
    (is_ok_and_holds
       (equal_to
          {
            Ride.pattern = [ { direction = Anticlockwise; rounds = 2 } ];
            right_lane = Some { direction = Clockwise; rounds = 3 };
            step_ms = 80;
            settle_ms = 0;
            timeout_ms = 30_000;
          }))

let refused args = Result.is_error (Ride.of_args args)

let test_args_errors _ =
  let pair dir rounds = `List [ `String dir; `Int rounds ] in
  let with_pattern items = [ ("pattern", `List items) ] in
  assert_that (refused []) (equal_to true);
  assert_that (refused (with_pattern [])) (equal_to true);
  assert_that (refused [ ("pattern", `String "clockwise") ]) (equal_to true);
  assert_that (refused (with_pattern [ pair "left" 3 ])) (equal_to true);
  assert_that (refused (with_pattern [ pair "clockwise" 0 ])) (equal_to true);
  assert_that
    (refused (with_pattern [ `List [ `String "clockwise" ] ]))
    (equal_to true);
  assert_that
    (refused (with_pattern [ `List [ `String "clockwise"; `String "3" ] ]))
    (equal_to true);
  assert_that (refused [ pattern_arg; ("step_ms", `Int 0) ]) (equal_to true);
  assert_that
    (refused [ pattern_arg; ("settle_ms", `Int (-1)) ])
    (equal_to true);
  assert_that (refused [ pattern_arg; ("timeout_ms", `Int 0) ]) (equal_to true)

let test_args_error_names_pair _ =
  assert_that
    (Ride.of_args
       [
         ( "pattern",
           `List
             [
               `List [ `String "clockwise"; `Int 6 ];
               `List [ `String "up"; `Int 6 ];
             ] );
       ])
    (is_error_and_holds
       (matching
          (fun msg ->
            if String.starts_with ~prefix:"ride_cup args: pattern[1]" msg then
              Some ()
            else None)
          (equal_to ())))

let test_action_bad_args _ =
  let steps, spins, _ = fake_game_steps ~free_after:(Some 1) () in
  assert_that
    (code_of (Ride.action steps () [ ("settle_ms", `Int 0) ]))
    (is_error_and_holds (equal_to "bad_args"));
  assert_that (spins ()) (equal_to [])

let () =
  run_test_tt_main
    ("cup_ride"
    >::: [
           "frees after three pairs" >:: test_frees_after_three_pairs;
           "frees after first pair" >:: test_frees_after_first_pair;
           "right lane pair" >:: test_right_lane_pair;
           "times out" >:: test_times_out;
           "check error stops" >:: test_check_error_stops;
           "args defaults" >:: test_args_defaults;
           "args given" >:: test_args_given;
           "args errors" >:: test_args_errors;
           "args error names pair" >:: test_args_error_names_pair;
           "action bad args" >:: test_action_bad_args;
         ])

(* Unit tests for Swsh_autostory.Cup_spin: each direction's headings and order,
   the one batch of stick presses, and the event's args. *)

open OUnit2
open Matchers
module Spin = Swsh_autostory.Cup_spin

let round_ints direction =
  List.map (fun deg -> Float.to_int (Float.round deg)) (Spin.headings direction)

let test_clockwise_headings _ =
  assert_that (round_ints Clockwise)
    (equal_to [ 0; 30; 60; 90; 120; 150; 180; 210; 240; 270; 300; 330 ])

let test_anticlockwise_headings _ =
  assert_that (round_ints Anticlockwise)
    (equal_to [ 0; 330; 300; 270; 240; 210; 180; 150; 120; 90; 60; 30 ])

let spin direction =
  { Spin.direction; rounds = 2; step_ms = 60; settle_ms = 2500 }

let tilts = function
  | Ok cmds ->
      List.filter_map
        (function
          | Wire.Press { left_stick = Some s; hold_ms; cooldown_ms; _ } ->
              let x, y = (s :> float * float) in
              Some
                ( Float.to_int (Float.round (x *. 10.)),
                  Float.to_int (Float.round (y *. 10.)),
                  hold_ms,
                  cooldown_ms )
          | Wire.Press _ | Wire.Wait _ -> None)
        cmds
  | Error _ -> []

let last_wait = function
  | Ok cmds -> (
      match List.rev cmds with Wire.Wait { wait_ms } :: _ -> wait_ms | _ -> -1)
  | Error _ -> -1

let test_clockwise_commands _ =
  let cmds = Spin.commands (spin Clockwise) in
  let t = tilts cmds in
  assert_that (List.length t) (equal_to 24);
  (* North, then 30 deg towards east: x grows, y shrinks; east at the fourth. *)
  assert_that
    (List.filteri (fun i _ -> i < 4) t)
    (equal_to [ (0, 10, 60, 0); (5, 9, 60, 0); (9, 5, 60, 0); (10, 0, 60, 0) ]);
  assert_that (List.nth t 12) (equal_to (0, 10, 60, 0));
  assert_that (last_wait cmds) (equal_to 2500)

let test_anticlockwise_commands _ =
  let t = tilts (Spin.commands (spin Anticlockwise)) in
  assert_that
    (List.filteri (fun i _ -> i < 4) t)
    (equal_to
       [ (0, 10, 60, 0); (-5, 9, 60, 0); (-9, 5, 60, 0); (-10, 0, 60, 0) ])

let test_args_defaults _ =
  assert_that
    (Spin.of_args [ ("direction", `String "clockwise"); ("rounds", `Int 10) ])
    (equal_to
       (Ok
          {
            Spin.direction = Clockwise;
            rounds = 10;
            step_ms = 60;
            settle_ms = 2500;
          }))

let test_args_given _ =
  assert_that
    (Spin.of_args
       [
         ("direction", `String "anticlockwise");
         ("rounds", `Int 5);
         ("step_ms", `Int 80);
         ("settle_ms", `Int 0);
       ])
    (equal_to
       (Ok
          {
            Spin.direction = Anticlockwise;
            rounds = 5;
            step_ms = 80;
            settle_ms = 0;
          }))

let refused args = Result.is_error (Spin.of_args args)

let test_args_errors _ =
  let ok_dir = ("direction", `String "clockwise") in
  assert_that (refused [ ("rounds", `Int 3) ]) (equal_to true);
  assert_that
    (refused [ ("direction", `String "left"); ("rounds", `Int 3) ])
    (equal_to true);
  assert_that (refused [ ok_dir ]) (equal_to true);
  assert_that (refused [ ok_dir; ("rounds", `Int 0) ]) (equal_to true);
  assert_that (refused [ ok_dir; ("rounds", `String "3") ]) (equal_to true);
  assert_that
    (refused [ ok_dir; ("rounds", `Int 3); ("step_ms", `Int 0) ])
    (equal_to true);
  assert_that
    (refused [ ok_dir; ("rounds", `Int 3); ("settle_ms", `Int (-1)) ])
    (equal_to true)

let test_action_submits_one_batch _ =
  let batches = ref [] in
  let steps : Spin.game_steps =
    { submit = (fun cmds -> batches := cmds :: !batches); log = ignore }
  in
  let result =
    Spin.action steps ()
      [ ("direction", `String "clockwise"); ("rounds", `Int 3) ]
  in
  assert_that (Result.is_ok result) (equal_to true);
  assert_that
    (List.map List.length !batches)
    (equal_to [ (3 * Spin.steps_per_round) + 1 ])

let test_action_bad_args _ =
  let steps : Spin.game_steps = { submit = (fun _ -> ()); log = ignore } in
  assert_that
    (Spin.action steps () [ ("rounds", `Int 3) ])
    (is_error_and_holds
       (matching
          (fun (cause : Engine_run.Failure.cause) -> Some cause.code)
          (equal_to "bad_args")))

let () =
  run_test_tt_main
    ("cup_spin"
    >::: [
           "clockwise headings" >:: test_clockwise_headings;
           "anticlockwise headings" >:: test_anticlockwise_headings;
           "clockwise commands" >:: test_clockwise_commands;
           "anticlockwise commands" >:: test_anticlockwise_commands;
           "args defaults" >:: test_args_defaults;
           "args given" >:: test_args_given;
           "args errors" >:: test_args_errors;
           "action submits one batch" >:: test_action_submits_one_batch;
           "action bad args" >:: test_action_bad_args;
         ])

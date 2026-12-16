(* Unit tests for Swsh_autostory.Grass_battles: the legs back and forth, a battle
   won when a leg leaves the overworld, the count, and the cap on empty legs. *)

open OUnit2
open Matchers
module Grass = Swsh_autostory.Grass_battles

type call = Leg of float | Throw | Win

(* [meets] are the 1-based legs whose sweep leaves the overworld. *)
let fight ?enter ?catch ?sweep ~meets ~battles ~max_legs () =
  let calls = ref [] and legs = ref 0 in
  let steps : Grass.game_steps =
    {
      sweep =
        (fun heading _ ->
          incr legs;
          calls := Leg heading :: !calls;
          Ok (List.mem !legs meets));
      throw_balls =
        (fun () ->
          calls := Throw :: !calls;
          Ok ());
      win_battle =
        (fun () ->
          calls := Win :: !calls;
          Ok ());
      log = ignore;
    }
  in
  let result = Grass.run ?enter ?catch ?sweep steps ~battles ~max_legs in
  (result, List.rev !calls)

let code = function
  | Ok () -> "ok"
  | Error (c : Engine_run.Failure.cause) -> c.code

let test_legs_until_battle _ =
  let result, calls = fight ~meets:[ 3 ] ~battles:1 ~max_legs:8 () in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [ Leg 0.; Leg 180.; Leg 0.; Win ])

let test_legs_restarts_after_battle _ =
  let result, calls = fight ~meets:[ 2; 3 ] ~battles:2 ~max_legs:8 () in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [ Leg 0.; Leg 180.; Win; Leg 0.; Win ])

let test_no_battle_fails _ =
  let result, calls = fight ~meets:[ 1 ] ~battles:2 ~max_legs:3 () in
  assert_that (code result) (equal_to ~printer:Fun.id "no_battle");
  assert_that (List.length calls) (equal_to ~printer:string_of_int 5)

let test_enter_leg_counts _ =
  let result, calls =
    fight ~enter:(90., 2200) ~meets:[ 1; 3 ] ~battles:2 ~max_legs:8 ()
  in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [ Leg 90.; Win; Leg 0.; Leg 180.; Win ])

let test_catch_throws_first _ =
  let result, calls =
    fight ~enter:(90., 2200) ~catch:true ~meets:[ 1; 2 ] ~battles:2 ~max_legs:8
      ()
  in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [ Leg 90.; Throw; Win; Leg 0.; Throw; Win ])

let test_sweep_headings _ =
  let result, calls =
    fight ~sweep:[ 90.; 270. ] ~meets:[ 3 ] ~battles:1 ~max_legs:8 ()
  in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [ Leg 90.; Leg 270.; Leg 90.; Win ])

let test_action_empty_sweep_uses_default _ =
  let calls = ref [] and legs = ref 0 in
  let steps : Grass.game_steps =
    {
      sweep =
        (fun heading _ ->
          incr legs;
          calls := Leg heading :: !calls;
          Ok (!legs = 3));
      throw_balls = (fun () -> Ok ());
      win_battle =
        (fun () ->
          calls := Win :: !calls;
          Ok ());
      log = ignore;
    }
  in
  let result =
    Grass.action steps ()
      [ ("battles", `Int 1); ("max_legs", `Int 8); ("sweep", `List []) ]
  in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that (List.rev !calls) (equal_to [ Leg 0.; Leg 180.; Leg 0.; Win ])

let test_bad_args _ =
  let steps : Grass.game_steps =
    {
      sweep = (fun _ _ -> Ok true);
      throw_balls = (fun () -> Ok ());
      win_battle = (fun () -> Ok ());
      log = ignore;
    }
  in
  let result =
    Grass.action steps () [ ("battles", `Int 0); ("max_legs", `Int 4) ]
  in
  assert_that (code result) (equal_to ~printer:Fun.id "bad_args")

let () =
  run_test_tt_main
    ("grass_battles"
    >::: [
           "back and forth until battle" >:: test_legs_until_battle;
           "legs restart after battle" >:: test_legs_restarts_after_battle;
           "no battle fails" >:: test_no_battle_fails;
           "enter leg counts" >:: test_enter_leg_counts;
           "catch throws first" >:: test_catch_throws_first;
           "sweep headings" >:: test_sweep_headings;
           "action empty sweep uses default"
           >:: test_action_empty_sweep_uses_default;
           "bad args" >:: test_bad_args;
         ])

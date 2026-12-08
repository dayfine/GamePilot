(* Unit tests for Swsh_autostory.Gym_leader_battle: the walk in, then the mash,
   with the plan's args. *)

open OUnit2
open Matchers
module Gym = Swsh_autostory.Gym_leader_battle

type call = Walk of int | Mash of int

let fake_game_steps ?(walk_result = Ok ()) calls : Gym.game_steps =
  {
    walk =
      (fun (w : Swsh_rules.walk) ->
        let ms =
          List.fold_left
            (fun n (l : Engine_rules.Stick_leg.t) -> n + l.walk_ms)
            0 w.legs
        in
        calls := Walk ms :: !calls;
        walk_result);
    mash_until_overworld =
      (fun ms ->
        calls := Mash ms :: !calls;
        Ok ());
  }

let act ?walk_result args =
  let calls = ref [] in
  let result = Gym.action (fake_game_steps ?walk_result calls) () args in
  (result, List.rev !calls)

let code = function
  | Ok () -> "ok"
  | Error (c : Engine_run.Failure.cause) -> c.code

let test_default_walk _ =
  let result, calls = act [ ("timeout_ms", `Int 900_000) ] in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [ Walk 6000; Mash 900_000 ])

let test_walk_ms _ =
  let result, calls =
    act [ ("walk_ms", `Int 4500); ("timeout_ms", `Int 600_000) ]
  in
  assert_that (code result) (equal_to ~printer:Fun.id "ok");
  assert_that calls (equal_to [ Walk 4500; Mash 600_000 ])

let test_walk_failure_stops _ =
  let walk_result = Error (Engine_run.Failure.cause "walk_stalled" "x") in
  let result, calls = act ~walk_result [ ("timeout_ms", `Int 900_000) ] in
  assert_that (code result) (equal_to ~printer:Fun.id "walk_stalled");
  assert_that calls (equal_to [ Walk 6000 ])

(* The walk the gym plans wrote out before this action. *)
let plan_walk =
  [
    ("legs", `List [ `List [ `Int 0; `Int 6000 ] ]);
    ("end", `String "done");
    ("stall_check", `Bool false);
  ]

let test_walk_in_matches_plan _ =
  match Swsh_plan_format.action_of_plan ~game:"swsh" "walk" with
  | None -> assert_failure "no walk decoder"
  | Some decode ->
      assert_that
        (decode ~where:"args." plan_walk)
        (equal_to (Ok (Swsh_rules.Action.Walk (Gym.walk_in 6000))))

let test_bad_args _ =
  let bad args =
    let result, calls = act args in
    assert_that (code result) (equal_to ~printer:Fun.id "bad_args");
    assert_that calls (equal_to [])
  in
  bad [];
  bad [ ("timeout_ms", `Int 0) ];
  bad [ ("timeout_ms", `Int 900_000); ("walk_ms", `String "6000") ]

let () =
  run_test_tt_main
    ("gym_leader_battle"
    >::: [
           "default walk" >:: test_default_walk;
           "walk_ms" >:: test_walk_ms;
           "walk failure stops" >:: test_walk_failure_stops;
           "walk in matches plan" >:: test_walk_in_matches_plan;
           "bad args" >:: test_bad_args;
         ])

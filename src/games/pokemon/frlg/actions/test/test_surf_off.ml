(* Surf_off: its args, and the turns and the one step it takes. The fake
   game_steps records each call instead of pressing. *)

open OUnit2
open Matchers
open Frlg_actions
module D = Grid_geometry.Direction

type call = Turn of D.t | Step of D.t

let recorded ~facing direction =
  let calls = ref [] in
  let fake_game_steps =
    {
      Surf_off.turn = (fun d -> calls := Turn d :: !calls);
      step = (fun d -> calls := Step d :: !calls);
    }
  in
  Surf_off.step_off fake_game_steps ~facing direction;
  List.rev !calls

let args json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let test_facing_the_water _ =
  assert_that
    (recorded ~facing:(Some D.South) D.North)
    (equal_to [ Turn D.North; Step D.North; Turn D.South ])

let test_facing_the_land _ =
  assert_that
    (recorded ~facing:(Some D.North) D.North)
    (equal_to [ Step D.North; Turn D.South ])

let test_facing_unknown _ =
  assert_that
    (recorded ~facing:None D.East)
    (equal_to [ Turn D.East; Step D.East; Turn D.West ])

let test_direction _ =
  assert_that
    (Surf_off.direction_of_args (args {|{"direction": "north"}|}))
    (equal_to (Ok D.North))

let test_bad_direction _ =
  assert_that
    (Result.map_error
       (fun (c : Pokemon_engine.Failure.cause) -> c.code)
       (Surf_off.direction_of_args (args {|{"direction": "up"}|})))
    (equal_to (Error "bad_args"))

let () =
  run_test_tt_main
    ("surf_off"
    >::: [
           "facing the water: turn, step, turn back" >:: test_facing_the_water;
           "facing the land: step, turn back" >:: test_facing_the_land;
           "facing unknown: turn first" >:: test_facing_unknown;
           "direction" >:: test_direction;
           "a bad direction is bad_args" >:: test_bad_direction;
         ])

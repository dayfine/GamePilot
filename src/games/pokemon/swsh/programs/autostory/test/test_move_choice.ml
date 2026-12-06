(* Unit tests for Swsh_autostory.Move_choice: the presses that pick a move by
   its place in the list, and the event's args. *)

open OUnit2
open Matchers
module Move = Swsh_autostory.Move_choice

let test_presses _ =
  assert_that
    (List.map fst (Move.presses ~up:2))
    (equal_to Wire.[ A; Up; Up; A ]);
  assert_that (List.map fst (Move.presses ~up:0)) (equal_to Wire.[ A; A ])

let test_args _ =
  assert_that (Move.up_of_args [ ("up", `Int 2) ]) (equal_to (Ok 2));
  assert_that
    (Result.is_error (Move.up_of_args [ ("up", `Int 4) ]))
    (equal_to true);
  assert_that (Result.is_error (Move.up_of_args [])) (equal_to true)

let () =
  run_test_tt_main
    ("move_choice" >::: [ "presses" >:: test_presses; "args" >:: test_args ])

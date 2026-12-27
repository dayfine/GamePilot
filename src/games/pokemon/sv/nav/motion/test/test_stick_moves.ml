(* A walk's stick moves cut to a time (Sv_motion.Stick_moves). *)
open OUnit2
open Matchers
module Moves = Sv_motion.Stick_moves

let move x hold_ms : Sv_rules.Walk_args.stick_move =
  { x; y = 1.; right_stick = (0., 0.); hold_ms; jump = false; dash = false }

let moves = [ move 0. 400; move 0.5 300; move 1. 200 ]
let are wanted = elements_are (List.map equal_to wanted)

let test_total _ =
  assert_that (Moves.total_ms moves) (equal_to 900);
  assert_that (Moves.total_ms []) (equal_to 0)

let test_last _ =
  assert_that
    (Moves.last ~hold_ms:350 moves)
    (are [ move 0.5 150; move 1. 200 ]);
  assert_that
    (Moves.last ~hold_ms:500 moves)
    (are [ move 0.5 300; move 1. 200 ]);
  assert_that (Moves.last ~hold_ms:5_000 moves) (are moves);
  assert_that (Moves.last ~hold_ms:0 moves) is_empty

let test_first _ =
  assert_that
    (Moves.first ~hold_ms:550 moves)
    (are [ move 0. 400; move 0.5 150 ]);
  assert_that
    (Moves.first ~hold_ms:650 moves)
    (are [ move 0. 400; move 0.5 250 ]);
  assert_that
    (Moves.first ~hold_ms:700 moves)
    (are [ move 0. 400; move 0.5 300 ]);
  assert_that (Moves.first ~hold_ms:5_000 moves) (are moves);
  assert_that (Moves.first ~hold_ms:0 moves) is_empty

let () =
  run_test_tt_main
    ("stick moves"
    >::: [
           "total" >:: test_total; "last" >:: test_last; "first" >:: test_first;
         ])

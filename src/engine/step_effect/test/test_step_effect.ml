(* Step_effect: the place, facing, actions and time a script of moves comes to,
   and which scripts count as the same. *)

open OUnit2
open Matchers
open Step_effect

let epsilon = 1e-6

let same expected actual =
  assert_that actual
    (equal_to ~cmp:(equal ~epsilon) ~printer:to_string expected)

let differ a b _ =
  assert_that (equal ~epsilon (of_moves a) (of_moves b)) (equal_to false)

let walk_east _ =
  same
    {
      moved = { east = 1000.; north = 0. };
      facing = 90.;
      acts =
        [ { name = "go"; facing = 90.; at = { east = 1000.; north = 0. } } ];
      time_ms = 1800;
    }
    (of_moves [ Face 90.; Walk 1000; Act "go"; Wait 800 ])

let split_walk_is_one_walk _ =
  same
    (of_moves [ Face 45.; Walk 2080 ])
    (of_moves [ Face 45.; Walk 2000; Walk 80 ])

let stick_leg_is_face_and_walk _ =
  same
    (of_moves [ Face 200.; Walk 1500 ])
    (of_moves [ Walk_toward (200., 1500) ])

let a_full_turn_is_no_turn _ =
  same (of_moves [ Face 0.; Act "go" ]) (of_moves [ Face 360.; Act "go" ])

let starting_facing _ =
  same (of_moves [ Face 120.; Walk 10 ]) (of_moves ~facing:120. [ Walk 10 ])

let () =
  run_test_tt_main
    ("Step_effect"
    >::: [
           "a walk east, an action and a wait" >:: walk_east;
           "two walks in a line are one" >:: split_walk_is_one_walk;
           "a stick leg is a turn and a walk" >:: stick_leg_is_face_and_walk;
           "a full turn faces the same way" >:: a_full_turn_is_no_turn;
           "the starting facing" >:: starting_facing;
           "an action elsewhere differs"
           >:: differ [ Walk 100; Act "go" ] [ Act "go"; Walk 100 ];
           "another facing differs" >:: differ [ Face 10. ] [ Face 20. ];
           "another time differs" >:: differ [ Wait 100 ] [ Wait 200 ];
           "another action differs" >:: differ [ Act "go" ] [ Act "stop" ];
         ])

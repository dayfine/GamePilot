(* Unit tests for Pokemon_home.Cursor_route: the corner and route from where a
   drop leaves the cursor, on the ring of 12 columns, and each corner's
   selection. *)

open OUnit2
open Matchers
module R = Pokemon_home.Cursor_route
module B = Pokemon_home.Box_view

let show_buttons r = String.concat " " (List.map Wire.string_of_button r)

let show_corner : R.corner -> string = function
  | Top_left -> "top left"
  | Top_right -> "top right"

let slot pane row col : B.slot = { pane; row; col }
let times n b = List.init n (fun _ -> b)

let planned ~from ~pane ~corner ~route =
  let p = R.plan ~from ~pane in
  assert_that p.corner (equal_to ~printer:show_corner corner);
  assert_that p.route (equal_to ~printer:show_buttons route);
  assert_that p.selection (equal_to ~printer:show_buttons (R.selection corner))

(* After a deposit's drop the cursor is on the game's row 0 column 0: one Left
   to HOME's column 5. *)
let test_after_deposit _ =
  planned ~from:(slot Game_box 0 0) ~pane:Home_box ~corner:Top_right
    ~route:[ Left ]

(* The mirror after a return's drop. *)
let test_after_return _ =
  planned ~from:(slot Home_box 0 0) ~pane:Game_box ~corner:Top_right
    ~route:[ Left ]

let test_off_row_0 _ =
  planned ~from:(slot Game_box 2 3) ~pane:Home_box ~corner:Top_left
    ~route:[ Up; Up; Right; Right; Right ]

let test_round_the_ring _ =
  planned ~from:(slot Home_box 0 1) ~pane:Game_box ~corner:Top_right
    ~route:[ Left; Left ]

let test_same_box _ =
  planned ~from:(slot Game_box 0 0) ~pane:Game_box ~corner:Top_left ~route:[];
  planned ~from:(slot Home_box 1 4) ~pane:Home_box ~corner:Top_right
    ~route:[ Up; Right ]

let test_selections _ =
  assert_that
    (R.selection Top_left, R.selection Top_right)
    (pair
       (equal_to ~printer:show_buttons
          ((Wire.A :: times 5 Wire.Right) @ times 4 Wire.Down @ [ A ]))
       (equal_to ~printer:show_buttons
          ((Wire.A :: times 5 Wire.Left) @ times 4 Wire.Down @ [ A ])))

let () =
  run_test_tt_main
    ("cursor_route"
    >::: [
           "after a deposit" >:: test_after_deposit;
           "after a return" >:: test_after_return;
           "off row 0" >:: test_off_row_0;
           "round the ring" >:: test_round_the_ring;
           "in the same box" >:: test_same_box;
           "selections" >:: test_selections;
         ])

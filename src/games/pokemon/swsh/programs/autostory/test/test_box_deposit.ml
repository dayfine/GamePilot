(* Unit tests for Swsh_autostory.Box_deposit: the box-screen presses that move
   party rows into Box 1, and the args they are read from. *)

open OUnit2
open Matchers
module Box = Swsh_autostory.Box_deposit

let show_button (b : Wire.button) =
  match b with
  | A -> "A"
  | Left -> "Left"
  | Right -> "Right"
  | Up -> "Up"
  | Down -> "Down"
  | _ -> "other"

let buttons_printer bs = String.concat " " (List.map show_button bs)

let buttons party_rows =
  Result.map
    (List.map (fun (m : Swsh_autostory.Box_screen.move) -> m.button))
    (Box.presses ~party_rows ())

let holds_buttons expected =
  is_ok_and_holds (equal_to ~printer:buttons_printer expected)

let test_first_row _ =
  (* Left onto the party, Move, Right back into Box 1's first slot. *)
  assert_that (buttons [ 0 ]) (holds_buttons [ Left; A; A; Right; A ])

let test_level_65s _ =
  (* Rows 0, 2, 4 of Starmie, Slowpoke, Magneton, Sobble, Combusken: after
     each deposit the party closes the gap, so Magneton is row 1 then and
     Combusken row 2; each lands one box column further right. *)
  assert_that
    (buttons [ 0; 2; 4 ])
    (holds_buttons
       [
         Left;
         A;
         A;
         Right;
         A;
         Left;
         Down;
         A;
         A;
         Right;
         Right;
         A;
         Left;
         Left;
         Down;
         A;
         A;
         Right;
         Right;
         Right;
         A;
       ])

let test_same_row_after_a_deposit _ =
  (* Rows 1 then 1 (originally 2): after dropping at box (0, 1) the next party
     target is row 1 again, so no vertical press. *)
  assert_that
    (buttons [ 1; 2 ])
    (holds_buttons [ Left; Down; A; A; Right; A; Left; A; A; Right; Right; A ])

let test_first_column _ =
  (* Sobble, row 1 of Slowpoke and Sobble, into column 3 after the level 65s:
     Left onto the party, Down, Move, Right four times to column 3. *)
  assert_that
    (Result.map
       (List.map (fun (m : Swsh_autostory.Box_screen.move) -> m.button))
       (Box.presses ~first_column:3 ~party_rows:[ 1 ] ()))
    (holds_buttons [ Left; Down; A; A; Right; Right; Right; Right; A ])

let fails_with msg = is_error_and_holds (equal_to ~printer:Fun.id msg)

let test_bad_rows _ =
  List.iter
    (fun (rows, msg) ->
      assert_that (Box.presses ~party_rows:rows ()) (fails_with msg))
    [
      ([], "party_rows is empty");
      ([ 5 ], "party_rows must be 0 to 4");
      ([ -1 ], "party_rows must be 0 to 4");
      ([ 2; 1 ], "party_rows must be ascending and distinct");
      ([ 1; 1 ], "party_rows must be ascending and distinct");
    ];
  assert_that
    (Box.presses ~first_column:4 ~party_rows:[ 0; 1; 2 ] ())
    (fails_with
       "first_column leaves too few of Box 1's 6 columns for party_rows")

let args_printer (a : Box.args) =
  Printf.sprintf "rows %s from column %d"
    (String.concat "," (List.map string_of_int a.party_rows))
    a.first_column

let test_args _ =
  assert_that
    (Box.args_of_json [ ("party_rows", `List [ `Int 0; `Int 2 ]) ])
    (is_ok_and_holds
       (equal_to ~printer:args_printer
          { party_rows = [ 0; 2 ]; first_column = 0 }));
  assert_that
    (Box.args_of_json
       [ ("party_rows", `List [ `Int 1 ]); ("first_column", `Int 3) ])
    (is_ok_and_holds
       (equal_to ~printer:args_printer { party_rows = [ 1 ]; first_column = 3 }));
  assert_that
    (Box.args_of_json [ ("party_rows", `String "0") ])
    (fails_with "deposit_party args: party_rows is not a list.")

let () =
  run_test_tt_main
    ("box_deposit"
    >::: [
           "first row" >:: test_first_row;
           "level 65s" >:: test_level_65s;
           "same row after a deposit" >:: test_same_row_after_a_deposit;
           "first column" >:: test_first_column;
           "bad rows" >:: test_bad_rows;
           "args" >:: test_args;
         ])

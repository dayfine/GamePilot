(* Unit tests for Medicine_pocket_rows: the Medicine pocket's rows as the
   catcher's medicine is used up, and the checks on the rows a run gives. *)

open OUnit2
open Matchers
open Bdsp_actions

let is_row ~msg = equal_to ~msg ~printer:[%show: int option]
let is_held ~msg = equal_to ~msg ~printer:[%show: (string * int) list]

let console_a =
  Medicine_pocket_rows.make
    [
      { name = "Full Restore"; row = 5; count = 1 };
      { name = "Max Potion"; row = 4; count = 2 };
    ]

let test_rows_as_used _ =
  match console_a with
  | Error e -> assert_failure e
  | Ok pocket ->
      let row = Medicine_pocket_rows.row and use = Medicine_pocket_rows.use in
      assert_that
        (row pocket "Full Restore")
        (is_row ~msg:"Full Restore on row 5" (Some 5));
      assert_that
        (Medicine_pocket_rows.held pocket)
        (is_held ~msg:"both held" [ ("Full Restore", 1); ("Max Potion", 2) ]);
      let p = use pocket "Max Potion" in
      assert_that (row p "Full Restore")
        (is_row ~msg:"one Max Potion left: Full Restore still row 5" (Some 5));
      let p = use p "Max Potion" in
      assert_that (row p "Max Potion") (is_row ~msg:"Max Potions gone" None);
      assert_that (row p "Full Restore")
        (is_row ~msg:"Full Restore moves up a row" (Some 4));
      let p = use p "Full Restore" in
      assert_that (Medicine_pocket_rows.held p) (is_held ~msg:"none left" []);
      assert_that (row pocket "Revive") (is_row ~msg:"not tracked" None)

let test_make_checks _ =
  let make items = Result.is_ok (Medicine_pocket_rows.make items) in
  assert_that
    (make
       [
         { name = "Full Restore"; row = 4; count = 0 };
         { name = "Max Potion"; row = 4; count = 2 };
       ])
    (equal_to ~msg:"an item not held takes no row" ~printer:string_of_bool true);
  assert_that
    (Medicine_pocket_rows.make
       [
         { name = "Full Restore"; row = 4; count = 1 };
         { name = "Max Potion"; row = 4; count = 2 };
       ]
    |> Result.map (fun _ -> ()))
    (equal_to ~msg:"two held items on one row"
       ~printer:[%show: (unit, string) result]
       (Error "Max Potion: row 4 is another medicine's"))

let () =
  run_test_tt_main
    ("medicine_pocket_rows"
    >::: [
           "rows_as_used" >:: test_rows_as_used;
           "make_checks" >:: test_make_checks;
         ])

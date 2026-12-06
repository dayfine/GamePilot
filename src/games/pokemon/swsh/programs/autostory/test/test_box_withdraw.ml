(* Unit tests for Swsh_autostory.Box_withdraw: the box-screen presses that take
   Box 1's Pokémon into the party, and the args they are read from. *)

open OUnit2
open Matchers
module Withdraw = Swsh_autostory.Box_withdraw

let show (b : Wire.button) =
  match b with
  | A -> "A"
  | Left -> "Left"
  | Right -> "Right"
  | Up -> "Up"
  | Down -> "Down"
  | _ -> "other"

let buttons ~box_slots ~party_size =
  Result.map
    (List.map (fun (m : Swsh_autostory.Box_deposit.move) -> show m.button))
    (Withdraw.presses ~box_slots ~party_size)

let holds expected =
  is_ok_and_holds (equal_to ~printer:(String.concat " ") expected)

let test_team_of_three _ =
  (* 03.01 boxed the level 65s at (0, 0), (1, 1) and (2, 2), and Slowpoke is
     alone in the party: each comes out onto the next party row, as played on
     console B. *)
  assert_that
    (buttons ~box_slots:[ (0, 0); (1, 1); (2, 2) ] ~party_size:1)
    (holds
       [
         "A";
         "A";
         "Left";
         "Down";
         "A";
         "Right";
         "Right";
         "A";
         "A";
         "Left";
         "Left";
         "Down";
         "A";
         "Right";
         "Right";
         "Right";
         "A";
         "A";
         "Left";
         "Left";
         "Left";
         "Down";
         "A";
       ])

let test_slot_above_the_cursor _ =
  (* The second Pokémon sits a row above the party row the first was dropped
     on: Right lands on box row 1, then Up to row 0. *)
  assert_that
    (buttons ~box_slots:[ (0, 1); (1, 0) ] ~party_size:1)
    (holds
       [
         "Down";
         "A";
         "A";
         "Left";
         "A";
         "Right";
         "Right";
         "Up";
         "A";
         "A";
         "Left";
         "Left";
         "Down";
         "Down";
         "A";
       ])

let fails_with msg = is_error_and_holds (equal_to ~printer:Fun.id msg)

let test_bad _ =
  assert_that
    (Withdraw.presses ~box_slots:[] ~party_size:1)
    (fails_with "box_slots is empty");
  assert_that
    (Withdraw.presses ~box_slots:[ (6, 0) ] ~party_size:1)
    (fails_with "box_slots must be in Box 1's 6 columns and 5 rows");
  assert_that
    (Withdraw.presses ~box_slots:[ (0, 0); (1, 0) ] ~party_size:5)
    (fails_with "the party has no room for box_slots")

let test_args _ =
  match
    Withdraw.args_of_json
      [
        ( "box_slots",
          `List [ `List [ `Int 0; `Int 0 ]; `List [ `Int 2; `Int 2 ] ] );
        ("party_size", `Int 1);
      ]
  with
  | Ok a ->
      assert_that a.box_slots (equal_to [ (0, 0); (2, 2) ]);
      assert_that a.party_size (equal_to 1)
  | Error e -> assert_failure e

let () =
  run_test_tt_main
    ("box_withdraw"
    >::: [
           "team of three" >:: test_team_of_three;
           "slot above the cursor" >:: test_slot_above_the_cursor;
           "bad" >:: test_bad;
           "args" >:: test_args;
         ])

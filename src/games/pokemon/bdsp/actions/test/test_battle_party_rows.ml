(* Unit tests for Battle_party_cursor: the in-battle Pokémon list's order at a
   battle's start, the order a restarted catcher is given, and how switches
   reorder it. *)

open OUnit2
open Matchers
open Bdsp_actions

let are_rows ~msg = equal_to ~msg ~printer:[%show: int list]
let is_row ~msg = equal_to ~msg ~printer:string_of_int
let are_checked ~msg = equal_to ~msg ~printer:[%show: (int list, string) result]

let test_lead_rows _ =
  assert_that
    (Battle_party_cursor.lead_rows ~party_size:6 ~lead:1)
    (are_rows ~msg:"lead 1: save order" [ 1; 2; 3; 4; 5; 6 ]);
  assert_that
    (Battle_party_cursor.lead_rows ~party_size:6 ~lead:3)
    (are_rows ~msg:"lead 3 swaps with slot 1" [ 3; 2; 1; 4; 5; 6 ])

let test_check_rows _ =
  assert_that
    (Battle_party_cursor.check_rows [ 6; 1; 3; 4; 5; 2 ])
    (are_checked ~msg:"a permutation" (Ok [ 6; 1; 3; 4; 5; 2 ]));
  assert_that
    (Battle_party_cursor.check_rows [ 1; 1; 3 ])
    (are_checked ~msg:"a repeat"
       (Error "party rows 1,1,3 are not slots 1..3 each once"));
  assert_that
    (Battle_party_cursor.check_rows [])
    (are_checked ~msg:"none" (Error "no party rows given"))

(* Console A, 2026-11-29: Venusaur (2) came in for Electrode (1), then
   Swampert (6) for Venusaur. Each switch swaps the list's rows, so Venusaur
   ends on row 5 and Electrode on row 1, where a list in save order would have
   Venusaur: a catcher that took row 1 for slot 2 sent in Electrode. *)
let test_switches_reorder_rows _ =
  let c = Battle_party_cursor.of_rows [ 1; 2; 3; 4; 5; 6 ] in
  assert_that
    (Battle_party_cursor.swap_to c 2)
    (is_row ~msg:"Venusaur from row 1" 1);
  assert_that
    (Battle_party_cursor.swap_to c 6)
    (is_row ~msg:"Swampert from row 5" 5);
  assert_that
    (Battle_party_cursor.rows c)
    (are_rows ~msg:"rows after the switches" [ 6; 1; 3; 4; 5; 2 ]);
  assert_that
    (Battle_party_cursor.swap_to c 2)
    (is_row ~msg:"Venusaur is on row 5, not row 1" 5);
  assert_that
    (Battle_party_cursor.active_slot c)
    (is_row ~msg:"Venusaur on the field" 2)

(* The same list given to a restarted catcher ([battle_rows=6,1,3,4,5,2]):
   save slot 2 is row 5 and the active Pokémon is Swampert. *)
let test_restart_rows _ =
  let c = Battle_party_cursor.of_rows [ 6; 1; 3; 4; 5; 2 ] in
  assert_that
    (Battle_party_cursor.active_slot c)
    (is_row ~msg:"Swampert on the field" 6);
  assert_that
    (Battle_party_cursor.swap_to c 2)
    (is_row ~msg:"Venusaur from row 5" 5);
  assert_that
    (Battle_party_cursor.rows c)
    (are_rows ~msg:"rows after" [ 2; 1; 3; 4; 5; 6 ])

let () =
  run_test_tt_main
    ("battle_party_rows"
    >::: [
           "lead_rows" >:: test_lead_rows;
           "check_rows" >:: test_check_rows;
           "switches_reorder_rows" >:: test_switches_reorder_rows;
           "restart_rows" >:: test_restart_rows;
         ])

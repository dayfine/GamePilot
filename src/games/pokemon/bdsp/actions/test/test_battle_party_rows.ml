(* Unit tests for Battle_party_cursor (the in-battle Pokémon list's order)
   and Medicine_pocket_rows (the Medicine pocket's rows as medicine is used
   up). *)

open Bdsp_actions

let assert_eq msg actual expected = if actual <> expected then failwith msg
let ints l = String.concat "," (List.map string_of_int l)

let test_lead_rows () =
  assert_eq "lead 1: save order"
    (Battle_party_cursor.lead_rows ~party_size:6 ~lead:1)
    [ 1; 2; 3; 4; 5; 6 ];
  assert_eq "lead 3 swaps with slot 1"
    (Battle_party_cursor.lead_rows ~party_size:6 ~lead:3)
    [ 3; 2; 1; 4; 5; 6 ]

let test_check_rows () =
  assert_eq "a permutation"
    (Battle_party_cursor.check_rows [ 6; 1; 3; 4; 5; 2 ])
    (Ok [ 6; 1; 3; 4; 5; 2 ]);
  assert_eq "a repeat"
    (Battle_party_cursor.check_rows [ 1; 1; 3 ])
    (Error "party rows 1,1,3 are not slots 1..3 each once");
  assert_eq "none"
    (Battle_party_cursor.check_rows [])
    (Error "no party rows given")

(* Console A, 2026-11-29: Venusaur (2) came in for Electrode (1), then
   Swampert (6) for Venusaur. Each switch swaps the list's rows, so Venusaur
   ends on row 5 and Electrode on row 1, where a list in save order would have
   Venusaur: a catcher that took row 1 for slot 2 sent in Electrode. *)
let test_switches_reorder_rows () =
  let c = Battle_party_cursor.of_rows [ 1; 2; 3; 4; 5; 6 ] in
  assert_eq "Venusaur from row 1" (Battle_party_cursor.swap_to c 2) 1;
  assert_eq "Swampert from row 5" (Battle_party_cursor.swap_to c 6) 5;
  assert_eq
    ("rows after the switches: " ^ ints (Battle_party_cursor.rows c))
    (Battle_party_cursor.rows c)
    [ 6; 1; 3; 4; 5; 2 ];
  assert_eq "Venusaur is on row 5, not row 1"
    (Battle_party_cursor.swap_to c 2)
    5;
  assert_eq "Venusaur on the field" (Battle_party_cursor.active_slot c) 2

(* The same list given to a restarted catcher ([battle_rows=6,1,3,4,5,2]):
   save slot 2 is row 5 and the active Pokémon is Swampert. *)
let test_restart_rows () =
  let c = Battle_party_cursor.of_rows [ 6; 1; 3; 4; 5; 2 ] in
  assert_eq "Swampert on the field" (Battle_party_cursor.active_slot c) 6;
  assert_eq "Venusaur from row 5" (Battle_party_cursor.swap_to c 2) 5;
  assert_eq "rows after" (Battle_party_cursor.rows c) [ 2; 1; 3; 4; 5; 6 ]

let pocket =
  Result.get_ok
    (Medicine_pocket_rows.make
       [
         { name = "Full Restore"; row = 5; count = 1 };
         { name = "Max Potion"; row = 4; count = 2 };
       ])

let test_medicine_rows () =
  let row = Medicine_pocket_rows.row in
  assert_eq "Full Restore on row 5" (row pocket "Full Restore") (Some 5);
  let p = Medicine_pocket_rows.use pocket "Max Potion" in
  assert_eq "one Max Potion left: still row 5" (row p "Full Restore") (Some 5);
  let p = Medicine_pocket_rows.use p "Max Potion" in
  assert_eq "Max Potions gone" (row p "Max Potion") None;
  assert_eq "Full Restore moves up a row" (row p "Full Restore") (Some 4);
  let p = Medicine_pocket_rows.use p "Full Restore" in
  assert_eq "Full Restores gone" (row p "Full Restore") None;
  assert_eq "unknown" (row pocket "Revive") None;
  assert_eq "an item not held takes no row"
    (Result.is_ok
       (Medicine_pocket_rows.make
          [
            { name = "Full Restore"; row = 4; count = 0 };
            { name = "Max Potion"; row = 4; count = 2 };
          ]))
    true;
  assert_eq "two held items on one row"
    (Medicine_pocket_rows.make
       [
         { name = "Full Restore"; row = 4; count = 1 };
         { name = "Max Potion"; row = 4; count = 2 };
       ])
    (Error "Max Potion: row 4 is another medicine's")

let () =
  test_lead_rows ();
  test_check_rows ();
  test_switches_reorder_rows ();
  test_restart_rows ();
  test_medicine_rows ();
  print_endline "OK"

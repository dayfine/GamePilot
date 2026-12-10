(* Main_menu_cursor.step: the fork's MainMenuDetector::move_cursor's press
   from where the cursor is toward a place; and lead_card_with over a fake
   menu, from wherever the game left the cursor. *)

open OUnit2
open Matchers
module C = Sv_actions.Main_menu_cursor

let left row : C.place = { side = Left; row }
let right row : C.place = { side = Right; row }

let press name ~at ~target want =
  name >:: fun _ ->
  assert_that (C.step ~at ~target)
    (equal_to
       ~printer:(Option.fold ~none:"none" ~some:Wire.string_of_button)
       want)

(* A fake menu: the party column's 7 rows (6 cards and the ride) and the
   list's 6, each wrapping. The cursor starts on [side], the party column's on
   [party_row] (the game remembers it, so Left from the list lands there). The
   list's row reads 0, as on the Switch. [read] false: the menu is not read;
   [moves] false: presses do nothing. Also the presses made, in order. *)
let fake_game_steps ?(read = true) ?(moves = true) ~(side : C.side) ~party_row
    () =
  let side = ref side and left_row = ref party_row and right_row = ref 0 in
  let presses = ref [] in
  let wrap rows r = (r + rows) mod rows in
  let move (b : Wire.button) =
    match (b, !side) with
    | Left, _ -> side := Left
    | Right, _ -> side := Right
    | Up, Left -> left_row := wrap 7 (!left_row - 1)
    | Down, Left -> left_row := wrap 7 (!left_row + 1)
    | Up, Right -> right_row := wrap 6 (!right_row - 1)
    | Down, Right -> right_row := wrap 6 (!right_row + 1)
    | _ -> ()
  in
  let press b =
    presses := b :: !presses;
    if moves then move b
  in
  let read_place () =
    match (read, !side) with
    | false, _ -> None
    | true, Left -> Some (left !left_row)
    | true, Right -> Some (right 0)
  in
  let steps : C.game_steps = { read_place; press; settle = ignore } in
  (steps, fun () -> List.rev !presses)

let buttons bs = String.concat " " (List.map Wire.string_of_button bs)

let to_lead name ~side ~party_row want =
  name >:: fun _ ->
  let steps, presses = fake_game_steps ~side ~party_row () in
  assert_that (C.lead_card_with steps) (equal_to (Ok ()));
  assert_that (presses ()) (equal_to ~printer:buttons want)

let fails name ?read ?moves want =
  name >:: fun _ ->
  let steps, _ = fake_game_steps ?read ?moves ~side:Right ~party_row:1 () in
  assert_that (C.lead_card_with steps) (equal_to (Error want))

let () =
  run_test_tt_main
    ("SV main menu cursor"
    >::: [
           press "at the target: nothing" ~at:(left 0) ~target:C.lead_card None;
           press "the list to the party: Left" ~at:(right 3) ~target:(left 0)
             (Some Wire.Left);
           press "the party to the list: Right" ~at:(left 2) ~target:(right 0)
             (Some Wire.Right);
           press "third card to the lead: Up" ~at:(left 2) ~target:C.lead_card
             (Some Wire.Up);
           press "4 rows above on the party's 7: Down (wraps)" ~at:(left 4)
             ~target:C.lead_card (Some Wire.Down);
           press "Save to Bag: Down (wraps on the list's 6)" ~at:(right 5)
             ~target:(right 0) (Some Wire.Down);
           press "Boxes to Bag: Up" ~at:(right 1) ~target:(right 0)
             (Some Wire.Up);
           to_lead "on the lead's card: no press" ~side:Left ~party_row:0 [];
           to_lead "on card 2: Up" ~side:Left ~party_row:1 [ Up ];
           to_lead "on card 3: Up, Up" ~side:Left ~party_row:2 [ Up; Up ];
           to_lead "on card 5: Down past card 6 and the ride (wraps)" ~side:Left
             ~party_row:4 [ Down; Down; Down ];
           to_lead "the list, the party's cursor on card 2: Left, Up"
             ~side:Right ~party_row:1 [ Left; Up ];
           to_lead "the list, the party's cursor on card 3: Left, Up, Up"
             ~side:Right ~party_row:2 [ Left; Up; Up ];
           fails "the menu not read" ~read:false
             "the main menu's cursor is not read.";
           fails "a cursor that does not move" ~moves:false
             "the main menu's cursor is not on the lead's card after 20 moves.";
         ])

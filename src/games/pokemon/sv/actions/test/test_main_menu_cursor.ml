(* Main_menu_cursor.step: the fork's MainMenuDetector::move_cursor's press
   from where the cursor is toward a place. *)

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
         ])

(* Slot_machine's walk on pret's CeladonCity_GameCorner: from the coins clerk's
   spot to the seat of SlotMachine7, which answers a player facing west, and
   back. *)

open OUnit2
open Matchers
open Frlg_overworld
module W = Frlg_overworld_fixtures.Frlg_world

let world = W.world [ "CeladonCity_GameCorner" ]
let corner x y = W.place world "CeladonCity_GameCorner" x y

let walk from legs =
  List.fold_left
    (fun at d ->
      match Frlg_steps.press world at d with
      | Some (s : _ Grid_planning.Leg.step) -> s.next
      | None -> assert_failure "a leg is blocked")
    from legs

let text = W.place_text world

let test_to_seat _ =
  let seat = walk (corner 6 4) Frlg_actions.Slot_machine.to_seat in
  assert_that (text seat) (equal_to (text (corner 7 6)))

let test_machine_ahead _ =
  assert_bool "the machine blocks"
    (Option.is_none
       (Frlg_steps.press world (corner 7 6) Frlg_actions.Slot_machine.seat_faces))

let test_back_to_clerk _ =
  let back = walk (corner 7 6) Frlg_actions.Slot_machine.to_clerk in
  assert_that (text back) (equal_to (text (corner 6 4)))

let suite =
  "slot_seat"
  >::: [
         "clerk to seat" >:: test_to_seat;
         "the machine is ahead" >:: test_machine_ahead;
         "seat to clerk" >:: test_back_to_clerk;
       ]

let () = run_test_tt_main suite

(* Party_actions.on_member_menu on a Scripted_screen: the member whose menu is
   open when the body runs, also when a stray A has opened another's first. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

(* The slot whose menu was open when the body ran, and the failure's code. *)
type choice = { ran_on : int option; failure : string option } [@@deriving show]

(* What a press does: A opens the menu of the slot under the cursor when
   [a_opens], B closes an open menu when [b_closes]. *)
type menus = { a_opens : bool; b_closes : bool }

let working = { a_opens = true; b_closes = true }

(* [opened] is the slot whose menu is open. *)
let party_screen menus opened screen (p : S.press) =
  let show s = S.show screen ~at_ms:(p.at_ms + 200) s in
  match (p.buttons, S.screen_at screen p.at_ms) with
  | [ Wire.A ], S.Party slot when menus.a_opens ->
      opened := slot;
      show (S.Member_menu 0)
  | [ Wire.B ], S.Member_menu _ when menus.b_closes -> show (S.Party !opened)
  | _ -> ()

let stray_menu_ms = 100
let wanted_slot = 5

(* The party with its cursor on slot 1; with [stray], slot 1's menu opens
   [stray_menu_ms] later with no press of ours. *)
let choose ?(menus = working) ~stray () =
  let opened = ref 1 and ran_on = ref None in
  let screen = S.create ~react:(party_screen menus opened) () in
  S.show screen ~at_ms:0 (S.Party 1);
  if stray then S.show screen ~at_ms:stray_menu_ms (S.Member_menu 0);
  let result =
    S.run screen (fun () ->
        Menu_input.run (fun () ->
            Party_actions.on_member_menu wanted_slot (fun () ->
                ran_on := Some !opened)))
  in
  let failure = match result with Ok () -> None | Error c -> Some c.code in
  { ran_on = !ran_on; failure }

let is_choice = equal_to ~printer:show_choice
let on_wanted_slot = { ran_on = Some wanted_slot; failure = None }
let failed code = { ran_on = None; failure = Some code }

let test_party_shows _ =
  assert_that (choose ~stray:false ()) (is_choice on_wanted_slot)

let test_other_menu_open _ =
  assert_that (choose ~stray:true ()) (is_choice on_wanted_slot)

let test_other_menu_stays _ =
  assert_that
    (choose ~menus:{ working with b_closes = false } ~stray:true ())
    (is_choice (failed "not_closed"))

let test_no_menu_opens _ =
  assert_that
    (choose ~menus:{ working with a_opens = false } ~stray:false ())
    (is_choice (failed "no_member_menu"))

let () =
  run_test_tt_main
    ("member_menu_choice"
    >::: [
           "the party shows: the slot's menu" >:: test_party_shows;
           "another member's menu is open: closed, then the slot's"
           >:: test_other_menu_open;
           "another member's menu that does not close fails"
           >:: test_other_menu_stays;
           "no menu opens: the first failure is passed on"
           >:: test_no_menu_opens;
         ])

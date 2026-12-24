(* Party_actions.on_member_menu on a Scripted_screen: the member whose menu is
   open when the body runs, also when a stray A has opened another's first. *)

open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

let case name input expectation = { Table_test.name; input; expectation }

(* A on a slot opens its menu, B on the menu goes back to the party unless
   [b_closes] is false; [opened] is the slot whose menu is open. *)
let party_screen ~b_closes opened screen (p : S.press) =
  let show s = S.show screen ~at_ms:(p.at_ms + 200) s in
  match (p.buttons, S.screen_at screen p.at_ms) with
  | [ Wire.A ], S.Party slot ->
      opened := slot;
      show (S.Member_menu 0)
  | [ Wire.B ], S.Member_menu _ when b_closes -> show (S.Party !opened)
  | _ -> ()

let stray_menu_ms = 100

(* The party with its cursor on slot 1; with [stray], slot 1's menu opens
   [stray_menu_ms] later with no press of ours. *)
let choose ?(b_closes = true) ~stray slot () =
  let opened = ref 1 and ran_on = ref "no body" in
  let screen = S.create ~react:(party_screen ~b_closes opened) () in
  S.show screen ~at_ms:0 (S.Party 1);
  if stray then S.show screen ~at_ms:stray_menu_ms (S.Member_menu 0);
  let result =
    S.run screen (fun () ->
        Menu_input.run (fun () ->
            Party_actions.on_member_menu slot (fun () ->
                ran_on := Printf.sprintf "body on slot %d" !opened)))
  in
  match result with
  | Ok () -> !ran_on
  | Error c -> Printf.sprintf "%s; failed %s" !ran_on c.code

let () =
  Table_test.run "member_menu_choice"
    [
      case "the party shows: the slot's menu" (choose ~stray:false 5)
        "body on slot 5";
      case "another member's menu is open: closed, then the slot's menu"
        (choose ~stray:true 5) "body on slot 5";
      case "another member's menu that does not close fails"
        (choose ~b_closes:false ~stray:true 5)
        "no body; failed not_closed";
    ]

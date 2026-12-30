(* Ship_healing and Healing_plan, against a menu that answers the presses
   (Scripted_menu). *)

open OUnit2
open Matchers
open Scripted_menu
open Scripted_party
module Healing = Octopath0_actions.Ship_healing
module Place = Octopath0_readers.Party_place

type healing = Healing.result = {
  money : int;
  fallen : int;
  sp_spent : int;
  items_used : int;
  sp_found : int;
  sp_left : int;
  fit : (unit, string) result;
}
[@@deriving show, test_matcher]

let front row : Place.t = { row; side = Front }
let back row : Place.t = { row; side = Back }
let number = equal_to ~printer:string_of_int
let did actions = equal_to ~printer:[%show: Scripted_menu.action list] actions

(* Healing [game] does [actions], in order, and leaves a fit party. *)
let heals game actions ~fallen ~sp_spent _ =
  let result = Healing.heal ~setup (steps game) in
  assert_that (Scripted_menu.actions game) (did actions);
  assert_that result
    (is_ok_and_holds
       (match_healing ~money:(number 298991) ~fallen:(number fallen)
          ~sp_spent:(number sp_spent) ~items_used:__ ~sp_found:__ ~sp_left:__
          ~fit:is_ok));
  assert_that (closed game) (equal_to ~printer:string_of_bool true)

let stops game actions ~why _ =
  let result = Healing.heal ~setup (steps game) in
  assert_that (Scripted_menu.actions game) (did actions);
  assert_that result (is_error_and_holds (equal_to ~printer:Fun.id why))

let test_counts_items _ =
  let game = start ~sp:[ (healer, 16) ] () in
  assert_that
    (Healing.heal ~setup (steps game))
    (is_ok_and_holds (field (fun r -> r.Healing.items_used) (number 1)))

let tests =
  [
    "does nothing for a whole party"
    >:: heals (start ()) [] ~fallen:0 ~sp_spent:0;
    "heals the front until it is nearly full"
    >:: heals
          (start ~hp:[ (healer, 700); (fighter 3, 1500) ] ())
          [ Casts healer; Casts healer ]
          ~fallen:0 ~sp_spent:24;
    "revives everyone first"
    >:: heals
          (start ~hp:[ (healer, 0); (fighter 2, 0) ] ())
          [ Casts reviver; Casts reviver; Casts healer; Casts healer ]
          ~fallen:2 ~sp_spent:72;
    "brings a hurt back member forward and home again"
    >:: heals
          (start ~hp:[ (reserve 4, 1000); (healer, 1000) ] ())
          [
            Swaps (front 1, back 3);
            Casts healer;
            Casts healer;
            Swaps (front 1, back 3);
          ]
          ~fallen:0 ~sp_spent:24;
    "brings several hurt back members forward"
    >:: heals
          (start ~hp:[ (reviver, 1500); (reserve 3, 1500) ] ())
          [
            Swaps (front 1, back 0);
            Swaps (front 2, back 2);
            Casts healer;
            Swaps (front 1, back 0);
            Swaps (front 2, back 2);
          ]
          ~fallen:0 ~sp_spent:12;
    "heals a hurt front before bringing the back forward"
    >:: heals
          (start
             ~hp:
               [
                 (fighter 2, 1500);
                 (fighter 3, 1500);
                 (fighter 4, 1500);
                 (reserve 3, 1500);
               ]
             ())
          [
            Casts healer;
            Swaps (front 1, back 2);
            Casts healer;
            Swaps (front 1, back 2);
          ]
          ~fallen:0 ~sp_spent:24;
    "puts members found away from home back"
    >:: heals
          (start ~at:[ (reserve 3, front 2); (fighter 3, back 2) ] ())
          [ Swaps (front 2, back 2) ]
          ~fallen:0 ~sp_spent:0;
    "gives the fallen second healer an olive"
    >:: heals
          (start ~hp:[ (reviver, 0) ] ())
          [
            Uses (Revive_olive, back 0);
            Swaps (front 1, back 0);
            Casts healer;
            Casts healer;
            Swaps (front 1, back 0);
          ]
          ~fallen:1 ~sp_spent:24;
    "gives the second healer a plum when she cannot pay"
    >:: heals
          (start ~hp:[ (fighter 2, 0) ] ~sp:[ (reviver, 23) ] ())
          [ Uses (Sp_plum, back 0); Casts reviver; Casts healer; Casts healer ]
          ~fallen:1 ~sp_spent:48;
    "gives the healer plums until he can pay for a round"
    >:: heals
          (start ~sp:[ (healer, 16) ] ())
          [ Uses (Sp_plum, front 0) ]
          ~fallen:0 ~sp_spent:0;
    "gives the healer a plum to heal the front"
    >:: heals
          (start ~hp:[ (fighter 3, 1500) ] ~sp:[ (healer, 11) ] ())
          [ Uses (Sp_plum, front 0); Casts healer ]
          ~fallen:0 ~sp_spent:12;
    "counts the items it used" >:: test_counts_items;
    "stops when the plums are used up"
    >:: stops
          (start ~sp:[ (healer, 16) ] ~bag:[] ())
          [] ~why:"the bag shows no 恢復SP的李子";
    "stops when two members did not change places"
    >:: stops
          (start ~hp:[ (reserve 4, 1000) ] ~swaps_work:false ())
          [ Swaps (front 1, back 3) ]
          ~why:"the two members did not change places";
  ]

let () = run_test_tt_main ("ship_healing" >::: tests)

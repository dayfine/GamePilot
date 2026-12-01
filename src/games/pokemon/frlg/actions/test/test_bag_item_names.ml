(* Bag_items.display_name: a plan's slug finds the game's name in a pocket
   even where the game runs words together (THUNDERSTONE for thunder-stone:
   dex_evolutions 11 failed "thunder-stone is no item name" on console B,
   2026-11-30). *)

open OUnit2
open Matchers
open Frlg_actions

let names =
  [ "WATER STONE"; "THUNDERSTONE"; "KING'S ROCK"; "POKé BALL"; "TINYMUSHROOM" ]

let finds slug name =
  slug >:: fun _ ->
  assert_that
    (Bag_items.display_name names slug)
    (equal_to ~printer:[%show: string option] (Some name))

let tests =
  [
    finds "water-stone" "WATER STONE";
    finds "thunder-stone" "THUNDERSTONE";
    finds "kings-rock" "KING'S ROCK";
    finds "poke-ball" "POKé BALL";
    finds "tiny-mushroom" "TINYMUSHROOM";
    ( "an item not in the pocket: none" >:: fun _ ->
      assert_that
        (Bag_items.display_name names "moon-stone")
        (equal_to ~printer:[%show: string option] None) );
  ]

let () = run_test_tt_main ("bag item names" >::: tests)

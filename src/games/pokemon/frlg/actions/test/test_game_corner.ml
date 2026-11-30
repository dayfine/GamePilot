(* Game_corner: how many coins a purchase buys, whether the money pays, and the
   Coin Case's count after buying against before. *)

open OUnit2
open Matchers
open Frlg_actions

let test_rose_by_the_coins _ =
  assert_that
    (Game_corner.bought ~before:170 ~coins:3300 ~after:3470)
    (equal_to true)

let test_unchanged _ =
  assert_that
    (Game_corner.bought ~before:170 ~coins:3300 ~after:170)
    (equal_to false)

let test_short _ =
  assert_that
    (Game_corner.bought ~before:0 ~coins:3300 ~after:3000)
    (equal_to false)

module G = Game_corner

let test_coins_whatever_held _ =
  assert_that (G.to_buy ~held:170 (G.Coins 200)) (equal_to 200)

let test_up_to_counts_held _ =
  assert_that (G.to_buy ~held:170 (G.Up_to 5600)) (equal_to 5450)

let test_up_to_rounds_up _ =
  assert_that (G.to_buy ~held:175 (G.Up_to 5600)) (equal_to 5450)

let test_up_to_held_already _ =
  assert_that (G.to_buy ~held:6000 (G.Up_to 5600)) (equal_to 0)

let test_affordable _ =
  assert_that (G.affordable ~money:113_492 5450) (equal_to true)

let test_not_affordable _ =
  assert_that (G.affordable ~money:692 5450) (equal_to false)

let () =
  run_test_tt_main
    ("game_corner"
    >::: [
           "rose by the coins bought" >:: test_rose_by_the_coins;
           "unchanged: none bought" >:: test_unchanged;
           "short: some batches refused" >:: test_short;
           "coins: whatever is held" >:: test_coins_whatever_held;
           "up_to: counts the coins held" >:: test_up_to_counts_held;
           "up_to: rounds up to a batch" >:: test_up_to_rounds_up;
           "up_to: none when held already" >:: test_up_to_held_already;
           "affordable" >:: test_affordable;
           "not affordable" >:: test_not_affordable;
         ])

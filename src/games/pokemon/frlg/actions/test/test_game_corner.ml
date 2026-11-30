(* Game_corner.bought: the Coin Case's count after buying against before. *)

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

let () =
  run_test_tt_main
    ("game_corner"
    >::: [
           "rose by the coins bought" >:: test_rose_by_the_coins;
           "unchanged: none bought" >:: test_unchanged;
           "short: some batches refused" >:: test_short;
         ])

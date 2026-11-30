(* Mart_sell.to_sell: how many go, given the bag's count and what stays. *)

open OUnit2
open Matchers
open Frlg_actions

let plan quantity keep = { Mart_sell.item = "rare-candy"; quantity; keep }
let sells ~count p = Mart_sell.to_sell ~count p

let test_to_sell _ =
  assert_that (sells ~count:67 (plan 47 37)) (equal_to 30);
  assert_that (sells ~count:99 (plan 47 37)) (equal_to 47);
  assert_that (sells ~count:30 (plan 47 37)) (equal_to 0);
  assert_that (sells ~count:5 (plan 47 0)) (equal_to 5)

let () = run_test_tt_main ("mart_sell" >::: [ "to_sell" >:: test_to_sell ])

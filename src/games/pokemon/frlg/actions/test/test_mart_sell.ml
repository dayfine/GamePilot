(* Mart_sell: how many go, given the bag's count and what stays, and the
   program's options in place of the plan's counts. *)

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

let declared =
  [
    {
      Run_options.key = "sell-rare-candy";
      value = Int_range (0, 99);
      presence = Optional;
      doc = "sell";
    };
    {
      Run_options.key = "keep-rare-candy";
      value = Int_range (0, 999);
      presence = Optional;
      doc = "keep";
    };
  ]

let with_options pairs =
  Mart_sell.apply_options
    (Result.get_ok (Run_options.check declared pairs))
    (plan 47 20)

let test_options_replace _ =
  assert_that
    (with_options [ ("sell-rare-candy", "30"); ("keep-rare-candy", "10") ])
    (equal_to (plan 30 10))

let test_no_options_keep_plan _ =
  assert_that (with_options []) (equal_to (plan 47 20))

let () =
  run_test_tt_main
    ("mart_sell"
    >::: [
           "to_sell" >:: test_to_sell;
           "options replace the plan's counts" >:: test_options_replace;
           "no options: the plan's counts" >:: test_no_options_keep_plan;
         ])

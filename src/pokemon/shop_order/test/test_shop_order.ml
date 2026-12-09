(* A shop order: a line's row and price from the stock (none for an item the
   stock does not sell), the budget cutting the line it runs out on and
   dropping what it cannot cover, no cut without a budget, and the order's
   log line. *)

open OUnit2
open Matchers
open Shop_order

let stock =
  [
    { item = "poke-ball"; price = 200 };
    { item = "potion"; price = 200 };
    { item = "super-potion"; price = 700 };
    { item = "full-heal"; price = 400 };
  ]

let line line_item quantity = { line_item; quantity }
let buy_of row item quantity price = { row; item; quantity; price }
let buys = equal_to ~printer:buys_to_string

let buy_is l want _ =
  assert_that (buy stock l)
    (equal_to
       ~printer:(Option.fold ~none:"none" ~some:(fun b -> buys_to_string [ b ]))
       want)

let cut_is ?budget given want _ = assert_that (cut ~budget given) (buys want)

let order =
  [
    buy_of 2 "super-potion" 6 700;
    buy_of 3 "full-heal" 4 400;
    buy_of 1 "potion" 1 200;
  ]

let tests =
  [
    "a line's row and price from the stock"
    >:: buy_is (line "full-heal" 4) (Some (buy_of 3 "full-heal" 4 400));
    "an item the stock does not sell has no buy"
    >:: buy_is (line "super-potoin" 1) None;
    "no budget: every line whole" >:: cut_is order order;
    "a budget cuts the line it runs out on and drops the rest"
    >:: cut_is ~budget:3000 order
          [ buy_of 2 "super-potion" 4 700; buy_of 1 "potion" 1 200 ];
    "a budget that covers nothing buys nothing"
    >:: cut_is ~budget:100 [ buy_of 2 "super-potion" 1 700 ] [];
    ( "cost is quantity times price" >:: fun _ ->
      assert_that
        (cost (buy_of 2 "super-potion" 6 700))
        (equal_to ~printer:string_of_int 4200) );
    ( "the log line" >:: fun _ ->
      assert_that
        (buys_to_string [ buy_of 1 "retro-mail" 2 50; buy_of 0 "potion" 1 300 ])
        (equal_to ~printer:Fun.id
           "2 retro-mail (row 1, $100); 1 potion (row 0, $300)") );
    ( "no buys log as nothing" >:: fun _ ->
      assert_that (buys_to_string []) (equal_to ~printer:Fun.id "nothing") );
  ]

let () = run_test_tt_main ("shop order" >::: tests)

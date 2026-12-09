(* The Pokémon Center stock table and a plan's mart lines: the table loads,
   the stock for a badge count is the latest entry up to it, a placeholder
   entry is refused, lines get their rows and prices in the plan's order, the
   budget cuts them as FRLG's Mart plan does, and the errors for an unknown
   item, a quantity out of range, a negative budget, no lines and a malformed
   table. *)

open OUnit2
open Matchers
module Stock = Sv_mart_stock.Mart_stock
module Order = Sv_rules.Mart_order

let table_json =
  {|{
  "format": "gamepilot-sv-mart-stock/1",
  "game": "sv",
  "stocks": [
    {"badges": 0, "seen": true, "stock": [
      {"item": "poke-ball", "price": 200},
      {"item": "potion", "price": 200}]},
    {"badges": 2, "seen": true, "stock": [
      {"item": "poke-ball", "price": 200},
      {"item": "potion", "price": 200},
      {"item": "super-potion", "price": 700},
      {"item": "full-heal", "price": 400}]},
    {"badges": 4, "stock": [
      {"item": "hyper-potion", "price": 1500}]}
  ]
}|}

let parse s = Stock.parse ~source:"t.json" (Yojson.Safe.from_string s)
let table = Result.get_ok (parse table_json)
let items stock = List.map (fun (s : Stock.stock_item) -> s.item) stock
let names = equal_to ~printer:(String.concat ", ")

let stock_is badges want _ =
  assert_that
    (Result.map items (Stock.stock table ~badges))
    (is_ok_and_holds (names want))

let refused_stock badges message _ =
  assert_that
    (Stock.stock table ~badges)
    (is_error_and_holds (equal_to ~printer:Fun.id message))

let three = Result.get_ok (Stock.stock table ~badges:3)
let line line_item quantity = { Stock.line_item; quantity }

let order ?budget lines =
  Result.map Order.to_string (Stock.order three ~badges:3 ~budget lines)

let order_is ?budget lines want _ =
  assert_that (order ?budget lines)
    (is_ok_and_holds (equal_to ~printer:Fun.id want))

let order_refused ?budget lines message _ =
  assert_that (order ?budget lines)
    (is_error_and_holds (equal_to ~printer:Fun.id message))

let parse_refused json message _ =
  assert_that (parse json)
    (is_error_and_holds (equal_to ~printer:Fun.id message))

let tests =
  [
    ( "the table loads" >:: fun _ ->
      assert_that (Stock.load ()) (is_ok_and_holds (fun _ -> ())) );
    "no badges: the first entry" >:: stock_is 0 [ "poke-ball"; "potion" ];
    "three badges: the latest entry up to them"
    >:: stock_is 3 [ "poke-ball"; "potion"; "super-potion"; "full-heal" ];
    "a placeholder entry refused"
    >:: refused_stock 5
          "the Pokémon Center stock for 4 badges is a placeholder (TBD), not \
           yet read off a console.";
    "rows and prices in the plan's order"
    >:: order_is
          [ line "full-heal" 4; line "super-potion" 6 ]
          "mart (3 badges): 4 full-heal (row 3, $1600); 6 super-potion (row 2, \
           $4200)";
    "a budget cuts the line it runs out on and drops the rest"
    >:: order_is ~budget:3000
          [ line "super-potion" 6; line "full-heal" 4; line "potion" 1 ]
          "mart (3 badges, budget $3000): 4 super-potion (row 2, $2800); 1 \
           potion (row 1, $200)";
    "a budget that covers nothing buys nothing"
    >:: order_is ~budget:100
          [ line "super-potion" 1 ]
          "mart (3 badges, budget $100): nothing";
    "an item the stock does not sell refused"
    >:: order_refused
          [ line "super-potoin" 1 ]
          "no Pokémon Center item \"super-potoin\"; did you mean super-potion?";
    "a quantity of 0 refused"
    >:: order_refused [ line "potion" 0 ] "quantity of potion is 0, not 1-999.";
    "a quantity over 999 refused"
    >:: order_refused
          [ line "potion" 1000 ]
          "quantity of potion is 1000, not 1-999.";
    "a negative budget refused"
    >:: order_refused ~budget:(-1)
          [ line "potion" 1 ]
          "budget must be at least 0.";
    "no lines refused" >:: order_refused [] "items is empty.";
    "another format refused"
    >:: parse_refused {|{"format": "x", "stocks": []}|}
          "t.json: format is \"x\", not \"gamepilot-sv-mart-stock/1\".";
    "an empty stock refused"
    >:: parse_refused
          {|{"format": "gamepilot-sv-mart-stock/1", "stocks": [{"badges": 0, "stock": []}]}|}
          "t.json: stocks[0].stock is empty.";
  ]

let () = run_test_tt_main ("sv mart stock" >::: tests)

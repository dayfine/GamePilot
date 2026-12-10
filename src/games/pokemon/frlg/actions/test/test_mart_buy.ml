(* Mart_buy on a fake Mart: the quantity box as menu_helpers.c moves it, capped
   at what the money buys (shop.c), taps the box drops, and the money charged
   for the quantity the box shows when YES goes in. *)

open OUnit2
open Matchers
open Frlg_actions

type fake = {
  mutable money : int;
  mutable box : int option;  (** the quantity box, while it shows *)
  mutable most : int;
  mutable price : int;
  mutable drops : int;  (** taps still to be dropped *)
  mutable clock : float;
  mutable asked : int;
  mutable bought : (string * int) list;
  mutable logs : string list;
}

let fake ?(drops = 0) money =
  {
    money;
    box = None;
    most = 0;
    price = 0;
    drops;
    clock = 0.;
    asked = 0;
    bought = [];
    logs = [];
  }

let stock = [ ("great-ball", 600); ("full-restore", 3000); ("revive", 1500) ]

let buy item quantity : Mart_plan.buy =
  let rec row i = function
    | (name, price) :: rest ->
        if name = item then (i, price) else row (i + 1) rest
    | [] -> assert false
  in
  let row, price = row 0 stock in
  { row; item; quantity; price }

let tap f (b : Wire.button) =
  f.clock <- f.clock +. 320.;
  match f.box with
  | Some q when f.drops > 0 ->
      f.drops <- f.drops - 1;
      f.box <- Some q
  | Some q ->
      f.box <-
        Some
          (match b with
          | Up -> if q >= f.most then 1 else q + 1
          | Down -> if q <= 1 then f.most else q - 1
          | Right -> min f.most (q + 10)
          | Left -> max 1 (q - 10)
          | _ -> q)
  | None -> ()

let steps f : Mart_buy.game_steps =
  {
    read_money = (fun () -> Some f.money);
    read_quantity = (fun () -> f.box);
    ask_how_many =
      (fun ~cursor:_ ~row ->
        f.asked <- f.asked + 1;
        f.price <- snd (List.nth stock row);
        f.most <- min 99 (f.money / f.price);
        f.box <- Some 1);
    tap = tap f;
    confirm =
      (fun item ->
        let q = Option.get f.box in
        f.money <- f.money - (q * f.price);
        f.bought <- (item, q) :: f.bought;
        f.box <- None);
    wait = (fun ms -> f.clock <- f.clock +. float ms);
    now_ms = (fun () -> f.clock);
    log = (fun s -> f.logs <- s :: f.logs);
  }

let code = function
  | Ok () -> "ok"
  | Error (c : Pokemon_engine.Failure.cause) -> c.code ^ ": " ^ c.detail

let test_buys_and_checks_money _ =
  let f = fake 50000 in
  let r =
    Mart_buy.buy_all (steps f) [ buy "full-restore" 8; buy "revive" 12 ]
  in
  assert_that (code r) (equal_to "ok");
  assert_that (List.rev f.bought)
    (equal_to [ ("full-restore", 8); ("revive", 12) ]);
  assert_that f.money (equal_to 8000);
  assert_that (List.hd f.logs)
    (equal_to "Mart: bought 12 revive for $18000; $8000 left.")

(* Console, 2026-12-10: $26,064 and 25 Full Restores ($75,000) asked for. *)
let test_short_of_money_before_any_press _ =
  let f = fake 26064 in
  let r =
    Mart_buy.buy_all (steps f) [ buy "full-restore" 25; buy "revive" 4 ]
  in
  assert_that (code r)
    (equal_to "mart_short_of_money: need $81000, have $26064");
  assert_that f.asked (equal_to 0);
  assert_that f.bought (equal_to [])

let test_short_of_money_repeats _ =
  match Mart_buy.short_of_money ~money:100 [ buy "revive" 1 ] with
  | Error c -> assert_that c.repeats (equal_to true)
  | Ok () -> assert_failure "not short"

(* Console, 2026-12-10: every tap of the quantity dropped, "bought 6 revive"
   for 1. Dropped taps are tapped again until the box reads the quantity. *)
let test_dropped_taps_tapped_again _ =
  let f = fake ~drops:3 20000 in
  let r = Mart_buy.buy_all (steps f) [ buy "revive" 6 ] in
  assert_that (code r) (equal_to "ok");
  assert_that f.bought (equal_to [ ("revive", 6) ]);
  assert_that f.money (equal_to 11000)

let test_box_that_never_moves_fails_unbought _ =
  let f = fake ~drops:1000 20000 in
  let r = Mart_buy.buy_all (steps f) [ buy "revive" 6 ] in
  assert_that (code r)
    (equal_to "mart_quantity: the quantity stays at 1, not 6");
  assert_that f.bought (equal_to [])

let test_money_not_dropping_fails _ =
  let f = fake 20000 in
  let s = steps f in
  let r =
    Mart_buy.buy_all
      { s with confirm = (fun _ -> f.box <- None) }
      [ buy "revive" 2 ]
  in
  assert_that (code r)
    (equal_to
       "mart_not_paid: 2 revive: the money went from $20000 to $20000, not \
        $17000")

let test_money_unread _ =
  let f = fake 20000 in
  let r =
    Mart_buy.buy_all
      { (steps f) with read_money = (fun () -> None) }
      [ buy "revive" 2 ]
  in
  assert_that (code r)
    (equal_to "mart_money_unread: the MONEY box does not read")

let test_box_unread _ =
  let f = fake 20000 in
  let r =
    Mart_buy.buy_all
      { (steps f) with read_quantity = (fun () -> None) }
      [ buy "revive" 2 ]
  in
  assert_that (code r)
    (equal_to "mart_quantity_unread: the quantity box did not read")

let test_most _ =
  assert_that (Mart_buy.most ~money:26064 ~price:3000) (equal_to 8);
  assert_that (Mart_buy.most ~money:999999 ~price:200) (equal_to 99)

let () =
  run_test_tt_main
    ("mart_buy"
    >::: [
           "buys and checks the money" >:: test_buys_and_checks_money;
           "short of money: fails before any press"
           >:: test_short_of_money_before_any_press;
           "short of money repeats" >:: test_short_of_money_repeats;
           "dropped taps tapped again" >:: test_dropped_taps_tapped_again;
           "a box that never moves fails unbought"
           >:: test_box_that_never_moves_fails_unbought;
           "money not dropping fails" >:: test_money_not_dropping_fails;
           "money unread" >:: test_money_unread;
           "box unread" >:: test_box_unread;
           "most" >:: test_most;
         ])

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

let test_up_to_cap_from_empty _ =
  assert_that (G.to_buy ~held:0 (G.Up_to 9999)) (equal_to 9950)

let test_up_to_cap_from_twenty _ =
  assert_that (G.to_buy ~held:20 (G.Up_to 9999)) (equal_to 9950)

let test_up_to_cap_reaches_exact_max _ =
  assert_that (G.to_buy ~held:49 (G.Up_to 9999)) (equal_to 9950)

let test_up_to_cap_from_fifty _ =
  assert_that (G.to_buy ~held:50 (G.Up_to 9999)) (equal_to 9900)

let test_up_to_cap_last_batch_fits _ =
  assert_that (G.to_buy ~held:9949 (G.Up_to 9999)) (equal_to 50)

let test_up_to_cap_no_room_for_batch _ =
  assert_that (G.to_buy ~held:9950 (G.Up_to 9999)) (equal_to 0)

let test_up_to_cap_already_full _ =
  assert_that (G.to_buy ~held:9999 (G.Up_to 9999)) (equal_to 0)

let test_up_to_never_overflows_cap _ =
  for held = 0 to G.max_coins do
    let buy = G.to_buy ~held (G.Up_to G.max_coins) in
    assert_bool "multiple of 50" (buy mod 50 = 0);
    assert_bool "fits in Coin Case" (held + buy <= G.max_coins);
    assert_bool "another 50 would overflow" (held + buy + 50 > G.max_coins)
  done

let test_most_yen_caps_at_9950 _ =
  assert_that (G.most_yen (G.Up_to 9999)) (equal_to 199_000)

let test_affordable _ =
  assert_that (G.affordable ~money:113_492 5450) (equal_to true)

let test_not_affordable _ =
  assert_that (G.affordable ~money:692 5450) (equal_to false)

(* 55-porygon: a Coin Case short of Porygon's 9,999 gets no prize, and
   the gift RNG failed later as no_member_menu. *)
let test_porygon_short _ =
  assert_that
    (G.prize_shortfall ~held:5620 4)
    (equal_to
       (Some
          "prize row 4 (porygon) costs 9999 coins; the Coin Case holds 5620 \
           (the coins clerk stops at 9950; the last coins come from the \
           slots)."))

let test_porygon_full_case _ =
  assert_that (G.prize_shortfall ~held:9999 4) (equal_to None)

let test_dratini_short _ =
  assert_that
    (G.prize_shortfall ~held:2790 2)
    (equal_to
       (Some "prize row 2 (dratini) costs 2800 coins; the Coin Case holds 2790."))

let test_dratini_paid _ =
  assert_that (G.prize_shortfall ~held:2800 2) (equal_to None)

let test_leaf_green_prices _ =
  let options =
    Result.get_ok
      (Run_options.check
         [ Census_ledger.game_declared ]
         [ ("game", "leafgreen") ])
  in
  assert_that
    (List.init G.prize_slots (G.prize_coins ~options))
    (equal_to
       [
         Some ("abra", 120);
         Some ("clefairy", 750);
         Some ("pinsir", 2500);
         Some ("dratini", 4600);
         Some ("porygon", 6500);
       ]);
  assert_that (G.prize_shortfall ~options ~held:120 0) (equal_to None)

let test_no_such_row _ =
  assert_that
    (G.prize_shortfall ~held:0 5, G.prize_coins (-1))
    (equal_to (None, None))

let test_prize_prices _ =
  assert_that
    (List.init G.prize_slots G.prize_coins)
    (equal_to
       [
         Some ("abra", 180);
         Some ("clefairy", 500);
         Some ("dratini", 2800);
         Some ("scyther", 5500);
         Some ("porygon", 9999);
       ])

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
           "up_to: 9999 from 0 caps at 9950" >:: test_up_to_cap_from_empty;
           "up_to: 9999 from 20 caps at 9950" >:: test_up_to_cap_from_twenty;
           "up_to: 9999 from 49 reaches 9999"
           >:: test_up_to_cap_reaches_exact_max;
           "up_to: 9999 from 50 caps at 9900" >:: test_up_to_cap_from_fifty;
           "up_to: 9999 from 9949 buys 50" >:: test_up_to_cap_last_batch_fits;
           "up_to: 9999 from 9950 buys none"
           >:: test_up_to_cap_no_room_for_batch;
           "up_to: 9999 from 9999 buys none" >:: test_up_to_cap_already_full;
           "up_to: 9999 never overflows max_coins"
           >:: test_up_to_never_overflows_cap;
           "most_yen: up_to 9999 prices the 9950 cap"
           >:: test_most_yen_caps_at_9950;
           "affordable" >:: test_affordable;
           "not affordable" >:: test_not_affordable;
           "prize prices by row (FireRed)" >:: test_prize_prices;
           "prize prices by row (LeafGreen)" >:: test_leaf_green_prices;
           "porygon: 5620 coins fall short" >:: test_porygon_short;
           "porygon: a full Coin Case pays" >:: test_porygon_full_case;
           "dratini: 2790 coins fall short" >:: test_dratini_short;
           "dratini: 2800 coins pay" >:: test_dratini_paid;
           "no prize row: no shortfall" >:: test_no_such_row;
         ])

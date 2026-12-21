(* buy_coins and the program's [coins] option: an [up_to] purchase fills the
   Coin Case to the option's count instead of the plan's (21-game-corner-coins
   buys up to 5,600 for two Dratini; with one Dratini still needed, a run asks
   for 2,800). A [coins] purchase stays as written. *)

open OUnit2
open Matchers
open Frlg_actions

type purchase = Game_corner.purchase = Coins of int | Up_to of int
[@@deriving show]

let declared = [ Game_corner.coins_declared ]

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let purchase ~options json =
  match
    Action_requests.decode
      ~options:(Result.get_ok (Run_options.check declared options))
      (Result.get_ok (Mart_plan.load ()))
      "buy_coins" (obj json)
  with
  | Ok (Buy_coins p) -> Ok p
  | Ok other -> Error (Action_requests.to_string other)
  | Error c -> Error (Pokemon_engine.Failure.cause_to_string c)

let is_purchase p = is_ok_and_holds (equal_to ~printer:show_purchase p)

let tests =
  [
    ( "no option: the plan's total" >:: fun _ ->
      assert_that
        (purchase ~options:[] {|{"up_to": 5600}|})
        (is_purchase (Up_to 5600)) );
    ( "coins=2800: up to 2,800" >:: fun _ ->
      assert_that
        (purchase ~options:[ ("coins", "2800") ] {|{"up_to": 5600}|})
        (is_purchase (Up_to 2800)) );
    ( "a count to buy stays as written" >:: fun _ ->
      assert_that
        (purchase ~options:[ ("coins", "2800") ] {|{"coins": 200}|})
        (is_purchase (Coins 200)) );
    ( "with 3,000 held, up to 2,800 buys none" >:: fun _ ->
      assert_that (Game_corner.to_buy ~held:3000 (Up_to 2800)) (equal_to 0) );
    ( "coins=9999: up to 9,999" >:: fun _ ->
      assert_that
        (purchase ~options:[ ("coins", "9999") ] {|{"up_to": 5600}|})
        (is_purchase (Up_to 9999)) );
  ]

let () = run_test_tt_main ("buy_coins coins option" >::: tests)

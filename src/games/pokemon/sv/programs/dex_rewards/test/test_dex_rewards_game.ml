(* Sv_dex_rewards.Dex_rewards_game: its options as the registry declares them
   (game, slot) and its plan check, on the program's own plan file. No fakes. *)

open OUnit2
open Matchers
module G = Sv_dex_rewards.Dex_rewards_game

let decls = [ Sv_actions.Game_choice.decl; Sv_actions.Party_slot_choice.decl ]

let slot pairs =
  Result.map
    (fun (c : G.config) -> c.slot)
    (Result.bind (Run_options.check decls pairs) G.config_of_options)

let show = [%show: (int, string) result]

let slot_defaults_to_one _ =
  assert_that (slot []) (equal_to ~printer:show (Ok 1))

let slot_given _ =
  assert_that (slot [ ("slot", "4") ]) (equal_to ~printer:show (Ok 4))

let slot_seven_refused _ =
  assert_that
    (Result.is_error (slot [ ("slot", "7") ]))
    (equal_to ~printer:string_of_bool true)

let plan_checks _ =
  assert_that
    (Result.bind
       (Sv_engine.Plan_decode.load "../plans/01-dex-rewards.plan.json")
       G.check_plan)
    (equal_to ~printer:[%show: (unit, string) result] (Ok ()))

let () =
  run_test_tt_main
    ("SV dex rewards game"
    >::: [
           "slot defaults to 1" >:: slot_defaults_to_one;
           "slot given" >:: slot_given;
           "slot 7 refused" >:: slot_seven_refused;
           "its plan checks" >:: plan_checks;
         ])

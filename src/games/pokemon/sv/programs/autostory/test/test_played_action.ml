(* Sv_autostory.Played_action: the action a [by_game] event plays in the
   run's game. Pure: no fakes. *)

open OUnit2
open Matchers
module Played = Sv_autostory.Played_action

let lead types = Sv_rules.Action.Lead_with { moves = types }
let scarlet_lead = lead Sv_rules.Move_type.[ Fire; Normal; Normal; Dark ]
let violet_lead = lead Sv_rules.Move_type.[ Fire; Dark; Normal; Fire ]

let by_game =
  Sv_rules.Action.By_game { scarlet = scarlet_lead; violet = violet_lead }

let plays game action expected _ =
  assert_that
    (Played.for_game game action)
    (equal_to ~printer:Sv_rules.Action.to_string expected)

let () =
  run_test_tt_main
    ("SV played action"
    >::: [
           "Scarlet plays the scarlet action"
           >:: plays Scarlet by_game scarlet_lead;
           "Violet plays the violet action" >:: plays Violet by_game violet_lead;
           "an action with no by_game plays itself in either game"
           >:: plays Violet scarlet_lead scarlet_lead;
         ])

(* Which catch outcomes pass the battle_catch event: only a catch, so the
   engine saves after nothing else. A foe that fainted after a ball (Latios's
   Memento) must fail as its own cause. *)

open OUnit2
open Matchers
module CR = Pokemon_catch.Catch_runner
module Runs = Bdsp_battle_catch_series.Battle_catch_runs

let summary : CR.summary =
  { turns = 3; balls_thrown = 2; switches = 0; heals = 0 }

let code = function
  | Ok () -> "pass"
  | Error (c : Engine_run.Failure.cause) -> c.code

let verdict outcome =
  code (Runs.catch_result ~log:ignore (Ok (outcome, "line")))

let case name outcome expected =
  name >:: fun _ ->
  assert_that (verdict outcome) (equal_to ~printer:Fun.id expected)

let () =
  run_test_tt_main
    ("battle_catch_runs"
    >::: [
           case "a catch passes" (CR.Caught summary) "pass";
           case "a fainted foe fails as foe_fainted" (CR.Foe_fainted summary)
             "foe_fainted";
           case "a fled foe fails" (CR.Foe_ended summary) "battle_catch_paused";
           case "a pause fails"
             (CR.Paused { reason = "r"; summary })
             "battle_catch_paused";
           ( "invalid options fail" >:: fun _ ->
             assert_that
               (code (Runs.catch_result ~log:ignore (Error "bad")))
               (equal_to ~printer:Fun.id "battle_catch_paused") );
         ])

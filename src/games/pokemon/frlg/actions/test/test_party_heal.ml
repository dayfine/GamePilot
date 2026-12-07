(* Unit tests for Frlg_actions.Party_heal: pure heal planning and game_steps
   execution with fake party-screen readings and fake item uses. *)

open OUnit2
open Matchers
open Frlg_actions
module PH = Frlg_readers.Party_health

type heal_action = Party_heal.heal_action = { slot : int; item : string }
[@@deriving show]

let member ~slot ~hp ~status : PH.member_health =
  { slot; hp_ratio = hp; status }

let default_cfg : Party_heal.config =
  {
    slots = Some [ 1; 2 ];
    status_item = "full-heal";
    hp_item = Some "hyper-potion";
    hp_threshold = 0.75;
  }

let is_actions = equal_to ~printer:[%show: heal_action list]

let test_healthy_party_does_nothing _ =
  let health =
    [
      member ~slot:1 ~hp:(Some 1.0) ~status:(Some PH.Healthy);
      member ~slot:2 ~hp:(Some 0.9) ~status:(Some PH.Healthy);
    ]
  in
  assert_that (Party_heal.plan default_cfg health) (is_actions [])

let test_articuno_incident_scyther_poisoned_and_low _ =
  (* Console B Articuno: Parasect (slot 1) healthy at full HP; Scyther (slot 2)
     poisoned at 104/240 (~0.43). Only Scyther gets Full Heal and Hyper Potion. *)
  let health =
    [
      member ~slot:1 ~hp:(Some 1.0) ~status:(Some PH.Healthy);
      member ~slot:2 ~hp:(Some (5. /. 12.)) ~status:(Some PH.Statused);
      member ~slot:3 ~hp:(Some 0.2) ~status:(Some PH.Statused);
    ]
  in
  assert_that
    (Party_heal.plan default_cfg health)
    (is_actions
       [ { slot = 2; item = "full-heal" }; { slot = 2; item = "hyper-potion" } ])

let test_full_restore_covers_both_status_and_hp _ =
  let cfg = { default_cfg with status_item = "full-restore" } in
  let health = [ member ~slot:1 ~hp:(Some 0.3) ~status:(Some PH.Statused) ] in
  assert_that
    (Party_heal.plan cfg health)
    (is_actions [ { slot = 1; item = "full-restore" } ])

let test_run_executes_planned_actions _ =
  let used = ref [] in
  let fake_game_steps : Party_heal.game_steps =
    {
      read_party_health =
        (fun () ->
          [
            member ~slot:1 ~hp:(Some 0.5) ~status:(Some PH.Healthy);
            member ~slot:2 ~hp:(Some 1.0) ~status:(Some PH.Statused);
          ]);
      use_item = (fun ~item ~slot -> used := { slot; item } :: !used);
      log = ignore;
    }
  in
  let planned = Party_heal.run fake_game_steps default_cfg in
  let expected =
    [ { slot = 1; item = "hyper-potion" }; { slot = 2; item = "full-heal" } ]
  in
  assert_that planned (is_actions expected);
  assert_that (List.rev !used) (is_actions expected)

let () =
  run_test_tt_main
    ("party heal"
    >::: [
           "healthy party does nothing" >:: test_healthy_party_does_nothing;
           "poisoned and low HP member gets status item and potion"
           >:: test_articuno_incident_scyther_poisoned_and_low;
           "full-restore avoids redundant potion"
           >:: test_full_restore_covers_both_status_and_hp;
           "run executes planned actions via game_steps"
           >:: test_run_executes_planned_actions;
         ])

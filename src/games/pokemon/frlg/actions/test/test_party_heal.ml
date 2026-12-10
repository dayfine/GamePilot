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
    revive_item = "revive";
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

let test_fainted_member_is_revived _ =
  (* Console B Lugia: Parasect (slot 1) fainted at Ho-Oh read as 0% with the
     FNT badge; Full Heal did nothing and the catch lost its status setter. *)
  let health =
    [
      member ~slot:1 ~hp:(Some 0.) ~status:(Some PH.Statused);
      member ~slot:2 ~hp:(Some 1.0) ~status:(Some PH.Healthy);
    ]
  in
  assert_that
    (Party_heal.plan default_cfg health)
    (is_actions
       [ { slot = 1; item = "revive" }; { slot = 1; item = "hyper-potion" } ])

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
      count_item = (fun _ -> Some 5);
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

(* No Full Heal left: the poisoned members are skipped with a log line (and
   the bag counted once), the potion still goes in, and the run goes on. *)
let test_run_skips_an_item_the_bag_lacks _ =
  let used = ref [] and counted = ref [] and logged = ref [] in
  let fake_game_steps : Party_heal.game_steps =
    {
      read_party_health =
        (fun () ->
          [
            member ~slot:1 ~hp:(Some 0.5) ~status:(Some PH.Statused);
            member ~slot:2 ~hp:(Some 1.0) ~status:(Some PH.Statused);
          ]);
      count_item =
        (fun item ->
          counted := item :: !counted;
          if item = "full-heal" then Some 0 else Some 1);
      use_item = (fun ~item ~slot -> used := { slot; item } :: !used);
      log = (fun line -> logged := line :: !logged);
    }
  in
  let taken = Party_heal.run fake_game_steps default_cfg in
  let potion = [ { slot = 1; item = "hyper-potion" } ] in
  assert_that taken (is_actions potion);
  assert_that (List.rev !used) (is_actions potion);
  assert_that (List.rev !counted)
    (equal_to ~printer:[%show: string list] [ "full-heal"; "hyper-potion" ]);
  assert_that
    (List.mem "Party heal: no full-heal left; slot 2 stays unhealed." !logged)
    (equal_to ~printer:string_of_bool true)

(* One Full Heal for two poisoned members: the first is cured, the second
   skipped, from the one count. *)
let test_run_stops_using_an_item_when_it_runs_out _ =
  let used = ref [] in
  let fake_game_steps : Party_heal.game_steps =
    {
      read_party_health =
        (fun () ->
          [
            member ~slot:1 ~hp:(Some 1.0) ~status:(Some PH.Statused);
            member ~slot:2 ~hp:(Some 1.0) ~status:(Some PH.Statused);
          ]);
      count_item = (fun _ -> Some 1);
      use_item = (fun ~item ~slot -> used := { slot; item } :: !used);
      log = ignore;
    }
  in
  let taken = Party_heal.run fake_game_steps default_cfg in
  assert_that taken (is_actions [ { slot = 1; item = "full-heal" } ]);
  assert_that (List.rev !used) (is_actions [ { slot = 1; item = "full-heal" } ])

let () =
  run_test_tt_main
    ("party heal"
    >::: [
           "healthy party does nothing" >:: test_healthy_party_does_nothing;
           "poisoned and low HP member gets status item and potion"
           >:: test_articuno_incident_scyther_poisoned_and_low;
           "full-restore avoids redundant potion"
           >:: test_full_restore_covers_both_status_and_hp;
           "fainted member is revived, then topped up"
           >:: test_fainted_member_is_revived;
           "run executes planned actions via game_steps"
           >:: test_run_executes_planned_actions;
           "run skips an item the bag lacks"
           >:: test_run_skips_an_item_the_bag_lacks;
           "run stops using an item when it runs out"
           >:: test_run_stops_using_an_item_when_it_runs_out;
         ])

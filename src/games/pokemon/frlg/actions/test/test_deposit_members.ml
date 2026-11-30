(* Deposit_members: the members a pc_deposit names by who they are, resolved
   to slots on a party as read (Room_policy members written by hand, two
   Parasect as on console B's catcher save: the one with Spore first). *)

open OUnit2
open Matchers
open Frlg_actions
module R = Action_requests

type target = Pc_deposit_steps.target = { species : string; slot : int option }
[@@deriving show]

let member slot species moves : Room_policy.member =
  { slot; species; level = None; moves = Some moves }

let party =
  [
    member 1 "parasect" [ "spore"; "leech-life" ];
    member 2 "blastoise" [ "surf" ];
    member 6 "parasect" [ "slash"; "growth" ];
  ]

let identity ?species ?slot ?(knows = []) () : R.identity =
  { species; slot; knows }

let targets = equal_to ~printer:[%show: (target list, string) result]

let resolved members ids =
  Result.map_error
    (fun (c : Pokemon_engine.Failure.cause) -> c.code)
    (Deposit_members.resolve members ids)

let test_knows_picks_spore _ =
  assert_that
    (resolved (Some party)
       [ identity ~species:"parasect" ~knows:[ "spore" ] () ])
    (targets (Ok [ { species = "parasect"; slot = Some 1 } ]))

let test_slot_and_species_unread _ =
  assert_that
    (resolved None [ identity ~species:"parasect" ~slot:6 () ])
    (targets (Ok [ { species = "parasect"; slot = Some 6 } ]))

let test_slot_alone_takes_its_species _ =
  assert_that
    (resolved (Some party) [ identity ~slot:2 () ])
    (targets (Ok [ { species = "blastoise"; slot = Some 2 } ]))

let test_no_member_knowing _ =
  assert_that
    (resolved (Some party)
       [ identity ~species:"parasect" ~knows:[ "stun-spore" ] () ])
    (targets (Error "no_member"))

let test_wrong_species_in_slot _ =
  assert_that
    (resolved (Some party) [ identity ~species:"parasect" ~slot:2 () ])
    (targets (Error "no_member"))

let test_move_needs_read _ =
  assert_that
    (Deposit_members.needs_read
       [ identity ~species:"parasect" ~knows:[ "spore" ] () ])
    (equal_to ~printer:string_of_bool true)

let test_slot_and_species_need_no_read _ =
  assert_that
    (Deposit_members.needs_read [ identity ~species:"parasect" ~slot:6 () ])
    (equal_to ~printer:string_of_bool false)

let slots_text =
  Option.fold ~none:"unknown" ~some:(fun s ->
      String.concat ", " (List.map string_of_int s))

let emptied roster ts =
  slots_text
    (Deposit_members.emptied_slots
       (Party_roster.of_list roster)
       (List.map (fun (species, slot) -> { species; slot }) ts))

let console_b = [ "parasect"; "scyther"; "blastoise"; "pidgeotto"; "oddish" ]

let test_emptied_species _ =
  assert_that
    (emptied (console_b @ [ "drowzee" ]) [ ("drowzee", None) ])
    (equal_to ~printer:Fun.id "6")

let test_emptied_last_of_species _ =
  assert_that
    (emptied [ "oddish"; "pidgeotto"; "oddish" ] [ ("oddish", None) ])
    (equal_to ~printer:Fun.id "3")

let test_emptied_twice _ =
  assert_that
    (emptied
       [ "oddish"; "pidgeotto"; "oddish" ]
       [ ("oddish", None); ("oddish", None) ])
    (equal_to ~printer:Fun.id "1, 3")

let test_emptied_slot_first _ =
  assert_that
    (emptied
       [ "oddish"; "pidgeotto"; "oddish" ]
       [ ("oddish", None); ("oddish", Some 3) ])
    (equal_to ~printer:Fun.id "1, 3")

let test_emptied_unknown _ =
  assert_that
    (emptied [] [ ("drowzee", None) ])
    (equal_to ~printer:Fun.id "unknown")

let () =
  run_test_tt_main
    ("deposit_members"
    >::: [
           "species and a move: the member that knows it"
           >:: test_knows_picks_spore;
           "slot and species: taken as named, no read"
           >:: test_slot_and_species_unread;
           "a slot alone: its species as read"
           >:: test_slot_alone_takes_its_species;
           "no member knows the move: no_member" >:: test_no_member_knowing;
           "another species in the slot: no_member"
           >:: test_wrong_species_in_slot;
           "a move named: the party is read" >:: test_move_needs_read;
           "slot and species: no read" >:: test_slot_and_species_need_no_read;
           "emptied: the caught member in slot 6" >:: test_emptied_species;
           "emptied: the last of its species" >:: test_emptied_last_of_species;
           "emptied: a species twice, last first" >:: test_emptied_twice;
           "emptied: a slot named is not taken by species"
           >:: test_emptied_slot_first;
           "emptied: a species the party lacks: unknown"
           >:: test_emptied_unknown;
         ])

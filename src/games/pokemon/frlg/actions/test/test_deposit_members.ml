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

(* As console B read it on 12-19: a read for a slot alone skips the moves page,
   so no member's moves are known. *)
let test_slot_alone_moves_unread _ =
  let unread : Room_policy.member =
    { slot = 5; species = "wooper"; level = None; moves = None }
  in
  assert_that
    (resolved (Some [ unread ]) [ identity ~slot:5 () ])
    (targets (Ok [ { species = "wooper"; slot = Some 5 } ]))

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

let test_knows_without_species_reads_and_resolves _ =
  let id = identity ~knows:[ "spore" ] () in
  assert_that
    (Deposit_members.read_moves [ id ] "pikachu")
    (equal_to ~printer:string_of_bool true);
  assert_that
    (resolved (Some party) [ id ])
    (targets (Ok [ { species = "parasect"; slot = Some 1 } ]))

let test_party_swap_by_knows_decode _ =
  let decode pairs = R.decode Mart_plan.empty "party_swap" pairs in
  let ok_swap s = equal_to (Ok (R.Party_swap s)) in
  assert_that
    (decode
       [
         ("species", `String "parasect");
         ("knows", `List [ `String "spore" ]);
         ("target_slot", `Int 1);
       ])
    (ok_swap
       (By_identity (identity ~species:"parasect" ~knows:[ "spore" ] (), 1)));
  assert_that
    (decode [ ("knows", `List [ `String "fly" ]); ("target_slot", `Int 2) ])
    (ok_swap (By_identity (identity ~knows:[ "fly" ] (), 2)));
  assert_that
    (Result.is_error (decode [ ("knows", `List []); ("target_slot", `Int 1) ]))
    (equal_to ~printer:string_of_bool true)

let test_present_takes_every_member_of_the_species _ =
  assert_that
    (Ok (Deposit_members.present party [ "abra"; "parasect" ]))
    (targets
       (Ok
          [
            { species = "parasect"; slot = Some 1 };
            { species = "parasect"; slot = Some 6 };
          ]))

let test_present_none _ =
  assert_that (Ok (Deposit_members.present party [ "abra" ])) (targets (Ok []))

let test_after_deposit_by_slot_keeps_the_others _ =
  let roster = Party_roster.of_list [ "parasect"; "blastoise"; "parasect" ] in
  let left =
    Deposit_members.after_deposit roster
      [ { species = "parasect"; slot = Some 1 } ]
  in
  assert_that
    (Party_roster.to_list left)
    (equal_to ~printer:[%show: string list] [ "blastoise"; "parasect" ])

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
           "slot alone, moves unread" >:: test_slot_alone_moves_unread;
           "no member knows the move: no_member" >:: test_no_member_knowing;
           "another species in the slot: no_member"
           >:: test_wrong_species_in_slot;
           "present: every member of the species"
           >:: test_present_takes_every_member_of_the_species;
           "present: none in the party" >:: test_present_none;
           "after a deposit by slot the others stay"
           >:: test_after_deposit_by_slot_keeps_the_others;
           "a move named: the party is read" >:: test_move_needs_read;
           "slot and species: no read" >:: test_slot_and_species_need_no_read;
           "knows without species reads all and resolves"
           >:: test_knows_without_species_reads_and_resolves;
           "party_swap decodes knows with or without species"
           >:: test_party_swap_by_knows_decode;
         ])

(* Party_effects: which of the members read before a passed plan are still
   known after it, event kind by event kind. *)

open OUnit2
open Matchers
open Frlg_checkpoints

let member slot species level : Room_policy.member =
  { slot; species; level = Some level; moves = Some [ "tackle" ] }

(* Lv 100 Parasect and Blastoise around a Lv 95 Scyther, then a Lv 27
   Pidgeotto. *)
let party =
  [
    member 1 "parasect" 100;
    member 2 "blastoise" 100;
    member 3 "scyther" 95;
    member 4 "pidgeotto" 27;
  ]

let species_slots members =
  List.map
    (fun (m : Room_policy.member) -> Printf.sprintf "%d:%s" m.slot m.species)
    members

let plan events =
  Plan_file.decode ~source:"test"
    (Yojson.Safe.from_string
       (Printf.sprintf
          {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
            "checkpoint": {"id": "t", "title": "T", "events": [%s]},
            "execution": {"menu": "full"}}|}
          (String.concat ", " events)))

let action ?(skip = "") id name args =
  Printf.sprintf
    {|{"id": "%s", "kind": "game_action", "action": "%s", "args": %s%s}|} id
    name args
    (if skip = "" then "" else Printf.sprintf {|, "skip_if": ["%s"]|} skip)

let slot_option =
  {
    Run_options.key = "slot";
    value = Int_range (1, 6);
    presence = Optional;
    doc = "slot";
  }

let options pairs =
  match Run_options.check [ slot_option ] pairs with
  | Ok o -> o
  | Error e -> failwith e

let after ?(opts = []) events =
  Result.map
    (fun p ->
      species_slots (Party_effects.after_plan ~options:(options opts) p party))
    (plan events)

let slots = equal_to ~printer:(String.concat ", ")
let all = species_slots party

let check ?opts events expected =
  assert_that (after ?opts events) (is_ok_and_holds (slots expected))

let shows events expected =
  assert_that
    (Result.map
       (Party_effects.move_changes_show ~options:(options []))
       (plan events))
    (is_ok_and_holds (equal_to ~printer:string_of_bool expected))

let suite =
  "party effects"
  >::: [
         ( "menus, saves and a fleeing walk keep every member" >:: fun _ ->
           check
             [
               action "f" "fly" {|{"town": "pewter"}|};
               action "s" "save_game" "{}";
               {|{"id": "h", "kind": "heal"}|};
               action "m" "check_party_marks" "{}";
             ]
             all );
         ( "a lift, a Safari exit, an egg declined, a friendship ride: all kept"
         >:: fun _ ->
           check
             [
               action "l" "lift_floor" {|{"from": "1F", "to": "4F"}|};
               action "r" "safari_retire" "{}";
               action "e" "daycare_decline_egg" "{}";
               action "f" "friendship_ride" {|{"steps": 10500}|};
             ]
             all );
         ( "a catch joins at the end: every member kept" >:: fun _ ->
           check
             [
               action "c" "wild_rng"
                 {|{"method": "grass", "species": "weedle", "location": "viridian_forest"}|};
             ]
             all );
         ( "a battle keeps the members before the first below Lv 100"
         >:: fun _ ->
           check
             [ {|{"id": "b", "kind": "battle"}|} ]
             [ "1:parasect"; "2:blastoise" ] );
         ( "depositing a species not held keeps every member" >:: fun _ ->
           check [ action "d" "pc_deposit" {|{"species": ["weedle"]}|} ] all );
         ( "depositing a held species drops it and every later member"
         >:: fun _ ->
           check
             [ action "d" "pc_deposit" {|{"species": ["scyther"]}|} ]
             [ "1:parasect"; "2:blastoise" ] );
         ( "leaving a held species at the Day Care drops it and every later \
            member"
         >:: fun _ ->
           check
             [ action "l" "daycare_leave" {|{"species": ["scyther"]}|} ]
             [ "1:parasect"; "2:blastoise" ] );
         ( "taking one back from the Day Care keeps every member" >:: fun _ ->
           check [ action "t" "daycare_take" {|{"species": "ditto"}|} ] all );
         ( "depositing by slot moves the later members up" >:: fun _ ->
           check
             [ action "d" "pc_deposit" {|{"members": [{"target_slot": 2}]}|} ]
             [ "1:parasect"; "2:scyther"; "3:pidgeotto" ] );
         ( "a deposit that may be skipped drops from its slot" >:: fun _ ->
           check
             [
               action ~skip:"pokedex_seen:seadra" "d" "pc_deposit"
                 {|{"members": [{"target_slot": 2}]}|};
             ]
             [ "1:parasect" ] );
         ( "a swap of two known slots trades them" >:: fun _ ->
           check
             [ action "w" "party_swap" {|{"slot_a": 1, "slot_b": 3}|} ]
             [ "1:scyther"; "2:blastoise"; "3:parasect"; "4:pidgeotto" ] );
         ( "evolve_member drops from --options slot" >:: fun _ ->
           check
             ~opts:[ ("slot", "3") ]
             [ action "e" "evolve_member" "{}" ]
             [ "1:parasect"; "2:blastoise" ] );
         ( "evolve_member without --options slot drops from slot 1" >:: fun _ ->
           check [ action "e" "evolve_member" "{}" ] [] );
         ( "an action it does not know drops every member" >:: fun _ ->
           check [ action "a" "ace_trigger" "{}" ] [] );
         ( "moves changed by a battle, a deposit, a swap or a repel show"
         >:: fun _ ->
           shows
             [
               {|{"id": "b", "kind": "battle"}|};
               action "d" "pc_deposit" {|{"members": [{"target_slot": 2}]}|};
               action "w" "party_swap" {|{"slot_a": 1, "slot_b": 3}|};
               action "r" "use_item" {|{"item": "super-repel"}|};
             ]
             true );
         ( "a TM on a member, an evolution or an unknown action may not show"
         >:: fun _ ->
           List.iter
             (fun event -> shows [ event ] false)
             [
               action "t" "use_item" {|{"item": "tm26", "species": "scyther"}|};
               action "e" "evolve_member" "{}";
               action "a" "ace_trigger" "{}";
               action ~skip:"pokedex_seen:seadra" "d" "pc_deposit"
                 {|{"members": [{"target_slot": 2}]}|};
             ] );
       ]

let () = run_test_tt_main suite

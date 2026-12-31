(* Story_pc: arg decoding, 1-based slot and box validation, exact-slot party
   removal with duplicate species, box forwarding, and error propagation.
   [fake_game_steps] stands in for the live party summary reader and PC
   deposit/withdraw sessions, recording each call and returning scripted
   outcomes. *)

open OUnit2
open Matchers
open Frlg_actions
module F = Pokemon_engine.Failure

type op = Story_pc.op = Deposit | Withdraw [@@deriving show]

type request = Story_pc.request = {
  op : op;
  slot : int;
  box : int option;
  if_present : bool;
  species : string option;
}
[@@deriving test_matcher, show]

type target = Pc_deposit_steps.target = { species : string; slot : int option }
[@@deriving test_matcher, show]

type holding = Pc_withdraw_steps.holding = Nothing | Anything
[@@deriving show]

type pick = Pc_withdraw_steps.pick = {
  species : string option;
  holding : holding;
}
[@@deriving test_matcher, show]

type deposit_call = { boxes : int list option; targets : target list }
[@@deriving test_matcher, show]

let member slot species : Room_policy.member =
  { slot; species; level = None; moves = None }

let party_of species = List.mapi (fun i s -> member (i + 1) s) species
let assoc_of_json s = Yojson.Safe.Util.to_assoc (Yojson.Safe.from_string s)
let cause_code = Result.map_error (fun (c : F.cause) -> c.code)
let species_list = equal_to ~printer:[%show: string list]
let str_opt = equal_to ~printer:[%show: string option]
let int_eq = equal_to ~printer:string_of_int

type fake_state = {
  mutable reads : int;
  mutable deposits : deposit_call list;
  mutable withdraws : pick list list;
}

let fake_game_steps ?(read_result = Ok []) ?(deposit_result = Ok ())
    ?(withdraw_result = Ok []) () =
  let state = { reads = 0; deposits = []; withdraws = [] } in
  let steps : Story_pc.game_steps =
    {
      read_party =
        (fun () ->
          state.reads <- state.reads + 1;
          read_result);
      deposit =
        (fun ?boxes targets ->
          state.deposits <- state.deposits @ [ { boxes; targets } ];
          deposit_result);
      withdraw =
        (fun picks ->
          state.withdraws <- state.withdraws @ [ picks ];
          withdraw_result);
    }
  in
  (state, steps)

let make_request ?(op = Deposit) ?(slot = 1) ?box ?(if_present = false) ?species
    () : request =
  { op; slot; box; if_present; species }

let decode_tests =
  [
    ( "deposit decodes slot, box, and if_present" >:: fun _ ->
      let decoded =
        Story_pc.decode
          (assoc_of_json
             {|{"do": "deposit", "slot": 2, "box": 1, "if_present": true}|})
      in
      assert_that decoded
        (is_ok_and_holds
           (match_request
              ~op:(equal_to ~printer:show_op Deposit)
              ~slot:(int_eq 2)
              ~box:(is_some_and (int_eq 1))
              ~if_present:(equal_to ~printer:string_of_bool true)
              ~species:is_none)) );
    ( "withdraw decodes box, slot, and optional species" >:: fun _ ->
      let decoded =
        Story_pc.decode
          (assoc_of_json
             {|{"do": "withdraw", "slot": 1, "box": 2, "species": "squirtle"}|})
      in
      assert_that decoded
        (is_ok_and_holds
           (match_request
              ~op:(equal_to ~printer:show_op Withdraw)
              ~slot:(int_eq 1)
              ~box:(is_some_and (int_eq 2))
              ~if_present:(equal_to ~printer:string_of_bool false)
              ~species:(is_some_and (equal_to ~printer:Fun.id "squirtle")))) );
    ( "null or omitted box decodes to None" >:: fun _ ->
      assert_that
        (Story_pc.decode
           (assoc_of_json {|{"do": "deposit", "slot": 1, "box": null}|}))
        (is_ok_and_holds
           (match_request ~op:__ ~slot:__ ~box:is_none ~if_present:__
              ~species:__));
      assert_that
        (Story_pc.decode (assoc_of_json {|{"do": "deposit", "slot": 1}|}))
        (is_ok_and_holds
           (match_request ~op:__ ~slot:__ ~box:is_none ~if_present:__
              ~species:__)) );
    ( "deposit rejects slot 0, negative, and > 6" >:: fun _ ->
      assert_that
        (Story_pc.decode (assoc_of_json {|{"do": "deposit", "slot": 0}|}))
        (is_error_and_holds (contains_substring "not a party slot"));
      assert_that
        (Story_pc.decode (assoc_of_json {|{"do": "deposit", "slot": -1}|}))
        (is_error_and_holds (contains_substring "not a party slot"));
      assert_that
        (Story_pc.decode (assoc_of_json {|{"do": "deposit", "slot": 7}|}))
        (is_error_and_holds (contains_substring "not a party slot")) );
    ( "withdraw rejects slot 0, negative, and > 30" >:: fun _ ->
      assert_that
        (Story_pc.decode (assoc_of_json {|{"do": "withdraw", "slot": 0}|}))
        (is_error_and_holds (contains_substring "not a box slot"));
      assert_that
        (Story_pc.decode (assoc_of_json {|{"do": "withdraw", "slot": -2}|}))
        (is_error_and_holds (contains_substring "not a box slot"));
      assert_that
        (Story_pc.decode (assoc_of_json {|{"do": "withdraw", "slot": 31}|}))
        (is_error_and_holds (contains_substring "not a box slot")) );
    ( "rejects out-of-range and non-integer box" >:: fun _ ->
      assert_that
        (Story_pc.decode
           (assoc_of_json {|{"do": "deposit", "slot": 1, "box": 0}|}))
        (is_error_and_holds (contains_substring "not 1..14"));
      assert_that
        (Story_pc.decode
           (assoc_of_json {|{"do": "deposit", "slot": 1, "box": 15}|}))
        (is_error_and_holds (contains_substring "not 1..14"));
      assert_that
        (Story_pc.decode
           (assoc_of_json {|{"do": "withdraw", "slot": 1, "box": 0}|}))
        (is_error_and_holds (contains_substring "not 1..14"));
      assert_that
        (Story_pc.decode
           (assoc_of_json {|{"do": "deposit", "slot": 1, "box": "2"}|}))
        (is_error_and_holds (contains_substring "must be an integer")) );
    ( "rejects unknown do op" >:: fun _ ->
      assert_that
        (Story_pc.decode (assoc_of_json {|{"do": "release", "slot": 1}|}))
        (is_error_and_holds (contains_substring "deposit or withdraw")) );
  ]

let duplicate_species_tests =
  [
    ( "depositing slot 1 removes slot 1, not the later duplicate" >:: fun _ ->
      let state, steps =
        fake_game_steps
          ~read_result:(Ok (party_of [ "rattata"; "squirtle"; "rattata" ]))
          ()
      in
      let party = ref (Party_roster.of_list []) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:1 ~box:2 ())
      in
      assert_that outcome is_ok;
      assert_that
        (Party_roster.to_list !party)
        (species_list [ "squirtle"; "rattata" ]);
      assert_that !last_deposited (str_opt (Some "rattata"));
      assert_that state.deposits
        (elements_are
           [
             match_deposit_call
               ~boxes:(is_some_and (elements_are [ int_eq 2 ]))
               ~targets:
                 (elements_are
                    [
                      match_target
                        ~species:(equal_to ~printer:Fun.id "rattata")
                        ~slot:(is_some_and (int_eq 1));
                    ]);
           ]) );
    ( "depositing slot 3 removes slot 3, keeping slot 1 duplicate" >:: fun _ ->
      let _, steps =
        fake_game_steps
          ~read_result:(Ok (party_of [ "rattata"; "squirtle"; "rattata" ]))
          ()
      in
      let party = ref (Party_roster.of_list []) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:3 ())
      in
      assert_that outcome is_ok;
      assert_that
        (Party_roster.to_list !party)
        (species_list [ "rattata"; "squirtle" ]) );
    ( "depositing middle duplicate removes that exact slot" >:: fun _ ->
      let _, steps =
        fake_game_steps
          ~read_result:(Ok (party_of [ "pidgey"; "pidgey"; "squirtle" ]))
          ()
      in
      let party = ref (Party_roster.of_list []) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:2 ())
      in
      assert_that outcome is_ok;
      assert_that
        (Party_roster.to_list !party)
        (species_list [ "pidgey"; "squirtle" ]) );
  ]

let slot_bounds_tests =
  [
    ( "slot 0 returns bad_args without raising or touching the PC" >:: fun _ ->
      let state, steps =
        fake_game_steps ~read_result:(Ok (party_of [ "squirtle" ])) ()
      in
      let party = ref (Party_roster.of_list [ "squirtle" ]) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:0 ~if_present:true ())
      in
      assert_that (cause_code outcome)
        (is_error_and_holds (equal_to ~printer:Fun.id "bad_args"));
      assert_that state.reads (int_eq 0);
      assert_that state.deposits (elements_are []) );
    ( "negative slot returns bad_args without raising" >:: fun _ ->
      let state, steps =
        fake_game_steps ~read_result:(Ok (party_of [ "squirtle" ])) ()
      in
      let party = ref (Party_roster.of_list [ "squirtle" ]) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:(-3) ())
      in
      assert_that (cause_code outcome)
        (is_error_and_holds (equal_to ~printer:Fun.id "bad_args"));
      assert_that state.reads (int_eq 0) );
    ( "slot > 6 returns bad_args even when if_present is true" >:: fun _ ->
      let state, steps =
        fake_game_steps ~read_result:(Ok (party_of [ "squirtle" ])) ()
      in
      let party = ref (Party_roster.of_list [ "squirtle" ]) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:7 ~if_present:true ())
      in
      assert_that (cause_code outcome)
        (is_error_and_holds (equal_to ~printer:Fun.id "bad_args"));
      assert_that state.reads (int_eq 0) );
    ( "slot > party length returns no_member when if_present is false"
    >:: fun _ ->
      let state, steps =
        fake_game_steps
          ~read_result:(Ok (party_of [ "squirtle"; "rattata" ]))
          ()
      in
      let party = ref (Party_roster.of_list []) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:3 ~if_present:false ())
      in
      assert_that (cause_code outcome)
        (is_error_and_holds (equal_to ~printer:Fun.id "no_member"));
      assert_that state.deposits (elements_are []) );
    ( "slot > party length skips cleanly when if_present is true" >:: fun _ ->
      let state, steps =
        fake_game_steps ~read_result:(Ok (party_of [ "squirtle" ])) ()
      in
      let party = ref (Party_roster.of_list []) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:2 ~box:1 ~if_present:true ())
      in
      assert_that outcome is_ok;
      assert_that state.deposits (elements_are []);
      assert_that (Party_roster.to_list !party) (species_list [ "squirtle" ]) );
  ]

let box_handling_tests =
  [
    ( "deposit forwards explicit box to deposit step" >:: fun _ ->
      let state, steps =
        fake_game_steps ~read_result:(Ok (party_of [ "squirtle" ])) ()
      in
      let party = ref (Party_roster.of_list []) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:1 ~box:2 ())
      in
      assert_that outcome is_ok;
      assert_that state.deposits
        (elements_are
           [
             match_deposit_call
               ~boxes:(is_some_and (elements_are [ int_eq 2 ]))
               ~targets:__;
           ]) );
    ( "deposit passes None boxes when box is omitted" >:: fun _ ->
      let state, steps =
        fake_game_steps ~read_result:(Ok (party_of [ "squirtle" ])) ()
      in
      let party = ref (Party_roster.of_list []) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:1 ())
      in
      assert_that outcome is_ok;
      assert_that state.deposits
        (elements_are [ match_deposit_call ~boxes:is_none ~targets:__ ]) );
    ( "out-of-range box in run returns bad_args without touching the PC"
    >:: fun _ ->
      let state, steps =
        fake_game_steps ~read_result:(Ok (party_of [ "squirtle" ])) ()
      in
      let party = ref (Party_roster.of_list [ "squirtle" ]) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:1 ~box:15 ())
      in
      assert_that (cause_code outcome)
        (is_error_and_holds (equal_to ~printer:Fun.id "bad_args"));
      assert_that state.reads (int_eq 0);
      assert_that state.deposits (elements_are []) );
  ]

let withdraw_and_error_tests =
  [
    ( "withdraw prefers explicit species over last_deposited" >:: fun _ ->
      let state, steps =
        fake_game_steps ~withdraw_result:(Ok [ "magikarp" ]) ()
      in
      let party = ref (Party_roster.of_list [ "squirtle" ]) in
      let last_deposited = ref (Some "rattata") in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Withdraw ~slot:1 ~box:2 ~species:"Magikarp" ())
      in
      assert_that outcome is_ok;
      assert_that
        (Party_roster.to_list !party)
        (species_list [ "squirtle"; "magikarp" ]);
      assert_that state.withdraws
        (elements_are
           [
             elements_are
               [
                 match_pick
                   ~species:(is_some_and (equal_to ~printer:Fun.id "magikarp"))
                   ~holding:(equal_to ~printer:show_holding Anything);
               ];
           ]) );
    ( "withdraw uses last_deposited when species is omitted" >:: fun _ ->
      let state, steps =
        fake_game_steps ~withdraw_result:(Ok [ "squirtle" ]) ()
      in
      let party = ref (Party_roster.of_list [ "rattata" ]) in
      let last_deposited = ref (Some "squirtle") in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Withdraw ~slot:1 ~box:2 ())
      in
      assert_that outcome is_ok;
      assert_that
        (Party_roster.to_list !party)
        (species_list [ "rattata"; "squirtle" ]);
      assert_that state.withdraws
        (elements_are
           [
             elements_are
               [
                 match_pick
                   ~species:(is_some_and (equal_to ~printer:Fun.id "squirtle"))
                   ~holding:(equal_to ~printer:show_holding Anything);
               ];
           ]) );
    ( "withdraw picks any when neither species nor last_deposited is set"
    >:: fun _ ->
      let state, steps =
        fake_game_steps ~withdraw_result:(Ok [ "pidgey" ]) ()
      in
      let party = ref (Party_roster.of_list [ "squirtle" ]) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Withdraw ~slot:1 ())
      in
      assert_that outcome is_ok;
      assert_that state.withdraws
        (elements_are
           [
             elements_are
               [
                 match_pick ~species:is_none
                   ~holding:(equal_to ~printer:show_holding Nothing);
               ];
           ]) );
    ( "read_party error propagates without depositing or changing state"
    >:: fun _ ->
      let err = F.cause "summary_unread" "party menu did not show" in
      let state, steps = fake_game_steps ~read_result:(Error err) () in
      let party = ref (Party_roster.of_list [ "squirtle" ]) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:1 ())
      in
      assert_that (cause_code outcome)
        (is_error_and_holds (equal_to ~printer:Fun.id "summary_unread"));
      assert_that state.deposits (elements_are []);
      assert_that (Party_roster.to_list !party) (species_list [ "squirtle" ]);
      assert_that !last_deposited (str_opt None) );
    ( "deposit error propagates without removing from party or setting \
       last_deposited"
    >:: fun _ ->
      let err = F.cause "pc_deposit" "Box 2 is full" in
      let _, steps =
        fake_game_steps
          ~read_result:(Ok (party_of [ "squirtle"; "rattata" ]))
          ~deposit_result:(Error err) ()
      in
      let party = ref (Party_roster.of_list []) in
      let last_deposited = ref None in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Deposit ~slot:1 ~box:2 ())
      in
      assert_that (cause_code outcome)
        (is_error_and_holds (equal_to ~printer:Fun.id "pc_deposit"));
      assert_that
        (Party_roster.to_list !party)
        (species_list [ "squirtle"; "rattata" ]);
      assert_that !last_deposited (str_opt None) );
    ( "withdraw error propagates without mutating party" >:: fun _ ->
      let err = F.cause "pc_withdraw" "no squirtle in boxes" in
      let _, steps = fake_game_steps ~withdraw_result:(Error err) () in
      let party = ref (Party_roster.of_list [ "rattata" ]) in
      let last_deposited = ref (Some "squirtle") in
      let outcome =
        Story_pc.run steps ~log:ignore ~party ~last_deposited
          (make_request ~op:Withdraw ~slot:1 ~box:2 ())
      in
      assert_that (cause_code outcome)
        (is_error_and_holds (equal_to ~printer:Fun.id "pc_withdraw"));
      assert_that (Party_roster.to_list !party) (species_list [ "rattata" ]) );
  ]

let () =
  run_test_tt_main
    ("story_pc"
    >::: decode_tests @ duplicate_species_tests @ slot_bounds_tests
         @ box_handling_tests @ withdraw_and_error_tests)

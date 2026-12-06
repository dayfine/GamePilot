(* Which member an action finds after the party changed, with two members of
   one species: the console B run 2026-11-29-03-catcher-parasect-testing-1
   swapped the shiny Parasect to slot 1, stored the old one from slot 6 and
   then fed Rare Candies to the Oddish in slot 5, because the reckoned party
   had dropped the first Parasect. Party_reading runs here with a fake read
   (each call answers the next party in its script and is counted) and fake
   handlers that update the reckoned party as the real ones do; no console. *)

open OUnit2
open Matchers
open Frlg_actions

let slot = equal_to ~printer:string_of_int
let party = equal_to ~printer:(String.concat ",")
let code = field (fun (c : Pokemon_engine.Failure.cause) -> c.code)
let text = equal_to ~printer:Fun.id
let roster = Party_roster.of_string
let old_order = "parasect,scyther,blastoise,pidgeotto,oddish,parasect"
let after_deposit = "parasect,scyther,blastoise,pidgeotto,oddish"

(* A fake read: the parties it answers in order, and how many times it read. *)
let fake_reads parties =
  let left = ref parties and reads = ref 0 in
  let read () =
    incr reads;
    match !left with
    | p :: rest ->
        left := rest;
        Ok (List.map Option.some (Party_roster.to_list (roster p)))
    | [] -> Error (Pokemon_engine.Failure.cause "no_read" "no party left")
  in
  (read, reads)

let event : Pokemon_engine.Plan.event =
  {
    id = "e";
    kind = Scene;
    way = None;
    why = "";
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

let args json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

(* Swap slots 1 and 6, store a parasect, then find the parasect to level. *)
let swap_deposit_level () =
  let read, reads = fake_reads [ old_order; after_deposit ] in
  let t = Party_reading.create ~read_species:read ~log:ignore None in
  let r = Party_reading.roster t in
  let found = ref None in
  let run (name, handler) json =
    let _, guarded = Party_reading.guard t (name, handler) in
    guarded event (args json)
  in
  let _ =
    run
      ("party_swap", fun _ _ -> Ok (r := Party_roster.swap !r 1 6))
      {|{"slot_a": 1, "slot_b": 6}|}
  in
  let _ =
    run
      ("pc_deposit", fun _ _ -> Ok (r := Party_roster.remove !r "parasect"))
      {|{"species": ["parasect"]}|}
  in
  let _ =
    run
      ( "candy_level",
        fun _ _ ->
          Ok
            (found :=
               Result.to_option (Party_roster.resolve !r (Species "parasect")))
      )
      {|{"species": "parasect", "target_level": 50, "evolve": false}|}
  in
  (!found, !reads)

let member slot species moves : Room_policy.member =
  { slot; species; level = None; moves }

let keeping =
  {
    Candy_plan.member = Species "parasect";
    policy = { rules = []; evolve = false; keep = [ "spore"; "stun-spore" ] };
  }

let read_party =
  [
    member 1 "parasect"
      (Some [ "toxic"; "stun-spore"; "poison-powder"; "leech-life" ]);
    member 2 "scyther" (Some [ "false-swipe" ]);
    member 5 "oddish" (Some [ "sweet-scent" ]);
    member 6 "parasect"
      (Some [ "spore"; "stun-spore"; "poison-powder"; "leech-life" ]);
  ]

let () =
  run_test_tt_main
    ("party identity"
    >::: [
           ( "a deposit by species drops the last member of it" >:: fun _ ->
             assert_that
               (Party_roster.to_list
                  (Party_roster.remove (roster old_order) "parasect"))
               (party
                  [ "parasect"; "scyther"; "blastoise"; "pidgeotto"; "oddish" ])
           );
           ( "swap, deposit, level: the parasect is found in slot 1" >:: fun _ ->
             assert_that (fst (swap_deposit_level ())) (is_some_and (slot 1)) );
           ( "swap, deposit, level: the party is read again after the deposit"
           >:: fun _ -> assert_that (snd (swap_deposit_level ())) (slot 2) );
           ( "a kept move picks the member that knows it" >:: fun _ ->
             assert_that
               (Candy_plan.keeping_slot keeping read_party)
               (is_ok_and_holds (slot 6)) );
           ( "no member knows the kept moves: failed before a candy" >:: fun _ ->
             assert_that
               (Candy_plan.keeping_slot keeping
                  (List.filteri (fun i _ -> i < 3) read_party))
               (is_error_and_holds (code (text "no_member_keeping"))) );
           ( "unread moves do not pass for the kept ones" >:: fun _ ->
             assert_that
               (Candy_plan.keeping_slot keeping [ member 1 "parasect" None ])
               (is_error_and_holds (code (text "no_member_keeping"))) );
         ])

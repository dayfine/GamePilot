(* Census_after_pass on a fresh kept census: what a pass that moves members
   between the boxes, the party and the Day Care, in any order, leaves in the
   census and the borrowed file. Files go to a temporary folder. *)

open OUnit2
open Matchers
open Frlg_series
module E = Frlg_actions.Box_census_steps
module B = Living_dex_borrowed

type entry = Frlg_actions.Box_census_steps.entry = {
  box : int;
  walked : int;
  slot : int;
  position : int;
  species : string option;
  level : int option;
  shiny : bool option;
}
[@@deriving test_matcher, show]

type where = Living_dex_borrowed.where = Daycare | Party [@@deriving show]

let save = Census_cache.Console "B"

let mon ~shiny box position species : E.entry =
  {
    box;
    walked = (if box < 0 then -1 else box - 1);
    slot = position;
    position;
    species = Some species;
    level = None;
    shiny = Some shiny;
  }

let party slot species = mon ~shiny:false (-1) slot species

(* The entry of [species] at that slot, from 0 (Box -1: the party). *)
let is_at ?(shiny = __) box position species =
  match_entry ~walked:__ ~slot:__ ~level:__
    ~box:(equal_to ~printer:string_of_int box)
    ~position:(equal_to ~printer:string_of_int position)
    ~species:(equal_to ~printer:[%show: string option] (Some species))
    ~shiny

let shiny = equal_to ~printer:[%show: bool option] (Some true)
let plain = equal_to ~printer:[%show: bool option] (Some false)

let borrowed_are expected =
  is_ok_and_holds (equal_to ~printer:[%show: (string * where) list] expected)

let event id action args =
  Printf.sprintf
    {|{"id": "%s", "kind": "game_action", "action": "%s", "args": %s}|} id
    action args

let take species =
  event ("take-" ^ species) "daycare_take"
    (Printf.sprintf {|{"species": "%s"}|} species)

let leave species =
  event ("leave-" ^ species) "daycare_leave"
    (Printf.sprintf {|{"species": ["%s"]}|} species)

let deposit ?(to_ = {|"living_dex"|}) species =
  event ("deposit-" ^ species) "pc_deposit"
    (Printf.sprintf {|{"species": ["%s"], "to": %s}|} species to_)

let withdraw species box pos =
  event ("withdraw-" ^ species) "pc_withdraw"
    (Printf.sprintf {|{"species": ["%s"], "from": [{"box": %d, "pos": %d}]}|}
       species box pos)

let swap a b =
  event "swap" "party_swap"
    (Printf.sprintf {|{"slot_a": %d, "slot_b": %d}|} a b)

let catch = event "catch" "wild_rng" "{}"
let release = event "release" "release_box" {|{"throwaway": ["wooper"]}|}

let plan events =
  Frlg_checkpoints.Plan_file.decode ~source:"test"
    (Yojson.Safe.from_string
       (Printf.sprintf
          {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
            "checkpoint": {"id": "t", "title": "T", "events": [%s]},
            "execution": {"menu": "full"}}|}
          (String.concat ", " events)))

let ( let* ) = Result.bind

(* [census] kept fresh and [borrowed] kept beside it, then a pass of [plan]:
   the census and borrowed shinies after it, an [Error] when the census is no
   longer fresh. *)
let after_pass ?(borrowed = []) census plan =
  let dir = Filename.temp_dir "census_after_pass_" "" in
  let dex = Filename.concat dir "dex" in
  let* plan = plan in
  let* () =
    Census_cache.store ~dir save
      (Frlg_actions.Census_ledger.to_census_json census)
  in
  let* () = B.store ~dir:dex save borrowed in
  Census_after_pass.after_pass ~cache_dir:dir save ~id:"t" ~partial:false
    ~options:Run_options.none plan;
  let* file =
    Option.to_result ~none:"the census is out of date"
      (Census_cache.fresh ~dir save)
  in
  let* entries = Census_cache.load file in
  let* borrowed = B.load ~dir:dex save in
  Ok (entries, borrowed)

let leaves ?(borrowed = []) entries got =
  assert_that (Result.map fst got)
    (is_ok_and_holds (unordered_elements_are entries));
  assert_that (Result.map snd got) (borrowed_are borrowed)

let egg_plan id =
  let* plan_dir =
    Repo_io.Repo_files.require "src/games/pokemon/frlg/programs/egg_rng/plans"
  in
  Plan_dir.load_plan ~options:Run_options.none ~plan_dir id

let day_care_tests =
  [
    ( "a parent taken back then stored is only in its box, given back"
    >:: fun _ ->
      after_pass
        ~borrowed:[ ("blastoise", B.Daycare) ]
        [ party 0 "pidgeot" ]
        (plan [ take "blastoise"; deposit "blastoise" ])
      |> leaves [ is_at (-1) 0 "pidgeot"; is_at ~shiny 8 8 "blastoise" ] );
    ( "frlg.egg_rng 05-parents-out: the parent in its box, the Ditto in the \
       party"
    >:: fun _ ->
      after_pass
        ~borrowed:[ ("blastoise", B.Daycare); ("ditto", B.Daycare) ]
        [ party 0 "pidgeot" ]
        (egg_plan "05-parents-out")
      |> leaves
           ~borrowed:[ ("ditto", Party) ]
           [
             is_at (-1) 0 "pidgeot";
             is_at ~shiny (-1) 1 "ditto";
             is_at ~shiny 8 8 "blastoise";
           ] );
    ( "frlg.egg_rng 05-parents-out beside a plain one of the species: the \
       parent is stored, the plain one stays"
    >:: fun _ ->
      after_pass
        ~borrowed:[ ("blastoise", B.Daycare); ("ditto", B.Daycare) ]
        [ party 0 "blastoise"; party 1 "pidgeot" ]
        (egg_plan "05-parents-out")
      |> leaves
           ~borrowed:[ ("ditto", Party) ]
           [
             is_at ~shiny:plain (-1) 0 "blastoise";
             is_at (-1) 1 "pidgeot";
             is_at ~shiny (-1) 2 "ditto";
             is_at ~shiny 8 8 "blastoise";
           ] );
    ( "a catch and a member taken back of one species are not known" >:: fun _ ->
      assert_that
        (after_pass
           ~borrowed:[ ("ekans", B.Daycare) ]
           [ party 0 "pidgeot" ]
           (plan
              [
                catch;
                take "ekans";
                deposit "ekans";
                deposit ~to_:{|{"box": 1, "pos": 3}|} "ekans";
              ]))
        is_error );
    ( "frlg.egg_rng 00-parents-in: both at the Day Care" >:: fun _ ->
      after_pass
        ~borrowed:[ ("ditto", B.Party) ]
        [
          party 0 "pidgeot";
          mon ~shiny:true (-1) 1 "ditto";
          mon ~shiny:true 8 8 "blastoise";
        ]
        (egg_plan "00-parents-in")
      |> leaves
           ~borrowed:[ ("blastoise", Daycare); ("ditto", Daycare) ]
           [ is_at (-1) 0 "pidgeot" ] );
    ( "one stored, another taken back and stored" >:: fun _ ->
      after_pass
        ~borrowed:[ ("blastoise", B.Daycare) ]
        [ party 0 "pidgeot"; party 1 "gloom" ]
        (plan
           [
             deposit ~to_:{|{"box": 1, "pos": 3}|} "gloom";
             take "blastoise";
             deposit "blastoise";
           ])
      |> leaves
           [
             is_at (-1) 0 "pidgeot";
             is_at 1 3 "gloom";
             is_at ~shiny 8 8 "blastoise";
           ] );
    ( "a member taken back beside a catch is not the catch" >:: fun _ ->
      after_pass
        ~borrowed:[ ("blastoise", B.Daycare) ]
        [ party 0 "pidgeot" ]
        (plan [ catch; take "blastoise"; deposit "blastoise"; deposit "ekans" ])
      |> leaves
           [
             is_at (-1) 0 "pidgeot";
             is_at ~shiny 8 8 "blastoise";
             is_at ~shiny 8 22 "ekans";
           ] );
  ]

let pc_tests =
  [
    ( "a shiny stored then withdrawn again is borrowed in the party" >:: fun _ ->
      after_pass
        ~borrowed:[ ("blastoise", B.Party) ]
        [ mon ~shiny:true (-1) 0 "blastoise"; party 1 "pidgeot" ]
        (plan [ deposit "blastoise"; withdraw "blastoise" 8 8 ])
      |> leaves
           ~borrowed:[ ("blastoise", Party) ]
           [ is_at (-1) 0 "pidgeot"; is_at ~shiny (-1) 1 "blastoise" ] );
    ( "a shiny withdrawn beside a plain one, then stored again" >:: fun _ ->
      after_pass
        [ party 0 "blastoise"; mon ~shiny:true 8 8 "blastoise" ]
        (plan [ withdraw "blastoise" 8 8; deposit "blastoise" ])
      |> leaves
           [
             is_at ~shiny:plain (-1) 0 "blastoise"; is_at ~shiny 8 8 "blastoise";
           ] );
    ( "a deposit of a member the census's party does not show is not known"
    >:: fun _ ->
      assert_that
        (after_pass [ party 0 "pidgeot" ] (plan [ deposit "raikou" ]))
        is_error );
    ( "one withdrawn after a deposit, then left at the Day Care" >:: fun _ ->
      after_pass
        [ party 0 "pidgeot"; party 1 "gloom"; mon ~shiny:true 8 8 "blastoise" ]
        (plan
           [
             deposit ~to_:{|{"box": 1, "pos": 3}|} "gloom";
             withdraw "blastoise" 8 8;
             leave "blastoise";
           ])
      |> leaves
           ~borrowed:[ ("blastoise", Daycare) ]
           [ is_at (-1) 0 "pidgeot"; is_at 1 3 "gloom" ] );
    ( "a deposit after a swap leaves the party in its swapped order" >:: fun _ ->
      after_pass
        [ party 0 "pidgeot"; party 1 "gloom"; party 2 "lapras" ]
        (plan [ swap 1 3; deposit ~to_:{|{"box": 1, "pos": 3}|} "gloom" ])
      |> leaves
           [ is_at (-1) 0 "lapras"; is_at (-1) 1 "pidgeot"; is_at 1 3 "gloom" ]
    );
    ( "a swap with a catch in the party is not known" >:: fun _ ->
      assert_that
        (after_pass
           [ party 0 "pidgeot" ]
           (plan [ catch; swap 1 2; deposit "ekans" ]))
        is_error );
    ( "a release leaves the other boxes and the party in a fresh census"
    >:: fun _ ->
      after_pass
        [
          party 0 "wooper";
          mon ~shiny:false 1 5 "wooper";
          mon ~shiny:false 4 0 "wooper";
          mon ~shiny:false 4 29 "psyduck";
          mon ~shiny:true 8 8 "blastoise";
        ]
        (plan [ release ])
      |> leaves
           [
             is_at (-1) 0 "wooper";
             is_at 1 5 "wooper";
             is_at ~shiny 8 8 "blastoise";
           ] );
  ]

let () =
  run_test_tt_main
    ("census_after_pass"
    >::: [ "day care" >::: day_care_tests; "pc" >::: pc_tests ])

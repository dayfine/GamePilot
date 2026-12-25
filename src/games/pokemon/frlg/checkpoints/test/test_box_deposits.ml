(* Box_deposits: which passed plans say what they did to the PC boxes. *)

open OUnit2
open Matchers
open Frlg_checkpoints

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

let fly = action "fly" "fly" {|{"town": "Route10"}|}
let catch = action "catch" "wild_rng" {|{}|}
let capture = action "capture" "capture" {|{}|}
let save = action "save" "save_game" {|{}|}

let deposit ?skip ?(to_ = {|"living_dex"|}) species =
  action ?skip ("deposit-" ^ species) "pc_deposit"
    (Printf.sprintf {|{"species": ["%s"], "to": %s}|} species to_)

let deposit_any species =
  action "deposit" "pc_deposit" (Printf.sprintf {|{"species": ["%s"]}|} species)

type slot = Frlg_actions.Living_dex_plan.slot = { box : int; pos : int }
[@@deriving show]

type target = Frlg_actions.Deposit_target.t =
  | Slot of slot
  | Boxes of int list
  | Living_dex
  | Stage of string
[@@deriving show]

type deposit = Box_deposits.deposit = {
  species : string;
  target : target;
  shiny : bool option;
  caught : bool;
}
[@@deriving test_matcher, show]

let changes ?(options = Run_options.none) events =
  match plan events with
  | Error e -> Error e
  | Ok p -> Box_deposits.of_plan ~options p

let only pick = Result.map (List.filter_map pick)

let deposits ?options events =
  only
    (function Box_deposits.Deposited d -> Some d | _ -> None)
    (changes ?options events)

let withdrawals events =
  only
    (function
      | Box_deposits.Withdrawn w ->
          Some
            ( w.species,
              Option.map
                (fun (s : Frlg_actions.Living_dex_plan.slot) -> (s.box, s.pos))
                w.from )
      | _ -> None)
    (changes events)

(* The kind of each change, in order. *)
let order events =
  Result.map
    (List.map (function
      | Box_deposits.Withdrawn w -> "withdrawn " ^ w.species
      | Deposited d -> "deposited " ^ d.species
      | Moved _ -> "moved"
      | Emptied _ -> "emptied"))
    (changes events)

let in_order expected =
  is_ok_and_holds (equal_to ~printer:[%show: string list] expected)

let withdraw args = action "w" "pc_withdraw" args

(* store_catch_at_center's evolve and deposit. *)
let evolve ?skip species =
  action ?skip "evolve" "evolve_catch"
    (Printf.sprintf {|{"species": "%s"}|} species)

let store species =
  action "deposit" "pc_deposit"
    (Printf.sprintf
       {|{"species": ["%s"], "evolved": true, "to": "living_dex_stage"}|}
       species)

let to_exeggutor =
  Frlg_actions.Evolve_catch.(
    Run_options.check
      [ declared; stage_declared ]
      [ ("evolve", "exeggutor:leaf-stone"); ("stage", "exeggutor") ])
  |> Result.get_ok

let stored ?(shiny = None) ~caught species target =
  match_deposit
    ~species:(equal_to ~printer:Fun.id species)
    ~target:(equal_to ~printer:show_target target)
    ~shiny:(equal_to ~printer:[%show: bool option] shiny)
    ~caught:(equal_to ~printer:Bool.to_string caught)

let holds expected = is_ok_and_holds (elements_are expected)

type party_move = Party_moves.t =
  | Leaves of string list
  | Takes of string
  | Swaps of int * int
  | Swaps_to of string * int
[@@deriving show]

let leave ?skip species =
  action ?skip "leave" "daycare_leave"
    (Printf.sprintf {|{"species": ["%s"]}|} species)

let take species =
  action "take" "daycare_take" (Printf.sprintf {|{"species": "%s"}|} species)

let swap_to species slot =
  action "s" "party_swap"
    (Printf.sprintf {|{"species": "%s", "target_slot": %d}|} species slot)

let swap_slots a b =
  action "t" "party_swap" (Printf.sprintf {|{"slot_a": %d, "slot_b": %d}|} a b)

let moves events =
  only (function Box_deposits.Moved m -> Some m | _ -> None) (changes events)

let moved expected =
  is_ok_and_holds (equal_to ~printer:[%show: party_move list] expected)

let release ?skip () =
  action ?skip "r" "release_box" {|{"throwaway": ["wooper"]}|}

let from_box value = Run_options.set Run_options.none "box" value

let emptied ?options events =
  only
    (function Box_deposits.Emptied b -> Some b | _ -> None)
    (changes ?options events)

let empties boxes = is_ok_and_holds (equal_to ~printer:[%show: int list] boxes)
let unknown = is_error
let talk = {|{"id": "talk", "kind": "talk"}|}

let suite =
  "box_deposits"
  >::: [
         ( "a plan that touches no box changes none" >:: fun _ ->
           assert_that (deposits [ save; fly ]) (holds []) );
         ( "a lift ride, a Safari exit and an egg declined change none"
         >:: fun _ ->
           let lift =
             action "lift" "lift_floor" {|{"from": "1F", "to": "4F"}|}
           in
           let decline = action "decline" "daycare_decline_egg" "{}" in
           let retire = action "retire" "safari_retire" "{}" in
           assert_that (deposits [ lift; retire; decline ]) (holds []) );
         ( "an RNG catch stored in its slot is a shiny there" >:: fun _ ->
           assert_that
             (deposits [ fly; save; catch; deposit "ekans" ])
             (holds
                [ stored ~shiny:(Some true) ~caught:true "ekans" Living_dex ])
         );
         ( "a catch that may be plain leaves the boxes unknown" >:: fun _ ->
           let keeping value =
             action "catch" "wild_rng"
               (Printf.sprintf {|{"keep_plain": %b}|} value)
           in
           assert_that
             (deposits [ keeping true; deposit "ekans" ])
             (is_error_and_holds (contains_substring "may be plain"));
           assert_that
             (deposits [ keeping false; deposit "ekans" ])
             (holds
                [ stored ~shiny:(Some true) ~caught:true "ekans" Living_dex ])
         );
         ( "a plain catch stored in a named slot is not known shiny" >:: fun _ ->
           assert_that
             (deposits
                [ capture; deposit ~to_:{|{"box": 9, "pos": 13}|} "gloom" ])
             (holds
                [ stored ~caught:true "gloom" (Slot { box = 9; pos = 13 }) ]) );
         ( "a party member stored is not a catch" >:: fun _ ->
           assert_that
             (deposits [ deposit "raikou" ])
             (holds [ stored ~caught:false "raikou" Living_dex ]) );
         ( "a deposit with no \"to\" leaves the boxes unknown" >:: fun _ ->
           assert_that (deposits [ catch; deposit_any "ekans" ]) unknown );
         ( "a catch kept in the party leaves the boxes unknown" >:: fun _ ->
           assert_that (deposits [ catch; fly ]) unknown );
         ( "a deposit that may be skipped leaves the boxes unknown" >:: fun _ ->
           assert_that (deposits [ catch; deposit ~skip:"x" "ekans" ]) unknown
         );
         ( "a withdraw of one named species is listed" >:: fun _ ->
           let events =
             [ withdraw {|{"species": "ekans"}|}; deposit "ekans" ]
           in
           assert_that (withdrawals events)
             (is_ok_and_holds (equal_to [ ("ekans", None) ]));
           assert_that (deposits events)
             (holds [ stored ~caught:false "ekans" Living_dex ]) );
         ( "a withdraw from named slots lists each slot" >:: fun _ ->
           let events =
             [
               withdraw
                 {|{"species": ["pidgey", "nidoran-m"],
                    "from": [{"box": 8, "pos": 17}, {"box": 9, "pos": 2}]}|};
               deposit "pidgeot";
             ]
           in
           assert_that (withdrawals events)
             (is_ok_and_holds
                (equal_to
                   [ ("pidgey", Some (8, 17)); ("nidoran-m", Some (9, 2)) ])) );
         ( "a withdraw of any species leaves the boxes unknown" >:: fun _ ->
           assert_that (changes [ withdraw {|{}|} ]) unknown );
         ( "withdraws, deposits and party moves are listed in plan order"
         >:: fun _ ->
           assert_that
             (order
                [
                  take "ditto";
                  deposit "raikou";
                  withdraw {|{"species": "ekans"}|};
                  swap_to "parasect" 1;
                  deposit "ekans";
                ])
             (in_order
                [
                  "moved";
                  "deposited raikou";
                  "withdrawn ekans";
                  "moved";
                  "deposited ekans";
                ]) );
         ( "a branch with a capture in an arm leaves the boxes unknown"
         >:: fun _ ->
           let branch arm =
             Printf.sprintf
               {|{"id": "b", "kind": "branch", "when": "f", "then": [%s]}|} arm
           in
           assert_that
             (deposits [ save; branch (capture ^ ", " ^ deposit "ekans") ])
             (is_error_and_holds
                (contains_substring "a branch that may change the boxes")) );
         ( "a branch of walks keeps the boxes" >:: fun _ ->
           let branch arm =
             Printf.sprintf
               {|{"id": "b", "kind": "branch", "when": "f", "then": [%s]}|} arm
           in
           assert_that (deposits [ save; branch fly ]) (holds []) );
         ( "a talk keeps the boxes: a gift comes through its own action"
         >:: fun _ -> assert_that (deposits [ save; talk; fly ]) (holds []) );
         ( "an action not known to keep the boxes leaves them unknown"
         >:: fun _ ->
           assert_that (deposits [ action "x" "box_census" {|{}|} ]) unknown );
         ( "the Day Care keeps the boxes and lists its moves in order"
         >:: fun _ ->
           let events = [ leave "ditto"; fly; take "ditto" ] in
           assert_that (deposits events) (holds []);
           assert_that (moves events)
             (moved [ Leaves [ "ditto" ]; Takes "ditto" ]) );
         ( "a species swapped to a slot keeps the boxes, listed in order"
         >:: fun _ ->
           let events = [ swap_to "parasect" 1; fly; swap_slots 2 3 ] in
           assert_that (deposits events) (holds []);
           assert_that (moves events)
             (moved [ Swaps_to ("parasect", 1); Swaps (2, 3) ]) );
         ( "a swap by a known move is not followed" >:: fun _ ->
           assert_that
             (deposits
                [
                  action "s" "party_swap"
                    {|{"knows": "spore", "target_slot": 1}|};
                ])
             unknown );
         ( "a swap while a catch is in the party is not followed" >:: fun _ ->
           assert_that
             (changes [ catch; swap_to "parasect" 1; deposit "ekans" ])
             unknown );
         ( "a member withdrawn is not the catch stored after it" >:: fun _ ->
           assert_that
             (deposits
                [
                  catch;
                  withdraw {|{"species": "raikou"}|};
                  deposit "raikou";
                  deposit "ekans";
                ])
             (holds
                [
                  stored ~caught:false "raikou" Living_dex;
                  stored ~shiny:(Some true) ~caught:true "ekans" Living_dex;
                ]) );
         ( "a plan with no Day Care event moves no one" >:: fun _ ->
           assert_that (moves [ save; fly ]) (moved []) );
         ( "a Day Care move that may be skipped is not known" >:: fun _ ->
           assert_that (moves [ leave ~skip:"x" "ditto" ]) unknown );
         ( "entering a Pokémon Center and the bike keep the boxes" >:: fun _ ->
           assert_that
             (deposits
                [
                  action "e" "center_enter" {|{}|};
                  action "r" "register_bike" {|{}|};
                  action "b" "ride_bike" {|{}|};
                  action "x" "center_exit" {|{}|};
                ])
             (holds []) );
         ( "a catch kept as caught (no --options evolve) is known" >:: fun _ ->
           assert_that
             (deposits [ catch; evolve "exeggcute"; store "exeggcute" ])
             (holds
                [
                  stored ~shiny:(Some true) ~caught:true "exeggcute" Living_dex;
                ]) );
         ( "an evolved catch is stored as its stage" >:: fun _ ->
           assert_that
             (deposits ~options:to_exeggutor
                [ catch; evolve "exeggcute"; store "exeggcute" ])
             (holds
                [
                  stored ~shiny:(Some true) ~caught:true "exeggutor"
                    (Stage "exeggutor");
                ]) );
         ( "evolving a member the plan did not catch is not known" >:: fun _ ->
           assert_that
             (deposits ~options:to_exeggutor
                [ evolve "exeggcute"; store "exeggcute" ])
             unknown );
         ( "an evolution that may be skipped is not known" >:: fun _ ->
           assert_that
             (deposits
                [ catch; evolve ~skip:"x" "exeggcute"; store "exeggcute" ])
             unknown );
         ( "an in-game trade leaves the boxes unknown" >:: fun _ ->
           assert_that
             (deposits
                [
                  action "t" "ingame_trade"
                    {|{"species": "spearow", "receive": "farfetchd"}|};
                ])
             unknown );
         ( "a release empties the box the run names" >:: fun _ ->
           assert_that (emptied [ release () ]) (empties [ 4 ]);
           assert_that
             (emptied ~options:(from_box "2") [ release () ])
             (empties [ 2 ]) );
         ( "a release keeps its place among the deposits" >:: fun _ ->
           assert_that
             (order [ catch; deposit "ekans"; release () ])
             (in_order [ "deposited ekans"; "emptied" ]) );
         ( "a release of a box it may not empty, or that may be skipped, is \
            not known"
         >:: fun _ ->
           assert_that (emptied ~options:(from_box "3") [ release () ]) unknown;
           assert_that (emptied [ release ~skip:"x" () ]) unknown );
       ]

let () = run_test_tt_main suite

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
  action ?skip "deposit" "pc_deposit"
    (Printf.sprintf {|{"species": ["%s"], "to": %s}|} species to_)

let deposit_any species =
  action "deposit" "pc_deposit" (Printf.sprintf {|{"species": ["%s"]}|} species)

type slot = Frlg_actions.Living_dex_plan.slot = { box : int; pos : int }
[@@deriving show]

type target = Frlg_actions.Deposit_target.t =
  | Slot of slot
  | Living_dex
  | Living_dex_if_free
[@@deriving show]

type deposit = Box_deposits.deposit = {
  species : string;
  target : target;
  shiny : bool option;
  caught : bool;
}
[@@deriving test_matcher, show]

let deposits events =
  match plan events with
  | Error e -> Error e
  | Ok p -> Box_deposits.of_plan ~options:Run_options.none p

let stored ?(shiny = None) ~caught species target =
  match_deposit
    ~species:(equal_to ~printer:Fun.id species)
    ~target:(equal_to ~printer:show_target target)
    ~shiny:(equal_to ~printer:[%show: bool option] shiny)
    ~caught:(equal_to ~printer:Bool.to_string caught)

let holds expected = is_ok_and_holds (elements_are expected)

type daycare = Box_deposits.daycare = Leaves of string list | Takes of string
[@@deriving show]

let leave ?skip species =
  action ?skip "leave" "daycare_leave"
    (Printf.sprintf {|{"species": ["%s"]}|} species)

let take species =
  action "take" "daycare_take" (Printf.sprintf {|{"species": "%s"}|} species)

let moves events =
  match plan events with
  | Error e -> Error e
  | Ok p -> Box_deposits.daycare_moves p

let moved expected =
  is_ok_and_holds (equal_to ~printer:[%show: daycare list] expected)

let unknown = is_error
let talk = {|{"id": "talk", "kind": "talk"}|}

let suite =
  "box_deposits"
  >::: [
         ( "a plan that touches no box changes none" >:: fun _ ->
           assert_that (deposits [ save; fly ]) (holds []) );
         ( "an RNG catch stored in its slot is a shiny there" >:: fun _ ->
           assert_that
             (deposits [ fly; save; catch; deposit "ekans" ])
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
         ( "a withdraw leaves the boxes unknown" >:: fun _ ->
           assert_that
             (deposits [ action "w" "pc_withdraw" {|{"species": "ekans"}|} ])
             unknown );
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
         ( "a plan with no Day Care event moves no one" >:: fun _ ->
           assert_that (moves [ save; fly ]) (moved []) );
         ( "a Day Care move that may be skipped is not known" >:: fun _ ->
           assert_that (moves [ leave ~skip:"x" "ditto" ]) unknown );
         ( "an in-game trade leaves the boxes unknown" >:: fun _ ->
           assert_that
             (deposits
                [
                  action "t" "ingame_trade"
                    {|{"species": "spearow", "receive": "farfetchd"}|};
                ])
             unknown );
       ]

let () = run_test_tt_main suite

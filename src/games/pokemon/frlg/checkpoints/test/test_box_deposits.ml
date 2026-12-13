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

let describe (d : Box_deposits.deposit) =
  Printf.sprintf "%s%s%s%s" d.species
    (match d.target with
    | Living_dex -> " to its slot"
    | Living_dex_if_free -> " to its slot if free"
    | Slot s -> Printf.sprintf " to %d/%d" s.box s.pos)
    (match d.shiny with Some true -> " shiny" | _ -> "")
    (if d.caught then " caught" else "")

let deposits events =
  match plan events with
  | Error e -> Error e
  | Ok p ->
      Result.map (List.map describe)
        (Box_deposits.of_plan ~options:Run_options.none p)

let holds expected =
  is_ok_and_holds (equal_to ~printer:(String.concat "; ") expected)

let unknown = is_error

let suite =
  "box_deposits"
  >::: [
         ( "a plan that touches no box changes none" >:: fun _ ->
           assert_that (deposits [ save; fly ]) (holds []) );
         ( "an RNG catch stored in its slot is a shiny there" >:: fun _ ->
           assert_that
             (deposits [ fly; save; catch; deposit "ekans" ])
             (holds [ "ekans to its slot shiny caught" ]) );
         ( "a plain catch stored in a named slot is not known shiny" >:: fun _ ->
           assert_that
             (deposits
                [ capture; deposit ~to_:{|{"box": 9, "pos": 13}|} "gloom" ])
             (holds [ "gloom to 9/13 caught" ]) );
         ( "a party member stored is not a catch" >:: fun _ ->
           assert_that
             (deposits [ deposit "raikou" ])
             (holds [ "raikou to its slot" ]) );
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
       ]

let () = run_test_tt_main suite

(* Chaining two checkpoints via Checkpoint_run.run's returned ending position
   and ?at parameter: checkpoint 1 ends indoors, and checkpoint 2 receives that
   position via ?at and walks outside before running its first event. *)

open OUnit2
open Matchers
open Frlg_checkpoints
open Frlg_overworld_fixtures
module S = Scripted_screen

let house_grid : Pokemon_engine.Pose.grid =
  {
    map = "PalletTown_PlayersHouse_1F";
    tiles = [ { x = 4; y = 6 } ];
    facing = Some South;
  }

let house_observed : Pokemon_engine.Pose.observed =
  {
    at_map = "PalletTown_PlayersHouse_1F";
    at_tile = { x = 4; y = 6 };
    faces = Some South;
  }

let pallet_door_grid : Pokemon_engine.Pose.grid =
  { map = "PalletTown"; tiles = [ { x = 6; y = 8 } ]; facing = None }

let pallet_door_observed : Pokemon_engine.Pose.observed =
  { at_map = "PalletTown"; at_tile = { x = 6; y = 8 }; faces = Some South }

let plan ~id ~start events =
  Pokemon_engine.Plan.make ~game:"frlg"
    ~checkpoint:{ checkpoint_id = id; title = id; start; events }
    ~execution:[] ()

let talk_event id : Pokemon_engine.Plan.event =
  {
    id;
    kind = Talk;
    way = None;
    why = "talk";
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

let fly_event : Pokemon_engine.Plan.event =
  {
    id = "fly_celadon";
    kind = Named_action [];
    way = Some "fly";
    why = "fly away";
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

let react screen (p : S.press) =
  if S.holds_dpad p && p.hold_ms > 160 then (
    S.show screen ~at_ms:(p.at_ms + p.hold_ms + 50) S.Black;
    S.show screen ~at_ms:(p.at_ms + p.hold_ms + 450) S.Overworld);
  if p.buttons = [ Wire.A ] then (
    S.show screen ~at_ms:(p.at_ms + 200) S.Dialog;
    S.show screen ~at_ms:(p.at_ms + 1200) S.Overworld)

let options () : Checkpoint_run.options =
  {
    state = None;
    party = Some (Frlg_actions.Party_roster.of_list []);
    center = None;
    grind_cap = None;
    gait = Walking;
    end_check_only = false;
    program_options = Run_options.none;
    default_frame_model = Frlg_actions.Wild_rng_plan.default_frame_model;
    rng_reset_mode = Frlg_actions.Rng_reset.Mgba;
    console_id = None;
    open_stage = Fun.const (Error "no living dex");
    log = ignore;
  }

let is_pose expected =
  is_ok_and_holds
    (is_some_and
       (equal_to ~printer:Pokemon_engine.Pose.observed_to_string expected))

let test_handoff_indoors_to_anywhere_outdoors _ =
  let screen = S.create ~react () in
  let cp1 =
    plan ~id:"cp1" ~start:(Some (Grid house_grid)) [ talk_event "indoor_talk" ]
  in
  let cp2 = plan ~id:"cp2" ~start:(Some (Anywhere Outdoors)) [ fly_event ] in
  let flew = ref false in
  let stub_fly =
    ( "fly",
      fun _ _ ->
        flew := true;
        Ok () )
  in
  let end1 =
    S.run screen (fun () ->
        Checkpoint_run.run (options ()) Frlg_world.pallet cp1)
  in
  assert_that end1 (is_pose house_observed);
  let at = Result.get_ok end1 in
  let end2 =
    S.run screen (fun () ->
        Checkpoint_run.run ?at ~actions:[ stub_fly ] (options ())
          Frlg_world.pallet cp2)
  in
  assert_that end2 (is_pose pallet_door_observed);
  assert_that !flew (equal_to ~printer:string_of_bool true)

let test_handoff_indoors_to_grid_start _ =
  let screen = S.create ~react () in
  let cp1 =
    plan ~id:"cp1" ~start:(Some (Grid house_grid)) [ talk_event "indoor_talk" ]
  in
  let cp2 =
    plan ~id:"cp2" ~start:(Some (Grid pallet_door_grid))
      [ talk_event "outdoor_talk" ]
  in
  let end1 =
    S.run screen (fun () ->
        Checkpoint_run.run (options ()) Frlg_world.pallet cp1)
  in
  assert_that end1 (is_pose house_observed);
  let at = Result.get_ok end1 in
  let end2 =
    S.run screen (fun () ->
        Checkpoint_run.run ?at (options ()) Frlg_world.pallet cp2)
  in
  assert_that end2 (is_pose pallet_door_observed)

(* The place not known, as after a roaming hunt: [start]'s run, and whether its
   Fly was pressed. *)
let run_from_unknown start =
  let flew = ref false in
  let stub_fly =
    ( "fly",
      fun _ _ ->
        flew := true;
        Ok () )
  in
  let end_ =
    S.run (S.create ~react ()) (fun () ->
        Checkpoint_run.run ~assume_start:false ~actions:[ stub_fly ]
          (options ()) Frlg_world.pallet
          (plan ~id:"cp" ~start:(Some start) [ fly_event ]))
  in
  (end_, !flew)

let test_unknown_place_flies_from_anywhere _ =
  assert_that
    (run_from_unknown (Anywhere Outdoors))
    (pair (is_ok_and_holds is_none) (equal_to ~printer:string_of_bool true))

let test_unknown_place_fails_a_tile_start _ =
  assert_that
    (run_from_unknown (Grid pallet_door_grid))
    (pair is_error (equal_to ~printer:string_of_bool false))

let () =
  run_test_tt_main
    ("start_handoff"
    >::: [
           "checkpoint 1 ending indoors hands off ?at to anywhere outdoors \
            checkpoint 2" >:: test_handoff_indoors_to_anywhere_outdoors;
           "checkpoint 1 ending indoors hands off ?at to grid-start checkpoint \
            2" >:: test_handoff_indoors_to_grid_start;
           "an unknown place: a start anywhere outdoors flies"
           >:: test_unknown_place_flies_from_anywhere;
           "an unknown place: a start on a tile fails"
           >:: test_unknown_place_fails_a_tile_start;
         ])

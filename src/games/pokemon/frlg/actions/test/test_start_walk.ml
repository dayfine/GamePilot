(* FireRed's Checkpoint_game walking to a checkpoint's declared start before
   event 1 on a scripted screen: starting inside the house walks out to the
   declared door start before the first event, and starting on an unreachable
   map fails at "start" before event 1 runs. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen

let pallet_door : Pokemon_engine.Pose.grid =
  { map = "PalletTown"; tiles = [ { x = 6; y = 8 } ]; facing = None }

let house : Pokemon_engine.Pose.observed =
  {
    at_map = "PalletTown_PlayersHouse_1F";
    at_tile = { x = 4; y = 6 };
    faces = None;
  }

let unreachable : Pokemon_engine.Pose.observed =
  { at_map = "NoSuchMap"; at_tile = { x = 1; y = 1 }; faces = None }

let talk_event : Pokemon_engine.Plan.event =
  {
    id = "greet";
    kind = Talk;
    way = None;
    why = "talk at door";
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

let checkpoint : Pokemon_engine.Plan.checkpoint =
  {
    checkpoint_id = "door_talk";
    title = "talk at pallet door";
    start = Some (Grid pallet_door);
    events = [ talk_event ];
  }

let react screen (p : S.press) =
  if S.holds_dpad p && p.hold_ms > 160 then (
    S.show screen ~at_ms:(p.at_ms + p.hold_ms + 50) S.Black;
    S.show screen ~at_ms:(p.at_ms + p.hold_ms + 450) S.Overworld);
  if p.buttons = [ Wire.A ] then (
    S.show screen ~at_ms:(p.at_ms + 200) S.Dialog;
    S.show screen ~at_ms:(p.at_ms + 1200) S.Overworld)

let config () : Checkpoint_game.config =
  {
    world = Frlg_world.pallet;
    gait = Walking;
    flee = ignore;
    flags = (fun _ -> false);
    party = Some (Party_roster.of_list []);
    grind_cap = None;
    center = None;
    reload = (fun () -> Ok ());
    program_options = Run_options.none;
    default_frame_model = Wild_rng_plan.default_frame_model;
    rng_reset_mode = Rng_reset.Mgba;
    console_id = None;
    log = ignore;
  }

let run start =
  let screen = S.create ~react () in
  let t = Checkpoint_game.create (config ()) ~start in
  let result =
    S.run screen (fun () ->
        Pokemon_engine.Runner.run (Checkpoint_game.game t) checkpoint)
  in
  (result, (Checkpoint_game.game t).position (), screen)

let test_walks_from_house_to_start _ =
  let result, at, _ = run (Some house) in
  let expected : Pokemon_engine.Pose.observed =
    { at_map = "PalletTown"; at_tile = { x = 6; y = 8 }; faces = Some South }
  in
  assert_that result is_ok;
  assert_that at
    (is_some_and
       (equal_to ~printer:Pokemon_engine.Pose.observed_to_string expected))

let test_unreachable_start_fails_before_event_1 _ =
  let result, _, screen = run (Some unreachable) in
  assert_that result
    (is_error_and_holds
       (field
          (fun (f : Pokemon_engine.Failure.t) -> f.event_id)
          (equal_to ~printer:Fun.id "start")));
  assert_that result
    (is_error_and_holds
       (field
          (fun (f : Pokemon_engine.Failure.t) -> f.event_index)
          (equal_to ~printer:string_of_int 0)));
  assert_that (S.presses_text screen) (equal_to ~printer:Fun.id "")

let () =
  run_test_tt_main
    ("start_walk"
    >::: [
           "walks from house to declared start before event 1"
           >:: test_walks_from_house_to_start;
           "unreachable map fails at start before any input"
           >:: test_unreachable_start_fails_before_event_1;
         ])

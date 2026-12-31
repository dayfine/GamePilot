(* FireRed's Checkpoint_game walking to a checkpoint's declared start before
   event 1 on a scripted screen: both Grid starts and Anywhere Outdoors starts
   (walking out of indoors, holding when already outdoors, and failing on an
   unreachable map before event 1 runs). *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld
open Frlg_overworld_fixtures
module S = Scripted_screen

let pallet_door : Pokemon_engine.Pose.grid =
  { map = "PalletTown"; tiles = [ { x = 6; y = 8 } ]; facing = None }

let pallet_outdoors : Pokemon_engine.Pose.observed =
  { at_map = "PalletTown"; at_tile = { x = 6; y = 8 }; faces = Some South }

let house : Pokemon_engine.Pose.observed =
  {
    at_map = "PalletTown_PlayersHouse_1F";
    at_tile = { x = 4; y = 6 };
    faces = None;
  }

let prize_room : Pokemon_engine.Pose.observed =
  {
    at_map = "CeladonCity_GameCorner_PrizeRoom";
    at_tile = { x = 4; y = 5 };
    faces = Some North;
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

let grid_checkpoint : Pokemon_engine.Plan.checkpoint =
  {
    checkpoint_id = "door_talk";
    title = "talk at pallet door";
    start = Some (Grid pallet_door);
    events = [ talk_event ];
  }

let outdoors_checkpoint : Pokemon_engine.Plan.checkpoint =
  {
    checkpoint_id = "fly_start";
    title = "anywhere outdoors start";
    start = Some (Anywhere Outdoors);
    events = [ talk_event ];
  }

let celadon_world =
  Frlg_world.world [ "CeladonCity"; "CeladonCity_GameCorner_PrizeRoom" ]

let react screen (p : S.press) =
  if S.holds_dpad p && p.hold_ms > 160 then (
    S.show screen ~at_ms:(p.at_ms + p.hold_ms + 50) S.Black;
    S.show screen ~at_ms:(p.at_ms + p.hold_ms + 450) S.Overworld);
  if p.buttons = [ Wire.A ] then (
    S.show screen ~at_ms:(p.at_ms + 200) S.Dialog;
    S.show screen ~at_ms:(p.at_ms + 1200) S.Overworld)

let config ?(world = Frlg_world.pallet) () : Checkpoint_game.config =
  {
    world;
    gait = Walking;
    flee = (fun () -> Ok ());
    flags = (fun _ -> false);
    party = Some (Party_roster.of_list []);
    grind_cap = None;
    center = None;
    reload = (fun () -> Ok ());
    program_options = Run_options.none;
    default_frame_model = Wild_rng_plan.default_frame_model;
    rng_reset_mode = Rng_reset.Mgba;
    console_id = None;
    open_stage = Fun.const (Error "no living dex");
    log = ignore;
  }

let run ?world cp start =
  let dpad = ref false in
  let react_and_track screen p =
    if S.holds_dpad p then dpad := true;
    react screen p
  in
  let screen = S.create ~react:react_and_track () in
  let t = Checkpoint_game.create (config ?world ()) ~start in
  let result =
    S.run screen (fun () ->
        Pokemon_engine.Runner.run (Checkpoint_game.game t) cp)
  in
  (result, (Checkpoint_game.game t).position (), screen, !dpad)

let is_pose expected =
  is_some_and
    (equal_to ~printer:Pokemon_engine.Pose.observed_to_string expected)

let fails_at_start result =
  assert_that result
    (is_error_and_holds
       (field
          (fun (f : Pokemon_engine.Failure.t) -> f.event_id)
          (equal_to ~printer:Fun.id "start")));
  assert_that result
    (is_error_and_holds
       (field
          (fun (f : Pokemon_engine.Failure.t) -> f.event_index)
          (equal_to ~printer:string_of_int 0)))

let test_walks_from_house_to_start _ =
  let result, at, _, _ = run grid_checkpoint (Some house) in
  assert_that result is_ok;
  assert_that at (is_pose pallet_outdoors)

let test_unreachable_start_fails_before_event_1 _ =
  let result, _, screen, _ = run grid_checkpoint (Some unreachable) in
  fails_at_start result;
  assert_that (S.presses_text screen) (equal_to ~printer:Fun.id "")

let test_anywhere_outdoors_walks_out_of_house _ =
  let result, at, _, moved = run outdoors_checkpoint (Some house) in
  assert_that result is_ok;
  assert_that at (is_pose pallet_outdoors);
  assert_that moved (equal_to ~printer:string_of_bool true)

let test_anywhere_outdoors_walks_out_of_prize_room _ =
  let result, at, _, moved =
    run ~world:celadon_world outdoors_checkpoint (Some prize_room)
  in
  assert_that result is_ok;
  assert_that moved (equal_to ~printer:string_of_bool true);
  assert_that at
    (is_some_and
       (field
          (fun (p : Pokemon_engine.Pose.observed) -> p.at_map)
          (equal_to ~printer:Fun.id "CeladonCity")))

let test_anywhere_outdoors_already_outdoors_holds _ =
  let result, at, _, moved = run outdoors_checkpoint (Some pallet_outdoors) in
  assert_that result is_ok;
  assert_that at (is_pose pallet_outdoors);
  assert_that moved (equal_to ~printer:string_of_bool false)

let test_anywhere_outdoors_unreachable_fails _ =
  let result, _, screen, _ = run outdoors_checkpoint (Some unreachable) in
  fails_at_start result;
  assert_that (S.presses_text screen) (equal_to ~printer:Fun.id "")

let test_is_outdoors _ =
  let world =
    Frlg_world.world
      [
        "PalletTown";
        "PalletTown_PlayersHouse_1F";
        "CeladonCity";
        "CeladonCity_GameCorner_PrizeRoom";
        "FourIsland";
        "MtEmber_Exterior";
        "MtEmber_Summit";
        "CeruleanCave_1F";
        "ViridianForest";
      ]
  in
  let check expected map =
    assert_that
      (Route_target.is_outdoors world map)
      (equal_to ~printer:string_of_bool expected)
  in
  check true "PalletTown";
  check true "CeladonCity";
  check true "FourIsland";
  check true "MtEmber_Exterior";
  (* Open to the sky, but the game counts it as underground and refuses Fly. *)
  check false "MtEmber_Summit";
  check false "PalletTown_PlayersHouse_1F";
  check false "CeladonCity_GameCorner_PrizeRoom";
  check false "CeruleanCave_1F";
  check false "ViridianForest";
  check false "NoSuchMap"

let () =
  run_test_tt_main
    ("start_walk"
    >::: [
           "walks from house to declared start before event 1"
           >:: test_walks_from_house_to_start;
           "unreachable map fails at start before any input"
           >:: test_unreachable_start_fails_before_event_1;
           "anywhere outdoors from house walks outside before event 1"
           >:: test_anywhere_outdoors_walks_out_of_house;
           "anywhere outdoors from prize room walks outside before event 1"
           >:: test_anywhere_outdoors_walks_out_of_prize_room;
           "anywhere outdoors already outdoors holds without walking"
           >:: test_anywhere_outdoors_already_outdoors_holds;
           "anywhere outdoors on unknown map fails at start"
           >:: test_anywhere_outdoors_unreachable_fails;
           "is_outdoors distinguishes outdoor and indoor maps"
           >:: test_is_outdoors;
         ])

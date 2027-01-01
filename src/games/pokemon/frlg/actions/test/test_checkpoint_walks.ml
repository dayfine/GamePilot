(* Unit tests for Frlg_actions.Checkpoint_walks.step on Scripted_screen:
   Scripted_screen stands in for the game clock, button sink and screen probes
   on Pallet Town's grid. Covers trainer_wait dialog trigger and pose adoption,
   explicit trainer_wait_timeout failure (both directly and through
   Checkpoint_game.run_own), and plain steps without waiting for dialog. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen
module Failure = Pokemon_engine.Failure

type cause = Failure.cause = { code : string; detail : string; repeats : bool }
[@@deriving test_matcher, show]

let text = equal_to ~printer:Fun.id
let bool = equal_to ~printer:string_of_bool
let int_eq = equal_to ~printer:string_of_int

let pose_on ?(faces = Some Grid_geometry.Direction.West) map x y :
    Pokemon_engine.Pose.observed =
  { at_map = map; at_tile = { x; y }; faces }

let make_event ?way ?declared_after id : Pokemon_engine.Plan.event =
  {
    id;
    kind = Pokemon_engine.Plan.Game (Step Grid_geometry.Direction.West);
    way;
    why = id;
    skip_if = [];
    declared_after;
    once_per_save = false;
    time_limit_s = None;
  }

let make_config () : Checkpoint_state.config =
  {
    world = Frlg_world.pallet;
    gait = Walking;
    flee = (fun () -> Ok ());
    flags = (fun _ -> false);
    party = Some (Party_roster.of_list [ "blastoise" ]);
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

let make_state ?(start = Some (pose_on "PalletTown" 12 9)) () =
  Checkpoint_state.create (make_config ()) ~start

let test_step_trainer_wait_triggers_and_adopts_pose _ =
  let t = make_state () in
  let declared_after =
    Pokemon_engine.Pose.Grid
      { map = "PalletTown"; tiles = [ { x = 11; y = 9 } ]; facing = Some South }
  in
  let ev = make_event ~way:"trainer_wait" ~declared_after "sight" in
  let react screen (p : S.press) =
    if S.holds_dpad p then
      S.show screen ~at_ms:(p.at_ms + p.hold_ms + 300) S.Dialog
  in
  let screen = S.create ~react () in
  let res =
    S.run screen (fun () ->
        Checkpoint_walks.step t ev Grid_geometry.Direction.West)
  in
  assert_that res is_ok;
  assert_that
    (Option.map (fun (at : Pokemon_engine.Pose.observed) -> at.at_tile.x) t.at)
    (is_some_and (int_eq 11));
  assert_that
    (Option.bind t.at (fun (at : Pokemon_engine.Pose.observed) -> at.faces))
    (is_some_and (equal_to Grid_geometry.Direction.South));
  assert_that (screen.S.clock_ms < 5_000) (bool true)

let test_step_trainer_wait_timeout_fails_cleanly _ =
  let t = make_state () in
  let declared_after =
    Pokemon_engine.Pose.Grid
      { map = "PalletTown"; tiles = [ { x = 5; y = 5 } ]; facing = Some North }
  in
  let ev = make_event ~way:"trainer_wait" ~declared_after "sight" in
  let screen = S.create () in
  let res =
    S.run screen (fun () ->
        Checkpoint_walks.step t ev Grid_geometry.Direction.West)
  in
  assert_that res
    (is_error_and_holds
       (match_cause
          ~code:(text "trainer_wait_timeout")
          ~detail:__ ~repeats:(bool false)));
  assert_that
    (Option.map (fun (at : Pokemon_engine.Pose.observed) -> at.at_tile.x) t.at)
    (is_some_and (int_eq 11));
  assert_that (screen.S.clock_ms < 40_000) (bool true)

let test_step_trainer_wait_via_checkpoint_game_fails_on_timeout _ =
  let cg =
    Checkpoint_game.create (make_config ())
      ~start:(Some (pose_on "PalletTown" 12 9))
  in
  let game = Checkpoint_game.game cg in
  let ev = make_event ~way:"trainer_wait" "sight" in
  let screen = S.create () in
  let res =
    S.run screen (fun () ->
        game.run_own ev (Pokemon_engine.Pokemon_action.Step West))
  in
  assert_that res
    (is_error_and_holds
       (match_cause
          ~code:(text "trainer_wait_timeout")
          ~detail:__ ~repeats:(bool false)))

let test_step_plain_does_not_wait_for_dialog _ =
  let t = make_state () in
  let ev = make_event "plain_step" in
  let screen = S.create () in
  let res =
    S.run screen (fun () ->
        Checkpoint_walks.step t ev Grid_geometry.Direction.West)
  in
  assert_that res is_ok;
  assert_that
    (Option.map (fun (at : Pokemon_engine.Pose.observed) -> at.at_tile.x) t.at)
    (is_some_and (int_eq 11));
  assert_that (screen.S.clock_ms < 5_000) (bool true)

let suite =
  "checkpoint_walks"
  >::: [
         "step trainer_wait triggers and adopts declared_after"
         >:: test_step_trainer_wait_triggers_and_adopts_pose;
         "step trainer_wait timeout fails cleanly"
         >:: test_step_trainer_wait_timeout_fails_cleanly;
         "step trainer_wait via Checkpoint_game fails on timeout"
         >:: test_step_trainer_wait_via_checkpoint_game_fails_on_timeout;
         "plain step succeeds without waiting for dialog"
         >:: test_step_plain_does_not_wait_for_dialog;
       ]

let () = run_test_tt_main suite

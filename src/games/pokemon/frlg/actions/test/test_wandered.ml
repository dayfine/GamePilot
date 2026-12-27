(* Checkpoint_state.wandered: a roaming hunt that passed leaves the player's
   place unknown, wherever the hunt began; one that failed changes nothing. *)

open OUnit2
open Matchers
open Frlg_actions
module Pose = Pokemon_engine.Pose

let config : Checkpoint_state.config =
  {
    world = Frlg_overworld_fixtures.Frlg_world.pallet;
    gait = Walking;
    flee = (fun () -> Ok ());
    flags = (fun _ -> false);
    party = None;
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

let celadon : Pose.observed =
  { at_map = "CeladonCity"; at_tile = { x = 48; y = 12 }; faces = Some South }

(* The place reckoned after a hunt from Celadon City that ended so. *)
let place_after outcome =
  let t = Checkpoint_state.create config ~start:(Some celadon) in
  ignore (Checkpoint_state.wandered t outcome : (unit, string) result);
  t.at

let tests =
  [
    ( "a hunt that passed: unknown" >:: fun _ ->
      assert_that (place_after (Ok ())) is_none );
    ( "a hunt that failed: as before" >:: fun _ ->
      assert_that
        (place_after (Error "no roamer"))
        (is_some_and (equal_to ~printer:Pose.observed_to_string celadon)) );
  ]

let () = run_test_tt_main ("wandered" >::: tests)

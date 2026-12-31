(* Unit tests for Frlg_actions.Story_travel on Scripted_screen: trainer_wait
   dialog trigger vs explicit timeout error (without double-waiting when
   event.way = Some "trainer_wait"), bad_args/position_unknown handling, and
   party_moves invalidation across hall_of_fame and setup_battle through
   Checkpoint_game. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen
module Party = Scripted_party
module Failure = Pokemon_engine.Failure

type cause = Failure.cause = { code : string; detail : string; repeats : bool }
[@@deriving test_matcher, show]

let text = equal_to ~printer:Fun.id
let bool = equal_to ~printer:string_of_bool
let int_eq = equal_to ~printer:string_of_int

let pose_on ?(faces = Some Grid_geometry.Direction.West) map x y :
    Pokemon_engine.Pose.observed =
  { at_map = map; at_tile = { x; y }; faces }

let make_event ?(kind = Pokemon_engine.Plan.Named_action []) ?way
    ?declared_after id : Pokemon_engine.Plan.event =
  {
    id;
    kind;
    way;
    why = id;
    skip_if = [];
    declared_after;
    once_per_save = false;
    time_limit_s = None;
  }

let make_config ~log () : Checkpoint_state.config =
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
    log;
  }

let make_state ?(start = Some (pose_on "PalletTown" 12 9)) () =
  Checkpoint_state.create (make_config ~log:ignore ()) ~start

let run_game_action game name event args =
  let handler = List.assoc name game.Pokemon_engine.Game.game_actions in
  handler event args

let blastoise_party = [ Party.member "BLASTOISE" 55 ~moves:[ "SURF" ] ]
let splash_party = [ Party.member "MAGIKARP" 5 ~moves:[ "SPLASH" ] ]
let level_args = [ ("slot", `Int 1); ("min", `Int 1) ]
let league_pose = pose_on ~faces:(Some North) "PokemonLeague_ChampionsRoom" 6 7

(* A talk followed by a battle in events triggers ensure_party_moves before
   talking; we return immediately once Talk opens a short dialog. *)
let talk_then_battle_events =
  [
    make_event ~kind:Talk "check_talk";
    make_event ~kind:(Game (Battle { may_lose = false })) "after_battle";
  ]

let check_moves_via_talk game =
  let talk = List.hd talk_then_battle_events in
  game.Pokemon_engine.Game.run_builtin talk

let party_and_talk_react members =
  let party_step = Party.react members in
  fun screen (p : S.press) ->
    match (p.buttons, S.screen_at screen p.at_ms) with
    | [ Wire.A ], S.Overworld ->
        S.show screen ~at_ms:(p.at_ms + 100) S.Dialog;
        S.show screen ~at_ms:(p.at_ms + 400) S.Overworld
    | _ -> party_step screen p

let test_trainer_wait_triggers_and_adopts_pose _ =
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
        Story_travel.trainer_wait t ev [ ("direction", `String "west") ])
  in
  assert_that res is_ok;
  assert_that
    (Option.map (fun (at : Pokemon_engine.Pose.observed) -> at.at_tile.x) t.at)
    (is_some_and (int_eq 11));
  assert_that
    (Option.bind t.at (fun (at : Pokemon_engine.Pose.observed) -> at.faces))
    (is_some_and (equal_to Grid_geometry.Direction.South));
  assert_that (screen.S.clock_ms < 5_000) (bool true)

let test_trainer_wait_timeout_fails_cleanly _ =
  let t = make_state () in
  let declared_after =
    Pokemon_engine.Pose.Grid
      { map = "PalletTown"; tiles = [ { x = 5; y = 5 } ]; facing = Some North }
  in
  let ev = make_event ~way:"trainer_wait" ~declared_after "sight" in
  let screen = S.create () in
  let res =
    S.run screen (fun () ->
        Story_travel.trainer_wait t ev [ ("direction", `String "west") ])
  in
  assert_that res
    (is_error_and_holds
       (match_cause
          ~code:(text "trainer_wait_timeout")
          ~detail:__ ~repeats:(bool false)));
  (* Physical step moved from (12, 9) to (11, 9); declared_after (5, 5) was not
     adopted on failure, and only one 30 s wait ran (no double wait). *)
  assert_that
    (Option.map (fun (at : Pokemon_engine.Pose.observed) -> at.at_tile.x) t.at)
    (is_some_and (int_eq 11));
  assert_that (screen.S.clock_ms < 40_000) (bool true)

let test_trainer_wait_bad_args _ =
  let t = make_state () in
  let ev = make_event ~way:"trainer_wait" "sight" in
  let bad_cases =
    [ []; [ ("direction", `Int 1) ]; [ ("direction", `String "up") ] ]
  in
  List.iter
    (fun args ->
      assert_that
        (Story_travel.trainer_wait t ev args)
        (is_error_and_holds
           (match_cause ~code:(text "bad_args") ~detail:__ ~repeats:(bool true))))
    bad_cases

let test_trainer_wait_unknown_position_fails _ =
  let t = make_state ~start:None () in
  let ev = make_event ~way:"trainer_wait" "sight" in
  let res = Story_travel.trainer_wait t ev [ ("direction", `String "west") ] in
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "position_unknown") ~detail:__
          ~repeats:(bool false)))

let test_hall_of_fame_invalidates_party_moves _ =
  assert_that
    (List.mem "hall_of_fame" Story_travel.party_moves_kept)
    (bool false);
  let cg =
    Checkpoint_game.create ~events:talk_then_battle_events
      (make_config ~log:ignore ())
      ~start:(Some league_pose)
  in
  let game = Checkpoint_game.game cg in
  let base_react = party_and_talk_react blastoise_party in
  let hof_phase = ref false in
  let react screen (p : S.press) =
    if !hof_phase then
      match (p.buttons, S.screen_at screen p.at_ms) with
      | [ Wire.B ], S.Overworld ->
          S.show screen ~at_ms:(p.at_ms + 100) S.Load_menu
      | [ Wire.A ], S.Load_menu ->
          S.show screen ~at_ms:(p.at_ms + 100) S.Overworld
      | _ -> ()
    else base_react screen p
  in
  let screen = S.create ~react () in
  let level_res =
    S.run screen (fun () ->
        run_game_action game "level" (make_event ~way:"level" "lv") level_args)
  in
  assert_that level_res is_ok;
  let starts_before = Party.count screen Wire.Start in
  hof_phase := true;
  let hof_res =
    S.run screen (fun () ->
        run_game_action game "hall_of_fame"
          (make_event ~way:"hall_of_fame" "hof")
          [])
  in
  assert_that hof_res is_ok;
  hof_phase := false;
  let talk_res = S.run screen (fun () -> check_moves_via_talk game) in
  assert_that talk_res is_ok;
  (* hall_of_fame invalidated party_moves, so the next battle-ahead talk had to
     re-open the Start menu to read moves instead of reusing the cache. *)
  assert_that (Party.count screen Wire.Start) (int_eq (starts_before + 1))

let test_ride_bike_keeps_party_moves _ =
  let cg =
    Checkpoint_game.create ~events:talk_then_battle_events
      (make_config ~log:ignore ())
      ~start:(Some league_pose)
  in
  let game = Checkpoint_game.game cg in
  let screen = S.create ~react:(party_and_talk_react blastoise_party) () in
  let level_res =
    S.run screen (fun () ->
        run_game_action game "level" (make_event ~way:"level" "lv") level_args)
  in
  assert_that level_res is_ok;
  let starts_before = Party.count screen Wire.Start in
  let bike_res =
    S.run screen (fun () ->
        run_game_action game "ride_bike" (make_event ~way:"ride_bike" "bike") [])
  in
  assert_that bike_res is_ok;
  let talk_res = S.run screen (fun () -> check_moves_via_talk game) in
  assert_that talk_res is_ok;
  assert_that (Party.count screen Wire.Start) (int_eq starts_before)

let test_setup_battle_invalidates_party_moves_after_battle _ =
  let cg =
    Checkpoint_game.create ~events:talk_then_battle_events
      (make_config ~log:ignore ())
      ~start:(Some league_pose)
  in
  let game = Checkpoint_game.game cg in
  let screen = S.create ~react:(party_and_talk_react blastoise_party) () in
  let level_res =
    S.run screen (fun () ->
        run_game_action game "level" (make_event ~way:"level" "lv") level_args)
  in
  assert_that level_res is_ok;
  let starts_before = Party.count screen Wire.Start in
  let now = screen.S.clock_ms in
  S.show screen ~at_ms:now S.Battle;
  S.show screen ~at_ms:(now + 200) S.Overworld;
  let battle_res =
    S.run screen (fun () ->
        run_game_action game "setup_battle"
          (make_event ~way:"setup_battle" "boss")
          [ ("foes", `List [ `String "onix" ]) ])
  in
  assert_that battle_res is_ok;
  let talk_res = S.run screen (fun () -> check_moves_via_talk game) in
  assert_that talk_res is_ok;
  (* Setup_battle.run called forget_party_moves after the battle, so the next
     battle-ahead talk re-read moves from the Start menu. *)
  assert_that (Party.count screen Wire.Start) (int_eq (starts_before + 1))

let test_setup_battle_receives_cached_moves_on_entry _ =
  (* A lead with only non-damaging moves makes Setup_battle's script_for fail
     with no_damaging_move only if Checkpoint_game preserved party_moves on
     entry (had changing_party cleared it to None before entry, script_for would
     have returned Ok None while already in S.Battle). *)
  let cg =
    Checkpoint_game.create
      (make_config ~log:ignore ())
      ~start:(Some league_pose)
  in
  let game = Checkpoint_game.game cg in
  let screen = S.create ~react:(Party.react splash_party) () in
  let level_res =
    S.run screen (fun () ->
        run_game_action game "level" (make_event ~way:"level" "lv") level_args)
  in
  assert_that level_res is_ok;
  S.show screen ~at_ms:screen.S.clock_ms S.Battle;
  let res =
    S.run screen (fun () ->
        run_game_action game "setup_battle"
          (make_event ~way:"setup_battle" "boss")
          [ ("foes", `List [ `String "onix" ]) ])
  in
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "no_damaging_move") ~detail:__ ~repeats:__))

let suite =
  "story_travel"
  >::: [
         "trainer_wait triggers and adopts declared_after"
         >:: test_trainer_wait_triggers_and_adopts_pose;
         "trainer_wait timeout fails cleanly"
         >:: test_trainer_wait_timeout_fails_cleanly;
         "trainer_wait rejects bad args" >:: test_trainer_wait_bad_args;
         "trainer_wait fails with unknown position"
         >:: test_trainer_wait_unknown_position_fails;
         "hall_of_fame invalidates party_moves"
         >:: test_hall_of_fame_invalidates_party_moves;
         "ride_bike keeps party_moves" >:: test_ride_bike_keeps_party_moves;
         "setup_battle invalidates party_moves after battle"
         >:: test_setup_battle_invalidates_party_moves_after_battle;
         "setup_battle receives cached party_moves on entry"
         >:: test_setup_battle_receives_cached_moves_on_entry;
       ]

let () = run_test_tt_main suite

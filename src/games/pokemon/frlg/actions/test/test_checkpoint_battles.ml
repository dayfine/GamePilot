(* Checkpoint_battles bag-close failure paths on a Scripted_screen read through
   FRLG's readers (recorded mGBA/Switch probe fixtures in place of a daemon):
   when Menu_input.close_through_fades fails on a stuck bag or stalled fade-in,
   use_bag_item returns Error with the cause and battle_on finishes cleanly
   instead of letting Menu_input.Action_failed escape uncaught. *)

open OUnit2
open Matchers
open Frlg_actions
open Frlg_overworld_fixtures
module S = Scripted_screen
module T = Grid_sim_fixtures.Screen_timeline

type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

let text = equal_to ~printer:Fun.id
let option_text = equal_to ~printer:[%show: string option]

(* Singles player HP box and Asleep badge stats (Battle_screen.player_box +
   Battle_hud.player_status = Some Asleep), so use_battle_heal opens the bag
   to cure sleep instead of skipping when S.Battle's double-battle fixture has
   no singles player HP box. *)
let solid mean stddev = Wire.Color_stats { mean; stddev }
let zero : Wire.rgb = { r = 0.; g = 0.; b = 0. }

let asleep_battle_probes =
  let light = solid { r = 255.; g = 255.; b = 235. } zero in
  let dark = solid { r = 72.; g = 106.; b = 98. } zero in
  let plain =
    solid { r = 100.; g = 100.; b = 100. } { r = 50.; g = 50.; b = 50. }
  in
  let asleep = solid { r = 150.; g = 150.; b = 150. } zero in
  [
    ("battle.player.left", light);
    ("battle.player.top", light);
    ("battle.player.bottom", dark);
    ("battle.player.right", dark);
    ("battle.player.background", plain);
    ("battle.hud.player_status", asleep);
  ]

let open_bag_react ?on_close () screen (p : S.press) =
  let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
  match (p.buttons, S.screen_at screen p.at_ms) with
  | [ Wire.A ], S.Battle -> show 100 (S.Bag_items [])
  | [ Wire.B ], S.Bag_items _ -> Option.iter (fun f -> f screen p) on_close
  | _ -> ()

let make_screen ?(unread_pocket = false) ?on_close () =
  let drop_arrows probes =
    List.filter
      (fun (id, _) -> id <> "bag.arrow_left" && id <> "bag.arrow_right")
      probes
  in
  let game =
    {
      S.game with
      probes =
        (fun ~subscribed s ->
          let p = S.game.probes ~subscribed s in
          match s with
          | S.Battle -> asleep_battle_probes @ p
          | S.Bag_items _ when unread_pocket -> drop_arrows p
          | _ -> p);
    }
  in
  let screen = T.create ~game ~react:(open_bag_react ?on_close ()) () in
  T.show screen ~at_ms:0 S.Battle;
  screen

let battle_screen ?on_close () = make_screen ?on_close ()
let unread_pocket_screen () = make_screen ~unread_pocket:true ()

let run_use_bag_item screen =
  T.run screen (fun () ->
      Effects.with_probes Frlg_battle.Battle_look.probes (fun () ->
          Checkpoint_battles.use_bag_item ~log:ignore ~needs_party:false
            [ "x-special" ]))

let make_state ~log =
  let config : Checkpoint_state.config =
    {
      world = Frlg_world.pallet;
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
      open_stage = Fun.const (Error "unused");
      log;
    }
  in
  Checkpoint_state.create config ~start:None

let heal_item : Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.item =
  { pocket = Frlg_readers.Bag_screen.Items; row = -1; on_slot = Some 0 }

let run_heal_battle screen =
  let logs = ref [] in
  let log msg = logs := msg :: !logs in
  let state = make_state ~log in
  let script =
    Pokemon_battle.Battle_script.make ~opening:[ Item heal_item ] Stop
  in
  let wrap (steps : _ Pokemon_battle.Battle.game_steps) =
    { steps with next_event = (fun ~timeout_ms:_ -> Action_menu) }
  in
  let outcome =
    T.run screen (fun () -> Checkpoint_battles.battle_on state wrap script)
  in
  (outcome, List.rev !logs)

let has_sub ~sub s =
  let n = String.length sub in
  let rec go i =
    if i + n > String.length s then false
    else if String.sub s i n = sub then true
    else go (i + 1)
  in
  go 0

let failed_reason =
  matching ~msg:"Failed"
    (function
      | Pokemon_battle.Scripted_battle.Failed { why; _ } -> Some why
      | Over _ -> None)
    (text "the item in row -1 was not used")

let expect_heal_failed (outcome, logs) =
  assert_that outcome failed_reason;
  assert_that
    (List.exists (has_sub ~sub:"not_closed") logs)
    (equal_to ~printer:string_of_bool true)

let tests =
  [
    ( "use_bag_item: stuck bag returns not_closed Error instead of raising"
    >:: fun _ ->
      let screen = battle_screen () in
      assert_that (run_use_bag_item screen)
        (is_error_and_holds
           (match_cause ~code:(text "not_closed")
              ~detail:(text "the bag closed did not show")
              ~repeats:(equal_to ~printer:string_of_bool false))) );
    ( "use_bag_item: stalled fade-in returns not_closed Error instead of raising"
    >:: fun _ ->
      let on_close screen (p : S.press) =
        S.show screen ~at_ms:(p.at_ms + 100) S.Black
      in
      let screen = battle_screen ~on_close () in
      assert_that (run_use_bag_item screen)
        (is_error_and_holds
           (match_cause ~code:(text "not_closed")
              ~detail:(text "the screen after the bag did not show")
              ~repeats:(equal_to ~printer:string_of_bool false))) );
    ( "use_bag_item: pocket turn failure with stuck bag returns not_closed Error"
    >:: fun _ ->
      let screen = unread_pocket_screen () in
      assert_that (run_use_bag_item screen)
        (is_error_and_holds
           (match_cause ~code:(text "not_closed")
              ~detail:(text "the bag closed did not show")
              ~repeats:(equal_to ~printer:string_of_bool false))) );
    ( "use_bag_item: missing item returns Ok None when bag closes through fade"
    >:: fun _ ->
      let on_close screen (p : S.press) =
        S.show screen ~at_ms:(p.at_ms + 100) S.Black;
        S.show screen ~at_ms:(p.at_ms + 400) S.Battle
      in
      let screen = battle_screen ~on_close () in
      assert_that (run_use_bag_item screen) (is_ok_and_holds (option_text None))
    );
    ( "battle_on: missing heal item with stuck bag logs not_closed and fails \
       cleanly"
    >:: fun _ ->
      let screen = battle_screen () in
      expect_heal_failed (run_heal_battle screen) );
    ( "battle_on: heal pocket turn failure with stuck bag logs not_closed and \
       fails cleanly"
    >:: fun _ ->
      let screen = unread_pocket_screen () in
      expect_heal_failed (run_heal_battle screen) );
  ]

let () = run_test_tt_main ("checkpoint_battles" >::: tests)

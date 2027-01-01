(* Unit tests for Frlg_actions.Story_slope on Scripted_screen: per-run isolated
   item counting, slope search dialog/battle handling without mislogging found
   items, and explicit error propagation in flee_battle, check_full_hp, and arg
   decoders. Scripted_screen stands in for the daemon with recorded FireRed
   probe fixtures and injected party-health color probes. *)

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

let dummy_event ?declared_after id : Pokemon_engine.Plan.event =
  {
    id;
    kind = Named_action [];
    way = None;
    why = id;
    skip_if = [];
    declared_after;
    once_per_save = false;
    time_limit_s = None;
  }

let make_state ?(flee = fun () -> Ok ()) ~log () =
  let cfg : Checkpoint_state.config =
    {
      world = Frlg_world.pallet;
      gait = Walking;
      flee;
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
  in
  Checkpoint_state.create cfg ~start:None

let action_of actions name = List.assoc name actions

(* Screen_timeline handles Race and Submit; translate race_then's Race_held and
   Replace to them so slope searches run directly on Scripted_screen. *)
let run_with_race_then screen f =
  let open Effect.Deep in
  S.run screen (fun () ->
      try_with f ()
        {
          effc =
            (fun (type a) (eff : a Effect.t) ->
              match eff with
              | Effects.Race_held (cmds, stop) ->
                  Some
                    (fun (k : (a, _) continuation) ->
                      continue k (Effects.race cmds ~stop))
              | Effects.Replace cmds ->
                  Some
                    (fun (k : (a, _) continuation) ->
                      continue k (Effects.submit cmds))
              | _ -> None);
        })

(* Scripted Start menu -> Bag Items pocket -> B back to overworld. *)
let bag_react ~items_ref screen (p : S.press) =
  let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
  match (p.buttons, S.screen_at screen p.at_ms) with
  | [ Wire.Start ], S.Overworld -> show 200 (S.Start_menu 0)
  | [ Wire.A ], S.Start_menu 2 ->
      show 100 S.Black;
      show 900 (S.Bag_items !items_ref)
  | [ Wire.B ], S.Bag_items _ ->
      show 100 S.Black;
      show 500 S.Overworld
  | _ -> ()

let run_count_items actions items args =
  let items_ref = ref items in
  let screen = S.create ~react:(bag_react ~items_ref) () in
  let fn = action_of actions "count_items" in
  S.run screen (fun () -> fn (dummy_event "count_items") args)

let test_count_items_increase_passes _ =
  let t = make_state ~log:ignore () in
  let actions = Story_slope.actions t in
  let before =
    run_count_items actions
      [ ("RARE CANDY", 2) ]
      [ ("items", `List [ `String "rare-candy" ]) ]
  in
  let after =
    run_count_items actions
      [ ("RARE CANDY", 3) ]
      [ ("items", `List [ `String "rare-candy" ]); ("found", `Bool true) ]
  in
  assert_that before is_ok;
  assert_that after is_ok

let test_count_items_unchanged_fails _ =
  let t = make_state ~log:ignore () in
  let actions = Story_slope.actions t in
  let before =
    run_count_items actions
      [ ("RARE CANDY", 2) ]
      [ ("items", `List [ `String "rare-candy" ]) ]
  in
  let after =
    run_count_items actions
      [ ("RARE CANDY", 2) ]
      [ ("items", `List [ `String "rare-candy" ]); ("found", `Bool true) ]
  in
  assert_that before is_ok;
  assert_that after
    (is_error_and_holds
       (match_cause ~code:(text "item_not_found")
          ~detail:(text "rare-candy: 2, was 2")
          ~repeats:__))

let test_count_items_isolated_across_runs _ =
  let t1 = make_state ~log:ignore () in
  let t2 = make_state ~log:ignore () in
  let actions1 = Story_slope.actions t1 in
  let actions2 = Story_slope.actions t2 in
  let run1 =
    run_count_items actions1
      [ ("RARE CANDY", 5) ]
      [ ("items", `List [ `String "rare-candy" ]) ]
  in
  let run2 =
    run_count_items actions2
      [ ("RARE CANDY", 2) ]
      [ ("items", `List [ `String "rare-candy" ]); ("found", `Bool true) ]
  in
  assert_that run1 is_ok;
  assert_that run2 is_ok

let test_count_items_propagates_bag_error _ =
  let t = make_state ~log:ignore () in
  let actions = Story_slope.actions t in
  let react screen (p : S.press) =
    let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
    match (p.buttons, S.screen_at screen p.at_ms) with
    | [ Wire.Start ], S.Overworld -> show 200 (S.Start_menu 0)
    | [ Wire.A ], S.Start_menu 2 ->
        show 100 S.Black;
        show 500 S.Overworld
    | _ -> ()
  in
  let screen = S.create ~react () in
  let fn = action_of actions "count_items" in
  let res =
    S.run screen (fun () ->
        fn (dummy_event "count") [ ("items", `List [ `String "rare-candy" ]) ])
  in
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "no_bag") ~detail:__ ~repeats:__))

let test_count_items_bad_args _ =
  let t = make_state ~log:ignore () in
  let fn = action_of (Story_slope.actions t) "count_items" in
  let bad_cases =
    [
      [];
      [ ("items", `List []) ];
      [ ("items", `List [ `String "rare-candy"; `Int 1 ]) ];
      [ ("items", `List [ `String "rare-candy" ]); ("found", `String "yes") ];
    ]
  in
  List.iter
    (fun args ->
      assert_that
        (fn (dummy_event "count") args)
        (is_error_and_holds
           (match_cause ~code:(text "bad_args") ~detail:__ ~repeats:(bool true))))
    bad_cases

let test_slope_dialog_stop_does_not_log_found _ =
  let logs = ref [] in
  let t = make_state ~log:(fun s -> logs := s :: !logs) () in
  let fn = action_of (Story_slope.actions t) "slope" in
  let opened = ref false in
  let react screen (p : S.press) =
    if (not !opened) && List.mem Wire.A p.buttons then (
      opened := true;
      S.show screen ~at_ms:(p.at_ms + 50) S.Dialog;
      S.show screen ~at_ms:(p.at_ms + 1000) S.Overworld)
  in
  let screen = S.create ~react () in
  let res =
    run_with_race_then screen (fun () ->
        fn (dummy_event "slope")
          [ ("moves", `List [ `String "search south 3 rare-candy" ]) ])
  in
  let lines = List.rev !logs in
  assert_that res is_ok;
  assert_that (List.mem "Slope: found rare-candy." lines) (bool false);
  assert_that
    (List.exists
       (String.starts_with ~prefix:"Slope: dialog stopped search for rare-candy")
       lines)
    (bool true)

let test_slope_dialog_leading_to_battle_fights _ =
  let logs = ref [] in
  let t = make_state ~log:(fun s -> logs := s :: !logs) () in
  let fn = action_of (Story_slope.actions t) "slope" in
  let dialog_opened = ref false in
  let battle_started = ref false in
  let react screen (p : S.press) =
    if (not !dialog_opened) && List.mem Wire.A p.buttons then (
      dialog_opened := true;
      S.show screen ~at_ms:(p.at_ms + 50) S.Dialog)
    else if
      !dialog_opened && (not !battle_started)
      && S.screen_at screen p.at_ms = S.Dialog
      && List.mem Wire.A p.buttons
    then (
      battle_started := true;
      S.show screen ~at_ms:(p.at_ms + 100) S.Battle;
      S.show screen ~at_ms:(p.at_ms + 4000) S.Overworld)
  in
  let screen = S.create ~react () in
  let res =
    run_with_race_then screen (fun () ->
        fn (dummy_event "slope")
          [ ("moves", `List [ `String "search south 3 rare-candy" ]) ])
  in
  let lines = List.rev !logs in
  assert_that res is_ok;
  assert_that (List.mem "Slope: found rare-candy." lines) (bool false);
  assert_that
    (List.mem "Slope: Biker battle started; fighting it." lines)
    (bool true)

let test_slope_battle_stop_fights _ =
  let logs = ref [] in
  let t = make_state ~log:(fun s -> logs := s :: !logs) () in
  let fn = action_of (Story_slope.actions t) "slope" in
  let started = ref false in
  let react screen (p : S.press) =
    if (not !started) && List.mem Wire.Down p.buttons then (
      started := true;
      S.show screen ~at_ms:(p.at_ms + 50) S.Battle;
      S.show screen ~at_ms:(p.at_ms + 4000) S.Overworld)
  in
  let screen = S.create ~react () in
  let res =
    run_with_race_then screen (fun () ->
        fn (dummy_event "slope")
          [ ("moves", `List [ `String "search south 3 rare-candy" ]) ])
  in
  let lines = List.rev !logs in
  assert_that res is_ok;
  assert_that (List.mem "Slope: found rare-candy." lines) (bool false);
  assert_that
    (List.mem "Slope: Biker battle started; fighting it." lines)
    (bool true)

let test_slope_trailing_dialog_starts_battle _ =
  let logs = ref [] in
  let t = make_state ~log:(fun s -> logs := s :: !logs) () in
  let fn = action_of (Story_slope.actions t) "slope" in
  let dialog_shown = ref false in
  let battle_shown = ref false in
  let react screen (p : S.press) =
    if (not !dialog_shown) && List.mem Wire.Left p.buttons then (
      dialog_shown := true;
      S.show screen ~at_ms:(p.at_ms + 50) S.Dialog)
    else if
      !dialog_shown && (not !battle_shown)
      && S.screen_at screen p.at_ms = S.Dialog
      && List.mem Wire.A p.buttons
    then (
      battle_shown := true;
      S.show screen ~at_ms:(p.at_ms + 100) S.Battle;
      S.show screen ~at_ms:(p.at_ms + 4000) S.Overworld)
  in
  let screen = S.create ~react () in
  let res =
    S.run screen (fun () ->
        fn (dummy_event "slope") [ ("moves", `List [ `String "step west 1" ]) ])
  in
  assert_that res is_ok;
  assert_that
    (List.mem "Slope: Biker battle started; fighting it." (List.rev !logs))
    (bool true)

let test_slope_roll_interrupt_fights_and_resumes _ =
  let logs = ref [] in
  let t = make_state ~log:(fun s -> logs := s :: !logs) () in
  let fn = action_of (Story_slope.actions t) "slope" in
  let screen = S.create () in
  S.show screen ~at_ms:200 S.Battle;
  S.show screen ~at_ms:4200 S.Overworld;
  let res =
    S.run screen (fun () ->
        fn (dummy_event "slope")
          [ ("moves", `List [ `String "roll 10"; `String "step south 1" ]) ])
  in
  assert_that res is_ok;
  assert_that
    (List.mem "Slope: Biker battle started; fighting it." (List.rev !logs))
    (bool true)

let test_slope_search_not_found _ =
  let t = make_state ~log:ignore () in
  let fn = action_of (Story_slope.actions t) "slope" in
  let screen = S.create () in
  let res =
    run_with_race_then screen (fun () ->
        fn (dummy_event "slope")
          [ ("moves", `List [ `String "search south 2 rare-candy" ]) ])
  in
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "slope_not_found")
          ~detail:(text "hidden item not found: rare-candy")
          ~repeats:(bool false)))

let test_slope_bad_args _ =
  let t = make_state ~log:ignore () in
  let fn = action_of (Story_slope.actions t) "slope" in
  let bad_cases =
    [
      [];
      [ ("moves", `List []) ];
      [ ("moves", `List [ `String "roll 2"; `Int 3 ]) ];
      [ ("moves", `List [ `String "fly south 1" ]) ];
      [ ("moves", `List [ `String "step south 0" ]) ];
      [ ("moves", `List [ `String "search south -1 rare-candy" ]) ];
    ]
  in
  List.iter
    (fun args ->
      assert_that
        (fn (dummy_event "slope") args)
        (is_error_and_holds
           (match_cause ~code:(text "bad_args") ~detail:__ ~repeats:(bool true))))
    bad_cases

let test_flee_battle_timeout_does_not_flee _ =
  let fled = ref false in
  let t =
    make_state
      ~flee:(fun () ->
        fled := true;
        Ok ())
      ~log:ignore ()
  in
  let fn = action_of (Story_slope.actions t) "flee_battle" in
  let screen = S.create () in
  let res = S.run screen (fun () -> fn (dummy_event "flee") []) in
  assert_that !fled (bool false);
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "flee_no_battle") ~detail:__
          ~repeats:(bool false)))

let test_flee_battle_propagates_flee_error _ =
  let err = Failure.cause "flee_blocked" "cannot escape" in
  let t = make_state ~flee:(fun () -> Error err) ~log:ignore () in
  let fn = action_of (Story_slope.actions t) "flee_battle" in
  let screen = S.create () in
  S.show screen ~at_ms:100 S.Battle;
  let res = S.run screen (fun () -> fn (dummy_event "flee") []) in
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "flee_blocked") ~detail:(text "cannot escape")
          ~repeats:(bool false)))

let test_flee_battle_success_adopts_pose _ =
  let screen = S.create () in
  S.show screen ~at_ms:100 S.Battle;
  let t =
    make_state
      ~flee:(fun () ->
        S.show screen ~at_ms:(screen.S.clock_ms + 100) S.Overworld;
        Ok ())
      ~log:ignore ()
  in
  let fn = action_of (Story_slope.actions t) "flee_battle" in
  let declared_after =
    Pokemon_engine.Pose.Grid
      { map = "Route16"; tiles = [ { x = 32; y = 13 } ]; facing = Some West }
  in
  let res =
    S.run screen (fun () -> fn (dummy_event ~declared_after "flee") [])
  in
  assert_that res is_ok;
  assert_that (Checkpoint_state.map_now t) (is_some_and (text "Route16"))

(* Color probes for lead party health (slot 1): 12 HP segments and status box. *)
let color_probe id (r, g, b) =
  ( id,
    Wire.Color_stats { mean = { r; g; b }; stddev = { r = 0.; g = 0.; b = 0. } }
  )

let hp_probes ~filled =
  List.init 12 (fun i ->
      let rgb = if i < filled then (40., 200., 80.) else (80., 80., 80.) in
      color_probe (Printf.sprintf "party.hp.1.%d" i) rgb)

let healthy_probe = color_probe "party.status.1" (60., 140., 200.)
let statused_probe = color_probe "party.status.1" (180., 60., 160.)

let party_react screen (p : S.press) =
  let show d s = S.show screen ~at_ms:(p.at_ms + d) s in
  match (p.buttons, S.screen_at screen p.at_ms) with
  | [ Wire.Start ], S.Overworld -> show 200 (S.Start_menu 0)
  | [ Wire.A ], S.Start_menu 1 ->
      show 100 S.Black;
      show 500 (S.Party 1)
  | [ Wire.B ], S.Party _ ->
      show 100 S.Black;
      show 500 S.Overworld
  | _ -> ()

let run_check_full_hp ?(drop_on_health_probes = false) ~probes () =
  let logs = ref [] in
  let t = make_state ~log:(fun s -> logs := s :: !logs) () in
  let fn = action_of (Story_slope.actions t) "check_full_hp" in
  let screen = S.create ~react:party_react () in
  screen.S.more_probes <-
    (fun ~subscribed:_ -> function S.Party _ -> probes | _ -> []);
  let run_body () = fn (dummy_event "check_full_hp") [] in
  let res =
    if not drop_on_health_probes then S.run screen run_body
    else
      let open Effect.Deep in
      S.run screen (fun () ->
          try_with run_body ()
            {
              effc =
                (fun (type a) (eff : a Effect.t) ->
                  match eff with
                  | Effects.Subscribe ps
                    when List.exists
                           (fun (p : Wire.probe_spec) ->
                             p.id = "party.status.1")
                           ps ->
                      Some
                        (fun (k : (a, _) continuation) ->
                          S.show screen ~at_ms:screen.S.clock_ms S.Overworld;
                          continue k (Effects.subscribe ps))
                  | _ -> None);
            })
  in
  (res, List.rev !logs)

let test_check_full_hp_healthy_passes _ =
  let res, logs =
    run_check_full_hp ~probes:(healthy_probe :: hp_probes ~filled:12) ()
  in
  assert_that res is_ok;
  assert_that (List.mem "Story: lead HP is full and healthy." logs) (bool true)

let test_check_full_hp_low_hp_fails _ =
  let res, _ =
    run_check_full_hp ~probes:(healthy_probe :: hp_probes ~filled:6) ()
  in
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "hp_not_full") ~detail:__ ~repeats:(bool false)))

let test_check_full_hp_statused_fails _ =
  let res, _ =
    run_check_full_hp ~probes:(statused_probe :: hp_probes ~filled:12) ()
  in
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "status_not_clear") ~detail:__
          ~repeats:(bool false)))

let test_check_full_hp_unread_hp_fails _ =
  let res, _ = run_check_full_hp ~probes:[ healthy_probe ] () in
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "hp_unread") ~detail:__ ~repeats:(bool false)))

let test_check_full_hp_unread_status_fails _ =
  let res, _ = run_check_full_hp ~probes:(hp_probes ~filled:12) () in
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "status_unread") ~detail:__
          ~repeats:(bool false)))

let test_check_full_hp_unread_party_fails _ =
  let res, _ = run_check_full_hp ~drop_on_health_probes:true ~probes:[] () in
  assert_that res
    (is_error_and_holds
       (match_cause ~code:(text "health_unread") ~detail:__
          ~repeats:(bool false)))

let suite =
  "story_slope"
  >::: [
         "count_items increase passes" >:: test_count_items_increase_passes;
         "count_items unchanged fails" >:: test_count_items_unchanged_fails;
         "count_items isolated across runs"
         >:: test_count_items_isolated_across_runs;
         "count_items propagates bag error"
         >:: test_count_items_propagates_bag_error;
         "count_items rejects bad args" >:: test_count_items_bad_args;
         "slope dialog stop does not log found"
         >:: test_slope_dialog_stop_does_not_log_found;
         "slope dialog leading to battle fights"
         >:: test_slope_dialog_leading_to_battle_fights;
         "slope battle stop fights" >:: test_slope_battle_stop_fights;
         "slope trailing dialog starts battle"
         >:: test_slope_trailing_dialog_starts_battle;
         "slope roll interrupt fights and resumes"
         >:: test_slope_roll_interrupt_fights_and_resumes;
         "slope search not found fails" >:: test_slope_search_not_found;
         "slope rejects bad args" >:: test_slope_bad_args;
         "flee_battle timeout does not flee"
         >:: test_flee_battle_timeout_does_not_flee;
         "flee_battle propagates flee error"
         >:: test_flee_battle_propagates_flee_error;
         "flee_battle success adopts pose"
         >:: test_flee_battle_success_adopts_pose;
         "check_full_hp healthy passes" >:: test_check_full_hp_healthy_passes;
         "check_full_hp low HP fails" >:: test_check_full_hp_low_hp_fails;
         "check_full_hp statused fails" >:: test_check_full_hp_statused_fails;
         "check_full_hp unread HP fails" >:: test_check_full_hp_unread_hp_fails;
         "check_full_hp unread status fails"
         >:: test_check_full_hp_unread_status_fails;
         "check_full_hp unread party fails"
         >:: test_check_full_hp_unread_party_fails;
       ]

let () = run_test_tt_main suite

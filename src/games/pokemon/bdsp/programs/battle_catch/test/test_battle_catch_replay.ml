(* Today's catcher on what console A showed in two catches that went wrong
   (2026-11-29, a shiny Latios), before #468 and #472.

   battle-catch-testing-9: the catcher was started again after manual
   switches. The recorded frames show Swampert (6) on the field, Latios
   paralysed in the red, and the list Swampert, Electrode, Milotic, Infernape,
   Garchomp, Venusaur with Venusaur (2) fainted. Taking save order for the
   list, the catcher's "switch to slot 2" picked row 1, Electrode, and its
   move 1, Discharge, knocked Latios out. Here today's readers find that
   state on the menu's recorded frames (Latios's 1 HP reads as 0); today's
   catcher, told the list (battle_rows) and the fainted Venusaur, throws a
   ball at once (the X shortcut, where the live run opened the Pokémon list);
   and on a fake battle seeded with those reads it only throws and heals, even
   after Swampert faints and Electrode comes in.

   battle-catch-testing-8: Venusaur, the False Swiper and wall, fainted with
   Latios paralysed at full HP. A catcher started on that screen, with Venusaur
   on the field (battle_rows 2,1,...), replays the console's forced switch
   (Electrode from row 1) press for press. The console then paused ("foe
   above HP target and false swiper fainted"); the catcher now throws a ball
   instead (the user, 2026-12-09: "we should always try to throw balls"), so
   the replay ends where it starts the throw, never chipping with Discharge.

   Re-record: python3 dev/replay_fixtures/cut_wire_slice.py
   <run>/wire.jsonl RANGE... | gzip -9n, with testing-9's 11-22 (the subscribe
   up to the live catcher's first press) to testing9_first_menu.wire.jsonl.gz
   and testing-8's 11-12 1718-2306 (the subscribe, then from the faint to the
   pause, before the runner's failure frame) to
   testing8_swiper_fainted.wire.jsonl.gz. *)

open OUnit2
open Matchers
open Fake_battle
module CS = Pokemon_catch.Catch_state
module CR = Pokemon_catch.Catch_runner

let fail = assert_failure
let luxury = Throw "Luxury Ball"
let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* Both runs' options (run.json). *)
let console_options =
  [
    ("target", "latios");
    ("ball", "luxury");
    ("lead_slot", "1");
    ("status_slot", "1");
    ("status_move", "2");
    ("fallback_status_slot", "2");
    ("fallback_status_move", "3");
    ("status_tries", "2");
    ("false_swipe_slot", "2");
    ("false_swipe_move", "2");
    ("setup_slot", "2");
    ("setup_move", "4");
    ("setup_uses", "2");
    ("chipper_slot", "0");
    ("chipper_move", "1");
    ("chipper_floor_pct", "30");
    ("wall_slot", "2");
    ("wall_heal_move", "1");
    ("max_balls", "60");
    ("max_turns", "80");
    ("ball_pocket_steps", "0");
    ("ball_row", "-1");
    ("fallback_ball", "none");
    ("fallback_turn", "25");
    ("fallback_ball_steps", "-6");
    ("heal_pocket_steps", "0");
    ("heal_row", "0");
    (* The runs predate heal_reserve and healed at every low HP: 6 never
       holds a heal back. *)
    ("heal_reserve", "6");
  ]

let text_keys =
  [ "target"; "ball"; "fallback_ball"; "battle_rows"; "fainted_slots" ]

let options extra =
  let pairs = console_options @ extra in
  let declare (key, _) : Run_options.declared =
    let value =
      if List.mem key text_keys then Run_options.Text
      else Run_options.Int_range (-20, 99)
    in
    { key; value; presence = Required; doc = key }
  in
  match Run_options.check (List.map declare pairs) pairs with
  | Ok o -> o
  | Error e -> fail e

let log_of file =
  match Replay.log_of_file file with Ok l -> l | Error e -> fail e

(* testing-9's list (save slots, top to bottom) and its fainted Venusaur. *)
let testing9_rows = [ 6; 1; 3; 4; 5; 2 ]

let testing9_options =
  [ ("battle_rows", "6,1,3,4,5,2"); ("fainted_slots", "2") ]

let testing9 = "testing9_first_menu.wire.jsonl"

(* The battle state today's steps read from testing-9's first menu. *)
let testing9_state () =
  let cfg =
    match
      Bdsp_battle_catch.Battle_catch_options.of_run_options
        (options testing9_options)
    with
    | Ok c -> c
    | Error e -> fail e
  in
  let steps =
    Bdsp_actions.Battle_catch_steps.make
      {
        picture;
        party_rows = cfg.start.party_rows;
        bag = cfg.bag;
        timing = Bdsp_actions.Battle_catch_steps.default_timing;
      }
  in
  match Replay.run (log_of testing9) steps.next_event with
  | Ok (CR.Action_menu s) -> s
  | Ok _ -> fail "testing-9: expected the action menu"
  | Error e -> fail e
  | exception Replay.Divergence e -> fail ("testing-9 reads diverged: " ^ e)

let check_testing9_reads _ =
  let s = testing9_state () in
  assert_that s.active_slot (equal_to ~printer:string_of_int 6);
  assert_that s.foe_status (equal_to (Some CS.Paralyzed));
  assert_that s.foe_hp_ratio (is_some_and (le (module Float_ord) 0.1));
  assert_that s.active_hp_ratio (is_some_and (float_equal 1.0))

(* The live catcher's next press was Down, toward the Pokémon list; today's
   catcher throws a ball, and before the X ball shortcut it uploads the balls'
   icon templates, which a throw alone does. The replay stops at that request,
   past the log's last, and its divergence text is all it tells of it. *)
let check_testing9_first_press _ =
  let picture_run () =
    Bdsp_battle_catch.Battle_catch.run ~picture
      ~medicine_icons:Fake_bag.icon_pngs ~ball_icons:Fake_carousel.icon_pngs
      ~options:(options testing9_options) ()
  in
  match Replay.run (log_of testing9) picture_run with
  | _ -> fail "testing-9: the catcher made no press on the recorded menu"
  | exception Replay.Divergence e ->
      assert_that e (contains_substring "probe.upload_template")

(* From the recorded state: Swampert throws, heals with the Full Restore at
   four tenths, throws, faints; Electrode (1) comes in, the first healthy
   member left, and throws. Discharge is never in the script, so the fake fails
   the test if the catcher picks it. *)
let restart_turns =
  [
    (luxury, [ Player_hp 4 ]);
    (Medicine (6, "Full Restore"), [ Player_hp 10 ]);
    (luxury, [ Faint ]);
    (Send_in 1, []);
    (luxury, []);
    (luxury, [ Caught ]);
  ]

let check_testing9_restart _ =
  let s = testing9_state () in
  let foe_ratio = Option.get s.foe_hp_ratio in
  let foe_hp = max 1 (int_of_float (foe_ratio *. float_of_int max_foe_hp)) in
  let state =
    open_battle ~rows:testing9_rows ~foe_hp
      ~paralyzed:(s.foe_status = Some CS.Paralyzed)
      ~row:0 restart_turns
  in
  (* Venusaur (2) is fainted. *)
  state.hp.(1) <- 0;
  let caught, result =
    play state
      (Bdsp_battle_catch.Battle_catch.run ~picture
         ~medicine_icons:Fake_bag.icon_pngs ~ball_icons:Fake_carousel.icon_pngs
         ~options:
           (options
              (("full_restores", "1") :: ("max_potions", "2")
             :: testing9_options)))
  in
  assert_that caught (equal_to ~printer:string_of_bool true);
  assert_that state.turns is_empty;
  assert_that result
    (equal_to ~printer:Fun.id
       "bdsp.battle_catch: CAUGHT latios (turns=5 balls=4 switches=1 heals=1)")

(* A catcher started on testing-8's faint, Venusaur still listed first: the
   log ends at the console's pause, where the catcher now loads the ball
   carousel's icons to throw. *)
let check_testing8 _ =
  match
    Replay.run
      (log_of "testing8_swiper_fainted.wire.jsonl")
      (Bdsp_battle_catch.Battle_catch.run ~picture
         ~medicine_icons:Fake_bag.icon_pngs ~ball_icons:Fake_carousel.icon_pngs
         ~options:(options [ ("battle_rows", "2,1,3,4,5,6") ]))
  with
  | caught, line ->
      fail (Printf.sprintf "testing-8 ended: (%b, %S)" caught line)
  | exception Replay.Divergence e ->
      assert_that e
        (equal_to ~printer:Fun.id
           "program sent probe.upload_template (id 10) after the log's last \
            client message")

let () =
  run_test_tt_main
    ("battle_catch replays (testing-8, testing-9)"
    >::: [
           "testing-9 reads" >:: check_testing9_reads;
           "testing-9 first press" >:: check_testing9_first_press;
           "testing-9 restart" >:: check_testing9_restart;
           "testing-8 forced switch" >:: check_testing8;
         ])

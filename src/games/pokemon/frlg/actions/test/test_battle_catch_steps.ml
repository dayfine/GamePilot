(* Scripted Effect.Deep typed unit tests for Frlg_actions.Battle_catch_steps.
   An Effect.Deep handler feeds synthetic Battle_hud + Battle_screen frames on
   Effects.Read and records probe subscriptions, while a scripted fake
   Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle.game_steps records every action and verifies the
   never-call-Run safety invariant across Phase 1 (2-mon) and Phase 2 (1-mon)
   catch policies. *)

open Pokemon_catch
open Frlg_actions
module B = Pokemon_battle.Battle
module Bag = Frlg_readers.Bag_screen

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let assert_eq label actual expected =
  if actual <> expected then fail (label ^ ": mismatch")

let cs (r, g, b) (sr, sg, sb) =
  Wire.Color_stats
    { mean = { Wire.r; g; b }; stddev = { Wire.r = sr; g = sg; b = sb } }

let foe_box_probes =
  let light = cs (245., 245., 235.) (2., 2., 2.) in
  let dark = cs (80., 95., 90.) (2., 2., 2.) in
  let bg = cs (80., 140., 220.) (4., 4., 4.) in
  [
    ("battle.foe.left", light);
    ("battle.foe.right", light);
    ("battle.foe.top", light);
    ("battle.foe.bottom", dark);
    ("battle.foe.background", bg);
  ]

let player_box_probes =
  let light = cs (245., 245., 235.) (2., 2., 2.) in
  let dark = cs (80., 95., 90.) (2., 2., 2.) in
  let bg = cs (80., 140., 220.) (4., 4., 4.) in
  [
    ("battle.player.left", light);
    ("battle.player.right", dark);
    ("battle.player.top", light);
    ("battle.player.bottom", dark);
    ("battle.player.background", bg);
  ]

let hp_probes prefix ~filled ~rgb =
  List.init 12 (fun idx ->
      let id = Printf.sprintf "%s%d" prefix idx in
      let color = if idx < filled then rgb else (72., 88., 88.) in
      (id, cs color (3., 3., 3.)))

(* The foe status probe as it reads the PAR badge mixed with the box's cream
   on mGBA (Frlg_readers' test_status_readers fixtures). *)
let par_rgb = (224.7, 224.5, 132.1)

let status_frame ~foe_filled ~player_filled ~status_rgb : Effects.measurements =
  {
    Wire.seq = 1;
    t_ms = 0.;
    probes =
      foe_box_probes @ player_box_probes
      @ [ ("battle.hud.foe_status", cs status_rgb (5., 5., 5.)) ]
      @ hp_probes "battle.hud.foe_hp." ~filled:foe_filled ~rgb:(80., 240., 128.)
      @ hp_probes "battle.hud.player_hp." ~filled:player_filled
          ~rgb:(80., 240., 128.);
  }

let hud_frame ~foe_filled ~player_filled ~asleep =
  let status_rgb = if asleep then (148., 152., 148.) else (255., 255., 222.) in
  status_frame ~foe_filled ~player_filled ~status_rgb

type recorded_action =
  | Move of int
  | Switch of int
  | Send_in of int
  | Item of (Bag.pocket * int * int option)
  | Answer_use_next of bool
  | Run

let make_fake_battle ?(item_ok = true) events =
  let remaining = ref events in
  let actions = ref [] in
  let log_action a = actions := a :: !actions in
  let level_up : Pokemon_battle.Level_up.game_steps =
    {
      next = (fun () -> Pokemon_battle.Level_up.Back);
      open_list = (fun () -> false);
      read_list = (fun () -> { offered = None; known = [] });
      forget = (fun _ -> false);
      leave_list = (fun () -> false);
      decline = (fun () -> false);
      evolution = (fun ~cancel:_ -> Pokemon_battle.Level_up.Ended);
      log = ignore;
    }
  in
  let steps : Frlg_readers.Bag_screen.pocket B.game_steps =
    {
      next_event =
        (fun ~timeout_ms:_ ->
          match !remaining with
          | [] -> B.Timed_out
          | ev :: rest ->
              remaining := rest;
              ev);
      use_move =
        (fun ~slot ~target:_ ~expect:_ ->
          log_action (Move slot);
          B.Chosen);
      switch_to =
        (fun ~slot ->
          log_action (Switch slot);
          true);
      send_in =
        (fun ~slot ->
          log_action (Send_in slot);
          true);
      run = (fun () -> log_action Run);
      use_item =
        (fun (item : Frlg_readers.Bag_screen.pocket B.item) ->
          log_action (Item (item.pocket, item.row, item.on_slot));
          item_ok);
      level_up;
      answer_use_next = (fun yes -> log_action (Answer_use_next yes));
      active_hp_low = (fun () -> false);
      choose_slots = (fun () -> None);
    }
  in
  (steps, fun () -> List.rev !actions)

let run_with_hud frames f =
  let remaining = ref frames in
  let subscribed = ref [] in
  let unsubscribed = ref [] in
  let effc : type a. a Effect.t -> ((a, _) Effect.Deep.continuation -> _) option
      = function
    | Effects.Subscribe specs ->
        Some
          (fun k ->
            let ids = List.map (fun (s : Wire.probe_spec) -> s.id) specs in
            subscribed := !subscribed @ ids;
            Effect.Deep.continue k ids)
    | Effects.Unsubscribe ids ->
        Some
          (fun k ->
            unsubscribed := !unsubscribed @ ids;
            Effect.Deep.continue k ids)
    | Effects.Read ->
        Some
          (fun k ->
            let cur =
              match !remaining with
              | [] -> None
              | hd :: tl ->
                  remaining := tl;
                  Some hd
            in
            Effect.Deep.continue k cur)
    | _ -> None
  in
  let res = Effect.Deep.try_with f () { effc } in
  assert_eq "all subscribed probes unsubscribed" !unsubscribed !subscribed;
  (res, !subscribed)

let test_cfg : Battle_catch_steps.config =
  {
    initial_active_slot = 1;
    ball = On_row { row = 2; master_ok = false };
    medicines = [];
    event_timeout_ms = 5000;
    safari_species = None;
  }

(* The throw as the fake battle's item use, its row the choice's (0 by name). *)
let fake_throw (battle : _ B.game_steps) choice name =
  let row =
    match choice with
    | Battle_ball.Named | Named_or _ -> 0
    | On_row { row; _ } -> row
  in
  let used = battle.use_item { pocket = Bag.Poke_balls; row; on_slot = None } in
  Ok (if used then Battle_ball.Thrown name else No_ball "none")

let make_steps ~battle =
  Battle_catch_steps.make ~battle ~throw_ball:(fake_throw battle)

(* The screens after a ball, read as a catch (Battle_catch_end has its own
   test): what the battle's end then gives. *)
let caught_end ~balls_thrown:_ : Catch_runner.event = Caught

let test_phase1_two_mon_catch () =
  let events =
    [
      B.Action_menu; B.Action_menu; B.Action_menu; B.Action_menu; B.Battle_over;
    ]
  in
  let frames =
    [
      (* Turn 1: Slot 1 (Parasect) vs awake full HP -> Spore (move 0). *)
      hud_frame ~foe_filled:12 ~player_filled:12 ~asleep:false;
      (* Turn 2: asleep full HP -> switch to Slot 2 (0-based 1). *)
      hud_frame ~foe_filled:12 ~player_filled:12 ~asleep:true;
      (* Turn 3: Slot 2 (Farfetch'd) uses False Swipe (move 0). *)
      hud_frame ~foe_filled:12 ~player_filled:12 ~asleep:true;
      (* Turn 4: foe asleep at 1/12 HP -> Slot 2 throws the Luxury Ball
         (Poke_balls row 2): no retreat to Parasect, a turn the foe may wake
         on. *)
      hud_frame ~foe_filled:1 ~player_filled:12 ~asleep:true;
    ]
  in
  let battle, get_actions = make_fake_battle events in
  let policy =
    Catch_policies.phase1_policy ~ball_name:"luxury-ball"
      Catch_policies.default_phase1_slots
  in
  let outcome, sub_ids =
    run_with_hud frames (fun () ->
        Battle_catch_steps.with_probes (fun () ->
            let steps = make_steps ~battle ~catch_end:caught_end test_cfg in
            Catch_runner.run steps policy))
  in
  assert_eq "phase1 caught" outcome
    (Catch_runner.Caught
       { turns = 4; balls_thrown = 1; switches = 1; heals = 0 });
  assert_eq "phase1 actions" (get_actions ())
    [ Move 0; Switch 1; Move 0; Item (Bag.Poke_balls, 2, None) ];
  assert_eq "never calls Run" (List.mem Run (get_actions ())) false;
  assert_eq "probes subscribed once" (sub_ids <> []) true

let test_phase2_one_mon_catch () =
  let events = [ B.Action_menu; B.Action_menu; B.Action_menu; B.Battle_over ] in
  let frames =
    [
      (* Turn 1: Slot 1 (Parasect) uses Spore (move 0). *)
      hud_frame ~foe_filled:12 ~player_filled:12 ~asleep:false;
      (* Turn 2: Slot 1 uses False Swipe (move 1), zero switches. *)
      hud_frame ~foe_filled:12 ~player_filled:12 ~asleep:true;
      (* Turn 3: Slot 1 throws Ultra Ball directly. *)
      hud_frame ~foe_filled:1 ~player_filled:12 ~asleep:true;
    ]
  in
  let battle, get_actions = make_fake_battle events in
  let policy =
    Catch_policies.phase2_policy Catch_policies.default_phase2_slots
  in
  let outcome, _ =
    run_with_hud frames (fun () ->
        let steps = make_steps ~battle ~catch_end:caught_end test_cfg in
        Catch_runner.run steps policy)
  in
  assert_eq "phase2 caught" outcome
    (Catch_runner.Caught
       { turns = 3; balls_thrown = 1; switches = 0; heals = 0 });
  assert_eq "phase2 actions" (get_actions ())
    [ Move 0; Move 1; Item (Bag.Poke_balls, 2, None) ];
  (* Already-registered species shows in-battle nickname Yes/No (Move_learn)
     immediately after a ball throw instead of fading to Pokédex. *)
  let battle_nick, _ = make_fake_battle [ B.Action_menu; B.Move_learn ] in
  let outcome_nick, _ =
    run_with_hud
      [ hud_frame ~foe_filled:1 ~player_filled:12 ~asleep:true ]
      (fun () ->
        Catch_runner.run
          (make_steps ~battle:battle_nick ~catch_end:caught_end test_cfg)
          policy)
  in
  assert_eq "nickname prompt after ball throw is Caught" outcome_nick
    (Catch_runner.Caught
       { turns = 1; balls_thrown = 1; switches = 0; heals = 0 })

(* Console B's Parasect knows Stun Spore, not Spore: once the foe reads
   paralysed, Phase 2 never casts again and False Swipe goes ahead. *)
let test_phase2_paralysis_catch () =
  let events =
    [
      B.Action_menu; B.Action_menu; B.Action_menu; B.Action_menu; B.Battle_over;
    ]
  in
  let healthy = (255., 255., 222.) in
  let frames =
    [
      (* Turn 1: awake and healthy -> Stun Spore (move 0). *)
      status_frame ~foe_filled:12 ~player_filled:12 ~status_rgb:healthy;
      (* Turns 2 and 3: paralysed -> False Swipe (move 1) both times. *)
      status_frame ~foe_filled:12 ~player_filled:12 ~status_rgb:par_rgb;
      status_frame ~foe_filled:6 ~player_filled:12 ~status_rgb:par_rgb;
      (* Turn 4: paralysed at 1/12 HP -> Ultra Ball. *)
      status_frame ~foe_filled:1 ~player_filled:12 ~status_rgb:par_rgb;
    ]
  in
  let battle, get_actions = make_fake_battle events in
  let policy =
    Catch_policies.phase2_policy Catch_policies.default_phase2_slots
  in
  let outcome, _ =
    run_with_hud frames (fun () ->
        let steps = make_steps ~battle ~catch_end:caught_end test_cfg in
        Catch_runner.run steps policy)
  in
  assert_eq "paralysis caught" outcome
    (Catch_runner.Caught
       { turns = 4; balls_thrown = 1; switches = 0; heals = 0 });
  assert_eq "Stun Spore once, False Swipe twice, then a ball" (get_actions ())
    [ Move 0; Move 1; Move 1; Item (Bag.Poke_balls, 2, None) ]

let test_use_next_and_forced_switch () =
  let events = [ B.Use_next; B.Switch_in; B.Action_menu; B.Battle_over ] in
  let frames = [ hud_frame ~foe_filled:1 ~player_filled:12 ~asleep:true ] in
  let battle, get_actions = make_fake_battle events in
  let policy =
    Catch_policies.phase1_policy
      { Catch_policies.default_phase1_slots with wall_slot = None }
  in
  let outcome, _ =
    run_with_hud frames (fun () ->
        let steps = make_steps ~battle ~catch_end:caught_end test_cfg in
        Catch_runner.run steps policy)
  in
  assert_eq "forced switch caught" outcome
    (Catch_runner.Caught
       { turns = 1; balls_thrown = 1; switches = 1; heals = 0 });
  assert_eq "answers YES to Use_next and sends in slot 2 (0-based 1)"
    (get_actions ())
    [ Answer_use_next true; Send_in 1; Item (Bag.Poke_balls, 2, None) ]

let test_no_balls_and_foe_ended_and_pause () =
  (* No_balls when bag use_item returns false. *)
  let battle_nb, _ = make_fake_battle ~item_ok:false [ B.Action_menu ] in
  let policy =
    Catch_policies.phase2_policy Catch_policies.default_phase2_slots
  in
  let outcome_nb, _ =
    run_with_hud
      [ hud_frame ~foe_filled:1 ~player_filled:12 ~asleep:true ]
      (fun () ->
        Catch_runner.run
          (make_steps ~battle:battle_nb ~catch_end:caught_end test_cfg)
          policy)
  in
  assert_eq "no balls outcome" outcome_nb
    (Catch_runner.No_balls
       { turns = 1; balls_thrown = 1; switches = 0; heals = 0 });
  (* Foe_ended when Battle_over occurs without throwing a ball. *)
  let battle_fe, _ = make_fake_battle [ B.Battle_over ] in
  let outcome_fe, _ =
    run_with_hud [] (fun () ->
        Catch_runner.run
          (make_steps ~battle:battle_fe ~catch_end:caught_end test_cfg)
          policy)
  in
  assert_eq "foe ended outcome" outcome_fe
    (Catch_runner.Foe_ended Catch_runner.empty_summary);
  (* Timed_out pauses safely. *)
  let battle_to, _ = make_fake_battle [ B.Timed_out ] in
  let outcome_to, _ =
    run_with_hud [] (fun () ->
        Catch_runner.run
          (make_steps ~battle:battle_to ~catch_end:caught_end test_cfg)
          policy)
  in
  assert_eq "timeout pauses safely" outcome_to
    (Catch_runner.Paused
       {
         reason = "timed out waiting for FRLG battle event";
         summary = Catch_runner.empty_summary;
       })

(* RUN presses the battle's run, and the battle's end after it is a getaway.
   An action menu after RUN (the run refused) clears it: a later end is the
   foe's. *)
let test_run_then_got_away () =
  let policy =
    Catch_policies.phase2_policy Catch_policies.default_phase2_slots
  in
  let run ~decide events =
    let battle, actions = make_fake_battle events in
    let outcome, _ =
      run_with_hud [] (fun () ->
          Catch_runner.run ~decide
            (make_steps ~battle ~catch_end:caught_end test_cfg)
            policy)
    in
    (outcome, actions ())
  in
  let outcome, actions =
    run ~decide:(fun _ -> Catch_state.Run_away) [ B.Action_menu; B.Battle_over ]
  in
  assert_eq "ran: run pressed" actions [ Run ];
  assert_eq "ran: got away" outcome
    (Catch_runner.Got_away
       {
         summary = { turns = 1; balls_thrown = 0; switches = 0; heals = 0 };
         foe_hp_ratio = None;
         foe_status = None;
       });
  let run_once (s : Catch_state.t) =
    if s.turn = 0 then Catch_state.Run_away else Catch_state.Use_move 1
  in
  let outcome, actions =
    run ~decide:run_once [ B.Action_menu; B.Action_menu; B.Battle_over ]
  in
  assert_eq "refused: run, then a move" actions [ Run; Move 0 ];
  assert_eq "refused: the later end is the foe's" outcome
    (Catch_runner.Foe_ended
       { turns = 2; balls_thrown = 0; switches = 0; heals = 0 })

(* The battle's end after a ball goes to the catch's end, whose verdict
   stands: a foe that fainted is no catch. *)
let test_battle_over_after_throw_asks_the_end () =
  let battle, _ = make_fake_battle [ B.Action_menu; B.Battle_over ] in
  let policy =
    Catch_policies.phase2_policy Catch_policies.default_phase2_slots
  in
  let outcome, _ =
    run_with_hud
      [ hud_frame ~foe_filled:1 ~player_filled:12 ~asleep:true ]
      (fun () ->
        Catch_runner.run
          (make_steps ~battle
             ~catch_end:(fun ~balls_thrown:_ : Catch_runner.event ->
               Foe_fainted)
             test_cfg)
          policy)
  in
  assert_eq "battle over after a ball, no question: foe fainted" outcome
    (Catch_runner.Foe_fainted
       { turns = 1; balls_thrown = 1; switches = 0; heals = 0 })

(* Console B, 2026-11-30: Parasect out at a sliver of HP, a shiny Articuno
   asleep at 1/12: a ball, not a heal from the Items pocket's first row
   (a Rare Candy there) nor a switch. *)
let test_phase1_hurt_sleeper_throws () =
  let battle, get_actions = make_fake_battle [ B.Action_menu; B.Battle_over ] in
  let policy =
    Catch_policies.phase1_policy ~ball_name:"luxury-ball"
      Catch_policies.default_phase1_slots
  in
  let outcome, _ =
    run_with_hud
      [ hud_frame ~foe_filled:1 ~player_filled:1 ~asleep:true ]
      (fun () ->
        Catch_runner.run
          (make_steps ~battle ~catch_end:caught_end test_cfg)
          policy)
  in
  assert_eq "hurt sleeper: caught" outcome
    (Catch_runner.Caught
       { turns = 1; balls_thrown = 1; switches = 0; heals = 0 });
  assert_eq "hurt sleeper: a ball only" (get_actions ())
    [ Item (Bag.Poke_balls, 2, None) ]

(* A fake Bag: each call takes the next outcome and records the name. *)
let fake_medicine outcomes =
  let remaining = ref outcomes and asked = ref [] in
  let use name =
    asked := name :: !asked;
    match !remaining with
    | [] -> Error (Pokemon_engine.Failure.cause "no_bag" "no outcome left")
    | o :: rest ->
        remaining := rest;
        o
  in
  (use, fun () -> List.rev !asked)

let medicine_cfg =
  { test_cfg with medicines = [ "full-restore"; "max-potion" ] }

let medicine_policy =
  {
    (Catch_policies.phase2_policy Catch_policies.default_phase2_slots) with
    medicines = medicine_cfg.medicines;
  }

(* Console B, 2026-12-10: a wall at half HP or below takes the Bag's Full
   Restore, then Max Potion once none is left; with neither left the catch
   goes on with its moves. *)
let test_medicines_in_order () =
  let low = hud_frame ~foe_filled:12 ~player_filled:5 ~asleep:true in
  let events = [ B.Action_menu; B.Action_menu; B.Action_menu ] in
  let battle, get_actions = make_fake_battle events in
  let use_medicine, asked =
    fake_medicine
      [
        Ok (Battle_medicine.Used { held = Some 1 }); Ok Battle_medicine.Not_held;
      ]
  in
  let steps =
    make_steps ~battle ~use_medicine ~catch_end:caught_end medicine_cfg
  in
  let outcome, _ =
    run_with_hud [ low; low; low ] (fun () ->
        Catch_runner.run steps medicine_policy)
  in
  assert_eq "medicines: Full Restore, then Max Potion" (asked ())
    [ "full-restore"; "max-potion" ];
  assert_eq "medicines: none left, False Swipe" (get_actions ()) [ Move 1 ];
  match outcome with
  | Catch_runner.Paused _ -> ()
  | _ -> fail "medicines: the catch pauses once the events run out"

(* A count that did not read keeps the medicine in use. *)
let test_unread_count_keeps_medicine () =
  let low = hud_frame ~foe_filled:12 ~player_filled:5 ~asleep:true in
  let battle, _ = make_fake_battle [ B.Action_menu; B.Action_menu ] in
  let used = Ok (Battle_medicine.Used { held = None }) in
  let use_medicine, asked = fake_medicine [ used; used ] in
  let steps =
    make_steps ~battle ~use_medicine ~catch_end:caught_end medicine_cfg
  in
  ignore
    (run_with_hud [ low; low ] (fun () ->
         Catch_runner.run steps medicine_policy));
  assert_eq "unread count: Full Restore again" (asked ())
    [ "full-restore"; "full-restore" ]

(* A Bag that fails fails the catch, its cause in the reason. *)
let test_medicine_failure_fails () =
  let battle, _ = make_fake_battle [] in
  let use_medicine, _ =
    fake_medicine
      [ Error (Pokemon_engine.Failure.cause "no_party" "USE opened nothing") ]
  in
  let steps =
    make_steps ~battle ~use_medicine ~catch_end:caught_end medicine_cfg
  in
  let result, _ =
    run_with_hud [] (fun () ->
        steps.execute (Catch_state.Use_medicine "full-restore"))
  in
  assert_eq "medicine failure" (Result.is_error result) true

(* A revive goes on the fainted member's row of the battle's party list: slot
   1 sits at position 5 once slot 5 came in. A Bag that holds none of it says
   so, no turn used. *)
let test_revive_on_party_row () =
  let battle, _ = make_fake_battle [] in
  let rows = ref [] in
  let outcomes =
    ref
      [
        Ok (Battle_medicine.Used { held = Some 2 }); Ok Battle_medicine.Not_held;
      ]
  in
  let use_revive ~row item =
    rows := (row, item) :: !rows;
    match !outcomes with
    | o :: rest ->
        outcomes := rest;
        o
    | [] -> Error (Pokemon_engine.Failure.cause "no_bag" "no outcome left")
  in
  let steps =
    make_steps ~battle ~use_revive ~catch_end:caught_end
      { test_cfg with medicines = [ "revive" ] }
  in
  let revive = Catch_state.Revive { item = "revive"; slot = 1 } in
  let results, _ =
    run_with_hud [] (fun () ->
        let switched = steps.execute (Catch_state.Switch_to 5) in
        let used = steps.execute revive in
        let none = steps.execute revive in
        [ switched; used; none ])
  in
  assert_eq "revive: done, then none held" results
    [ Ok Catch_runner.Done; Ok Catch_runner.Done; Ok Catch_runner.Not_held ];
  assert_eq "revive: on position 5" (List.rev !rows)
    [ (5, "revive"); (5, "revive") ]

(* No heal by row: Heal_active fails with nothing pressed. *)
let test_heal_active_presses_nothing () =
  let battle, get_actions = make_fake_battle [] in
  let use_medicine, asked = fake_medicine [] in
  let steps = make_steps ~battle ~use_medicine ~catch_end:caught_end test_cfg in
  let result, _ =
    run_with_hud [] (fun () -> steps.execute Catch_state.Heal_active)
  in
  assert_eq "heal active fails" (Result.is_error result) true;
  assert_eq "nothing pressed" (get_actions ()) [];
  assert_eq "no medicine asked" (asked ()) []

(* Console B, 2026-11-30: Scyther fainted to Ice Beam after a ball broke;
   "Use next POKéMON?" is answered YES and the next member sent in, never the
   catch's end (whose B would answer No and flee). *)
let test_use_next_after_a_ball () =
  let events =
    [ B.Action_menu; B.Use_next; B.Switch_in; B.Action_menu; B.Battle_over ]
  in
  let frame = hud_frame ~foe_filled:1 ~player_filled:12 ~asleep:true in
  let battle, get_actions = make_fake_battle events in
  let policy =
    Catch_policies.phase1_policy ~ball_name:"luxury-ball"
      Catch_policies.default_phase1_slots
  in
  let ends = ref 0 in
  let outcome, _ =
    run_with_hud [ frame; frame ] (fun () ->
        let catch_end ~balls_thrown:_ : Catch_runner.event =
          incr ends;
          Caught
        in
        Catch_runner.run (make_steps ~battle ~catch_end test_cfg) policy)
  in
  assert_eq "use next after a ball: caught" outcome
    (Catch_runner.Caught
       { turns = 2; balls_thrown = 2; switches = 1; heals = 0 });
  assert_eq "use next after a ball: YES, then the next member" (get_actions ())
    [
      Item (Bag.Poke_balls, 2, None);
      Answer_use_next true;
      Send_in 1;
      Item (Bag.Poke_balls, 2, None);
    ];
  assert_eq "the catch's end only after the battle" !ends 1

(* LeafGreen, 2026-12-25: a plan named the Luxury Ball, a Great Ball lay on the
   pocket's top row, and the shiny Staryu went into the Great Ball. *)
let test_named_ball_not_the_top_row () =
  let battle, get_actions = make_fake_battle [ B.Action_menu; B.Battle_over ] in
  let pocket =
    Fake_ball_pocket.make [ "GREAT BALL"; "LUXURY BALL"; "MASTER BALL" ]
  in
  let throw_ball choice name =
    Ok
      (Battle_ball.throw_with
         (Fake_ball_pocket.game_steps pocket)
         ~log:ignore choice name)
  in
  let policy =
    Catch_policies.phase1_policy ~ball_name:"luxury-ball"
      Catch_policies.default_phase1_slots
  in
  let outcome, _ =
    run_with_hud
      [ hud_frame ~foe_filled:1 ~player_filled:12 ~asleep:true ]
      (fun () ->
        Catch_runner.run
          (Battle_catch_steps.make ~battle ~throw_ball ~catch_end:caught_end
             Battle_catch_steps.default_config)
          policy)
  in
  assert_eq "named ball: caught" outcome
    (Catch_runner.Caught
       { turns = 1; balls_thrown = 1; switches = 0; heals = 0 });
  assert_eq "named ball: the Luxury Ball, not the top row"
    (Fake_ball_pocket.thrown pocket)
    [ "LUXURY BALL" ];
  assert_eq "named ball: no item used by row" (get_actions ()) []

(* A ball that is there and does not read is not an empty bag. *)
let test_unread_ball_is_not_no_balls () =
  let battle, _ = make_fake_battle [ B.Action_menu; B.Battle_over ] in
  let throw_ball _ _ = Ok (Battle_ball.Not_thrown "the name does not read") in
  let outcome, _ =
    run_with_hud
      [ hud_frame ~foe_filled:1 ~player_filled:12 ~asleep:true ]
      (fun () ->
        Catch_runner.run
          (Battle_catch_steps.make ~battle ~throw_ball ~catch_end:caught_end
             Battle_catch_steps.default_config)
          (Catch_policies.phase1_policy Catch_policies.default_phase1_slots))
  in
  assert_eq "an unread ball: the catch failed, for that reason" outcome
    (Catch_runner.Failed
       {
         reason = "no ball thrown: the name does not read";
         summary = { turns = 0; balls_thrown = 0; switches = 0; heals = 0 };
       })

let test_turns_grow_with_balls () =
  let turns ~max_balls =
    (Catch_policies.phase1_policy ~max_balls Catch_policies.default_phase1_slots)
      .max_turns
  in
  assert_eq "a short catch keeps the default cap" (turns ~max_balls:5) 80;
  assert_eq "a 300-ball catch gets three turns a ball" (turns ~max_balls:300)
    900

let test_with_probes_scopes_subscriptions () =
  let battle, _ = make_fake_battle [ B.Battle_over ] in
  let _, bare_subs =
    run_with_hud [] (fun () ->
        let steps = make_steps ~battle ~catch_end:caught_end test_cfg in
        steps.next_event ())
  in
  assert_eq "next_event alone subscribes no probes" bare_subs [];
  let flight_probe : Wire.probe_spec =
    Wire.color_stats_probe ~id:"test.foe_flight"
      ~box:{ Wire.x = 0.0; y = 0.0; w = 0.1; h = 0.1 }
      ~delivery:Latest
  in
  let foe_flight = Foe_flight.of_probes ~shown_name:"RAIKOU" [ flight_probe ] in
  let (), flight_subs =
    run_with_hud [] (fun () ->
        Battle_catch_steps.with_probes ~foe_flight (fun () -> ()))
  in
  assert_eq "with_probes includes foe_flight probe"
    (List.mem "test.foe_flight" flight_subs)
    true;
  let caught_stop, unwind_subs =
    run_with_hud [] (fun () ->
        try
          Battle_catch_steps.with_probes (fun () ->
              raise (Effects.Stop_requested "test"))
        with Effects.Stop_requested "test" -> true)
  in
  assert_eq "exception propagates after unsubscribe" caught_stop true;
  assert_eq "probes subscribed before unwind" (unwind_subs <> []) true

let () =
  test_with_probes_scopes_subscriptions ();
  test_named_ball_not_the_top_row ();
  test_unread_ball_is_not_no_balls ();
  test_turns_grow_with_balls ();
  test_battle_over_after_throw_asks_the_end ();
  test_use_next_after_a_ball ();
  test_phase1_hurt_sleeper_throws ();
  test_heal_active_presses_nothing ();
  test_run_then_got_away ();
  test_revive_on_party_row ();
  test_medicines_in_order ();
  test_unread_count_keeps_medicine ();
  test_medicine_failure_fails ();
  test_phase1_two_mon_catch ();
  test_phase2_one_mon_catch ();
  test_phase2_paralysis_catch ();
  test_use_next_and_forced_switch ();
  test_no_balls_and_foe_ended_and_pause ();
  print_endline "OK"

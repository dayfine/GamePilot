(* Scripted unit tests for Bdsp_actions.Battle_catch_steps.
   Fakes stand in for the daemon effect handler: an Effect.Deep handler feeds
   synthetic Wire.frame measurements (battle menu, dialog, forced switch, black
   screen) and records every submitted Wire.button press so we can verify both
   catch-loop execution and the never-press-Run safety invariant. *)

open Pokemon_catch
open Bdsp_actions

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let assert_eq label actual expected =
  if actual <> expected then fail (label ^ ": mismatch")

let cs (r, g, b) (sr, sg, sb) =
  Wire.Color_stats
    { mean = { Wire.r; g; b }; stddev = { Wire.r = sr; g = sg; b = sb } }

let hp_probes prefix ~filled ~rgb =
  List.init 10 (fun idx ->
      let id = Printf.sprintf "%s%d" prefix idx in
      let color = if idx < filled then rgb else (35., 35., 38.) in
      (id, cs color (4., 4., 4.)))

let menu_frame ~t_ms ~foe_filled ~player_filled ~asleep : Effects.measurements =
  let sleep_probe =
    if asleep then ("bdsp_foe_slp", cs (121., 174., 225.) (12., 12., 12.))
    else ("bdsp_foe_slp", cs (245., 245., 245.) (3., 3., 3.))
  in
  {
    Wire.seq = 1;
    t_ms;
    probes =
      [
        ("bdsp_battle_menu_fight", cs (217., 92., 91.) (20., 20., 20.));
        ("bdsp_battle_menu_run", cs (76., 144., 180.) (20., 20., 20.));
        sleep_probe;
      ]
      @ hp_probes "bdsp_foe_hp_" ~filled:foe_filled ~rgb:(50., 210., 70.)
      @ hp_probes "bdsp_ply_hp_" ~filled:player_filled ~rgb:(50., 210., 70.);
  }

let dialog_frame ~t_ms : Effects.measurements =
  {
    Wire.seq = 2;
    t_ms;
    probes =
      [
        ("bdsp_dlg_lw", cs (250., 250., 250.) (1., 1., 1.));
        ("bdsp_dlg_rw", cs (250., 250., 250.) (1., 1., 1.));
        ("bdsp_dlg_l", cs (180., 180., 180.) (20., 20., 20.));
        ("bdsp_dlg_r", cs (180., 180., 180.) (20., 20., 20.));
      ];
  }

let black_frame ~t_ms : Effects.measurements =
  {
    Wire.seq = 3;
    t_ms;
    probes = [ ("start_game.black", cs (5., 5., 5.) (1., 1., 1.)) ];
  }

let clear_frame ~t_ms : Effects.measurements =
  {
    Wire.seq = 4;
    t_ms;
    probes = [ ("start_game.black", cs (200., 200., 200.) (10., 10., 10.)) ];
  }

let forced_switch_frame ~t_ms : Effects.measurements =
  {
    Wire.seq = 5;
    t_ms;
    probes =
      [
        ("bdsp_fswitch_top", cs (253., 253., 253.) (1., 1., 1.));
        ("bdsp_fswitch_bot", cs (253., 253., 253.) (1., 1., 1.));
        ("bdsp_fswitch_l", cs (186., 155., 150.) (64., 83., 87.));
        ("bdsp_fswitch_tb", cs (156., 139., 136.) (66., 73., 76.));
      ];
  }

(* The X-button ball carousel, on the Luxury Ball or on another ball. *)
let carousel_frame ~t_ms ~luxury : Effects.measurements =
  let strip id = (id, Wire.Color_count { fraction = 1.0; mean = None }) in
  let score = if luxury then 0.0005 else 0.04 in
  {
    Wire.seq = 9;
    t_ms;
    probes =
      [
        strip "bdsp_ball_name_box";
        strip "bdsp_ball_count_box";
        ("bdsp_ball_icon_luxury", Wire.Template_match { score; x = 0.; y = 0. });
      ];
  }

(* The party's EXP panel as console A showed it after the 2026-11-29 Latios
   catch (readers/test/images/catch/). *)
let exp_panel_frame ~t_ms : Effects.measurements =
  {
    Wire.seq = 8;
    t_ms;
    probes =
      [
        ("bdsp_exp_card", cs (85., 165., 242.) (19., 19., 19.));
        ("bdsp_exp_strip", cs (97., 205., 227.) (9., 9., 9.));
        ("bdsp_exp_floor", cs (184., 222., 227.) (7., 7., 6.));
      ];
  }

(* The caught Pokémon's blue screen (the fork's colour) under the nickname
   prompt's white dialog box. *)
let nickname_frame ~t_ms : Effects.measurements =
  let blue = cs (58.5, 86.9, 109.6) (3., 3., 3.) in
  let dialog = dialog_frame ~t_ms in
  {
    dialog with
    seq = 9;
    probes =
      ("bdsp_receive_left", blue)
      :: ("bdsp_receive_right", blue)
      :: dialog.probes;
  }

let every_100_ms make ~from ~until =
  List.init
    (int_of_float ((until -. from) /. 100.) + 1)
    (fun i -> make ~t_ms:(from +. (100. *. float_of_int i)))

(* After the EXP panel: [screens] from [t_ms] for 500 ms, then black for 400
   and the picture back. *)
let battle_end_frames ~t_ms screens =
  [ exp_panel_frame ~t_ms ]
  @ List.concat_map
      (fun make -> every_100_ms make ~from:(t_ms +. 100.) ~until:(t_ms +. 600.))
      screens
  @ every_100_ms black_frame ~from:(t_ms +. 700.) ~until:(t_ms +. 1100.)
  @ every_100_ms clear_frame ~from:(t_ms +. 1200.) ~until:(t_ms +. 1600.)

let caught_frames ~t_ms = battle_end_frames ~t_ms [ nickname_frame ]

(* With [timed], a frame past a wait's deadline stays queued for the next
   wait, and the wait times out first; without, a wait takes frames until one
   holds, whatever their times. *)
let run_scripted ?(on_press = fun _ _ -> ()) ?(timed = false) frames f =
  let queue = Queue.of_seq (List.to_seq frames) in
  let now = ref 0. in
  let presses = ref [] in
  let record_cmds cmds =
    List.iter
      (function
        | Wire.Press { buttons; _ } ->
            List.iter (on_press !now) buttons;
            presses := List.rev_append buttons !presses
        | Wire.Wait _ -> ())
      cmds
  in
  let effc : type a. a Effect.t -> ((a, _) Effect.Deep.continuation -> _) option
      = function
    | Effects.Subscribe specs ->
        Some
          (fun k ->
            let ids = List.map (fun (s : Wire.probe_spec) -> s.id) specs in
            Effect.Deep.continue k ids)
    | Effects.Unsubscribe ids -> Some (fun k -> Effect.Deep.continue k ids)
    | Effects.Upload_template _ -> Some (fun k -> Effect.Deep.continue k "icon")
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k !now)
    | Effects.Submit cmds ->
        Some
          (fun k ->
            record_cmds cmds;
            now := !now +. 100.;
            Effect.Deep.continue k { Wire.batch_id = "b"; seq = 1; t_ms = !now })
    | Effects.Await (pred, timeout_ms) ->
        Some
          (fun k ->
            let deadline = !now +. float_of_int timeout_ms in
            let rec next () =
              match Queue.peek_opt queue with
              | None ->
                  now := deadline;
                  Effects.Timeout
              | Some (m : Effects.measurements) when timed && m.t_ms > deadline
                ->
                  now := deadline;
                  Effects.Timeout
              | Some m ->
                  ignore (Queue.take queue : Effects.measurements);
                  now := m.t_ms;
                  if pred m then Effects.Holds m else next ()
            in
            Effect.Deep.continue k (next ()))
    | _ -> None
  in
  let res = Effect.Deep.try_with f () { effc } in
  (res, List.rev !presses)

let test_cfg : Battle_catch_steps.config =
  {
    picture = { x = 0.; y = 0.; w = 1.; h = 1. };
    party_rows = Battle_party_cursor.lead_rows ~party_size:6 ~lead:2;
    bag =
      {
        ball_pocket_steps = 1;
        ball_row = 2;
        heal_pocket_steps = 0;
        heal_row = 0;
        medicines = Medicine_pocket_rows.empty;
        medicine_icons = [];
        ball_icons = [ ("Luxury Ball", "png") ];
      };
    timing =
      {
        Battle_catch_steps.default_timing with
        event_timeout_ms = 2000;
        status_cycle_ms = 0;
        hud_settle_ms = 0.;
      };
  }

let kyogre_slots : Battle_catch_presets.party_slots =
  {
    status_setter = 2;
    status_move = 1;
    false_swiper = 5;
    false_swipe_move = 2;
    wall = 3;
    wall_heal_move = Some 4;
    send_in_order = [ 3; 2; 5 ];
  }

let battle_cursor_frame ~t_ms ~row =
  let menu = menu_frame ~t_ms ~foe_filled:10 ~player_filled:10 ~asleep:false in
  let probes =
    List.init 4 (fun i ->
        List.map
          (fun side ->
            let id = Printf.sprintf "bdsp_battle_cursor_%d_%s" i side in
            let share = if i = row then 0.16 else 0. in
            (id, Wire.Line_shares { rows = [ share ]; columns = [ share ] }))
          [ "l"; "r" ])
    |> List.concat
  in
  { menu with probes = probes @ menu.probes }

(* The move list as Bdsp_readers.Battle_move_list reads it: the Y badge's
   blue, light PP cells, and [out] the 1-based slots whose PP number is red. *)
let move_list_frame ?(out = []) ~t_ms () : Effects.measurements =
  let cells =
    List.init 4 (fun i ->
        ( Printf.sprintf "bdsp_move_cell_%d" i,
          cs (248., 248., 248.) (1., 1., 1.) ))
  in
  let numbers =
    List.init 4 (fun i ->
        let share = if List.mem (i + 1) out then 0.05 else 0. in
        ( Printf.sprintf "bdsp_move_pp_%d" i,
          Wire.Line_shares { rows = [ share ]; columns = [ share ] } ))
  in
  {
    Wire.seq = 7;
    t_ms;
    probes =
      (("bdsp_move_info_badge", cs (83., 154., 225.) (8., 8., 8.)) :: cells)
      @ numbers;
  }

(* The list held past its fade-in, then gone as the move starts. *)
let move_list_then_gone ~t_ms =
  [
    move_list_frame ~t_ms ();
    move_list_frame ~t_ms:(t_ms +. 200.) ();
    clear_frame ~t_ms:(t_ms +. 300.);
  ]

let test_move_opens_fight_when_pokemon_is_highlighted () =
  let fight_frame = battle_cursor_frame ~t_ms:450. ~row:0 in
  let confirms = ref [] in
  let on_press time button =
    if button = Wire.A then confirms := time :: !confirms
  in
  let frames =
    [
      battle_cursor_frame ~t_ms:100. ~row:1;
      battle_cursor_frame ~t_ms:200. ~row:1;
      fight_frame;
    ]
    @ move_list_then_gone ~t_ms:1000.
  in
  let result, presses =
    run_scripted ~on_press frames (fun () ->
        let steps = Battle_catch_steps.make test_cfg in
        match steps.next_event () with
        | Ok (Catch_runner.Action_menu _) ->
            steps.execute (Catch_state.Use_move 3)
        | _ -> Error "expected the opening battle menu")
  in
  assert_eq "sleep move input completes" result (Ok Catch_runner.Done);
  assert_eq "first confirmation waits for Fight to be highlighted"
    (List.rev !confirms |> List.hd)
    fight_frame.t_ms;
  assert_eq "returns from Pokémon to Fight before opening the move menu"
    (List.filteri (fun i _ -> i < 2) presses)
    [ Wire.Up; Wire.A ]

let test_scripted_kyogre_catch () =
  let frames =
    [
      (* Turn 1: Venusaur (2) vs awake full-HP Kyogre -> Sleep Powder (move 1). *)
      menu_frame ~t_ms:100. ~foe_filled:10 ~player_filled:10 ~asleep:false;
      battle_cursor_frame ~t_ms:101. ~row:0;
    ]
    @ move_list_then_gone ~t_ms:110.
    @ [
        (* Dialog between turns -> advances with A. *)
        dialog_frame ~t_ms:200.;
        (* Turn 2: Kyogre asleep, still full HP -> switch to Garchomp (5). *)
        menu_frame ~t_ms:300. ~foe_filled:10 ~player_filled:10 ~asleep:true;
        battle_cursor_frame ~t_ms:301. ~row:0;
        battle_cursor_frame ~t_ms:450. ~row:1;
        (* Turn 3: Garchomp (5) uses False Swipe (move 2). *)
        menu_frame ~t_ms:400. ~foe_filled:10 ~player_filled:10 ~asleep:true;
        battle_cursor_frame ~t_ms:401. ~row:0;
      ]
    @ move_list_then_gone ~t_ms:410.
    @ [
        (* Turn 4: Kyogre at 10% HP (<= 0.15) -> fragile Garchomp switches to Milotic (3). *)
        menu_frame ~t_ms:500. ~foe_filled:1 ~player_filled:10 ~asleep:true;
        battle_cursor_frame ~t_ms:501. ~row:0;
        battle_cursor_frame ~t_ms:550. ~row:1;
        (* Turn 5: Milotic (3) throws Luxury Ball. *)
        menu_frame ~t_ms:600. ~foe_filled:1 ~player_filled:10 ~asleep:true;
        carousel_frame ~t_ms:650. ~luxury:true;
        carousel_frame ~t_ms:660. ~luxury:true;
      ]
    (* The EXP panel, the caught Pokémon's screen, then black: caught. *)
    @ caught_frames ~t_ms:700.
  in
  let policy = Battle_catch_presets.kyogre_policy kyogre_slots in
  let outcome, presses =
    run_scripted frames (fun () ->
        let steps = Battle_catch_steps.make test_cfg in
        Catch_runner.run steps policy)
  in
  let expected_summary : Catch_runner.summary =
    { turns = 5; balls_thrown = 1; switches = 2; heals = 0 }
  in
  assert_eq "scripted kyogre caught" outcome
    (Catch_runner.Caught expected_summary);
  (* Safety invariant: never press Up (which wraps to Run from Fight). *)
  assert_eq "never presses Up" (List.mem Wire.Up presses) false

(* battle-catch-testing-13: Synthesis at 0/5, where A does nothing. The
   steps read the red PP, back out with B, never confirm the move, and say
   the game refused it. *)
let test_zero_pp_backs_out () =
  let frames =
    [
      battle_cursor_frame ~t_ms:100. ~row:0;
      move_list_frame ~out:[ 1 ] ~t_ms:600. ();
      move_list_frame ~out:[ 1 ] ~t_ms:800. ();
      battle_cursor_frame ~t_ms:1000. ~row:0;
    ]
  in
  let result, presses =
    run_scripted frames (fun () ->
        let steps = Battle_catch_steps.make test_cfg in
        steps.execute (Catch_state.Use_move 1))
  in
  assert_eq "0 PP: refused" result (Ok Catch_runner.Move_refused);
  assert_eq "Fight, then B back out: no A on the move" presses
    [ Wire.A; Wire.B ]

(* A move whose PP reads fine but whose A leaves the list up (a misread, or
   a move the game will not use this turn) is backed out of, not waited on. *)
let test_list_still_up_backs_out () =
  let still_up =
    List.init 12 (fun i ->
        move_list_frame ~t_ms:(600. +. (200. *. float_of_int i)) ())
  in
  let frames =
    (battle_cursor_frame ~t_ms:100. ~row:0 :: still_up)
    @ [ battle_cursor_frame ~t_ms:3200. ~row:0 ]
  in
  let result, presses =
    run_scripted ~timed:true frames (fun () ->
        let steps = Battle_catch_steps.make test_cfg in
        steps.execute (Catch_state.Use_move 1))
  in
  assert_eq "list still up: refused" result (Ok Catch_runner.Move_refused);
  assert_eq "Fight, the move, then B" presses [ Wire.A; Wire.A; Wire.B ]

let test_timeout_pauses_safely () =
  let policy = Battle_catch_presets.groudon_policy kyogre_slots in
  let outcome, presses =
    run_scripted [] (fun () ->
        let steps = Battle_catch_steps.make test_cfg in
        Catch_runner.run steps policy)
  in
  assert_eq "timeout pauses safely" outcome
    (Catch_runner.Paused
       {
         reason = "timed out waiting for BDSP battle event";
         summary = Catch_runner.empty_summary;
       });
  assert_eq "timeout submits no presses" presses []

let test_forced_switch_accepts_prompt_before_party_select () =
  (* Active slot 2 faints -> wild-battle Yes/No prompt ("Use next Pokémon" /
     "Run") appears -> must press A first to open the Party menu, then select
     slot 3 (visual row 2 in [|2; 1; 3; 4; 5; 6|]) via Down x2 + A + A. *)
  let frames =
    [
      forced_switch_frame ~t_ms:100.;
      menu_frame ~t_ms:200. ~foe_filled:1 ~player_filled:10 ~asleep:true;
      (* Another ball, then the Luxury Ball two Rights on. *)
      carousel_frame ~t_ms:250. ~luxury:false;
      carousel_frame ~t_ms:260. ~luxury:false;
      carousel_frame ~t_ms:270. ~luxury:true;
      carousel_frame ~t_ms:280. ~luxury:true;
    ]
    @ caught_frames ~t_ms:300.
  in
  let policy = Battle_catch_presets.groudon_policy kyogre_slots in
  let outcome, presses =
    run_scripted frames (fun () ->
        let steps = Battle_catch_steps.make test_cfg in
        Catch_runner.run steps policy)
  in
  let expected_summary : Catch_runner.summary =
    { turns = 1; balls_thrown = 1; switches = 1; heals = 0 }
  in
  assert_eq "forced switch then catch" outcome
    (Catch_runner.Caught expected_summary);
  (* First 5 presses are the forced switch: A (accept prompt), Down, Down, A, A.
     Next presses are X-shortcut throw Luxury Ball: X, Right, Right, A. Then
     only B, through the battle's end. *)
  assert_eq "forced switch press sequence"
    (List.filteri (fun i _ -> i < 9) presses)
    [
      Wire.A;
      Wire.Down;
      Wire.Down;
      Wire.A;
      Wire.A;
      Wire.X;
      Wire.Right;
      Wire.Right;
      Wire.A;
    ];
  assert_eq "only B after the throw"
    (List.for_all (( = ) Wire.B) (List.filteri (fun i _ -> i >= 9) presses))
    true

(* One ball from the action menu (the carousel on the Luxury Ball), then
   [frames]: the battle's end screens. *)
let throw_then frames =
  let policy = Battle_catch_presets.groudon_policy kyogre_slots in
  let first_a_after_throw = ref None in
  let throws = ref 0 in
  let on_press time = function
    | Wire.A when !throws > 0 && !first_a_after_throw = None ->
        first_a_after_throw := Some time
    | Wire.A -> incr throws
    | _ -> ()
  in
  let outcome, presses =
    run_scripted ~on_press
      (menu_frame ~t_ms:100. ~foe_filled:1 ~player_filled:10 ~asleep:true
      :: carousel_frame ~t_ms:150. ~luxury:true
      :: carousel_frame ~t_ms:160. ~luxury:true
      :: frames) (fun () ->
        let steps = Battle_catch_steps.make test_cfg in
        Catch_runner.run steps policy)
  in
  (outcome, presses, !first_a_after_throw)

let one_ball : Catch_runner.summary =
  { turns = 1; balls_thrown = 1; switches = 0; heals = 0 }

(* The caught Pokémon's screen with its nickname prompt: a catch, answered
   No with B; the dialog box on it never gets an A (Yes opens the keyboard). *)
let test_nickname_prompt_caught_with_b () =
  let outcome, presses, a_after =
    throw_then (dialog_frame ~t_ms:200. :: caught_frames ~t_ms:300.)
  in
  assert_eq "caught on the nickname screen" outcome
    (Catch_runner.Caught one_ball);
  assert_eq "no A after the battle dialog" a_after (Some 200.);
  assert_eq "B pressed on the prompt" (List.mem Wire.B presses) true

(* Latios's Memento after a ball: the EXP panel and the black screen as after
   a catch, but no caught screen. Not a catch. *)
let test_foe_fainted_after_ball () =
  let outcome, _, a_after =
    throw_then (dialog_frame ~t_ms:200. :: battle_end_frames ~t_ms:300. [])
  in
  assert_eq "foe fainted, not caught" outcome
    (Catch_runner.Foe_fainted one_ball);
  assert_eq "no A after the battle dialog" a_after (Some 200.)

(* Black after a ball with no EXP panel and no caught screen (the foe fled,
   or our party blacked out): never a catch. *)
let test_black_alone_is_not_caught () =
  let outcome, _, _ =
    throw_then
      (every_100_ms black_frame ~from:200. ~until:600.
      @ every_100_ms clear_frame ~from:700. ~until:1100.)
  in
  assert_eq "black alone pauses" outcome
    (Catch_runner.Paused
       {
         reason =
           "battle ended with no EXP panel and no caught screen (the foe fled \
            or our party blacked out)";
         summary = one_ball;
       })

(* The caught screen, then black the picture never comes back from: no
   verdict, not even a catch. *)
let test_black_that_never_clears_pauses () =
  let outcome, _, _ =
    throw_then
      ([ exp_panel_frame ~t_ms:300. ]
      @ every_100_ms nickname_frame ~from:400. ~until:900.
      @ every_100_ms black_frame ~from:1000. ~until:1600.)
  in
  assert_eq "black that never clears pauses" outcome
    (Catch_runner.Paused
       {
         reason =
           "the battle's black screen did not clear (EXP panel true, caught \
            screen true)";
         summary = one_ball;
       })

(* A blue flash shorter than the hold is not the caught screen. *)
let test_caught_screen_must_hold () =
  let outcome, _, _ =
    throw_then
      ([ exp_panel_frame ~t_ms:300.; nickname_frame ~t_ms:400. ]
      @ every_100_ms black_frame ~from:500. ~until:900.
      @ every_100_ms clear_frame ~from:1000. ~until:1400.)
  in
  assert_eq "a flash: foe fainted" outcome (Catch_runner.Foe_fainted one_ball)

let medicine_frame ~t_ms ~white ~border : Effects.measurements =
  {
    Wire.seq = 6;
    t_ms;
    probes =
      [
        ("bdsp_medicine_target_white", white);
        ("bdsp_medicine_target_border", border);
      ];
  }

let medicine_item_list =
  medicine_frame ~t_ms:47550.
    ~white:(cs (255., 255., 234.) (0., 0., 0.))
    ~border:(cs (248., 248., 228.) (26., 27., 26.))

let medicine_target_prompt =
  medicine_frame ~t_ms:48552.
    ~white:(cs (253., 253., 253.) (0., 0., 0.))
    ~border:(cs (173., 173., 173.) (77., 77., 77.))

let heal_active () =
  let steps = Battle_catch_steps.make test_cfg in
  steps.execute Catch_state.Heal_active

let bag_action_frames =
  [
    battle_cursor_frame ~t_ms:100. ~row:0; battle_cursor_frame ~t_ms:300. ~row:2;
  ]

let test_heal_waits_until_target_prompt () =
  let confirmations = ref [] in
  let on_press time = function
    | Wire.A -> confirmations := time :: !confirmations
    | _ -> ()
  in
  let result, _ =
    run_scripted ~on_press
      (bag_action_frames @ [ medicine_item_list; medicine_target_prompt ])
      heal_active
  in
  assert_eq "confirmed medicine on active Pokémon" result (Ok Catch_runner.Done);
  assert_eq "recipient confirmed only after target prompt has settled"
    (List.hd !confirmations > medicine_target_prompt.t_ms)
    true

let test_heal_pauses_if_target_prompt_absent () =
  let result, presses =
    run_scripted (bag_action_frames @ [ medicine_item_list ]) heal_active
  in
  assert_eq "medicine target timeout" result
    (Error "timed out waiting for the BDSP medicine target prompt");
  assert_eq "no recipient confirmation without prompt" presses
    [ Wire.Down; Wire.Down; Wire.A; Wire.A; Wire.A ]

(* The foe's status as the action menu reads it, with [badge] the colour of
   the pill box (both pill probes read the same box). *)
let read_foe_status badge =
  let menu =
    menu_frame ~t_ms:100. ~foe_filled:10 ~player_filled:10 ~asleep:false
  in
  let probes =
    ("bdsp_foe_par", cs badge (40., 40., 20.))
    :: ("bdsp_foe_slp", cs badge (40., 40., 20.))
    :: List.remove_assoc "bdsp_foe_slp" menu.probes
  in
  let frames =
    [ { menu with probes }; battle_cursor_frame ~t_ms:101. ~row:0 ]
  in
  let result, _ =
    run_scripted frames (fun () ->
        let steps = Battle_catch_steps.make test_cfg in
        match steps.next_event () with
        | Ok (Catch_runner.Action_menu state) -> state.foe_status
        | _ -> None)
  in
  result

let test_reads_either_pill () =
  assert_eq "yellow pill: paralysed"
    (read_foe_status (213., 187., 28.))
    (Some Catch_state.Paralyzed);
  assert_eq "blue pill: asleep"
    (read_foe_status (128., 177., 226.))
    (Some Catch_state.Asleep);
  assert_eq "white plate: healthy"
    (read_foe_status (235., 235., 235.))
    (Some Catch_state.Healthy)

let throw ball () =
  let steps = Battle_catch_steps.make test_cfg in
  steps.execute (Catch_state.Throw_ball ball)

(* The carousel never shows: X, and nothing thrown. *)
let test_throw_pauses_without_carousel () =
  let result, presses = run_scripted [] (throw "Luxury Ball") in
  assert_eq "no carousel: paused" result
    (Error
       "BDSP: the ball carousel did not show while looking for Luxury Ball; \
        nothing thrown");
  assert_eq "X only" presses [ Wire.X ]

(* No Master Ball template: nothing pressed, nothing thrown. *)
let test_master_ball_refused () =
  let result, presses = run_scripted [] (throw "Master Ball") in
  assert_eq "Master Ball: paused" result
    (Error
       "BDSP: no icon template for Master Ball, so the ball carousel cannot be \
        checked for it; nothing thrown");
  assert_eq "nothing pressed" presses []

let () =
  test_reads_either_pill ();
  test_throw_pauses_without_carousel ();
  test_master_ball_refused ();
  test_move_opens_fight_when_pokemon_is_highlighted ();
  test_scripted_kyogre_catch ();
  test_zero_pp_backs_out ();
  test_list_still_up_backs_out ();
  test_timeout_pauses_safely ();
  test_forced_switch_accepts_prompt_before_party_select ();
  test_nickname_prompt_caught_with_b ();
  test_foe_fainted_after_ball ();
  test_black_alone_is_not_caught ();
  test_caught_screen_must_hold ();
  test_black_that_never_clears_pauses ();
  test_heal_waits_until_target_prompt ();
  test_heal_pauses_if_target_prompt_absent ();
  print_endline "OK"

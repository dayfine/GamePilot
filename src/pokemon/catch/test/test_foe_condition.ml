(* Unit tests for Foe_condition, the medicine heals and Catch_policy.decide
   under them: battle reads and the foe HP / status each gives, every kind of
   command in each of the four cells, a sweep of low-HP reads in which no
   command deals damage, and the status-first opening. *)

open OUnit2
open Pokemon_catch
open Catch_state

let show_phase = Foe_condition.describe
let show_command = describe_command

(* Console A's party (2026-11-29): Electrode (1) paralyses with Thunder Wave
   (move 2; its move 1 is Discharge), Venusaur (2) sets up (4), False Swipes
   (2), walls and heals with Synthesis (1), and puts the foe to sleep (3) once
   Thunder Wave is given up. *)
let latios_policy =
  {
    status_setter = Some { slot = 1; move_slot = 2; hp_floor = 0.55 };
    fallback_status_setter = Some { slot = 2; move_slot = 3; hp_floor = 0.55 };
    status_tries = Some default_status_tries;
    setup = Some { slot = 2; move_slot = 4; uses = 2; require_status = true };
    heavy_chipper = None;
    false_swiper =
      Some { slot = 2; move_slot = 2; require_status = true; hp_floor = 0.55 };
    wall = Some { slot = 2; heal_move_slot = Some 1; hp_floor = 0.55 };
    ball_name = "Luxury Ball";
    fallback_ball = None;
    max_balls = 60;
    foe_hp_target = 0.15;
    foe_hp_rechip = 0.35;
    reapply_status = true;
    max_turns = 80;
    send_in_order = [ 2; 1; 3; 4; 5; 6 ];
    medicines = [];
  }

(* The same with a heavy chipper (Swampert, 6, move 1) that stops at 30%. *)
let chipper_policy =
  {
    latios_policy with
    heavy_chipper =
      Some
        {
          slot = 6;
          move_slot = 1;
          hp_floor = 0.45;
          foe_hp_floor = 0.30;
          require_status = true;
        };
  }

let read ?(active_slot = 2) ?(active_hp = 1.0) ?(balls = 0) ?(fainted = [])
    ?foe_hp ~foe_status () =
  {
    (observed ~turn:3 ~active_slot ~active_hp_ratio:(Some active_hp)
       ~foe_hp_ratio:foe_hp ~foe_status ~balls_thrown:balls)
    with
    fainted;
  }

let high_none = { Foe_condition.hp = High; status = No_status }
let high_statused = { Foe_condition.hp = High; status = Statused }
let low_none = { Foe_condition.hp = Low; status = No_status }
let low_statused = { Foe_condition.hp = Low; status = Statused }

let phase_rows =
  [
    ( "full HP, healthy",
      latios_policy,
      read ~foe_hp:1.0 ~foe_status:(Some Healthy) (),
      high_none );
    ( "full HP, paralysed",
      latios_policy,
      read ~foe_hp:1.0 ~foe_status:(Some Paralyzed) (),
      high_statused );
    ( "1 HP, healthy",
      latios_policy,
      read ~foe_hp:0.01 ~foe_status:(Some Healthy) (),
      low_none );
    ( "1 HP, paralysed",
      latios_policy,
      read ~foe_hp:0.01 ~foe_status:(Some Paralyzed) (),
      low_statused );
    ( "1 HP, asleep",
      latios_policy,
      read ~foe_hp:0.01 ~foe_status:(Some Asleep) (),
      low_statused );
    ( "after balls, 30% is under the rechip line",
      latios_policy,
      read ~balls:3 ~foe_hp:0.30 ~foe_status:(Some Paralyzed) (),
      low_statused );
    ( "after balls, Rest back to full",
      latios_policy,
      read ~balls:3 ~foe_hp:1.0 ~foe_status:(Some Asleep) (),
      high_statused );
    ( "HP unread counts as low",
      latios_policy,
      read ~foe_status:(Some Healthy) (),
      low_none );
    ( "status unread counts as statused",
      latios_policy,
      read ~foe_hp:1.0 ~foe_status:None (),
      high_statused );
  ]

let test_phase_table _ =
  List.iter
    (fun (msg, policy, state, expected) ->
      assert_equal ~msg ~printer:show_phase expected
        (Foe_condition.of_state policy state))
    phase_rows

(* Every kind of command in each of the four cells, for the Latios party:
   Electrode (1) Thunder Wave 2 / Discharge 1; Venusaur (2) Synthesis 1,
   False Swipe 2, Sleep Powder 3, Swords Dance 4. *)
let allowed_rows =
  let ball = Throw_ball "Luxury Ball" in
  [
    (* command, active slot, [high/none; high/statused; low/none; low/statused] *)
    ("ball", 2, ball, [ true; true; true; true ]);
    ("Full Restore", 2, Use_medicine "Full Restore", [ true; true; true; true ]);
    ("switch", 2, Switch_to 1, [ true; true; true; true ]);
    ("Synthesis", 2, Use_move 1, [ true; true; true; true ]);
    ("Thunder Wave", 1, Use_move 2, [ true; false; true; false ]);
    ("Sleep Powder", 2, Use_move 3, [ true; false; true; false ]);
    ("False Swipe", 2, Use_move 2, [ true; true; false; false ]);
    ("Swords Dance", 2, Use_move 4, [ true; true; false; false ]);
    ("Discharge", 1, Use_move 1, [ false; false; false; false ]);
  ]

let test_allowed_moves _ =
  let base = read ~foe_hp:0.01 ~foe_status:(Some Paralyzed) () in
  List.iter
    (fun (name, active_slot, cmd, expected) ->
      List.iter2
        (fun cell want ->
          assert_equal
            ~msg:(name ^ " with " ^ show_phase cell)
            ~printer:string_of_bool want
            (Foe_condition.allows latios_policy { base with active_slot } cell
               cmd))
        [ high_none; high_statused; low_none; low_statused ]
        expected)
    allowed_rows

(* Is [m] from the active slot a move that deals damage: False Swipe, the
   chipper's attack, or one the policy has no role for. *)
let damaging (policy : policy) (state : t) m =
  let role slot move = slot = state.active_slot && move = m in
  let status =
    List.exists
      (function
        | Some (r : role_config) -> role r.slot r.move_slot | None -> false)
      [ policy.status_setter; policy.fallback_status_setter ]
  in
  let setup =
    match policy.setup with
    | Some su -> role su.slot su.move_slot
    | None -> false
  in
  let heal =
    match policy.wall with
    | Some { slot; heal_move_slot = Some h; _ } -> role slot h
    | _ -> false
  in
  not (status || setup || heal)

(* Every read over a grid of who is out, both HP bars, status, balls thrown
   and fainted slots, for three policies: with the foe's HP low no command
   deals damage, and with it low and statused no move but the wall's heal. *)
let test_low_hp_never_attacks _ =
  let checked = ref 0 in
  let check policy state =
    let phase = Foe_condition.of_state policy state in
    if phase.hp = Low then (
      incr checked;
      match Catch_policy.decide policy state with
      | Use_move m
        when damaging policy state m
             || phase.status = Statused
                && not (Foe_condition.allows policy state phase (Use_move m)) ->
          assert_failure
            (Printf.sprintf "move %d from slot %d with %s" m state.active_slot
               (show_phase phase))
      | _ -> ())
  in
  List.iter
    (fun policy ->
      List.iter
        (fun active_slot ->
          List.iter
            (fun active_hp ->
              List.iter
                (fun foe_hp ->
                  List.iter
                    (fun foe_status ->
                      List.iter
                        (fun balls ->
                          List.iter
                            (fun fainted ->
                              check policy
                                (read ~active_slot ~active_hp ~balls ~fainted
                                   ?foe_hp ~foe_status ()))
                            [ []; [ 1 ]; [ 2 ]; [ 1; 2 ] ])
                        [ 0; 4 ])
                    [ None; Some Healthy; Some Asleep; Some Paralyzed ])
                [ None; Some 0.01; Some 0.1; Some 0.2; Some 0.4; Some 1.0 ])
            [ 0.1; 0.5; 0.6; 1.0 ])
        [ 1; 2; 6 ])
    [
      latios_policy;
      chipper_policy;
      {
        latios_policy with
        medicines = [ { name = "Full Restore"; count = 1 } ];
      };
    ];
  assert_bool "the sweep reached low-HP reads" (!checked > 100);
  (* And with the foe low and statused, the only move is the wall's heal. *)
  let state =
    read ~active_hp:0.3 ~foe_hp:0.01 ~foe_status:(Some Paralyzed) ()
  in
  assert_equal ~printer:show_command (Use_move 1)
    (Catch_policy.decide latios_policy state)

(* The plan's own opening: Electrode paralyses Latios at full HP, then
   Venusaur comes in and (after setup) False Swipes; a status move first is
   as allowed as a chip first. *)
let test_status_first_opening _ =
  let decide ?(setup = 0) ~active_slot ~foe_status () =
    Catch_policy.decide latios_policy
      {
        (read ~active_slot ~foe_hp:1.0 ~foe_status ()) with
        setup_uses_done = setup;
      }
  in
  assert_equal ~msg:"Thunder Wave at full HP" ~printer:show_command (Use_move 2)
    (decide ~active_slot:1 ~foe_status:(Some Healthy) ());
  assert_equal ~msg:"then Venusaur" ~printer:show_command (Switch_to 2)
    (decide ~active_slot:1 ~foe_status:(Some Paralyzed) ());
  assert_equal ~msg:"then False Swipe after setup" ~printer:show_command
    (Use_move 2)
    (decide ~setup:2 ~active_slot:2 ~foe_status:(Some Paralyzed) ())

(* Console A, 2026-11-29: Latios paralysed at 1 HP with Electrode out. The
   catcher throws; nothing Electrode knows comes up. *)
let test_paralysed_one_hp_throws _ =
  let state =
    read ~active_slot:1 ~foe_hp:0.01 ~foe_status:(Some Paralyzed) ()
  in
  assert_equal ~printer:show_command (Throw_ball "Luxury Ball")
    (Catch_policy.decide latios_policy state)

let medicine_policy =
  {
    latios_policy with
    medicines =
      [
        { name = "Full Restore"; count = 1 }; { name = "Max Potion"; count = 2 };
      ];
  }

let test_medicine_heals _ =
  let decide ?(used = []) ~active_hp () =
    Catch_policy.decide medicine_policy
      {
        (read ~active_hp ~foe_hp:0.01 ~foe_status:(Some Paralyzed) ()) with
        medicines_used = used;
      }
  in
  let check msg expected cmd =
    assert_equal ~msg ~printer:show_command expected cmd
  in
  check "half HP: Full Restore" (Use_medicine "Full Restore")
    (decide ~active_hp:0.5 ());
  check "Full Restore gone: Max Potion" (Use_medicine "Max Potion")
    (decide ~used:[ ("Full Restore", 1) ] ~active_hp:0.3 ());
  check "medicine gone: Synthesis" (Use_move 1)
    (decide ~used:[ ("Full Restore", 1); ("Max Potion", 2) ] ~active_hp:0.3 ());
  check "above half, medicine left: no Synthesis, a ball"
    (Throw_ball "Luxury Ball")
    (decide ~active_hp:0.52 ());
  check "no medicine configured: Synthesis at 52%" (Use_move 1)
    (Catch_policy.decide latios_policy
       (read ~active_hp:0.52 ~foe_hp:0.01 ~foe_status:(Some Paralyzed) ()))

(* The runner counts the medicine it uses: one Full Restore, then Max
   Potions. *)
let test_runner_counts_medicine _ =
  let menu active_hp =
    Catch_runner.Action_menu
      (read ~active_hp ~foe_hp:0.01 ~foe_status:(Some Paralyzed) ())
  in
  let events = Queue.of_seq (List.to_seq [ menu 0.4; menu 0.4; Caught ]) in
  let done_ = ref [] in
  let steps : Catch_runner.game_steps =
    {
      next_event =
        (fun () ->
          Ok
            (Option.value ~default:(Catch_runner.Unexpected "end")
               (Queue.take_opt events)));
      execute =
        (fun cmd ->
          done_ := cmd :: !done_;
          Ok ());
      send_in = (fun _ -> Ok ());
    }
  in
  ignore (Catch_runner.run steps medicine_policy : Catch_runner.outcome);
  assert_equal ~printer:[%show: string list]
    [ "use Full Restore"; "use Max Potion" ]
    (List.rev_map show_command !done_)

(* A catcher restarted with Venusaur (2) already fainted never sends it in. *)
let test_restart_with_fainted _ =
  let events =
    Queue.of_seq
      (List.to_seq [ Catch_runner.Forced_switch { fainted_slot = 1 } ])
  in
  let sent = ref [] in
  let steps : Catch_runner.game_steps =
    {
      next_event =
        (fun () ->
          Ok
            (Option.value ~default:(Catch_runner.Unexpected "end")
               (Queue.take_opt events)));
      execute = (fun _ -> Ok ());
      send_in =
        (fun slot ->
          sent := slot :: !sent;
          Ok ());
    }
  in
  ignore
    (Catch_runner.run ~fainted:[ 2 ] steps latios_policy : Catch_runner.outcome);
  assert_equal ~printer:[%show: int list] [ 3 ] !sent

let () =
  run_test_tt_main
    ("foe_condition"
    >::: [
           "phase_table" >:: test_phase_table;
           "allowed_moves" >:: test_allowed_moves;
           "low_hp_never_attacks" >:: test_low_hp_never_attacks;
           "status_first_opening" >:: test_status_first_opening;
           "paralysed_one_hp_throws" >:: test_paralysed_one_hp_throws;
           "medicine_heals" >:: test_medicine_heals;
           "runner_counts_medicine" >:: test_runner_counts_medicine;
           "restart_with_fainted" >:: test_restart_with_fainted;
         ])

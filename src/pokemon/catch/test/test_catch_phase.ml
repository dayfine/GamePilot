(* Unit tests for Catch_phase, the medicine heals and the phases' hold on
   Catch_policy.decide: a table of battle reads and the phase each is in, the
   moves each phase lets through, and an exhaustive sweep of Throw-phase reads
   in which no command may be a move other than the wall's heal. *)

open OUnit2
open Pokemon_catch
open Catch_state

let show_phase = Catch_phase.describe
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

let phase_rows =
  [
    ( "full HP, swiper alive: weaken",
      latios_policy,
      read ~foe_hp:1.0 ~foe_status:(Some Healthy) (),
      Catch_phase.Weaken );
    ( "1 HP, healthy: status",
      latios_policy,
      read ~foe_hp:0.01 ~foe_status:(Some Healthy) (),
      Catch_phase.Status );
    ( "1 HP, paralysed: throw",
      latios_policy,
      read ~foe_hp:0.01 ~foe_status:(Some Paralyzed) (),
      Catch_phase.Throw );
    ( "1 HP, asleep: throw",
      latios_policy,
      read ~foe_hp:0.01 ~foe_status:(Some Asleep) (),
      Catch_phase.Throw );
    ( "after balls, healed to 30% (under the rechip line): throw",
      latios_policy,
      read ~balls:3 ~foe_hp:0.30 ~foe_status:(Some Paralyzed) (),
      Catch_phase.Throw );
    ( "after balls, Rest back to full: weaken again",
      latios_policy,
      read ~balls:3 ~foe_hp:1.0 ~foe_status:(Some Asleep) (),
      Catch_phase.Weaken );
    ( "foe above target, swiper fainted: throw",
      latios_policy,
      read ~active_slot:1 ~fainted:[ 2 ] ~foe_hp:0.6
        ~foe_status:(Some Paralyzed) (),
      Catch_phase.Throw );
    ( "swiper fainted, chipper above its floor: weaken",
      chipper_policy,
      read ~active_slot:6 ~fainted:[ 2 ] ~foe_hp:0.6
        ~foe_status:(Some Paralyzed) (),
      Catch_phase.Weaken );
    ( "foe HP unread: no chipping, throw",
      latios_policy,
      read ~foe_status:(Some Paralyzed) (),
      Catch_phase.Throw );
    ( "status unread at 1 HP: throw",
      latios_policy,
      read ~foe_hp:0.01 ~foe_status:None (),
      Catch_phase.Throw );
  ]

let test_phase_table _ =
  List.iter
    (fun (msg, policy, state, expected) ->
      assert_equal ~msg ~printer:show_phase expected
        (Catch_phase.of_state policy state))
    phase_rows

let test_allowed_moves _ =
  let low = read ~foe_hp:0.01 ~foe_status:(Some Paralyzed) () in
  let allows phase active_slot cmd =
    Catch_phase.allows latios_policy { low with active_slot } phase cmd
  in
  let check msg expected phase slot cmd =
    assert_equal ~msg ~printer:string_of_bool expected (allows phase slot cmd)
  in
  check "throw: ball" true Catch_phase.Throw 2 (Throw_ball "Luxury Ball");
  check "throw: medicine" true Catch_phase.Throw 2 (Use_medicine "Full Restore");
  check "throw: switch" true Catch_phase.Throw 2 (Switch_to 1);
  check "throw: Synthesis" true Catch_phase.Throw 2 (Use_move 1);
  check "throw: False Swipe" false Catch_phase.Throw 2 (Use_move 2);
  check "throw: Swords Dance" false Catch_phase.Throw 2 (Use_move 4);
  check "throw: Thunder Wave" false Catch_phase.Throw 1 (Use_move 2);
  check "throw: Discharge" false Catch_phase.Throw 1 (Use_move 1);
  check "status: Thunder Wave" true Catch_phase.Status 1 (Use_move 2);
  check "status: Discharge" false Catch_phase.Status 1 (Use_move 1);
  check "status: False Swipe" false Catch_phase.Status 2 (Use_move 2);
  check "weaken: False Swipe" true Catch_phase.Weaken 2 (Use_move 2)

(* Every Throw-phase read over a grid of who is out, both HP bars, status,
   balls thrown and fainted slots, for both policies: the command is never a
   move but the wall's heal. *)
let test_throw_never_attacks _ =
  let wall_heal (policy : policy) (state : t) m =
    match policy.wall with
    | Some w -> w.slot = state.active_slot && w.heal_move_slot = Some m
    | None -> false
  in
  let checked = ref 0 in
  let check policy state =
    if Catch_phase.of_state policy state = Catch_phase.Throw then (
      incr checked;
      match Catch_policy.decide policy state with
      | Use_move m when not (wall_heal policy state m) ->
          assert_failure
            (Printf.sprintf "move %d from slot %d at foe HP %s in Throw" m
               state.active_slot
               (match state.foe_hp_ratio with
               | Some r -> string_of_float r
               | None -> "unread"))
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
  assert_bool "the sweep reached Throw reads" (!checked > 100)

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
    ("catch_phase"
    >::: [
           "phase_table" >:: test_phase_table;
           "allowed_moves" >:: test_allowed_moves;
           "throw_never_attacks" >:: test_throw_never_attacks;
           "paralysed_one_hp_throws" >:: test_paralysed_one_hp_throws;
           "medicine_heals" >:: test_medicine_heals;
           "runner_counts_medicine" >:: test_runner_counts_medicine;
           "restart_with_fainted" >:: test_restart_with_fainted;
         ])

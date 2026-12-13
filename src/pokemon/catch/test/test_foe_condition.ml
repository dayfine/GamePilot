(* Unit tests for Foe_condition and Catch_policy.decide under it: battle
   reads and the foe HP / status each gives, every kind of command in each of
   the five cells, a sweep of low-HP reads in which no command deals damage,
   the status-first opening, a restart with a fainted slot, the medicine
   heals, and moves the game refused for having no PP left. *)

open OUnit2
open Matchers
open Pokemon_catch
open Catch_state

let is_condition ~msg = equal_to ~msg ~printer:Foe_condition.describe
let is_command ~msg = equal_to ~msg ~printer:describe_command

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
    heal_item = true;
    medicines = [];
    heal_reserve = None;
    lasting_status_move = None;
    revives = [];
    status_cures = [];
    chip_plan = None;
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
let high_hurt = { Foe_condition.hp = High; status = Hurt_each_turn }

let condition_rows =
  [
    ( "full HP, healthy",
      read ~foe_hp:1.0 ~foe_status:(Some Healthy) (),
      high_none );
    ( "full HP, paralysed",
      read ~foe_hp:1.0 ~foe_status:(Some Paralyzed) (),
      high_statused );
    ("1 HP, healthy", read ~foe_hp:0.01 ~foe_status:(Some Healthy) (), low_none);
    ( "1 HP, paralysed",
      read ~foe_hp:0.01 ~foe_status:(Some Paralyzed) (),
      low_statused );
    ( "1 HP, asleep",
      read ~foe_hp:0.01 ~foe_status:(Some Asleep) (),
      low_statused );
    ( "after balls, 30% is under the rechip line",
      read ~balls:3 ~foe_hp:0.30 ~foe_status:(Some Paralyzed) (),
      low_statused );
    ( "after balls, Rest back to full",
      read ~balls:3 ~foe_hp:1.0 ~foe_status:(Some Asleep) (),
      high_statused );
    ("HP unread counts as low", read ~foe_status:(Some Healthy) (), low_none);
    ( "full HP, poisoned (Effect Spore) is hurt each turn",
      read ~foe_hp:1.0 ~foe_status:(Some Other_status) (),
      high_hurt );
    ( "status unread counts as statused",
      read ~foe_hp:1.0 ~foe_status:None (),
      high_statused );
  ]

let test_condition_table _ =
  List.iter
    (fun (msg, state, expected) ->
      assert_that
        (Foe_condition.of_state latios_policy state)
        (is_condition ~msg expected))
    condition_rows

(* Every kind of command in each of the five cells, for the Latios party:
   Electrode (1) Thunder Wave 2 / Discharge 1; Venusaur (2) Synthesis 1,
   False Swipe 2, Sleep Powder 3, Swords Dance 4. Columns: high and no
   status, high and statused, low and no status, low and statused, high and
   hurt each turn (poison or burn). *)
let allowed_rows =
  [
    ("ball", 2, Throw_ball "Luxury Ball", [ true; true; true; true; true ]);
    ("Bag heal", 2, Heal_active, [ true; true; true; true; true ]);
    ( "Full Restore",
      2,
      Use_medicine "Full Restore",
      [ true; true; true; true; true ] );
    ("switch", 2, Switch_to 1, [ true; true; true; true; true ]);
    ("Synthesis", 2, Use_move 1, [ true; true; true; true; true ]);
    ("Thunder Wave", 1, Use_move 2, [ true; false; true; false; false ]);
    ("Sleep Powder", 2, Use_move 3, [ true; false; true; false; false ]);
    ("False Swipe", 2, Use_move 2, [ true; true; false; false; false ]);
    ("Swords Dance", 2, Use_move 4, [ true; true; false; false; false ]);
    ("Discharge", 1, Use_move 1, [ false; false; false; false; false ]);
  ]

let test_allowed_commands _ =
  let base = read ~foe_hp:0.01 ~foe_status:(Some Paralyzed) () in
  let cells = [ high_none; high_statused; low_none; low_statused; high_hurt ] in
  List.iter
    (fun (name, active_slot, cmd, expected) ->
      assert_that
        (List.map
           (fun cell ->
             Foe_condition.allows latios_policy { base with active_slot } cell
               cmd)
           cells)
        (equal_to ~msg:name ~printer:[%show: bool list] expected))
    allowed_rows

(* Is [m] from the active slot a move that deals damage: one with no status,
   setup or heal role. *)
let damaging policy state m =
  not
    (Role_moves.status policy state m
    || Role_moves.setup policy state m
    || Role_moves.wall_heal policy state m)

let grid =
  let ( let* ) l f = List.concat_map f l in
  let held = [ ("Full Restore", 1); ("Max Potion", 2) ] in
  let* active_slot = [ 1; 2; 6 ] in
  let* active_hp = [ 0.1; 0.5; 0.6; 1.0 ] in
  let* foe_hp = [ None; Some 0.01; Some 0.1; Some 0.2; Some 0.4; Some 1.0 ] in
  let* foe_status = [ None; Some Healthy; Some Asleep; Some Paralyzed ] in
  let* balls = [ 0; 4 ] in
  let* fainted = [ []; [ 1 ]; [ 2 ]; [ 1; 2 ] ] in
  let* medicines_left = [ []; held ] in
  [
    {
      (read ~active_slot ~active_hp ~balls ~fainted ?foe_hp ~foe_status ()) with
      medicines_left;
    };
  ]

(* What [decide] chose in [state] when it breaks the low-HP rule: a damaging
   move, or with the foe statused too any move but the wall's heal. *)
let low_hp_breach policy state =
  let condition = Foe_condition.of_state policy state in
  match (condition.hp, Catch_policy.decide policy state) with
  | Foe_condition.Low, Use_move m
    when damaging policy state m
         || condition.status = Statused
            && not (Role_moves.wall_heal policy state m) ->
      Some
        (Printf.sprintf "move %d from slot %d with %s" m state.active_slot
           (Foe_condition.describe condition))
  | _ -> None

let medicine_policy =
  { latios_policy with medicines = [ "Full Restore"; "Max Potion" ] }

(* Every read over a grid of who is out, both HP bars, status, balls thrown
   and fainted slots, for two policies. *)
let test_low_hp_never_attacks _ =
  let low policy =
    List.filter
      (fun state -> (Foe_condition.of_state policy state).hp = Low)
      grid
  in
  assert_that
    (List.length (low latios_policy))
    (gt
       (module struct
         include Int

         let show = string_of_int
       end)
       100);
  List.iter
    (fun policy ->
      assert_that
        (List.filter_map (low_hp_breach policy) (low policy))
        (equal_to ~msg:"no damaging move at low HP"
           ~printer:[%show: string list] []))
    [ latios_policy; chipper_policy; medicine_policy ]

(* Console A, 2026-11-29: Latios paralysed at 1 HP. With Electrode out the
   catcher throws; with Venusaur hurt, Synthesis is the one move left. *)
let test_paralysed_one_hp _ =
  assert_that
    (Catch_policy.decide latios_policy
       (read ~active_slot:1 ~foe_hp:0.01 ~foe_status:(Some Paralyzed) ()))
    (is_command ~msg:"Electrode out: a ball" (Throw_ball "Luxury Ball"));
  assert_that
    (Catch_policy.decide latios_policy
       (read ~active_hp:0.3 ~foe_hp:0.01 ~foe_status:(Some Paralyzed) ()))
    (is_command ~msg:"Venusaur hurt: Synthesis" (Use_move 1))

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
  assert_that
    (decide ~active_slot:1 ~foe_status:(Some Healthy) ())
    (is_command ~msg:"Thunder Wave at full HP" (Use_move 2));
  assert_that
    (decide ~active_slot:1 ~foe_status:(Some Paralyzed) ())
    (is_command ~msg:"then Venusaur" (Switch_to 2));
  assert_that
    (decide ~setup:2 ~active_slot:2 ~foe_status:(Some Paralyzed) ())
    (is_command ~msg:"then False Swipe after setup" (Use_move 2))

(* Latios paralysed at 1 HP, Venusaur out: at half HP or less a Full
   Restore, then a Max Potion, then Synthesis once none is left; above half,
   with medicine left, no Synthesis. *)
let test_medicine_heals _ =
  let decide ?(left = [ ("Full Restore", 1); ("Max Potion", 2) ]) ~active_hp ()
      =
    Catch_policy.decide medicine_policy
      {
        (read ~active_hp ~foe_hp:0.01 ~foe_status:(Some Paralyzed) ()) with
        medicines_left = left;
      }
  in
  assert_that (decide ~active_hp:0.5 ())
    (is_command ~msg:"half HP: Full Restore" (Use_medicine "Full Restore"));
  assert_that
    (decide ~left:[ ("Max Potion", 2) ] ~active_hp:0.3 ())
    (is_command ~msg:"Full Restore gone: Max Potion" (Use_medicine "Max Potion"));
  assert_that
    (decide ~left:[] ~active_hp:0.3 ())
    (is_command ~msg:"medicine gone: Synthesis" (Use_move 1));
  assert_that
    (decide ~active_hp:0.52 ())
    (is_command ~msg:"above half, medicine left: a ball"
       (Throw_ball "Luxury Ball"));
  assert_that
    (Catch_policy.decide latios_policy
       (read ~active_hp:0.52 ~foe_hp:0.01 ~foe_status:(Some Paralyzed) ()))
    (is_command ~msg:"no medicine configured: Synthesis at 52%" (Use_move 1))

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
      execute = (fun _ -> Ok Catch_runner.Done);
      send_in =
        (fun slot ->
          sent := slot :: !sent;
          Ok ());
    }
  in
  ignore
    (Catch_runner.run ~fainted:[ 2 ] steps latios_policy : Catch_runner.outcome);
  assert_that !sent
    (equal_to ~msg:"Electrode's slot 1 fainted, Venusaur's 2 too: slot 3"
       ~printer:[%show: int list] [ 3 ])

(* battle-catch-testing-13 (2026-11-29): Venusaur's Synthesis (1) at 0/5.
   Once the game refused it, the wall at low HP takes a Bag heal, or medicine
   when the Bag holds some; Thunder Wave (Electrode's 2) out brings Sleep
   Powder; False Swipe out with the foe above the target pauses. *)
let test_moves_out _ =
  let synthesis_out = [ (2, 1) ] in
  let decide ?(policy = latios_policy) ?(left = []) ?(active_slot = 2)
      ?(active_hp = 0.3) ?(foe_hp = 0.01) ?(foe_status = Some Paralyzed)
      ?(setup_done = 0) moves_out =
    Catch_policy.decide policy
      {
        (read ~active_slot ~active_hp ~foe_hp ~foe_status ()) with
        medicines_left = left;
        moves_out;
        setup_uses_done = setup_done;
      }
  in
  assert_that (decide []) (is_command ~msg:"Synthesis with PP" (Use_move 1));
  assert_that (decide synthesis_out)
    (is_command ~msg:"Synthesis out: a Bag heal" Heal_active);
  assert_that
    (decide ~policy:medicine_policy ~left:[ ("Max Potion", 1) ] synthesis_out)
    (is_command ~msg:"Synthesis out, medicine held" (Use_medicine "Max Potion"));
  assert_that
    (decide ~active_slot:1 ~active_hp:1.0 ~foe_hp:1.0 ~foe_status:(Some Healthy)
       [ (1, 2) ])
    (is_command ~msg:"Thunder Wave out: to Venusaur's Sleep Powder"
       (Switch_to 2));
  assert_that
    (decide ~active_hp:1.0 ~foe_hp:1.0 ~setup_done:2 [ (2, 2) ])
    (is_command ~msg:"False Swipe out, foe at full HP: a ball"
       (Throw_ball "Luxury Ball"))

(* The runner keeps a refused move out and decides again: no turn used. *)
let test_refused_move_runner _ =
  let menu = read ~active_hp:0.3 ~foe_hp:0.01 ~foe_status:(Some Paralyzed) () in
  let events =
    Queue.of_seq
      (List.to_seq [ Catch_runner.Action_menu menu; Action_menu menu ])
  in
  let executed = ref [] in
  let steps : Catch_runner.game_steps =
    {
      next_event =
        (fun () ->
          Ok
            (Option.value ~default:(Catch_runner.Unexpected "end")
               (Queue.take_opt events)));
      execute =
        (fun cmd ->
          executed := cmd :: !executed;
          match cmd with
          | Use_move 1 -> Ok Catch_runner.Move_refused
          | _ -> Ok Catch_runner.Done);
      send_in = (fun _ -> Ok ());
    }
  in
  let outcome = Catch_runner.run steps latios_policy in
  assert_that (List.rev !executed)
    (equal_to ~msg:"Synthesis refused, then a Bag heal"
       ~printer:(fun cs -> String.concat ", " (List.map describe_command cs))
       [ Use_move 1; Heal_active ]);
  match outcome with
  | Paused { summary; _ } ->
      assert_that summary.turns
        (equal_to ~msg:"the refused move used no turn" ~printer:string_of_int 1)
  | _ -> assert_failure "expected a pause at the script's end"

let () =
  run_test_tt_main
    ("foe_condition"
    >::: [
           "condition_table" >:: test_condition_table;
           "allowed_commands" >:: test_allowed_commands;
           "low_hp_never_attacks" >:: test_low_hp_never_attacks;
           "paralysed_one_hp" >:: test_paralysed_one_hp;
           "status_first_opening" >:: test_status_first_opening;
           "restart_with_fainted" >:: test_restart_with_fainted;
           "medicine_heals" >:: test_medicine_heals;
           "moves_out" >:: test_moves_out;
           "refused_move_runner" >:: test_refused_move_runner;
         ])

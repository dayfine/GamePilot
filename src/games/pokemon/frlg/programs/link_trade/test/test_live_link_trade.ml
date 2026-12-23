(* The live steps on two simulated consoles ({!Link_sim}): real frames of the
   console session of 2026-12-20, moved on by the steps' presses. *)

open OUnit2
open Matchers
module TC = Frlg_readers.Trade_center
module LT = Frlg_link_trade.Link_trade
module TP = Frlg_link_trade.Trade_plan
module Live = Frlg_link_trade.Live_link_trade
module Multi_console_run = Live_run.Multi_console_run
module Daemon_process = Live_run.Daemon_process

let unwrap_ok = function
  | Ok v -> v
  | Error e -> assert_failure ("unexpected Error: " ^ e)

let fast_config =
  {
    Live.default_config with
    hold_ms = 10;
    walk_gap_ms = 10;
    sit_timeout_ms = 200;
    menu_gap_ms = 10;
    text_gap_ms = 10;
    poll_ms = 64;
  }

let test_grid_navigation _ =
  let next current target_slot =
    Live.next_cursor_button ~current ~target_slot
  in
  assert_that (next (TC.Slot 1) 1) (equal_to None);
  assert_that (next (TC.Slot 1) 4) (equal_to (Some Wire.Right));
  assert_that (next (TC.Slot 2) 4) (equal_to (Some Wire.Down));
  assert_that (next (TC.Slot 6) 3) (equal_to (Some Wire.Left));
  assert_that (next (TC.Slot 5) 3) (equal_to (Some Wire.Up));
  assert_that (next TC.Cancel 1) (equal_to (Some Wire.Up))

let temp_dir () =
  let path = Filename.temp_file "live_link_trade_" "" in
  Sys.remove path;
  path

let slot_cfg slot : Multi_console_run.slot_config =
  Multi_console_run.make_slot_config ~slot ~role:slot
    ~target:(Daemon_process.dry_run (Daemon_process.Replay ""))
    ()

let runner_steps ~left ~right : int Multi_console_run.runner_steps =
  let next_pid = ref 200 in
  {
    start_daemon =
      (fun ~slot:_ ~paths ->
        incr next_pid;
        Ok
          {
            Daemon_process.pid = !next_pid;
            out_file = paths.out_file;
            port = 49000 + !next_pid;
            watch_port = None;
            claim = None;
          });
    stop_daemon = (fun _ -> ());
    run_session =
      (fun ~scope:_ ~slot body ->
        Link_sim.run
          (if slot.config.slot = LT.left_slot then left else right)
          body);
  }

let timeouts =
  { LT.desk_s = 30.0; offer_s = 30.0; trade_s = 30.0; exit_s = 30.0 }

let run_plan options ~left ~right =
  let plan = unwrap_ok (TP.of_raw_options options) in
  let steps = runner_steps ~left ~right in
  Multi_console_run.with_run ~steps ~dir:(temp_dir ())
    ~slots:[ slot_cfg LT.left_slot; slot_cfg LT.right_slot ]
    (fun ctx ->
      Live.run_on_consoles ~config:fast_config ~timeouts ~lease_interval_s:0.01
        ~steps ctx plan)

(* Desk to 2F on both: the left leads and walks out, the right joins. *)
let test_two_trades_desk_to_upstairs _ =
  let left = Link_sim.make ~role:LT.Left ~evolve:false () in
  let right = Link_sim.make ~role:LT.Right ~evolve:true () in
  let summary = unwrap_ok (run_plan [ ("pairs", "1:1,6:2") ] ~left ~right) in
  assert_that summary.trades_completed (equal_to ~printer:string_of_int 2);
  assert_that (List.rev left.offered) (equal_to [ 1; 6 ]);
  assert_that (List.rev right.offered) (equal_to [ 1; 2 ]);
  assert_that right.evo_b_pressed (equal_to false);
  assert_that left.phase (equal_to Link_sim.Upstairs);
  assert_that right.phase (equal_to Link_sim.Upstairs)

(* Left slots 2 to 6 through the right's slot 1, closing the cycle. *)
let test_cyclic_chain _ =
  let left = Link_sim.make ~role:LT.Left ~evolve:false () in
  let right = Link_sim.make ~role:LT.Right ~evolve:true () in
  let summary =
    unwrap_ok
      (run_plan
         [
           ("touch_trade", "true");
           ("slots", "2,3,4,5,6");
           ("receiver_slot", "1");
         ]
         ~left ~right)
  in
  assert_that summary.trades_completed (equal_to ~printer:string_of_int 6);
  assert_that (List.rev left.offered) (equal_to [ 2; 3; 4; 5; 6; 2 ])

(* The chain of 2026-12-20: left slots 1 to 6 through the right's slot 1,
   open: the right keeps the 6th, the left the right's slot 1. *)
let test_open_chain _ =
  let left = Link_sim.make ~role:LT.Left ~evolve:true () in
  let right = Link_sim.make ~role:LT.Right ~evolve:true () in
  let summary =
    unwrap_ok
      (run_plan
         [
           ("touch_trade", "true");
           ("slots", "1,2,3,4,5,6");
           ("receiver_slot", "1");
           ("close_cycle", "false");
         ]
         ~left ~right)
  in
  assert_that summary.trades_completed (equal_to ~printer:string_of_int 6);
  assert_that (List.rev left.offered) (equal_to [ 1; 2; 3; 4; 5; 6 ]);
  assert_that (List.rev right.offered) (equal_to [ 1; 1; 1; 1; 1; 1 ])

let sits ?(role = LT.Left) drops =
  let sim = Link_sim.make ~drops ~role ~evolve:false () in
  sim.phase <- Link_sim.Room (Link_sim.door_tile role);
  Link_sim.run sim (fun () ->
      (Live.live_game_steps ~config:fast_config ~role ()).seat_at_table ())

(* The room dropped the first presses as it faded in, and both players stood
   below the table: whichever one or two presses are lost, both
   sit. *)
let test_sits_with_dropped_presses _ =
  List.iter
    (fun role ->
      List.iter
        (fun drops -> assert_that (sits ~role drops) (equal_to (Ok ())))
        [ []; [ 0 ]; [ 0; 1 ]; [ 0; 1; 2 ]; [ 5 ]; [ 6 ]; [ 5; 6 ]; [ 0; 5 ] ])
    [ LT.Left; LT.Right ]

let test_never_on_the_chair _ =
  assert_that
    (sits (List.init 40 Fun.id))
    (equal_to (Error "seat_at_table: not on the chair"))

let cancels ~partner_party slot =
  let sim = Link_sim.make ~partner_party ~role:LT.Right ~evolve:false () in
  sim.phase <- Link_sim.Table (Some (Frlg_readers.Trade_center.Slot slot));
  let steps = Live.live_game_steps ~config:fast_config ~role:LT.Right () in
  Link_sim.run sim (fun () -> steps.exit_trade_table ())

(* The partner list's left column loops over its three rows without CANCEL, so
   the way there must hold from any slot for every size of partner party. *)
let test_cancel_for_every_partner_party _ =
  List.iter
    (fun partner_party ->
      List.iter
        (fun slot ->
          assert_that (cancels ~partner_party slot) (equal_to (Ok ())))
        [ 1; 2; 3; 4; 5; 6 ])
    [ 1; 2; 3; 4; 5; 6 ]

let test_disallow_evolution_presses_b _ =
  let sim = Link_sim.make ~role:LT.Right ~evolve:true () in
  sim.phase <- Link_sim.Anim (1, Link_sim.anim_frames true);
  let _ =
    unwrap_ok
      (Link_sim.run sim (fun () ->
           let steps =
             Live.live_game_steps ~config:fast_config ~role:LT.Right ()
           in
           steps.wait_trade_and_evolution ~allow_evolution:false))
  in
  assert_that sim.evo_b_pressed (equal_to true)

let test_rejects_wrong_slot_names _ =
  let plan = unwrap_ok (TP.of_raw_options [ ("pairs", "1:1") ]) in
  let steps =
    runner_steps
      ~left:(Link_sim.make ~role:LT.Left ~evolve:false ())
      ~right:(Link_sim.make ~role:LT.Right ~evolve:false ())
  in
  let res =
    Multi_console_run.with_run ~steps ~dir:(temp_dir ())
      ~slots:[ slot_cfg "host"; slot_cfg "joiner" ]
      (fun ctx -> Live.run_on_consoles ~config:fast_config ~steps ctx plan)
  in
  assert_that res (is_error_and_holds (contains_substring "requires slots"))

let () =
  run_test_tt_main
    ("Live_link_trade"
    >::: [
           "grid_navigation" >:: test_grid_navigation;
           "two_trades_desk_to_upstairs" >:: test_two_trades_desk_to_upstairs;
           "cyclic_chain" >:: test_cyclic_chain;
           "open_chain" >:: test_open_chain;
           "sits_with_dropped_presses" >:: test_sits_with_dropped_presses;
           "never_on_the_chair" >:: test_never_on_the_chair;
           "cancel_for_every_partner_party"
           >:: test_cancel_for_every_partner_party;
           "disallow_evolution_presses_b" >:: test_disallow_evolution_presses_b;
           "rejects_wrong_slot_names" >:: test_rejects_wrong_slot_names;
         ])

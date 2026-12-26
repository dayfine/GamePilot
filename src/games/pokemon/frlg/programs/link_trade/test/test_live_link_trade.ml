(* The live steps on two simulated consoles ({!Link_sim}): real frames of the
   console session of 2026-12-20, moved on by the steps' presses. *)

open OUnit2
open Matchers
module TC = Frlg_readers.Trade_center
module LT = Frlg_link_trade.Link_trade
module TP = Frlg_link_trade.Trade_plan
module Live = Frlg_link_trade.Live_link_trade
module Console = Frlg_link_trade.Link_trade_console
module Setup = Frlg_link_trade.Link_trade_setup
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
    door_timeout_ms = 200;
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

let run_plan ?report options ~left ~right =
  let plan = unwrap_ok (TP.of_raw_options options) in
  let steps = runner_steps ~left ~right in
  Multi_console_run.with_run ~steps ~dir:(temp_dir ())
    ~slots:[ slot_cfg LT.left_slot; slot_cfg LT.right_slot ]
    (fun ctx ->
      Live.run_on_consoles ~config:fast_config ~timeouts ~lease_interval_s:0.01
        ?report ~steps ctx plan)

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

(* The leave question open on NO: UP to YES before A. *)
let test_leaves_from_no _ =
  let left = Link_sim.make ~leave_on_no:true ~role:LT.Left ~evolve:false () in
  let right = Link_sim.make ~role:LT.Right ~evolve:false () in
  let _ = unwrap_ok (run_plan [ ("pairs", "1:1") ] ~left ~right) in
  assert_that left.phase (equal_to Link_sim.Upstairs)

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

(* Left slots 1 to 6 through the right's slot 1, the cycle left open: the right keeps the 6th, the left the right's slot 1. *)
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

let refused ?slot_options options =
  Console.run
    (Setup.make ?slot_options ~daemon:"no-daemon" ~runs_dir:"no-runs"
       ~console_ids:[] ~options ())

(* A bad command line ends the run before consoles.json is read. *)
let test_refused_before_consoles _ =
  let refuses ?slot_options options why =
    assert_that (refused ?slot_options options) (equal_to (Error why))
  in
  let desk = [ ("stop_at", "desk") ] in
  refuses
    [ ("slots", "4,5,6,3"); ("close_cycle", "false") ]
    "slots requires touch_trade=true (use pairs for straight swaps)";
  refuses
    [ ("pairs", "1:1"); ("touch_trade", "true"); ("close_cycle", "false") ]
    "close_cycle=false requires slots";
  refuses desk
    "start=door needs a town for left (--slot-options left:town=TOWN)";
  refuses desk
    ~slot_options:[ ("0", [ ("town", "four_island") ]) ]
    "start=door needs a town for right (--slot-options right:town=TOWN)";
  refuses desk
    ~slot_options:[ ("middle", [ ("town", "cerulean") ]) ]
    "--slot-options middle: no such slot (left, right, 0, 1)";
  refuses desk
    ~slot_options:[ ("left", [ ("start", "desk") ]) ]
    "--slot-options left:start: only town is per console";
  assert_that
    (refused (("town", "nowhere") :: desk))
    (is_error_and_holds (contains_substring "nowhere"))

let sits ?(role = LT.Left) drops =
  let sim = Link_sim.make ~drops ~role ~evolve:false () in
  sim.phase <- Link_sim.Room (Link_sim.door_tile role);
  Link_sim.run sim (fun () ->
      (Live.live_game_steps ~config:fast_config ~role ()).seat_at_table ())

(* The room drops presses while it fades in: whichever one or two are lost,
   both players sit. *)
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

let leaves drops =
  let sim = Link_sim.make ~drops ~role:LT.Left ~evolve:false () in
  sim.phase <- Link_sim.after_trades sim;
  Link_sim.run sim (fun () ->
      (Live.live_game_steps ~config:fast_config ~role:LT.Left ())
        .leave_trade_center ())

(* The walk to the door loses presses now and then: whichever one or two are
   lost, the leading player still gets out. *)
let test_leaves_with_dropped_presses _ =
  assert_that
    (List.map leaves
       [ []; [ 0 ]; [ 1 ]; [ 2 ]; [ 3 ]; [ 4 ]; [ 0; 1 ]; [ 2; 3 ]; [ 3; 4 ] ])
    (each (equal_to (Ok ())))

let test_never_at_the_door _ =
  assert_that
    (leaves (List.init 40 Fun.id))
    (equal_to (Error "leave_trade_center: not at the door"))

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

module Report = Frlg_link_trade.Trade_report

let states (sim : Link_sim.t) =
  match sim.plans with
  | [] -> []
  | (plan : Wire.Watch.plan) :: _ ->
      List.map
        (fun (e : Wire.Watch.plan_event) -> (e.id, e.state, e.detail))
        plan.events

let report_of ~trades log =
  Report.make ~log ~slots:LT.roles
    (Report.step_ids ~stop_at_desk:false ~save_at_desk:false ~trades)

(* Each console's page: every step of the trades done, and the trades' lines
   both on the page and in the run's log. *)
let test_report_shows_trades _ =
  let left = Link_sim.make ~role:LT.Left ~evolve:false () in
  let right = Link_sim.make ~role:LT.Right ~evolve:true () in
  let report = report_of ~trades:1 ignore in
  let _ = unwrap_ok (run_plan ~report [ ("pairs", "3:1") ] ~left ~right) in
  let done_ id = (id, Wire.Watch.Done, "") in
  let pending id = (id, Wire.Watch.Pending, "") in
  let expected =
    List.map pending [ "up"; "desk" ]
    @ List.map done_ [ "link"; "seat"; "trade_1"; "stand_up"; "leave" ]
    @ List.map pending [ "door"; "save" ]
  in
  assert_that (states left) (equal_to expected);
  assert_that (states right) (equal_to expected);
  assert_that
    (List.mem "[left] [Trade] 1: party slot 3" left.logged)
    (equal_to true);
  assert_that (List.mem "[right] [Trade] 1: done" right.logged) (equal_to true);
  assert_that (Report.failure report) (equal_to None)

let test_report_shows_the_failure _ =
  let sim = Link_sim.make ~role:LT.Right ~evolve:false () in
  let lines = ref [] in
  let report = report_of ~trades:1 (fun l -> lines := l :: !lines) in
  let result =
    Link_sim.run sim (fun () ->
        Report.step report ~slot:"right" "seat" (fun () -> Error "timed out"))
  in
  assert_that result (equal_to (Error "timed out"));
  assert_that (Report.failure report) (equal_to (Some ("right", "seat")));
  assert_that
    (List.mem ("seat", Wire.Watch.Failed, "timed out") (states sim))
    (equal_to true);
  assert_that (List.hd !lines)
    (equal_to "[right] [Step] seat failed: timed out")

module Record = Frlg_link_trade.Trade_record

let info : Run_record.info =
  {
    kind = Program;
    program = [];
    from_id = "";
    to_id = "";
    backend = "switch";
    options = [];
  }

let read path = In_channel.with_open_bin path In_channel.input_all

(* A failed run's row, folder name and "[Run] <folder>: ..." line are what the
   console gate reads the result from. *)
let test_record_keeps_the_failure ctxt =
  let runs_dir = bracket_tmpdir ctxt in
  let lines = ref [] in
  let record =
    unwrap_ok
      (Record.start ~runs_dir
         ~log:(fun l -> lines := l :: !lines)
         info [ "up"; "seat" ])
  in
  let sim = Link_sim.make ~role:LT.Right ~evolve:false () in
  let result =
    Link_sim.run sim (fun () ->
        Report.step (Record.report record) ~slot:"right" "seat" (fun () ->
            Error "timed out"))
  in
  let dir = Record.dir record in
  assert_that (Record.finish record result) (equal_to (Error "timed out"));
  let line = Printf.sprintf "[Run] %s: FAIL at seat: timed out" dir in
  assert_that (List.mem line !lines) (equal_to true);
  assert_that
    (List.mem line
       (String.split_on_char '\n' (read (Filename.concat dir "story.log"))))
    (equal_to true);
  let row =
    read (Filename.concat runs_dir "RESULTS.tsv")
    |> String.split_on_char '\n' |> Fun.flip List.nth 1
    |> String.split_on_char '\t' |> List.tl
  in
  assert_that row
    (equal_to
       [
         Filename.basename dir;
         "link-trade";
         "testing";
         "fail";
         "seat";
         "timed out";
       ])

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
           "leaves_from_no" >:: test_leaves_from_no;
           "leaves_with_dropped_presses" >:: test_leaves_with_dropped_presses;
           "never_at_the_door" >:: test_never_at_the_door;
           "cyclic_chain" >:: test_cyclic_chain;
           "open_chain" >:: test_open_chain;
           "refused_before_consoles" >:: test_refused_before_consoles;
           "sits_with_dropped_presses" >:: test_sits_with_dropped_presses;
           "never_on_the_chair" >:: test_never_on_the_chair;
           "report_shows_trades" >:: test_report_shows_trades;
           "cancel_for_every_partner_party"
           >:: test_cancel_for_every_partner_party;
           "record_keeps_the_failure" >:: test_record_keeps_the_failure;
           "report_shows_the_failure" >:: test_report_shows_the_failure;
           "disallow_evolution_presses_b" >:: test_disallow_evolution_presses_b;
           "rejects_wrong_slot_names" >:: test_rejects_wrong_slot_names;
         ])

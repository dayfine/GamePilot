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
  let evolved =
    unwrap_ok
      (Link_sim.run sim (fun () ->
           let steps =
             Live.live_game_steps ~config:fast_config ~role:LT.Right ()
           in
           steps.wait_trade_and_evolution ~allow_evolution:false))
  in
  assert_that evolved (equal_to ~printer:string_of_bool false);
  assert_that sim.evo_b_pressed (equal_to ~printer:string_of_bool true)

let test_allow_evolution_reports_evolved _ =
  let sim = Link_sim.make ~role:LT.Right ~evolve:true () in
  sim.phase <- Link_sim.Anim (1, Link_sim.anim_frames true);
  let evolved =
    unwrap_ok
      (Link_sim.run sim (fun () ->
           let steps =
             Live.live_game_steps ~config:fast_config ~role:LT.Right ()
           in
           steps.wait_trade_and_evolution ~allow_evolution:true))
  in
  assert_that evolved (equal_to ~printer:string_of_bool true);
  assert_that sim.evo_b_pressed (equal_to ~printer:string_of_bool false)

let show_buttons bs =
  "["
  ^ String.concat "; "
      (List.map
         (function
           | Wire.A -> "A"
           | B -> "B"
           | Up -> "Up"
           | Down -> "Down"
           | Left -> "Left"
           | Right -> "Right"
           | _ -> "?")
         bs)
  ^ "]"

(* Fake Effects handler feeding scripted probe frames on a simulated clock. *)
let run_scripted_frames ~step_ms ~frames ~on_submit f =
  let seq = ref 0 in
  let t_ms = ref 0. in
  let leases = ref 0 in
  let remaining = ref frames in
  let next_probes () =
    match !remaining with
    | p :: (_ :: _ as tl) ->
        remaining := tl;
        p
    | [ p ] -> p
    | [] -> []
  in
  let current () : Effects.measurements =
    let probes = match !remaining with p :: _ -> p | [] -> [] in
    { seq = !seq; t_ms = !t_ms; probes }
  in
  let res =
    Effect.Deep.match_with f ()
      {
        retc = Fun.id;
        exnc = raise;
        effc =
          (fun (type a) (eff : a Effect.t) ->
            let answer (v : a) =
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k v)
            in
            match eff with
            | Effects.Now -> answer !t_ms
            | Effects.Read -> answer (Some (current ()))
            | Effects.Renew_lease _ ->
                incr leases;
                answer ()
            | Effects.Submit cmds ->
                let btns =
                  List.concat_map
                    (function
                      | Wire.Press { buttons; _ } -> buttons | Wire.Wait _ -> [])
                    cmds
                in
                on_submit !t_ms btns;
                incr seq;
                t_ms := !t_ms +. 100.;
                answer
                  {
                    Wire.batch_id = string_of_int !seq;
                    seq = !seq;
                    t_ms = !t_ms;
                  }
            | Effects.Await (pred, _timeout_ms) ->
                let probes = next_probes () in
                incr seq;
                t_ms := !t_ms +. step_ms;
                let m : Effects.measurements =
                  { seq = !seq; t_ms = !t_ms; probes }
                in
                answer (if pred m then Effects.Holds m else Effects.Timeout)
            | _ -> None);
      }
  in
  (res, !leases)

(* Repeated frames on "Delete a move?" must retry B and never toggle to A; once
   the box closes and reopens on "Stop learning?", it moves to YES if needed and
   retries A, then resets cleanly for a second move. *)
let test_move_learn_repeated_frames _ =
  let f_evo =
    Link_sim.frame "trade-center/evolution__evolution-a-evolving.png"
  in
  let f_yes = Link_sim.frame "cable-club/other__trade-yes-no-a.png" in
  let f_no = Link_sim.frame "cable-club/other__terminate-on-no-b.jpg" in
  let f_gap = Link_sim.frame "trade-center/dialog__dialog-b-please-wait.png" in
  let f_table = Link_sim.table_on 1 in
  let cfg = { Live.default_config with text_gap_ms = 900; hold_ms = 100 } in
  let prompt_presses = ref [] in
  let last_prompt_t = ref neg_infinity in
  let too_fast = ref false in
  let frames =
    [
      f_evo;
      (* Prompt 1: repeated across 7 frames (3 B presses, never A). *)
      f_yes;
      f_yes;
      f_yes;
      f_yes;
      f_yes;
      f_yes;
      f_yes;
      (* Box closes while "Stop trying to teach?" prints. *)
      f_gap;
      (* Prompt 2 opens on NO, then moves to YES and repeats across 6 frames. *)
      f_no;
      f_no;
      f_yes;
      f_yes;
      f_yes;
      f_yes;
      f_yes;
      f_yes;
      (* Box closes, second move offered: Prompt 1 then gap then Prompt 2. *)
      f_gap;
      f_yes;
      f_yes;
      f_gap;
      f_yes;
      f_yes;
      f_table;
    ]
  in
  let in_prompt = ref false in
  let res, _ =
    run_scripted_frames ~step_ms:400. ~frames
      ~on_submit:(fun now btns ->
        if !in_prompt then (
          if now -. !last_prompt_t < float_of_int cfg.text_gap_ms then
            too_fast := true;
          last_prompt_t := now;
          prompt_presses := btns @ !prompt_presses)
        else in_prompt := true)
      (fun () ->
        Frlg_link_trade.Trade_screen_steps.wait_trade cfg ~allow_evolution:true)
  in
  assert_that res (equal_to (Ok true));
  assert_that !too_fast (equal_to ~printer:string_of_bool false);
  assert_that (List.rev !prompt_presses)
    (equal_to ~printer:show_buttons
       [ Wire.B; Wire.B; Wire.B; Wire.Up; Wire.A; Wire.A; Wire.B; Wire.A ])

(* Streaming frames never hit Effects.Timeout; poll must still renew the lease
   periodically so waits longer than the 60 s lease TTL do not expire. *)
let test_poll_renews_lease_on_streaming_frames _ =
  let frames = List.init 15 (fun _ -> []) in
  let seen = ref 0 in
  let res, leases =
    run_scripted_frames ~step_ms:5_000. ~frames
      ~on_submit:(fun _ _ -> ())
      (fun () ->
        Frlg_link_trade.Link_input.poll Live.default_config ~timeout_ms:90_000
          ~label:"long_wait" (fun _ ->
            incr seen;
            if !seen >= 14 then Frlg_link_trade.Link_input.Done ()
            else Frlg_link_trade.Link_input.Continue))
  in
  assert_that res (equal_to (Ok ()));
  assert_that leases (ge (module Int_ord) 3)

let test_default_timeouts_exceed_local_polls _ =
  let cfg = Live.default_config in
  let t = LT.default_timeouts in
  let to_s ms = float_of_int ms /. 1000. in
  assert_that t.trade_s (gt (module Float_ord) (to_s cfg.trade_timeout_ms));
  assert_that t.desk_s
    (gt (module Float_ord) (to_s (cfg.desk_timeout_ms + cfg.screen_timeout_ms)));
  assert_that t.offer_s
    (gt (module Float_ord) (to_s (2 * cfg.screen_timeout_ms)));
  assert_that t.exit_s
    (gt
       (module Float_ord)
       (to_s ((2 * cfg.screen_timeout_ms) + cfg.leave_timeout_ms)))

let last_run_failed (sim : Link_sim.t) =
  match sim.runs with
  | (r : Wire.Watch_run.t) :: _ ->
      r.fails = 1
      && List.exists
           (fun (c : Wire.Watch_run.checkpoint) ->
             c.state = Wire.Watch_run.Failed)
           r.checkpoints
  | [] -> false

(* A barrier timeout records the failing step on Trade_report, calls
   Watch_report.end_run ~passed:false on the failing console, and writes that
   step (not "run") to Trade_record. *)
let test_barrier_failure_reported_and_recorded ctxt =
  let runs_dir = bracket_tmpdir ctxt in
  let record =
    unwrap_ok
      (Record.start ~runs_dir ~log:ignore info
         (Report.step_ids ~stop_at_desk:false ~save_at_desk:false ~trades:1))
  in
  let report = Record.report record in
  let left = Link_sim.make ~role:LT.Left ~evolve:false () in
  let right = Link_sim.make ~role:LT.Right ~evolve:false () in
  let plan = unwrap_ok (TP.of_raw_options [ ("pairs", "1:1") ]) in
  let base_steps = runner_steps ~left ~right in
  let steps =
    {
      base_steps with
      run_session =
        (fun ~scope ~slot body ->
          if slot.config.slot = LT.right_slot then (
            Thread.delay 0.15;
            Error "right stalled")
          else base_steps.run_session ~scope ~slot body);
    }
  in
  let short_timeouts = { timeouts with desk_s = 0.05 } in
  let outcome =
    Multi_console_run.with_run ~steps ~dir:(temp_dir ())
      ~slots:[ slot_cfg LT.left_slot; slot_cfg LT.right_slot ]
      (fun ctx ->
        Live.run_on_consoles ~config:fast_config ~timeouts:short_timeouts
          ~lease_interval_s:0.01 ~report ~steps ctx plan)
  in
  assert_that outcome
    (is_error_and_holds (contains_substring "desk_ready: barrier timed out"));
  assert_that (Report.failure report) (equal_to (Some ("left", "link")));
  assert_that
    (List.exists
       (fun (id, st, detail) ->
         id = "link" && st = Wire.Watch.Failed
         && String.starts_with ~prefix:"desk_ready: barrier timed out" detail)
       (states left))
    (equal_to ~printer:string_of_bool true);
  assert_that (last_run_failed left) (equal_to ~printer:string_of_bool true);
  let _ = Record.finish record (Result.map ignore outcome) in
  let row =
    read (Filename.concat runs_dir "RESULTS.tsv")
    |> String.split_on_char '\n' |> Fun.flip List.nth 1
    |> String.split_on_char '\t' |> List.tl
  in
  assert_that (List.nth row 3) (equal_to ~printer:Fun.id "fail");
  assert_that (List.nth row 4) (equal_to ~printer:Fun.id "link")

let test_fail_slot_preserves_prior_step_failure _ =
  let sim = Link_sim.make ~role:LT.Right ~evolve:false () in
  let report = report_of ~trades:1 ignore in
  let _ =
    Link_sim.run sim (fun () ->
        let res =
          Report.step report ~slot:"right" "seat" (fun () -> Error "step broke")
        in
        Report.fail_slot report ~slot:"right" "later barrier error";
        res)
  in
  assert_that (Report.failure report) (equal_to (Some ("right", "seat")));
  assert_that
    (List.mem ("seat", Wire.Watch.Failed, "step broke") (states sim))
    (equal_to ~printer:string_of_bool true);
  let failed_runs =
    List.filter (fun (r : Wire.Watch_run.t) -> r.fails = 1) sim.runs
  in
  assert_that (List.length failed_runs) (equal_to ~printer:string_of_int 1)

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
           "allow_evolution_reports_evolved"
           >:: test_allow_evolution_reports_evolved;
           "move_learn_repeated_frames" >:: test_move_learn_repeated_frames;
           "poll_renews_lease_on_streaming_frames"
           >:: test_poll_renews_lease_on_streaming_frames;
           "default_timeouts_exceed_local_polls"
           >:: test_default_timeouts_exceed_local_polls;
           "barrier_failure_reported_and_recorded"
           >:: test_barrier_failure_reported_and_recorded;
           "fail_slot_preserves_prior_step_failure"
           >:: test_fail_slot_preserves_prior_step_failure;
           "rejects_wrong_slot_names" >:: test_rejects_wrong_slot_names;
         ])

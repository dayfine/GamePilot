(* Multi_console_run: unified run folder layout, per-slot daemon lifecycle and
   reverse-order teardown, partial spawn rollback, and shared Scope.t
   cancellation across slots. *)

open OUnit2
open Matchers

let temp_dir () =
  let path = Filename.temp_file "multi_console_run_" "" in
  Sys.remove path;
  path

let slot_cfg slot role : Multi_console_run.slot_config =
  {
    slot;
    role;
    target = Daemon_process.dry_run (Daemon_process.Replay "");
    viewport = None;
    daemon_flags = [];
    watch = None;
    options = [];
  }

let fake_daemon ~pid ~port out_file : Daemon_process.t =
  { pid; out_file; port; watch_port = None; claim = None }

let fake_steps ?fail_slot started stopped () : _ Multi_console_run.runner_steps
    =
  let next_pid = ref 100 in
  {
    start_daemon =
      (fun ~slot ~paths ->
        if fail_slot = Some slot.slot then Error "simulated spawn failure"
        else (
          incr next_pid;
          let pid = !next_pid in
          started := slot.slot :: !started;
          Ok (fake_daemon ~pid ~port:(48000 + pid) paths.out_file)));
    stop_daemon = (fun d -> stopped := d.pid :: !stopped);
    run_session = (fun ~scope:_ ~slot:_ body -> body ());
  }

let test_unified_folder_layout_and_reverse_teardown _ =
  let dir = temp_dir () in
  let started = ref [] in
  let stopped = ref [] in
  let steps = fake_steps started stopped () in
  let slots = [ slot_cfg "left" "left"; slot_cfg "right" "right" ] in
  let res =
    Multi_console_run.with_run ~steps ~dir ~slots (fun ctx ->
        assert_that ctx.folder.coord_log
          (equal_to (Filename.concat dir "coord.jsonl"));
        assert_that (Sys.file_exists ctx.folder.coord_log) (equal_to true);
        let slot_dirs =
          List.map
            (fun (p : Multi_console_run.slot_paths) -> p.dir)
            ctx.folder.slots
        in
        List.iter
          (fun d -> assert_that (Sys.is_directory d) (equal_to true))
          slot_dirs;
        assert_that
          (List.map
             (fun (p : Multi_console_run.slot_paths) ->
               (Filename.basename p.wire_log, Filename.basename p.out_file))
             ctx.folder.slots)
          (equal_to
             [ ("wire.jsonl", "daemon.log"); ("wire.jsonl", "daemon.log") ]);
        Ok
          (List.map
             (fun (d : Multi_console_run.slot_daemon) -> d.daemon.pid)
             ctx.daemons))
  in
  match res with
  | Error e -> assert_failure e
  | Ok pids ->
      assert_that (List.rev !started) (equal_to [ "left"; "right" ]);
      (* Stopped in reverse order of startup. *)
      assert_that (List.rev !stopped) (equal_to (List.rev pids))

let test_partial_daemon_spawn_rolls_back _ =
  let dir = temp_dir () in
  let started = ref [] in
  let stopped = ref [] in
  let steps = fake_steps ~fail_slot:"joiner-2" started stopped () in
  let slots =
    [
      slot_cfg "host" "host";
      slot_cfg "joiner-1" "joiner";
      slot_cfg "joiner-2" "joiner";
    ]
  in
  let res = Multi_console_run.with_run ~steps ~dir ~slots (fun _ -> Ok ()) in
  assert_that res (is_error_and_holds (contains_substring "joiner-2"));
  assert_that (List.rev !started) (equal_to [ "host"; "joiner-1" ]);
  (* Both already-started daemons stopped in reverse order (102 then 101). *)
  assert_that (List.rev !stopped) (equal_to [ 102; 101 ])

let test_fail_fast_propagates_cancellation_via_scope _ =
  let dir = temp_dir () in
  let started = ref [] in
  let stopped = ref [] in
  let steps = fake_steps started stopped () in
  let slots = [ slot_cfg "left" "left"; slot_cfg "right" "right" ] in
  let saw_stop = ref false in
  let res =
    Multi_console_run.with_run ~steps ~dir ~slots (fun ctx ->
        let outcomes =
          Multi_console_run.run_phase ~steps ctx ~policy:Multi_console.Fail_fast
            (fun ~scope ~slot ->
              if slot.config.slot = "left" then (
                Thread.delay 0.01;
                Error "left failed")
              else
                let stop = Multi_console.Scope.stop_requested scope in
                let deadline = Unix.gettimeofday () +. 2.0 in
                while (not (stop ())) && Unix.gettimeofday () < deadline do
                  Thread.delay 0.005
                done;
                saw_stop := stop ();
                if !saw_stop then Error "cancelled" else Ok ())
        in
        Ok outcomes)
  in
  match res with
  | Error e -> assert_failure e
  | Ok outcomes -> (
      assert_that !saw_stop (equal_to true);
      assert_that (List.length outcomes) (equal_to 2);
      match
        Multi_console.Coord_log.read_file (Filename.concat dir "coord.jsonl")
      with
      | Error e -> assert_failure ("coord.jsonl read failed: " ^ e)
      | Ok entries ->
          let has_cancel =
            List.exists
              (fun (e : Multi_console.Coord_log.entry) ->
                match e.event with Scope_cancel _ -> true | _ -> false)
              entries
          in
          assert_that has_cancel (equal_to true))

let test_request_stop_cancels_shared_scope _ =
  let dir = temp_dir () in
  let started = ref [] in
  let stopped = ref [] in
  let steps = fake_steps started stopped () in
  let slots = [ slot_cfg "left" "left"; slot_cfg "right" "right" ] in
  let res =
    Multi_console_run.with_run ~steps ~dir ~slots (fun ctx ->
        let stopper =
          Thread.create
            (fun () ->
              Thread.delay 0.02;
              Multi_console_run.request_stop ctx ~reason:"user stop")
            ()
        in
        let outcomes =
          Multi_console_run.run_phase ~steps ctx ~policy:Multi_console.Wait_all
            (fun ~scope ~slot:_ ->
              let stop = Multi_console.Scope.stop_requested scope in
              let deadline = Unix.gettimeofday () +. 2.0 in
              while (not (stop ())) && Unix.gettimeofday () < deadline do
                Thread.delay 0.005
              done;
              Ok (stop ()))
        in
        Thread.join stopper;
        Ok outcomes)
  in
  match res with
  | Error e -> assert_failure e
  | Ok outcomes ->
      let flags =
        List.map
          (fun (r : bool Multi_console.slot_result) -> r.outcome)
          outcomes
      in
      assert_that flags (equal_to [ Ok true; Ok true ])

let () =
  run_test_tt_main
    ("multi_console_run"
    >::: [
           "unified folder layout and reverse daemon teardown"
           >:: test_unified_folder_layout_and_reverse_teardown;
           "partial daemon spawn failure rolls back started daemons"
           >:: test_partial_daemon_spawn_rolls_back;
           "fail_fast propagates cancellation via Scope.stop_requested"
           >:: test_fail_fast_propagates_cancellation_via_scope;
           "request_stop cancels shared scope across all slots"
           >:: test_request_stop_cancels_shared_scope;
         ])

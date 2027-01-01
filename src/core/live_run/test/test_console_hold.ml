(* Console_hold: claim keys, per-run claim lifecycle (mGBA, sessions,
   unconfigured boards), and Switch watch-session attachment via Run_slot
   (live session, free console starting a session, busy slots, stop wiring, and
   inherited targets). All claims and slots use real files and OS locks under a
   temporary directory. *)

open OUnit2
open Matchers
module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let console_a : Console_config.console =
  {
    id = "console-a";
    name = "Console A";
    backend =
      Switch
        {
          serial = Some "/dev/cu.board-a";
          capture = "0";
          capture_fourcc = None;
        };
    watch_port = Some 47911;
  }

let mgba : Console_config.console =
  {
    id = "mgba";
    name = "mGBA";
    backend = Mgba { port = 47810 };
    watch_port = None;
  }

let consoles = [ console_a; mgba ]

let switch ?(capture = "0") ?fourcc serial : Daemon_process.backend =
  Switch { serial; frames = Capture { device = capture; fourcc } }

let test_backend_of_console_propagates_fourcc _ =
  let with_fourcc : Console_config.console =
    {
      console_a with
      backend =
        Switch
          {
            serial = Some "/dev/cu.board-a";
            capture = "/dev/video0";
            capture_fourcc = Some "YUYV";
          };
    }
  in
  assert_that
    (Console_hold.backend_of_console with_fourcc)
    (equal_to
       (Daemon_process.Switch
          {
            serial = Some "/dev/cu.board-a";
            frames = Capture { device = "/dev/video0"; fourcc = Some "YUYV" };
          }));
  assert_that
    (Console_hold.backend_of_console console_a)
    (equal_to
       (Daemon_process.Switch
          {
            serial = Some "/dev/cu.board-a";
            frames = Capture { device = "0"; fourcc = None };
          }))

let board_a = switch (Some "/dev/cu.board-a")
let mgba_backend : Daemon_process.backend = Mgba { port = 47810 }

let temp_root () =
  let root = Filename.temp_file "console_hold_" "" in
  Sys.remove root;
  root

let session_daemon ?(port = 47950) ?daemon_mtime () : R.daemon =
  {
    pid = 1;
    port;
    watch_port = Some 47911;
    watch_token = Some "tok";
    log_dir = "/tmp";
    daemon_mtime;
  }

let hold_session ?(id = "manual-1") ?(port = 47950) ?daemon_mtime root =
  match Claim.take ~root "console-a" ~kind:R.Session ~id ~owner:"session" with
  | Error e -> failwith ("session take failed: " ^ e)
  | Ok held ->
      ignore
        (Claim.set_daemon held (Some (session_daemon ~port ?daemon_mtime ())));
      held

let test_configured_switch _ =
  assert_that
    (Console_hold.key consoles (switch ~capture:"1" (Some "/dev/cu.board-a")))
    (is_some_and (equal_to "console-a"))

let test_unconfigured_board _ =
  assert_that
    (Console_hold.key consoles (switch (Some "/dev/cu.board-b")))
    (is_some_and (equal_to (Claim.key_of_serial "/dev/cu.board-b")))

let test_configured_mgba _ =
  assert_that
    (Console_hold.key consoles mgba_backend)
    (is_some_and (equal_to "mgba"))

let test_unconfigured_mgba _ =
  assert_that
    (Console_hold.key consoles (Mgba { port = 47811 }))
    (is_some_and (equal_to "mgba-47811"))

let test_dry_run_key _ =
  assert_that (Console_hold.key consoles (switch None)) is_none

let test_console_id_configured _ =
  assert_that
    (Console_hold.console_id consoles board_a)
    (is_some_and (equal_to "console-a"))

let test_console_id_unconfigured _ =
  assert_that
    (Console_hold.console_id consoles (switch (Some "/dev/cu.board-b")))
    is_none

let test_console_id_dry_run _ =
  assert_that (Console_hold.console_id consoles (switch None)) is_none

let hold_mgba root body =
  Console_hold.with_target ~root ~consoles mgba_backend ~kind:R.Run ~id:"run-1"
    ~busy:(fun e -> failwith ("busy: " ^ e))
    body

let state root key = Claim.read ~root key

let held_by expected : Claim.state matcher =
  matching ~msg:"Held"
    (function Claim.Held v -> Some v.holder.id | _ -> None)
    (equal_to expected)

let test_mgba_uses_per_run_claim _ =
  let root = temp_root () in
  let seen =
    hold_mgba root (fun target ->
        ( state root "mgba",
          Daemon_process.target_backend target,
          Option.is_some (Daemon_process.target_claim target),
          Option.is_none (Daemon_process.target_session target) ))
  in
  assert_that seen
    (is_ok_and_holds (fun (st, backend, has_claim, no_session) ->
         assert_that st (held_by "run-1");
         assert_that backend (equal_to mgba_backend);
         assert_that has_claim (equal_to true);
         assert_that no_session (equal_to true)));
  assert_that (state root "mgba") (equal_to Claim.Free)

let test_mgba_busy_while_held _ =
  let root = temp_root () in
  let second _ =
    Console_hold.with_target ~root ~consoles mgba_backend ~kind:R.Run
      ~id:"run-2"
      ~busy:(fun e -> Error e)
      (fun _ -> Ok ())
  in
  assert_that (hold_mgba root second)
    (is_ok_and_holds
       (is_ok_and_holds
          (is_error_and_holds (contains_substring "console mgba"))))

let test_dry_run_takes_none _ =
  let root = temp_root () in
  let res =
    Console_hold.with_target ~root ~consoles (switch None) ~kind:R.Run
      ~id:"run-1"
      ~busy:(fun e -> failwith ("busy: " ^ e))
      (fun target ->
        ( Claim.list ~root,
          Daemon_process.target_claim target,
          Daemon_process.target_session target ))
  in
  assert_that res
    (is_ok_and_holds (fun (claims, claim, session) ->
         assert_that claims is_empty;
         assert_that claim is_none;
         assert_that session is_none))

let test_off_is_busy _ =
  let root = temp_root () in
  ignore
    (Console_claim.Console_access.turn_off ~root "console-a" ~owner:"bob"
       ~note:"cartridge swap");
  let started = ref false in
  let session_steps : Console_hold.session_steps =
    {
      Console_hold.default_session_steps with
      start_session =
        (fun ~console:_ ->
          started := true;
          Error "should not start on off console");
      wait_for_daemon = (fun ~root:_ _ -> Session_start.Timed_out);
      daemon_mtime = (fun () -> None);
    }
  in
  assert_that
    (Console_hold.with_target ~root ~consoles ~session_steps board_a ~kind:R.Run
       ~id:"run-1"
       ~busy:(fun e -> Error e)
       (fun _ -> Ok ()))
    (is_ok_and_holds (is_error_and_holds (contains_substring "is off (by bob")));
  assert_that !started (equal_to false)

let test_attach_to_live_session_slot_lifecycle _ =
  let root = temp_root () in
  let session = hold_session ~port:47955 root in
  Fun.protect
    ~finally:(fun () -> Claim.release session)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles ~run_folder:"/runs/run-1"
          board_a ~kind:R.Run ~id:"run-1"
          ~busy:(fun e -> failwith ("busy: " ^ e))
          (fun target ->
            let slot_now = Run_slot.read ~root "console-a" in
            let attached = Daemon_process.target_session target in
            let claim = Daemon_process.target_claim target in
            (slot_now, attached, claim))
      in
      assert_that res
        (is_ok_and_holds (fun (slot_now, attached, claim) ->
             assert_that slot_now
               (is_some_and (fun (i : Run_slot.info) ->
                    assert_that i.id (equal_to "run-1");
                    assert_that i.kind (equal_to Run_slot.Run);
                    assert_that i.run_folder
                      (is_some_and (equal_to "/runs/run-1"))));
             assert_that attached
               (is_some_and (fun (a : Daemon_process.attached) ->
                    assert_that a.port (equal_to 47955);
                    assert_that a.watch_port (is_some_and (equal_to 47911));
                    assert_that a.watch_token (is_some_and (equal_to "tok"))));
             assert_that claim is_none));
      assert_that (Run_slot.read ~root "console-a") is_none;
      assert_that (state root "console-a") (held_by "manual-1"))

let test_attach_busy_run_slot _ =
  let root = temp_root () in
  let session = hold_session root in
  let other =
    Result.get_ok
      (Run_slot.acquire ~root "console-a" ~kind:Run_slot.Run ~id:"existing-run"
         ~owner:"alice" ())
  in
  Fun.protect
    ~finally:(fun () ->
      Run_slot.release other;
      Claim.release session)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles board_a ~kind:R.Run
          ~id:"second-run"
          ~busy:(fun e -> Error e)
          (fun _ -> Ok ())
      in
      assert_that res
        (is_ok_and_holds
           (is_error_and_holds (contains_substring "existing-run"))))

let test_attach_busy_hand_slot _ =
  let root = temp_root () in
  let session = hold_session root in
  let hand =
    Result.get_ok
      (Run_slot.acquire ~root "console-a" ~kind:Run_slot.Hand ~id:"hand-7"
         ~owner:"carol" ())
  in
  Fun.protect
    ~finally:(fun () ->
      Run_slot.release hand;
      Claim.release session)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles board_a ~kind:R.Run
          ~id:"second-run"
          ~busy:(fun e -> Error e)
          (fun _ -> Ok ())
      in
      assert_that res
        (is_ok_and_holds
           (is_error_and_holds (contains_substring "driven by carol"))))

let test_free_switch_starts_session_and_attaches _ =
  let root = temp_root () in
  let started_console = ref None in
  let session_held = ref None in
  let session_steps : Console_hold.session_steps =
    {
      Console_hold.default_session_steps with
      start_session =
        (fun ~console ->
          started_console := Some console;
          session_held :=
            Some (hold_session ~id:"manual-started" ~port:47961 root);
          Ok "/tmp/manual-started.out");
      wait_for_daemon =
        (fun ~root key ->
          Session_start.wait_for_daemon ~root key ~timeout_s:1.0);
      daemon_mtime = (fun () -> None);
    }
  in
  Fun.protect
    ~finally:(fun () -> Option.iter Claim.release !session_held)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles ~session_steps board_a
          ~kind:R.Run ~id:"run-free"
          ~busy:(fun e -> failwith ("busy: " ^ e))
          (fun target ->
            Option.map
              (fun (a : Daemon_process.attached) -> a.port)
              (Daemon_process.target_session target))
      in
      assert_that !started_console (is_some_and (equal_to "console-a"));
      assert_that res (is_ok_and_holds (is_some_and (equal_to 47961)));
      assert_that (Run_slot.read ~root "console-a") is_none;
      assert_that (state root "console-a") (held_by "manual-started"))

let test_non_session_claim_is_busy _ =
  let root = temp_root () in
  let legacy =
    Result.get_ok
      (Claim.take ~root "console-a" ~kind:R.Run ~id:"legacy-run" ~owner:"bob")
  in
  Fun.protect
    ~finally:(fun () -> Claim.release legacy)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles board_a ~kind:R.Run
          ~id:"new-run"
          ~busy:(fun e -> Error e)
          (fun _ -> Ok ())
      in
      assert_that res
        (is_ok_and_holds (is_error_and_holds (contains_substring "legacy-run"))))

let test_slot_stop_observed_by_target_and_live _ =
  let root = temp_root () in
  let listen = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.bind listen (Unix.ADDR_INET (Unix.inet_addr_loopback, 0));
  Unix.listen listen 1;
  let port =
    match Unix.getsockname listen with Unix.ADDR_INET (_, p) -> p | _ -> 0
  in
  let server =
    Thread.create
      (fun () ->
        Fun.protect
          ~finally:(fun () -> Unix.close listen)
          (fun () ->
            let client, _ = Unix.accept listen in
            Unix.close client))
      ()
  in
  let session = hold_session ~port root in
  Fun.protect
    ~finally:(fun () ->
      Claim.release session;
      Thread.join server)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles board_a ~kind:R.Run
          ~id:"stop-run"
          ~busy:(fun e -> failwith ("busy: " ^ e))
          (fun target ->
            let before = Daemon_process.stop_asked target in
            ignore (Run_slot.request_stop ~root "console-a" ~owner:"phone");
            let after = Daemon_process.stop_asked target in
            let live_stopped =
              try Live.run_with_backend ~port (fun _ -> false)
              with Effects.Stop_requested _ -> true
            in
            (before, after, live_stopped))
      in
      assert_that res (is_ok_and_holds (equal_to (false, true, true))))

let test_run_ends_toggle_and_session_keeps_toggle _ =
  let root_run = temp_root () in
  let toggle = Console_claim.Keepawake_toggle.turned ~on:false None in
  ignore
    (Console_claim.Keepawake_toggle.set ~root:root_run "console-a" ~owner:"bob"
       toggle);
  let session = hold_session root_run in
  Fun.protect
    ~finally:(fun () -> Claim.release session)
    (fun () ->
      ignore
        (Console_hold.with_target ~root:root_run ~consoles board_a ~kind:R.Run
           ~id:"run-1"
           ~busy:(fun e -> failwith ("busy: " ^ e))
           ignore));
  assert_that
    (Console_claim.Keepawake_toggle.read ~root:root_run "console-a")
    (is_ok_and_holds is_none);
  let root_sess = temp_root () in
  ignore
    (Console_claim.Keepawake_toggle.set ~root:root_sess "console-a" ~owner:"bob"
       toggle);
  ignore
    (Console_hold.with_target ~root:root_sess ~consoles board_a ~kind:R.Session
       ~id:"sess-1"
       ~busy:(fun e -> failwith ("busy: " ^ e))
       ignore);
  assert_that
    (Console_claim.Keepawake_toggle.read ~root:root_sess "console-a")
    (is_ok_and_holds (is_some_and __))

let test_run_id _ =
  assert_that
    (String.starts_with ~prefix:"frlg.mail_glitch-2"
       (Console_hold.run_id "frlg.mail_glitch"))
    (equal_to true)

let test_attach_false_takes_exclusive_claim _ =
  let root = temp_root () in
  let started = ref false in
  let session_steps : Console_hold.session_steps =
    {
      Console_hold.default_session_steps with
      start_session =
        (fun ~console:_ ->
          started := true;
          Error "should not start session when attach is false");
      wait_for_daemon = (fun ~root:_ _ -> Session_start.Timed_out);
      daemon_mtime = (fun () -> None);
    }
  in
  let res =
    Console_hold.with_target ~attach:false ~root ~consoles ~session_steps
      board_a ~kind:R.Run ~id:"bring-up-1"
      ~busy:(fun e -> failwith ("busy: " ^ e))
      (fun target ->
        ( state root "console-a",
          Run_slot.read ~root "console-a",
          Option.is_some (Daemon_process.target_claim target),
          Option.is_none (Daemon_process.target_session target) ))
  in
  assert_that !started (equal_to false);
  assert_that res
    (is_ok_and_holds (fun (st, slot, has_claim, no_session) ->
         assert_that st (held_by "bring-up-1");
         assert_that slot is_none;
         assert_that has_claim (equal_to true);
         assert_that no_session (equal_to true)));
  assert_that (state root "console-a") (equal_to Claim.Free)

let test_attach_false_busy_when_session_holds_console _ =
  let root = temp_root () in
  let session = hold_session ~id:"manual-1" root in
  Fun.protect
    ~finally:(fun () -> Claim.release session)
    (fun () ->
      let res =
        Console_hold.with_target ~attach:false ~root ~consoles board_a
          ~kind:R.Run ~id:"bring-up-1"
          ~busy:(fun e -> Error e)
          (fun _ -> Ok ())
      in
      assert_that res
        (is_ok_and_holds (is_error_and_holds (contains_substring "manual-1")));
      assert_that (state root "console-a") (held_by "manual-1"))

let test_inherited_claim _ =
  let root = temp_root () in
  assert_that
    (Claim.take ~root "console-a" ~kind:R.Run ~id:"seq-1" ~owner:"test")
    (is_ok_and_holds (fun held_claim ->
         let inner =
           Console_hold.with_inherited_claim held_claim (fun () ->
               Console_hold.with_target ~root ~consoles board_a ~kind:R.Run
                 ~id:"inner"
                 ~busy:(fun e -> failwith ("busy: " ^ e))
                 (fun _ -> state root "console-a"))
         in
         let after = state root "console-a" in
         Claim.release held_claim;
         assert_that inner (is_ok_and_holds (held_by "seq-1"));
         assert_that after (held_by "seq-1")))

let test_inherited_attached_target _ =
  let root = temp_root () in
  let session = hold_session ~port:47970 root in
  Fun.protect
    ~finally:(fun () -> Claim.release session)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles board_a ~kind:R.Run
          ~id:"outer-seq"
          ~busy:(fun e -> failwith ("busy: " ^ e))
          (fun outer_target ->
            Console_hold.with_inherited_target outer_target (fun () ->
                Console_hold.with_target ~root ~consoles board_a ~kind:R.Run
                  ~id:"inner-step"
                  ~busy:(fun e -> failwith ("busy: " ^ e))
                  (fun inner_target ->
                    Option.map
                      (fun (a : Daemon_process.attached) -> a.port)
                      (Daemon_process.target_session inner_target))))
      in
      assert_that res
        (is_ok_and_holds (is_ok_and_holds (is_some_and (equal_to 47970))));
      assert_that (Run_slot.read ~root "console-a") is_none)

let test_stale_session_restarts_when_slot_free _ =
  let root = temp_root () in
  let session =
    ref (Some (hold_session ~id:"stale-1" ~port:47950 ~daemon_mtime:1000. root))
  in
  let stopped = ref false in
  let started = ref false in
  let session_steps : Console_hold.session_steps =
    {
      start_session =
        (fun ~console:_ ->
          started := true;
          session :=
            Some
              (hold_session ~id:"fresh-2" ~port:47962 ~daemon_mtime:2000. root);
          Ok "/tmp/fresh-2.out");
      wait_for_daemon =
        (fun ~root key ->
          Session_start.wait_for_daemon ~root key ~timeout_s:1.0);
      stop_session =
        (fun ~root:_ _ ~owner:_ ->
          stopped := true;
          Option.iter Claim.release !session;
          session := None;
          Ok ());
      daemon_mtime = (fun () -> Some 2000.);
      lease_holder = (fun ~port:_ -> None);
    }
  in
  Fun.protect
    ~finally:(fun () -> Option.iter Claim.release !session)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles ~session_steps board_a
          ~kind:R.Run ~id:"run-stale"
          ~busy:(fun e -> Error e)
          (fun target ->
            Ok
              (Option.map
                 (fun (a : Daemon_process.attached) -> a.port)
                 (Daemon_process.target_session target)))
      in
      assert_that !stopped (equal_to ~printer:string_of_bool true);
      assert_that !started (equal_to ~printer:string_of_bool true);
      assert_that res
        (is_ok_and_holds
           (is_ok_and_holds
              (is_some_and (equal_to ~printer:string_of_int 47962))));
      assert_that (Run_slot.read ~root "console-a") is_none;
      assert_that (state root "console-a") (held_by "fresh-2"))

let test_fresh_session_attaches_without_restart _ =
  let root = temp_root () in
  let session =
    hold_session ~id:"fresh-1" ~port:47951 ~daemon_mtime:2000. root
  in
  let stopped = ref false in
  let started = ref false in
  let lease_checked = ref false in
  let session_steps : Console_hold.session_steps =
    {
      start_session =
        (fun ~console:_ ->
          started := true;
          Error "should not restart fresh session");
      wait_for_daemon = (fun ~root:_ _ -> Session_start.Timed_out);
      stop_session =
        (fun ~root:_ _ ~owner:_ ->
          stopped := true;
          Error "should not stop fresh session");
      daemon_mtime = (fun () -> Some 2000.);
      lease_holder =
        (fun ~port:_ ->
          lease_checked := true;
          None);
    }
  in
  Fun.protect
    ~finally:(fun () -> Claim.release session)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles ~session_steps board_a
          ~kind:R.Run ~id:"run-fresh"
          ~busy:(fun e -> Error e)
          (fun target ->
            Ok
              (Option.map
                 (fun (a : Daemon_process.attached) -> a.port)
                 (Daemon_process.target_session target)))
      in
      assert_that !stopped (equal_to ~printer:string_of_bool false);
      assert_that !started (equal_to ~printer:string_of_bool false);
      assert_that !lease_checked (equal_to ~printer:string_of_bool false);
      assert_that res
        (is_ok_and_holds
           (is_ok_and_holds
              (is_some_and (equal_to ~printer:string_of_int 47951)))))

let test_keep_session_skips_stale_restart _ =
  let root = temp_root () in
  let session =
    hold_session ~id:"stale-1" ~port:47952 ~daemon_mtime:1000. root
  in
  let stopped = ref false in
  let session_steps : Console_hold.session_steps =
    {
      Console_hold.default_session_steps with
      stop_session =
        (fun ~root:_ _ ~owner:_ ->
          stopped := true;
          Error "should not stop with --keep-session");
      daemon_mtime = (fun () -> Some 2000.);
      lease_holder = (fun ~port:_ -> None);
    }
  in
  Fun.protect
    ~finally:(fun () -> Claim.release session)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles ~keep_session:true
          ~session_steps board_a ~kind:R.Run ~id:"run-keep"
          ~busy:(fun e -> Error e)
          (fun target ->
            Ok
              (Option.map
                 (fun (a : Daemon_process.attached) -> a.port)
                 (Daemon_process.target_session target)))
      in
      assert_that !stopped (equal_to ~printer:string_of_bool false);
      assert_that res
        (is_ok_and_holds
           (is_ok_and_holds
              (is_some_and (equal_to ~printer:string_of_int 47952))));
      let scoped =
        Console_hold.with_attach_options ~keep_session:true (fun () ->
            Console_hold.with_target ~root ~consoles ~session_steps board_a
              ~kind:R.Run ~id:"run-keep-scoped"
              ~busy:(fun e -> Error e)
              (fun target ->
                Ok
                  (Option.map
                     (fun (a : Daemon_process.attached) -> a.port)
                     (Daemon_process.target_session target))))
      in
      assert_that !stopped (equal_to ~printer:string_of_bool false);
      assert_that scoped
        (is_ok_and_holds
           (is_ok_and_holds
              (is_some_and (equal_to ~printer:string_of_int 47952)))))

let test_stale_session_busy_slot_refuses_without_restart _ =
  let root = temp_root () in
  let session =
    hold_session ~id:"stale-busy" ~port:47953 ~daemon_mtime:1000. root
  in
  let stopped = ref false in
  let session_steps : Console_hold.session_steps =
    {
      Console_hold.default_session_steps with
      stop_session =
        (fun ~root:_ _ ~owner:_ ->
          stopped := true;
          Error "should not stop while slot is busy");
      daemon_mtime = (fun () -> Some 2000.);
      lease_holder = (fun ~port:_ -> None);
    }
  in
  let other =
    Result.get_ok
      (Run_slot.acquire ~root "console-a" ~kind:Run_slot.Run ~id:"active-run"
         ~owner:"alice" ())
  in
  Fun.protect
    ~finally:(fun () ->
      Run_slot.release other;
      Claim.release session)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles ~session_steps board_a
          ~kind:R.Run ~id:"blocked-run"
          ~busy:(fun e -> Error e)
          (fun _ -> Ok ())
      in
      assert_that !stopped (equal_to ~printer:string_of_bool false);
      assert_that res
        (is_ok_and_holds (is_error_and_holds (contains_substring "active-run")));
      assert_that (state root "console-a") (held_by "stale-busy"))

let test_stale_session_active_lease_refuses_without_restart _ =
  let root = temp_root () in
  let session =
    hold_session ~id:"stale-lease" ~port:47954 ~daemon_mtime:1000. root
  in
  let stopped = ref false in
  let session_steps : Console_hold.session_steps =
    {
      Console_hold.default_session_steps with
      stop_session =
        (fun ~root:_ _ ~owner:_ ->
          stopped := true;
          Error "should not stop while lease is held");
      daemon_mtime = (fun () -> Some 2000.);
      lease_holder = (fun ~port:_ -> Some "ctl (held 1 s)");
    }
  in
  Fun.protect
    ~finally:(fun () -> Claim.release session)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles ~session_steps board_a
          ~kind:R.Run ~id:"run-lease"
          ~busy:(fun e -> Error e)
          (fun _ -> Ok ())
      in
      assert_that !stopped (equal_to ~printer:string_of_bool false);
      assert_that res
        (is_ok_and_holds
           (is_error_and_holds (contains_substring "ctl (held 1 s)")));
      assert_that (Run_slot.read ~root "console-a") is_none;
      assert_that (state root "console-a") (held_by "stale-lease"))

let test_stale_session_helpers _ =
  assert_that
    (Stale_session.is_stale ~current_mtime:(Some 2000.)
       ~recorded_mtime:(Some 1000.))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (Stale_session.is_stale ~current_mtime:(Some 2000.)
       ~recorded_mtime:(Some 2000.))
    (equal_to ~printer:string_of_bool false);
  assert_that
    (Stale_session.is_stale ~current_mtime:(Some 1000.)
       ~recorded_mtime:(Some 2000.))
    (equal_to ~printer:string_of_bool false);
  assert_that
    (Stale_session.is_stale ~current_mtime:(Some 2000.) ~recorded_mtime:None)
    (equal_to ~printer:string_of_bool false);
  assert_that
    (Stale_session.is_stale ~current_mtime:None ~recorded_mtime:(Some 1000.))
    (equal_to ~printer:string_of_bool false);
  let path = Filename.temp_file "stale_mtime_" ".bin" in
  assert_that (Stale_session.file_mtime path) (is_some_and __);
  Sys.remove path;
  assert_that (Stale_session.file_mtime path) is_none

let test_session_start_argv_and_own_flags _ =
  let flags = [ "--port"; "47950"; "--listen"; "0.0.0.0" ] in
  let argv = Session_start.argv ~console:"console-a" flags in
  assert_that argv
    (elements_are
       (List.map equal_to
          [
            "console";
            "watch";
            "--port";
            "47950";
            "--listen";
            "0.0.0.0";
            "--console";
            "console-a";
            "--foreground";
          ]));
  assert_that argv
    (matching ~msg:"console watch rest"
       (function "console" :: "watch" :: rest -> Some rest | _ -> None)
       (fun rest ->
         assert_that
           (Session_start.own_flags rest)
           (elements_are (List.map equal_to flags))))

let test_attach_warns_and_ignores_explicit_watch_port _ =
  let root = temp_root () in
  let session = hold_session ~id:"sess-wp" ~port:47955 root in
  let warnings = ref [] in
  let warn msg = warnings := msg :: !warnings in
  let attached_watch_port target =
    Ok
      (Option.bind (Daemon_process.target_session target)
         (fun (a : Daemon_process.attached) -> a.watch_port))
  in
  Fun.protect
    ~finally:(fun () -> Claim.release session)
    (fun () ->
      let res =
        Console_hold.with_target ~root ~consoles ~watch_port:47999 ~warn board_a
          ~kind:R.Run ~id:"run-wp-direct"
          ~busy:(fun e -> Error e)
          attached_watch_port
      in
      assert_that res
        (is_ok_and_holds
           (is_ok_and_holds
              (is_some_and (equal_to ~printer:string_of_int 47911))));
      assert_that !warnings
        (elements_are
           [
             all_of
               [
                 contains_substring "--watch-port 47999";
                 contains_substring "console-a";
                 contains_substring "47911";
               ];
           ]);
      warnings := [];
      let scoped =
        Console_hold.with_attach_options ~watch_port:47998 (fun () ->
            Console_hold.with_target ~root ~consoles ~warn board_a ~kind:R.Run
              ~id:"run-wp-scoped"
              ~busy:(fun e -> Error e)
              attached_watch_port)
      in
      assert_that scoped
        (is_ok_and_holds
           (is_ok_and_holds
              (is_some_and (equal_to ~printer:string_of_int 47911))));
      assert_that !warnings
        (elements_are [ contains_substring "--watch-port 47998" ]);
      warnings := [];
      ignore
        (Console_hold.with_target ~root ~consoles ~warn board_a ~kind:R.Run
           ~id:"run-wp-none"
           ~busy:(fun e -> Error e)
           attached_watch_port);
      assert_that !warnings is_empty;
      ignore
        (Console_hold.with_target ~root ~consoles ~watch_port:47999 ~warn
           mgba_backend ~kind:R.Run ~id:"run-wp-mgba"
           ~busy:(fun e -> Error e)
           (fun _ -> Ok ()));
      assert_that !warnings is_empty;
      ignore
        (Console_hold.with_target ~root ~consoles ~watch_port:47999 ~warn
           (switch None) ~kind:R.Run ~id:"run-wp-dry"
           ~busy:(fun e -> Error e)
           (fun _ -> Ok ()));
      assert_that !warnings is_empty)

let () =
  run_test_tt_main
    ("console_hold"
    >::: [
           "backend_of_console propagates capture_fourcc"
           >:: test_backend_of_console_propagates_fourcc;
           "a configured board is its console's ID, any capture card"
           >:: test_configured_switch;
           "an unconfigured board is its serial's key"
           >:: test_unconfigured_board;
           "a configured mGBA is its console's ID" >:: test_configured_mgba;
           "an unconfigured mGBA is mgba-<port>" >:: test_unconfigured_mgba;
           "a dry run has no key" >:: test_dry_run_key;
           "a configured board is its console" >:: test_console_id_configured;
           "an unconfigured board is no console"
           >:: test_console_id_unconfigured;
           "a dry run drives no console" >:: test_console_id_dry_run;
           "mGBA still uses a per-run claim and releases it"
           >:: test_mgba_uses_per_run_claim;
           "mGBA refuses a second concurrent run" >:: test_mgba_busy_while_held;
           "a dry run takes no claim or slot" >:: test_dry_run_takes_none;
           "an Off console is busy without starting a session"
           >:: test_off_is_busy;
           "live session with free slot acquires Run_slot, attaches, releases"
           >:: test_attach_to_live_session_slot_lifecycle;
           "live session with busy Run slot calls busy naming holder"
           >:: test_attach_busy_run_slot;
           "live session with busy Hand slot calls busy naming person"
           >:: test_attach_busy_hand_slot;
           "free Switch console starts session, waits for port, attaches slot"
           >:: test_free_switch_starts_session_and_attaches;
           "attach:false takes an exclusive claim without starting a session"
           >:: test_attach_false_takes_exclusive_claim;
           "attach:false refuses when a session holds the console"
           >:: test_attach_false_busy_when_session_holds_console;
           "non-Session claim on Switch is busy"
           >:: test_non_session_claim_is_busy;
           "Run_slot.request_stop is observed by stop_asked and Live"
           >:: test_slot_stop_observed_by_target_and_live;
           "attached run clears keep-awake toggle while session keeps it"
           >:: test_run_ends_toggle_and_session_keeps_toggle;
           "a run ID is the label and the time" >:: test_run_id;
           "an inherited claim is reused without contending or releasing"
           >:: test_inherited_claim;
           "an inherited attached target is reused without re-acquiring slot"
           >:: test_inherited_attached_target;
           "stale session is restarted when slot and lease are free"
           >:: test_stale_session_restarts_when_slot_free;
           "fresh session attaches without restarting"
           >:: test_fresh_session_attaches_without_restart;
           "--keep-session skips stale session restart (direct and scoped)"
           >:: test_keep_session_skips_stale_restart;
           "stale session refuses without restart when slot is busy"
           >:: test_stale_session_busy_slot_refuses_without_restart;
           "stale session refuses without restart when input lease is held"
           >:: test_stale_session_active_lease_refuses_without_restart;
           "Stale_session.is_stale and file_mtime"
           >:: test_stale_session_helpers;
           "Session_start argv and own_flags round-trip"
           >:: test_session_start_argv_and_own_flags;
           "attached Switch run warns and ignores explicit --watch-port"
           >:: test_attach_warns_and_ignores_explicit_watch_port;
         ])

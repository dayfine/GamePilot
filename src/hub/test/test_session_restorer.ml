(* Session_restorer over pure fake_game_steps: verifies Switch filtering,
   claim/Off/run/occupant skips, exponential backoff on failure, backoff reset
   once Held, and start grace period before retrying unconfirmed starts. *)

open OUnit2
open Matchers
open Ui_hub
module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let switch ?(serial = Some "/dev/cu.usbmodemA") ?(watch_port = Some 47910) id :
    Console_config.console =
  {
    id;
    name = id;
    backend = Switch { serial; capture = "0"; capture_fourcc = None };
    watch_port;
  }

let mgba id : Console_config.console =
  { id; name = id; backend = Mgba { port = 47810 }; watch_port = Some 47912 }

let held_claim ?(kind = R.Session) id =
  let holder : R.holder =
    {
      kind;
      id = "manual-" ^ id;
      owner = "tester";
      pid = 42;
      since_ms = 0;
      daemon =
        Some
          {
            R.pid = 43;
            port = 47900;
            watch_port = Some 47910;
            watch_token = None;
            log_dir = "/tmp";
            daemon_mtime = None;
          };
      args = [];
    }
  in
  Claim.Held { key = id; holder; stop_asked_by = None }

type fake = {
  mutable consoles : (Console_config.t, string) result;
  claims : (string, Claim.state) Hashtbl.t;
  access : (string, (unit, string) result) Hashtbl.t;
  active_runs : (string, bool) Hashtbl.t;
  occupants : (string, bool) Hashtbl.t;
  start_results : (string, (unit, string) result) Hashtbl.t;
  mutable started : string list;
  mutable logs : string list;
  mutable now : int;
}

let new_fake consoles =
  {
    consoles = Ok consoles;
    claims = Hashtbl.create 4;
    access = Hashtbl.create 4;
    active_runs = Hashtbl.create 4;
    occupants = Hashtbl.create 4;
    start_results = Hashtbl.create 4;
    started = [];
    logs = [];
    now = 1_000;
  }

let fake_game_steps f : Session_restorer.game_steps =
  {
    load_consoles = (fun () -> f.consoles);
    read_claim =
      (fun id ->
        Option.value (Hashtbl.find_opt f.claims id) ~default:Claim.Free);
    check_access =
      (fun id -> Option.value (Hashtbl.find_opt f.access id) ~default:(Ok ()));
    has_active_run =
      (fun c ->
        Option.value (Hashtbl.find_opt f.active_runs c.id) ~default:false);
    has_occupant =
      (fun c -> Option.value (Hashtbl.find_opt f.occupants c.id) ~default:false);
    start_session =
      (fun c ->
        f.started <- f.started @ [ c.id ];
        Option.value (Hashtbl.find_opt f.start_results c.id) ~default:(Ok ()));
    now_ms = (fun () -> f.now);
    log = (fun line -> f.logs <- f.logs @ [ line ]);
  }

let test_timing : Session_restorer.timing =
  {
    interval_ms = 1_000;
    start_grace_ms = 20_000;
    initial_backoff_ms = 30_000;
    max_backoff_ms = 120_000;
  }

let strings = [%show: string list]

let free_switch_starts_session _ =
  let f = new_fake [ switch "console-a" ] in
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [ "console-a" ])

let non_switch_and_capture_only_skipped _ =
  let f =
    new_fake
      [
        mgba "mgba";
        switch ~serial:None "capture-only";
        switch ~watch_port:None "switch-no-port";
      ]
  in
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [ "switch-no-port" ]);
  assert_that (Session_restorer.is_restorable (mgba "mgba")) (equal_to false);
  assert_that
    (Session_restorer.is_restorable (switch ~serial:None "cap"))
    (equal_to false);
  assert_that
    (Session_restorer.is_restorable (switch "console-a"))
    (equal_to true)

let held_claim_skipped _ =
  let f = new_fake [ switch "console-a"; switch "console-b" ] in
  Hashtbl.replace f.claims "console-a" (held_claim ~kind:R.Session "console-a");
  Hashtbl.replace f.claims "console-b" (held_claim ~kind:R.Run "console-b");
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [])

let held_unread_claim_skipped _ =
  let f = new_fake [ switch "console-a" ] in
  Hashtbl.replace f.claims "console-a" (Claim.Held_unread "corrupt json");
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [])

let off_and_reserved_skipped _ =
  let f = new_fake [ switch "console-a"; switch "console-b" ] in
  Hashtbl.replace f.access "console-a" (Error "console console-a is off");
  Hashtbl.replace f.access "console-b"
    (Error "console console-b is reserved for alice");
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [])

let active_run_and_occupant_skipped _ =
  let f = new_fake [ switch "console-a"; switch "console-b" ] in
  Hashtbl.replace f.active_runs "console-a" true;
  Hashtbl.replace f.occupants "console-b" true;
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [])

let interval_throttles_ticks _ =
  let f = new_fake [ switch "console-a" ] in
  Hashtbl.replace f.claims "console-a" (held_claim "console-a");
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  Session_restorer.tick r;
  Hashtbl.replace f.claims "console-a" Claim.Free;
  f.now <- f.now + test_timing.interval_ms - 1;
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings []);
  f.now <- f.now + 1;
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [ "console-a" ])

let fast_timing = { test_timing with interval_ms = 1 }

let failure_exponential_backoff_and_cap _ =
  let f = new_fake [ switch "console-a" ] in
  Hashtbl.replace f.start_results "console-a" (Error "serial not connected");
  let r = Session_restorer.create ~timing:fast_timing (fake_game_steps f) in
  (* Attempt 1 at t=1_000 -> backoff 30_000 (retry_at=31_000). *)
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [ "console-a" ]);
  (* Before 30s elapsed: not retried. *)
  f.now <- 30_999;
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [ "console-a" ]);
  (* Attempt 2 at t=31_000 -> backoff 60_000 (retry_at=91_000). *)
  f.now <- 31_000;
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [ "console-a"; "console-a" ]);
  (* Before 60s elapsed: not retried. *)
  f.now <- 90_999;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 2);
  (* Attempt 3 at t=91_000 -> backoff 120_000 (capped at max_backoff_ms). *)
  f.now <- 91_000;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 3);
  (* Attempt 4 at t=211_000 -> still capped at 120_000 (retry_at=331_000). *)
  f.now <- 210_999;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 3);
  f.now <- 211_000;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 4);
  f.now <- 330_999;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 4);
  f.now <- 331_000;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 5)

let backoff_resets_when_claim_becomes_held _ =
  let f = new_fake [ switch "console-a" ] in
  Hashtbl.replace f.start_results "console-a" (Error "usb unplugged");
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  (* Two failures -> 60s backoff until t=91_000. *)
  Session_restorer.tick r;
  f.now <- 31_000;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 2);
  (* Claim becomes Held at t=40_000 -> resets backoff. *)
  Hashtbl.replace f.claims "console-a" (held_claim "console-a");
  f.now <- 40_000;
  Session_restorer.tick r;
  (* Claim goes Free again at t=45_000 (still before old 91_000): starts immediately. *)
  Hashtbl.replace f.claims "console-a" Claim.Free;
  Hashtbl.replace f.start_results "console-a" (Ok ());
  f.now <- 45_000;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 3)

let backoff_resets_after_turn_off_and_on _ =
  let f = new_fake [ switch "console-a" ] in
  Hashtbl.replace f.start_results "console-a" (Error "usb unplugged");
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 1);
  (* Console turned Off at t=5_000 -> clears stale backoff. *)
  Hashtbl.replace f.access "console-a" (Error "console console-a is off");
  f.now <- 5_000;
  Session_restorer.tick r;
  (* Turned back On at t=10_000 (well before 31_000) -> restores immediately. *)
  Hashtbl.replace f.access "console-a" (Ok ());
  Hashtbl.replace f.start_results "console-a" (Ok ());
  f.now <- 10_000;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 2)

let successful_start_waits_grace_period_then_backs_off _ =
  let f = new_fake [ switch "console-a" ] in
  let r = Session_restorer.create ~timing:fast_timing (fake_game_steps f) in
  (* Initial start at t=1_000 -> grace wait 20_000 (retry_at=21_000). *)
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 1);
  (* Inside grace period while claim hasn't appeared yet: do not retry. *)
  f.now <- 20_999;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 1);
  (* Grace elapsed, claim still Free -> retries at t=21_000, now backs off 30s. *)
  f.now <- 21_000;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 2);
  f.now <- 50_999;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 2);
  f.now <- 51_000;
  Session_restorer.tick r;
  assert_that (List.length f.started) (equal_to 3)

let consoles_have_independent_backoff _ =
  let f = new_fake [ switch "console-a"; switch "console-b" ] in
  Hashtbl.replace f.start_results "console-a" (Error "missing");
  Hashtbl.replace f.claims "console-b" (held_claim "console-b");
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [ "console-a" ]);
  (* console-b becomes Free while console-a is in backoff -> console-b starts. *)
  Hashtbl.replace f.claims "console-b" Claim.Free;
  f.now <- 5_000;
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings [ "console-a"; "console-b" ])

let config_load_error_logs_and_skips _ =
  let f = new_fake [] in
  f.consoles <- Error "bad consoles.json";
  let r = Session_restorer.create ~timing:test_timing (fake_game_steps f) in
  Session_restorer.tick r;
  assert_that f.started (equal_to ~printer:strings []);
  assert_that f.logs
    (equal_to ~printer:strings [ "[Hub] session restorer: bad consoles.json" ])

let session_argv_omits_foreground _ =
  let argv =
    Session_restorer.session_argv ~console:"console-a" ~runs_dir:"/runs"
      ~config_path:"/cfg/consoles.json" ~listen:(Some "0.0.0.0")
  in
  assert_that argv
    (equal_to ~printer:strings
       [
         "console";
         "watch";
         "--console";
         "console-a";
         "--runs-dir";
         "/runs";
         "--config";
         "/cfg/consoles.json";
         "--port";
         "0";
         "--listen";
         "0.0.0.0";
       ]);
  let local_argv =
    Session_restorer.session_argv ~console:"console-b" ~runs_dir:"/runs"
      ~config_path:"/cfg/consoles.json" ~listen:(Some "127.0.0.1")
  in
  assert_that
    (List.mem Live_run.Session_start.foreground_flag local_argv)
    (equal_to false);
  assert_that (List.mem "--listen" local_argv) (equal_to false)

let () =
  run_test_tt_main
    ("session_restorer"
    >::: [
           "free Switch console starts a session" >:: free_switch_starts_session;
           "non-Switch and capture-only consoles are skipped"
           >:: non_switch_and_capture_only_skipped;
           "Held claim is skipped" >:: held_claim_skipped;
           "Held_unread claim is skipped" >:: held_unread_claim_skipped;
           "Off and reserved consoles are skipped" >:: off_and_reserved_skipped;
           "active run and outside occupant are skipped"
           >:: active_run_and_occupant_skipped;
           "interval throttles ticks" >:: interval_throttles_ticks;
           "failure triggers exponential backoff capped at max"
           >:: failure_exponential_backoff_and_cap;
           "backoff resets once claim becomes Held"
           >:: backoff_resets_when_claim_becomes_held;
           "backoff resets after console is turned Off then On"
           >:: backoff_resets_after_turn_off_and_on;
           "successful start waits grace period then backs off if still Free"
           >:: successful_start_waits_grace_period_then_backs_off;
           "consoles track backoff independently"
           >:: consoles_have_independent_backoff;
           "config load error logs without failing"
           >:: config_load_error_logs_and_skips;
           "session_argv builds detached console watch args"
           >:: session_argv_omits_foreground;
         ])

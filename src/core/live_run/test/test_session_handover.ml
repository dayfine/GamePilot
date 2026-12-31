(* Session_handover: a run on a console an idle session holds stops the
   session, takes the console, and starts the session again after; anything
   else stays busy. The claims are real files and locks under a temporary
   folder; the session is a claim this test process takes, and the steps that
   ask its daemon, stop it and start it again are fakes. *)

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

let board : Daemon_process.backend =
  Switch
    {
      serial = Some "/dev/cu.board-a";
      frames = Capture { device = "0"; fourcc = None };
    }

let temp_root () =
  let root = Filename.temp_file "session_handover_" "" in
  Sys.remove root;
  root

let daemon : R.daemon =
  {
    pid = 1;
    port = 47950;
    watch_port = Some 47911;
    watch_token = Some "t";
    log_dir = "/tmp";
  }

(* The console held by a session with [id], its daemon [daemon]. *)
let session_flags =
  [
    "--daemon";
    "/opt/gp/gamepilot_daemon";
    "--runs-dir";
    "/data/runs";
    "--listen";
    "0.0.0.0";
    "--port";
    "0";
  ]

let session_holds ?(id = "manual-1") ?(daemon = Some daemon) root =
  match
    Claim.take ~args:session_flags ~root "console-a" ~kind:R.Session ~id
      ~owner:"bob"
  with
  | Ok held ->
      ignore (Claim.set_daemon held daemon);
      held
  | Error e -> failwith e

type fake = {
  steps : Session_handover.steps;
  stopped : int ref;
  started : Session_handover.session list ref;
}

let fake ?(lease_free = true) ?(stop = Ok ()) session =
  let stopped = ref 0 and started = ref [] in
  let steps : Session_handover.steps =
    {
      lease_free = (fun ~port:_ -> lease_free);
      stop =
        (fun _ ->
          incr stopped;
          if Result.is_ok stop then Claim.release session;
          stop);
      start = (fun s -> Ok (started := s :: !started));
    }
  in
  { steps; stopped; started }

let run ?(kind = R.Run) root (f : fake) body =
  Console_hold.with_target ~root ~consoles:[ console_a ] ~handover:f.steps board
    ~kind ~id:"run-1"
    ~busy:(fun e -> Error e)
    body

let holder_id root =
  match Claim.read ~root "console-a" with
  | Claim.Held v -> Ok v.holder.id
  | _ -> Error "not held"

let the_session : Session_handover.session =
  {
    console = "console-a";
    port = 47950;
    watch_port = Some 47911;
    args = session_flags;
  }

let test_run_takes_idle_console _ =
  let root = temp_root () in
  let f = fake (session_holds root) in
  assert_that
    (run root f (fun _ -> holder_id root))
    (is_ok_and_holds (is_ok_and_holds (equal_to "run-1")))

let test_session_started_again _ =
  let root = temp_root () in
  let f = fake (session_holds root) in
  ignore (run root f (fun _ -> Error "the run failed"));
  assert_that !(f.started) (elements_are [ equal_to the_session ])

let test_released_before_restart _ =
  let root = temp_root () in
  let f = fake (session_holds root) in
  let seen = ref Claim.Free in
  let steps =
    {
      f.steps with
      start = (fun _ -> Ok (seen := Claim.read ~root "console-a"));
    }
  in
  ignore (run root { f with steps } (fun _ -> Ok ()));
  assert_that !seen (equal_to Claim.Free)

let busy_with ?lease_free ?stop ?kind ~session () =
  let root = temp_root () in
  let f = fake ?lease_free ?stop (session root) in
  let result = run ?kind root f (fun _ -> Ok ()) in
  (result, !(f.stopped), List.length !(f.started))

let is_busy = is_ok_and_holds (is_error_and_holds __)

let test_lease_held_is_busy _ =
  let result, stopped, _ =
    busy_with ~lease_free:false ~session:session_holds ()
  in
  assert_that result is_busy;
  assert_that stopped (equal_to 0)

let test_hub_session_is_busy _ =
  let result, stopped, _ =
    busy_with ~session:(session_holds ~id:"hub-manual-console-a-1") ()
  in
  assert_that result is_busy;
  assert_that stopped (equal_to 0)

let test_no_daemon_is_busy _ =
  let result, _, _ = busy_with ~session:(session_holds ~daemon:None) () in
  assert_that result is_busy

let test_session_never_hands_over _ =
  let result, stopped, _ =
    busy_with ~kind:R.Session ~session:session_holds ()
  in
  assert_that result is_busy;
  assert_that stopped (equal_to 0)

let test_failed_stop_is_busy _ =
  let result, _, started =
    busy_with ~stop:(Error "still up") ~session:session_holds ()
  in
  assert_that result
    (is_ok_and_holds (is_error_and_holds (equal_to "still up")));
  assert_that started (equal_to 0)

let test_restart_flags _ =
  assert_that
    (Session_handover.restart_flags the_session)
    (elements_are
       (List.map equal_to
          [
            "--daemon";
            "/opt/gp/gamepilot_daemon";
            "--runs-dir";
            "/data/runs";
            "--listen";
            "0.0.0.0";
            "--port";
            "47950";
            "--watch-port";
            "47911";
          ]))

(* A session restarted with its restart flags comes back with the same ones:
   the ports do not pile up. *)
let test_restart_twice _ =
  let once = Session_handover.restart_flags the_session in
  assert_that
    (Session_handover.restart_flags { the_session with args = once })
    (elements_are (List.map equal_to once))

(* What the session process's arguments give back as its own flags is what it
   was started with. *)
let test_own_flags_round_trip _ =
  let flags = Session_handover.restart_flags the_session in
  match Session_start.argv ~console:"console-a" flags with
  | "console" :: "watch" :: rest ->
      assert_that
        (Session_start.own_flags rest)
        (elements_are (List.map equal_to flags))
  | _ -> assert_failure "not console watch"

let test_session_argv _ =
  assert_that
    (Session_start.argv ~console:"console-a" [ "--port"; "47950" ])
    (elements_are
       (List.map equal_to
          [
            "console";
            "watch";
            "--port";
            "47950";
            "--console";
            "console-a";
            "--foreground";
          ]))

let () =
  run_test_tt_main
    ("session_handover"
    >::: [
           "a run takes a console an idle session holds"
           >:: test_run_takes_idle_console;
           "the session starts again after the run, pass or fail"
           >:: test_session_started_again;
           "the run lets the console go before the session starts again"
           >:: test_released_before_restart;
           "a session whose daemon holds the lease stays"
           >:: test_lease_held_is_busy;
           "a session the hub started for a person stays"
           >:: test_hub_session_is_busy;
           "a session with no daemon up stays" >:: test_no_daemon_is_busy;
           "a session never stops another session"
           >:: test_session_never_hands_over;
           "a session that will not stop leaves the run busy"
           >:: test_failed_stop_is_busy;
           "the session starts again with its flags, on its ports"
           >:: test_restart_flags;
           "a session's own flags survive its process's arguments"
           >:: test_own_flags_round_trip;
           "a session restarted again keeps one pair of ports"
           >:: test_restart_twice;
           "the session process holds the console in the foreground"
           >:: test_session_argv;
         ])

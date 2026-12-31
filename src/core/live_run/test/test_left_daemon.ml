(* Left_daemon: which PID a new holder ends, from the claim a dead holder left
   behind and what that PID runs now (a fake command lookup). *)

open OUnit2
open Matchers
module R = Console_claim.Claim_record

let daemon : R.daemon =
  {
    pid = 4242;
    port = 47950;
    watch_port = None;
    watch_token = None;
    log_dir = "/tmp";
    daemon_mtime = None;
  }

let left ?(daemon = Some daemon) () : R.holder option =
  Some
    {
      kind = R.Session;
      id = "manual-1";
      owner = "bob";
      pid = 4000;
      since_ms = 0;
      daemon;
      args = [];
    }

let runs command pid = if pid = 4242 then command else None

let test_daemon_ended _ =
  assert_that
    (Left_daemon.to_end
       ~command_of:(runs (Some "/opt/gp/gamepilot_daemon"))
       (left ()))
    (is_some_and (equal_to 4242))

let test_windows_name _ =
  assert_that
    (Left_daemon.to_end
       ~command_of:(runs (Some "gamepilot_daemon.exe"))
       (left ()))
    (is_some_and (equal_to 4242))

let test_reused_pid_kept _ =
  assert_that
    (Left_daemon.to_end ~command_of:(runs (Some "Safari")) (left ()))
    is_none

let test_gone_pid _ =
  assert_that (Left_daemon.to_end ~command_of:(runs None) (left ())) is_none

let test_no_daemon _ =
  assert_that
    (Left_daemon.to_end
       ~command_of:(runs (Some "gamepilot_daemon"))
       (left ~daemon:None ()))
    is_none

let test_nothing_left _ =
  assert_that
    (Left_daemon.to_end ~command_of:(runs (Some "gamepilot_daemon")) None)
    is_none

let () =
  run_test_tt_main
    ("left_daemon"
    >::: [
           "a dead holder's daemon still running is ended" >:: test_daemon_ended;
           "gamepilot_daemon.exe is a daemon too" >:: test_windows_name;
           "a PID another program has now is kept" >:: test_reused_pid_kept;
           "a PID no process has is left" >:: test_gone_pid;
           "a holder with no daemon ends none" >:: test_no_daemon;
           "no claim left behind ends none" >:: test_nothing_left;
         ])

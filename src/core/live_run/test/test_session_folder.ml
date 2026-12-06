(* Daemon_process.session_folder: each manual session's daemon gets a folder
   of its own, its run folder, so two consoles never share one watch log and
   frames (the hub showed console B's screen for console A). *)

open OUnit2
open Matchers

let log_dir () = Filename.temp_dir "gamepilot-session-folder" ""

let tests =
  [
    ( "the folder is NAME's own under the log dir, and made" >:: fun _ ->
      let log_dir = log_dir () in
      let dir = Daemon_process.session_folder ~log_dir "manual-console-a" in
      assert_that dir
        (equal_to ~printer:Fun.id
           (Filename.concat log_dir "gamepilot-manual-console-a"));
      assert_that (Sys.is_directory dir) (equal_to ~printer:string_of_bool true)
    );
    ( "two consoles' sessions get two folders" >:: fun _ ->
      let log_dir = log_dir () in
      let a = Daemon_process.session_folder ~log_dir "manual-console-a" in
      let b = Daemon_process.session_folder ~log_dir "manual-console-b" in
      assert_that (a = b) (equal_to ~printer:string_of_bool false) );
    ( "an existing folder is kept" >:: fun _ ->
      let log_dir = log_dir () in
      let first = Daemon_process.session_folder ~log_dir "park" in
      let again = Daemon_process.session_folder ~log_dir "park" in
      assert_that again (equal_to ~printer:Fun.id first) );
  ]

let () = run_test_tt_main ("session_folder" >::: tests)

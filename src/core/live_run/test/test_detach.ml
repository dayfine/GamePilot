(* Detach: the PowerShell command line it builds on Windows, and a real
   detached start of detached_child.exe (a fork in a new session on POSIX,
   Start-Process on Windows), its arguments arriving whole and its output in
   the log. No fakes. *)

open OUnit2
open Matchers

let test_quotes_doubled _ =
  assert_that
    (Detach.powershell_args ~exe:"C:\\gp\\gamepilot.exe" ~args:[ "it's" ]
       ~log:"C:\\runs\\a.out")
    (elements_are
       [
         equal_to "-NoProfile";
         equal_to "-NonInteractive";
         equal_to "-Command";
         contains_substring {|-ArgumentList '"it''s"'|};
       ])

let test_hidden_window _ =
  assert_that
    (Detach.powershell_args ~exe:"gp.exe" ~args:[] ~log:"a.out")
    (elements_are
       [ __; __; __; contains_substring "Start-Process -WindowStyle Hidden" ])

let child = Filename.concat (Sys.getcwd ()) ("detached_child" ^ ".exe")

let rec wait_for path deadline =
  let text =
    if Sys.file_exists path then
      In_channel.with_open_bin path In_channel.input_all
    else ""
  in
  if
    String.ends_with ~suffix:"done" (String.trim text)
    || Unix.gettimeofday () > deadline
  then text
  else (
    Unix.sleepf 0.1;
    wait_for path deadline)

let test_detached_output _ =
  let log = Filename.temp_file "detach_" ".out" in
  assert_that
    (Detach.spawn ~exe:child ~args:[ "--from"; "two words" ] ~log)
    is_ok;
  assert_that
    (String.split_on_char '\n'
       (String.trim (wait_for log (Unix.gettimeofday () +. 20.)))
    |> List.map String.trim)
    (elements_are [ equal_to "--from"; equal_to "two words"; equal_to "done" ])

let () =
  run_test_tt_main
    ("detach"
    >::: [
           "a quote is doubled for PowerShell" >:: test_quotes_doubled;
           "Start-Process hides the window" >:: test_hidden_window;
           "a detached child gets its arguments whole and logs"
           >:: test_detached_output;
         ])

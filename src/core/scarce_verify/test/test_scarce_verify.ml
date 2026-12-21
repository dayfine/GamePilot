(* Scarce_verify.ask_script: the gate's verify answer read from a script's exit
   and output, with stand-in scripts in a temp folder (the real gate is never
   run here). *)

open OUnit2
open Matchers
open Scarce_verify

let with_script body text =
  let path = Filename.temp_file "scarce_verify_" ".sh" in
  Out_channel.with_open_bin path (fun oc -> output_string oc text);
  let result = body path in
  Sys.remove path;
  result

(* The test's own environment (so [sh] is found, on Windows too) and [extra]. *)
let ask ?(extra = [||]) text =
  let env = Array.append (Unix.environment ()) extra in
  with_script
    (fun path -> ask_script ~env path ~command:"gamepilot run" "console-a")
    text

let test_exit_0_allows _ = assert_that (ask "exit 0\n") (equal_to Allowed)

let test_exit_3_refuses_with_its_reason _ =
  assert_that
    (ask "echo 'no launch. Fix: start it through the gate' >&2\nexit 3\n")
    (equal_to (Refused "no launch. Fix: start it through the gate"))

let test_other_exit_is_unasked _ =
  assert_that
    (ask "echo broken\nexit 2\n")
    (equal_to (Unasked "dev/lib/scarce-run.sh verify: exit 2: broken"))

let test_arguments_and_environment _ =
  let script =
    "[ \"$1 $2 $3 $4 $5\" = 'verify --resource console-a --command gamepilot \
     run' ] || exit 9\n\
     [ \"$SCARCE_RUN_ID\" = launch-7 ] || exit 8\n\
     exit 0\n"
  in
  assert_that
    (ask ~extra:[| "SCARCE_RUN_ID=launch-7" |] script)
    (equal_to Allowed)

let test_missing_script_is_unasked _ =
  match
    ask_script ~env:[||] "/nonexistent/scarce-run.sh" ~command:"c" "console-a"
  with
  | Unasked _ -> ()
  | Allowed | Refused _ -> assert_failure "a missing script is not an answer"

let () =
  run_test_tt_main
    ("scarce_verify"
    >::: [
           "exit 0 allows" >:: test_exit_0_allows;
           "exit 3 refuses with its reason"
           >:: test_exit_3_refuses_with_its_reason;
           "another exit is unasked" >:: test_other_exit_is_unasked;
           "arguments and environment" >:: test_arguments_and_environment;
           "a missing script is unasked" >:: test_missing_script_is_unasked;
         ])

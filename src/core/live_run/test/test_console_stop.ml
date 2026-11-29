(* Console_stop: a holder in its own process (stop_holder.exe, started with
   create_process so it runs on Windows too) that ends when asked, one that is
   wedged and must be forced, --force, and a free console. The holders have no
   daemon, so the daemon's Stop is only logged. *)

open OUnit2
open Matchers
module Claim = Console_claim.Claim

let temp_root () =
  let root = Filename.temp_file "console_stop_" "" in
  Sys.remove root;
  Unix.mkdir root 0o755;
  root

let holder_exe = Filename.concat Filename.current_dir_name "stop_holder.exe"

(* Short waits: a test should not take the design's 10 s. *)
let quick : Console_stop.timing =
  { grace_s = 2.; kill_after_s = 1.; poll_s = 0.05 }

(* stop_holder.exe holding console A under a fresh root in [mode]; the body
   gets the root; the holder is reaped after. *)
let with_holder mode body =
  let root = temp_root () in
  let from_child, child_out = Unix.pipe ~cloexec:true () in
  let pid =
    Unix.create_process holder_exe
      [| holder_exe; root; "A"; mode |]
      Unix.stdin child_out Unix.stderr
  in
  Unix.close child_out;
  let ic = Unix.in_channel_of_descr from_child in
  assert_that (String.trim (input_line ic)) (equal_to "held");
  Fun.protect
    ~finally:(fun () ->
      ignore (Unix.waitpid [] pid);
      close_in ic)
    (fun () -> body root)

let stop ?(force = false) root =
  Console_stop.stop ~timing:quick ~root "A" ~owner:"tester" ~force ~log:ignore

let test_cooperative_exits _ =
  with_holder "cooperative" (fun root ->
      assert_that (stop root) (is_ok_and_holds (equal_to Console_stop.Exited)))

let test_wedged_forced _ =
  with_holder "wedged" (fun root ->
      assert_that (stop root) (is_ok_and_holds (equal_to Console_stop.Forced)))

let test_forced_frees _ =
  with_holder "wedged" (fun root ->
      ignore (stop root);
      assert_that (Claim.read ~root "A") (equal_to Claim.Free))

let test_force_at_once _ =
  with_holder "cooperative" (fun root ->
      assert_that (stop ~force:true root)
        (is_ok_and_holds (equal_to Console_stop.Forced)))

let test_free_console _ =
  assert_that
    (stop (temp_root ()))
    (is_error_and_holds (equal_to "console A is free"))

let () =
  run_test_tt_main
    ("console_stop"
    >::: [
           "a holder that honors the stop exits" >:: test_cooperative_exits;
           "a wedged holder is forced" >:: test_wedged_forced;
           "a forced holder frees the console" >:: test_forced_frees;
           "--force kills at once" >:: test_force_at_once;
           "stopping a free console is an error" >:: test_free_console;
         ])

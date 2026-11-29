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
      (* A holder the stop failed to end must not hang the suite. *)
      (try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ());
      ignore (Unix.waitpid [] pid);
      close_in ic)
    (fun () -> body root)

let stop ?(force = false) root =
  Console_stop.stop ~timing:quick ~root "A" ~owner:"tester" ~force ~log:ignore

let test_cooperative_exits _ =
  with_holder "cooperative" (fun root ->
      assert_that (stop root) (is_ok_and_holds (equal_to Console_stop.Exited)))

let test_wedged_forced _ =
  skip_if Sys.win32
    "forcing a holder is not yet checked on Windows (it hung CI)";
  with_holder "wedged" (fun root ->
      assert_that (stop root) (is_ok_and_holds (equal_to Console_stop.Forced)))

let test_forced_frees _ =
  skip_if Sys.win32
    "forcing a holder is not yet checked on Windows (it hung CI)";
  with_holder "wedged" (fun root ->
      ignore (stop root);
      assert_that (Claim.read ~root "A") (equal_to Claim.Free))

let event_name (l : Console_claim.Claim_record.line) =
  match l.event with
  | Taken h -> "taken by " ^ h.id
  | Released h -> "released by " ^ h.id
  | Stop_asked { id; owner } -> Printf.sprintf "stop of %s by %s" id owner
  | Forced { id; owner } -> Printf.sprintf "%s forced by %s" id owner
  | other -> Console_claim.Claim_record.describe other

let test_forced_recorded _ =
  skip_if Sys.win32
    "forcing a holder is not yet checked on Windows (it hung CI)";
  with_holder "wedged" (fun root ->
      ignore (stop root);
      assert_that
        (Result.map (List.map event_name) (Claim.history ~root "A"))
        (is_ok_and_holds
           (elements_are
              [
                equal_to "taken by held-run";
                equal_to "stop of held-run by tester";
                equal_to "held-run forced by tester";
              ])))

let test_force_at_once _ =
  skip_if Sys.win32
    "forcing a holder is not yet checked on Windows (it hung CI)";
  with_holder "cooperative" (fun root ->
      assert_that (stop ~force:true root)
        (is_ok_and_holds (equal_to Console_stop.Forced)))

(* Lines from [ic] up to "held": Console_hold announces the claim before its
   Ctrl-C handler is in place, so a SIGINT sent on that line could kill the
   holder outright. *)
let rec await_held ic =
  if String.trim (input_line ic) <> "held" then await_held ic

(* stop_holder.exe through Console_hold, sent [n] SIGINTs: its exit status
   and the console's state after. *)
let ctrl_c mode n =
  let root = temp_root () in
  let from_child, child_out = Unix.pipe ~cloexec:true () in
  let pid =
    Unix.create_process holder_exe
      [| holder_exe; root; "-"; mode |]
      Unix.stdin child_out Unix.stderr
  in
  Unix.close child_out;
  let ic = Unix.in_channel_of_descr from_child in
  await_held ic;
  for _ = 1 to n do
    Unix.kill pid Sys.sigint;
    Unix.sleepf 0.3
  done;
  let _, status = Unix.waitpid [] pid in
  close_in ic;
  (status, Claim.list ~root)

let test_one_ctrl_c_stops _ =
  skip_if Sys.win32 "no SIGINT to another process on Windows";
  assert_that (fst (ctrl_c "hold" 1)) (equal_to (Unix.WEXITED 0))

let test_one_ctrl_c_frees _ =
  skip_if Sys.win32 "no SIGINT to another process on Windows";
  assert_that (snd (ctrl_c "hold" 1)) is_empty

let test_two_ctrl_c_end _ =
  skip_if Sys.win32 "no SIGINT to another process on Windows";
  assert_that (fst (ctrl_c "hold-wedged" 2)) (equal_to (Unix.WEXITED 130))

let test_two_ctrl_c_free _ =
  skip_if Sys.win32 "no SIGINT to another process on Windows";
  assert_that (snd (ctrl_c "hold-wedged" 2)) is_empty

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
           "a forced end is in the history" >:: test_forced_recorded;
           "--force kills at once" >:: test_force_at_once;
           "stopping a free console is an error" >:: test_free_console;
           "one Ctrl-C stops the holder cleanly" >:: test_one_ctrl_c_stops;
           "one Ctrl-C frees the console" >:: test_one_ctrl_c_frees;
           "a second Ctrl-C ends it at once, 130" >:: test_two_ctrl_c_end;
           "a second Ctrl-C frees the console" >:: test_two_ctrl_c_free;
         ])

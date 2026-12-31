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

(* Holds a Session claim on console A in this process and runs stop_holder.exe
   as a Run_slot holder in [mode], passing (root, session_held, child_ic) to
   [body]. *)
let with_session_and_slot mode body =
  let root = temp_root () in
  let session =
    match
      Claim.take ~root "A" ~kind:Console_claim.Claim_record.Session ~id:"sess-1"
        ~owner:"hub"
    with
    | Ok h -> h
    | Error e -> failwith e
  in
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
      (try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ());
      ignore (Unix.waitpid [] pid);
      close_in ic;
      Claim.release session)
    (fun () -> body root session ic)

let claim_stop_path root key = Filename.concat (Filename.concat root key) "stop"

let assert_session_intact root session =
  assert_that (Claim.stop_requested session) (equal_to false);
  assert_that (Sys.file_exists (claim_stop_path root "A")) (equal_to false);
  assert_that (Claim.read ~root "A")
    (matching ~msg:"Held Session"
       (function
         | Claim.Held { holder = { kind = Session; id; _ }; stop_asked_by; _ }
           ->
             Some (id, stop_asked_by)
         | _ -> None)
       (pair (equal_to "sess-1") is_none))

let test_slot_cooperative_stop _ =
  with_session_and_slot "slot-cooperative" (fun root session ic ->
      assert_that (stop root) (is_ok_and_holds (equal_to Console_stop.Exited));
      assert_that (String.trim (input_line ic)) (equal_to "stopped_by:tester");
      assert_that (Run_slot.read ~root "A") is_none;
      assert_session_intact root session)

let test_slot_wedged_forced_keeps_session _ =
  skip_if Sys.win32
    "forcing a holder is not yet checked on Windows (it hung CI)";
  with_session_and_slot "slot-wedged" (fun root session _ ->
      assert_that (stop root) (is_ok_and_holds (equal_to Console_stop.Forced));
      assert_that (Run_slot.read ~root "A") is_none;
      assert_that (Run_slot.stop_requested ~root "A") (equal_to true);
      assert_session_intact root session)

let test_slot_force_at_once_keeps_session _ =
  skip_if Sys.win32
    "forcing a holder is not yet checked on Windows (it hung CI)";
  with_session_and_slot "slot-cooperative" (fun root session _ ->
      assert_that (stop ~force:true root)
        (is_ok_and_holds (equal_to Console_stop.Forced));
      assert_that (Run_slot.read ~root "A") is_none;
      assert_session_intact root session)

let test_slot_hand_cooperative_stop _ =
  with_session_and_slot "slot-hand-cooperative" (fun root session ic ->
      assert_that (stop ~force:true root)
        (is_ok_and_holds (equal_to Console_stop.Exited));
      assert_that (String.trim (input_line ic)) (equal_to "stopped_by:tester");
      assert_that (Run_slot.read ~root "A") is_none;
      assert_session_intact root session)

let test_slot_hand_wedged_not_killed _ =
  let fast : Console_stop.timing =
    { grace_s = 0.2; kill_after_s = 0.1; poll_s = 0.05 }
  in
  with_session_and_slot "slot-hand-wedged" (fun root session _ ->
      assert_that
        (Console_stop.stop ~timing:fast ~root "A" ~owner:"tester" ~force:true
           ~log:ignore)
        (is_error_and_holds (contains_substring "did not release"));
      assert_that (Run_slot.read ~root "A") (is_some_and __);
      assert_session_intact root session)

let test_find_run_key_prefers_slot_and_falls_back_to_claim _ =
  let root = temp_root () in
  let legacy =
    Result.get_ok
      (Claim.take ~root "legacy" ~kind:Console_claim.Claim_record.Run
         ~id:"shared-id" ~owner:"tester")
  in
  let hand =
    Result.get_ok
      (Run_slot.acquire ~root "hand-c" ~kind:Run_slot.Hand ~id:"shared-id"
         ~owner:"alice" ())
  in
  let run_slot =
    Result.get_ok
      (Run_slot.acquire ~root "slot-c" ~kind:Run_slot.Run ~id:"slot-only"
         ~owner:"bob" ())
  in
  Fun.protect
    ~finally:(fun () ->
      Run_slot.release run_slot;
      Run_slot.release hand;
      Claim.release legacy)
    (fun () ->
      assert_that
        (Console_stop.find_run_key ~root "slot-only")
        (is_some_and (equal_to "slot-c"));
      (* Hand slot with same ID is skipped; legacy Run claim is found. *)
      assert_that
        (Console_stop.find_run_key ~root "shared-id")
        (is_some_and (equal_to "legacy"));
      assert_that (Console_stop.find_run_key ~root "missing") is_none;
      let run_override =
        Result.get_ok
          (Run_slot.acquire ~root "slot-override" ~kind:Run_slot.Run
             ~id:"shared-id" ~owner:"carol" ())
      in
      Fun.protect
        ~finally:(fun () -> Run_slot.release run_override)
        (fun () ->
          assert_that
            (Console_stop.find_run_key ~root "shared-id")
            (is_some_and (equal_to "slot-override"))))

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
           "stopping a Run_slot writes slot.stop and leaves session intact"
           >:: test_slot_cooperative_stop;
           "forcing a wedged Run_slot frees slot and leaves session intact"
           >:: test_slot_wedged_forced_keeps_session;
           "--force on a Run_slot kills slot only and leaves session intact"
           >:: test_slot_force_at_once_keeps_session;
           "stopping a Hand slot waits for release even with --force"
           >:: test_slot_hand_cooperative_stop;
           "forcing a wedged Hand slot does not kill its process"
           >:: test_slot_hand_wedged_not_killed;
           "find_run_key prefers Run_slot and falls back to legacy Claim"
           >:: test_find_run_key_prefers_slot_and_falls_back_to_claim;
         ])

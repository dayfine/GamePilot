(* Run_slot: acquiring, reading, releasing, stopping, and scanning per-console
   run slots in a temporary folder, including cross-process contention and a
   crashed holder via hold_slot.exe (started with create_process so it runs on
   Windows too). No fakes: all slots are real files and OS locks under a
   temporary directory. *)

open OUnit2
open Matchers

type kind = Run_slot.kind = Run | Hand [@@deriving show]

type info = Run_slot.info = private {
  kind : kind;
  id : string;
  owner : string;
  pid : int;
  run_folder : string option;
  since : string;
}
[@@deriving test_matcher, show]

let temp_root () =
  let root = Filename.temp_file "run_slot_" "" in
  Sys.remove root;
  root

let slot_file root key = Filename.concat (Filename.concat root key) "slot.json"
let stop_file root key = Filename.concat (Filename.concat root key) "slot.stop"
let str_eq = equal_to ~printer:Fun.id
let int_eq = equal_to ~printer:string_of_int
let bool_eq = equal_to ~printer:string_of_bool
let kind_eq = equal_to ~printer:show_kind

let is_iso_utc s =
  String.length s = 20
  && s.[4] = '-'
  && s.[7] = '-'
  && s.[10] = 'T'
  && s.[13] = ':'
  && s.[16] = ':'
  && s.[19] = 'Z'

let match_holder ~kind ~id ~owner ~run_folder ?(pid = __) () =
  match_info ~kind:(kind_eq kind) ~id:(str_eq id) ~owner:(str_eq owner) ~pid
    ~run_folder ~since:(fun s -> assert_that (is_iso_utc s) (bool_eq true))

let match_busy matcher : Run_slot.acquire_error matcher =
  matching ~msg:"Busy"
    (function Run_slot.Busy info -> Some info | Run_slot.Io _ -> None)
    matcher

let match_io matcher : Run_slot.acquire_error matcher =
  matching ~msg:"Io"
    (function Run_slot.Io msg -> Some msg | Run_slot.Busy _ -> None)
    matcher

let test_acquire_read_release_run _ =
  let root = temp_root () in
  let folder = "/runs/2026-12-31-mail-1" in
  let res =
    Run_slot.acquire ~run_folder:folder ~root "console-a" ~kind:Run_slot.Run
      ~id:"run-1" ~owner:"tester" ()
  in
  assert_that res
    (is_ok_and_holds (fun h ->
         assert_that (Run_slot.key h) (str_eq "console-a");
         assert_that (Run_slot.root h) (str_eq root);
         assert_that
           (Run_slot.read ~root "console-a")
           (is_some_and
              (match_holder ~kind:Run ~id:"run-1" ~owner:"tester"
                 ~pid:(int_eq (Unix.getpid ()))
                 ~run_folder:(is_some_and (str_eq folder))
                 ()));
         Run_slot.release h;
         Run_slot.release h));
  assert_that (Run_slot.read ~root "console-a") is_none

let test_acquire_read_release_hand _ =
  let root = temp_root () in
  let res =
    Run_slot.acquire ~root "console-a" ~kind:Run_slot.Hand ~id:"hand-7"
      ~owner:"alice" ()
  in
  assert_that res
    (is_ok_and_holds (fun h ->
         assert_that
           (Run_slot.read ~root "console-a")
           (is_some_and
              (match_holder ~kind:Hand ~id:"hand-7" ~owner:"alice"
                 ~pid:(int_eq (Unix.getpid ()))
                 ~run_folder:is_none ()));
         Run_slot.release h));
  assert_that (Run_slot.read ~root "console-a") is_none

let test_contention_same_process _ =
  let root = temp_root () in
  let first =
    Run_slot.acquire ~root "console-a" ~kind:Run_slot.Run ~id:"run-1"
      ~owner:"alice" ()
  in
  assert_that first
    (is_ok_and_holds (fun h ->
         Fun.protect
           ~finally:(fun () -> Run_slot.release h)
           (fun () ->
             let second =
               Run_slot.acquire ~root "console-a" ~kind:Run_slot.Hand
                 ~id:"hand-2" ~owner:"bob" ()
             in
             assert_that second
               (is_error_and_holds
                  (match_busy
                     (match_holder ~kind:Run ~id:"run-1" ~owner:"alice"
                        ~run_folder:is_none ()))))))

let test_invalid_key_rejected _ =
  let root = temp_root () in
  assert_that
    (Run_slot.acquire ~root "a/b" ~kind:Run_slot.Run ~id:"run-1" ~owner:"alice"
       ())
    (is_error_and_holds (match_io (contains_substring "not a console ID")))

let test_stale_slot_json_ignored _ =
  let root = temp_root () in
  let res =
    Run_slot.acquire ~root "console-a" ~kind:Run_slot.Run ~id:"dead-run"
      ~owner:"ghost" ()
  in
  assert_that res
    (is_ok_and_holds (fun h ->
         let kept =
           In_channel.with_open_bin
             (slot_file root "console-a")
             In_channel.input_all
         in
         Run_slot.release h;
         Out_channel.with_open_bin (slot_file root "console-a") (fun oc ->
             output_string oc kept)));
  assert_that (Run_slot.read ~root "console-a") is_none;
  assert_that (Run_slot.find_run ~root "dead-run") is_none;
  assert_that
    (Run_slot.request_stop ~root "console-a" ~owner:"phone")
    (is_error_and_holds (contains_substring "no active slot"))

let test_stop_lifecycle _ =
  let root = temp_root () in
  assert_that
    (Run_slot.request_stop ~root "console-a" ~owner:"phone")
    (is_error_and_holds (contains_substring "no active slot"));
  let res =
    Run_slot.acquire ~root "console-a" ~kind:Run_slot.Run ~id:"run-1"
      ~owner:"alice" ()
  in
  assert_that res
    (is_ok_and_holds (fun h ->
         Fun.protect
           ~finally:(fun () -> Run_slot.release h)
           (fun () ->
             assert_that
               (Run_slot.stop_requested ~root "console-a")
               (bool_eq false);
             assert_that (Run_slot.stop_owner ~root "console-a") is_none;
             assert_that
               (Run_slot.request_stop ~root "console-a" ~owner:"phone")
               (is_ok_and_holds
                  (match_holder ~kind:Run ~id:"run-1" ~owner:"alice"
                     ~run_folder:is_none ()));
             assert_that
               (Run_slot.stop_requested ~root "console-a")
               (bool_eq true);
             assert_that
               (Run_slot.stop_owner ~root "console-a")
               (is_some_and (str_eq "phone"));
             assert_that (Run_slot.clear_stop ~root "console-a") is_ok;
             assert_that
               (Run_slot.stop_requested ~root "console-a")
               (bool_eq false);
             assert_that (Run_slot.clear_stop ~root "console-a") is_ok)))

let test_acquire_clears_stale_stop _ =
  let root = temp_root () in
  let dir = Filename.concat root "console-a" in
  Sys.mkdir root 0o755;
  Sys.mkdir dir 0o755;
  Out_channel.with_open_bin (stop_file root "console-a") (fun oc ->
      output_string oc "old-owner");
  assert_that (Run_slot.stop_requested ~root "console-a") (bool_eq true);
  let res =
    Run_slot.acquire ~root "console-a" ~kind:Run_slot.Run ~id:"run-fresh"
      ~owner:"alice" ()
  in
  assert_that res
    (is_ok_and_holds (fun h ->
         Fun.protect
           ~finally:(fun () -> Run_slot.release h)
           (fun () ->
             assert_that
               (Run_slot.stop_requested ~root "console-a")
               (bool_eq false))))

let test_find_run_across_consoles _ =
  let root = temp_root () in
  let run_a =
    Run_slot.acquire ~root "console-a" ~kind:Run_slot.Hand ~id:"shared-id"
      ~owner:"alice" ()
  in
  let run_b =
    Run_slot.acquire ~root "console-b" ~kind:Run_slot.Run ~id:"run-b"
      ~owner:"bob" ()
  in
  let run_c =
    Run_slot.acquire ~root "console-c" ~kind:Run_slot.Run ~id:"shared-id"
      ~owner:"carol" ()
  in
  let release_ok = Result.iter Run_slot.release in
  Fun.protect
    ~finally:(fun () ->
      release_ok run_a;
      release_ok run_b;
      release_ok run_c)
    (fun () ->
      assert_that
        (Run_slot.find_run ~root "run-b")
        (is_some_and (fun (key, info) ->
             assert_that key (str_eq "console-b");
             assert_that info
               (match_holder ~kind:Run ~id:"run-b" ~owner:"bob"
                  ~run_folder:is_none ())));
      assert_that
        (Run_slot.find_run ~root "shared-id")
        (is_some_and (fun (key, info) ->
             assert_that key (str_eq "console-c");
             assert_that info
               (match_holder ~kind:Run ~id:"shared-id" ~owner:"carol"
                  ~run_folder:is_none ())));
      assert_that (Run_slot.find_run ~root "missing") is_none;
      assert_that
        (List.map fst (Run_slot.list ~root))
        (elements_are
           [ str_eq "console-a"; str_eq "console-b"; str_eq "console-c" ]))

let test_with_slot_normal_return _ =
  let root = temp_root () in
  let result =
    Run_slot.with_slot ~root "console-a" ~kind:Run_slot.Run ~id:"run-ok"
      ~owner:"alice" (fun h ->
        assert_that
          (Run_slot.read ~root "console-a")
          (is_some_and
             (match_holder ~kind:Run ~id:"run-ok" ~owner:"alice"
                ~run_folder:is_none ()));
        (Run_slot.info h).id)
  in
  assert_that result (is_ok_and_holds (str_eq "run-ok"));
  assert_that (Run_slot.read ~root "console-a") is_none

let test_with_slot_releases_on_exception _ =
  let root = temp_root () in
  let raised =
    try
      ignore
        (Run_slot.with_slot ~root "console-a" ~kind:Run_slot.Run ~id:"run-exn"
           ~owner:"alice" (fun _ -> raise Exit));
      false
    with Exit -> true
  in
  assert_that raised (bool_eq true);
  assert_that (Run_slot.read ~root "console-a") is_none

let holder_exe = Filename.concat Filename.current_dir_name "hold_slot.exe"

(* hold_slot.exe holding console-a under [root] while [body] runs; closes its
   stdin to end it cleanly ("release") or without releasing ("crash"). *)
let with_other_process ~mode body =
  let root = temp_root () in
  Unix.mkdir root 0o755;
  let child_in, to_child = Unix.pipe ~cloexec:true () in
  let from_child, child_out = Unix.pipe ~cloexec:true () in
  let proc =
    Unix.create_process holder_exe
      [| holder_exe; root; "console-a"; "run"; "other-run"; "other"; mode |]
      child_in child_out Unix.stderr
  in
  Unix.close child_in;
  Unix.close child_out;
  let ic = Unix.in_channel_of_descr from_child in
  let started = String.trim (input_line ic) in
  let finish () =
    Unix.close to_child;
    ignore (Unix.waitpid [] proc);
    close_in ic
  in
  Fun.protect ~finally:finish (fun () ->
      let child_pid =
        match String.split_on_char ' ' started with
        | [ "held"; raw ] -> int_of_string_opt raw
        | _ -> None
      in
      assert_that child_pid (is_some_and __);
      body root (Option.get child_pid));
  root

let test_other_process_contention _ =
  ignore
    (with_other_process ~mode:"release" (fun root pid ->
         assert_that
           (Run_slot.read ~root "console-a")
           (is_some_and
              (match_holder ~kind:Run ~id:"other-run" ~owner:"other"
                 ~pid:(int_eq pid) ~run_folder:is_none ()));
         assert_that
           (Run_slot.acquire ~root "console-a" ~kind:Run_slot.Run ~id:"mine"
              ~owner:"me" ())
           (is_error_and_holds
              (match_busy
                 (match_holder ~kind:Run ~id:"other-run" ~owner:"other"
                    ~pid:(int_eq pid) ~run_folder:is_none ())))))

let test_crashed_process_frees_slot _ =
  let root = with_other_process ~mode:"crash" (fun _ _ -> ()) in
  assert_that (Sys.file_exists (slot_file root "console-a")) (bool_eq true);
  assert_that (Run_slot.read ~root "console-a") is_none;
  assert_that
    (Run_slot.with_slot ~root "console-a" ~kind:Run_slot.Run ~id:"after-crash"
       ~owner:"me" (fun h -> (Run_slot.info h).id))
    (is_ok_and_holds (str_eq "after-crash"))

let () =
  run_test_tt_main
    ("run_slot"
    >::: [
           "acquire, read, and release a Run slot"
           >:: test_acquire_read_release_run;
           "acquire, read, and release a Hand slot"
           >:: test_acquire_read_release_hand;
           "second acquire in the same process returns Busy with holder info"
           >:: test_contention_same_process;
           "invalid console key returns Io error" >:: test_invalid_key_rejected;
           "stale slot.json is ignored when slot.lock is unheld"
           >:: test_stale_slot_json_ignored;
           "request_stop, stop_requested, stop_owner, and clear_stop lifecycle"
           >:: test_stop_lifecycle;
           "fresh acquire clears a stale slot.stop"
           >:: test_acquire_clears_stale_stop;
           "find_run scans consoles and matches Run slots only"
           >:: test_find_run_across_consoles;
           "with_slot releases after a normal return"
           >:: test_with_slot_normal_return;
           "with_slot releases when the body raises"
           >:: test_with_slot_releases_on_exception;
           "another process holding the slot is seen and returns Busy"
           >:: test_other_process_contention;
           "a crashed holder frees the lock even with stale slot.json left"
           >:: test_crashed_process_frees_slot;
         ])

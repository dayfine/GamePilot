(* Console_claim: taking, reading, stopping and releasing a console's claim in
   a temporary folder; a second process holding it (hold_claim.exe, started
   with create_process so it runs on Windows too); a claim.json left by a
   holder that died; the claim keys; and who an owner is. No fakes: the
   claims are real files and locks under the temporary folder. *)

open OUnit2
open Matchers
open Console_claim
module R = Claim_record

(* Re-declared so [ppx_test_matcher] derives [match_holder] and [match_view]. *)
type daemon = R.daemon = {
  pid : int;
  port : int;
  watch_port : int option;
  watch_token : string option;
  log_dir : string;
  daemon_mtime : float option;
}
[@@deriving test_matcher]

type holder = R.holder = {
  kind : R.kind;
  id : string;
  owner : string;
  pid : int;
  since_ms : int;
  daemon : R.daemon option;
  args : string list;
}
[@@deriving test_matcher]

type view = Claim.view = {
  key : string;
  holder : R.holder;
  stop_asked_by : string option;
}
[@@deriving test_matcher]

let temp_root () =
  let root = Filename.temp_file "console_claim_" "" in
  Sys.remove root;
  root

let take root ?(id = "run-1") () =
  Claim.take ~root "A" ~kind:R.Run ~id ~owner:"tester"

(* The body with a claim on console A under a fresh root, released after. *)
let holding body =
  let root = temp_root () in
  match take root () with
  | Error e -> assert_failure e
  | Ok held ->
      Fun.protect
        ~finally:(fun () -> Claim.release held)
        (fun () -> body root held)

let held_by ?(stop_asked_by = is_none) ~id ~owner : Claim.state matcher =
  matching ~msg:"Held"
    (function Claim.Held v -> Some v | _ -> None)
    (match_view ~key:(equal_to "A")
       ~holder:
         (match_holder ~kind:(equal_to R.Run) ~id:(equal_to id)
            ~owner:(equal_to owner) ~pid:__ ~since_ms:__ ~daemon:__ ~args:__)
       ~stop_asked_by)

let is_free : Claim.state matcher = equal_to Claim.Free

let test_take_read _ =
  holding (fun root _ ->
      assert_that (Claim.read ~root "A") (held_by ~id:"run-1" ~owner:"tester"))

let session_flags =
  [ "--daemon"; "/opt/gp/gamepilot_daemon"; "--listen"; "0.0.0.0" ]

let read_args root =
  match Claim.read ~root "A" with
  | Claim.Held v -> Some v.holder.args
  | _ -> None

let test_session_args_read_back _ =
  let root = temp_root () in
  match
    Claim.take ~args:session_flags ~root "A" ~kind:R.Session ~id:"manual-1"
      ~owner:"tester"
  with
  | Error e -> assert_failure e
  | Ok held ->
      let args = read_args root in
      Claim.release held;
      assert_that args (is_some_and (equal_to session_flags))

let test_claim_without_args _ =
  assert_that
    (R.holder_of_json
       (`Assoc
          [
            ("kind", `String "session");
            ("id", `String "manual-1");
            ("owner", `String "tester");
            ("pid", `Int 1);
            ("since_ms", `Int 0);
          ]))
    (is_ok_and_holds (field (fun (h : R.holder) -> h.args) (elements_are [])))

let test_release_frees _ =
  let root = temp_root () in
  (match take root () with
  | Ok held -> Claim.release held
  | Error e -> assert_failure e);
  assert_that (Claim.read ~root "A") is_free

let test_second_take_refused _ =
  holding (fun root _ ->
      assert_that (take root ~id:"run-2" ())
        (is_error_and_holds
           (equal_to "console A is already held by this process (run-1)")))

let test_not_asked_to_stop _ =
  holding (fun _ held ->
      assert_that (Claim.stop_requested held) (equal_to false))

let test_stop_reaches_holder _ =
  holding (fun root held ->
      ignore (Claim.request_stop ~root "A" ~owner:"phone");
      assert_that (Claim.stop_requested held) (equal_to true))

let test_stop_returns_holder _ =
  holding (fun root _ ->
      assert_that
        (Claim.request_stop ~root "A" ~owner:"phone")
        (is_ok_and_holds
           (field (fun (h : R.holder) -> h.id) (equal_to "run-1"))))

let test_stop_names_asker _ =
  holding (fun root _ ->
      ignore (Claim.request_stop ~root "A" ~owner:"phone");
      assert_that (Claim.read ~root "A")
        (held_by
           ~stop_asked_by:(is_some_and (equal_to "phone"))
           ~id:"run-1" ~owner:"tester"))

let test_stop_free_console _ =
  assert_that
    (Claim.request_stop ~root:(temp_root ()) "A" ~owner:"phone")
    (is_error_and_holds (equal_to "console A is free"))

let daemon : R.daemon =
  {
    pid = 42;
    port = 9000;
    watch_port = Some 8080;
    watch_token = Some "t";
    log_dir = "/runs/run-1";
    daemon_mtime = None;
  }

let test_daemon_mtime_round_trip _ =
  let mtime = 1700000000.5 in
  let d = { daemon with daemon_mtime = Some mtime } in
  let h : R.holder =
    {
      kind = R.Session;
      id = "manual-1";
      owner = "tester";
      pid = 1;
      since_ms = 0;
      daemon = Some d;
      args = [];
    }
  in
  let json = R.holder_json h in
  assert_that (R.holder_of_json json)
    (is_ok_and_holds
       (field
          (fun (h : R.holder) -> h.daemon)
          (is_some_and
             (match_daemon ~pid:(equal_to 42) ~port:(equal_to 9000)
                ~watch_port:(is_some_and (equal_to 8080))
                ~watch_token:(is_some_and (equal_to "t"))
                ~log_dir:(equal_to "/runs/run-1")
                ~daemon_mtime:(is_some_and (equal_to mtime))))))

let test_daemon_mtime_none_omitted _ =
  let h : R.holder =
    {
      kind = R.Session;
      id = "manual-1";
      owner = "tester";
      pid = 1;
      since_ms = 0;
      daemon = Some daemon;
      args = [];
    }
  in
  let daemon_fields =
    match R.holder_json h with
    | `Assoc fields -> (
        match List.assoc_opt "daemon" fields with
        | Some (`Assoc df) -> Some df
        | _ -> None)
    | _ -> None
  in
  assert_that daemon_fields
    (is_some_and (fun df ->
         assert_that (List.assoc_opt "daemon_mtime" df) is_none));
  assert_that
    (R.holder_of_json (R.holder_json h))
    (is_ok_and_holds
       (field
          (fun (h : R.holder) -> h.daemon)
          (is_some_and (field (fun (d : R.daemon) -> d.daemon_mtime) is_none))))

let test_daemon_json_compat _ =
  let legacy_json =
    `Assoc
      [
        ("kind", `String "session");
        ("id", `String "manual-1");
        ("owner", `String "tester");
        ("pid", `Int 1);
        ("since_ms", `Int 0);
        ( "daemon",
          `Assoc
            [
              ("pid", `Int 42);
              ("port", `Int 9000);
              ("watch_port", `Null);
              ("watch_token", `Null);
              ("log_dir", `String "/runs/run-1");
            ] );
      ]
  in
  assert_that
    (R.holder_of_json legacy_json)
    (is_ok_and_holds
       (field
          (fun (h : R.holder) -> h.daemon)
          (is_some_and (field (fun (d : R.daemon) -> d.daemon_mtime) is_none))));
  let int_mtime_json =
    `Assoc
      [
        ("kind", `String "session");
        ("id", `String "manual-1");
        ("owner", `String "tester");
        ("pid", `Int 1);
        ("since_ms", `Int 0);
        ( "daemon",
          `Assoc
            [
              ("pid", `Int 42);
              ("port", `Int 9000);
              ("log_dir", `String "/runs/run-1");
              ("daemon_mtime", `Int 1700000000);
            ] );
      ]
  in
  assert_that
    (R.holder_of_json int_mtime_json)
    (is_ok_and_holds
       (field
          (fun (h : R.holder) -> h.daemon)
          (is_some_and
             (field
                (fun (d : R.daemon) -> d.daemon_mtime)
                (is_some_and (equal_to 1700000000.))))))

let test_daemon_by_run_id _ =
  holding (fun root held ->
      assert_that (Claim.set_daemon held (Some daemon)) is_ok;
      assert_that
        (Claim.find_run ~root "run-1")
        (is_some_and
           (field
              (fun (v : Claim.view) -> v.holder.daemon)
              (equal_to (Some daemon)))))

let event_name (l : R.line) =
  match l.event with
  | R.Taken _ -> "taken"
  | R.Released _ -> "released"
  | R.Stop_asked { owner; _ } -> "stop by " ^ owner
  | R.Forced { owner; _ } -> "forced by " ^ owner
  | other -> R.describe other

let test_history _ =
  let root = temp_root () in
  (match take root () with
  | Error e -> assert_failure e
  | Ok held ->
      ignore (Claim.request_stop ~root "A" ~owner:"phone");
      Claim.release held);
  assert_that
    (Result.map (List.map event_name) (Claim.history ~root "A"))
    (is_ok_and_holds
       (elements_are
          [ equal_to "taken"; equal_to "stop by phone"; equal_to "released" ]))

let test_ask_stop_once _ =
  let root = temp_root () in
  (match take root () with
  | Error e -> assert_failure e
  | Ok held ->
      Claim.ask_stop held ~owner:"me (Ctrl-C)";
      Claim.ask_stop held ~owner:"me (Ctrl-C)";
      Claim.release held);
  assert_that
    (Result.map (List.map event_name) (Claim.history ~root "A"))
    (is_ok_and_holds
       (elements_are
          [
            equal_to "taken";
            equal_to "stop by me (Ctrl-C)";
            equal_to "released";
          ]))

let test_forced_in_history _ =
  let root = temp_root () in
  (match take root () with
  | Error e -> assert_failure e
  | Ok held -> Claim.release held);
  ignore (Claim.record_forced ~root "A" ~id:"run-1" ~owner:"phone");
  assert_that
    (Result.map (List.map event_name) (Claim.history ~root "A"))
    (is_ok_and_holds
       (elements_are
          [ equal_to "taken"; equal_to "released"; equal_to "forced by phone" ]))

let claim_file root = Filename.concat (Filename.concat root "A") "claim.json"

let test_dead_holder_frees _ =
  let root = temp_root () in
  match take root () with
  | Error e -> assert_failure e
  | Ok held ->
      let kept =
        In_channel.with_open_bin (claim_file root) In_channel.input_all
      in
      Claim.release held;
      Out_channel.with_open_bin (claim_file root) (fun oc ->
          output_string oc kept);
      assert_that (Claim.read ~root "A") is_free

(* A claim.json left as a dead holder leaves it: the next take finds it. *)
let left_by_dead_holder root =
  match take root ~id:"dead-run" () with
  | Error e -> assert_failure e
  | Ok held ->
      let kept =
        In_channel.with_open_bin (claim_file root) In_channel.input_all
      in
      Claim.release held;
      Out_channel.with_open_bin (claim_file root) (fun oc ->
          output_string oc kept)

let left_behind_id root =
  match take root () with
  | Error e -> assert_failure e
  | Ok held ->
      let left = Claim.left_behind held in
      Claim.release held;
      Option.map (fun (h : R.holder) -> h.id) left

let test_left_behind_found _ =
  let root = temp_root () in
  left_by_dead_holder root;
  assert_that (left_behind_id root) (is_some_and (equal_to "dead-run"))

let test_released_leaves_none _ =
  let root = temp_root () in
  (match take root ~id:"done-run" () with
  | Ok held -> Claim.release held
  | Error e -> assert_failure e);
  assert_that (left_behind_id root) is_none

let holder_exe = Filename.concat Filename.current_dir_name "hold_claim.exe"

(* hold_claim.exe holding console A under [root] while [body] runs: its first
   line ("held", trimmed of Windows' "\r") and its process, which releases the
   claim when its stdin closes. *)
let other_process body =
  let root = temp_root () in
  Unix.mkdir root 0o755;
  let child_in, to_child = Unix.pipe ~cloexec:true () in
  let from_child, child_out = Unix.pipe ~cloexec:true () in
  let pid =
    Unix.create_process holder_exe
      [| holder_exe; root; "A" |]
      child_in child_out Unix.stderr
  in
  Unix.close child_in;
  Unix.close child_out;
  let ic = Unix.in_channel_of_descr from_child in
  let started = String.trim (input_line ic) in
  let finish () =
    Unix.close to_child;
    ignore (Unix.waitpid [] pid);
    close_in ic
  in
  assert_that started (equal_to "held");
  Fun.protect ~finally:finish (fun () -> body root);
  root

let test_other_process_seen _ =
  ignore
    (other_process (fun root ->
         assert_that (Claim.read ~root "A")
           (held_by ~id:"other-run" ~owner:"other")))

let test_other_process_refuses _ =
  ignore
    (other_process (fun root ->
         assert_that (take root ())
           (is_error_and_holds
              (contains_substring "held by run other-run (owner other"))))

let test_other_process_exit_frees _ =
  let root = other_process ignore in
  assert_that (Claim.read ~root "A") is_free

let test_unread_claim_is_held _ =
  ignore
    (other_process (fun root ->
         Sys.remove (claim_file root);
         assert_that (Claim.read ~root "A")
           (matching ~msg:"Held_unread"
              (function Claim.Held_unread e -> Some e | _ -> None)
              __)))

let test_console_key _ =
  assert_that (Claim.key_of_console "A") (is_ok_and_holds (equal_to "A"))

let test_empty_key _ = assert_that (Claim.key_of_console "") is_error
let test_path_key _ = assert_that (Claim.key_of_console "a/b") is_error

let test_serial_key_prefix _ =
  assert_that (Claim.key_of_serial "/dev/cu.usbmodem1") (fun k ->
      assert_that (String.starts_with ~prefix:"serial-" k) (equal_to true))

let test_serial_keys_differ _ =
  assert_that
    (Claim.key_of_serial "COM3")
    (not_ (equal_to (Claim.key_of_serial "COM4")))

(* An environment of [pairs] only, standing in for the process's. *)
let getenv pairs name = List.assoc_opt name pairs
let agent = getenv [ (Owner.env, "agent-7"); ("USER", "tester") ]

let test_owner_flag _ =
  assert_that (Owner.current ~getenv:agent ~flag:"phone" ()) (equal_to "phone")

let test_owner_env _ =
  assert_that (Owner.current ~getenv:agent ()) (equal_to "agent-7")

let test_owner_empty_flag _ =
  assert_that (Owner.current ~getenv:agent ~flag:"" ()) (equal_to "agent-7")

let test_owner_os_user _ =
  assert_that
    (Owner.current ~getenv:(getenv [ ("USERNAME", "win-user") ]) ())
    (equal_to "win-user")

let test_owner_unknown _ =
  assert_that (Owner.current ~getenv:(getenv []) ()) (equal_to "unknown")

let () =
  run_test_tt_main
    ("console_claim"
    >::: [
           "take, then read the holder" >:: test_take_read;
           "a session's flags are read back from its claim"
           >:: test_session_args_read_back;
           "a claim written without flags reads as none"
           >:: test_claim_without_args;
           "release frees the console" >:: test_release_frees;
           "a second take in the same process is refused"
           >:: test_second_take_refused;
           "a new holder is not asked to stop" >:: test_not_asked_to_stop;
           "a stop request reaches the holder" >:: test_stop_reaches_holder;
           "a stop request returns the holder" >:: test_stop_returns_holder;
           "the claim names who asked to stop" >:: test_stop_names_asker;
           "stopping a free console is an error" >:: test_stop_free_console;
           "the holder's daemon is found by run ID" >:: test_daemon_by_run_id;
           "daemon_mtime round-trips in claim JSON"
           >:: test_daemon_mtime_round_trip;
           "daemon_mtime None is omitted from claim JSON"
           >:: test_daemon_mtime_none_omitted;
           "older claim JSON without daemon_mtime and integer mtime decode"
           >:: test_daemon_json_compat;
           "history keeps taken, stop and released" >:: test_history;
           "the holder's own stop is recorded once" >:: test_ask_stop_once;
           "a forced end is a history line" >:: test_forced_in_history;
           "a claim.json with no live holder reads as free"
           >:: test_dead_holder_frees;
           "the next take finds a dead holder's claim.json"
           >:: test_left_behind_found;
           "a released claim leaves nothing behind"
           >:: test_released_leaves_none;
           "another process's claim is seen" >:: test_other_process_seen;
           "another process's claim is refused" >:: test_other_process_refuses;
           "the console is free once that process exits"
           >:: test_other_process_exit_frees;
           "a live holder without claim.json is held, unread"
           >:: test_unread_claim_is_held;
           "a console ID is its key" >:: test_console_key;
           "an empty console ID is refused" >:: test_empty_key;
           "a console ID with a path separator is refused" >:: test_path_key;
           "a serial's key starts serial-" >:: test_serial_key_prefix;
           "two serials have two keys" >:: test_serial_keys_differ;
           "Owner: --owner wins" >:: test_owner_flag;
           "Owner: GAMEPILOT_OWNER next" >:: test_owner_env;
           "Owner: an empty --owner is skipped" >:: test_owner_empty_flag;
           "Owner: the OS user next" >:: test_owner_os_user;
           "Owner: unknown with none of them" >:: test_owner_unknown;
         ])

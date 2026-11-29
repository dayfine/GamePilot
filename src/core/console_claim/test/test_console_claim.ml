(* Console_claim: taking, reading, stopping and releasing a console's claim in
   a temporary folder; a second process (hold_claim.exe) holding it; and a
   claim.json left by a holder that died. *)

open Console_claim
module R = Claim_record

let temp_root () =
  let root = Filename.temp_file "console_claim_" "" in
  Sys.remove root;
  root

let take root ?(id = "run-1") () =
  Claim.take ~root "A" ~kind:R.Run ~id ~owner:"tester"

let shown = function
  | None -> "free"
  | Some (v : Claim.view) ->
      Printf.sprintf "%s %s by %s%s"
        (R.kind_name v.holder.kind)
        v.holder.id v.holder.owner
        (Option.fold ~none:"" ~some:(( ^ ) ", stop asked by ") v.stop_asked_by)

let take_and_read () =
  let root = temp_root () in
  match take root () with
  | Error e -> e
  | Ok held ->
      let read = shown (Claim.read ~root "A") in
      Claim.release held;
      read ^ "; after release " ^ shown (Claim.read ~root "A")

let second_take_refused () =
  let root = temp_root () in
  match take root () with
  | Error e -> e
  | Ok held ->
      let second = take root ~id:"run-2" () in
      Claim.release held;
      Result.fold ~ok:(fun _ -> "taken twice") ~error:Fun.id second

let stop_request () =
  let root = temp_root () in
  match take root () with
  | Error e -> e
  | Ok held ->
      let before = Claim.stop_requested held in
      let asked = Claim.request_stop ~root "A" ~owner:"phone" in
      let view = shown (Claim.read ~root "A") in
      let after = Claim.stop_requested held in
      Claim.release held;
      Printf.sprintf "%b %b %s; %s" before after
        (Result.fold ~ok:(fun (h : R.holder) -> h.id) ~error:Fun.id asked)
        view

let stop_free_console () =
  let root = temp_root () in
  Result.fold
    ~ok:(fun _ -> "asked")
    ~error:Fun.id
    (Claim.request_stop ~root "A" ~owner:"phone")

let daemon : R.daemon =
  {
    pid = 42;
    port = 9000;
    watch_url = Some "http://127.0.0.1:8080/";
    watch_token = Some "t";
    log_dir = "/runs/run-1";
  }

let set_daemon_read_back () =
  let root = temp_root () in
  match take root () with
  | Error e -> e
  | Ok held -> (
      let set = Claim.set_daemon held (Some daemon) in
      let found = Claim.find_run ~root "run-1" in
      Claim.release held;
      match (set, found) with
      | Error e, _ -> e
      | Ok (), Some { holder = { daemon = Some d; _ }; key; _ } ->
          Printf.sprintf "%s port %d" key d.port
      | Ok (), _ -> "no daemon")

let history_records () =
  let root = temp_root () in
  match take root () with
  | Error e -> e
  | Ok held -> (
      ignore (Claim.request_stop ~root "A" ~owner:"phone");
      Claim.release held;
      let name (l : R.line) =
        match l.event with
        | R.Taken _ -> "taken"
        | R.Released _ -> "released"
        | R.Stop_asked { owner; _ } -> "stop by " ^ owner
      in
      match Claim.history ~root "A" with
      | Ok lines -> String.concat ", " (List.map name lines)
      | Error e -> e)

let dead_holder_frees () =
  let root = temp_root () in
  match take root () with
  | Error e -> e
  | Ok held ->
      let claim = Filename.concat (Filename.concat root "A") "claim.json" in
      let kept = In_channel.with_open_bin claim In_channel.input_all in
      Claim.release held;
      Out_channel.with_open_bin claim (fun oc -> output_string oc kept);
      shown (Claim.read ~root "A")

let holder_exe = Filename.concat Filename.current_dir_name "hold_claim.exe"

let other_process () =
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
  let started =
    String.trim (input_line ic)
    (* "\r\n" on Windows *)
  in
  let seen = shown (Claim.read ~root "A") in
  let refused = Result.is_error (take root ()) in
  Unix.close to_child;
  ignore (Unix.waitpid [] pid);
  close_in ic;
  let after = shown (Claim.read ~root "A") in
  Printf.sprintf "%s; %s; refused %b; then %s" started seen refused after

let owner_flag () = Owner.current ~flag:"phone" ()

let owner_env () =
  Unix.putenv Owner.env "agent-7";
  let o = Owner.current () in
  Unix.putenv Owner.env "";
  o

let owner_empty_flag () =
  Unix.putenv Owner.env "agent-7";
  let o = Owner.current ~flag:"" () in
  Unix.putenv Owner.env "";
  o

let case name input expectation : Table_test.case = { name; input; expectation }

let () =
  Table_test.run "console_claim"
    [
      case "take, read, release" take_and_read
        "run run-1 by tester; after release free";
      case "a second take in the same process is refused" second_take_refused
        "console A is already held by this process (run-1)";
      case "a stop request reaches the holder" stop_request
        "false true run-1; run run-1 by tester, stop asked by phone";
      case "stopping a free console is an error" stop_free_console
        "console A is free";
      case "the holder's daemon is found by run ID" set_daemon_read_back
        "A port 9000";
      case "history keeps taken, stop and released" history_records
        "taken, stop by phone, released";
      case "a claim.json with no live holder reads as free" dead_holder_frees
        "free";
      case "Owner: --owner wins" owner_flag "phone";
      case "Owner: GAMEPILOT_OWNER next" owner_env "agent-7";
      case "Owner: an empty --owner is skipped" owner_empty_flag "agent-7";
      case "another process's claim is seen and refused" other_process
        "held; run other-run by other; refused true; then free";
    ]

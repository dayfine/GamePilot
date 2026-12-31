module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

type decision = Fresh | Restarted | Lease_busy of string

type session_steps = {
  start_session : console:string -> (string, string) result;
  wait_for_daemon : root:string -> string -> Session_start.started;
  stop_session : root:string -> string -> owner:string -> (unit, string) result;
  daemon_mtime : unit -> float option;
  lease_holder : port:int -> string option;
}

let ( let* ) = Result.bind

(* Small tolerance against float formatting/parsing jitter in JSON mtimes. *)
let mtime_epsilon_s = 0.001
let status_timeout_s = 1.
let session_start_timeout_s = 15.

let status_request =
  Wire.string_of_message (Request { id = 1; call = Status }) ^ "\n"

let file_mtime path =
  Result.to_option
    (Repo_io.File_io.result (fun () -> (Unix.stat path).Unix.st_mtime))

let is_stale ~current_mtime ~recorded_mtime =
  match (current_mtime, recorded_mtime) with
  | Some cur, Some recorded -> cur > recorded +. mtime_epsilon_s
  | _ -> false

let lease_holder ~port =
  match
    Daemon_call.request ~port ~timeout_s:status_timeout_s status_request
  with
  | Error _ -> None
  | Ok line -> (
      match Daemon_call.decode_reply Wire.Daemon_status.of_json line with
      | Ok { lease = Some l; _ } -> Some (Wire.Lease.describe l)
      | Ok { lease = None; _ } | Error _ -> None)

let still_held ~root key pid =
  match Claim.read ~root key with
  | Claim.Held v -> v.holder.pid = pid
  | Claim.Held_unread _ -> true
  | Claim.Free -> false

let rec wait_until deadline ~poll_s gone =
  if gone () then true
  else if Unix.gettimeofday () > deadline then false
  else (
    Unix.sleepf poll_s;
    wait_until deadline ~poll_s gone)

let force_holder timing ~root key ~owner (h : R.holder) =
  Console_stop.end_process ~timing h.pid;
  Option.iter
    (fun (d : R.daemon) -> Console_stop.end_process ~timing d.pid)
    h.daemon;
  ignore (Claim.record_forced ~root key ~id:h.id ~owner)

let stop_session ?(timing = Console_stop.timing) ~root key ~owner =
  match Claim.read ~root key with
  | Claim.Free -> Ok ()
  | Claim.Held_unread e ->
      Error ("console " ^ key ^ " is held, its claim unread: " ^ e)
  | Claim.Held _ ->
      let* h = Claim.request_stop ~root key ~owner in
      let gone () = not (still_held ~root key h.pid) in
      let deadline = Unix.gettimeofday () +. timing.grace_s in
      if not (wait_until deadline ~poll_s:timing.poll_s gone) then
        force_holder timing ~root key ~owner h;
      Ok ()

let daemon_flags = function
  | Some d when d <> Repo_io.Repo_files.default_daemon () -> [ "--daemon"; d ]
  | _ -> []

let current_mtime daemon =
  file_mtime
    (Option.value daemon ~default:(Repo_io.Repo_files.default_daemon ()))

let start_detached ~flags ~console =
  Result.map snd
    (Session_start.detached ~exe:Sys.executable_name
       ~runs_dir:(Run_record.default_runs_dir ())
       ~console flags)

let wait_detached ~root key =
  Session_start.wait_for_daemon ~root key ~timeout_s:session_start_timeout_s

let session_steps_for ?daemon () =
  let flags = daemon_flags daemon in
  {
    start_session = start_detached ~flags;
    wait_for_daemon = wait_detached;
    stop_session = (fun ~root key ~owner -> stop_session ~root key ~owner);
    daemon_mtime = (fun () -> current_mtime daemon);
    lease_holder;
  }

let claim_busy_message key (h : R.holder) =
  Printf.sprintf "console %s is held by %s %s (by %s, PID %d)" key
    (R.kind_name h.kind) h.id h.owner h.pid

let lease_busy_message key holder =
  Printf.sprintf
    "console %s has a stale watch session, but input lease is held by %s (pass \
     --keep-session to attach anyway)"
    key holder

let wait_session ~root ~steps k ~log_hint =
  match steps.wait_for_daemon ~root k with
  | Session_start.Up { daemon = Some d; _ } -> Ok d
  | Session_start.Up { daemon = None; _ } | Session_start.Timed_out ->
      let detail =
        match log_hint with
        | Some log -> Printf.sprintf "; its output: %s" log
        | None -> ""
      in
      Error
        (Printf.sprintf "console %s: no session daemon within %.0f s%s" k
           session_start_timeout_s detail)
  | Session_start.Taken h -> Error (claim_busy_message k h)

let start_fresh_session ~root ~steps k =
  let* log = steps.start_session ~console:k in
  wait_session ~root ~steps k ~log_hint:(Some log)

let stop_if_stale ~root ~key ~owner ~keep_session ~current_mtime ~lease_holder
    ~stop_session (d : R.daemon) =
  if
    keep_session || not (is_stale ~current_mtime ~recorded_mtime:d.daemon_mtime)
  then Ok Fresh
  else
    match lease_holder ~port:d.port with
    | Some holder -> Ok (Lease_busy holder)
    | None ->
        Printf.printf
          "[Console] %s: restarting stale watch session (daemon binary updated)\n\
           %!"
          key;
        let* () = stop_session ~root key ~owner in
        Ok Restarted

let ensure_daemon ~root ~steps ~keep_session ~owner k =
  match Claim.read ~root k with
  | Claim.Held { holder = { kind = R.Session; daemon = Some d; _ }; _ } -> (
      let* decision =
        stop_if_stale ~root ~key:k ~owner ~keep_session
          ~current_mtime:(steps.daemon_mtime ())
          ~lease_holder:steps.lease_holder ~stop_session:steps.stop_session d
      in
      match decision with
      | Fresh -> Ok d
      | Restarted -> start_fresh_session ~root ~steps k
      | Lease_busy holder -> Error (lease_busy_message k holder))
  | Claim.Held { holder = { kind = R.Session; daemon = None; _ }; _ } ->
      wait_session ~root ~steps k ~log_hint:None
  | Claim.Free -> start_fresh_session ~root ~steps k
  | Claim.Held { holder; _ } -> Error (claim_busy_message k holder)
  | Claim.Held_unread e -> Error e

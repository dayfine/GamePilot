module Claim = Console_claim.Claim

let ( let* ) = Result.bind

type timing = {
  interval_ms : int;
  start_grace_ms : int;
  initial_backoff_ms : int;
  max_backoff_ms : int;
}

let default_timing =
  {
    interval_ms = 30_000;
    start_grace_ms = 30_000;
    initial_backoff_ms = 30_000;
    max_backoff_ms = 600_000;
  }

type game_steps = {
  load_consoles : unit -> (Console_config.t, string) result;
  read_claim : string -> Claim.state;
  check_access : string -> (unit, string) result;
  has_active_run : Console_config.console -> bool;
  has_occupant : Console_config.console -> bool;
  start_session : Console_config.console -> (unit, string) result;
  now_ms : unit -> int;
  log : string -> unit;
}

type attempt = { failures : int; retry_at_ms : int }

type t = {
  timing : timing;
  steps : game_steps;
  mutable last_tick_ms : int option;
  attempts : (string, attempt) Hashtbl.t;
}

let initial_table_size = 4
let ms_per_s = 1000
let ms_per_s_float = 1000.
let backoff_factor = 2

let is_restorable (c : Console_config.console) =
  match c.backend with
  | Console_config.Switch { serial = Some _; _ } -> true
  | Console_config.Switch { serial = None; _ } | Console_config.Mgba _ -> false

let session_argv ~console ~runs_dir ~config_path ~listen =
  Manual_session.session_argv ~console ~runs_dir ~config_path ~listen
  |> List.filter (( <> ) Live_run.Session_start.foreground_flag)

let backoff_ms (timing : timing) ~failures =
  let rec double delay remaining =
    if remaining <= 1 || delay >= timing.max_backoff_ms then
      min delay timing.max_backoff_ms
    else
      let next = min timing.max_backoff_ms (delay * backoff_factor) in
      double next (remaining - 1)
  in
  double timing.initial_backoff_ms failures

let in_cooldown t ~now id =
  match Hashtbl.find_opt t.attempts id with
  | None -> false
  | Some a -> now < a.retry_at_ms

let record_first_start t ~now id =
  t.steps.log (Printf.sprintf "[Hub] starting watch session for %s" id);
  let retry_at_ms = now + t.timing.start_grace_ms in
  Hashtbl.replace t.attempts id { failures = 0; retry_at_ms }

let record_retry_start t ~now id a =
  let failures = a.failures + 1 in
  let wait_ms = max t.timing.start_grace_ms (backoff_ms t.timing ~failures) in
  let wait_s = wait_ms / ms_per_s in
  t.steps.log
    (Printf.sprintf
       "[Hub] retrying watch session for %s (claim still free; next retry in \
        %ds)"
       id wait_s);
  Hashtbl.replace t.attempts id { failures; retry_at_ms = now + wait_ms }

let record_started t ~now id = function
  | None -> record_first_start t ~now id
  | Some a -> record_retry_start t ~now id a

let record_failure t ~now id prev why =
  let failures = Option.fold ~none:1 ~some:(fun a -> a.failures + 1) prev in
  let wait_ms = backoff_ms t.timing ~failures in
  t.steps.log
    (Printf.sprintf
       "[Hub] could not start watch session for %s: %s (retry in %ds)" id why
       (wait_ms / ms_per_s));
  Hashtbl.replace t.attempts id { failures; retry_at_ms = now + wait_ms }

let try_start t ~now (c : Console_config.console) =
  let prev = Hashtbl.find_opt t.attempts c.id in
  match t.steps.start_session c with
  | Ok () -> record_started t ~now c.id prev
  | Error why -> record_failure t ~now c.id prev why

let restore_free t ~now (c : Console_config.console) =
  match t.steps.check_access c.id with
  | Error _ -> Hashtbl.remove t.attempts c.id
  | Ok () ->
      if
        in_cooldown t ~now c.id || t.steps.has_active_run c
        || t.steps.has_occupant c
      then ()
      else try_start t ~now c

let check_console t ~now (c : Console_config.console) =
  if is_restorable c then
    match t.steps.read_claim c.id with
    | Claim.Held _ | Claim.Held_unread _ -> Hashtbl.remove t.attempts c.id
    | Claim.Free -> restore_free t ~now c

let due t now =
  match t.last_tick_ms with
  | None -> true
  | Some last -> now - last >= t.timing.interval_ms

let create ?(timing = default_timing) steps =
  {
    timing;
    steps;
    last_tick_ms = None;
    attempts = Hashtbl.create initial_table_size;
  }

let tick t =
  let now = t.steps.now_ms () in
  if due t now then (
    t.last_tick_ms <- Some now;
    match t.steps.load_consoles () with
    | Error why -> t.steps.log ("[Hub] session restorer: " ^ why)
    | Ok consoles -> List.iter (check_console t ~now) consoles)

let now_ms () = int_of_float (Unix.gettimeofday () *. ms_per_s_float)

let out_file console =
  Filename.concat
    (Filename.get_temp_dir_name ())
    ("gamepilot-hub-restore-" ^ console ^ ".out")

let read_claim st console =
  match Claim.key_of_console console with
  | Ok key -> Claim.read ~root:(Run_manager.claims_root st) key
  | Error _ -> Claim.Free

let check_access st console =
  let root = Run_manager.claims_root st in
  let owner = Console_claim.Owner.current () in
  Result.bind (Claim.key_of_console console) (fun key ->
      Console_claim.Console_access.admit ~root key ~owner ~override:false)

let has_active_run st (c : Console_config.console) =
  let ext = Run_manager.detect_external () in
  Run_manager.active_for_console st ext c <> None

let has_occupant (c : Console_config.console) =
  Result.is_error (Console_occupant.check_unheld c)

let check_serial_connected (c : Console_config.console) =
  match c.backend with
  | Console_config.Switch { serial = Some port; _ } ->
      if Sys.win32 || Sys.file_exists port then Ok ()
      else Error ("serial port " ^ port ^ " not connected")
  | Console_config.Switch { serial = None; _ } | Console_config.Mgba _ ->
      Error ("console " ^ c.id ^ " is not a Switch console")

let start_session ?views st (c : Console_config.console) =
  let* () = check_serial_connected c in
  Option.iter (fun v -> Console_view.release v c.id) views;
  let argv =
    session_argv ~console:c.id ~runs_dir:(Run_manager.runs_dir st)
      ~config_path:(Run_manager.config_path st)
      ~listen:(Run_manager.listen st)
  in
  let* _pid =
    Run_manager.start_background st argv ~env:[] ~out:(out_file c.id)
  in
  Ok ()

let hub_game_steps ?views ?(log = prerr_endline) st =
  {
    load_consoles =
      (fun () -> Console_config.load ~path:(Run_manager.config_path st) ());
    read_claim = read_claim st;
    check_access = check_access st;
    has_active_run = has_active_run st;
    has_occupant;
    start_session = start_session ?views st;
    now_ms;
    log;
  }

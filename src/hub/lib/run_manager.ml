module Control = Live_run.Run_control

let ( let* ) = Result.bind
let max_log_lines = 120
let read_buf_size = 8192
let map_err code = Result.map_error (fun e -> (code, e))

type run_entry = {
  id : string;
  console : string;
  program : string;
  command : string;
  pid : int;
  fd : Unix.file_descr option;
  mutable status : string;
  mutable logs : string list;
  mutable partial : string;
}

type t = {
  config_path : string;
  runs_dir : string;
  listen : string option;
  mutable runs : run_entry list;
}

let default_runs_dir () = Repo_io.Repo_files.data_dir "GAMEPILOT_RUNS" "runs"

let create ~config_path ?runs_dir ?listen () =
  let runs_dir = Option.value runs_dir ~default:(default_runs_dir ()) in
  { config_path; runs_dir; listen; runs = [] }

let config_path st = st.config_path
let runs_dir st = st.runs_dir

let append_log entry line =
  let updated = entry.logs @ [ line ] in
  let extra = List.length updated - max_log_lines in
  entry.logs <-
    (if extra > 0 then List.filteri (fun i _ -> i >= extra) updated else updated)

let rec feed_lines entry = function
  | [] -> ()
  | [ last ] -> entry.partial <- last
  | line :: rest ->
      append_log entry line;
      feed_lines entry rest

let read_chunk entry fd =
  let buf = Bytes.create read_buf_size in
  let n = Unix.read fd buf 0 read_buf_size in
  if n > 0 then
    let chunk = entry.partial ^ Bytes.sub_string buf 0 n in
    feed_lines entry (String.split_on_char '\n' chunk)

let drain_fd entry fd =
  let r, _, _ = Unix.select [ fd ] [] [] 0.0 in
  if r <> [] then read_chunk entry fd

let finish_entry entry st =
  if entry.partial <> "" then (
    append_log entry entry.partial;
    entry.partial <- "");
  Option.iter Unix.close entry.fd;
  let stopped = entry.status = "stopping" in
  entry.status <-
    (match st with
    | _ when stopped -> "stopped"
    | Unix.WEXITED 130 -> "stopped"
    | Unix.WEXITED 0 -> "passed"
    | Unix.WSIGNALED _ -> "stopped"
    | _ -> "failed")

let poll_running entry =
  Option.iter (drain_fd entry) entry.fd;
  let pid, st = Unix.waitpid [ Unix.WNOHANG ] entry.pid in
  if pid <> 0 then finish_entry entry st

let active entry = entry.status = "running" || entry.status = "stopping"
let reap_entry entry = if active entry then poll_running entry
let reap_all st = List.iter reap_entry st.runs
let opt f = Option.fold ~none:`Null ~some:f

let control_fields (r : Control.entry option) =
  let text s = `String s in
  [
    ("daemon_pid", opt (fun x -> `Int x) (Option.bind r (fun x -> x.daemon_pid)));
    ("watch_url", opt text (Option.bind r (fun x -> x.watch_url)));
    ("run_folder", opt text (Option.bind r (fun x -> x.log_dir)));
  ]

let run_to_json ?control r =
  let status =
    if r.status = "stopping" then r.status
    else
      Option.fold ~none:r.status
        ~some:(fun (c : Control.entry) -> c.status)
        control
  in
  `Assoc
    ([
       ("id", `String r.id);
       ("pid", `Int r.pid);
       ("console", `String r.console);
       ("program", `String r.program);
       ("command", `String r.command);
       ("status", `String status);
       ("logs", `List (List.map (fun s -> `String s) r.logs));
     ]
    @ control_fields control)

let detect_external () =
  if Sys.win32 then []
  else
    let ic = Unix.open_process_in "ps -axo pid=,args=" in
    let lines = In_channel.input_lines ic in
    let _ = Unix.close_process_in ic in
    External_runs.parse_ps_lines lines
    |> List.map External_runs.enrich_watch_url

let control_json ~console_id (r : Control.entry) =
  `Assoc
    ([
       ("id", `String r.id);
       ("console", `String console_id);
       ("program", `String r.program);
       ("status", `String r.status);
       ("pid", `Int r.runner_pid);
       ("logs", `List []);
     ]
    @ control_fields (Some r))

let registered st = Control.list ~runs_dir:st.runs_dir

let matches_console (c : Console_config.console) (r : Control.entry) =
  match c.backend with
  | Switch { serial = Some serial; _ } -> r.serial = Some serial
  | Switch { serial = None; _ } -> false
  | Mgba { port } -> r.mgba_port = Some (string_of_int port)

let run_status controls r =
  let control =
    List.find_opt (fun (c : Control.entry) -> c.id = r.id) controls
  in
  run_to_json ?control r

let hub_active st cid =
  List.find_opt (fun r -> r.console = cid && active r) st.runs

let console_run st controls ext (c : Console_config.console) =
  match hub_active st c.id with
  | Some r -> Some (run_status controls r)
  | None -> (
      match List.find_opt (matches_console c) controls with
      | Some r -> Some (control_json ~console_id:c.id r)
      | None ->
          External_runs.match_console ext c
          |> Option.map (External_runs.to_json ~console_id:c.id))

let active_for_console st ext c = console_run st (registered st) ext c

let all_runs_json st =
  let ext = detect_external () and controls = registered st in
  let attached = List.map (run_status controls) st.runs in
  let external_controls =
    List.filter
      (fun (r : Control.entry) ->
        not (List.exists (fun x -> x.id = r.id) st.runs))
      controls
  in
  let consoles =
    Result.value (Console_config.load ~path:st.config_path ()) ~default:[]
  in
  let identify r =
    Option.value
      (List.find_map
         (fun (c : Console_config.console) ->
           if matches_console c r then Some c.id else None)
         consoles)
      ~default:""
  in
  let detached =
    List.map
      (fun r -> control_json ~console_id:(identify r) r)
      external_controls
  in
  let unmanaged =
    List.filter_map
      (fun (c : Console_config.console) ->
        if
          hub_active st c.id <> None || List.exists (matches_console c) controls
        then None
        else
          External_runs.match_console ext c
          |> Option.map (External_runs.to_json ~console_id:c.id))
      consoles
  in
  `Assoc [ ("runs", `List (attached @ detached @ unmanaged)) ]

let launch_process st (req : Ui_api.launch_request) gp argv =
  let r_fd, w_fd = Unix.pipe () in
  Unix.set_close_on_exec r_fd;
  let null = if Sys.win32 then "NUL" else "/dev/null" in
  let devnull = Unix.openfile null [ Unix.O_RDONLY ] 0 in
  let id = Control.new_id () in
  let argv = argv @ [ "--run-id"; id ] in
  let pid = Unix.create_process gp (Array.of_list argv) devnull w_fd w_fd in
  Unix.close devnull;
  Unix.close w_fd;
  let entry =
    {
      id;
      console = req.console_id;
      program = req.program_id;
      command = String.concat " " argv;
      pid;
      fd = Some r_fd;
      status = "running";
      logs = [];
      partial = "";
    }
  in
  st.runs <- entry :: st.runs;
  Ok (run_to_json entry)

let http_bad_request = 400
let http_not_found = 404
let http_conflict = 409
let http_server_error = 500

let check_external_free console =
  match External_runs.match_console (detect_external ()) console with
  | None -> Ok ()
  | Some ext ->
      let msg =
        Printf.sprintf "console %s is busy with external run %s (pid %d)"
          console.Console_config.id ext.program ext.pid
      in
      Error (http_conflict, msg)

let check_console_free st console =
  if
    hub_active st console.Console_config.id <> None
    || List.exists (matches_console console) (registered st)
  then
    Error
      (http_conflict, "console " ^ console.id ^ " already has a running program")
  else check_external_free console

let spawn st (req : Ui_api.launch_request) =
  reap_all st;
  let* consoles =
    map_err http_server_error (Console_config.load ~path:st.config_path ())
  in
  let* console =
    Option.to_result
      ~none:(http_not_found, "unknown console " ^ req.console_id)
      (Console_config.find consoles req.console_id)
  in
  let* () = check_console_free st console in
  let gp = Sys.executable_name in
  let* argv =
    map_err http_bad_request
      (Ui_api.build_run_argv ~gamepilot:gp ?listen:st.listen
         ~runs_dir:st.runs_dir ~console req)
  in
  launch_process st req gp argv

let stop_child st r =
  if not (active r) then Ok (run_to_json r)
  else
    let* () =
      map_err http_server_error
        (Control.request_pending ~runs_dir:st.runs_dir r.id)
    in
    r.status <- "stopping";
    Ok (run_to_json r)

let stop st id =
  reap_all st;
  match List.find_opt (fun r -> r.id = id) st.runs with
  | Some r -> stop_child st r
  | None ->
      let* () =
        map_err http_not_found (Control.request ~runs_dir:st.runs_dir id)
      in
      Ok (`Assoc [ ("id", `String id); ("status", `String "stopping") ])

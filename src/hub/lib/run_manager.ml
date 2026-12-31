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
  mutable watch_url : string option;
  mutable logs : string list;
  mutable partial : string;
}

type t = {
  config_path : string;
  runs_dir : string;
  listen : string option;
  mutable next_id : int;
  mutable runs : run_entry list;
  mutable background : int list;  (** background gamepilot children, to reap *)
}

let create ~config_path ?runs_dir ?listen () =
  let runs_dir =
    Option.value runs_dir ~default:(Run_record.default_runs_dir ())
  in
  { config_path; runs_dir; listen; next_id = 0; runs = []; background = [] }

let config_path st = st.config_path
let runs_dir st = st.runs_dir
let listen st = st.listen

module Claim = Console_claim.Claim

(* Every process the hub starts gets GAMEPILOT_RUNS, the hub's runs dir, so it
   takes and reads its claims where the hub looks. *)
let claims_root st = Filename.concat st.runs_dir ".consoles"

let child_env st =
  Array.append [| "GAMEPILOT_RUNS=" ^ st.runs_dir |] (Run_gate.inherited_env ())

let claim st (c : Console_config.console) =
  match Claim.key_of_console c.id with
  | Ok key -> Claim.read ~root:(claims_root st) key
  | Error _ -> Claim.Free

let append_log entry line =
  (if entry.watch_url = None then
     match Ui_api.extract_watch_url line with
     | Some u -> entry.watch_url <- Some u
     | None -> ());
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

let rec drain_fd entry fd =
  let buf = Bytes.create read_buf_size in
  let n = Unix.read fd buf 0 read_buf_size in
  if n > 0 then (
    let chunk = entry.partial ^ Bytes.sub_string buf 0 n in
    feed_lines entry (String.split_on_char '\n' chunk);
    if n = read_buf_size then drain_fd entry fd)

let finish_entry entry st =
  Option.iter (drain_fd entry) entry.fd;
  if entry.partial <> "" then (
    append_log entry entry.partial;
    entry.partial <- "");
  Option.iter Unix.close entry.fd;
  entry.status <-
    (match st with
    | Unix.WEXITED 0 -> "passed"
    | Unix.WSIGNALED _ -> "stopped"
    | _ -> "failed")

let poll_running entry =
  Option.iter (drain_fd entry) entry.fd;
  let pid, st = Unix.waitpid [ Unix.WNOHANG ] entry.pid in
  if pid <> 0 then finish_entry entry st

let reap_entry entry = if entry.status = "running" then poll_running entry

(* A background child still running stays in the list. *)
let child_running pid =
  match
    Repo_io.File_io.result (fun () -> Unix.waitpid [ Unix.WNOHANG ] pid)
  with
  | Ok (0, _) -> true
  | Ok _ | Error _ -> false

let reap_all st =
  List.iter reap_entry st.runs;
  st.background <- List.filter child_running st.background

let run_to_json r =
  `Assoc
    [
      ("id", `String r.id);
      ("console", `String r.console);
      ("program", `String r.program);
      ("command", `String r.command);
      ("status", `String r.status);
      ( "watch_url",
        Option.fold ~none:`Null ~some:(fun s -> `String s) r.watch_url );
      ("logs", `List (List.map (fun s -> `String s) r.logs));
    ]

let detect_external () =
  if Sys.win32 then []
  else
    let ic = Unix.open_process_in "ps -axo pid=,args=" in
    let lines = In_channel.input_lines ic in
    let _ = Unix.close_process_in ic in
    External_runs.parse_ps_lines lines
    |> List.map External_runs.enrich_watch_url

let hub_active st cid =
  List.find_opt (fun r -> r.console = cid && r.status = "running") st.runs
  |> Option.map run_to_json

let external_entry_for st ext (c : Console_config.console) =
  if hub_active st c.id <> None then None
  else
    External_runs.match_console ext c
    |> Option.map (External_runs.to_json ~console_id:c.id)

let active_for_console st ext (c : Console_config.console) =
  match hub_active st c.id with
  | Some _ as r -> r
  | None -> external_entry_for st ext c

let all_runs_json st =
  let ext = detect_external () in
  let ext_json =
    match Console_config.load ~path:st.config_path () with
    | Error _ -> []
    | Ok consoles -> List.filter_map (external_entry_for st ext) consoles
  in
  `Assoc [ ("runs", `List (List.map run_to_json st.runs @ ext_json)) ]

let out_perm = 0o644

let spawn_to st ~gp argv ~env ~out =
  let out_fd =
    Unix.openfile out [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] out_perm
  in
  let devnull = Unix.openfile "/dev/null" [ Unix.O_RDONLY ] 0 in
  let env = Array.append (Array.of_list env) (child_env st) in
  let pid =
    Unix.create_process_env gp (Array.of_list argv) env devnull out_fd out_fd
  in
  Unix.close devnull;
  Unix.close out_fd;
  pid

let run_log_path n =
  let name = Printf.sprintf "gamepilot-hub-run-%d-%d.log" (Unix.getpid ()) n in
  Filename.concat (Filename.get_temp_dir_name ()) name

(* Log to a file rather than a pipe so hub restarts never SIGPIPE a child. *)
let launch_process st ~console ~program ~env gp argv =
  st.next_id <- st.next_id + 1;
  let log_path = run_log_path st.next_id in
  let pid = spawn_to st ~gp argv ~env ~out:log_path in
  let r_fd = Unix.openfile log_path [ Unix.O_RDONLY ] 0 in
  Unix.set_close_on_exec r_fd;
  let entry =
    {
      id = Printf.sprintf "run-%d" st.next_id;
      console;
      program;
      command = String.concat " " argv;
      pid;
      fd = Some r_fd;
      status = "running";
      watch_url = None;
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
let http_insufficient_storage = 507

let check_external_free console =
  match External_runs.match_console (detect_external ()) console with
  | None -> Ok ()
  | Some ext ->
      let msg =
        Printf.sprintf "console %s is busy with external run %s (pid %d)"
          console.Console_config.id ext.program ext.pid
      in
      Error (http_conflict, msg)

let check_claim_free st (console : Console_config.console) =
  let slot = Console_status.slot_of_console ~root:(claims_root st) console in
  match Console_status.busy_reason ?slot (claim st console) with
  | None -> Ok ()
  | Some why -> Error (http_conflict, "console " ^ console.id ^ " is " ^ why)

let check_console_free st console =
  if hub_active st console.Console_config.id <> None then
    Error
      (http_conflict, "console " ^ console.id ^ " already has a running program")
  else
    let* () = check_claim_free st console in
    let* () = check_external_free console in
    map_err http_conflict (Console_occupant.check_free console)

let spawn_argv st ~console_id ~build ~admit =
  reap_all st;
  let* cs =
    map_err http_server_error (Console_config.load ~path:st.config_path ())
  in
  let* console =
    Option.to_result
      ~none:(http_not_found, "unknown console " ^ console_id)
      (Console_config.find cs console_id)
  in
  let* () = check_console_free st console in
  let gp = Sys.executable_name in
  let* program, argv =
    map_err http_bad_request (build ~gamepilot:gp ~console)
  in
  let* env = admit cs argv in
  let* () =
    map_err http_insufficient_storage
      (Run_record.Disk_floor.check ~runs_dir:st.runs_dir ~log:prerr_endline ())
  in
  launch_process st ~console:console_id ~program ~env gp argv

let build_run st (req : Ui_api.launch_request) ~gamepilot ~console =
  Ui_api.build_run_argv ~gamepilot ?listen:st.listen ~runs_dir:st.runs_dir
    ~console req
  |> Result.map (fun args -> (req.program_id, args))

let spawn st ~admit (req : Ui_api.launch_request) =
  spawn_argv st ~console_id:req.console_id ~build:(build_run st req) ~admit

let kill_external_for console =
  Option.iter
    (fun (d : External_runs.t) -> Unix.kill d.pid Sys.sigterm)
    (External_runs.match_console (detect_external ()) console)

let stop_matching_daemon st console_id =
  match Console_config.load ~path:st.config_path () with
  | Ok cs -> Option.iter kill_external_for (Console_config.find cs console_id)
  | Error _ -> ()

let stop st id =
  reap_all st;
  match List.find_opt (fun r -> r.id = id) st.runs with
  | None -> Error (http_not_found, "unknown run " ^ id)
  | Some r ->
      if r.status = "running" then (
        Unix.kill r.pid Sys.sigterm;
        stop_matching_daemon st r.console;
        r.status <- "stopped");
      Ok (run_to_json r)

let start_background st argv ~env ~out =
  let gp = Sys.executable_name in
  Repo_io.File_io.result (fun () -> spawn_to st ~gp (gp :: argv) ~env ~out)
  |> Result.map (fun pid ->
         st.background <- pid :: st.background;
         pid)

let stop_console st console_id ~force =
  let* key = map_err http_bad_request (Claim.key_of_console console_id) in
  let root = claims_root st in
  match (Live_run.Run_slot.read ~root key, Claim.read ~root key) with
  | None, Claim.Free ->
      Error (http_not_found, "console " ^ console_id ^ " is free")
  | Some _, _ | None, (Held _ | Held_unread _) ->
      let extra = if force then [ "--force" ] else [] in
      let ok _ =
        `Assoc [ ("console", `String console_id); ("stopping", `Bool true) ]
      in
      start_background st
        ("stop" :: "--console" :: console_id :: extra)
        ~env:[ "GAMEPILOT_CONFIG=" ^ Filename.dirname st.config_path ]
        ~out:"/dev/null"
      |> Result.map ok |> map_err http_server_error

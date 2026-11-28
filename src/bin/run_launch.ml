let ( let* ) = Result.bind
let usage = "  gamepilot stop RUN_ID [--runs-dir DIR]\n"

let with_signals body =
  let stop _ = Run_control.request_current () in
  let previous_int = Sys.signal Sys.sigint (Sys.Signal_handle stop) in
  let previous_term =
    if Sys.win32 then Sys.Signal_default
    else Sys.signal Sys.sigterm (Sys.Signal_handle stop)
  in
  Fun.protect body ~finally:(fun () ->
      Sys.set_signal Sys.sigint previous_int;
      if not Sys.win32 then Sys.set_signal Sys.sigterm previous_term)

let value key flags =
  let rec last found = function
    | flag :: v :: rest when flag = key -> last (Some v) rest
    | _ :: rest -> last found rest
    | [] -> found
  in
  last None flags

let runs_dir flags =
  Option.value (value "--runs-dir" flags)
    ~default:(Run_flags.data_dir "GAMEPILOT_RUNS" "runs")

let target_name = function
  | Run_args.Program id | Plan_folder id | Plan id -> id

let target_args = function
  | Run_args.Program id -> [ "--program"; id ]
  | Plan_folder dir -> [ "--plan-dir"; dir ]
  | Plan plan -> [ "--plan"; plan ]

let run_registered run_target target flags =
  let outcome =
    Live.with_run_stop ~requested:Run_control.requested
      ~request:Run_control.request_current (fun () -> run_target target flags)
  in
  if Run_control.requested () then (
    print_endline "[Run] stopped";
    Ok 130)
  else outcome

let foreground run_target ~id ~(args : Run_args.t) flags =
  let launch () =
    let serial = value "--serial" flags in
    let mgba_port = value "--mgba-port" flags in
    let* () =
      Run_control.register ~runs_dir:(runs_dir flags) ~id
        ~program:(target_name args.target) ~serial ~mgba_port
    in
    Printf.printf "[Run] %s, runner PID %d\n%!" id (Unix.getpid ());
    let run () = run_registered run_target args.target flags in
    let with_console () =
      Run_control.with_serial (value "--serial" flags) run
    in
    Fun.protect ~finally:Run_control.finish with_console
  in
  with_signals launch

let open_output logfile =
  Unix.openfile logfile [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL ] 0o600

let start_child ~logfile gp argv =
  let io = Repo_io.File_io.result in
  let* out = io (fun () -> open_output logfile) in
  Fun.protect
    ~finally:(fun () -> Unix.close out)
    (fun () ->
      let null = if Sys.win32 then "NUL" else "/dev/null" in
      let* input = io (fun () -> Unix.openfile null [ Unix.O_RDONLY ] 0) in
      Fun.protect
        ~finally:(fun () -> Unix.close input)
        (fun () -> io (fun () -> Unix.create_process gp argv input out out)))

let await_registration ~runs_dir ~id pid =
  let deadline = Unix.gettimeofday () +. 5. in
  let rec poll () =
    let* exited =
      Repo_io.File_io.result (fun () ->
          fst (Unix.waitpid [ Unix.WNOHANG ] pid) <> 0)
    in
    if Run_control.registered ~runs_dir id then Ok ()
    else if exited || Unix.gettimeofday () >= deadline then
      Error "background runner did not register"
    else (
      Unix.sleepf 0.05;
      poll ())
  in
  poll ()

let start_detached ~id ~target flags =
  let runs_dir = runs_dir flags in
  let logfile = Run_control.log_path ~runs_dir id in
  let* () =
    Repo_io.File_io.result (fun () ->
        Run_record.make_dirs (Filename.dirname logfile))
  in
  let gp = Sys.executable_name in
  let argv =
    Array.of_list ([ gp; "run-detached"; id ] @ target_args target @ flags)
  in
  let* pid = start_child ~logfile gp argv in
  Printf.printf "[Run] %s, runner PID %d\n[Run] log: %s\n%!" id pid logfile;
  let* () = await_registration ~runs_dir ~id pid in
  Ok 0

let rec launch_flags launch kept = function
  | "--detach" :: rest -> launch_flags (Some `Detach) kept rest
  | "--run-id" :: id :: rest -> launch_flags (Some (`Managed id)) kept rest
  | flag :: rest -> launch_flags launch (flag :: kept) rest
  | [] -> (launch, List.rev kept)

let run run_target (args : Run_args.t) =
  let launch, flags = launch_flags None [] args.flags in
  let* flags = Console_config.expand_console_flag flags in
  match launch with
  | Some `Detach ->
      start_detached ~id:(Run_control.new_id ()) ~target:args.target flags
  | Some (`Managed id) -> foreground run_target ~id ~args flags
  | None -> foreground run_target ~id:(Run_control.new_id ()) ~args flags

let detached run_target ~id (args : Run_args.t) =
  let* () =
    Repo_io.File_io.result (fun () ->
        if not Sys.win32 then ignore (Unix.setsid () : int))
  in
  foreground run_target ~id ~args args.flags

let request_stop runs_dir id =
  let* () = Run_control.request ~runs_dir id in
  Printf.printf "[Run] stop requested for %s\n%!" id;
  Ok 0

let stop = function
  | [ id ] -> request_stop (runs_dir []) id
  | [ id; "--runs-dir"; dir ] -> request_stop dir id
  | _ -> Error usage

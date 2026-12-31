type failed = { at : string; reason : string; repeats : bool }

let with_daemon ~failed started body =
  match started with
  | Error reason -> failed { at = "daemon"; reason; repeats = true }
  | Ok daemon ->
      Fun.protect
        ~finally:(fun () -> Daemon_process.stop daemon)
        (fun () -> body daemon)

let in_session ~failed ~dir body =
  match Effects.with_run_folder dir body with
  | outcome -> outcome
  | exception Effects.Disconnected e ->
      failed { at = "session"; reason = "disconnected: " ^ e; repeats = false }
  | exception Unix.Unix_error (e, f, _) ->
      failed
        {
          at = "session";
          reason = f ^ ": " ^ Unix.error_message e;
          repeats = true;
        }

let run_live ?run ~failed ~dir ~port body =
  match
    in_session ~failed ~dir (fun () -> Live.run_with_backend ~port ?run body)
  with
  | outcome -> outcome
  | exception e ->
      failed { at = "raised"; reason = Printexc.to_string e; repeats = false }

let default_viewport = "native"

let default_keepawake : Wire.Keepawake.setting =
  {
    seconds = Console_claim.Keepawake_toggle.default_seconds;
    key = Console_claim.Keepawake_toggle.default_key;
  }

let absolute_path path =
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
  else path

let restore_session ~port ~viewport ~keepawake () =
  if viewport <> default_viewport then
    ignore (Daemon_viewport.set ~port default_viewport);
  Option.iter
    (fun _ -> ignore (Daemon_keepawake.set ~port default_keepawake))
    keepawake

let run_attached ?viewport ?keepawake ?(record = Wire.Hello_run.Frames) ~failed
    ~dir ~checkpoint ~(session : Daemon_process.attached) body =
  let vp = Option.value viewport ~default:default_viewport in
  match Daemon_viewport.set ~port:session.port vp with
  | Error reason -> failed { at = "viewport"; reason; repeats = false }
  | Ok _ ->
      Option.iter
        (fun s -> ignore (Daemon_keepawake.set ~port:session.port s))
        keepawake;
      let run : Wire.Hello_run.t =
        { folder = absolute_path dir; checkpoint; record }
      in
      Fun.protect
        ~finally:(restore_session ~port:session.port ~viewport:vp ~keepawake)
        (fun () -> run_live ~run ~failed ~dir ~port:session.port body)

let guard_session ~on_stop ~on_raised body =
  match body () with
  | outcome -> outcome
  | exception (Effects.Disconnected _ as e) -> raise e
  | exception Effects.Stop_requested reason -> on_stop reason
  | exception e -> on_raised e

let finish ~runs_dir (run : Run_record.run) ~summary ending =
  print_endline ("[Run] " ^ run.record.dir ^ ": " ^ summary);
  Run_record.finish ~runs_dir run ~summary ending

let save ~log what op =
  match op () with
  | (_ : int) -> log ("[Run] saved " ^ what)
  | exception Effects.Rpc_error e ->
      log (Printf.sprintf "[Run] could not save %s: %s" what e.message)

let save_op path file : Run_record.save -> unit -> int = function
  | Frame -> fun () -> Effects.save_frame (path file)
  | State -> fun () -> Effects.save_state (path file)

let save_failure ~log record ~save_states =
  let path = Run_record.path record in
  List.iter
    (fun (file, kind) -> save ~log file (save_op path file kind))
    (Run_record.failure_saves ~save_states)

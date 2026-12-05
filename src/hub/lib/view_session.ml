let ( let* ) = Result.bind

module Claim = Console_claim.Claim

(* The watch page of a GamePilot daemon up on the console: its claim's, else
   that of a run started outside the hub (a terminal). *)
let claim_watch_port : Claim.state -> int option = function
  | Held { holder = { daemon = Some { watch_port = Some p; _ }; _ }; _ } ->
      Some p
  | Held _ | Held_unread _ | Free -> None

let is_free : Claim.state -> bool = function
  | Free -> true
  | Held _ | Held_unread _ -> false

let facts st console_id =
  let* consoles = Console_config.load ~path:(Run_manager.config_path st) () in
  let* console =
    Option.to_result
      (Console_config.find consoles console_id)
      ~none:("unknown console " ^ console_id)
  in
  let claim = Run_manager.claim st console in
  let external_run =
    External_runs.match_console (Run_manager.detect_external ()) console
  in
  let external_port =
    Option.bind external_run (fun (r : External_runs.t) ->
        Option.bind r.watch_url Console_view.port_of_url)
  in
  Ok
    {
      Console_view.console;
      watch_port =
        (match claim_watch_port claim with
        | Some p -> Some p
        | None -> external_port);
      held =
        (not (is_free claim))
        || external_run <> None
        || Run_manager.active_for_console st [] console <> None;
      occupant =
        Console_occupant.outside (Console_occupant.probe [ console ]) console;
    }

let bound_port sock listen =
  Unix.bind sock (Unix.ADDR_INET (Unix.inet_addr_of_string listen, 0));
  match Unix.getsockname sock with
  | Unix.ADDR_INET (_, port) -> port
  | Unix.ADDR_UNIX _ -> 0

(* A port the OS gives on [listen], free once the socket closes. *)
let free_port listen () =
  Repo_io.File_io.result (fun () ->
      let sock = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
      Fun.protect
        ~finally:(fun () -> Unix.close sock)
        (fun () -> bound_port sock listen))

let out_file console =
  Filename.concat
    (Filename.get_temp_dir_name ())
    ("gamepilot-hub-view-" ^ console ^ ".out")

let out_perm = 0o644

let spawn ~console exe argv =
  let out =
    Unix.openfile (out_file console)
      [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ]
      out_perm
  in
  let devnull = Unix.openfile "/dev/null" [ Unix.O_RDONLY ] 0 in
  Fun.protect
    ~finally:(fun () ->
      Unix.close devnull;
      Unix.close out)
    (fun () -> Unix.create_process exe (Array.of_list argv) devnull out out)

let start_daemon ~console = function
  | [] -> Error "no view daemon to start"
  | exe :: _ as argv ->
      Repo_io.File_io.result (fun () -> spawn ~console exe argv)

let stop_daemon pid =
  ignore (Repo_io.File_io.result (fun () -> Unix.kill pid Sys.sigterm))

let daemon_alive pid =
  match
    Repo_io.File_io.result (fun () -> Unix.waitpid [ Unix.WNOHANG ] pid)
  with
  | Ok (0, _) -> true
  | Ok _ | Error _ -> false

let ms_per_s = 1000.
let now_ms () = int_of_float (Unix.gettimeofday () *. ms_per_s)
let localhost = "127.0.0.1"
let listen st = Option.value (Run_manager.listen st) ~default:localhost

let hub_view_steps st : Console_view.view_steps =
  {
    facts = facts st;
    free_port = free_port (listen st);
    start_daemon;
    stop_daemon;
    daemon_alive;
    now_ms;
  }

let create st =
  Console_view.create
    ~daemon:(Repo_io.Repo_files.default_daemon ())
    ~listen:(listen st) (hub_view_steps st)

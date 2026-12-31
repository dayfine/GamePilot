(* gamepilot ui [--port N] [--listen ADDR] [--config FILE]
     [--manual-control local|lan] [--no-restore]
   Local HTTP control hub (docs/design/Release-and-Onboarding.md): dispatches
   HTTP requests to Ui_hub.Http_router. --manual-control turns on driving by
   hand (local or lan); Console_view is always on; Session_restorer keeps Free
   Switch consoles in watch sessions unless --no-restore is passed. *)

let usage =
  "  gamepilot ui [--port N] [--listen ADDR] [--config FILE] [--runs-dir DIR] \
   [--manual-control local|lan] [--no-restore]\n"

let default_port = 47902
let default_listen = "127.0.0.1"
let read_buf_size = 8192
let poll_timeout_s = 0.25
let client_read_timeout_s = 1.0
let backlog = 16
let http_bad_request = 400

type flags = {
  cli : Console_cli.t;
  port : int;
  listen : string;
  config : string option;
  manual : Ui_hub.Manual_access.access option;
  restore : bool;
}

let rec parse f = function
  | [] -> Ok f
  | "--port" :: p :: rest -> (
      match int_of_string_opt p with
      | Some n when n > 0 -> parse { f with port = n } rest
      | _ -> Error ("ui: bad --port " ^ p))
  | "--listen" :: addr :: rest -> parse { f with listen = addr } rest
  | "--config" :: p :: rest -> parse { f with config = Some p } rest
  | "--manual-control" :: a :: rest ->
      Result.bind (Ui_hub.Manual_access.access_of_string a) (fun a ->
          parse { f with manual = Some a } rest)
  | "--no-restore" :: rest -> parse { f with restore = false } rest
  | args -> (
      match Console_cli.step ~runs_dir:true f.cli args with
      | Some (cli, rest) -> parse { f with cli } rest
      | None -> Console_cli.unknown_arg ~cmd:"ui" args)

let write_all fd text =
  let len = String.length text in
  let rec loop off =
    if off < len then
      let n = Unix.write_substring fd text off (len - off) in
      if n > 0 then loop (off + n)
  in
  loop 0

let caller peer raw : Ui_hub.Manual_access.caller =
  {
    local = Ui_hub.Manual_access.is_loopback peer;
    control_header =
      Ui_hub.Ui_api.header raw Ui_hub.Manual_access.control_header = Some "1";
  }

let http_no_content = 204

(* A watch page, on its daemon's or hub's port, reads keep-awake and (when on
   the same host) manual-control routes. *)
let manual_origin raw path =
  if Ui_hub.Manual_access.is_manual_path path then
    Ui_hub.Manual_access.same_host_origin
      ~host:(Ui_hub.Ui_api.header raw "Host")
      ~origin:(Ui_hub.Ui_api.header raw "Origin")
  else None

let cors_header raw path =
  if Ui_hub.Keepawake_api.cross_origin path then
    "Access-Control-Allow-Origin: *\r\n"
  else
    match manual_origin raw path with
    | Some o ->
        Printf.sprintf "Access-Control-Allow-Origin: %s\r\nVary: Origin\r\n" o
    | None -> ""

let preflight_cors o =
  Printf.sprintf
    "Access-Control-Allow-Origin: %s\r\n\
     Access-Control-Allow-Methods: GET, POST, OPTIONS\r\n\
     Access-Control-Allow-Headers: Content-Type, %s\r\n\
     Vary: Origin\r\n"
    o Ui_hub.Manual_access.control_header

let answer ?manual ?views ~gate st peer raw (meth, path, req_body) =
  match (meth, manual_origin raw path) with
  | "OPTIONS", Some o ->
      (http_no_content, "text/plain; charset=utf-8", "", preflight_cors o)
  | _ ->
      let code, ctype, body =
        Ui_hub.Http_router.route ?manual ?views ~caller:(caller peer raw) ~gate
          ~header:(Ui_hub.Ui_api.header raw) st meth path req_body
      in
      (code, ctype, body, cors_header raw path)

let malformed =
  ( http_bad_request,
    "application/json; charset=utf-8",
    "{\"error\":\"malformed HTTP request\"}",
    "" )

let dispatch_raw ?manual ?views ~gate st peer raw =
  let code, ctype, body, cors =
    Option.fold ~none:malformed
      ~some:(answer ?manual ?views ~gate st peer raw)
      (Ui_hub.Ui_api.split_http raw)
  in
  Printf.sprintf
    "HTTP/1.1 %d %s\r\n\
     Content-Type: %s\r\n\
     Content-Length: %d\r\n\
     Cache-Control: no-store\r\n\
     %sConnection: close\r\n\
     \r\n\
     %s"
    code
    (Ui_hub.Ui_api.status_text code)
    ctype (String.length body) cors body

let close_quietly fd =
  match Unix.close fd with () -> () | exception Unix.Unix_error _ -> ()

let serve_client ?manual ?views ~gate st (client, peer) =
  let ready, _, _ = Unix.select [ client ] [] [] client_read_timeout_s in
  if ready <> [] then
    let buf = Bytes.create read_buf_size in
    let n = Unix.read client buf 0 read_buf_size in
    if n > 0 then
      write_all client
        (dispatch_raw ?manual ?views ~gate st peer (Bytes.sub_string buf 0 n))

let handle_client ?manual ?views ~gate st (client, peer) =
  Fun.protect
    ~finally:(fun () -> close_quietly client)
    (fun () ->
      match serve_client ?manual ?views ~gate st (client, peer) with
      | () -> ()
      | exception Unix.Unix_error ((Unix.EPIPE | Unix.ECONNRESET), _, _) -> ())

let make_restorer st views enabled =
  if not enabled then None
  else
    let steps = Ui_hub.Session_restorer.hub_game_steps ~views st in
    Some (Ui_hub.Session_restorer.create steps)

let open_socket ~listen ~port =
  let sock = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.setsockopt sock Unix.SO_REUSEADDR true;
  (* The runs and view daemons the hub starts must not keep its port. *)
  Unix.set_close_on_exec sock;
  let addr = Unix.inet_addr_of_string listen in
  Unix.bind sock (Unix.ADDR_INET (addr, port));
  Unix.listen sock backlog;
  sock

let run_loop ~sock ?manual ~views ?restorer ~gate st =
  let running = ref true in
  let rec loop () =
    if !running then (
      Ui_hub.Run_manager.reap_all st;
      Option.iter Ui_hub.Manual_control.sweep manual;
      Ui_hub.Console_view.sweep views;
      Option.iter Ui_hub.Session_restorer.tick restorer;
      let ready, _, _ = Unix.select [ sock ] [] [] poll_timeout_s in
      if ready <> [] then
        handle_client ?manual ~views ~gate st (Unix.accept sock);
      loop ())
    else 0
  in
  loop ()

let serve (f : flags) =
  (* A browser closing an HTTP socket mid-response must raise EPIPE, not kill
     the server with SIGPIPE (no SIGPIPE on Windows). *)
  if not Sys.win32 then Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  let config_path =
    Option.value f.config ~default:(Console_config.default_path ())
  in
  let st =
    Ui_hub.Run_manager.create ~config_path ?runs_dir:f.cli.runs_dir
      ~listen:f.listen ()
  in
  let manual =
    Option.map
      (fun access ->
        Ui_hub.Manual_control.create access
          (Ui_hub.Manual_session.hub_console_steps st))
      f.manual
  in
  let views = Ui_hub.View_session.create st in
  let restorer = make_restorer st views f.restore in
  (* Made here, given only to the hub's page (Run_gate): a run started with it
     is a person's. *)
  let gate = Ui_hub.Run_gate.create (Ui_hub.Person_token.create ()) in
  let sock = open_socket ~listen:f.listen ~port:f.port in
  Printf.printf "GamePilot Hub listening on http://%s:%d (config: %s)\n%!"
    f.listen f.port config_path;
  Option.iter
    (fun a ->
      Printf.printf "Manual control on (%s)\n%!"
        (Ui_hub.Manual_access.access_name a))
    f.manual;
  run_loop ~sock ?manual ~views ?restorer ~gate st

let main args =
  let defaults =
    {
      cli = Console_cli.empty;
      port = default_port;
      listen = default_listen;
      config = None;
      manual = None;
      restore = true;
    }
  in
  Result.map serve (parse defaults args)

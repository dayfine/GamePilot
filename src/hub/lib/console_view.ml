let ( let* ) = Result.bind

type facts = {
  console : Console_config.console;
  watch_port : int option;
  occupant : Console_occupant.t option;
  held : bool;
}

type source =
  | Running of int
  | Window of Console_occupant.t
  | Capture of { device : string; fourcc : string option }

(* Where the picture comes from, in order: a daemon already up, the window of
   the app holding the console, the free Switch's capture card. *)
let choose f =
  match (f.watch_port, f.occupant, f.console.backend) with
  | Some port, _, _ -> Ok (Running port)
  | None, Some o, _ -> Ok (Window o)
  | None, None, _ when f.held ->
      Error
        ("console " ^ f.console.id
       ^ " is held and its daemon is not up yet: try again")
  | None, None, Switch { capture; capture_fourcc; _ } ->
      Ok (Capture { device = capture; fourcc = capture_fourcc })
  | None, None, Mgba _ ->
      Error
        ("console " ^ f.console.id
       ^ " has no daemon up to watch: start a run or Take Control")

(* A window is read through ScreenCaptureKit by a view-only daemon; a capture
   card through a daemon with no controller board, recording or keep-awake. *)
let daemon_argv ~daemon ~listen ~watch_port = function
  | Running _ -> []
  | Window (o : Console_occupant.t) ->
      [ daemon; "--backend"; "view"; "--window-pid"; string_of_int o.pid ]
      @ [ "--crop"; "auto"; "--source"; o.command ]
      @ [ "--port"; "0"; "--watch-port"; string_of_int watch_port ]
      @ [ "--listen"; listen ]
  | Capture { device; fourcc } ->
      [ daemon; "--backend"; "switch"; "--capture"; device ]
      @ Option.fold ~none:[] ~some:(fun f -> [ "--capture-fourcc"; f ]) fourcc
      @ [ "--no-record"; "--keepawake"; "0" ]
      @ [ "--port"; "0"; "--watch-port"; string_of_int watch_port ]
      @ [ "--listen"; listen ]

let port_of_url url =
  let after_host =
    match String.index_from_opt url 0 ':' with
    | Some i when String.length url > i + 3 && String.sub url i 3 = "://" ->
        String.sub url (i + 3) (String.length url - i - 3)
    | _ -> url
  in
  match String.index_opt after_host ':' with
  | None -> None
  | Some i ->
      let rest =
        String.sub after_host (i + 1) (String.length after_host - i - 1)
      in
      let digits =
        match String.index_opt rest '/' with
        | Some j -> String.sub rest 0 j
        | None -> rest
      in
      int_of_string_opt digits

type view_steps = {
  facts : string -> (facts, string) result;
  free_port : unit -> (int, string) result;
  start_daemon : console:string -> string list -> (int, string) result;
  stop_daemon : int -> unit;
  daemon_alive : int -> bool;
  now_ms : unit -> int;
}

(* One console viewed: through its own daemon ([pid]) or another's page. *)
type entry = {
  source : source;
  pid : int option;
  watch_port : int;
  mutable renewed_ms : int;
}

type t = {
  steps : view_steps;
  lease_ms : int;
  daemon : string;
  listen : string;
  entries : (string, entry) Hashtbl.t;
  mutable stopping : int list;  (** stopped daemons not yet reaped *)
}

let default_lease_ms = 30_000

let create ?(lease_ms = default_lease_ms) ~daemon ~listen steps =
  { steps; lease_ms; daemon; listen; entries = Hashtbl.create 2; stopping = [] }

type action = Start | Stop

let action_of_path path =
  match String.split_on_char '/' path with
  | [ ""; "api"; "consoles"; id; "view"; "start" ] when id <> "" ->
      Some (id, Start)
  | [ ""; "api"; "consoles"; id; "view"; "stop" ] when id <> "" ->
      Some (id, Stop)
  | _ -> None

let http_not_found = 404
let http_server_error = 500

let source_name = function
  | Running _ -> "daemon"
  | Window _ -> "window"
  | Capture _ -> "capture"

let source_text = function
  | Running port -> Printf.sprintf "the GamePilot daemon's page (port %d)" port
  | Window o ->
      "the window of " ^ Console_occupant.describe o ^ ", nothing sent to it"
  | Capture { device; _ } ->
      Printf.sprintf "capture card %s, no controller board" device

let entry_json console e =
  `Assoc
    [
      ("console", `String console);
      ("source", `String (source_name e.source));
      ("watch_port", `Int e.watch_port);
      ("ours", `Bool (e.pid <> None));
      ("text", `String (source_text e.source));
    ]

let open_view t console source =
  match source with
  | Running port -> Ok { source; pid = None; watch_port = port; renewed_ms = 0 }
  | Window _ | Capture _ ->
      let server e = (http_server_error, e) in
      let* port = Result.map_error server (t.steps.free_port ()) in
      let argv =
        daemon_argv ~daemon:t.daemon ~listen:t.listen ~watch_port:port source
      in
      let* pid = Result.map_error server (t.steps.start_daemon ~console argv) in
      Ok { source; pid = Some pid; watch_port = port; renewed_ms = 0 }

let stop_daemon t pid =
  t.steps.stop_daemon pid;
  t.stopping <- pid :: t.stopping

let release t console =
  Option.iter
    (fun e ->
      Option.iter (stop_daemon t) e.pid;
      Hashtbl.remove t.entries console)
    (Hashtbl.find_opt t.entries console)

(* A view the hub started and still up is kept; another daemon's page is
   looked up again, since that daemon may have gone. *)
let live t console =
  match Hashtbl.find_opt t.entries console with
  | Some ({ pid = Some pid; _ } as e) when t.steps.daemon_alive pid -> Some e
  | Some _ | None -> None

let not_found r = Result.map_error (fun e -> (http_not_found, e)) r

let new_view t console =
  release t console;
  let* facts = not_found (t.steps.facts console) in
  let* source = not_found (choose facts) in
  open_view t console source

let start t console =
  let* e =
    match live t console with Some e -> Ok e | None -> new_view t console
  in
  e.renewed_ms <- t.steps.now_ms ();
  Hashtbl.replace t.entries console e;
  Ok (entry_json console e)

let stop t console =
  let found = Hashtbl.mem t.entries console in
  release t console;
  Ok (`Assoc [ ("console", `String console); ("stopped", `Bool found) ])

let handle t console = function
  | Start -> start t console
  | Stop -> stop t console

let expired t e =
  t.steps.now_ms () - e.renewed_ms > t.lease_ms
  ||
  match e.pid with Some pid -> not (t.steps.daemon_alive pid) | None -> false

let sweep t =
  t.stopping <- List.filter t.steps.daemon_alive t.stopping;
  Hashtbl.fold
    (fun console e acc -> if expired t e then console :: acc else acc)
    t.entries []
  |> List.iter (release t)

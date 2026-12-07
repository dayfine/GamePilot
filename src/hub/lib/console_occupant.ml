type holder = Live_run.Open_files.t = {
  pid : int;
  command : string;
  name : string;
}

let parse_lsof = Live_run.Open_files.parse

type t = { pid : int; command : string; app : string }

let is_gamepilot command =
  let base = Filename.remove_extension (Filename.basename command) in
  base = "gamepilot" || base = "gamepilot_daemon"

let known_apps = [ ("SerialPrograms", "Pokémon Automation") ]

let app_name command =
  Option.value (List.assoc_opt command known_apps) ~default:command

let serial_of (c : Console_config.console) =
  match c.backend with Switch { serial; _ } -> serial | Mgba _ -> None

let of_holder (h : holder) =
  { pid = h.pid; command = h.command; app = app_name h.command }

let holds serial (h : holder) = h.name = serial && not (is_gamepilot h.command)

let outside holders console =
  Option.bind (serial_of console) (fun serial ->
      Option.map of_holder (List.find_opt (holds serial) holders))

let describe o =
  if o.app = o.command then Printf.sprintf "%s (pid %d)" o.app o.pid
  else Printf.sprintf "%s (%s, pid %d)" o.app o.command o.pid

let to_json o =
  `Assoc
    [
      ("pid", `Int o.pid);
      ("command", `String o.command);
      ("app", `String o.app);
      ("text", `String (describe o));
    ]

let probe consoles =
  let ports =
    List.filter_map serial_of consoles |> List.filter Sys.file_exists
  in
  if Sys.win32 || ports = [] then []
  else Live_run.Open_files.list ("--" :: ports)

let check_free (console : Console_config.console) =
  match outside (probe [ console ]) console with
  | None -> Ok ()
  | Some o ->
      Error
        (Printf.sprintf "console %s is occupied outside GamePilot by %s"
           console.id (describe o))

let on_port holders console =
  Option.bind (serial_of console) (fun serial ->
      List.find_opt (fun (h : holder) -> h.name = serial) holders)

let unclaimed_board id (h : holder) =
  Printf.sprintf
    "console %s's controller board is already open by %s (pid %d), which holds \
     no claim the hub can see: stop it, or start it with the hub's --runs-dir"
    id h.command h.pid

let check_unheld (console : Console_config.console) =
  match on_port (probe [ console ]) console with
  | None -> Ok ()
  | Some h -> Error (unclaimed_board console.id h)

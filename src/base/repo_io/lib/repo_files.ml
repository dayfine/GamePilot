let locate_in ~roots path =
  List.find_map
    (fun root ->
      let candidate = Filename.concat root path in
      if Sys.file_exists candidate then Some candidate else None)
    roots

let data_roots () =
  let env_root =
    match Sys.getenv_opt "GAMEPILOT_DATA" with
    | Some dir when dir <> "" -> [ dir ]
    | _ -> []
  in
  let exe_dir = Filename.dirname Sys.executable_name in
  env_root
  @ [
      Filename.concat exe_dir "data";
      Filename.concat (Filename.dirname exe_dir) "data";
    ]

let locate path =
  let rec up dir =
    let candidate = Filename.concat dir path in
    if Sys.file_exists candidate then Some candidate
    else
      let parent = Filename.dirname dir in
      if parent = dir then None else up parent
  in
  match up (Sys.getcwd ()) with
  | Some _ as found -> found
  | None -> locate_in ~roots:(data_roots ()) path

let require path =
  match locate path with
  | Some found -> Ok found
  | None -> Error (path ^ " not found from here: run in the repo")

let read_bytes path =
  Result.bind (require path) (fun file ->
      File_io.result (fun () ->
          In_channel.with_open_bin file In_channel.input_all))

let read_json path = Result.bind (require path) Json_file.read

let daemon_basename =
  if Sys.win32 then "gamepilot_daemon.exe" else "gamepilot_daemon"

let dev_daemon = "daemon/build/gamepilot_daemon"

(* The dev build's daemon in a folder above [dir]: a [gamepilot] built in the
   repo (src/_build/...) finds the repo's daemon wherever it runs from. *)
let rec dev_daemon_above dir =
  let candidate = Filename.concat dir dev_daemon in
  let parent = Filename.dirname dir in
  match (Sys.file_exists candidate, parent = dir) with
  | true, _ -> Some candidate
  | false, true -> None
  | false, false -> dev_daemon_above parent

let default_daemon () =
  match Sys.getenv_opt "GAMEPILOT_DAEMON" with
  | Some path when path <> "" -> path
  | _ -> (
      let exe_dir = Filename.dirname Sys.executable_name in
      let candidates =
        [
          List.fold_left Filename.concat exe_dir [ "bin"; daemon_basename ];
          Filename.concat exe_dir daemon_basename;
        ]
      in
      match List.find_opt Sys.file_exists candidates with
      | Some found -> found
      | None -> Option.value (dev_daemon_above exe_dir) ~default:dev_daemon)

let home_dir () =
  match Sys.getenv_opt "HOME" with
  | Some h when h <> "" -> h
  | _ -> (
      match Sys.getenv_opt "USERPROFILE" with
      | Some h when h <> "" -> h
      | _ -> ".")

let data_dir var name =
  match Sys.getenv_opt var with
  | Some dir when dir <> "" -> dir
  | _ ->
      List.fold_left Filename.concat (home_dir ())
        [ ".local"; "share"; "gamepilot"; name ]

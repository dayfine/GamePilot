let ( let* ) = Result.bind
let format_version = 1
let file_name = "field_move_users.json"
let dir_perm = 0o755

let default_path () =
  Filename.concat
    (Repo_io.Repo_files.data_dir "GAMEPILOT_FRLG_CONFIG" "frlg")
    file_name

let text_of (id, v) = match v with `String text -> Some (id, text) | _ -> None

let consoles_of_json json =
  match json with
  | `Assoc fields -> (
      match List.assoc_opt "consoles" fields with
      | Some (`Assoc consoles) -> Ok (List.filter_map text_of consoles)
      | Some _ -> Error "consoles: not an object"
      | None -> Ok [])
  | _ -> Error "not an object"

let load ?path () =
  let path = Option.value path ~default:(default_path ()) in
  if not (Sys.file_exists path) then Ok []
  else
    let* json = Repo_io.Json_file.read path in
    consoles_of_json json |> Result.map_error (fun e -> path ^ ": " ^ e)

let load_console ?path ~console_id () =
  let* consoles = load ?path () in
  Ok (List.assoc_opt (String.trim console_id) consoles)

(* The directory and its parents made; an error says why one was not. *)
let rec ensure_dir dir =
  if dir = "" || dir = "." || dir = "/" || Sys.file_exists dir then Ok ()
  else
    let parent = Filename.dirname dir in
    let* () = if parent <> dir then ensure_dir parent else Ok () in
    Repo_io.File_io.result (fun () -> Sys.mkdir dir dir_perm)

let to_json consoles =
  `Assoc
    [
      ("version", `Int format_version);
      ("consoles", `Assoc (List.map (fun (id, t) -> (id, `String t)) consoles));
    ]

let save_console ?path ~console_id text =
  let path = Option.value path ~default:(default_path ()) in
  let* consoles = load ~path () in
  let id = String.trim console_id in
  let consoles =
    List.sort
      (fun (a, _) (b, _) -> String.compare a b)
      ((id, text) :: List.remove_assoc id consoles)
  in
  let* () = ensure_dir (Filename.dirname path) in
  Repo_io.Json_file.write path (to_json consoles)

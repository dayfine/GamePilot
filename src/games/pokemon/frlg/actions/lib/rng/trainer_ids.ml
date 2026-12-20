type t = { tid : int option; sid : int option }

let none = { tid = None; sid = None }
let max_id = 0xffff
let config_env = "GAMEPILOT_FRLG_CONFIG"
let config_file = "trainer_ids.json"
let consoles_key = "consoles"
let ( let* ) = Result.bind
let env_var name = "GAMEPILOT_FRLG_" ^ String.uppercase_ascii name

let check_id ~label n =
  if n >= 0 && n <= max_id then Ok (Some n)
  else Error (Printf.sprintf "%s is %d, not 0..%d" label n max_id)

let env_id name =
  let var = env_var name in
  match Sys.getenv_opt var with
  | None | Some "" -> Ok None
  | Some raw -> (
      match int_of_string_opt (String.trim raw) with
      | None -> Error (Printf.sprintf "%s is %S, not 0..%d" var raw max_id)
      | Some n -> check_id ~label:var n)

let json_id ~path name fields =
  match List.assoc_opt name fields with
  | None | Some `Null -> Ok None
  | Some (`Int n) -> check_id ~label:(path ^ ": " ^ name) n
  | Some _ -> Error (Printf.sprintf "%s: %s is not an integer" path name)

let config_path () =
  Filename.concat (Repo_io.Repo_files.data_dir config_env "frlg") config_file

let ids_of ~path fields =
  let* tid = json_id ~path "tid" fields in
  let* sid = json_id ~path "sid" fields in
  Ok { tid; sid }

(* [key]'s object in [fields], [None] when absent; [where] names it in errors. *)
let sub_object ~where key fields =
  match List.assoc_opt key fields with
  | None | Some `Null -> Ok None
  | Some (`Assoc sub) -> Ok (Some sub)
  | Some _ -> Error (where ^ " is not an object")

(* A console's ids for one game, under "consoles"."<console>"."<game>", when the
   run knows its console and the file has that entry. *)
let console_entry ~path ~console_id ~game fields =
  match console_id with
  | None -> Ok None
  | Some id -> (
      let where = Printf.sprintf "%s: consoles.%s" path id in
      let* consoles =
        sub_object ~where:(path ^ ": consoles") consoles_key fields
      in
      let* console =
        Option.fold ~none:(Ok None) ~some:(sub_object ~where id) consoles
      in
      let where = where ^ "." ^ game in
      let* entry =
        Option.fold ~none:(Ok None) ~some:(sub_object ~where game) console
      in
      match entry with
      | None -> Ok None
      | Some e -> Result.map Option.some (ids_of ~path:where e))

let file_fields path =
  if not (Sys.file_exists path) then Ok []
  else
    let* json = Repo_io.Json_file.read path in
    match json with
    | `Assoc fields -> Ok fields
    | _ -> Error (path ^ ": expected a JSON object")

let file_ids ~console_id ~game =
  let path = config_path () in
  let* fields = file_fields path in
  let* top = ids_of ~path fields in
  let* entry = console_entry ~path ~console_id ~game fields in
  Ok (Option.value entry ~default:top)

let pick a b = if Option.is_some a then a else b
let default_game = "firered"

let load ?console_id ?(game = default_game) () =
  let* tid = env_id "tid" in
  let* sid = env_id "sid" in
  let* f =
    if Option.is_some tid && Option.is_some sid then Ok none
    else file_ids ~console_id ~game
  in
  Ok { tid = pick tid f.tid; sid = pick sid f.sid }

(* [fields] with [key]'s object replaced by [put] of the old one (or of [[]]). *)
let update_object key put fields =
  let old =
    match List.assoc_opt key fields with Some (`Assoc o) -> o | _ -> []
  in
  List.remove_assoc key fields @ [ (key, `Assoc (put old)) ]

let with_console_entry ~console_id ~game ~tid ~sid fields =
  let ids = `Assoc [ ("tid", `Int tid); ("sid", `Int sid) ] in
  let put_game games = List.remove_assoc game games @ [ (game, ids) ] in
  update_object consoles_key (update_object console_id put_game) fields

let record ~console_id ~game ~tid ~sid =
  let* (_ : int option) = check_id ~label:"tid" tid in
  let* (_ : int option) = check_id ~label:"sid" sid in
  let path = config_path () in
  let* fields = file_fields path in
  Repo_io.Json_file.write path
    (`Assoc (with_console_entry ~console_id ~game ~tid ~sid fields))

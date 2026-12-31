type backend =
  | Switch of {
      serial : string option;
      capture : string;
      capture_fourcc : string option;
    }
  | Mgba of { port : int }

type console = {
  id : string;
  name : string;
  backend : backend;
  watch_port : int option;
}

type t = console list

let ( let* ) = Result.bind
let default_mgba_port = Console_fields.default_mgba_port
let console_id_env = "GAMEPILOT_CONSOLE_ID"
let dir_perm = 0o755

let default_path () =
  Filename.concat
    (Repo_io.Repo_files.data_dir "GAMEPILOT_CONFIG" "config")
    "consoles.json"

let valid_id = Console_fields.valid_id
let valid_capture_fourcc = Console_fields.valid_capture_fourcc

let decode_backend ~where fields =
  let* kind = Console_fields.req_string ~where "backend" fields in
  match kind with
  | "switch" ->
      let* capture = Console_fields.req_string ~where "capture" fields in
      let* serial = Console_fields.opt_string ~where "serial" fields in
      let* capture_fourcc = Console_fields.opt_capture_fourcc ~where fields in
      Ok (Switch { serial; capture; capture_fourcc })
  | "mgba" ->
      let* port = Console_fields.opt_port_field ~where "mgba_port" fields in
      Ok (Mgba { port = Option.value port ~default:default_mgba_port })
  | other -> Error (where ^ "unknown backend " ^ other)

let decode_console_fields ~where fields =
  let* id = Console_fields.req_string ~where "id" fields in
  let* () =
    if valid_id id then Ok ()
    else
      Error (where ^ "id " ^ id ^ " must use lowercase letters, digits, - or _")
  in
  let* name = Console_fields.req_string ~where "name" fields in
  let* backend = decode_backend ~where fields in
  let* watch_port = Console_fields.opt_port_field ~where "watch_port" fields in
  Ok { id; name; backend; watch_port }

let decode_console i = function
  | `Assoc fields ->
      decode_console_fields ~where:(Printf.sprintf "consoles[%d]: " i) fields
  | _ -> Error (Printf.sprintf "consoles[%d]: expected a JSON object" i)

let decode_list items =
  let step (i, acc) item =
    let* c = decode_console i item in
    if List.exists (fun x -> x.id = c.id) acc then
      Error ("duplicate console id: " ^ c.id)
    else Ok (i + 1, c :: acc)
  in
  let* _, rev =
    List.fold_left
      (fun acc item -> Result.bind acc (fun s -> step s item))
      (Ok (0, []))
      items
  in
  Ok (List.rev rev)

let of_json = function
  | `Assoc fields -> (
      match List.assoc_opt "consoles" fields with
      | Some (`List items) -> decode_list items
      | Some _ -> Error "consoles must be a JSON list"
      | None -> Error "missing consoles field")
  | _ -> Error "consoles.json: expected a JSON object"

let opt_field k f = Option.fold ~none:[] ~some:(fun v -> [ (k, f v) ])

let encode_console c =
  let base = [ ("id", `String c.id); ("name", `String c.name) ] in
  let extra =
    match c.backend with
    | Switch { serial; capture; capture_fourcc } ->
        [ ("backend", `String "switch"); ("capture", `String capture) ]
        @ opt_field "serial" (fun v -> `String v) serial
        @ opt_field "capture_fourcc" (fun v -> `String v) capture_fourcc
    | Mgba { port } -> [ ("backend", `String "mgba"); ("mgba_port", `Int port) ]
  in
  `Assoc (base @ extra @ opt_field "watch_port" (fun p -> `Int p) c.watch_port)

let to_json consoles =
  `Assoc [ ("consoles", `List (List.map encode_console consoles)) ]

let load ?path () =
  let path = Option.value path ~default:(default_path ()) in
  if not (Sys.file_exists path) then Ok []
  else
    let* json = Repo_io.Json_file.read path in
    of_json json

let rec ensure_dir dir =
  if dir <> "" && dir <> "." && dir <> "/" && not (Sys.file_exists dir) then (
    let parent = Filename.dirname dir in
    if parent <> dir then ensure_dir parent;
    Sys.mkdir dir dir_perm)

let save ?path consoles =
  let path = Option.value path ~default:(default_path ()) in
  ensure_dir (Filename.dirname path);
  Repo_io.Json_file.write path (to_json consoles)

let find consoles id = List.find_opt (fun c -> c.id = id) consoles

let upsert consoles c =
  if List.exists (fun x -> x.id = c.id) consoles then
    List.map (fun x -> if x.id = c.id then c else x) consoles
  else consoles @ [ c ]

let remove consoles id =
  let kept = List.filter (fun x -> x.id <> id) consoles in
  (kept, List.length kept <> List.length consoles)

let opt_arg flag = Option.fold ~none:[] ~some:(fun v -> [ flag; v ])

let to_run_args c =
  match c.backend with
  | Switch { serial; capture; capture_fourcc } ->
      [ "--backend"; "switch"; "--capture"; capture ]
      @ opt_arg "--capture-fourcc" capture_fourcc
      @ opt_arg "--serial" serial
  | Mgba { port } -> [ "--backend"; "mgba"; "--mgba-port"; string_of_int port ]

let lookup = Console_name.lookup ~id:(fun c -> c.id) ~name:(fun c -> c.name)
let configured_ids = Console_name.ids ~id:(fun c -> c.id)

let matches_switch ~serial ~capture c =
  match c.backend with
  | Switch s -> s.serial = serial && s.capture = capture
  | Mgba _ -> false

let match_by_switch_flags consoles args =
  let serial = Flag_list.value "--serial" args in
  match Flag_list.value "--capture" args with
  | Some capture -> List.find_opt (matches_switch ~serial ~capture) consoles
  | None -> None

let has_mgba_port p c =
  match c.backend with Mgba m -> m.port = p | Switch _ -> false

let match_by_mgba_flags consoles args =
  if Flag_list.value "--backend" args = Some "switch" then None
  else
    Option.bind
      (Option.bind (Flag_list.value "--mgba-port" args) int_of_string_opt)
      (fun p -> List.find_opt (has_mgba_port p) consoles)

let match_by_flags consoles args =
  match match_by_switch_flags consoles args with
  | Some _ as hit -> hit
  | None -> match_by_mgba_flags consoles args

let env_console_id_value = function
  | Some v -> v
  | None -> (
      match Sys.getenv_opt console_id_env with
      | Some s when String.trim s <> "" -> Some (String.trim s)
      | _ -> None)

let effective_watch_port ~explicit c =
  Option.value explicit ~default:(Option.value c.watch_port ~default:0)

let with_watch_port ?(backend = []) c rest =
  match c.watch_port with
  | Some p
    when Flag_list.watch_active (backend @ rest)
         && not (Flag_list.has_watch_port rest) ->
      [ "--watch-port"; string_of_int p ] @ rest
  | _ -> rest

let resolve ?path ?env_console_id explicit =
  let chosen =
    match explicit with
    | Some id -> Some id
    | None -> env_console_id_value env_console_id
  in
  let* consoles = load ?path () in
  match (chosen, consoles) with
  | Some id, _ -> lookup consoles id
  | None, [ only ] -> Ok only
  | None, [] -> Error "no console configured (run: gamepilot setup)"
  | None, _ ->
      Error
        (Printf.sprintf "specify --console ID (configured: %s) or set %s"
           (configured_ids consoles) console_id_env)

(* No --console: --serial+--capture, then GAMEPILOT_CONSOLE_ID, --mgba-port. *)
let resolve_implicit consoles ~env_id rest =
  match match_by_switch_flags consoles rest with
  | Some _ as hit -> hit
  | None -> (
      match Option.bind env_id (find consoles) with
      | Some _ as hit -> hit
      | None -> match_by_mgba_flags consoles rest)

let expand_implicit ?path ?env_console_id rest =
  if (not (Flag_list.watch_active rest)) || Flag_list.has_watch_port rest then
    Ok rest
  else
    match load ?path () with
    | Error _ -> Ok rest
    | Ok consoles ->
        let env_id = env_console_id_value env_console_id in
        let hit = resolve_implicit consoles ~env_id rest in
        Ok (Option.fold ~none:rest ~some:(fun c -> with_watch_port c rest) hit)

let as_console c rest =
  let backend = to_run_args c in
  backend @ with_watch_port ~backend c rest

(* No --console, no backend flags and no GAMEPILOT_CONSOLE_ID: the only
   configured console, when there is one; else the flags as given. *)
let only_console ?path ?env_console_id rest =
  let env_id = env_console_id_value env_console_id in
  if Flag_list.names_backend rest || Option.is_some env_id then None
  else
    match load ?path () with
    | Ok [ only ] -> Some (as_console only rest)
    | Ok _ | Error _ -> None

let expand_console_flag ?path ?env_console_id args =
  let* chosen, rest = Flag_list.extract "--console" args in
  match chosen with
  | None -> (
      match only_console ?path ?env_console_id rest with
      | Some expanded -> Ok expanded
      | None -> expand_implicit ?path ?env_console_id rest)
  | Some _ ->
      let* c = resolve ?path chosen in
      Ok (as_console c rest)

let fourcc_text = Option.fold ~none:"" ~some:(( ^ ) ", capture_fourcc=")

let describe_backend = function
  | Switch { serial = Some s; capture; capture_fourcc } ->
      Printf.sprintf "switch, serial=%s, capture=%s%s" s capture
        (fourcc_text capture_fourcc)
  | Switch { serial = None; capture; capture_fourcc } ->
      Printf.sprintf "switch, capture=%s%s (no serial)" capture
        (fourcc_text capture_fourcc)
  | Mgba { port } -> Printf.sprintf "mgba, port=%d" port

let describe c =
  let watch =
    Option.fold ~none:"" ~some:(Printf.sprintf ", watch_port=%d") c.watch_port
  in
  Printf.sprintf "%s (%s): %s%s" c.id c.name (describe_backend c.backend) watch

module Device_discovery = Device_discovery

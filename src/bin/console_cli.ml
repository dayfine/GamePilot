type t = {
  console : string option;
  owner : string option;
  runs_dir : string option;
  daemon : string option;
}

let empty = { console = None; owner = None; runs_dir = None; daemon = None }

let step ?(console = false) ?(owner = false) ?(runs_dir = false)
    ?(daemon = false) t = function
  | "--console" :: v :: rest when console ->
      Some ({ t with console = Some v }, rest)
  | "--owner" :: v :: rest when owner -> Some ({ t with owner = Some v }, rest)
  | "--runs-dir" :: v :: rest when runs_dir ->
      Some ({ t with runs_dir = Some v }, rest)
  | "--daemon" :: v :: rest when daemon ->
      Some ({ t with daemon = Some v }, rest)
  | _ -> None

let unknown_arg ?cmd args =
  let prefix = Option.fold ~none:"" ~some:(fun c -> c ^ ": ") cmd in
  match args with
  | a :: _ -> Error (prefix ^ "unknown argument " ^ a)
  | [] -> Error (prefix ^ "unexpected end of arguments")

let parse_nonneg ~flag v =
  match int_of_string_opt v with
  | Some n when n >= 0 -> Ok n
  | _ -> Error ("bad " ^ flag ^ " " ^ v)

let claim_root () = Console_claim.Claim.default_root ()
let resolve_owner t = Console_claim.Owner.current ?flag:t.owner ()
let ( let* ) = Result.bind

(* The configured id of the console named ("b" for console-b), or the name as
   typed when no console is configured. *)
let configured_id typed =
  let* consoles = Console_config.load () in
  if consoles = [] then Ok typed
  else
    Result.map
      (fun (c : Console_config.console) -> c.id)
      (Console_config.lookup consoles typed)

let console_key typed =
  let* id = configured_id typed in
  Console_claim.Claim.key_of_console id

let require_console_owner ~cmd t =
  let* typed =
    Option.to_result ~none:(cmd ^ ": --console ID is required") t.console
  in
  let* key = console_key typed in
  Ok (key, resolve_owner t)

let resolve_console_key_opt t =
  match t.console with
  | None -> Ok None
  | Some typed -> Result.map Option.some (console_key typed)

let daemon_or_default t =
  Option.value t.daemon ~default:(Repo_io.Repo_files.default_daemon ())

let runs_dir_or_default t =
  Option.value t.runs_dir ~default:(Run_record.default_runs_dir ())

let apply_session t (s : Console_session.options) =
  {
    s with
    daemon = Option.value t.daemon ~default:s.daemon;
    runs_dir = Option.value t.runs_dir ~default:s.runs_dir;
  }

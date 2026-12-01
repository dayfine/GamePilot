module Toggle = Console_claim.Keepawake_toggle
module Claim = Console_claim.Claim

let ( let* ) = Result.bind
let http_bad_request = 400
let http_not_found = 404
let http_server_error = 500
let consoles_prefix = "/api/consoles/"
let toggle_suffix = "/keepawake"
let lookup_path = "/api/keepawake"

(* [path] split at its '?'. *)
let split_query path =
  match String.index_opt path '?' with
  | None -> (path, "")
  | Some i ->
      (String.sub path 0 i, String.sub path (i + 1) (String.length path - i - 1))

let toggle_of_path path =
  let path, query = split_query path in
  let n = String.length path
  and pl = String.length consoles_prefix
  and sl = String.length toggle_suffix in
  let on =
    match query with "on=1" -> Some true | "on=0" -> Some false | _ -> None
  in
  if
    n > pl + sl
    && String.starts_with ~prefix:consoles_prefix path
    && String.ends_with ~suffix:toggle_suffix path
  then
    let id = String.sub path pl (n - pl - sl) in
    match on with
    | Some on when not (String.contains id '/') -> Some (id, on)
    | _ -> None
  else None

let watch_port_of_path path =
  match split_query path with
  | p, query when p = lookup_path -> (
      match String.split_on_char '=' query with
      | [ "watch_port"; v ] -> int_of_string_opt v
      | _ -> None)
  | _ -> None

let cross_origin path =
  Option.is_some (toggle_of_path path)
  || Option.is_some (watch_port_of_path path)

let setting_fields (t : Toggle.toggled) =
  [
    ("on", `Bool t.setting.on);
    ("seconds", `Int t.setting.seconds);
    ("key", `String t.setting.key);
  ]

let toggled_json = function
  | None -> `Null
  | Some (t : Toggle.toggled) ->
      `Assoc
        (setting_fields t @ [ ("by", `String t.by); ("at_ms", `Int t.at_ms) ])

let in_force ~root (c : Console_config.console) =
  match Result.bind (Claim.key_of_console c.id) (Toggle.read ~root) with
  | Ok t -> t
  | Error _ -> None

let toggle ~root ~owner id ~on =
  let* key =
    Result.map_error (fun e -> (http_bad_request, e)) (Claim.key_of_console id)
  in
  let* _setting, told =
    Result.map_error
      (fun e -> (http_server_error, e))
      (Live_run.Keepawake_control.toggle ~root key ~owner ~on ())
  in
  let* toggled =
    Result.map_error (fun e -> (http_server_error, e)) (Toggle.read ~root key)
  in
  Ok
    (`Assoc
       [
         ("console", `String id);
         ("keepawake", toggled_json toggled);
         ("daemon", `String (Live_run.Keepawake_control.describe_told told));
       ])

let daemon_watch_port = function
  | Claim.Held { holder = { daemon = Some d; _ }; _ } -> d.watch_port
  | Held _ | Free | Held_unread _ -> None

(* The console's watch page now: its daemon's, else the configured one. *)
let watch_port_now ~root (c : Console_config.console) =
  let claim =
    Result.fold ~ok:(Claim.read ~root)
      ~error:(fun _ -> Claim.Free)
      (Claim.key_of_console c.id)
  in
  match daemon_watch_port claim with Some p -> Some p | None -> c.watch_port

let console_json ~root (c : Console_config.console) =
  `Assoc
    [
      ("console", `String c.id);
      ("name", `String c.name);
      ("keepawake", toggled_json (in_force ~root c));
    ]

let find_by_watch_port ~root consoles ~watch_port =
  let on_port c = watch_port_now ~root c = Some watch_port in
  match List.find_opt on_port consoles with
  | Some c -> Ok (console_json ~root c)
  | None ->
      Error
        ( http_not_found,
          Printf.sprintf "no console's watch page is on port %d" watch_port )

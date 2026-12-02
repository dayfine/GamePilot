type access = Local | Lan
type caller = { local : bool; control_header : bool }

let http_forbidden = 403
let nobody = { local = false; control_header = false }
let control_header = "X-GamePilot-Control"

let access_of_string = function
  | "local" -> Ok Local
  | "lan" -> Ok Lan
  | s -> Error ("--manual-control takes local or lan, not " ^ s)

let access_name = function Local -> "local" | Lan -> "lan"

let is_loopback = function
  | Unix.ADDR_UNIX _ -> true
  | Unix.ADDR_INET (a, _) ->
      let s = Unix.string_of_inet_addr a in
      String.starts_with ~prefix:"127." s
      || s = "::1"
      || String.starts_with ~prefix:"::ffff:127." s

let may_drive access caller =
  match access with
  | None -> false
  | Some Lan -> true
  | Some Local -> caller.local

let forbidden why = Error (http_forbidden, why)

let check access caller =
  match access with
  | None ->
      forbidden
        "manual control is off (start the hub with --manual-control local)"
  | Some _ when not caller.control_header ->
      forbidden ("manual control needs the " ^ control_header ^ " header")
  | Some _ when not (may_drive access caller) ->
      forbidden
        "manual control is for this machine only (--manual-control lan allows \
         others)"
  | Some _ -> Ok ()

let is_manual_path path =
  let path =
    match String.index_opt path '?' with
    | None -> path
    | Some i -> String.sub path 0 i
  in
  path = "/api/manual"
  || String.starts_with ~prefix:"/api/consoles/" path
     &&
     let parts = String.split_on_char '/' path in
     match parts with
     | [ ""; "api"; "consoles"; _; "manual"; _ ] -> true
     | _ -> false

(* Strip optional :port from an authority ("host:port" or "[::1]:port"). *)
let authority_host auth =
  let auth = String.lowercase_ascii (String.trim auth) in
  if auth = "" then None
  else if auth.[0] = '[' then
    match String.index_opt auth ']' with
    | Some i -> Some (String.sub auth 0 (i + 1))
    | None -> None
  else
    match String.index_opt auth ':' with
    | Some i -> Some (String.sub auth 0 i)
    | None -> Some auth

let http_prefix = "http://"
let https_prefix = "https://"

let strip_prefix prefix s =
  if String.starts_with ~prefix s then
    let n = String.length prefix in
    Some (String.sub s n (String.length s - n))
  else None

let origin_host origin =
  let origin = String.trim origin in
  let rest =
    match strip_prefix http_prefix origin with
    | Some _ as r -> r
    | None -> strip_prefix https_prefix origin
  in
  match rest with
  | Some r when not (String.contains r '/') -> authority_host r
  | Some _ | None -> None

let is_loopback_host h = h = "127.0.0.1" || h = "localhost" || h = "[::1]"

let same_host_origin ~host ~origin =
  match (Option.bind host authority_host, Option.bind origin origin_host) with
  | Some h, Some o when h = o || (is_loopback_host h && is_loopback_host o) ->
      Option.map String.trim origin
  | _ -> None

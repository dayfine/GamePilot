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

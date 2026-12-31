type kind = Run | Session

type daemon = {
  pid : int;
  port : int;
  watch_port : int option;
  watch_token : string option;
  log_dir : string;
  daemon_mtime : float option;
}

type holder = {
  kind : kind;
  id : string;
  owner : string;
  pid : int;
  since_ms : int;
  daemon : daemon option;
  args : string list;
}

type event =
  | Taken of holder
  | Released of holder
  | Stop_asked of { id : string; owner : string }
  | Forced of { id : string; owner : string }
  | Turned_off of { owner : string; note : string }
  | Turned_on of { owner : string }
  | Reserved of { for_owner : string; owner : string; note : string }
  | Reservation_ended of { owner : string }
  | Overridden of { owner : string; for_owner : string }
  | Keepawake_set of { owner : string; on : bool; seconds : int; key : string }

type line = { t_ms : int; event : event }

let ( let* ) = Result.bind
let kind_name = function Run -> "run" | Session -> "session"

let kind_of_name = function
  | "run" -> Ok Run
  | "session" -> Ok Session
  | other -> Error ("unknown holder kind " ^ other)

let opt f = Option.fold ~none:`Null ~some:f
let str s = `String s

let daemon_json (d : daemon) =
  let base =
    [
      ("pid", `Int d.pid);
      ("port", `Int d.port);
      ("watch_port", opt (fun p -> `Int p) d.watch_port);
      ("watch_token", opt str d.watch_token);
      ("log_dir", `String d.log_dir);
    ]
  in
  let fields =
    match d.daemon_mtime with
    | None -> base
    | Some mtime -> base @ [ ("daemon_mtime", `Float mtime) ]
  in
  `Assoc fields

let holder_json h =
  `Assoc
    [
      ("kind", `String (kind_name h.kind));
      ("id", `String h.id);
      ("owner", `String h.owner);
      ("pid", `Int h.pid);
      ("since_ms", `Int h.since_ms);
      ("daemon", opt daemon_json h.daemon);
      ("args", `List (List.map str h.args));
    ]

let field fields key =
  Option.to_result ~none:("missing " ^ key) (List.assoc_opt key fields)

let int_field fields key =
  match field fields key with
  | Ok (`Int i) -> Ok i
  | Ok _ -> Error (key ^ ": expected an integer")
  | Error e -> Error e

let string_field fields key =
  match field fields key with
  | Ok (`String s) -> Ok s
  | Ok _ -> Error (key ^ ": expected a string")
  | Error e -> Error e

let optional_string fields key =
  match List.assoc_opt key fields with Some (`String s) -> Some s | _ -> None

let optional_float fields key =
  match List.assoc_opt key fields with
  | Some (`Float v) -> Some v
  | Some (`Int i) -> Some (float_of_int i)
  | _ -> None

let assoc name = function
  | `Assoc fields -> Ok fields
  | _ -> Error (name ^ ": expected an object")

let daemon_of_json json =
  let* f = assoc "daemon" json in
  let* pid = int_field f "pid" in
  let* port = int_field f "port" in
  let* log_dir = string_field f "log_dir" in
  let watch_port =
    match List.assoc_opt "watch_port" f with
    | Some (`Int p) -> Some p
    | _ -> None
  in
  let watch_token = optional_string f "watch_token" in
  let daemon_mtime = optional_float f "daemon_mtime" in
  Ok { pid; port; watch_port; watch_token; log_dir; daemon_mtime }

let holder_of_json json =
  let* f = assoc "claim" json in
  let* kind = Result.bind (string_field f "kind") kind_of_name in
  let* id = string_field f "id" in
  let* owner = string_field f "owner" in
  let* pid = int_field f "pid" in
  let* since_ms = int_field f "since_ms" in
  let* daemon =
    match List.assoc_opt "daemon" f with
    | None | Some `Null -> Ok None
    | Some d -> Result.map Option.some (daemon_of_json d)
  in
  let args =
    match List.assoc_opt "args" f with
    | Some (`List l) ->
        List.filter_map (function `String a -> Some a | _ -> None) l
    | _ -> []
  in
  Ok { kind; id; owner; pid; since_ms; daemon; args }

let by_owner name ~id ~owner =
  [ ("event", `String name); ("id", `String id); ("owner", `String owner) ]

let access name ~owner rest =
  ("event", `String name) :: ("owner", `String owner) :: rest

let event_fields = function
  | Taken h -> [ ("event", `String "taken"); ("holder", holder_json h) ]
  | Released h -> [ ("event", `String "released"); ("holder", holder_json h) ]
  | Stop_asked { id; owner } -> by_owner "stop_asked" ~id ~owner
  | Forced { id; owner } -> by_owner "forced" ~id ~owner
  | Turned_off { owner; note } -> access "off" ~owner [ ("note", `String note) ]
  | Turned_on { owner } -> access "on" ~owner []
  | Reserved { for_owner; owner; note } ->
      access "reserved" ~owner
        [ ("for", `String for_owner); ("note", `String note) ]
  | Reservation_ended { owner } -> access "reservation_ended" ~owner []
  | Overridden { owner; for_owner } ->
      access "overridden" ~owner [ ("for", `String for_owner) ]
  | Keepawake_set { owner; on; seconds; key } ->
      access "keepawake" ~owner
        [ ("on", `Bool on); ("seconds", `Int seconds); ("key", `String key) ]

let line_json l = `Assoc (("t_ms", `Int l.t_ms) :: event_fields l.event)

(* Off, on and the reservation's events, all done by an owner. *)
let access_of_fields f name =
  let* owner = string_field f "owner" in
  let text key = string_field f key in
  match name with
  | "off" -> Result.map (fun note -> Turned_off { owner; note }) (text "note")
  | "on" -> Ok (Turned_on { owner })
  | "reserved" ->
      let* for_owner = text "for" in
      let* note = text "note" in
      Ok (Reserved { for_owner; owner; note })
  | "reservation_ended" -> Ok (Reservation_ended { owner })
  | _ ->
      Result.map (fun for_owner -> Overridden { owner; for_owner }) (text "for")

let keepawake_of_fields f =
  let* owner = string_field f "owner" in
  let* on =
    match field f "on" with
    | Ok (`Bool b) -> Ok b
    | Ok _ -> Error "on: expected a bool"
    | Error e -> Error e
  in
  let* seconds = int_field f "seconds" in
  let* key = string_field f "key" in
  Ok (Keepawake_set { owner; on; seconds; key })

let event_of_fields f = function
  | "taken" ->
      Result.map
        (fun h -> Taken h)
        (Result.bind (field f "holder") holder_of_json)
  | "released" ->
      Result.map
        (fun h -> Released h)
        (Result.bind (field f "holder") holder_of_json)
  | ("stop_asked" | "forced") as name ->
      let* id = string_field f "id" in
      let* owner = string_field f "owner" in
      Ok
        (if name = "forced" then Forced { id; owner }
         else Stop_asked { id; owner })
  | ("off" | "on" | "reserved" | "reservation_ended" | "overridden") as name ->
      access_of_fields f name
  | "keepawake" -> keepawake_of_fields f
  | other -> Error ("unknown history event " ^ other)

let line_of_json json =
  let* f = assoc "history line" json in
  let* t_ms = int_field f "t_ms" in
  let* name = string_field f "event" in
  let* event = event_of_fields f name in
  Ok { t_ms; event }

let describe = function
  | Taken h ->
      Printf.sprintf "taken by %s %s (%s)" (kind_name h.kind) h.id h.owner
  | Released h -> Printf.sprintf "released by %s %s" (kind_name h.kind) h.id
  | Stop_asked { id; owner } -> Printf.sprintf "stop of %s asked by %s" id owner
  | Forced { id; owner } -> Printf.sprintf "%s forced by %s's stop" id owner
  | Turned_off { owner; note } ->
      Printf.sprintf "turned off by %s: %s" owner note
  | Turned_on { owner } -> "turned on by " ^ owner
  | Reserved { for_owner; owner; note } ->
      Printf.sprintf "reserved for %s by %s: %s" for_owner owner note
  | Reservation_ended { owner } -> "reservation ended by " ^ owner
  | Overridden { owner; for_owner } ->
      Printf.sprintf "used by %s despite the reservation for %s" owner for_owner
  | Keepawake_set { owner; on = true; seconds; key } ->
      Printf.sprintf "keep-awake on by %s: %s after %d s idle" owner key seconds
  | Keepawake_set { owner; on = false; _ } -> "keep-awake off by " ^ owner

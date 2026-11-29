type kind = Run | Session

type daemon = {
  pid : int;
  port : int;
  watch_port : int option;
  watch_token : string option;
  log_dir : string;
}

type holder = {
  kind : kind;
  id : string;
  owner : string;
  pid : int;
  since_ms : int;
  daemon : daemon option;
}

type event =
  | Taken of holder
  | Released of holder
  | Stop_asked of { id : string; owner : string }
  | Forced of { id : string; owner : string }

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
  `Assoc
    [
      ("pid", `Int d.pid);
      ("port", `Int d.port);
      ("watch_port", opt (fun p -> `Int p) d.watch_port);
      ("watch_token", opt str d.watch_token);
      ("log_dir", `String d.log_dir);
    ]

let holder_json h =
  `Assoc
    [
      ("kind", `String (kind_name h.kind));
      ("id", `String h.id);
      ("owner", `String h.owner);
      ("pid", `Int h.pid);
      ("since_ms", `Int h.since_ms);
      ("daemon", opt daemon_json h.daemon);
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
  Ok { pid; port; watch_port; watch_token; log_dir }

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
  Ok { kind; id; owner; pid; since_ms; daemon }

let by_owner name ~id ~owner =
  [ ("event", `String name); ("id", `String id); ("owner", `String owner) ]

let event_fields = function
  | Taken h -> [ ("event", `String "taken"); ("holder", holder_json h) ]
  | Released h -> [ ("event", `String "released"); ("holder", holder_json h) ]
  | Stop_asked { id; owner } -> by_owner "stop_asked" ~id ~owner
  | Forced { id; owner } -> by_owner "forced" ~id ~owner

let line_json l = `Assoc (("t_ms", `Int l.t_ms) :: event_fields l.event)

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
  | other -> Error ("unknown history event " ^ other)

let line_of_json json =
  let* f = assoc "history line" json in
  let* t_ms = int_field f "t_ms" in
  let* name = string_field f "event" in
  let* event = event_of_fields f name in
  Ok { t_ms; event }

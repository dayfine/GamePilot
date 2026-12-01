let ( let* ) = Result.bind
let ms_per_s = 1000.
let now_ms () = int_of_float (Unix.gettimeofday () *. ms_per_s)

type setting = { on : bool; seconds : int; key : string }
type toggled = { setting : setting; by : string; at_ms : int }

let default_seconds = 180
let default_key = "RStickNudge"
let max_seconds = 86_400
let field_name = "keepawake"

let console_file ~root key =
  Filename.concat (Filename.concat root key) "console.json"

(* console.json's fields: none when it does not exist yet. *)
let read_fields path =
  if not (Sys.file_exists path) then Ok []
  else
    match Repo_io.Json_file.read path with
    | Ok (`Assoc fields) -> Ok fields
    | Ok _ -> Error (path ^ ": expected an object")
    | Error e -> Error e

let get fields name decode =
  match List.assoc_opt name fields with
  | Some v -> decode v
  | None -> Error ("keepawake." ^ name ^ ": missing")

let typed name what = function
  | Some v -> Ok v
  | None -> Error ("keepawake." ^ name ^ ": expected " ^ what)

let bool fields name =
  get fields name (fun v ->
      typed name "a bool" (match v with `Bool b -> Some b | _ -> None))

let int fields name =
  get fields name (fun v ->
      typed name "an integer" (match v with `Int i -> Some i | _ -> None))

let text fields name =
  get fields name (fun v ->
      typed name "a string" (match v with `String s -> Some s | _ -> None))

let toggled_of_json = function
  | `Assoc f ->
      let* on = bool f "on" in
      let* seconds = int f "seconds" in
      let* key = text f "key" in
      let* by = text f "by" in
      let* at_ms = int f "at_ms" in
      Ok { setting = { on; seconds; key }; by; at_ms }
  | _ -> Error "keepawake: expected an object"

let toggled_json t =
  `Assoc
    [
      ("on", `Bool t.setting.on);
      ("seconds", `Int t.setting.seconds);
      ("key", `String t.setting.key);
      ("by", `String t.by);
      ("at_ms", `Int t.at_ms);
    ]

let read ~root key =
  let* fields = read_fields (console_file ~root key) in
  match List.assoc_opt field_name fields with
  | None | Some `Null -> Ok None
  | Some j -> Result.map Option.some (toggled_of_json j)

let turned ~on ?seconds ?key last =
  let last = Option.map (fun t -> t.setting) last in
  let pick given from default =
    match (given, last) with
    | Some v, _ -> v
    | None, Some l -> from l
    | None, None -> default
  in
  {
    on;
    seconds = pick seconds (fun l -> l.seconds) default_seconds;
    key = pick key (fun l -> l.key) default_key;
  }

(* console.json with [keepawake] replaced (or removed), the other fields as
   they were. *)
let write_field ~root key value =
  let path = console_file ~root key in
  let* fields = read_fields path in
  let others = List.remove_assoc field_name fields in
  let fields =
    match value with None -> others | Some v -> others @ [ (field_name, v) ]
  in
  Repo_io.Json_file.write path (`Assoc fields)

let set ~root key ~owner (s : setting) =
  if s.seconds < 1 || s.seconds > max_seconds then
    Error (Printf.sprintf "keep-awake seconds must be 1..%d" max_seconds)
  else
    let* () =
      Claim.record ~root key
        (Claim_record.Keepawake_set
           { owner; on = s.on; seconds = s.seconds; key = s.key })
    in
    write_field ~root key
      (Some (toggled_json { setting = s; by = owner; at_ms = now_ms () }))

let clear ~root key =
  if Sys.file_exists (console_file ~root key) then write_field ~root key None
  else Ok ()

let describe s =
  if s.on then Printf.sprintf "on: %s after %d s idle" s.key s.seconds
  else "off"

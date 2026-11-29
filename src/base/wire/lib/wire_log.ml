open Json_fields

type json = Yojson.Safe.t
type direction = In | Out | Daemon

type log_line = {
  dir : direction;
  t_ms : float;
  conn : int option;
  owner : string option;
  msg : Jsonrpc.message;
}

let direction_of_string = function
  | "in" -> Ok In
  | "out" -> Ok Out
  | "daemon" -> Ok Daemon
  | s -> error "wire log line: dir %S is not in, out or daemon" s

let string_of_direction = function
  | In -> "in"
  | Out -> "out"
  | Daemon -> "daemon"

(* Last field first, as the record expression this replaces read them, so the
   first error is the same. *)
let log_line_of_json j =
  let what = "wire log line" in
  let* msg = field what "msg" j in
  let* msg = Jsonrpc.message_of_json msg in
  let* owner = optional_field to_string what "owner" j in
  let* conn = optional_field to_int what "conn" j in
  let* t_ms = float_field what "t_ms" j in
  let* dir = string_field what "dir" j in
  let+ dir = direction_of_string dir in
  { dir; t_ms; conn; owner; msg }

let optional name f = Option.fold ~none:[] ~some:(fun v -> [ (name, f v) ])

let json_of_log_line { dir; t_ms; conn; owner; msg } =
  `Assoc
    ([ ("dir", `String (string_of_direction dir)); ("t_ms", `Float t_ms) ]
    @ optional "conn" (fun c -> `Int c) conn
    @ optional "owner" (fun o -> `String o) owner
    @ [ ("msg", Jsonrpc.json_of_message msg) ])

open Json_fields

type json = Yojson.Safe.t
type error = { code : int; message : string; data : json option }

(* Each decoder reads the last field first, as the record expression it
   replaces did, so the first error is the same. *)
let error_of_json j =
  let what = "error" in
  let* data = field_opt what "data" j in
  let* message = string_field what "message" j in
  let+ code = int_field what "code" j in
  { code; message; data }

let json_of_data = function Some d -> [ ("data", d) ] | None -> []

let json_of_error { code; message; data } =
  `Assoc
    ([ ("code", `Int code); ("message", `String message) ] @ json_of_data data)

type request = { id : int; call : Jsonrpc_call.call }
type response = { id : int; outcome : (json, error) result }

type message =
  | Request of request
  | Response of response
  | Notification of Jsonrpc_notification.notification

let check_version j =
  let* version = field_opt "message" "jsonrpc" j in
  match version with
  | Some (`String "2.0") -> Ok ()
  | _ -> error "message: jsonrpc must be \"2.0\""

let params j =
  let+ p = field_opt "message" "params" j in
  match p with Some p -> p | None -> `Assoc []

(* The method, then [call] before [id], as the expressions this replaces read
   them. *)
let request_of_json id m j =
  let* name = to_string "message.method" m in
  let* params = params j in
  let* call = Jsonrpc_call.call_of_json name params in
  let+ id = to_int "message.id" id in
  Request { id; call }

let outcome_of_json id j =
  let* result = field_opt "message" "result" j in
  let* error_ = field_opt "message" "error" j in
  match (result, error_) with
  | Some r, None -> Ok (Ok r)
  | None, Some e ->
      let+ e = error_of_json e in
      Error e
  | _ -> error "response %d: needs exactly one of result and error" id

let response_of_json id j =
  let* id = to_int "message.id" id in
  let+ outcome = outcome_of_json id j in
  Response { id; outcome }

(* [j] is an object (its version was read), so reading its params cannot fail
   before the method is checked. *)
let notification_of_json m j =
  let* p = params j in
  Result.map
    (fun n -> Notification n)
    (Jsonrpc_notification.notification_of_params p m)

let message_of_json j =
  let* () = check_version j in
  let* id = field_opt "message" "id" j in
  let* m = field_opt "message" "method" j in
  match (id, m) with
  | Some id, Some m -> request_of_json id m j
  | Some id, None -> response_of_json id j
  | None, Some m -> notification_of_json m j
  | None, None ->
      error "message: neither a request, a response nor a notification"

let envelope rest = `Assoc (("jsonrpc", `String "2.0") :: rest)

let json_of_request { id; call } =
  [
    ("id", `Int id);
    ("method", `String (Jsonrpc_call.method_name call));
    ("params", Jsonrpc_call.params_of_call call);
  ]

let json_of_message = function
  | Request r -> envelope (json_of_request r)
  | Response { id; outcome = Ok r } ->
      envelope [ ("id", `Int id); ("result", r) ]
  | Response { id; outcome = Error e } ->
      envelope [ ("id", `Int id); ("error", json_of_error e) ]
  | Notification n -> envelope (Jsonrpc_notification.json_of_notification n)

let message_of_string s =
  let* j = parse_json s in
  message_of_json j

let string_of_message m = Yojson.Safe.to_string (json_of_message m)

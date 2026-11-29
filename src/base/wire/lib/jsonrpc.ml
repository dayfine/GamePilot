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

type call =
  | Hello of { protocol : int; client : string }
  | Load_state of { path : string }
  | Reset
  | Save_state of { path : string }
  | Save_frame of { path : string }
  | Upload_template of { png : string }
  | Subscribe of Probe.probe_spec list
  | Unsubscribe of string list
  | Submit of {
      batch_id : string;
      start_at_t_ms : float option;
      commands : Command.command list;
    }
  | Cancel
  | Cancel_then of { batch_id : string; commands : Command.command list }
  | Status
  | Lease_acquire of { owner : string; ttl_ms : int option }
  | Lease_release

type request = { id : int; call : call }
type response = { id : int; outcome : (json, error) result }
type gap = { from_seq : int; to_seq : int; from_t_ms : float; to_t_ms : float }

type notification =
  | Frame of { load : int; frame : Probe.frame }
  | Gap of gap
  | Batch_done of Command.batch_done
  | Watch_plan of Watch.plan
  | Watch_log of string
  | Watch_run of Watch_run.t
  | Watch_counters of Watch.counter list
  | Stop of string
  | Keepawake of { key : string; idle_ms : int }

type message =
  | Request of request
  | Response of response
  | Notification of notification

let method_name = function
  | Hello _ -> "hello"
  | Load_state _ -> "backend.load_state"
  | Reset -> "backend.reset"
  | Save_state _ -> "backend.save_state"
  | Save_frame _ -> "backend.save_frame"
  | Upload_template _ -> "probe.upload_template"
  | Subscribe _ -> "subscribe"
  | Unsubscribe _ -> "unsubscribe"
  | Submit _ -> "submit"
  | Cancel | Cancel_then _ -> "cancel"
  | Status -> "status"
  | Lease_acquire _ -> "lease.acquire"
  | Lease_release -> "lease.release"

let hello_of_params what params =
  let* client = string_field what "client" params in
  let+ protocol = int_field what "protocol" params in
  Hello { protocol; client }

let upload_template_of_params what params =
  let* png = string_field what "png" params in
  match Base64.decode png with
  | Some png -> Ok (Upload_template { png })
  | None -> error "%s.png: expected padded base64" what

let lease_acquire_of_params what params =
  let* ttl_ms = optional_field to_int what "ttl_ms" params in
  let+ owner = string_field what "owner" params in
  Lease_acquire { owner; ttl_ms }

(* [start_at_t_ms], then [commands] before [batch_id], as the expressions this
   replaces read them. *)
let batch_of_params what params =
  let* start_at_t_ms = optional_field to_float what "start_at_t_ms" params in
  let* commands = list_field what "commands" params in
  let* commands = map_list Command.command_of_json commands in
  let+ batch_id = string_field what "batch_id" params in
  (batch_id, start_at_t_ms, commands)

let submit_of_params what params =
  let+ batch_id, start_at_t_ms, commands = batch_of_params what params in
  Submit { batch_id; start_at_t_ms; commands }

let cancel_of_params what params =
  let* then_ = field_opt what "then" params in
  match then_ with
  | None -> Ok Cancel
  | Some then_ ->
      let+ batch_id, _, commands = batch_of_params (what ^ ".then") then_ in
      Cancel_then { batch_id; commands }

let call_of_params what params =
  let path call = Result.map call (string_field what "path" params) in
  function
  | "hello" -> hello_of_params what params
  | "backend.load_state" -> path (fun path -> Load_state { path })
  | "backend.reset" -> Ok Reset
  | "backend.save_state" -> path (fun path -> Save_state { path })
  | "backend.save_frame" -> path (fun path -> Save_frame { path })
  | "probe.upload_template" -> upload_template_of_params what params
  | "subscribe" ->
      let* probes = list_field what "probes" params in
      let+ probes = map_list Probe.probe_spec_of_json probes in
      Subscribe probes
  | "unsubscribe" ->
      Result.map
        (fun ids -> Unsubscribe ids)
        (string_list_field what "ids" params)
  | "submit" -> submit_of_params what params
  | "cancel" -> cancel_of_params what params
  | "status" -> Ok Status
  | "lease.acquire" -> lease_acquire_of_params what params
  | "lease.release" -> Ok Lease_release
  | m -> error "unknown method %S" m

let call_of_json name params = call_of_params (name ^ ".params") params name

let submit_params ?start_at_t_ms batch_id commands =
  let start_at =
    Option.fold ~none:[]
      ~some:(fun t -> [ ("start_at_t_ms", `Float t) ])
      start_at_t_ms
  in
  `Assoc
    ((("batch_id", `String batch_id) :: start_at)
    @ [ ("commands", `List (List.map Command.json_of_command commands)) ])

let params_of_call = function
  | Hello { protocol; client } ->
      `Assoc [ ("protocol", `Int protocol); ("client", `String client) ]
  | Load_state { path } | Save_state { path } | Save_frame { path } ->
      `Assoc [ ("path", `String path) ]
  | Upload_template { png } -> `Assoc [ ("png", `String (Base64.encode png)) ]
  | Subscribe probes ->
      `Assoc [ ("probes", `List (List.map Probe.json_of_probe_spec probes)) ]
  | Unsubscribe ids -> `Assoc [ ("ids", json_of_strings ids) ]
  | Submit { batch_id; start_at_t_ms; commands } ->
      submit_params ?start_at_t_ms batch_id commands
  | Cancel_then { batch_id; commands } ->
      `Assoc [ ("then", submit_params batch_id commands) ]
  | Lease_acquire { owner; ttl_ms } ->
      `Assoc
        (("owner", `String owner)
        :: Option.fold ~none:[] ~some:(fun ms -> [ ("ttl_ms", `Int ms) ]) ttl_ms
        )
  | Reset | Cancel | Status | Lease_release -> `Assoc []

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
  let* call = call_of_json name params in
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

let frame_notification_of_json p =
  let* frame = Probe.frame_of_json p in
  let+ load = int_field "frame" "load" p in
  Frame { load; frame }

let gap_of_json p =
  let what = "gap" in
  let* to_t_ms = float_field what "to_t_ms" p in
  let* from_t_ms = float_field what "from_t_ms" p in
  let* to_seq = int_field what "to_seq" p in
  let+ from_seq = int_field what "from_seq" p in
  Gap { from_seq; to_seq; from_t_ms; to_t_ms }

let keepawake_of_json p =
  let* idle_ms = int_field "keepawake" "idle_ms" p in
  let+ key = string_field "keepawake" "key" p in
  Keepawake { key; idle_ms }

let notification_of_params p = function
  | `String "frame" -> frame_notification_of_json p
  | `String "gap" -> gap_of_json p
  | `String "batch_done" ->
      Result.map (fun d -> Batch_done d) (Command.batch_done_of_json p)
  | `String "watch.plan" ->
      Result.map (fun x -> Watch_plan x) (Watch.plan_of_json p)
  | `String "watch.log" ->
      Result.map (fun x -> Watch_log x) (Watch.line_of_json p)
  | `String "watch.run" ->
      Result.map (fun x -> Watch_run x) (Watch_run.of_json p)
  | `String "watch.counters" ->
      Result.map (fun x -> Watch_counters x) (Watch.counters_of_json p)
  | `String "stop" -> Result.map (fun x -> Stop x) (Watch.reason_of_json p)
  | `String "keepawake" -> keepawake_of_json p
  | m -> error "unknown notification %s" (Yojson.Safe.to_string m)

(* [j] is an object (its version was read), so reading its params cannot fail
   before the method is checked. *)
let notification_of_json m j =
  let* p = params j in
  Result.map (fun n -> Notification n) (notification_of_params p m)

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

let json_of_gap { from_seq; to_seq; from_t_ms; to_t_ms } =
  `Assoc
    [
      ("from_seq", `Int from_seq);
      ("to_seq", `Int to_seq);
      ("from_t_ms", `Float from_t_ms);
      ("to_t_ms", `Float to_t_ms);
    ]

let json_of_notification = function
  | Frame { load; frame } ->
      [
        ("method", `String "frame"); ("params", Probe.json_of_frame ~load frame);
      ]
  | Gap gap -> [ ("method", `String "gap"); ("params", json_of_gap gap) ]
  | Batch_done d ->
      [
        ("method", `String "batch_done");
        ("params", Command.json_of_batch_done d);
      ]
  | Watch_plan plan ->
      [ ("method", `String "watch.plan"); ("params", Watch.json_of_plan plan) ]
  | Watch_log line ->
      [ ("method", `String "watch.log"); ("params", Watch.json_of_line line) ]
  | Watch_run run ->
      [ ("method", `String "watch.run"); ("params", Watch_run.to_json run) ]
  | Watch_counters items ->
      [
        ("method", `String "watch.counters");
        ("params", Watch.json_of_counters items);
      ]
  | Stop reason ->
      [ ("method", `String "stop"); ("params", Watch.json_of_reason reason) ]
  | Keepawake { key; idle_ms } ->
      [
        ("method", `String "keepawake");
        ("params", `Assoc [ ("key", `String key); ("idle_ms", `Int idle_ms) ]);
      ]

let json_of_request { id; call } =
  [
    ("id", `Int id);
    ("method", `String (method_name call));
    ("params", params_of_call call);
  ]

let json_of_message = function
  | Request r -> envelope (json_of_request r)
  | Response { id; outcome = Ok r } ->
      envelope [ ("id", `Int id); ("result", r) ]
  | Response { id; outcome = Error e } ->
      envelope [ ("id", `Int id); ("error", json_of_error e) ]
  | Notification n -> envelope (json_of_notification n)

let message_of_string s =
  let* j = parse_json s in
  message_of_json j

let string_of_message m = Yojson.Safe.to_string (json_of_message m)

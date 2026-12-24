open Json_fields

type json = Yojson.Safe.t

type call =
  | Hello of { protocol : int; client : string; run : Hello_run.t option }
  | Load_state of { path : string }
  | Reset
  | Save_state of { path : string }
  | Save_frame of { path : string }
  | Upload_template of { png : string }
  | Upload_point_map of { points : string; descriptors : string }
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
  | Lease_acquire of { owner : string; ttl_ms : int option; take_over : bool }
  | Lease_release
  | Shutdown
  | Keepawake_set of { seconds : int; key : string }
  | Viewport_set of { viewport : string }

let method_name = function
  | Hello _ -> "hello"
  | Load_state _ -> "backend.load_state"
  | Reset -> "backend.reset"
  | Save_state _ -> "backend.save_state"
  | Save_frame _ -> "backend.save_frame"
  | Upload_template _ -> "probe.upload_template"
  | Upload_point_map _ -> "probe.upload_point_map"
  | Subscribe _ -> "subscribe"
  | Unsubscribe _ -> "unsubscribe"
  | Submit _ -> "submit"
  | Cancel | Cancel_then _ -> "cancel"
  | Status -> "status"
  | Lease_acquire _ -> "lease.acquire"
  | Lease_release -> "lease.release"
  | Shutdown -> "shutdown"
  | Keepawake_set _ -> "keepawake.set"
  | Viewport_set _ -> "viewport.set"

let hello_of_params what params =
  let* client = string_field what "client" params in
  let* run =
    optional_field (fun _ j -> Hello_run.of_json j) what "run" params
  in
  let+ protocol = int_field what "protocol" params in
  Hello { protocol; client; run }

let bytes_field what key params =
  let* text = string_field what key params in
  match Base64.decode text with
  | Some bytes -> Ok bytes
  | None -> error "%s.%s: expected padded base64" what key

let upload_template_of_params what params =
  let+ png = bytes_field what "png" params in
  Upload_template { png }

let upload_point_map_of_params what params =
  let* points = bytes_field what "points" params in
  let+ descriptors = bytes_field what "descriptors" params in
  Upload_point_map { points; descriptors }

let lease_acquire_of_params what params =
  let* ttl_ms = optional_field to_int what "ttl_ms" params in
  let* take_over = optional_field to_bool what "take_over" params in
  let+ owner = string_field what "owner" params in
  Lease_acquire
    { owner; ttl_ms; take_over = Option.value take_over ~default:false }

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
  | "probe.upload_point_map" -> upload_point_map_of_params what params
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
  | "shutdown" -> Ok Shutdown
  | "keepawake.set" ->
      let* seconds = int_field what "seconds" params in
      let+ key = string_field what "key" params in
      Keepawake_set { seconds; key }
  | "viewport.set" ->
      Result.map
        (fun viewport -> Viewport_set { viewport })
        (string_field what "viewport" params)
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

(* [take_over] only when true, so a v1.27 acquire reads as it always did. *)
let lease_acquire_params owner ttl_ms take_over =
  let ttl = Option.fold ~none:[] ~some:(fun ms -> [ ("ttl_ms", `Int ms) ]) in
  let take = if take_over then [ ("take_over", `Bool true) ] else [] in
  `Assoc ((("owner", `String owner) :: ttl ttl_ms) @ take)

(* [run] only when given, so a tool's hello reads as it always did. *)
let hello_params protocol client run =
  let field =
    Option.fold ~none:[] ~some:(fun r -> [ ("run", Hello_run.to_json r) ])
  in
  `Assoc
    ([ ("protocol", `Int protocol); ("client", `String client) ] @ field run)

let params_of_call = function
  | Hello { protocol; client; run } -> hello_params protocol client run
  | Load_state { path } | Save_state { path } | Save_frame { path } ->
      `Assoc [ ("path", `String path) ]
  | Upload_template { png } -> `Assoc [ ("png", `String (Base64.encode png)) ]
  | Upload_point_map { points; descriptors } ->
      `Assoc
        [
          ("points", `String (Base64.encode points));
          ("descriptors", `String (Base64.encode descriptors));
        ]
  | Subscribe probes ->
      `Assoc [ ("probes", `List (List.map Probe.json_of_probe_spec probes)) ]
  | Unsubscribe ids -> `Assoc [ ("ids", json_of_strings ids) ]
  | Submit { batch_id; start_at_t_ms; commands } ->
      submit_params ?start_at_t_ms batch_id commands
  | Cancel_then { batch_id; commands } ->
      `Assoc [ ("then", submit_params batch_id commands) ]
  | Lease_acquire { owner; ttl_ms; take_over } ->
      lease_acquire_params owner ttl_ms take_over
  | Keepawake_set { seconds; key } ->
      `Assoc [ ("seconds", `Int seconds); ("key", `String key) ]
  | Viewport_set { viewport } -> `Assoc [ ("viewport", `String viewport) ]
  | Reset | Cancel | Status | Lease_release | Shutdown -> `Assoc []

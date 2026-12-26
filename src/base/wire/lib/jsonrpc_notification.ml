open Json_fields

type json = Yojson.Safe.t
type gap = { from_seq : int; to_seq : int; from_t_ms : float; to_t_ms : float }

type notification =
  | Frame of { load : int; frame : Probe_result.frame }
  | Gap of gap
  | Batch_done of Command.batch_done
  | Watch_plan of Watch.plan
  | Watch_log of string
  | Watch_run of Watch_run.t
  | Watch_counters of Watch.counter list
  | Watch_boxes of Watch.boxes
  | Stop of string
  | Keepawake of { key : string; idle_ms : int }

let frame_notification_of_json p =
  let* frame = Probe_result.frame_of_json p in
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
  | `String "watch.boxes" ->
      Result.map (fun x -> Watch_boxes x) (Watch.boxes_of_json p)
  | `String "stop" -> Result.map (fun x -> Stop x) (Watch.reason_of_json p)
  | `String "keepawake" -> keepawake_of_json p
  | m -> error "unknown notification %s" (Yojson.Safe.to_string m)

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
        ("method", `String "frame");
        ("params", Probe_result.json_of_frame ~load frame);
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
  | Watch_boxes boxes ->
      [
        ("method", `String "watch.boxes"); ("params", Watch.json_of_boxes boxes);
      ]
  | Stop reason ->
      [ ("method", `String "stop"); ("params", Watch.json_of_reason reason) ]
  | Keepawake { key; idle_ms } ->
      [
        ("method", `String "keepawake");
        ("params", `Assoc [ ("key", `String key); ("idle_ms", `Int idle_ms) ]);
      ]

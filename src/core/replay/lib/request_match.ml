let describe_stick name = function
  | None -> ""
  | Some (stick : Wire.stick) ->
      let x, y = (stick :> float * float) in
      Printf.sprintf " %s %g,%g" name x y

let describe_command = function
  | Wire.Press { buttons; left_stick; right_stick; hold_ms; cooldown_ms } ->
      Printf.sprintf "press %s%s%s hold %d cooldown %d"
        (String.concat "+" (List.map Wire.string_of_button buttons))
        (describe_stick "left" left_stick)
        (describe_stick "right" right_stick)
        hold_ms cooldown_ms
  | Wire.Wait { wait_ms } -> Printf.sprintf "wait %d" wait_ms

let describe_commands commands =
  "[" ^ String.concat "; " (List.map describe_command commands) ^ "]"

let describe_call_args = function
  | Wire.Submit { commands; start_at_t_ms; _ } ->
      let at =
        Option.fold ~none:""
          ~some:(fun t -> Printf.sprintf " at %g" t)
          start_at_t_ms
      in
      " " ^ describe_commands commands ^ at
  | Wire.Subscribe probes ->
      " ["
      ^ String.concat ", " (List.map (fun (p : Wire.probe_spec) -> p.id) probes)
      ^ "]"
  | Wire.Cancel_then { commands; _ } -> " then " ^ describe_commands commands
  | Wire.Unsubscribe ids -> " [" ^ String.concat ", " ids ^ "]"
  | _ -> ""

let describe = function
  | Wire.Request { id; call } ->
      Printf.sprintf "%s (id %d)%s" (Wire.method_name call) id
        (describe_call_args call)
  | m -> Wire.string_of_message m

type new_probes = Refused | Allowed of string list

type probes = {
  allowed : new_probes;
  logged : string list;
  added : string list;
}

let allowed r id =
  match r.allowed with Refused -> false | Allowed ids -> List.mem id ids

(* The probes a subscribe adds to the log's own ([logged]): ids no logged
   subscribe names, and allowed ones this one does not name, though the log
   subscribes them elsewhere. *)
let new_probes_of r ~logged sent =
  let named id = List.exists (fun (p : Wire.probe_spec) -> p.id = id) logged in
  List.filter
    (fun (p : Wire.probe_spec) ->
      (not (List.mem p.id r.logged)) || (allowed r p.id && not (named p.id)))
    sent

(* A subscribe matches the log's when, its new probes left out, it asks for the
   log's probes in their order, and each new probe is allowed. A probe with
   the id of one the logged subscribe names must match that one. *)
let subscribe_matches r ~logged ~sent =
  let added = new_probes_of r ~logged sent in
  List.filter (fun p -> not (List.memq p added)) sent = logged
  && List.for_all (fun (p : Wire.probe_spec) -> allowed r p.id) added

(* An unsubscribe matches the log's when it names the log's ids in their order,
   exactly or with the ids added since the recording left out. *)
let unsubscribe_matches r ~logged ~sent =
  sent = logged
  || List.filter (fun id -> not (List.mem id r.added)) sent = logged

(* The field of a probe request (subscribe, unsubscribe, template or point
   map upload) that does not match the log's. *)
let differing_probe_field r (e : Wire.request) (a : Wire.request) =
  match (e.call, a.call) with
  | Wire.Subscribe ep, Wire.Subscribe ap
    when not (subscribe_matches r ~logged:ep ~sent:ap) ->
      Some "probes"
  | Wire.Unsubscribe ei, Wire.Unsubscribe ai
    when not (unsubscribe_matches r ~logged:ei ~sent:ai) ->
      Some "ids"
  | Wire.Upload_template ep, Wire.Upload_template ap when ep.png <> ap.png ->
      Some "template"
  | Wire.Upload_point_map ep, Wire.Upload_point_map ap
    when ep.points <> ap.points || ep.descriptors <> ap.descriptors ->
      Some "point map"
  | _ -> None

(* The field of a submit that does not match the log's. *)
let differing_submit_field (e : Wire.request) (a : Wire.request) =
  match (e.call, a.call) with
  | Wire.Submit ec, Wire.Submit ac when ec.commands <> ac.commands ->
      Some "commands"
  | Wire.Submit ec, Wire.Submit ac when ec.start_at_t_ms <> ac.start_at_t_ms ->
      Some "start_at_t_ms"
  | Wire.Submit ec, Wire.Submit ac when ec.batch_id <> ac.batch_id ->
      Some "batch id"
  | _ -> None

(* The field of a cancel that does not match the log's: a plain one releases,
   one with [then] swaps the queued commands. *)
let differing_cancel_field (e : Wire.request) (a : Wire.request) =
  match (e.call, a.call) with
  | Wire.Cancel, Wire.Cancel_then _ | Wire.Cancel_then _, Wire.Cancel ->
      Some "then"
  | Wire.Cancel_then ec, Wire.Cancel_then ac when ec.commands <> ac.commands ->
      Some "commands"
  | Wire.Cancel_then ec, Wire.Cancel_then ac when ec.batch_id <> ac.batch_id ->
      Some "batch id"
  | _ -> None

(* The first field in which two requests of the same method differ. [hello]
   and [backend.load_state] params are not compared: client names and state
   paths vary by machine. *)
let differing_field r ~expected:(e : Wire.request) ~actual:(a : Wire.request) =
  let differing =
    [
      differing_probe_field r e a;
      differing_submit_field e a;
      differing_cancel_field e a;
    ]
  in
  match List.find_map Fun.id differing with
  | Some _ as field -> field
  | None -> if e.id <> a.id then Some "request id" else None

let with_added r ids =
  let fresh = List.filter (fun id -> not (List.mem id r.added)) ids in
  { r with added = r.added @ fresh }

let after r ~expected ~actual =
  match (expected, actual) with
  | ( Wire.Request { call = Subscribe logged; _ },
      Wire.Request { call = Subscribe sent; _ } ) ->
      new_probes_of r ~logged sent
      |> List.map (fun (p : Wire.probe_spec) -> p.id)
      |> with_added r
  | _ -> r

let unused r =
  match r.allowed with
  | Refused -> []
  | Allowed ids -> List.filter (fun id -> not (List.mem id r.added)) ids

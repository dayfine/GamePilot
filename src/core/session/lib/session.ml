include Client_connection

let stall_slack_ms = 1000.
let capture_stall_ms = Client_connection.capture_stall_ms
let client_name = "gamepilot-programs/0.1"
let protocol_version = 1

let hello ~client ~run t =
  let r =
    decoded_call t Wire.hello_result_of_json
      (Wire.Hello { protocol = protocol_version; client; run })
  in
  if r.protocol <> protocol_version then
    protocol_error "daemon speaks protocol %d, we speak %d" r.protocol
      protocol_version;
  t.watch_notes <- r.watch_notes;
  r.backend

(* The daemon keeps uploads for the connection's life: each goes once. *)
let upload_once uploaded key upload =
  match Hashtbl.find_opt uploaded key with
  | Some hash -> hash
  | None ->
      let hash = upload () in
      Hashtbl.replace uploaded key hash;
      hash

let upload_template t png =
  upload_once t.templates (Digest.string png) (fun () ->
      decoded_call t Wire.upload_template_result_of_json
        (Wire.Upload_template { png }))

let upload_point_map t ~points ~descriptors =
  let key = (Digest.string points, Digest.string descriptors) in
  upload_once t.point_maps key (fun () ->
      decoded_call t Wire.upload_point_map_result_of_json
        (Wire.Upload_point_map { points; descriptors }))

(* One [await] call. [deadline] is in daemon time; without any frame yet, the
   clock starts at the first one. [wall_deadline] catches stalled frames. *)
type wait = {
  pred : Wire.frame -> bool;
  timeout : float;
  wall_deadline : float;
  mutable deadline : float option;
}

let frame_deadline w (f : Wire.frame) =
  match w.deadline with
  | Some d -> d
  | None ->
      let d = f.t_ms +. w.timeout in
      w.deadline <- Some d;
      d

(* What the pumped event decides for the wait, if anything. *)
let wait_verdict t w = function
  | Some (f : Wire.frame) ->
      if f.t_ms > frame_deadline w f then Some Effects.Timeout
      else if w.pred f then Some (Effects.Holds f)
      else None
  | None ->
      if t.transport.wall_ms () > w.wall_deadline then Some Effects.Timeout
      else None

let rec wait_for_frames t w =
  check_wait t;
  match wait_verdict t w (pump_watched t) with
  | Some awaited -> awaited
  | None -> wait_for_frames t w

let await t pred timeout_ms =
  let timeout = float_of_int timeout_ms in
  let w =
    {
      pred;
      timeout;
      wall_deadline = t.transport.wall_ms () +. timeout +. stall_slack_ms;
      deadline = Option.map (fun now -> now +. timeout) t.now;
    }
  in
  check_wait t;
  match t.latest with
  | Some f when pred f -> Effects.Holds f
  | _ -> wait_for_frames t w

(* [backend.load_state] or [backend.reset]: a new load, so no frame held. *)
let load t call =
  let r = decoded_call t Wire.load_state_result_of_json call in
  t.load <- r.load;
  t.latest <- None;
  t.frame_wall_ms <- None;
  Queue.clear t.gaps;
  r.seq

let load_state t path = load t (Wire.Load_state { path })
let reset t = load t Wire.Reset

let take_gaps t =
  let items = Queue.fold (fun acc g -> g :: acc) [] t.gaps in
  Queue.clear t.gaps;
  List.rev items

let acquire_lease t (owner, ttl_ms) =
  ignore
    (decoded_call t Wire.Lease.acquire_result_of_json
       (Wire.Lease_acquire { owner; ttl_ms; take_over = t.lease_take_over })
      : Wire.Lease.t)

let renew_lease t ttl_ms =
  let ttl = match ttl_ms with Some _ -> ttl_ms | None -> t.lease_ttl_ms in
  acquire_lease t (t.lease_owner, ttl)

let save t request = decoded_call t Wire.save_result_of_json request

(* The first frame after a subscribe carries every subscribed result. *)
let first_results_timeout_ms = 1000

let has_results ids (f : Wire.frame) =
  List.for_all (fun id -> List.mem_assoc id f.probes) ids

(* The latest frame keeps no result of a probe that is gone, so a later
   subscribe of the same id waits for a fresh one. *)
let unsubscribe t ids =
  let removed =
    decoded_call t Wire.unsubscribe_result_of_json (Wire.Unsubscribe ids)
  in
  drop_results t ids;
  removed

(* A sampled set's refusal can end the wait: the caller holds nothing then, so
   the probes go back here. *)
let subscribe t probes =
  free_of_sample t probes;
  let ids =
    decoded_call t Wire.subscribe_result_of_json (Wire.Subscribe probes)
  in
  frames_due t ids;
  match await t (has_results ids) first_results_timeout_ms with
  | (_ : Effects.awaited) -> ids
  | exception (Effects.Rpc_error _ as refused) ->
      ignore (unsubscribe t ids : string list);
      raise refused

(* The old probes' results go only now: every frame they measured came before
   the daemon's answer, so what the latest frame shows next is the new ones'. *)
let swap_probes t probes =
  let ids =
    decoded_call t Wire.subscribe_result_of_json (Wire.Subscribe probes)
  in
  drop_results t ids;
  frames_due t ids

(* A note for the watch page: the daemon answers none. *)
let send_note t note = t.transport.send (Wire.Notification note)

(* JSON has no NaN or infinity: one would make the whole line unreadable. *)
let drawable ({ at = { x; y; w; h }; _ } : Wire.Watch.box) =
  List.for_all Float.is_finite [ x; y; w; h ]

(* An older daemon would answer the note with an error and end the run. *)
let show_boxes t (boxes : Wire.Watch.boxes) =
  if List.mem "boxes" t.watch_notes then
    let items = List.filter drawable boxes.items in
    send_note t (Wire.Watch_boxes { boxes with items })

(* The session's answer to an effect, [None] for one it does not handle. *)
let answer : type a. t -> a Effect.t -> (unit -> a) option =
 fun t eff ->
  match eff with
  | Effects.Submit commands -> Some (fun () -> Batch_calls.submit t commands)
  | Effects.Submit_at (start_at_t_ms, commands) ->
      Some (fun () -> Batch_calls.submit ~start_at_t_ms t commands)
  | Effects.Race (commands, stop) ->
      Some (fun () -> Batch_calls.race t commands stop)
  | Effects.Race_held (commands, stop) ->
      Some (fun () -> Batch_calls.race_held t commands stop)
  | Effects.Replace commands -> Some (fun () -> Batch_calls.replace t commands)
  | Effects.Race_to_swap { commands; stop; swap } ->
      Some (fun () -> Batch_calls.race_to_swap t commands ~stop ~swap)
  | Effects.Race_swapped { commands; stop; swap } ->
      Some (fun () -> Batch_calls.race_swapped t commands ~stop ~swap)
  | Effects.Release_held -> Some (fun () -> Batch_calls.release_held t)
  | Effects.Queue commands -> Some (fun () -> Batch_calls.queue t commands)
  | Effects.Await (pred, timeout_ms) -> Some (fun () -> await t pred timeout_ms)
  | Effects.Now -> Some (fun () -> Option.value t.now ~default:0.)
  | Effects.Read -> Some (fun () -> t.latest)
  | Effects.Take_gaps -> Some (fun () -> take_gaps t)
  | Effects.Renew_lease ttl_ms -> Some (fun () -> renew_lease t ttl_ms)
  | Effects.Load_state path -> Some (fun () -> load_state t path)
  | Effects.Reset -> Some (fun () -> reset t)
  | Effects.Save_state path ->
      Some (fun () -> save t (Wire.Save_state { path }))
  | Effects.Save_frame path ->
      Some (fun () -> save t (Wire.Save_frame { path }))
  | Effects.Upload_template png -> Some (fun () -> upload_template t png)
  | Effects.Camera_place.Upload_map { points; descriptors } ->
      Some (fun () -> upload_point_map t ~points ~descriptors)
  | Effects.Camera_place.Swap probes -> Some (fun () -> swap_probes t probes)
  | Effects.Subscribe probes -> Some (fun () -> subscribe t probes)
  | Effects.Unsubscribe ids -> Some (fun () -> unsubscribe t ids)
  | Effects.Sample { probes; rest_ms } ->
      Some (fun () -> sample t ~rest_ms probes)
  | Effects.End_sample -> Some (fun () -> end_sample t)
  | Effects.Show_plan plan ->
      Some (fun () -> send_note t (Wire.Watch_plan plan))
  | Effects.Show_log line -> Some (fun () -> send_note t (Wire.Watch_log line))
  | Effects.Show_run run -> Some (fun () -> send_note t (Wire.Watch_run run))
  | Effects.Show_counters items ->
      Some (fun () -> send_note t (Wire.Watch_counters items))
  | Effects.Show_boxes boxes -> Some (fun () -> show_boxes t boxes)
  | _ -> None

(* Errors go back into the program, so its own handlers see them. *)
let resume k answer =
  match answer () with
  | x -> Effect.Deep.continue k x
  | exception e -> Effect.Deep.discontinue k e

let handle t f =
  Effect.Deep.try_with f ()
    {
      effc =
        (fun eff -> Option.map (fun answer k -> resume k answer) (answer t eff));
    }

let run_with_backend ?(client = client_name) ?run ?lease ?(take_over = false)
    transport f =
  let t = create transport in
  t.lease_owner <- Option.fold ~none:client ~some:fst lease;
  t.lease_ttl_ms <- Option.bind lease snd;
  t.lease_take_over <- take_over;
  let backend = hello ~client ~run t in
  (* No [lease]: the first input takes it (v1.9). A refusal raises here. *)
  Option.iter (acquire_lease t) lease;
  handle t (fun () -> f backend)

let run ?client ?run ?lease ?take_over transport f =
  run_with_backend ?client ?run ?lease ?take_over transport
    (fun (_ : Wire.backend) -> f ())

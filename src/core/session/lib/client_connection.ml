type event = Message of Wire.message | Idle | Closed of string

type transport = {
  send : Wire.message -> unit;
  recv : unit -> event;
  wall_ms : unit -> float;
}

exception Protocol_error of string

type held = { batch_id : string; stopped_at : int }

type t = {
  transport : transport;
  mutable next_id : int;
  mutable next_batch : int;
  mutable latest : Wire.frame option;
  mutable frame_wall_ms : float option;
  mutable load : int;
  mutable now : float option;
  mutable stop : string option;
  responses : (int, (Wire.json, Wire.error) result) Hashtbl.t;
  dones : (string, Wire.batch_done) Hashtbl.t;
  templates : (Digest.t, Effects.template_hash) Hashtbl.t;
  point_maps : (Digest.t * Digest.t, Effects.Camera_place.map_hash) Hashtbl.t;
  mutable held : held option;
  queued : (string, unit) Hashtbl.t;
  gaps : Wire.gap Queue.t;
  mutable lease_owner : string;
  mutable lease_ttl_ms : int option;
  mutable lease_take_over : bool;
  mutable watch_notes : string list;
  mutable sampled : Sampled_probes.t option;
}

let create transport =
  {
    transport;
    next_id = 1;
    next_batch = 1;
    latest = None;
    frame_wall_ms = None;
    load = 0;
    now = None;
    stop = None;
    responses = Hashtbl.create 8;
    dones = Hashtbl.create 8;
    templates = Hashtbl.create 8;
    point_maps = Hashtbl.create 8;
    held = None;
    queued = Hashtbl.create 8;
    gaps = Queue.create ();
    lease_owner = "";
    lease_ttl_ms = None;
    lease_take_over = false;
    watch_notes = [];
    sampled = None;
  }

let protocol_error fmt = Printf.ksprintf (fun s -> raise (Protocol_error s)) fmt
let decoded = function Ok v -> v | Error e -> raise (Protocol_error e)

(* A frame carries only the results that changed since the previous one
   (contract v1.4; all of them after a subscribe or a load); the others are
   still the held ones. Held probes keep their place, new ones go last. *)
let with_held_results (held : Wire.frame option) (f : Wire.frame) =
  match held with
  | None -> f
  | Some held ->
      let latest (id, r) =
        (id, Option.value (List.assoc_opt id f.probes) ~default:r)
      in
      let is_new (id, _) = not (List.mem_assoc id held.probes) in
      {
        f with
        probes = List.map latest held.probes @ List.filter is_new f.probes;
      }

let take_frame t (frame : Wire.frame) =
  let f = with_held_results t.latest frame in
  t.latest <- Some f;
  t.frame_wall_ms <- Some (t.transport.wall_ms ());
  t.now <- Some f.t_ms;
  Some f

let send_request t c =
  let id = t.next_id in
  t.next_id <- id + 1;
  t.transport.send (Wire.Request { id; call = c });
  id

let result_of = function
  | Ok result -> result
  | Error e -> raise (Effects.Rpc_error e)

let without_results (f : Wire.frame) ids =
  {
    f with
    probes = List.filter (fun (id, _) -> not (List.mem id ids)) f.probes;
  }

let drop_results t ids =
  t.latest <- Option.map (fun f -> without_results f ids) t.latest;
  match t.latest with
  | Some { probes = []; _ } | None -> t.frame_wall_ms <- None
  | Some _ -> ()

let frames_due t ids =
  if ids <> [] && t.frame_wall_ms = None then
    t.frame_wall_ms <- Some (t.transport.wall_ms ())

(* The sampled set's own requests are answered here, in whatever call the
   program is; the others wait for who asked. A refusal is not that call's
   failure: the set keeps it for [check_wait]. *)
let take_response t id outcome =
  let answered s = (s, Sampled_probes.answered s id outcome) in
  match Option.map answered t.sampled with
  | Some (s, Now_off) -> drop_results t (Sampled_probes.ids s)
  | Some (s, Now_on) -> frames_due t (Sampled_probes.ids s)
  | Some (_, Now_refused) -> ()
  | Some (_, Not_its) | None -> Hashtbl.replace t.responses id outcome

let take_notification t = function
  | Wire.Frame { load; _ } when load < t.load -> None
  | Wire.Frame { frame; _ } ->
      let taken = take_frame t frame in
      Option.iter
        (fun s ->
          Option.iter (Sampled_probes.picture s ~send:(send_request t)) taken)
        t.sampled;
      taken
  | Wire.Gap g ->
      Queue.push g t.gaps;
      t.now <- Some g.to_t_ms;
      None
  | Wire.Batch_done d ->
      if Hashtbl.mem t.queued d.batch_id then Hashtbl.remove t.queued d.batch_id
      else Hashtbl.replace t.dones d.batch_id d;
      t.now <- Some d.t_ms;
      None
  | Wire.Stop reason ->
      if t.stop = None then t.stop <- Some reason;
      None
  | Wire.Watch_plan _ | Wire.Watch_log _ | Wire.Watch_run _
  | Wire.Watch_counters _ | Wire.Watch_boxes _ ->
      protocol_error "daemon sent a program's watch notification"
  | Wire.Keepawake _ -> protocol_error "daemon sent its own wire log line"

(* A frame taken before the last load shows another state and is dropped. *)
let pump t =
  match t.transport.recv () with
  | Message (Wire.Response { id; outcome }) ->
      take_response t id outcome;
      None
  | Message (Wire.Notification n) -> take_notification t n
  | Message (Wire.Request { call; _ }) ->
      protocol_error "daemon sent a %s request" (Wire.method_name call)
  | Idle -> None
  | Closed why -> raise (Effects.Disconnected why)

let capture_stall_ms = 10_000.
let ms_per_s = 1000.

(* While a probe is subscribed the daemon sends a frame for every captured one
   (server.cpp, send_probe_results). A replay's clock is infinite where the
   recorded wait ended: that is the log's end, not a stall. *)
let stalled t =
  let now = t.transport.wall_ms () in
  match t.frame_wall_ms with
  | Some since -> Float.is_finite now && now -. since > capture_stall_ms
  | None -> false

let stall_message t =
  let last =
    Option.fold ~none:"none" t.latest ~some:(fun (f : Wire.frame) ->
        string_of_int f.seq)
  in
  Printf.sprintf "capture stalled: no new frame for %.0f s (last seq %s)"
    (capture_stall_ms /. ms_per_s)
    last

let pump_watched t =
  match pump t with
  | Some _ as f -> f
  | None when stalled t -> raise (Effects.Disconnected (stall_message t))
  | None -> None

let rec pump_until t ready =
  match ready () with
  | Some v -> v
  | None ->
      ignore (pump t);
      pump_until t ready

let take tbl key () =
  match Hashtbl.find_opt tbl key with
  | Some v ->
      Hashtbl.remove tbl key;
      Some v
  | None -> None

let call t c = result_of (pump_until t (take t.responses (send_request t c)))
let decoded_call t decode c = decoded (decode (call t c))

(* Whatever batch runs: a wait on the game need not know of it. None does before
   the first is sent, and none of ours when the daemon refuses the cancel (the
   lease is another's by then). *)
let cancel_all t =
  if t.next_batch > 1 then (
    let id = send_request t Wire.Cancel in
    ignore (pump_until t (take t.responses id) : (Wire.json, _) result);
    t.held <- None;
    Hashtbl.reset t.queued;
    Hashtbl.reset t.dones)

let refuse_sample t e =
  cancel_all t;
  raise (Effects.Rpc_error e)

(* After the daemon's [stop], every wait on the game (submit, race, await, a
   subscribe's first results) raises; plain requests (saves, unsubscribe) still
   run, so the program's failure path works. A refused set is forgotten as it is
   reported, so the next [sample] asks again. *)
let check_wait t =
  Option.iter (fun reason -> raise (Effects.Stop_requested reason)) t.stop;
  let refused e =
    t.sampled <- None;
    refuse_sample t e
  in
  Option.iter refused (Option.bind t.sampled Sampled_probes.refusal)

let rec until_sampled_off t =
  check_wait t;
  if not (Option.fold ~none:true ~some:Sampled_probes.over t.sampled) then (
    ignore (pump_watched t : Wire.frame option);
    until_sampled_off t)

let second_set : Wire.error =
  { code = -32602; message = "another sampled set is open"; data = None }

(* A set left a moment ago goes on; another one waits until it is off, which one
   still wanted never is. *)
let sample t ~rest_ms probes =
  check_wait t;
  let is_so p = Option.fold ~none:false ~some:p t.sampled in
  if is_so Sampled_probes.wanted then refuse_sample t second_set;
  if not (is_so (fun s -> Sampled_probes.take_up s ~rest_ms probes)) then (
    until_sampled_off t;
    t.sampled <-
      Some (Sampled_probes.start ~send:(send_request t) ~rest_ms probes))

let end_sample t = Option.iter Sampled_probes.leave t.sampled

let free_of_sample t (probes : Wire.probe_spec list) =
  let is_shared s =
    let ids = Sampled_probes.ids s in
    (not (Sampled_probes.wanted s))
    && List.exists (fun (p : Wire.probe_spec) -> List.mem p.id ids) probes
  in
  if Option.fold ~none:false ~some:is_shared t.sampled then until_sampled_off t

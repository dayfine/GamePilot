type measurements = Wire.frame
type template_hash = string
type awaited = Holds of measurements | Timeout
type raced = Finished of Wire.batch_done | Stopped of measurements
type raced_to_swap = Ended of raced | Swap_due of measurements

exception Rpc_error of Wire.error
exception Disconnected of string
exception Stop_requested of string

let () =
  Printexc.register_printer (function
    | Stop_requested reason -> Some reason
    | _ -> None)

type _ Effect.t +=
  | Hold_time_limits : bool -> unit Effect.t
  | Submit : Wire.command list -> Wire.batch_done Effect.t
  | Submit_at : float * Wire.command list -> Wire.batch_done Effect.t
  | Await : (measurements -> bool) * int -> awaited Effect.t
  | Race : Wire.command list * (measurements -> bool) -> raced Effect.t
  | Race_held : Wire.command list * (measurements -> bool) -> raced Effect.t
  | Replace : Wire.command list -> Wire.batch_done Effect.t
  | Race_to_swap : {
      commands : Wire.command list;
      stop : measurements -> bool;
      swap : measurements -> bool;
    }
      -> raced_to_swap Effect.t
  | Race_swapped : Wire.command list * (measurements -> bool) -> raced Effect.t
  | Queue : Wire.command list -> unit Effect.t
  | Now : float Effect.t
  | Read : measurements option Effect.t
  | Take_gaps : Wire.gap list Effect.t
  | Renew_lease : int option -> unit Effect.t
  | Load_state : string -> int Effect.t
  | Reset : int Effect.t
  | Save_state : string -> int Effect.t
  | Save_frame : string -> int Effect.t
  | Upload_template : string -> template_hash Effect.t
  | Subscribe : Wire.probe_spec list -> string list Effect.t
  | Unsubscribe : string list -> string list Effect.t
  | Show_plan : Wire.Watch.plan -> unit Effect.t
  | Show_log : string -> unit Effect.t
  | Show_run : Wire.Watch_run.t -> unit Effect.t
  | Show_counters : Wire.Watch.counter list -> unit Effect.t

let submit commands = Effect.perform (Submit commands)

let submit_at ~start_at_t_ms commands =
  Effect.perform (Submit_at (start_at_t_ms, commands))

let await ~timeout_ms pred = Effect.perform (Await (pred, timeout_ms))
let race commands ~stop = Effect.perform (Race (commands, stop))

(* Two effects: [Race_held] stops and leaves the batch running, then [Replace]
   sends [then_ m] ([cancel] with [then]). *)
let race_then commands ~stop ~then_ =
  match Effect.perform (Race_held (commands, stop)) with
  | Finished _ as raced -> raced
  | Stopped m as raced ->
      (* [then_] runs here, in the program, not in a handler: it may log or
         read. *)
      ignore (Effect.perform (Replace (then_ m)) : Wire.batch_done);
      raced

(* As in [race_then], [then_] runs in the program, so it may perform effects: of
   the frames that come meanwhile, [Race_swapped] shows [stop] the latest. *)
let race_swap commands ~stop ~swap ~then_ =
  match Effect.perform (Race_to_swap { commands; stop; swap }) with
  | Ended raced -> raced
  | Swap_due m -> Effect.perform (Race_swapped (then_ m, stop))

let queue commands = Effect.perform (Queue commands)
let now () = Effect.perform Now
let read () = Effect.perform Read
let take_gaps () = Effect.perform Take_gaps
let renew_lease ?ttl_ms () = Effect.perform (Renew_lease ttl_ms)
let load_state path = Effect.perform (Load_state path)
let reset () = Effect.perform Reset
let save_state path = Effect.perform (Save_state path)
let save_frame path = Effect.perform (Save_frame path)
let upload_template png = Effect.perform (Upload_template png)
let subscribe probes = Effect.perform (Subscribe probes)
let unsubscribe ids = Effect.perform (Unsubscribe ids)
let show_plan plan = Effect.perform (Show_plan plan)
let show_log line = Effect.perform (Show_log line)
let show_run run = Effect.perform (Show_run run)
let show_counters items = Effect.perform (Show_counters items)
let probe (m : measurements) id = List.assoc_opt id m.probes

(* The folder of the run on this domain, if it keeps one, and how many frames
   it kept under each stem ([keep_run_frame]). *)
type run_folder = { dir : string; mutable kept : (string * int) list }

let run_folder = Domain.DLS.new_key (fun () -> None)

let with_run_folder dir f =
  let outer = Domain.DLS.get run_folder in
  Domain.DLS.set run_folder (Some { dir; kept = [] });
  Fun.protect ~finally:(fun () -> Domain.DLS.set run_folder outer) f

let saved path =
  match save_frame path with
  | (_ : int) -> true
  | exception Rpc_error _ -> false

let save_run_frame name =
  match Domain.DLS.get run_folder with
  | None -> ()
  | Some folder -> ignore (saved (Filename.concat folder.dir name) : bool)

let kept_frame_prefix = "kept-"

(* Lower-case letters and digits; anything else a dash. *)
let frame_stem stem =
  String.map
    (fun c ->
      match Char.lowercase_ascii c with
      | ('a' .. 'z' | '0' .. '9') as c -> c
      | _ -> '-')
    stem

let keep_run_frame stem =
  match Domain.DLS.get run_folder with
  | None -> None
  | Some folder ->
      let stem = frame_stem stem in
      let n = 1 + Option.value ~default:0 (List.assoc_opt stem folder.kept) in
      folder.kept <- (stem, n) :: List.remove_assoc stem folder.kept;
      let name = Printf.sprintf "%s%s-%d.png" kept_frame_prefix stem n in
      let path = Filename.concat folder.dir name in
      if saved path then Some path else None

(* The probe ids held by enclosing [with_probes] calls on this fiber: scoped
   by an effect handler so concurrent threads in one domain do not share probe
   subscriptions. *)
type _ Effect.t += Held_probes : string list Effect.t

let current_held () =
  try Effect.perform Held_probes with Effect.Unhandled _ -> []

let first_of_each_id probes =
  List.fold_left
    (fun kept (p : Wire.probe_spec) ->
      if List.exists (fun (k : Wire.probe_spec) -> k.id = p.id) kept then kept
      else kept @ [ p ])
    [] probes

let handle_held (held : string list) (type a) (eff : a Effect.t) :
    ((a, _) Effect.Deep.continuation -> _) option =
  match eff with
  | Held_probes -> Some (fun k -> Effect.Deep.continue k held)
  | _ -> None

let with_held_probes held f =
  let effc (type a) (eff : a Effect.t) = handle_held held eff in
  Effect.Deep.try_with f () { effc }

let with_probes probes f =
  let outer = current_held () in
  let is_fresh (p : Wire.probe_spec) = not (List.mem p.id outer) in
  let fresh = List.filter is_fresh (first_of_each_id probes) in
  let ids = List.map (fun (p : Wire.probe_spec) -> p.id) fresh in
  if ids <> [] then ignore (subscribe fresh : string list);
  let release () = if ids <> [] then ignore (unsubscribe ids : string list) in
  match with_held_probes (ids @ outer) f with
  | result ->
      release ();
      result
  | exception (Disconnected _ as e) -> raise e
  | exception e ->
      release ();
      raise e

(* A wait on the game, where a program over its time is stopped. Replace and
   Race_swapped are not: they go on from a race the program already started. A
   press already queued runs out, and a wait started before the limit runs to
   its end. *)
let waits_on_game : type a. a Effect.t -> bool = function
  | Submit _ | Submit_at _ | Await _ | Race _ | Race_held _ | Race_to_swap _ ->
      true
  | _ -> false

(* No answer: no {!within_time} is around the call. *)
let hold_time_limits held =
  try Effect.perform (Hold_time_limits held)
  with Effect.Unhandled (Hold_time_limits _) -> ()

let outside_time_limit f =
  hold_time_limits true;
  Fun.protect f ~finally:(fun () -> hold_time_limits false)

(* The open holds' starts and the deadline, after a hold opens or closes at [t]:
   the deadline moves on by the whole time held. *)
let after_hold ~held t = function
  | starts, deadline when held -> (t :: starts, deadline)
  | [ since ], deadline -> ([], Option.map (fun d -> d +. (t -. since)) deadline)
  | _ :: outer, deadline -> (outer, deadline)
  | [], deadline -> ([], deadline)

let within_time ~limit_ms f =
  (* The cut: raised at [f]'s wait past the limit, and caught by this call
     alone, so a [within_time] nested in [f] cannot take it for its own. *)
  let exception Past_time_limit in
  (* The clock starts at [f]'s first wait on the game, so a handler that never
     waits reads no clock. *)
  let deadline = ref None and cut = ref false in
  (* Since when each {!outside_time_limit} now open holds the clock. *)
  let held_since = ref [] in
  let hold held =
    let starts, d = after_hold ~held (now ()) (!held_since, !deadline) in
    held_since := starts;
    deadline := d;
    hold_time_limits held
  in
  let past_deadline () =
    let t = now () in
    match !deadline with
    | _ when !held_since <> [] -> false
    | Some d -> t >= d
    | None ->
        deadline := Some (t +. float_of_int limit_ms);
        false
  in
  let stop k =
    cut := true;
    Effect.Deep.discontinue k Past_time_limit
  in
  let effc : type b. b Effect.t -> ((b, _) Effect.Deep.continuation -> _) option
      =
   fun eff ->
    match eff with
    | Hold_time_limits held ->
        Some (fun k -> Effect.Deep.continue k (hold held))
    | _ when (not !cut) && waits_on_game eff && past_deadline () -> Some stop
    | _ -> None
  in
  Effect.Deep.match_with f ()
    {
      retc = Option.some;
      exnc = (function Past_time_limit -> None | e -> raise e);
      effc;
    }

(* [stop_when]'s first reason, kept once a frame gave it. *)
type stop_watch = {
  reason : measurements -> string option;
  mutable stopped : string option;
}

let seen watch m =
  if Option.is_none watch.stopped then watch.stopped <- watch.reason m;
  Option.is_some watch.stopped

(* The reason so far, the latest frame looked at too. *)
let stop_reason watch =
  if Option.is_none watch.stopped then
    watch.stopped <- Option.bind (read ()) watch.reason;
  watch.stopped

(* [wait]'s answer to the program, or the stop once a frame gave a reason. *)
let answer_or_stop watch wait k =
  let answer = match wait () with v -> Ok v | exception e -> Error e in
  match (watch.stopped, answer) with
  | Some why, _ -> Effect.Deep.discontinue k (Stop_requested why)
  | None, Ok v -> Effect.Deep.continue k v
  | None, Error e -> Effect.Deep.discontinue k e

let sends_or_waits : type a. a Effect.t -> bool = function
  | Queue _ -> true
  | eff -> waits_on_game eff

(* Only the waits that watch frames already are asked again, with the reason
   beside their own test: a batch goes out as the program sent it. *)
let watched_wait : type a. stop_watch -> a Effect.t -> (unit -> a) option =
 fun watch -> function
  | Await (pred, timeout_ms) ->
      Some (fun () -> await ~timeout_ms (fun m -> seen watch m || pred m))
  | Race (commands, stop) ->
      Some (fun () -> race commands ~stop:(fun m -> seen watch m || stop m))
  | Race_to_swap r ->
      let stop m = seen watch m || r.stop m in
      Some (fun () -> Effect.perform (Race_to_swap { r with stop }))
  | Race_swapped (commands, stop) ->
      let stop m = seen watch m || stop m in
      Some (fun () -> Effect.perform (Race_swapped (commands, stop)))
  | _ -> None

let stop_when reason f =
  let watch = { reason; stopped = None } in
  let effc : type b. b Effect.t -> ((b, _) Effect.Deep.continuation -> _) option
      =
   fun eff ->
    match if sends_or_waits eff then stop_reason watch else None with
    | Some why -> Some (fun k -> Effect.Deep.discontinue k (Stop_requested why))
    | None -> Option.map (answer_or_stop watch) (watched_wait watch eff)
  in
  Effect.Deep.try_with f () { effc }

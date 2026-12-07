type tap = { hold_ms : int; cooldown_ms : int }
type side = Left | Right

let default_tap = { hold_ms = 100; cooldown_ms = 50 }
let client = "gamepilot-hub/0.1"

let side_of_string = function
  | "left" -> Some Left
  | "right" -> Some Right
  | _ -> None

let string_of_side = function Left -> "left" | Right -> "right"

type answer = (Wire.batch_done, string) result

(* One input waiting for the link's thread, and its answer once sent. *)
type request = { commands : Wire.command list; mutable answer : answer option }

type link = {
  port : int;
  owner : string;
  ttl_ms : int;
  mutex : Mutex.t;
  changed : Condition.t;  (** a request queued or answered, or closing *)
  requests : request Queue.t;
  mutable closing : bool;
  mutable ended : string option;  (** why the connection ended *)
  mutable worker : Thread.t option;
}

let connect ~port ~owner ~ttl_ms =
  {
    port;
    owner;
    ttl_ms;
    mutex = Mutex.create ();
    changed = Condition.create ();
    requests = Queue.create ();
    closing = false;
    ended = None;
    worker = None;
  }

let port link = link.port
let alive link = Mutex.protect link.mutex (fun () -> link.ended = None)

(* The next request, or [None] once the link is closing. *)
let next link =
  Mutex.protect link.mutex (fun () ->
      while Queue.is_empty link.requests && not link.closing do
        Condition.wait link.changed link.mutex
      done;
      if link.closing then None else Some (Queue.peek link.requests))

let answer link r a =
  Mutex.protect link.mutex (fun () ->
      r.answer <- Some a;
      ignore (Queue.pop link.requests : request);
      Condition.broadcast link.changed)

(* One batch. A lease refusal means the lease lapsed (no input for its ttl)
   and another client took it: take it back once and send again. *)
let submit commands =
  let send () =
    match Effects.submit commands with
    | done_ -> Ok done_
    | exception Effects.Rpc_error e -> Error e
  in
  match send () with
  | Error e when e.code = Wire.Lease.held_code -> (
      Effects.renew_lease ();
      match send () with
      | Ok d -> Ok d
      | Error e -> Error (Wire.Lease.describe_error e))
  | Ok d -> Ok d
  | Error e -> Error (Wire.Lease.describe_error e)

let rec serve link () =
  match next link with
  | None -> ()
  | Some r ->
      answer link r (submit r.commands);
      serve link ()

(* The connection ended: every request waiting gets why. *)
let finish link why =
  Mutex.protect link.mutex (fun () ->
      link.ended <- Some why;
      Queue.iter (fun r -> r.answer <- Some (Error why)) link.requests;
      Queue.clear link.requests;
      Condition.broadcast link.changed)

(* The link's thread: one connection under the lease, taken over, until the
   link closes or the daemon goes. *)
let run link =
  let why =
    match
      Live.run ~port:link.port ~client
        ~lease:(link.owner, Some link.ttl_ms)
        ~take_over:true (serve link)
    with
    | () -> "left"
    | exception Effects.Rpc_error e -> Wire.Lease.describe_error e
    | exception Effects.Disconnected why -> "disconnected: " ^ why
    | exception Unix.Unix_error (e, _, _) ->
        "no daemon: " ^ Unix.error_message e
  in
  finish link why

(* Queues the request for the link's thread, started at the first one; with
   the link's mutex held. *)
let enqueue link r =
  match link.ended with
  | Some why -> Error why
  | None ->
      Queue.push r link.requests;
      Condition.broadcast link.changed;
      if link.worker = None then link.worker <- Some (Thread.create run link);
      Ok ()

let rec await_answer link r =
  match r.answer with
  | Some a -> a
  | None ->
      Condition.wait link.changed link.mutex;
      await_answer link r

let send link commands =
  let r = { commands; answer = None } in
  Mutex.protect link.mutex (fun () ->
      Result.bind (enqueue link r) (fun () -> await_answer link r))

let tap link t button =
  send link
    [ Wire.press ~hold_ms:t.hold_ms ~cooldown_ms:t.cooldown_ms [ button ] ]

let tilt link side stick ~hold_ms =
  let press =
    match side with
    | Left -> Wire.press ~left_stick:stick ~hold_ms ~cooldown_ms:0 []
    | Right -> Wire.press ~right_stick:stick ~hold_ms ~cooldown_ms:0 []
  in
  send link [ press ]

let close link =
  let worker =
    Mutex.protect link.mutex (fun () ->
        link.closing <- true;
        Condition.broadcast link.changed;
        link.worker)
  in
  Option.iter Thread.join worker

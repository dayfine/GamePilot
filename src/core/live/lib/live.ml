let default_port = 47900

(* How long the reader waits on the socket before reporting [Idle]. *)
let idle_poll_s = 0.05
let recv_chunk = 65536
let ms_per_s = 1000.

(* The queue between the reader thread and the program's thread. *)
type queue = {
  events : Session.event Queue.t;
  mutex : Mutex.t;
  nonempty : Condition.t;
}

let push q ev =
  Mutex.protect q.mutex (fun () ->
      Queue.push ev q.events;
      Condition.signal q.nonempty)

let push_idle q =
  Mutex.protect q.mutex (fun () ->
      if Queue.is_empty q.events then (
        Queue.push Session.Idle q.events;
        Condition.signal q.nonempty))

let pop q =
  Mutex.protect q.mutex (fun () ->
      while Queue.is_empty q.events do
        Condition.wait q.nonempty q.mutex
      done;
      Queue.pop q.events)

let push_line q line =
  match Wire.message_of_string line with
  | Ok m -> push q (Session.Message m)
  | Error e -> push q (Session.Closed ("bad message from daemon: " ^ e))

(* Splits [buf] at newlines; parses and pushes every complete line. *)
let drain_lines q buf =
  let s = Buffer.contents buf in
  let rec go start =
    match String.index_from_opt s start '\n' with
    | None -> start
    | Some nl ->
        let line = String.trim (String.sub s start (nl - start)) in
        if line <> "" then push_line q line;
        go (nl + 1)
  in
  let consumed = go 0 in
  Buffer.clear buf;
  Buffer.add_string buf (String.sub s consumed (String.length s - consumed))

let rec retry_eintr f =
  try f () with Unix.Unix_error (Unix.EINTR, _, _) -> retry_eintr f

(* Reads what the socket has; [false] once the daemon closed it. *)
let receive fd q buf chunk =
  match retry_eintr (fun () -> Unix.recv fd chunk 0 recv_chunk []) with
  | 0 ->
      push q (Session.Closed "daemon closed the connection");
      false
  | n ->
      Buffer.add_subbytes buf chunk 0 n;
      drain_lines q buf;
      true

(* Waits for data, reporting [Idle] after [idle_poll_s] without any. *)
let read_ready fd q buf chunk =
  match retry_eintr (fun () -> Unix.select [ fd ] [] [] idle_poll_s) with
  | [], _, _ ->
      push_idle q;
      true
  | _ -> receive fd q buf chunk

let reader fd q stop =
  let buf = Buffer.create recv_chunk and chunk = Bytes.create recv_chunk in
  let rec loop () =
    if (not (Atomic.get stop)) && read_ready fd q buf chunk then loop ()
  in
  try loop ()
  with Unix.Unix_error (e, _, _) ->
    if not (Atomic.get stop) then
      push q (Session.Closed ("socket: " ^ Unix.error_message e))

let rec send_all fd b off len =
  if len > 0 then
    match retry_eintr (fun () -> Unix.send fd b off len []) with
    | n -> send_all fd b (off + n) (len - n)
    | exception Unix.Unix_error (e, _, _) ->
        raise (Effects.Disconnected ("socket send: " ^ Unix.error_message e))

type run_stop = { requested : unit -> bool; request : unit -> unit }

let run_stop = ref None

let with_run_stop ~requested ~request body =
  let previous = !run_stop in
  run_stop := Some { requested; request };
  Fun.protect ~finally:(fun () -> run_stop := previous) body

let check_run_stop () =
  Option.iter
    (fun stop ->
      if stop.requested () then raise (Effects.Stop_requested "stopped by user"))
    !run_stop

let receive_event q =
  let event = pop q in
  match !run_stop with
  | None -> event
  | Some stop ->
      (match event with
      | Session.Message (Wire.Notification (Wire.Stop _)) -> stop.request ()
      | _ -> ());
      check_run_stop ();
      event

let run_with_backend ?(port = default_port) ?client ?run ?lease ?take_over f =
  (* A closed socket must raise, not kill the process (no SIGPIPE on Windows). *)
  (try Sys.set_signal Sys.sigpipe Sys.Signal_ignore
   with Invalid_argument _ -> ());
  let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.setsockopt fd Unix.TCP_NODELAY true;
  (try Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, port))
   with e ->
     Unix.close fd;
     raise e);
  let q =
    {
      events = Queue.create ();
      mutex = Mutex.create ();
      nonempty = Condition.create ();
    }
  in
  let stop = Atomic.make false in
  let thread = Thread.create (fun () -> reader fd q stop) () in
  let send m =
    check_run_stop ();
    let b = Bytes.of_string (Wire.string_of_message m ^ "\n") in
    send_all fd b 0 (Bytes.length b)
  in
  let transport =
    {
      Session.send;
      recv = (fun () -> receive_event q);
      wall_ms = (fun () -> Unix.gettimeofday () *. ms_per_s);
    }
  in
  Fun.protect
    ~finally:(fun () ->
      Atomic.set stop true;
      Thread.join thread;
      Unix.close fd)
    (fun () ->
      Session.run_with_backend ?client ?run ?lease ?take_over transport f)

let run ?port ?client ?run ?lease ?take_over f =
  run_with_backend ?port ?client ?run ?lease ?take_over
    (fun (_ : Wire.backend) -> f ())

type 'a t = {
  name : string;
  log : Coord_log.recorder option;
  mutex : Mutex.t;
  cond : Condition.t;
  queue : (int * 'a) Queue.t;
  mutable next_seq : int;
}

let default_name = "mailbox"
let default_slot = "unknown"

let create ?log ?(name = default_name) () =
  {
    name;
    log;
    mutex = Mutex.create ();
    cond = Condition.create ();
    queue = Queue.create ();
    next_seq = 0;
  }

let send ?summary t v =
  let seq =
    Mutex.protect t.mutex (fun () ->
        let seq = t.next_seq in
        t.next_seq <- seq + 1;
        Queue.push (seq, v) t.queue;
        Condition.broadcast t.cond;
        seq)
  in
  Option.iter
    (fun log ->
      let value = Option.map (fun f -> f v) summary in
      Coord_log.record log
        (Coord_log.Mailbox_send { name = t.name; seq; value }))
    t.log

let log_recv t ~slot seq =
  Option.iter
    (fun log ->
      Coord_log.record log (Coord_log.Mailbox_recv { name = t.name; seq; slot }))
    t.log

let pop_unlocked t = Queue.take_opt t.queue

let try_recv ?(slot = default_slot) t =
  match Mutex.protect t.mutex (fun () -> pop_unlocked t) with
  | None -> None
  | Some (seq, v) ->
      log_recv t ~slot seq;
      Some v

let recv ~scope ?(slot = default_slot) ~timeout_s t =
  match
    Scope.wait_on_cond ~scope ~mutex:t.mutex ~cond:t.cond ~timeout_s
      ~check:(fun () -> pop_unlocked t)
      ()
  with
  | Error err -> Error err
  | Ok (seq, v) ->
      log_recv t ~slot seq;
      Ok v

let length t = Mutex.protect t.mutex (fun () -> Queue.length t.queue)

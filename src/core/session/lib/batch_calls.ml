open Client_connection

let next_batch_id t =
  let batch_id = Printf.sprintf "b%d" t.next_batch in
  t.next_batch <- t.next_batch + 1;
  batch_id

let check_submitted batch_id result =
  let r = decoded (Wire.submit_result_of_json result) in
  if r.batch_id <> batch_id then
    protocol_error "submit %s answered for batch %s" batch_id r.batch_id

(* A cancel drops every batch still queued, and the daemon sends no
   [batch_done] for a dropped one (server.cpp, clear_input and replace_input);
   any sent before the cancel's reply came before it. So once the reply is in,
   no [queue]d batch will end: forget them. *)
let forget_queued t = Hashtbl.reset t.queued

(* Cancels a batch that runs. Its [batch_done] can still arrive before the
   cancel's reply (it was on its way); after the reply none can, so the one that
   came is dropped there. *)
let cancel_batch t batch_id =
  ignore (decoded_call t Wire.cancel_result_of_json Wire.Cancel : int);
  forget_queued t;
  Hashtbl.remove t.dones batch_id

(* {!check_wait} while this batch runs: a refused sampled set lets its sticks
   go before the program hears of it. *)
let check_batch t batch_id =
  check_wait t ~release:(fun () -> cancel_batch t batch_id)

let submit ?start_at_t_ms t commands =
  let batch_id = next_batch_id t in
  check_wait t;
  check_submitted batch_id
    (call t (Wire.Submit { batch_id; start_at_t_ms; commands }));
  pump_until t (fun () ->
      check_batch t batch_id;
      take t.dones batch_id ())

(* Returns once the daemon accepted the batch; its end is not waited for. *)
let queue t commands =
  let batch_id = next_batch_id t in
  check_wait t;
  Hashtbl.replace t.queued batch_id ();
  check_submitted batch_id
    (call t (Wire.Submit { batch_id; start_at_t_ms = None; commands }))

(* Watches the batch that request [id] started. Every frame pumped after the
   request was sent is checked against [stop], also while its reply, which
   [check] reads, is still on the way. On a stop, [after] ends the batch: a
   cancel, or a cancel into the next batch. *)
let watch_batch t ~batch_id ~id ~check stop after =
  let check_reply () =
    Option.iter (fun r -> check (result_of r)) (take t.responses id ())
  in
  let rec watch () =
    check_batch t batch_id;
    check_reply ();
    match take t.dones batch_id () with
    | Some d -> Effects.Finished d
    | None -> (
        match pump_watched t with
        | Some f when stop f -> Effects.Stopped f
        | Some _ | None -> watch ())
  in
  let raced = watch () in
  match raced with
  | Effects.Finished _ -> raced
  | Effects.Stopped f ->
      after batch_id f;
      (* The request's reply, if it was still on the way, came before the
         cancel's. *)
      check_reply ();
      raced

let race_ending t commands stop after =
  check_wait t;
  let batch_id = next_batch_id t in
  let id =
    send_request t (Wire.Submit { batch_id; start_at_t_ms = None; commands })
  in
  watch_batch t ~batch_id ~id ~check:(check_submitted batch_id) stop after

let race t commands stop =
  race_ending t commands stop (fun batch_id _ -> cancel_batch t batch_id)

(* Cancels the held batch into [commands]; that batch's [batch_done] ends the
   op. With none held, the commands are a plain submit. *)
let replace t commands =
  match t.held with
  | None -> submit t commands
  | Some held ->
      t.held <- None;
      let next = next_batch_id t in
      let cancel = Wire.Cancel_then { batch_id = next; commands } in
      ignore (decoded_call t Wire.cancel_result_of_json cancel : int);
      forget_queued t;
      Hashtbl.remove t.dones held.batch_id;
      pump_until t (fun () ->
          check_batch t next;
          take t.dones next ())

let hold t batch_id (f : Wire.frame) =
  t.held <- Some { batch_id; stopped_at = f.seq }

(* The stopped batch runs on until [replace]. *)
let race_held t commands stop = race_ending t commands stop (hold t)

(* [watch] is told when the batch ends and what to do then. A frame on which
   both hold is a stop, so [swap] is not asked. *)
let watch_to_swap t ~stop ~swap watch =
  let swap_due = ref false in
  let ends f =
    stop f
    ||
    (swap_due := swap f;
     !swap_due)
  in
  let after batch_id f =
    if !swap_due then hold t batch_id f else cancel_batch t batch_id
  in
  match watch ends after with
  | Effects.Stopped f when !swap_due -> Effects.Swap_due f
  | raced -> Effects.Ended raced

let race_to_swap t commands ~stop ~swap =
  watch_to_swap t ~stop ~swap (race_ending t commands)

(* The latest frame, when it came after the one that held the batch (the
   program may wait on an answer while it makes the new commands) and [stop]
   holds on it. *)
let stopped_while_held t held stop =
  match t.latest with
  | Some f when f.seq > held.stopped_at && stop f -> Some f
  | _ -> None

(* As [replace], but watched as a race: the frames that come before the
   cancel's reply count too. *)
let swap_held t held commands ends after =
  let batch_id = next_batch_id t in
  let id = send_request t (Wire.Cancel_then { batch_id; commands }) in
  let check reply =
    ignore (decoded (Wire.cancel_result_of_json reply) : int);
    forget_queued t;
    Hashtbl.remove t.dones held.batch_id
  in
  watch_batch t ~batch_id ~id ~check ends after

(* A daemon that sent [stop] has dropped the batch already. *)
let release_held t =
  match t.held with
  | None -> ()
  | Some held ->
      t.held <- None;
      if Option.is_none t.stop then cancel_batch t held.batch_id

let race_swapped t commands ~stop ~swap =
  match t.held with
  | None -> race_to_swap t commands ~stop ~swap
  | Some held -> (
      t.held <- None;
      check_batch t held.batch_id;
      match stopped_while_held t held stop with
      | Some f ->
          cancel_batch t held.batch_id;
          Effects.Ended (Stopped f)
      | None -> watch_to_swap t ~stop ~swap (swap_held t held commands))

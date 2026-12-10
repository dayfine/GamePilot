(* A frozen capture: batches still end, but no new frame comes. A long await
   or race fails within Session.capture_stall_ms of local time, instead of
   running out its own timeout on the last frame. Frames that keep coming, or
   no probe subscribed, never count as a stall. *)

let expect name ok =
  if ok then Printf.printf "ok %s\n" name else failwith ("FAILED " ^ name)

let hello_result =
  {|{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"mgba","game_code":"BPRE","frame_rate":59.7275,"width":240,"height":160,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":240,"height":160}},"probe_kinds":[]}|}

let answer (call : Wire.call) =
  Yojson.Safe.from_string
    (match call with
    | Wire.Hello _ -> hello_result
    | Wire.Submit { batch_id; _ } ->
        Printf.sprintf {|{"batch_id":%S,"start_seq":1}|} batch_id
    | Wire.Unsubscribe _ -> {|{"unsubscribed":["p"]}|}
    | _ -> "{}")

let frame_ms = 50.

let frame seq =
  Session.Message
    (Wire.Notification
       (Wire.Frame
          {
            load = 0;
            frame =
              {
                seq;
                t_ms = float_of_int seq *. frame_ms;
                probes = [ ("p", Wire.Other `Null) ];
              };
          }))

(* A daemon that answers requests at once and sends one frame (seq 7984);
   after it, every event is [Idle] ([frozen]) or a new frame, each [frame_ms]
   of local time later. Batches never end. *)
let fake_daemon ~frozen =
  let queue = Queue.of_seq (List.to_seq [ frame 7984 ]) in
  let wall = ref 0. and next = ref 7984 in
  let send (m : Wire.message) =
    match m with
    | Wire.Request { id; call } ->
        Queue.push
          (Session.Message (Wire.Response { id; outcome = Ok (answer call) }))
          queue
    | _ -> ()
  in
  let recv () =
    match Queue.take_opt queue with
    | Some ev -> ev
    | None ->
        wall := !wall +. frame_ms;
        if frozen then Session.Idle
        else (
          incr next;
          frame !next)
  in
  ({ Session.send; recv; wall_ms = (fun () -> !wall) }, wall)

let never _ = false
let long_ms = 90_000

(* [Some (message, local ms at the raise)] when the body raised a stall. *)
let stalled ~frozen body =
  let transport, wall = fake_daemon ~frozen in
  match
    Session.run transport (fun () ->
        ignore
          (Effects.await ~timeout_ms:1000 (fun _ -> true) : Effects.awaited);
        body ())
  with
  | _ -> None
  | exception Effects.Disconnected message -> Some (message, !wall)

let within_window = function
  | Some (message, wall) ->
      String.starts_with ~prefix:"capture stalled" message
      && String.ends_with ~suffix:"(last seq 7984)" message
      && wall > Session.capture_stall_ms
      && wall <= Session.capture_stall_ms +. (2. *. frame_ms)
  | None -> false

let () =
  expect "await on a frozen capture fails within the stall window"
    (within_window
       (stalled ~frozen:true (fun () -> Effects.await ~timeout_ms:long_ms never)));
  expect "race on a frozen capture fails within the stall window"
    (within_window
       (stalled ~frozen:true (fun () ->
            ignore (Effects.race [] ~stop:never : Effects.raced))));
  expect "await on moving frames runs out its own timeout"
    (stalled ~frozen:false (fun () ->
         match Effects.await ~timeout_ms:20_000 never with
         | Effects.Timeout -> ()
         | Effects.Holds _ -> failwith "held")
    = None);
  expect "with no probe subscribed no frame is due"
    (stalled ~frozen:true (fun () ->
         ignore (Effects.unsubscribe [ "p" ] : string list);
         match Effects.await ~timeout_ms:20_000 never with
         | Effects.Timeout -> ()
         | Effects.Holds _ -> failwith "held")
    = None)
